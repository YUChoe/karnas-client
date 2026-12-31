#!/usr/bin/env python3
"""동굴 벽, 앞턱, 굴 입구, 벽 새김, 암반 바닥, 석순 그림을 굽는다(Blender 헤드리스, 외부 모델 없음).

    BLENDER_BIN=<blender 실행 파일> python tools/prop-render/cave_build.py [--only rockWall,stalagmite] [--out <폴더>]

결과는 godot/assets/den/ 의 `rock*`, `stalagmite` 다. 조각 이름은 클라이언트의 `RockWalls` 와 같다.
- rockWall<왼쪽 끝><오른쪽 끝><변형>_<S|E>: 뒤쪽 벽. 끝은 꼭짓점 종류 0..2 와 벽이 끝나는 3 이다
- rockMouth<왼쪽 끝><오른쪽 끝>_<S|E>: 굴 입구. 끝은 0 또는 3
- rockCarving<0..2>_<S|E>: 벽 새김이 걸친 세 칸
- rockLedge<왼쪽 끝><오른쪽 끝>_<N|W>: 앞턱. 끝은 0..3 과 뒤쪽 벽의 끝과 만나 둥글게 닫히는 4 다. 칸 중심이 그림 아래에서 96px 위다
- rockFloor<동><북>_S: 바닥. 5칸마다 되풀이한다
같은 Blender 판이면 같은 그림이 나온다.
"""

import argparse
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
OUT = HERE.parent.parent / "godot" / "assets" / "den"
BLENDER = os.environ.get("BLENDER_BIN", "blender")
END = 3
CAP = 4
KINDS = (0, 1, 2, END)
LEDGE_KINDS = KINDS + (CAP,)
VARIANTS = 2
FLOOR_CELLS = 5
# 파일 방향 글자 → 칸의 변(`WallSets` 의 줄 방향과 같다)
BACK = {"S": "n", "E": "w"}
FRONT = {"N": "s", "W": "e"}


def jobs():
    result = []
    for letter, edge in BACK.items():
        wall = {"kind": "wall", "edge": edge, "height": 384, "foot": 48}
        for a in KINDS:
            for b in KINDS:
                for v in range(1 if END in (a, b) else VARIANTS):
                    result.append(dict(wall, name="rockWall%d%d%d_%s" % (a, b, v, letter), ends=[a, b],
                                       seed=1 + a * 9 + b * 3 + v * 40))
        for a in (0, END):
            for b in (0, END):
                result.append(dict(wall, name="rockMouth%d%d_%s" % (a, b, letter), ends=[a, b], seed=200 + a + 2 * b,
                                   door=True))
        for part in range(3):
            result.append(dict(wall, name="rockCarving%d_%s" % (part, letter), ends=[0, 0], seed=300, carve=part))
    for letter, edge in FRONT.items():
        for a in LEDGE_KINDS:
            for b in LEDGE_KINDS:
                result.append({"kind": "ledge", "edge": edge, "height": 192, "foot": 96, "ends": [a, b],
                               "seed": 400 + a * 5 + b + 25 * (CAP in (a, b)), "name": "rockLedge%d%d_%s" % (a, b, letter)})
    # 바닥은 다섯 칸 사방을 한 장으로 구워 칸마다 자른다
    side = FLOOR_CELLS + 1
    result.append({"kind": "floor", "width": side, "height": 96 * side, "foot": 48 * side, "name": "rockFloor"})
    for name, letter in (("a", "S"), ("b", "E"), ("c", "N")):
        result.append({"kind": "stalagmite", "name": "stalagmite_%s" % letter, "height": 384, "foot": 48, "shape": name})
    return result


def finish(raw, job):
    """줄이고 잘라 (파일 이름, 그림) 목록으로."""
    image = Image.open(raw).convert("RGBA")
    image = image.resize((image.width // 2, image.height // 2), Image.BOX)
    w, h = image.size
    if job["kind"] == "stalagmite":
        return [(job["name"], image)]
    if job["kind"] == "floor":
        tiles = []
        for i in range(FLOOR_CELLS):
            for j in range(FLOOR_CELLS):
                x, y = w // 2 + (i + j - FLOOR_CELLS + 1) * 96, h // 2 + (i - j) * 48
                tile = image.crop((x - 96, y - 80, x + 96, y + 48))
                # 옆 칸과 두 px 겹친다. 무늬가 이어져 있어 겹친 자리가 보이지 않는다
                tiles.append(("rockFloor%d%d_S" % (i, j), masked(tile, [(96, 29), (195, 80), (96, 131), (-4, 80)])))
        return tiles
    left, right = (w // 2 - 1, w) if job["edge"] in "ne" else (0, w // 2)
    fade_shadow(image, job)
    return [(job["name"], masked(image, [(left, 0), (right, 0), (right, h), (left, h)]))]


# 바위가 바닥에 드리운 그림자가 이만큼(px) 떨어지면 사라진다. 그림 끝에서 뚝 끊기지 않게 한다
SHADOW_REACH = 34
SOLID = 215


def fade_shadow(image, job):
    """바위 밑 그림자(반투명)를 칸 변에서 멀어질수록 옅게 한다."""
    w, h = image.size
    alpha = image.getchannel("A")
    px = alpha.load()
    centre = h - job["foot"]
    # 변의 화면 기울기와 가운데 높이: 북 변은 위 → 오른쪽, 서 변은 왼쪽 → 위, 남 변은 왼쪽 → 아래, 동 변은 아래 → 오른쪽
    slope, base = {"n": (0.5, -48), "w": (-0.5, -48), "s": (0.5, 48), "e": (-0.5, 48)}[job["edge"]]
    for x in range(w):
        line = centre + base + slope * (x - w / 2)
        for y in range(h):
            a = px[x, y]
            if 0 < a < SOLID:
                k = max(0.0, 1 - abs(y - line) / SHADOW_REACH)
                px[x, y] = int(a * min(1.0, k * 1.6)) if y > line - 60 or job["kind"] == "ledge" else a
    image.putalpha(alpha)


def masked(image, points):
    mask = Image.new("L", image.size, 0)
    ImageDraw.Draw(mask).polygon(points, fill=255)
    return Image.composite(image, Image.new("RGBA", image.size), mask)


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--only", default="", help="이름 앞부분(쉼표로 여럿)")
    parser.add_argument("--out", type=Path, default=OUT)
    args = parser.parse_args()
    heads = tuple(n for n in args.only.split(",") if n)
    todo = [job for job in jobs() if not heads or job["name"].startswith(heads)]
    args.out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as name:
        tmp = Path(name)
        for job in todo:
            job["out"] = str(tmp / (job["name"] + ".png"))
        specs = [dict(job, name=job.get("shape", job["name"])) for job in todo]
        (tmp / "jobs.json").write_text(json.dumps(specs), encoding="utf-8")
        log = tmp / "render.log"
        with open(log, "w", encoding="utf-8") as f:
            done = subprocess.run([BLENDER, "-b", "--factory-startup", "--python-exit-code", "1", "-P", str(HERE / "cave_render.py"),
                                   "--", str(tmp / "jobs.json")],
                                  stdout=f, stderr=subprocess.STDOUT)
        if done.returncode != 0 or not all(Path(job["out"]).exists() for job in todo):
            print(log.read_text(encoding="utf-8", errors="replace")[-3000:])
            return 1
        print("".join(line for line in open(log, encoding="utf-8", errors="replace") if line.startswith("done")))
        for job in todo:
            for name, image in finish(job["out"], job):
                image.save(args.out / (name + ".png"), optimize=True)
    print("%d 장을 %s 에 구웠습니다" % (len(todo), args.out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
