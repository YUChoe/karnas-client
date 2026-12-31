#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""방 여러 곳을 한 번에 찍는다. 서버와 게임을 한 번만 띄우고, 방마다 계정을 바꿔 들어가 찍은 뒤 한 장에 모은다.

    python tools/daily-room/batch.py --server <서버 체크아웃> --rooms " -17,6 -16,6 -15,6" --out <폴더>
    python tools/daily-room/batch.py --server <서버> --files "<방 파일 폴더>/*.json" --out <폴더> --sheet 4
    python tools/daily-room/batch.py --server <서버> --files "..." --before <지금 방.json> --out <폴더>

- `--rooms`: 서버 체크아웃에 들어 있는 방 파일의 방. 시험 DB 에 적용된 모습 그대로 찍는다
- `--files`: 아직 서버의 rooms/ 에 넣지 않은 방 파일. 모양과 글을 시험 DB 에 바로 넣는다(적용 순서를 거치지 않는다)
- `--before`: `[{"x", "y", "layout", "ko", "en"}]`. `--files` 의 방마다 이 모양과 글도 찍는다(바꾸기 전 그림).
  한 서버에서 한 방은 한 모양이라 서버를 한 번 더 띄운다. 이미 찍은 것은 건너뛴다
- `--sheet N`: 찍은 그림을 한 줄에 N 장씩 모은 `sheet.png` 를 만든다(Pillow 필요). 글은 `texts.md` 에 적는다

사진은 `<out>/<x>_<y>-<언어>.png`(음수는 m), 바꾸기 전은 `<out>/before/` 아래다. 클라이언트는 이 작업 공간의 godot 을 쓴다.
"""

import argparse
import glob
import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
RUN = HERE.parent / "capture" / "run.py"
PASSWORD = "capbatchpass01"
SIZE = 9
FONT = os.environ.get("KARNAS_SHEET_FONT", "C:/Windows/Fonts/malgun.ttf")  # 모은 그림에 글을 적는 글꼴
LETTERS = {"N": "north", "E": "east", "S": "south", "W": "west"}


def log(message: str) -> None:
    print(f"[batch] {message}", flush=True)


def name_of(room: dict) -> str:
    return f"{room['x']}_{room['y']}".replace("-", "m")


def layout_of(room: dict) -> dict:
    """방 파일 → 저장 문서. 서버 저장소 scripts/daily_room/model.py 의 build_doc 과 같다"""
    blocked, exits, props, count = [], {}, [], {}
    for r, row in enumerate(room["map"]):
        for x, ch in enumerate(row):
            if ch == "#":
                blocked.append([x, SIZE - 1 - r])
            elif ch in LETTERS:
                exits[LETTERS[ch]] = [x, SIZE - 1 - r]
    for name, x, y, *rest in room["props"]:
        key = name[:-2]
        count[key] = count.get(key, 0) + 1
        props.append({"id": f"{key}_{count[key]}", "sprite": f"prop/{name}", "cell": [x, y], "blocks": bool(rest and rest[0])})
    doc = {"version": 1, "size": [SIZE, SIZE], "floor": room["floor"], "walls": room["walls"], "exits": exits,
           "blocked": sorted(blocked), "passage": room.get("passage"), "entry": room["entry"], "props": props}
    if room.get("ground"):
        doc["ground"] = room["ground"]
    return doc


def server_rooms(server: Path, wanted: str) -> list[dict]:
    out = []
    for text in wanted.split():
        x, y = (int(v) for v in text.split(","))
        found = sorted((server / "scripts/daily_room/rooms").glob(f"[0-9]*_{x}_{y}.json"))
        if not found:
            raise SystemExit(f"서버에 ({x},{y}) 방 파일이 없다")
        out.append(json.loads(found[0].read_text(encoding="utf-8")))
    return out


def scenario(rooms: list[dict], langs: list[str], replace: bool) -> dict:
    """방마다 계정 하나. 찍고 나면 연결을 끊고 다음 계정으로 들어간다. 게임 창과 서버는 그대로다"""
    accounts, steps = [], []
    for n, room in enumerate(rooms):
        user = f"capbatch{n:03d}"
        cell = room.get("entry") or [4, 4]
        accounts.append({"username": user, "password": PASSWORD, "display_name": "촬영",
                         "room": [room["x"], room["y"]], "cell": cell, "look": {}})
        if n:
            steps += [{"reconnect": True}, {"wait_for": "login"}]
        steps += [{"locale": langs[0]}, {"login": {"username": user, "password": PASSWORD}, "show": 0.3}, {"wait_for": "baked"}]
        for lang in langs:
            if lang != langs[0]:
                steps += [{"locale": lang}, {"wait": 0.5}]
            steps.append({"shot": f"{name_of(room)}-{lang}"})
    setup: dict = {"accounts": accounts}
    if replace:
        setup["layouts"] = [{"room": [r["x"], r["y"]], "layout": r.get("layout") or layout_of(r),
                             "text": {k: (r.get("text") or r)[k] for k in ("ko", "en")}} for r in rooms]
    return {"description": f"방 {len(rooms)}곳 이어 찍기", "locale": langs[0], "window": [1280, 720], "time_of_day": "day",
            "settle": 0.3, "timeout": 60 + 12 * len(rooms) * len(langs), "setup": setup, "steps": steps}


def shoot(server: str, rooms: list[dict], langs: list[str], out: Path, replace: bool) -> bool:
    out.mkdir(parents=True, exist_ok=True)
    started = time.monotonic()
    with tempfile.TemporaryDirectory(prefix="karnas-batch-shot-") as tmp:
        path = Path(tmp) / "batch.json"
        path.write_text(json.dumps(scenario(rooms, langs, replace), ensure_ascii=False), encoding="utf-8")
        # 가입 알림(Discord)은 보내지 않는다
        env = {k: v for k, v in os.environ.items() if not k.startswith("DISCORD")} | {"PYTHONIOENCODING": "utf-8"}
        code = subprocess.run([sys.executable, str(RUN), "--server", server, "--scenario", str(path), "--out", str(out)],
                              env=env, check=False).returncode
    missing = [name_of(r) for r in rooms for lang in langs if not (out / f"{name_of(r)}-{lang}.png").is_file()]
    spent = time.monotonic() - started
    log(f"{out.name}: 방 {len(rooms)}곳 {spent:.0f}초(방마다 {spent / len(rooms):.1f}초), 종료 코드 {code}, 못 찍은 것 {missing}")
    return code == 0 and not missing


def wrap(draw, text: str, font, width: int) -> list[str]:
    lines, line = [], ""
    for word in text.split(" "):
        longer = f"{line} {word}".strip()
        if draw.textlength(longer, font=font) > width and line:
            lines.append(line)
            line = word
        else:
            line = longer
    return [*lines, line]


def sheet(out: Path, rooms: list[dict], lang: str, columns: int, width: int = 640) -> Path:
    """방마다 위에 바꾸기 전, 아래에 바꾼 뒤의 방 그림을 놓고 그 밑에 글을 읽을 크기로 적는다"""
    from PIL import Image, ImageDraw, ImageFont

    crop = (72, 68, 1020, 520)  # 게임 화면에서 방이 그려지는 곳(1280x720)
    height = width * (crop[3] - crop[1]) // (crop[2] - crop[0])
    font, small = (ImageFont.truetype(FONT, size) for size in (17, 15))
    folders = [out / "before", out] if (out / "before").is_dir() else [out]
    probe = ImageDraw.Draw(Image.new("RGB", (1, 1)))
    texts = {name_of(r): wrap(probe, r["text"][lang], font, width - 24) for r in rooms}
    words = 34 + 25 * max(map(len, texts.values()))
    tall = len(folders) * (height + 4) + words
    page = Image.new("RGB", (columns * width, -(-len(rooms) // columns) * tall), "#1b1815")
    draw = ImageDraw.Draw(page)
    for n, room in enumerate(rooms):
        left, top = n % columns * width, n // columns * tall
        for k, folder in enumerate(folders):
            with Image.open(folder / f"{name_of(room)}-{lang}.png") as shot:
                page.paste(shot.convert("RGB").crop(crop).resize((width - 4, height), Image.LANCZOS), (left, top + k * (height + 4)))
            if len(folders) == 2:
                draw.text((left + 10, top + k * (height + 4) + 6), ("지금", "새 모습")[k], font=font, fill="#f2c14e")
        base = top + len(folders) * (height + 4)
        draw.text((left + 10, base + 4), f"({room['x']},{room['y']}) {room['label']}", font=small, fill="#f2c14e")
        for k, line in enumerate(texts[name_of(room)]):
            draw.text((left + 10, base + 28 + 25 * k), line, font=font, fill="#e8dcc8")
    path = out / "sheet.png"
    page.save(path)
    return path


def main() -> int:
    parser = argparse.ArgumentParser(description="방 여러 곳을 서버와 게임 한 번으로 찍어 한 장에 모은다")
    parser.add_argument("--server", required=True, help="서버 체크아웃 폴더")
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--rooms", help='서버에 든 방 파일의 좌표. 빈칸으로 나눈다(" -17,6 -16,6")')
    source.add_argument("--files", help="방 파일들(글로브)")
    parser.add_argument("--before", type=Path, help="바꾸기 전 모양과 글(JSON)")
    parser.add_argument("--lang", default="ko", help="찍을 언어. 쉼표로 나눈다(기본 ko)")
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--sheet", type=int, default=0, metavar="N", help="한 줄에 N 장씩 모은 sheet.png")
    parser.add_argument("--sheet-only", action="store_true", help="다시 찍지 않고 --out 의 그림으로 sheet.png 만 만든다")
    args = parser.parse_args()
    langs, out = args.lang.split(","), args.out.resolve()
    if args.rooms:
        rooms = server_rooms(Path(args.server), args.rooms)
    else:
        rooms = [json.loads(Path(p).read_text(encoding="utf-8")) for p in sorted(glob.glob(args.files))]
    if not rooms:
        raise SystemExit("찍을 방이 없다")
    if args.sheet_only:
        print(sheet(out, rooms, langs[0], args.sheet or 3))
        return 0
    ok = shoot(args.server, rooms, langs, out, bool(args.files))
    if args.before:
        old = {(r["x"], r["y"]): r for r in json.loads(args.before.read_text(encoding="utf-8"))}
        # 바꾸기 전 모습은 바뀌지 않으므로 이미 찍은 것은 다시 찍지 않는다
        todo = [old[(r["x"], r["y"])] for r in rooms if not (out / "before" / f"{name_of(r)}-{langs[0]}.png").is_file()]
        if todo:
            ok &= shoot(args.server, todo, langs[:1], out / "before", True)
    (out / "texts.md").write_text("".join(f"## ({r['x']},{r['y']}) {r['label']}\n\n{r['text']['ko']}\n\n{r['text']['en']}\n\n" for r in rooms),
                                  encoding="utf-8", newline="\n")
    if args.sheet and ok:
        print(sheet(out, rooms, langs[0], args.sheet))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
