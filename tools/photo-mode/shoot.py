# -*- coding: utf-8 -*-
"""명령으로 찍기: 게임을 포토 폴더의 `open.json`(game: 실행 파일, args: 실행 인자)대로 띄우고 끝날 때까지 기다린다.

묶음(`bundles.json` 의 이름)이면 거기 적힌 이름, 크기, 형식으로 저장한다. 실행 인자는 화면과 오류문에 적지 않는다.
"""

import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any

HERE = Path(__file__).resolve().parent
for tools in ("capture", "landing-shots"):
    sys.path.insert(0, str(HERE.parent / tools))

import crops  # noqa: E402
import images  # noqa: E402
import run  # noqa: E402
from PIL import Image  # noqa: E402

TIMEOUT = 300
PROJECT = HERE.parents[1] / "godot"
BUNDLES = {name: shots for name, shots in json.loads((HERE / "bundles.json").read_text(encoding="utf-8")).items()
           if not name.startswith("_")}


def play(folder: Path, request: dict[str, Any], project: bool) -> None:
    """게임을 띄워 request 의 그림을 찍고 끝날 때까지 기다린다"""
    try:
        opener = json.loads((folder / "open.json").read_text(encoding="utf-8-sig"))
    except FileNotFoundError:
        raise SystemExit(f"{folder} 에 open.json 이 없다") from None
    if project:
        command = [str(run.GODOT), "--path", str(PROJECT)]
    elif opener.get("game") and Path(opener["game"]).is_file():
        command = [opener["game"]]
    else:
        raise SystemExit("게임 실행 파일을 고르지 않았다. 포토 폴더의 여는 파일로 한 번 고르거나 --project 를 준다")
    env = {**os.environ, "KARNAS_PHOTO_DIR": str(folder), "KARNAS_PHOTO_SHOOT": json.dumps(request)}
    with tempfile.TemporaryFile() as log:
        game = subprocess.Popen([*command, "--", *opener["args"]], env=env, stdout=log, stderr=log)
        try:
            game.wait(TIMEOUT)
        except subprocess.TimeoutExpired:
            print(f"{TIMEOUT}초 안에 끝나지 않아 게임을 끝냈다")
        finally:
            if game.poll() is None:
                game.kill()
                game.wait()


def plan(shots: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """묶음의 그림 → 게임이 찍을 것. 같은 화면(장면과 view)은 한 번만 찍는다"""
    out: dict[str, dict[str, Any]] = {}
    for shot in shots:
        key = json.dumps([shot["name"], shot.get("view", {})], ensure_ascii=False)
        entry = out.setdefault(key, {"name": shot["name"], "view": shot.get("view", {}), "file": f"{len(out):02d}",
                                     "locales": []})
        entry["locales"] += [locale for locale in shot["file"] if locale not in entry["locales"]]
        shot["raw"] = entry["file"]
    return list(out.values())


def finish(shots: list[dict[str, Any]], raw: Path, out: Path) -> list[Path]:
    """찍은 그림을 자르고 압축해 저장한다. 저장하지 못한 것은 앞의 그림을 그대로 둔다"""
    conf = json.loads((HERE.parent / "landing-shots/scenes.json").read_text(encoding="utf-8"))
    saved = []
    out.mkdir(parents=True, exist_ok=True)
    for shot in shots:
        for locale, name in shot["file"].items():
            path = raw / f"{shot['raw']}-{locale}.png"
            if not path.is_file():
                continue
            if name.endswith(".png"):
                (out / name).write_bytes(path.read_bytes())
            else:
                try:
                    image = crops.cut(Image.open(path), shot["crop"], conf["crops"])
                except crops.CropError as exc:
                    print(f"{name}: {exc}")
                    continue
                (out / name).write_bytes(images.encode(image, name, conf["formats"]))
            saved.append(out / name)
    return saved


def shoot(folder: Path, names: list[str], out: Path, locales: list[str], project: bool) -> int:
    started = time.time()
    names = names or sorted(p.stem for p in (folder / "scenes").glob("*.json") if not p.stem.startswith("_"))
    if not names:
        raise SystemExit(f"{folder / 'scenes'} 에 장면이 없다. record 를 먼저 돌린다")
    # 묶음마다 폴더 하나, 이름으로 찍은 것은 out 바로 아래
    groups = {out / name: [dict(shot) for shot in BUNDLES[name]] for name in names if name in BUNDLES}
    single = [{"name": name, "file": {locale: f"{name.replace('/', '-')}-{locale}.png" for locale in locales}}
              for name in names if name not in BUNDLES]
    if single:
        groups[out] = single
    everything = [shot for shots in groups.values() for shot in shots]
    with tempfile.TemporaryDirectory(prefix="karnas-photo-shoot-") as tmp:
        play(folder, {"out": Path(tmp).as_posix(), "shots": plan(everything)}, project)
        # 결과는 게임의 말이 아니라 이번에 새로 찍힌 파일로 센다
        saved = [path for target, shots in groups.items() for path in finish(shots, Path(tmp), target)]
    wanted = [target / name for target, shots in groups.items() for shot in shots for name in shot["file"].values()]
    for path in wanted:
        print(f"{'저장' if path in saved else '실패'} {path}")
    print(f"그림 {len(wanted)}장, 실패 {len(wanted) - len(saved)}장, {time.time() - started:.1f}초")
    return 0 if len(saved) == len(wanted) else 1
