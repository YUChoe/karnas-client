# -*- coding: utf-8 -*-
"""캡처 PNG 를 랜딩 이미지로 만든다(자르기 → webp/jpg)와 전후 대조표.

형식은 확장자로 정한다. 품질은 scenes.json 의 `formats`(webp quality 82, og jpg 88)다.
"""

import hashlib
import io
from pathlib import Path
from typing import Any

from PIL import Image, ImageDraw, ImageFont

import crops

THUMB = 420
LABEL = 26


def encode(image: Image.Image, name: str, formats: dict[str, Any]) -> bytes:
    buf = io.BytesIO()
    if name.endswith(".webp"):
        image.save(buf, "WEBP", quality=formats["webp"]["quality"], method=6)
    elif name.endswith(".jpg"):
        image.save(buf, "JPEG", quality=formats["jpg"]["quality"], optimize=True, progressive=True)
    else:
        raise ValueError(f"모르는 형식: {name}")
    return buf.getvalue()


def build(conf: dict[str, Any], scenes: list[dict[str, Any]], raw: Path, done: set[str]) -> tuple[dict[str, bytes], list[str]]:
    """({출력 파일 이름: 내용}, 자르지 못한 것). 캡처가 없는 장면(실패)은 건너뛴다"""
    files: dict[str, bytes] = {}
    failures: list[str] = []
    for scene in scenes:
        if scene["name"] not in done:
            continue
        for out in scene.get("outputs", []):
            for locale, name in out["file"].items():
                try:
                    image = crops.cut(Image.open(raw / f"{out['shot']}-{locale}.png"), out["crop"], conf["crops"])
                except crops.CropError as exc:
                    failures.append(f"FAIL {name}: {exc}")
                    continue
                files[name] = encode(image, name, conf["formats"])
    return files, failures


def write(site_img: Path, files: dict[str, bytes]) -> tuple[list[str], dict[str, bytes | None]]:
    """웹사이트 public/img 에 쓴다. (바뀐 파일 이름, 쓰기 전 내용)"""
    before: dict[str, bytes | None] = {}
    changed: list[str] = []
    for name, data in sorted(files.items()):
        path = site_img / name
        old = path.read_bytes() if path.exists() else None
        before[name] = old
        if old is None or hashlib.sha256(old).digest() != hashlib.sha256(data).digest():
            path.write_bytes(data)
            changed.append(name)
    return changed, before


def _thumb(data: bytes | None) -> Image.Image:
    if data is None:
        return Image.new("RGB", (THUMB, THUMB // 2), (60, 60, 60))
    image = Image.open(io.BytesIO(data)).convert("RGB")
    return image.resize((THUMB, max(1, round(image.height * THUMB / image.width))))


def contact_sheet(path: Path, files: dict[str, bytes], before: dict[str, bytes | None], changed: list[str]) -> None:
    """한 줄에 파일 하나: 왼쪽 전, 오른쪽 후"""
    rows = []
    for name in sorted(files):
        rows.append((name, _thumb(before.get(name)), _thumb(files[name])))
    height = sum(LABEL + max(a.height, b.height) + 8 for _, a, b in rows) + LABEL
    sheet = Image.new("RGB", (THUMB * 2 + 24, height), (24, 22, 20))
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default(size=16)
    draw.text((8, 4), "before", fill=(200, 200, 200), font=font)
    draw.text((THUMB + 16, 4), "after", fill=(200, 200, 200), font=font)
    y = LABEL
    for name, a, b in rows:
        state = "changed" if name in changed else "same"
        draw.text((8, y + 4), f"{name}  ({state})", fill=(240, 200, 120) if state == "changed" else (160, 160, 160),
                  font=font)
        y += LABEL
        sheet.paste(a, (8, y))
        sheet.paste(b, (THUMB + 16, y))
        y += max(a.height, b.height) + 8
    sheet.save(path)
