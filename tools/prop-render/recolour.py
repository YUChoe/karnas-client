"""Kenney 3D 키트 색표(colormap.png)를 미니어처 팩의 색에 가깝게 바꾼다.

Kenney 3D 키트(2.0 판)는 512x512 색표 하나를 모든 모델이 나눠 쓴다. 나무가 주황, 쇠가 연보라다.
미니어처 팩은 갈색 나무·회색 쇠라 채도와 밝기를 낮추고, 연보라(쇠·돌)는 회색으로 뺀다.

    python recolour.py <원본 colormap.png> <결과 png>
"""

import colorsys
import sys

# 쇠·돌의 연보라 색상 범위(도)
STEEL_HUE = (200, 260)


def shift(rgb):
    r, g, b = (c / 255 for c in rgb[:3])
    h, s, v = colorsys.rgb_to_hsv(r, g, b)
    deg = h * 360
    if STEEL_HUE[0] <= deg <= STEEL_HUE[1] and s < 0.35:
        s *= 0.12
        v *= 0.55
    elif deg < 45 or deg > 340:
        # 나무·흙: 주황을 갈색으로
        h = 26 / 360
        s = min(1.0, s * 0.95 + 0.08)
        v *= 0.62
    else:
        s *= 0.55
        v *= 0.72
    r, g, b = colorsys.hsv_to_rgb(h, s, v)
    return tuple(int(round(c * 255)) for c in (r, g, b)) + tuple(rgb[3:])


def main():
    # Blender 의 Python 에서도 shift 를 쓰므로 PIL 은 여기서만 읽는다
    from PIL import Image

    src = Image.open(sys.argv[1]).convert("RGBA")
    cache = {}
    px = src.load()
    for y in range(src.height):
        for x in range(src.width):
            c = px[x, y]
            if c not in cache:
                cache[c] = shift(c)
            px[x, y] = cache[c]
    src.save(sys.argv[2])


if __name__ == "__main__":
    main()
