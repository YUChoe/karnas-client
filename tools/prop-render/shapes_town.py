"""코드로 만드는 방 사물 모양 셋째 묶음: 쥐 덫, 깃발 장대, 빨래 통, 식기 놓인 탁자, 기둥에 매단 여관 간판.

규칙은 `shapes.py` 와 같다. 외부 모델을 쓰는 모양은 {이름: 경로} 를 받는다.
"""

import math
import random

import bpy
from mathutils import Matrix

from shapes import IRON, WOOD, WOOD_DARK, WOOD_OLD, box, held, imported, material, mesh, rod, shade, wood

RED = "6a2b27"
# 실물 1m = 0.585(캐릭터 1.75m = 1.02). 식기는 이 비율로 잔이 6px 라 알아보기 어려워 1.35배로 키운다
WARE = 0.585 * 1.35
# 미니어처 긴 탁자(library/longTable)는 화면에서 배율 1.8 로 그린다. 상판 높이는 그림에서 잰 값이다
TABLE_SCALE = 1.8
TABLE_TOP = 0.247
# 간판의 좌우 폭 가운데가 칸 중심이 되는 범위. 기둥은 칸 중심에서 0.12 물러선다
SIGN_SPAN = (-0.40, 0.64)


def anchor(half):
    """그리지 않는 상자. 굽기 도구가 물체 전체의 가운데를 칸 중심에 두므로, 한쪽으로 뻗는 사물의 기둥이 가운데 오게 한다."""
    x0, x1 = half
    ghost = box((x1 - x0, 0.02, 0.02), ((x0 + x1) / 2, 0, 0.02), material("888888"), bevel=0)
    ghost.hide_render = True


def iron():
    return material(IRON, 0.35, metal=0.35, rough=0.55)


def rat_trap():
    """나무 상자 덫(긴 쪽 0.43 칸, 실물 약 70cm. 알아보게 조금 크게 만든다). 한쪽 끝의 미닫이 문이 들려 있고, 지렛대와 끈이 문을 물고 있다."""
    before = set(bpy.data.objects)
    side, dark = wood(WOOD_OLD, "x"), wood(WOOD_DARK, "z")
    hollow = material("17120e", 0.1)
    length, w, h, t = 0.50, 0.23, 0.21, 0.018
    box((length, w, t), (0, 0, t / 2), side)
    for sy in (-1, 1):
        for k in range(2):
            box((length, t, h / 2 - 0.004), (0, sy * (w - t) / 2, t + h / 4 + k * h / 2), side)
    for k in range(3):
        box((length - 0.03, w / 3 - 0.004, t), (-0.01, (k - 1) * w / 3, h + t * 1.5), side)
    box((t, w, h), (-length / 2 + t / 2, 0, h / 2 + t), wood(shade(WOOD_OLD, 0.85), "y"))
    box((length - 0.06, w - 2 * t, h - 0.02), (-0.01, 0, h / 2 + t * 0.6), hollow, bevel=0)
    # 문틀과 들린 문
    x = length / 2 - 0.012
    for sy in (-1, 1):
        box((0.026, 0.024, 0.40), (x, sy * (w / 2 - 0.006), 0.20), dark)
    box((0.030, w + 0.02, 0.026), (x, 0, 0.405), wood(WOOD_DARK, "y"))
    box((0.014, w - 0.04, 0.17), (x, 0, 0.300), wood(WOOD, "z"))
    # 지붕 위 받침대와 지렛대, 문을 매단 끈
    box((0.024, 0.024, 0.17), (0.02, 0, h + 0.10), dark)
    rod((-0.20, 0, h + 0.135), (x + 0.02, 0, 0.450), 0.010, wood(WOOD, "x"))
    twine = material("b9a67c", 0.3)
    rod((x, 0, 0.445), (x, 0, 0.375), 0.005, twine)
    rod((-0.19, 0, h + 0.135), (-0.19, 0, h + 0.03), 0.005, twine)
    # 문 앞에 떨어진 치즈 조각
    box((0.045, 0.035, 0.024), (length / 2 + 0.045, -0.01, 0.012), material("c9a545", 0.2), (0, 0, 25))
    held([o for o in bpy.data.objects if o not in before], scale=0.86)


def banner_pole(models):
    """Quaternius Banner: 받침 있는 장대에 가로대로 드리운 긴 깃발. 단색 재질을 이름으로 골라 우리 재질로 바꾼다."""
    objs = imported(models["banner"])
    paint = {"Metal": iron(), "DarkMetal": material("35332f", 0.3), "Wood": wood(WOOD, "z"),
             "Main": material(RED, 0.3, (3, 3, 3), rough=0.95)}
    for o in objs:
        for slot in o.material_slots:
            slot.material = paint[slot.material.name.split(".")[0]]
        # 재질의 잔 무늬는 메시 좌표를 따른다. 메시를 100분의 1 로 두고 물체를 키워 천에 얼룩이 지지 않게 한다
        o.data.transform(Matrix.Scale(0.01, 4))
        o.scale = (100,) * 3
    held(objs, scale=1.36 / 3.80)


def disc(radius, z, mat, wobble=0.0, n=48):
    verts = [(radius * math.cos(a) * (1 + wobble * math.sin(3 * a)), radius * math.sin(a) * (1 + wobble * math.sin(3 * a)), z)
             for a in (2 * math.pi * i / n for i in range(n))]
    return mesh("disc", verts, [tuple(range(n))], mat)


def suds(radius, z, seed, count=26):
    """물 위에 뜬 잿물 거품."""
    rng = random.Random(seed)
    foam = material("d9d6cb", 0.12)
    for _ in range(count):
        a, r = rng.uniform(1.4, 4.2), radius * math.sqrt(rng.uniform(0.15, 0.9))
        s = rng.uniform(0.010, 0.022)
        bpy.ops.mesh.primitive_uv_sphere_add(radius=s, segments=10, ring_count=6, location=(r * math.cos(a), r * math.sin(a), z))
        bpy.context.active_object.scale.z = 0.6
        bpy.context.active_object.data.materials.append(foam)


def draped(angle, radius, rim, inner, drop, width, colour):
    """통 테두리에 걸쳐 한쪽은 물에 잠기고 한쪽은 밖으로 늘어진 천."""
    cloth = material(colour, 0.25, (9, 9, 9), rough=0.95)
    path = [(radius - 0.10, inner), (radius - 0.035, rim - 0.03), (radius - 0.012, rim + 0.012), (radius + 0.018, rim + 0.010),
            (radius + 0.032, rim - 0.04), (radius + 0.030, rim - drop * 0.6), (radius + 0.034, rim - drop)]
    n = 14
    verts = []
    for k, (r, z) in enumerate(path):
        for i in range(n + 1):
            u = i / n - 0.5
            fold = 0.009 * math.sin(i * 1.9 + k * 0.5) * (k / len(path) + 0.3)
            a = angle + u * width / radius * (1 - 0.10 * k / len(path))
            verts.append(((r + fold) * math.cos(a), (r + fold) * math.sin(a), z - (0.018 * math.sin(i * 0.8) if k == len(path) - 1 else 0)))
    row = n + 1
    faces = [(k * row + i, k * row + i + 1, (k + 1) * row + i + 1, (k + 1) * row + i) for k in range(len(path) - 1) for i in range(n)]
    obj = mesh("drape", verts, faces, cloth, smooth=True)
    solid = obj.modifiers.new("solid", "SOLIDIFY")
    solid.thickness = 0.010


def water():
    return material("5d7078", 0.35, (5, 9, 5), rough=0.2)


def washtub():
    """낮고 넓은 나무 함지. 물에 거품이 뜨고, 테두리에 빨래가 걸쳐 있고, 빨래판이 비스듬히 꽂혀 있다."""
    n, bottom, top, h, thick = 22, 0.255, 0.300, 0.225, 0.022
    stave, hoop = [], iron()
    for i in range(n):
        a0, a1 = 2 * math.pi * i / n + 0.008, 2 * math.pi * (i + 1) / n - 0.008
        up = h + (0.055 if i in (0, n // 2) else 0.0)
        r1 = top + (0.010 if up > h else 0)
        ring = [(r * math.cos(a), r * math.sin(a), z) for r, z in ((bottom, 0), (r1, up), (r1 - thick, up), (bottom - thick, 0)) for a in (a0, a1)]
        faces = [(0, 1, 3, 2), (2, 3, 5, 4), (4, 5, 7, 6), (6, 7, 1, 0), (0, 2, 4, 6), (1, 7, 5, 3)]
        stave.append(mesh("stave", ring, faces, wood("7a5836", "z", 0.45, 0.2)))
    for z in (0.055, 0.165):
        r = bottom + (top - bottom) * z / h
        bpy.ops.mesh.primitive_torus_add(major_radius=r + 0.002, minor_radius=0.010, major_segments=48, minor_segments=8, location=(0, 0, z))
        band = bpy.context.active_object
        band.scale.z = 1.6
        band.data.materials.append(hoop)
    disc(bottom - 0.01, 0.012, wood(WOOD_DARK, "x"))
    disc(0.275, 0.165, water())
    suds(0.23, 0.169, 2)
    # 잠긴 빨래와 걸친 빨래
    rng = random.Random(6)
    for x, y, colour in ((0.06, -0.08, "b9ad94"), (0.12, 0.02, "8f8a86")):
        box((0.13, 0.10, 0.035), (x, y, 0.170), material(colour, 0.3, (12, 12, 12), rough=0.95),
            (rng.uniform(-9, 9), rng.uniform(-9, 9), rng.uniform(0, 80)), bevel=0.016)
    draped(-2.0, top - 0.010, h, 0.165, 0.17, 0.22, "c9bea4")
    # 빨래판. 뒤쪽 테두리에 기대어 있다
    tilt = 20
    board = [box((0.19, 0.016, 0.36), (0, 0, 0.18), wood(WOOD, "z"))]
    board += [box((0.15, 0.012, 0.011), (0, -0.011, 0.07 + i * 0.022), wood(shade(WOOD, 1.25), "x"), bevel=0.004) for i in range(10)]
    held(board, (0.02, 0.125, 0.06), (-tilt, 0, 6))


def tavern_table(models):
    """긴 탁자 한 칸의 상판에 놓인 나무 맥주잔 둘, 도기 잔, 빈 접시, 음식 접시.

    탁자는 그리지 않고 그림자만 받는다. `build.py` 의 `under` 가 미니어처 탁자 그림 위에 얹는다."""
    top = box((0.78, 0.32, TABLE_TOP), (0, 0, TABLE_TOP / 2), material("888888"), bevel=0)
    top.is_shadow_catcher = True
    for name, x, y, turn in (("tankard", -0.105, -0.055, 40), ("plate", -0.005, -0.060, 0), ("meal", 0.120, 0.055, 0),
                             ("tankard", 0.150, -0.065, 200), ("mug", -0.085, 0.065, 120)):
        held(imported(models[name]), (x, y, TABLE_TOP), (0, 0, turn), WARE / TABLE_SCALE)


def base_stones(rng, radius=0.085, count=7):
    stone = material("7f7a71", 0.35, vary=0.15)
    for i in range(count):
        a = 2 * math.pi * i / count + rng.uniform(-0.2, 0.2)
        s = rng.uniform(0.045, 0.065)
        box((s * 1.3, s, s * 0.9), (radius * math.cos(a), radius * math.sin(a), s * 0.35), stone,
            (rng.uniform(-15, 15), rng.uniform(-15, 15), rng.uniform(0, 90)), bevel=0.016)


def sign_post(height=1.42, arm=0.66, arm_z=1.30):
    """돌로 밑동을 괸 기둥과 가로대, 비스듬한 버팀목. 가로대는 +x 로 뻗는다."""
    post, rail = wood(WOOD_DARK, "z"), wood(WOOD_DARK, "x")
    box((0.065, 0.065, height), (0, 0, height / 2), post)
    box((0.085, 0.085, 0.028), (0, 0, height + 0.012), wood(WOOD, "x"))
    box((arm, 0.045, 0.050), (arm / 2 - 0.02, 0, arm_z), rail)
    rod((0.02, 0, arm_z - 0.20), (0.19, 0, arm_z - 0.02), 0.016, rail)
    anchor(SIGN_SPAN)
    base_stones(random.Random(8), 0.075)


def outline(points, y, thick, mat):
    """x-z 평면의 다각형을 -y 쪽으로 도드라지게 두께를 준다."""
    n = len(points)
    verts = [(x, y, z) for x, z in points] + [(x, y - thick, z) for x, z in points]
    faces = [tuple(range(n))[::-1], tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    return mesh("mark", verts, faces, mat)


def mug_and_bed(cx, cz, y, k, face):
    """간판의 그림: 왼쪽에 거품 넘친 맥주잔, 오른쪽에 침대. face 는 -1(앞) 또는 1(뒤)."""
    ale, foam = material("d39b3a", 0.1), material("efe6cf", 0.05)
    sheet, frame = material("efe6cf", 0.05), material("8d3f35", 0.1)

    def put(points, mat, raise_by=0.006):
        pts = [(cx + x * k * -face, cz + z * k) for x, z in points]
        obj = outline(pts, y, raise_by, mat)
        if face > 0:
            for v in obj.data.vertices:
                v.co.y = 2 * y - v.co.y
        return obj

    def rect(x0, x1, z0, z1):
        return [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]
    # 맥주잔
    put(rect(-0.40, -0.17, -0.20, 0.10), ale)
    for a, b, c, d in ((-0.17, -0.07, 0.04, 0.08), (-0.17, -0.07, -0.14, -0.10), (-0.11, -0.07, -0.14, 0.08)):
        put(rect(a, b, c, d), ale)
    put(rect(-0.43, -0.14, 0.09, 0.19), foam, 0.009)
    # 침대: 머리판, 발판, 틀, 이불, 베개
    put(rect(0.02, 0.07, -0.22, 0.16), foam)
    put(rect(0.40, 0.45, -0.22, 0.04), foam)
    put(rect(0.05, 0.42, -0.14, -0.08), foam)
    put(rect(0.18, 0.41, -0.08, 0.02), frame, 0.009)
    put(rect(0.07, 0.18, -0.08, 0.05), sheet, 0.009)


def inn_sign_post():
    """코드로 만든 간판. 널판 양면에 맥주잔과 침대를 그리고 쇠사슬로 가로대에 매단다."""
    sign_post()
    metal = iron()
    cx, w, h, top = 0.345, 0.50, 0.37, 1.19
    for i in range(3):
        box((w, 0.026, h / 3 - 0.003), (cx, 0, top - h / 6 - i * h / 3), wood("5b4028", "x"))
    for z in (top, top - h):
        box((w + 0.03, 0.036, 0.024), (cx, 0, z), wood(WOOD_DARK, "x"))
    for sx in (-1, 1):
        box((0.024, 0.036, h + 0.02), (cx + sx * (w / 2 + 0.003), 0, top - h / 2), wood(WOOD_DARK, "z"))
        rod((cx + sx * 0.15, 0, top), (cx + sx * 0.15, 0, 1.28), 0.007, metal)
    for face in (-1, 1):
        mug_and_bed(cx, top - h / 2, face * 0.013, 0.53, face)


SHAPES = {"rat_trap": rat_trap, "banner_pole": banner_pole, "washtub": washtub, "tavern_table": tavern_table,
          "inn_sign_post": inn_sign_post}
