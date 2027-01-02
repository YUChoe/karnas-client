# -*- coding: utf-8 -*-
"""자르는 자리. scenes.json 의 `crops` 에 적힌 이름은 그 숫자대로, 대화 창의 칸(`PARTS`)은 찍은 그림에서 찾아 자른다.

대화 창은 판마다 자리와 나누는 방향(위아래, 좌우)이 바뀌므로 숫자로 두지 않는다. 창의 바탕색과 칸 사이의 줄로 찾고,
찾지 못하면 그 그림을 실패로 둔다.
"""

from typing import Any

from PIL import Image

Box = tuple[int, int, int, int]

# 창 전체, 얼굴과 대사, 선택지
PARTS = ("dialogue", "dialogue-speech", "dialogue-replies")
# 창의 바탕과 구분선의 색(godot/resources/theme/theme.tres 로 그린 결과)
PANEL = (43, 36, 29)
LINE = (128, 128, 128)
# 한 줄에 이만큼 이어지면 창이나 구분선으로 본다(글자와 단추보다 길다)
SPAN = 200
# 선택지 그림의 폭. 휴대폰에서 글자가 읽히는 크기로 남게 오른쪽의 빈 곳을 자른다
REPLIES_WIDTH = 358


class CropError(ValueError):
    pass


def dialogue_boxes(image: Image.Image) -> dict[str, Box]:
    """대화 창이 열린 화면 → {PARTS 의 이름: 자리}"""
    width, height = image.size
    pixels = image.load()
    rows = [[pixels[x, y] for x in range(width)] for y in range(height)]
    columns = list(zip(*rows))
    xs = [x for x, column in enumerate(columns) if column.count(PANEL) >= SPAN]
    ys = [y for y, row in enumerate(rows) if row.count(PANEL) >= SPAN]
    if not xs or not ys:
        raise CropError("대화 창을 찾지 못했다")
    # 바탕 바깥의 테두리 1 화소까지
    left, top, right, bottom = xs[0] - 1, ys[0] - 1, xs[-1] + 2, ys[-1] + 2

    # 세로줄이 있으면 오른쪽이 선택지, 없으면 아래쪽이 선택지다. 선택지는 그쪽의 마지막 가로줄 아래에 있다
    split = next((x for x in range(left, right) if columns[x][top:bottom].count(LINE) >= SPAN), None)
    side = left if split is None else split + 1
    lines = [y for y in range(top, bottom) if rows[y][side:right].count(LINE) >= SPAN]
    if not lines:
        raise CropError("대화 창에서 선택지 위의 구분선을 찾지 못했다")
    line = lines[-1]
    speech = (left, top, right, line + 1) if split is None else (left, top, split, bottom)

    start = rows[line].index(LINE, side)
    drawn = [y for y in range(line + 1, bottom - 2) if any(color != PANEL for color in rows[y][start:start + REPLIES_WIDTH])]
    if not drawn:
        raise CropError("대화 창에 선택지가 없다")
    # 구분선과 첫 선택지 사이의 틈만큼 왼쪽과 아래에도 둔다
    gap = drawn[0] - (line + 1)
    replies = (start - gap, line + 1, min(start - gap + REPLIES_WIDTH, right), min(bottom, drawn[-1] + 1 + gap))
    return dict(zip(PARTS, ((left, top, right, bottom), speech, replies)))


def cut(image: Image.Image, name: str, crops: dict[str, Any]) -> Image.Image:
    image = image.convert("RGB")
    return image.crop(dialogue_boxes(image)[name] if name in PARTS else tuple(crops[name]))
