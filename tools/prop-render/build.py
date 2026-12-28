#!/usr/bin/env python3
"""3D 모델 팩에서 방 사물 그림을 굽는다(Blender 헤드리스).

    python tools/prop-render/build.py --src <받은 팩 폴더> [--only <이름>,...] [--preview <png>]
    BLENDER_BIN=<blender 실행 파일> python tools/prop-render/build.py ...   # PATH 에 blender 가 없을 때
<src> 아래에 팩별로 압축을 푼 폴더가 있어야 한다(아래 `ITEMS` 의 경로).
- kenney/<키트>/x/...  : OpenGameArt 의 Kenney 3D 키트 zip 을 푼 것
- polyhaven/<모델>/... : Poly Haven 1k glTF

결과는 godot/assets/<폴더>/<이름>_<N|E|S|W>.png(192x384, 미니어처와 같은 규격)다.
Kenney 3D 키트는 색표를 미니어처 색으로 바꾸고(`recolour.py`) 잔 무늬를 얹는다.
같은 Blender 판·입력이면 같은 그림이 나온다.
"""

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageEnhance

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
ASSETS = ROOT / "godot" / "assets"
BLENDER = os.environ.get("BLENDER_BIN", "blender")
TARGET = (192, 384)

# 이름 → 원본, 굽는 배율(1 단위 = 칸 한 변, 미니어처 세계는 칸 한 변 약 2.5m), 손질
# kenney: 키트, 모델 / polyhaven: 모델(실제 크기 m 라 0.4 가 미니어처 크기)
# saturation: 구운 뒤 채도 배율(Poly Haven 사진 질감은 미니어처보다 색이 옅다)
ITEMS = {
    "bucket": {"dir": "polyhaven", "model": "wooden_bucket_01", "scale": 0.4, "saturation": 1.25},
    "firePit": {"dir": "polyhaven", "model": "stone_fire_pit", "scale": 0.4, "saturation": 1.15},
    "jar": {"dir": "kenney3d", "kit": "mini-dungeon", "model": "pot", "scale": 0.6, "grain": 0.4},
    "cart": {"dir": "kenney3d", "kit": "fantasy-town-kit", "model": "cart", "scale": 0.55, "grain": 0.4},
    "cartWheel": {"dir": "kenney3d", "kit": "fantasy-town-kit", "model": "wheel", "scale": 0.7, "grain": 0.4},
    "bedroll": {"dir": "kenney3d", "kit": "survival-kit", "model": "bedroll", "scale": 1.1, "grain": 0.4,
                "saturation": 0.6},
}


def source_of(item, src, tmp):
    if item["dir"] == "polyhaven":
        return src / "polyhaven" / item["model"] / (item["model"] + ".gltf")
    kit = src / "kenney" / item["kit"] / "x" / "Models" / "GLB format"
    out = tmp / item["kit"]
    if not out.exists():
        (out / "Textures").mkdir(parents=True)
        for png in (kit / "Textures").glob("*.png"):
            subprocess.run([sys.executable, str(HERE / "recolour.py"), str(png), str(out / "Textures" / png.name)],
                           check=True)
    glb = out / (item["model"] + ".glb")
    shutil.copy(kit / glb.name, glb)
    return glb


def finish(raw, dest, item):
    image = Image.open(raw).convert("RGBA")
    if item.get("saturation"):
        alpha = image.getchannel("A")
        image = ImageEnhance.Color(image.convert("RGB")).enhance(item["saturation"]).convert("RGBA")
        image.putalpha(alpha)
    dest.parent.mkdir(parents=True, exist_ok=True)
    image.resize(TARGET, Image.LANCZOS).save(dest, optimize=True)


def preview(names, path):
    """미니어처 Dungeon 돌 바닥 위에 네 방향을 한 줄씩 놓는다."""
    floor = Image.open(ASSETS / "kenney" / "dungeon" / "stone_S.png").convert("RGBA")
    sheet = Image.new("RGBA", (TARGET[0] * 4, 230 * len(names)), (58, 58, 68, 255))
    for row, name in enumerate(names):
        folder = ASSETS / ITEMS[name]["dir"]
        for col, letter in enumerate("NESW"):
            cell = floor.copy()
            cell.alpha_composite(Image.open(folder / ("%s_%s.png" % (name, letter))).convert("RGBA"))
            sheet.alpha_composite(cell.crop((0, 154, 192, 384)), (col * TARGET[0], row * 230))
    sheet.save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--src", required=True, type=Path)
    parser.add_argument("--only", default="")
    parser.add_argument("--preview", type=Path)
    args = parser.parse_args()
    names = [n for n in args.only.split(",") if n] or list(ITEMS)
    with tempfile.TemporaryDirectory() as tmp_name:
        tmp = Path(tmp_name)
        jobs = []
        for name in names:
            item = ITEMS[name]
            jobs.append({"glb": str(source_of(item, args.src, tmp)), "out": str(tmp / name),
                         "scale": item["scale"], "grain": item.get("grain", 0)})
        (tmp / "jobs.json").write_text(json.dumps(jobs), encoding="utf-8")
        log = tmp / "render.log"
        with open(log, "w", encoding="utf-8") as f:
            done = subprocess.run([BLENDER, "-b", "--factory-startup", "-P", str(HERE / "render.py"), "--",
                                   str(tmp / "jobs.json")], stdout=f, stderr=subprocess.STDOUT)
        if done.returncode != 0:
            print(log.read_text(encoding="utf-8", errors="replace")[-3000:])
            return 1
        for name in names:
            for letter in "NESW":
                finish(tmp / ("%s_%s.png" % (name, letter)),
                       ASSETS / ITEMS[name]["dir"] / ("%s_%s.png" % (name, letter)), ITEMS[name])
            print("그림", ITEMS[name]["dir"], name)
    if args.preview:
        preview(names, args.preview)
    return 0


if __name__ == "__main__":
    sys.exit(main())
