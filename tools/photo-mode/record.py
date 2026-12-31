# -*- coding: utf-8 -*-
"""장면 기록: 로컬 시험 서버를 한 번 띄워 landing-shots 의 장면을 세우고, 그 순간까지 오간 메시지를 장면 파일로 저장한다.

장면 선언(scenes.json), 시험 DB 준비, 봇, 캡처 드라이버는 `tools/landing-shots` 의 것을 그대로 쓴다. 게이트웨이와
게임 서버 사이에 중계(`relay.py`)만 끼운다. 같은 실행에서 지금 방식의 그림(`refs`)도 나온다.
"""

import base64
import json
import os
import re
import secrets
import shutil
import sys
import time
import uuid
from datetime import datetime, timezone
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
            kind = kind or str(entity.get("kind") or "")
            cell = entity.get("cell")
            found[str(entity["id"])] = (f"{kind}/{slug(name_en(entity))}", tuple(cell) if isinstance(cell, list) else (9, 9))

    for message in messages:
        note(message.get("player"), "player")
        note(message.get("entity"))
        for entity in message.get("entities") or []:
            note(entity)
        for item in message.get("items") or [] if message["type"] == "inventory" else []:
            note(item, "item")
        for listing in message.get("listings") or []:
            note(listing, "listing")
    groups: dict[str, list[str]] = {}
    for old, (base, _cell) in sorted(found.items(), key=lambda item: (item[1][1], item[0])):
        groups.setdefault(base, []).append(old)
    return {old: base if n == 0 else f"{base}/{n + 1}"
            for base, olds in groups.items() for n, old in enumerate(olds)}


def view_of(steps: list[dict[str, Any]], shot: str) -> dict[str, Any]:
    """메시지에 없는 화면 상태를 장면 단계에서 읽는다.

    log 기록 탭, select 고른 대상, moment 차례 알림이 떠 있는 순간인가,
    market {tab, pick 고른 물건, mode 와 price 는 팔기 양식}. 열린 창은 메시지(열 때 보내는 요청)로 안다
    """
    view: dict[str, Any] = {}
    for step in steps:
        if step.get("shot") == shot:
            return view
        if step.get("press") == "Talk":
            view["log"] = "chat"
        elif "click" in step:
            view["select"] = step["click"]
        elif "verb" in step or "attack" in step or "talk" in step or "action" in step:
            view.pop("select", None)
        if "wait_for" in step or step.get("wait", 0) >= 1:
            view.pop("moment", None)
        if step.get("wait_for") == "combat":
            view["moment"] = True
        market = step.get("market", {})
        if market.get("op") == "tab":
            view["market"] = {"tab": market["tab"]}
        elif market.get("op") in ("select", "mode", "spin"):
            key = {"select": "pick", "spin": market.get("field")}.get(market["op"], market["op"])
            view.setdefault("market", {"tab": "browse"})[key] = market.get("name") or market.get("mode") or market.get("value")
    raise ValueError(f"장면 단계에 shot {shot} 이 없다")


def windows_of(steps: list[dict[str, Any]]) -> list[str]:
    """장면이 여는 창의 요청. 다른 창(바치기 등)도 같은 요청을 보내므로 단계로 구별한다"""
    asks = {"inventory": "request_inventory", "status": "request_state"}
    return [ask for window, ask in asks.items() if any(step.get(window) for step in steps)] + ["market_open"]


def keep_clock(frames: list[dict[str, Any]], cut: float) -> None:
    """언제 열어도 찍은 순간의 시간으로 보이게, 경매 마감(`ends_at`)은 남은 초(`ends_in`)로 바꾸고
    차례의 남은 시간은 찍은 순간까지 지난 만큼 뺀다"""
    for frame in frames:
        message = frame["m"]
        if str(message["type"]).startswith("market_"):
            for row in [message, *(message.get("listings") or [])]:
                if row.get("ends_at"):
                    ends = datetime.strptime(row["ends_at"][:19], "%Y-%m-%dT%H:%M:%S").replace(tzinfo=timezone.utc)
                    row["ends_in"] = round(ends.timestamp() - cut)
        if message.get("turn_time_left") is not None:
            message["turn_time_left"] = max(0.0, round(message["turn_time_left"] - (cut - frame["t"]), 1))


def strangers(frames: list[dict[str, Any]], cast: landing.Cast) -> bool:
    """장면에 없는 사람이 같은 편으로 싸웠는가"""
    return any(len(f["m"].get("allies") or []) > len(cast.people) for f in frames if f["m"]["type"] == "combat_state")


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
    kept = json.loads(json.dumps(kept))
    keep_clock(kept, cut)
    view = view_of(cast.scene["steps"], entry["shot"])
    if view.get("moment"):
        # 화면은 차례마다 잠깐 붙잡으며 늦게 그리므로 찍힌 것은 상대 차례다. 그 뒤에 온 것은 버린다
        me = next(f["m"]["player"]["id"] for f in kept if f["m"]["type"] == "login_result")
        last = max(n for n, f in enumerate(kept) if f["m"]["type"] == "combat_state" and f["m"]["current_turn"] != me)
        kept = kept[:last + 1]
    ids = stable_ids([f["m"] for f in kept if f["d"] == "in"])
    text = json.dumps([{"d": f["d"], "m": f["m"]} for f in kept], ensure_ascii=False)
    for old, new in ids.items():
        text = text.replace(old, new)
    player = cast.people[0]
    if "username" not in cast.scene["player"]:
        text = text.replace(json.dumps(player["username"]), json.dumps(player["name"]))

    if "select" in view:
        names = {new: name_en(e) for f in kept if f["d"] == "in" for e in f["m"].get("entities") or []
                 for new in [ids.get(str(e.get("id")), "")]}
        view["select"] = next((i for i, name in names.items() if name == view["select"]), "")
    if view.get("market", {}).get("pick"):
        rows = ("inventory", "items") if view["market"]["tab"] == "sell" else ("market_results", "listings")
        view["market"]["pick"] = next(ids[str(row["id"])] for f in kept if f["m"]["type"] == rows[0]
                                      for row in f["m"][rows[1]] if name_en(row) == view["market"]["pick"])
    scene = {"format": FORMAT, "name": entry["name"], "title": entry["title"], **meta, "view": view,
             "windows": windows_of(cast.scene["steps"]),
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
    # 같은 방에서 싸우는 장면이 잇달으면 앞 장면의 캐릭터가 전투에 남아 섞인다. 선언한 순서로 떼어 놓는다
    casts.sort(key=lambda c: (c.scene.get("time_of_day", conf["time_of_day"]), conf["scenes"].index(c.scene)))

    out = folder / "scenes"
    work = Path(run.tempfile.mkdtemp(prefix="karnas-photo-"))
    raw = work / "raw"
    raw.mkdir()
    os.environ["CAPTURE_PHOTO_CATALOG"] = str(work / "catalog.json")
    project, client_desc = trees.client_project(client)
    tree, server_desc = trees.server_tree(server)
    # local_up 은 같은 인자를 두 번 받으면 뒤의 것을 쓴다. 시험 DB 준비 뒤에 목록 뽑기를 더한 스크립트로 바꾼다
    setup = landing.setup(casts)
    setup["market"] = next((c.scene["market"] for c in casts if "market" in c.scene), {})
    # 경매장 장면의 2단계 인증 비밀. 실행마다 새로 만들고 어디에도 남기지 않는다
    os.environ["PHOTO_MFA_SECRET"] = base64.b32encode(secrets.token_bytes(20)).decode()
    stack = RelayStack(tree, run.server_python(tree, None), setup, True)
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
                if not reason and strangers(frames, cast):
                    reason = "앞 장면의 캐릭터가 전투에 섞였다"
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
