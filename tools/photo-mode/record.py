# -*- coding: utf-8 -*-
"""장면 기록: 로컬 시험 서버를 한 번 띄워 landing-shots 의 장면을 세우고, 그 순간까지 오간 메시지를 장면 파일로 저장한다.

장면 선언(scenes.json), 시험 DB 준비, 봇, 캡처 드라이버는 `tools/landing-shots` 의 것을 그대로 쓴다. 게이트웨이와
게임 서버 사이에 중계(`relay.py`)만 끼운다. 같은 실행에서 지금 방식의 그림(`refs`)도 나온다.
"""

import json
import os
import re
import shutil
import sys
import time
import uuid
from datetime import datetime
from pathlib import Path
from typing import Any

HERE = Path(__file__).resolve().parent
for folder in ("capture", "landing-shots"):
    sys.path.insert(0, str(HERE.parent / folder))

import run  # noqa: E402
import scenes as landing  # noqa: E402
import shots  # noqa: E402
import trees  # noqa: E402
from relay import Relay  # noqa: E402

FORMAT = 1
CONTENT_TYPES = ("content_chunk",)
# 다시 넣을 때 클라이언트가 스스로 보내거나 뜻이 없는 것
SKIP_OUT = ("client_info", "ping", "content_fetch", "login")


class RelayStack(shots.Stack):
    """landing-shots 의 서버 한 벌에서 게이트웨이만 중계 뒤에 붙인다"""

    relay: Relay | None = None

    def start(self, time_of_day: str) -> float:
        real = run.start_gateway

        def behind_relay(tmp: Path, game_port: int) -> tuple[Any, int]:
            self.relay = Relay(game_port)
            return real(tmp, self.relay.port)

        run.start_gateway = behind_relay
        try:
            return super().start(time_of_day)
        finally:
            run.start_gateway = real

    def stop(self, keep_logs: Path | None = None) -> None:
        super().stop(keep_logs)
        if self.relay is not None:
            self.relay.close()
            self.relay = None


def slug(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", text.lower()).strip("_") or "x"


def name_en(entity: dict[str, Any]) -> str:
    name = entity.get("name") or entity.get("display_name") or ""
    return str(name.get("en") or name.get("ko") or "") if isinstance(name, dict) else str(name)


def stable_ids(messages: list[dict[str, Any]]) -> dict[str, str]:
    """실행마다 바뀌는 엔티티 id → `kind/이름`(같은 이름이 여럿이면 칸 순서로 `/2`, `/3`).

    방 배치가 같으면 다시 기록해도 같은 값이라 배치 파일이 이어진다
    """
    found: dict[str, tuple[str, tuple[int, ...]]] = {}

    def note(entity: Any, kind: str = "") -> None:
        if isinstance(entity, dict) and entity.get("id") and str(entity["id"]) not in found:
            kind = str(entity.get("kind") or kind)
            cell = entity.get("cell")
            found[str(entity["id"])] = (f"{kind}/{slug(name_en(entity))}", tuple(cell) if isinstance(cell, list) else (9, 9))

    for message in messages:
        note(message.get("player"), "player")
        note(message.get("entity"))
        for entity in message.get("entities") or []:
            note(entity)
    groups: dict[str, list[str]] = {}
    for old, (base, _cell) in sorted(found.items(), key=lambda item: (item[1][1], item[0])):
        groups.setdefault(base, []).append(old)
    return {old: base if n == 0 else f"{base}/{n + 1}"
            for base, olds in groups.items() for n, old in enumerate(olds)}


def view_of(steps: list[dict[str, Any]], shot: str) -> dict[str, str]:
    """메시지에 없는 화면 상태(기록 탭, 고른 대상, 열린 창)를 장면 단계에서 읽는다"""
    view: dict[str, str] = {}
    for step in steps:
        if step.get("shot") == shot:
            return view
        if step.get("press") == "Talk":
            view["log"] = "chat"
        elif "click" in step:
            view["select"] = step["click"]
        elif "verb" in step or "attack" in step or "talk" in step or "action" in step:
            view.pop("select", None)
        for window in ("inventory", "status"):
            if window in step:
                view["open"] = window if step[window] else ""
    raise ValueError(f"장면 단계에 shot {shot} 이 없다")


def build(entry: dict[str, Any], cast: landing.Cast, frames: list[dict[str, Any]], cut: float,
          meta: dict[str, str]) -> tuple[dict[str, Any], dict[str, dict[str, Any]]]:
    """(장면 파일 내용, 콘텐츠 묶음 이름 → {판, 조각들})"""
    bundles: dict[str, dict[str, Any]] = {}
    for frame in frames:
        message = frame["m"]
        if message["type"] == "content_chunk":
            bundle = bundles.setdefault(message["bundle"], {"version": message["version"], "chunks": []})
            bundle["chunks"].append({k: v for k, v in message.items() if k != "seq"})
    kept = [f for f in frames if f["t"] <= cut
            and not (f["d"] == "in" and f["m"]["type"] in CONTENT_TYPES)
            and not (f["d"] == "out" and f["m"]["type"] in SKIP_OUT)]
    ids = stable_ids([f["m"] for f in kept if f["d"] == "in"])
    text = json.dumps([{"d": f["d"], "m": f["m"]} for f in kept], ensure_ascii=False)
    for old, new in ids.items():
        text = text.replace(old, new)
    player = cast.people[0]
    text = text.replace(json.dumps(player["username"]), json.dumps(player["name"]))

    view = view_of(cast.scene["steps"], entry["shot"])
    if "select" in view:
        names = {new: name_en(e) for f in kept if f["d"] == "in" for e in f["m"].get("entities") or []
                 for new in [ids.get(str(e.get("id")), "")]}
        view["select"] = next((i for i, name in names.items() if name == view["select"]), "")
    scene = {"format": FORMAT, "name": entry["name"], "title": entry["title"], **meta, "view": view,
             "frames": json.loads(text)}
    return scene, bundles


def dump(path: Path, data: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8", newline="\n")


def record(folder: Path, only: list[str], declared: Path, client: str, server: str, refs: Path | None,
           attempts: int = 2) -> int:
    table = json.loads((HERE / "scenes.json").read_text(encoding="utf-8"))
    entries = [e for e in table["scenes"] if not only or e["name"] in only]
    missing = set(only) - {e["name"] for e in entries}
    if missing:
        raise SystemExit(f"없는 장면: {sorted(missing)} (있는 것: {[e['name'] for e in table['scenes']]})")
    conf = landing.load(declared)
    conf["scenes"] += table.get("extra", [])
    wanted = list(dict.fromkeys(e["scene"] for e in entries))
    casts = [landing.Cast(conf, scene, conf["scenes"].index(scene)) for scene in landing.select(conf, wanted)]
    casts.sort(key=lambda c: c.scene.get("time_of_day", conf["time_of_day"]))

    out = folder / "scenes"
    work = Path(run.tempfile.mkdtemp(prefix="karnas-photo-"))
    raw = work / "raw"
    raw.mkdir()
    os.environ["CAPTURE_PHOTO_CATALOG"] = str(work / "catalog.json")
    project, client_desc = trees.client_project(client)
    tree, server_desc = trees.server_tree(server)
    # local_up 은 같은 인자를 두 번 받으면 뒤의 것을 쓴다. 시험 DB 준비 뒤에 목록 뽑기를 더한 스크립트로 바꾼다
    stack = RelayStack(tree, run.server_python(tree, None), landing.setup(casts), True)
    real_start = run.start_server
    run.start_server = lambda *args: real_start(*args[:-1], (*args[-1], "--pre-start", str(HERE / "prepare.py")))
    dir_name = f"karnas-photo-{uuid.uuid4().hex[:8]}"
    failures, contents = [], {}
    started = time.monotonic()
    try:
        for cast in casts:
            time_of_day = cast.scene.get("time_of_day", conf["time_of_day"])
            reason = ""
            for attempt in range(1, attempts + 1):
                if not stack.alive() or stack.time_of_day != time_of_day:
                    stack.stop()
                    run.log(f"로컬 서버 기동({time_of_day}) {stack.start(time_of_day):.1f}초")
                stack.relay.take()
                reason = shots.run_scene(stack, cast, project, raw, dir_name, attempt)
                frames = stack.relay.take()
                if not reason and frames:
                    break
                reason = reason or "오간 메시지를 적지 못했다"
                run.log(f"{cast.scene['name']} 시도 {attempt} 실패: {reason}")
                stack.stop(keep_logs=work / "logs" / f"{cast.scene['name']}-{attempt}")
            if reason:
                failures.append(f"{cast.scene['name']}: {reason}")
                continue
            for entry in (e for e in entries if e["scene"] == cast.scene["name"]):
                png = raw / f"{entry['shot']}-{cast.locales[0]}.png"
                meta = {"order": table["scenes"].index(entry), "recorded_at": datetime.now().isoformat(timespec="seconds"),
                        "client": client_desc.split(" = ")[-1], "server": server_desc.split(" = ")[-1]}
                scene, bundles = build(entry, cast, frames, png.stat().st_mtime, meta)
                dump(out / f"{entry['name']}.json", scene)
                contents.update(bundles)
                run.log(f"장면 {entry['name']}: 메시지 {len(scene['frames'])}건")
                if refs is not None:
                    refs.mkdir(parents=True, exist_ok=True)
                    for locale in cast.locales:
                        shutil.copy(raw / f"{entry['shot']}-{locale}.png", refs / f"{entry['name']}-{locale}.png")
        for name, bundle in contents.items():
            dump(out / "_content" / f"{name}-{bundle['version'][:12]}.json", bundle)
        if (work / "catalog.json").exists():
            shutil.copy(work / "catalog.json", out / "_catalog.json")
        dump(out / "_crops.json", conf["crops"])
    finally:
        stack.stop()
        run.start_server = real_start
        shutil.rmtree(run.user_dir(dir_name), ignore_errors=True)
        if failures:
            run.log(f"로그를 남겼다: {work}")
        else:
            shutil.rmtree(work, ignore_errors=True)
    run.log(f"장면 {len(entries)}개, 실패 {len(failures)}개, {time.monotonic() - started:.1f}초, {out}")
    for line in failures:
        run.log(f"실패 {line}")
    return 1 if failures else 0
