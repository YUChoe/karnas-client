# -*- coding: utf-8 -*-
"""명령으로 찍기: 게임을 포토 폴더의 `open.json`(game: 실행 파일, args: 실행 인자)대로 띄우고 끝날 때까지 기다린다.

실행 인자는 화면과 오류문에 적지 않는다.
"""

import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "capture"))

import run  # noqa: E402

TIMEOUT = 300
PROJECT = Path(__file__).resolve().parents[2] / "godot"


def shoot(folder: Path, names: list[str], out: Path, locales: list[str], project: bool) -> int:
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
    names = names or sorted(p.stem for p in (folder / "scenes").glob("*.json") if not p.stem.startswith("_"))
    if not names:
        raise SystemExit(f"{folder / 'scenes'} 에 장면이 없다. record 를 먼저 돌린다")
    out = out.expanduser().resolve()
    request = {"names": names, "out": out.as_posix(), "locales": locales}
    env = {**os.environ, "KARNAS_PHOTO_DIR": str(folder), "KARNAS_PHOTO_SHOOT": json.dumps(request)}
    started = time.time()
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
    # 결과는 게임의 말이 아니라 이번에 새로 쓴 파일로 센다
    failed = 0
    for name in names:
        for locale in locales:
            path = out / f"{name.replace('/', '-')}-{locale}.png"
            ok = path.is_file() and path.stat().st_mtime >= started - 1
            failed += not ok
            print(f"{'저장' if ok else '실패'} {path}")
    print(f"그림 {len(names) * len(locales)}장, 실패 {failed}장, {time.time() - started:.1f}초")
    return 1 if failed else 0
