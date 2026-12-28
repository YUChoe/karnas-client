#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""하루 한 방 캡처 한 줄: 방 하나를 한국어·영어 1장씩 찍는다(1280x720, 낮).

    python tools/daily-room/shot.py --server C:/path/to/karnas-server-checkout --room -3,-1
    python tools/daily-room/shot.py --server <서버> --room 0,-1 --out C:/some/folder

하는 일
 1. 서버 체크아웃의 scripts/daily_room/rooms/*_<x>_<y>.json 에서 진입 칸을 읽어 캡처 시나리오를 만든다
    (계정 한 개, 외형 look {} 로 만들기 화면을 건너뛴다, 로그인 → 사진 ko → 언어만 en → 사진 en)
 2. 이미 임포트한 고정 클라이언트 체크아웃(기본 C:/Users/USER/karnas-dev/client-mvp, 저장소 밖)에서
    tools/capture/run.py 를 돌린다. 없으면 이 저장소의 origin/mvp 로 한 번 만들고 임포트한다(몇 분).
    있으면 깨끗할 때만 origin/mvp 로 맞춘다(`--no-update` 로 끈다). HEAD 가 가져오기를 마친 커밋과 다르면 가져오기를 한 번 돌린다
 3. 서버·게이트웨이·시험 DB·계정은 capture/run.py 가 임시로 만들고 지운다. 운영 서버·DB 는 건드리지 않는다

서버 체크아웃에 적용 계획(scripts/rehearse/plan.json 의 daily_room)이 들어 있어야 시험 DB 에 방 모양이 들어간다.
랜딩 스크린샷 도구(tools/landing-shots)와 같은 캡처 부품(tools/capture/run.py)을 쓴다.
"""

import argparse
import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
DEFAULT_FIXED = "C:/Users/USER/karnas-dev/client-mvp"
DEFAULT_OUT = Path(os.environ.get("LOCALAPPDATA", tempfile.gettempdir())) / "karnas" / "daily-room-shots"
GODOT = os.environ.get("GODOT_BIN", "C:/Users/USER/Documents/Godot_v4.7.1-stable_win64/Godot_v4.7.1-stable_win64_console.exe")
PASSWORD = "capdailypass01"
IMPORTED_MARK = "daily-room-imported"  # 고정 체크아웃의 godot/.godot 안. 가져오기를 마친 커밋


def log(message: str) -> None:
    print(f"[daily-room] {message}", flush=True)


def git(repo: Path, *args: str, check: bool = True) -> str:
    done = subprocess.run(["git", "-C", str(repo), *args], capture_output=True, text=True, encoding="utf-8", check=False)
    if check and done.returncode != 0:
        raise SystemExit(f"git {' '.join(args)} 실패({repo}): {done.stderr.strip()}")
    return done.stdout.strip()


def godot_import(path: Path) -> None:
    """Godot 가져오기를 한 번 돌리고, 마친 커밋을 godot/.godot 에 적는다(그림이 바뀐 커밋으로 옮긴 뒤 첫 캡처가 틀리지 않게).
    성공은 종료 코드 0 으로 가린다(Godot 4.7.1 은 가져오기를 마치면 0 을 낸다). 캐시 파일은 전에 가져온 체크아웃에 늘 있어
    이번 성공의 표시가 못 된다. 실패하면 기록을 지운 채 멈추므로 다음 실행이 다시 가져온다"""
    mark = path / "godot" / ".godot" / IMPORTED_MARK
    mark.unlink(missing_ok=True)
    started = time.monotonic()
    try:
        done = subprocess.run([GODOT, "--headless", "--path", str(path / "godot"), "--import"], capture_output=True,
                              text=True, encoding="utf-8", errors="replace", timeout=900, check=False)
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise SystemExit(f"Godot 임포트 실패: {path}/godot ({exc}). GODOT_BIN 을 확인한다") from exc
    if done.returncode != 0:
        tail = (done.stderr or done.stdout or "").strip()[-500:]
        raise SystemExit(f"Godot 임포트 실패(종료 코드 {done.returncode}): {path}/godot\n{tail}")
    if not (path / "godot" / ".godot" / "global_script_class_cache.cfg").exists():
        raise SystemExit(f"Godot 임포트 실패: {path}/godot 에 global_script_class_cache.cfg 가 없다(GODOT_BIN 을 확인한다)")
    mark.write_text(git(path, "rev-parse", "HEAD") + "\n", encoding="utf-8")
    log(f"임포트 {time.monotonic() - started:.0f}초")


def fixed_checkout(path: Path, update: bool) -> Path:
    """임포트가 끝난 고정 체크아웃. 없을 때만 만들고, 깨끗하면 origin/mvp 로 맞춘다.
    가져오기를 마친 커밋(godot/.godot/daily-room-imported)과 HEAD 가 다르면 가져오기를 한 번 돌린다"""
    if not (path / "godot" / "project.godot").exists():
        log(f"고정 클라이언트 체크아웃이 없다. {path} 에 origin/mvp 로 만들고 임포트한다(처음 한 번)")
        git(REPO, "fetch", "-q", "origin")
        path.parent.mkdir(parents=True, exist_ok=True)
        git(REPO, "worktree", "add", "--detach", "-q", str(path), "origin/mvp")
        godot_import(path)
        return path
    if update:
        git(path, "fetch", "-q", "origin", check=False)
        clean = not git(path, "status", "--porcelain", "--untracked-files=no")
        if clean and git(path, "rev-parse", "HEAD") != git(path, "rev-parse", "origin/mvp"):
            git(path, "checkout", "-q", "--detach", "origin/mvp")
            log(f"고정 체크아웃을 origin/mvp {git(path, 'rev-parse', '--short', 'HEAD')} 로 맞췄다")
    mark = path / "godot" / ".godot" / IMPORTED_MARK
    done = mark.read_text(encoding="utf-8").strip() if mark.is_file() else ""
    if done != git(path, "rev-parse", "HEAD"):
        log(f"가져오기를 마친 커밋({done[:7] or '기록 없음'})과 HEAD 가 달라 Godot 가져오기를 돌린다")
        godot_import(path)
    return path


def entry_cell(server: Path, x: int, y: int) -> list[int]:
    """서버 방 파일의 진입 칸. 방 파일이 없으면 가운데 칸"""
    for path in (server / "scripts" / "daily_room" / "rooms").glob(f"[0-9]*_{x}_{y}.json"):
        return list(json.loads(path.read_text(encoding="utf-8"))["entry"])
    log(f"서버에 ({x},{y}) 방 파일이 없다. 진입 칸을 [4, 4] 로 둔다")
    return [4, 4]


def scenario(x: int, y: int, cell: list[int]) -> dict:
    name = f"room_{x}_{y}".replace("-", "m")
    return {
        "description": f"하루 한 방 캡처 ({x},{y})",
        "locale": "ko", "window": [1280, 720], "time_of_day": "day", "settle": 1.5,
        "setup": {"accounts": [{"username": "capdaily01", "password": PASSWORD, "display_name": "촬영",
                                "room": [x, y], "cell": cell, "look": {}}]},
        "steps": [
            {"login": {"username": "capdaily01", "password": PASSWORD}},
            {"wait": 2.5}, {"shot": f"{name}-ko"},
            {"locale": "en"}, {"wait": 1.5}, {"shot": f"{name}-en"},
        ],
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="하루 한 방 캡처: 방 하나를 ko·en 1장씩")
    parser.add_argument("--server", required=True, help="서버 체크아웃 폴더(또는 capture/run.py 가 받는 커밋·브랜치)")
    parser.add_argument("--room", required=True, help="방 좌표 x,y (예: -3,-1)")
    parser.add_argument("--out", type=Path, help=f"PNG 를 둘 폴더(기본 {DEFAULT_OUT}/<x>_<y>)")
    parser.add_argument("--client", type=Path, default=Path(os.environ.get("KARNAS_CLIENT_FIXED", DEFAULT_FIXED)),
                        help="고정 클라이언트 체크아웃(임포트 끝난 것)")
    parser.add_argument("--no-update", action="store_true", help="고정 체크아웃을 origin/mvp 로 맞추지 않는다")
    args = parser.parse_args()
    try:
        x, y = (int(v) for v in args.room.split(","))
    except ValueError:
        parser.error("--room 은 x,y 정수 (예: -3,-1)")
    started = time.monotonic()
    client = fixed_checkout(args.client, not args.no_update)
    server = Path(args.server)
    cell = entry_cell(server, x, y) if server.is_dir() else [4, 4]
    out = (args.out or DEFAULT_OUT / f"{x}_{y}").resolve()
    out.mkdir(parents=True, exist_ok=True)
    for old in out.glob("room_*-*.png"):
        old.unlink()
    with tempfile.TemporaryDirectory(prefix="karnas-daily-shot-") as tmp:
        path = Path(tmp) / "scenario.json"
        path.write_text(json.dumps(scenario(x, y, cell), ensure_ascii=False, indent=1), encoding="utf-8")
        # 가입 알림(Discord)은 보내지 않는다
        env = {k: v for k, v in os.environ.items() if not k.startswith("DISCORD")} | {"PYTHONIOENCODING": "utf-8"}
        code = subprocess.run([sys.executable, str(client / "tools" / "capture" / "run.py"), "--server", str(args.server),
                               "--scenario", str(path), "--out", str(out)], env=env, check=False).returncode
    shots = sorted(out.glob(f"room_{x}_{y}".replace("-", "m") + "-*.png"))
    log(f"끝 {time.monotonic() - started:.0f}초, 종료 코드 {code}")
    for shot in shots:
        print(shot)
    return 0 if code == 0 and len(shots) == 2 else 1


if __name__ == "__main__":
    sys.exit(main())
