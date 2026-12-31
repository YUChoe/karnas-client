"""코드로 만드는 방 사물 모양(야외와 살림): 벼랑의 바위 턱, 쓰러진 통나무, 들꽃, 갈대, 가시덤불, 벽에 건 약초, 장작, 길가의 더미.

규칙은 `shapes.py` 와 같다. 장작과 더미는 받은 모델을 쓰고 {이름: 경로} 를 받는다. 앞면은 -y 다.
"""

import math
import random

import bmesh
import bpy
from mathutils import Vector, noise

from shapes import WOOD_DARK, WOOD_OLD, box, held, imported, leaf, link, loft, material, mesh, rod, scatter, shade, wood

ROCK = "857a6c"
BARK = "5d4632"
LEAF = "587a35"
# 바위 턱의 돌이 칸 가운데에서 옆으로 닿는 끝. 넘으면 그림 가장자리의 흐림에 걸린다
LIP_REACH = 0.44


def meshes(objs):
    return [o for o in objs if o.type == "MESH"]


def tidy(objs):
    """뒤집힌 면과 남이 저장한 법선을 바로잡는다(Kenney 몇 모형은 면이 검게 나온다)."""
    for o in meshes(objs):
        bpy.context.view_layer.objects.active = o
        if o.data.has_custom_normals:
            bpy.ops.mesh.customdata_custom_splitnormals_clear()
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        for f in bm.faces:
            f.smooth = False
        bm.to_mesh(o.data)
        bm.free()


def repaint(objs, table, rest=None):
    """재질을 이름으로 골라 우리 재질로 바꾼다. rest: 표에 없는 재질."""
    for o in meshes(objs):
        for slot in o.material_slots:
            name = slot.material.name.split(".")[0] if slot.material else ""
            new = table.get(name, table.get(slot.material.name if slot.material else "", rest))
            if new:
                slot.material = new


def spot(half=0.5):
    """그리지 않는 상자. 굽기 도구가 물체 전체의 가운데를 칸 중심에 두므로 원점이 칸 중심에 남게 한다."""
    ghost = box((2 * half, 2 * half, 0.002), (0, 0, 0.001), material("888888"), bevel=0)
    ghost.hide_render = True


def put(objs, loc=(0, 0, 0), rot=(0, 0, 0), scale=1.0):
    """모형의 바닥 가운데를 loc 에 놓는다."""
    holder = held(objs)
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in meshes(objs) for c in o.bound_box]
    lo = [min(p[i] for p in pts) for i in range(3)]
    hi = [max(p[i] for p in pts) for i in range(3)]
    inner = held([holder], loc=(-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2]))
    return held([inner], loc, rot, scale)


def grounded(shape):
    """바닥 밑으로 내려간 점을 바닥에 맞춘다. 굽기 도구가 가장 낮은 점을 바닥에 놓으므로 그대로 두면 사물 전체가 뜬다."""
    def run(*models):
        before = set(bpy.data.objects)
        shape(*models)
        bpy.context.view_layer.update()
        for o in meshes([o for o in bpy.data.objects if o not in before]):
            back = o.matrix_world.inverted()
            for v in o.data.vertices:
                at = o.matrix_world @ v.co
                if at.z < 0:
                    at.z = 0
                    v.co = back @ at
    return run


def boulder(size, loc, seed, mat, rough=0.28, detail=2):
    """면이 드러난 돌덩이."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=detail, radius=0.5)
    off = Vector((seed * 7.31, seed * 3.17, seed * 1.93))
    for v in bm.verts:
        v.co *= 1 + rough * 1.6 * noise.noise(v.co * 2.6 + off)
        v.co = Vector(round(c / 0.13) * 0.13 * 0.45 + c * 0.55 for c in v.co)
    data = bpy.data.meshes.new("boulder")
    bm.to_mesh(data)
    bm.free()
    obj = link("boulder", data, mat, loc, (0, 0, seed * 47 % 360))
    obj.scale = size
    return obj


def blades(rng, count, spread, height, mats, width=0.012, lean=0.35, centre=(0, 0)):
    """풀잎. 밑동에서 휘어 오르는 얇은 잎을 여러 장 모은다."""
    groups = [[] for _ in mats]
    for _ in range(count):
        a, r = rng.uniform(0, 2 * math.pi), spread * math.sqrt(rng.random())
        x, y = centre[0] + r * math.cos(a), centre[1] + r * math.sin(a)
        h, d, b = height * rng.uniform(0.6, 1.0), rng.uniform(0.1, lean), rng.uniform(0, 2 * math.pi)
        dx, dy, sx, sy = math.cos(b) * d * h, math.sin(b) * d * h, -math.sin(b) * width / 2, math.cos(b) * width / 2
        left, right = [], []
        for i in range(5):
            t = i / 5
            w = 1 - 0.75 * t
            c = (x + dx * t * t, y + dy * t * t, h * t)
            left.append((c[0] - sx * w, c[1] - sy * w, c[2]))
            right.append((c[0] + sx * w, c[1] + sy * w, c[2]))
        groups[rng.randrange(len(mats))].append((left + [(x + dx, y + dy, h)] + right[::-1], (0, 0, 0), (0, 0, 0)))
    for g, mat in zip(groups, mats):
        if g:
            scatter(g, mat)


def greens(*colours):
    return [material(c, 0.25, (20, 20, 20), rough=0.9) for c in (colours or ("4f7030", LEAF, "6d9040"))]


def flower_spots(rng, count, radius, gap):
    spots = []
    while len(spots) < count:
        a, r = rng.uniform(0, 2 * math.pi), radius * math.sqrt(rng.random())
        p = (r * math.cos(a), r * math.sin(a))
        if all(math.dist(p, q) > gap for q in spots):
            spots.append(p)
    return spots


def ridge_height(x, seed):
    """양 끝(칸 변)에서 늘 같은 높이라 옆 칸과 이어진다."""
    window = min(1.0, (0.5 - abs(x)) * 7)
    return 0.075 + window * (0.045 + 0.075 * noise.noise(Vector((x * 5.3, seed * 4.7, 0.3))))


def cliff_lip(seed=0, tall=1.0):
    """땅이 끝나는 변을 따라 선 부서진 바위 턱. 앞(-y)이 바다 쪽이다."""
    spot()
    rock, dark = material(ROCK, 0.45, (16, 16, 24), vary=0.05), material(shade(ROCK, 0.78), 0.45, (16, 16, 24), vary=0.1)
    n = 28
    rows = []
    for i in range(n + 1):
        x = (i / n - 0.5) * 0.95  # 그림 가장자리의 흐림에 닿지 않게 조금 들인다
        h = ridge_height(x, seed) * tall
        inner = -0.26 + min(1.0, (0.5 - abs(x)) * 7) * 0.05 * noise.noise(Vector((x * 7, seed * 3.1, 2.0)))
        rows.append([(x, inner + 0.03, 0.0), (x, inner, h * 0.55), (x, inner - 0.045, h), (x, -0.365, h * 0.86), (x, -0.38, 0.0)])
    m = len(rows[0])
    verts = [p for r in rows for p in r]
    faces = [(i * m + k, i * m + k + 1, (i + 1) * m + k + 1, (i + 1) * m + k) for i in range(n) for k in range(m - 1)]
    faces += [tuple(range(m)), tuple(n * m + k for k in reversed(range(m)))]  # 양 끝을 막는다
    mesh("lip", verts, faces, rock)
    rng = random.Random(40 + seed)
    for k in range(6):
        x = -0.36 + 0.144 * k + rng.uniform(-0.03, 0.03)
        s = rng.uniform(0.10, 0.17)
        x = max(-LIP_REACH + s * 0.625, min(LIP_REACH - s * 0.625, x))
        boulder((s * 1.25, s, s * rng.uniform(0.9, 1.35) * tall), (x, -0.285 + rng.uniform(-0.02, 0.03), 0.07 * tall),
                seed * 10 + k, rng.choice((rock, rock, dark)))
    for k in range(4):
        s = rng.uniform(0.03, 0.06)
        boulder((s, s, s * 0.8), (rng.uniform(-0.4, 0.4), -0.20 + rng.uniform(-0.02, 0.05), s * 0.25), seed * 10 + 20 + k, dark)


def cliff_lip_b():
    cliff_lip(1)


def cliff_lip_c():
    cliff_lip(2, 1.25)


def fallen_log():
    """바람에 꺾인 굵은 통나무. 한쪽 끝은 잘려 나이테가 보이고 한쪽 끝은 찢겼다. 이끼와 선반버섯이 붙어 있다."""
    rng = random.Random(8)
    bark = material(BARK, 0.6, (7, 34, 34), vary=0.0)
    n, sides, length = 36, 44, 0.96
    rings = []
    for i in range(n + 1):
        t = i / n
        x = -length / 2 + length * t
        r = 0.128 - 0.018 * t + 0.010 * math.sin(t * 7)
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides
            groove = 0.010 * abs(math.sin(a * 8 + 2.2 * noise.noise(Vector((x * 3, a, 0)))))
            rr = r + groove + 0.012 * noise.noise(Vector((x * 6, math.cos(a) * 1.5, math.sin(a) * 1.5)))
            tear = 0.075 * noise.noise(Vector((math.cos(a) * 3, math.sin(a) * 3, 5))) + 0.05 * (k % 3 == 0) if i == n else 0
            ring.append((x + tear, 0.02 * math.sin(t * 3) + rr * math.cos(a), 0.128 + rr * 0.97 * math.sin(a)))
        rings.append(ring)
    loft(rings, bark)
    # 잘린 면의 나이테
    for k, (r, c) in enumerate(((0.120, "8d6c45"), (0.104, "b08e60"), (0.078, "94734a"), (0.054, "b08e60"), (0.030, "8b6a42"))):
        rod((-length / 2 - 0.002 - 0.002 * k, 0, 0.130), (-length / 2 + 0.01, 0, 0.130), r, material(c, 0.25, (30, 30, 30)), sides=32)
    torn = material("a98455", 0.4, (6, 40, 40))
    for k in range(9):
        a = 2 * math.pi * k / 9
        rod((length / 2 - 0.03, 0.05 * math.cos(a), 0.13 + 0.05 * math.sin(a)),
            (length / 2 + rng.uniform(0.02, 0.09), 0.06 * math.cos(a), 0.13 + 0.06 * math.sin(a)), 0.026, torn, 0.004, 6)
    # 부러진 가지 자국
    for x, a, size in ((-0.18, 62, 0.10), (0.20, 118, 0.13), (0.05, -8, 0.07)):
        d = Vector((0.25, math.cos(math.radians(a)), math.sin(math.radians(a)))).normalized()
        at = Vector((x, 0, 0.13)) + d * 0.10
        rod(at, at + d * size, 0.032, bark, 0.022, 10)
        rod(at + d * size, at + d * (size + 0.004), 0.020, torn, 0.018, 10)
    # 이끼: 위쪽에 넓게 퍼진 잔잎
    moss = greens("566b2c", "66803a", "76904a")
    spots = [(-0.32, 0.11), (-0.10, 0.10), (0.13, 0.12), (0.33, 0.07)]
    tufts = [[], [], []]
    for _ in range(950):
        cx, wide = rng.choice(spots)
        x = cx + rng.gauss(0, wide * 0.55)
        a = math.pi / 2 + rng.gauss(0.1, 0.42)
        if abs(x) > 0.45:
            continue
        r = 0.139 - 0.018 * (x / length + 0.5)
        at = (x, 0.02 * math.sin((x / length + 0.5) * 3) + r * math.cos(a), 0.128 + r * math.sin(a))
        tufts[rng.randrange(3)].append((leaf(rng.uniform(0.018, 0.032), -0.004), at, (rng.uniform(-0.6, 0.6), rng.uniform(-1.2, 0.1), rng.uniform(0, 6.3))))
    for g, mat in zip(tufts, moss):
        scatter(g, mat)
    # 선반버섯(양옆에 붙은 반달)
    cap, rim = material("a8713c", 0.3, (30, 30, 30)), material("e2cfa4", 0.15)
    for side in (-1, 1):
        for x, z, s in ((-0.06, 0.155, 0.050), (0.005, 0.120, 0.042), (-0.10, 0.105, 0.036), (0.27, 0.150, 0.040)):
            y = side * 0.125
            for grow, mat, dz in ((1.0, rim, 0.0), (0.86, cap, 0.006)):
                pts = [(s * grow * math.cos(t), side * s * grow * 1.15 * math.sin(t)) for t in (math.pi * i / 12 for i in range(13))]
                loft([[(px, py, dz) for px, py in (pts if side > 0 else pts[::-1])],
                      [(px * 0.85, py * 0.85, dz + 0.013) for px, py in (pts if side > 0 else pts[::-1])]], mat, (x, y, z))
    blades(rng, 26, 0.05, 0.10, moss, centre=(-0.40, -0.15))
    blades(rng, 22, 0.05, 0.09, moss, centre=(0.30, -0.16))
    blades(rng, 22, 0.05, 0.09, moss, centre=(0.25, 0.17))


def wildflowers():
    """가는 줄기에 핀 작은 들꽃: 흰 데이지, 붉은 양귀비, 푸른 수레국화. 풀잎 사이에 흩어져 있다."""
    rng = random.Random(21)
    spot(0.40)
    stem = material("55752f", 0.2)
    kinds = [(material("efe9da", 0.08), material("d9a52c", 0.1), 9, 0.045, 0.30),
             (material("bb3b2c", 0.12), material("2e2320", 0.1), 5, 0.046, 0.70),
             (material("5a72b8", 0.12), material("3b4a86", 0.1), 8, 0.036, 0.42)]
    petals = [[], [], []]
    hearts = [[], [], []]
    for k, (x, y) in enumerate(flower_spots(rng, 22, 0.40, 0.085)):
        kind = (0, 1, 0, 2, 0, 1, 2)[k % 7]
        _, _, count, size, wide = kinds[kind]
        h = rng.uniform(0.14, 0.25)
        lean = Vector((rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), h))
        top = Vector((x, y, 0)) + lean
        rod((x, y, 0), top, 0.0055, stem, sides=6)
        rot = (rng.uniform(-0.35, 0.35), rng.uniform(-0.35, 0.35), rng.uniform(0, 6.3))
        for i in range(count):
            b = 2 * math.pi * i / count
            lift = 0.022 if kind == 1 else 0.006
            petals[kind].append(([(0, 0, 0), (size * 0.75 * math.cos(b - wide), size * 0.75 * math.sin(b - wide), lift),
                                  (size * math.cos(b), size * math.sin(b), lift * 1.2),
                                  (size * 0.75 * math.cos(b + wide), size * 0.75 * math.sin(b + wide), lift)], top, rot))
        hearts[kind].append(([(0.013 * math.cos(t), 0.013 * math.sin(t), 0.012) for t in (2 * math.pi * i / 8 for i in range(8))], top, rot))
    for group, heart, (petal, centre, *_rest) in zip(petals, hearts, kinds):
        scatter(group, petal)
        scatter(heart, centre)
    blades(rng, 190, 0.42, 0.17, greens())


def reeds():
    """물가의 갈대 한 무더기. 가는 줄기 끝에 갈색 이삭이 달리고 긴 잎이 휘어 있다."""
    rng = random.Random(16)
    spot(0.40)
    mats = greens("6f7f3c", "8a9148", "a39e5a")
    blades(rng, 150, 0.30, 0.86, mats, width=0.026, lean=0.38)
    blades(rng, 70, 0.34, 0.42, mats, width=0.022, lean=0.6)
    stalk, head = material("9a955a", 0.2), material("5b3a22", 0.35, (40, 40, 40))
    for x, y in flower_spots(rng, 13, 0.27, 0.085):
        h = rng.uniform(0.72, 0.98)
        top = Vector((x + rng.uniform(-0.05, 0.05), y + rng.uniform(-0.05, 0.05), h))
        rod((x, y, 0), top, 0.008, stalk, 0.006, 6)
        d = (top - Vector((x, y, 0))).normalized()
        rod(top - d * 0.15, top - d * 0.02, 0.020, head, 0.017, 10)
        rod(top - d * 0.02, top + d * 0.035, 0.005, stalk, 0.002, 6)


def bramble():
    """가시 돋은 줄기가 활처럼 휘어 얽힌 덤불. 잎이 성기어 줄기와 가시가 보인다."""
    rng = random.Random(31)
    spot(0.42)
    canes = [material(c, 0.3, (20, 20, 20)) for c in ("5a3b2c", "6d4736", "4a3527")]
    spike = material("cdb48c", 0.1)
    leaves = [[], [], []]
    thorns = []
    berries = []
    for k in range(30):
        a = rng.uniform(0, 6.3)
        r0 = 0.22 * math.sqrt(rng.random())
        p0 = Vector((r0 * math.cos(a), r0 * math.sin(a), 0))
        b = a + rng.uniform(-1.6, 1.6)
        reach, high = rng.uniform(0.18, 0.46), rng.uniform(0.35, 0.80)
        p2 = p0 + Vector((reach * math.cos(b), reach * math.sin(b), rng.uniform(0.03, 0.30)))
        for i in (0, 1):
            p2[i] = max(-0.42, min(0.42, p2[i]))
        p1 = (p0 + p2) / 2 + Vector((rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.1), high))
        path = [(1 - t) ** 2 * p0 + 2 * t * (1 - t) * p1 + t * t * p2 for t in (i / 14 for i in range(15))]
        mat = rng.choice(canes)
        for i in range(14):
            rod(path[i], path[i + 1], 0.0115 * (1 - 0.55 * i / 14), mat, 0.0115 * (1 - 0.55 * (i + 1) / 14), 6)
            d = (path[i + 1] - path[i]).normalized()
            for _ in range(2):
                side = d.cross(Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))).normalized()
                at = path[i].lerp(path[i + 1], rng.random())
                thorns.append((at, at + side * rng.uniform(0.030, 0.044) - d * 0.008))
            if i > 2 and rng.random() < 0.62:
                for _ in range(3):
                    leaves[rng.randrange(3)].append((leaf(rng.uniform(0.045, 0.070), 0.010), path[i], (rng.uniform(-0.9, 0.9), rng.uniform(-0.9, 0.5), rng.uniform(0, 6.3))))
            if i > 7 and rng.random() < 0.07:
                berries.append(path[i])
    for a, b in thorns:
        rod(a, b, 0.0060, spike, 0.0008, 4)
    for g, mat in zip(leaves, greens("4c6330", "5f7a3a", "76853f")):
        scatter(g, mat)
    dark = material("5b2338", 0.2, rough=0.4)
    for at in berries:
        boulder((0.03, 0.03, 0.03), at, 1, dark, 0.05, 1)


def herb_bundles(z, count, width, rng):
    """거꾸로 매단 마른 약초 다발들."""
    tone = [greens("7c7a3e", "8d8a4c", "6a6c34"), greens("8a7350", "9b835c", "75603f"), greens("6f7a4a", "7f8a58", "5d683a")]
    bloom = [material(c, 0.15) for c in ("9a7aa6", "c9a24c", "b88a80")]
    twine = material("c2ae80", 0.2)
    for k in range(count):
        x = -width / 2 + width * (k + 0.5) / count
        long = rng.uniform(0.30, 0.40)
        rod((x, 0, z), (x, 0, z - 0.05), 0.005, twine, sides=6)
        rod((x, 0, z - 0.045), (x, 0, z - 0.075), 0.021, twine, sides=10)
        groups = [[], [], []]
        tips = []
        for _ in range(110):
            a, r = rng.uniform(0, 6.3), math.sqrt(rng.random())
            h = long * rng.uniform(0.35, 1.0)
            out = 0.018 + 0.058 * r * (h / long)
            p = (x + out * math.cos(a), out * math.sin(a), z - 0.06 - h)
            up = (x + 0.012 * math.cos(a), 0.012 * math.sin(a), z - 0.05)
            w = 0.010
            s = (-math.sin(a) * w, math.cos(a) * w, 0)
            mid = [(up[i] + p[i] * 2) / 3 for i in range(3)]
            groups[rng.randrange(3)].append(([up, tuple(mid[i] + s[i] for i in range(3)), p, tuple(mid[i] - s[i] for i in range(3))], (0, 0, 0), (0, 0, 0)))
            if h > long * 0.75:
                tips.append((leaf(0.028, 0.004), p, (rng.uniform(0, 6), rng.uniform(0, 6), rng.uniform(0, 6))))
        for g, mat in zip(groups, tone[k % 3]):
            scatter(g, mat)
        scatter(tips, bloom[k % 3])


def hanging_herbs():
    """마른 약초 다발 넷을 벽의 짧은 가로대에 건 것."""
    rail = wood(WOOD_DARK, "x")
    box((0.72, 0.035, 0.045), (0, 0.0, 0.445), rail)
    herb_bundles(0.43, 4, 0.66, random.Random(5))


def firewood(models):
    """The Fool's Foundry 의 장작 더미."""
    held(imported(models["pile"]), scale=0.92 / 0.81)


def debris_heap(models):
    """Kenney 묘지 묶음의 돌 부스러기와 부러진 널을 한 칸에 모은 것."""
    spot(0.40)
    stone = imported(models["stone"])
    tidy(stone)
    repaint(stone, {}, material("8a8378", 0.4, (9, 9, 9)))
    put(stone, (-0.10, 0.08, 0), scale=0.95)
    planks = imported(models["wood"])
    tidy(planks)
    repaint(planks, {}, wood(WOOD_OLD, "x"))
    put(planks, (0.16, -0.14, 0), (0, 0, 20), scale=0.95)


SHAPES = {f.__name__: grounded(f) for f in (
    cliff_lip, cliff_lip_b, cliff_lip_c, fallen_log, wildflowers, reeds, bramble, hanging_herbs, firewood, debris_heap)}
