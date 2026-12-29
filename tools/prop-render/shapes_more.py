"""코드로 만드는 방 사물 모양 둘째 묶음: 벽 새김, 물웅덩이, 석관, 금고, 천 두루마리. 규칙은 `shapes.py` 와 같다."""

import math
import random

import bpy

from mathutils import Vector, noise
from shapes import WOOD, WOOD_DARK, box, linear, material, mesh, rod, wood

STONE = "8f8a80"
STONE_DARK = "6f6b64"
SANDSTONE = "c4a06c"


# 벽 새김

def inside(point, polygon):
    x, y = point
    hit = False
    for (x1, y1), (x2, y2) in zip(polygon, polygon[1:] + polygon[:1]):
        if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
            hit = not hit
    return hit


def distance(point, polygon):
    """다각형 변까지의 거리. 안쪽이면 양수."""
    x, y = point
    best = 9.0
    for (x1, y1), (x2, y2) in zip(polygon, polygon[1:] + polygon[:1]):
        dx, dy = x2 - x1, y2 - y1
        t = max(0.0, min(1.0, ((x - x1) * dx + (y - y1) * dy) / (dx * dx + dy * dy)))
        best = min(best, math.hypot(x - x1 - t * dx, y - y1 - t * dy))
    return best if inside(point, polygon) else -best


def carving_marks():
    """새김의 다각형들(판의 가로 u, 세로 v). 왼쪽에 가는 탑, 오른쪽에 반쪽 해, 아래에 화살."""
    tower = [(-0.43, 0.50), (-0.23, 0.50), (-0.265, 0.58), (-0.275, 0.94), (-0.235, 0.98), (-0.235, 1.11), (-0.28, 1.11),
             (-0.28, 1.05), (-0.31, 1.05), (-0.31, 1.11), (-0.35, 1.11), (-0.35, 1.05), (-0.38, 1.05), (-0.38, 1.11),
             (-0.425, 1.11), (-0.425, 0.98), (-0.385, 0.94), (-0.395, 0.58)]
    cx, cy, r = 0.24, 0.62, 0.15
    marks = [tower, [(cx + r * math.cos(a), cy + r * math.sin(a)) for a in (math.pi * i / 24 for i in range(25))]]
    for k in range(5):
        a = math.pi * (k + 0.5) / 5
        side = 0.027
        near, far = r + 0.055, r + 0.175
        c, s = math.cos(a), math.sin(a)
        marks.append([(cx + near * c - side * s, cy + near * s + side * c), (cx + near * c + side * s, cy + near * s - side * c),
                      (cx + far * c + side * s, cy + far * s - side * c), (cx + far * c - side * s, cy + far * s + side * c)])
    marks.append([(cx - 0.33, 0.52), (cx + 0.33, 0.52), (cx + 0.33, 0.565), (cx - 0.33, 0.565)])
    marks.append([(-0.045, 0.07), (0.045, 0.07), (0.045, 0.28), (0.155, 0.28), (0.0, 0.47), (-0.155, 0.28), (-0.045, 0.28)])
    return marks


def wall_carving(width=1.44, height=1.22, dark=0.24, colour=SANDSTONE):
    """이끼 없이 매끈하게 다듬은 돌판에 깊게 판 탑, 반쪽 해, 화살."""
    marks = carving_marks()
    nx, nz, deep, thick = 288, 244, 0.045, 0.05
    verts, tones = [], []
    for j in range(nz + 1):
        for i in range(nx + 1):
            u, v = width * (i / nx - 0.5), height * j / nz
            cut = max(0.0, min(1.0, max(distance((u, v), m) for m in marks) / 0.010 + 0.3))
            rim = min(u + width / 2, width / 2 - u, v, height - v)
            verts.append((u, -thick + deep * cut + max(0.0, 0.02 - rim), v))
            tones.append(1.0 - (1.0 - dark) * cut)
    row = nx + 1
    faces = [(j * row + i, j * row + i + 1, (j + 1) * row + i + 1, (j + 1) * row + i) for j in range(nz) for i in range(nx)]
    mat = material(colour, 0.14, (9, 9, 9))
    obj = mesh("carving", verts, faces, mat)
    layer = obj.data.color_attributes.new("tone", "FLOAT_COLOR", "POINT")
    for item, tone in zip(layer.data, tones):
        item.color = (tone, tone, tone, 1.0)
    multiply_attribute(mat, "tone")


def multiply_attribute(mat, name):
    """꼭짓점 색을 바탕색에 곱한다."""
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    base = bsdf.inputs["Base Color"]
    source = nt.nodes.new("ShaderNodeAttribute")
    source.attribute_name = name
    mix = nt.nodes.new("ShaderNodeVectorMath")
    mix.operation = "MULTIPLY"
    nt.links.new(base.links[0].from_socket, mix.inputs[0])
    nt.links.new(source.outputs["Vector"], mix.inputs[1])
    nt.links.new(mix.outputs["Vector"], base)


# 물웅덩이

def blob(rx, ry, rng_phase, wobble, z, n=72):
    points = []
    for i in range(n):
        a = 2 * math.pi * i / n
        k = 1 + wobble * (0.6 * math.sin(2 * a + rng_phase) + 0.4 * math.sin(3 * a + 1.7 * rng_phase)
                          + 0.25 * math.sin(5 * a + 0.6 * rng_phase))
        points.append((rx * k * math.cos(a), ry * k * math.sin(a), z))
    return points


def see_through(mat, alpha):
    next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Alpha"].default_value = alpha
    return mat


def water_puddle():
    """바닥에 얕게 고인 물. 젖어 어두워진 가장자리 안에 하늘빛이 비친 수면이 있다."""
    for k, alpha in ((1.16, 0.16), (1.09, 0.22), (1.03, 0.30)):
        wet = see_through(material("2a2723", 0.1), alpha)
        mesh("wet", blob(0.37 * k, 0.30 * k, 0.8, 0.16, 0.002 * (1.2 - k) + 0.002), [tuple(range(72))], wet)
    water = see_through(material("46555a", 0.60, (3.0, 9.0, 1.0), rough=0.2, spread=0.12), 0.90)
    mesh("water", blob(0.37, 0.30, 0.8, 0.16, 0.006), [tuple(range(72))], water)
    # 물가 한쪽의 밝은 테
    glint = see_through(material("a9c0c4", 0.1), 0.55)
    edge = blob(0.365, 0.295, 0.8, 0.16, 0.007) + blob(0.350, 0.280, 0.8, 0.16, 0.007)
    mesh("edge", edge, [(i, i + 1, i + 73, i + 72) for i in range(14, 34)], glint)


# 여러 칸에 고인 물

def ripple(x, y, scale, seed, octaves=3):
    """-1..1 안팎의 완만한 무늬."""
    return noise.fractal(Vector((x * scale, y * scale, seed)), 1.0, 2.0, octaves)


def blend(a, b, t):
    t = max(0.0, min(1.0, t))
    t = t * t * (3 - 2 * t)
    return tuple(p + (q - p) * t for p, q in zip(a, b))


def basin(half, centre, radius, seed, shore, colours):
    """얕게 팬 자리에 고인 물. 한 장의 촘촘한 판에 높이, 색, 투명도를 꼭짓점마다 준다.
    half: 판의 반 너비(판의 가운데가 칸 가운데다), shore: 물가 둑의 폭, colours: 마른 둑, 젖은 둑, 얕은 물, 깊은 물, 비친 하늘.
    돌려주는 함수는 (x, y) 가 물가에서 안쪽으로 얼마나 들어갔는지를 잰다(밖이면 음수)."""
    dry, wet, shallow, deep, sky = (linear(c)[:3] for c in colours)

    def inside(x, y):
        u, v = abs(x - centre[0]) / radius[0], abs(y - centre[1]) / radius[1]
        r = (u ** 2.5 + v ** 2.5) ** 0.4
        return (1 - r) * min(radius) + 0.26 * ripple(x, y, 0.9, seed, 2) + 0.07 * ripple(x, y, 4.0, seed + 5)

    n = round(half * 130)
    verts, tones = [], []
    for j in range(n + 1):
        for i in range(n + 1):
            x, y = half * (2 * i / n - 1), half * (2 * j / n - 1)
            e = inside(x, y)
            fine = ripple(x, y, 11.0, seed + 9)
            verts.append((x, y, -0.055 * blend((0,), (1,), (e + shore * 0.75) / (shore * 0.75))[0] + (0.006 * fine if -shore < e < 0 else 0)))
            if e < 0:
                colour = blend(wet, dry, -e / (shore * 0.7) + 0.25 * fine)
                alpha = blend((1.0,), (0.0,), (-e / shore - 0.35 + 0.35 * fine) / 0.65)[0]
            else:
                colour = blend(blend(wet, shallow, e / 0.07), deep, e / 0.75 + 0.15 * ripple(x, y, 2.0, seed + 3))
                # 하늘빛은 화면 가로로 길게 눕는 옅은 띠로 비친다
                band = ripple((x - y) * 1.6, (x + y) * 0.35, 1.5, seed + 7)
                colour = blend(colour, sky, 0.55 * max(0.0, band) * min(1.0, e / 0.15))
                alpha = 1.0
            tones.append((*(c * (1 + 0.16 * fine * (e < 0)) for c in colour), alpha))
    row = n + 1
    faces = [(j * row + i, j * row + i + 1, (j + 1) * row + i + 1, (j + 1) * row + i) for j in range(n) for i in range(n)]
    mat = bpy.data.materials.new("basin")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(k for k in nt.nodes if k.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.55
    bsdf.inputs["Specular IOR Level"].default_value = 0.2
    source = nt.nodes.new("ShaderNodeAttribute")
    source.attribute_name = "tone"
    nt.links.new(source.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(source.outputs["Alpha"], bsdf.inputs["Alpha"])
    obj = mesh("basin", verts, faces, mat, smooth=True)
    layer = obj.data.color_attributes.new("tone", "FLOAT_COLOR", "POINT")
    layer.data.foreach_set("color", [c for tone in tones for c in tone])
    return inside


def stones_around(inside, half, seed, count, size, band, mat):
    """물가(물에서 band 거리 안)에 흩어 놓은 납작한 돌."""
    rng = random.Random(seed)
    while count:
        x, y = rng.uniform(-half, half), rng.uniform(-half, half)
        if not band[0] < inside(x, y) < band[1]:
            continue
        s = rng.uniform(*size)
        box((s, s * rng.uniform(0.6, 0.9), s * 0.45), (x, y, s * 0.10), mat,
            (rng.uniform(-12, 12), rng.uniform(-12, 12), rng.uniform(0, 180)), bevel=s * 0.16)
        count -= 1


def water_pool():
    """땅이 얕게 패여 흙탕물이 고인 네 칸 x 네 칸 웅덩이."""
    inside = basin(2.4, (0, 0), (1.74, 1.70), 3.0, 0.34, ("6b5a3c", "4a3d2b", "5f5a48", "474b45", "8b9490"))
    stones_around(inside, 2.0, 5, 16, (0.05, 0.11), (-0.20, 0.03), material("7d766a", 0.3, vary=0.12))


def cave_pool():
    """굴 바닥의 팬 자리에 고인 어두운 물, 세 칸 x 네 칸. 칸 가운데에서 반 칸 북쪽이 물의 가운데다."""
    inside = basin(2.5, (0, 0.5), (1.27, 1.74), 8.0, 0.26, ("4b4641", "2f2c29", "3d4644", "26343a", "6d8288"))
    stones_around(inside, 2.4, 2, 46, (0.10, 0.24), (-0.17, -0.02), material("5d5751", 0.35, vary=0.16))


# 석관

def lid(mat, dark, length=0.94, depth=0.50, loc=(0, 0, 0), rot=(0, 0, 0)):
    """낮은 박공 모양의 무거운 돌 뚜껑. 가운데에 세로 띠를 새긴다. loc 은 바닥 가운데."""
    x, y = length / 2, depth / 2
    rise, slab = 0.075, 0.055
    verts = [(sx * x, sy * y, z) for z in (0, slab) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    verts += [(-x * 0.80, 0, slab + rise), (x * 0.80, 0, slab + rise)]
    faces = [(3, 2, 1, 0), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 9, 8), (5, 6, 9), (6, 7, 8, 9), (7, 4, 8)]
    parent = bpy.data.objects.new("lid", None)
    bpy.context.scene.collection.objects.link(parent)
    parent.location, parent.rotation_euler = loc, [math.radians(a) for a in rot]
    top = mesh("lid", verts, faces, mat)
    ridge = box((x * 1.62, 0.045, 0.025), (0, 0, slab + rise), dark, bevel=0.006)
    for o in (top, ridge):
        o.parent = parent


def chest_of_stone(mat, dark, base=0.0, length=0.88, depth=0.44, height=0.33, hollow=False):
    """받침과 옆판 새김이 있는 석관 몸통."""
    box((length + 0.06, depth + 0.06, 0.05), (0, 0, base + 0.025), dark, bevel=0.01)
    if hollow:
        t = 0.055
        for sy in (-1, 1):
            box((length, t, height), (0, sy * (depth - t) / 2, base + height / 2), mat, bevel=0.006)
        for sx in (-1, 1):
            box((t, depth - 2 * t, height), (sx * (length - t) / 2, 0, base + height / 2), mat, bevel=0.006)
        box((length - t, depth - t, 0.02), (0, 0, base + 0.09), material("14120f", 0.1), bevel=0)
    else:
        box((length, depth, height), (0, 0, base + height / 2), mat, bevel=0.008)
    # 앞뒤 옆판의 기둥 세움과 띠
    for sy in (-1, 1):
        for x in (-0.40, -0.135, 0.135, 0.40):
            box((0.05, 0.03, height - 0.09), (x, sy * depth / 2, base + 0.05 + (height - 0.09) / 2), mat, bevel=0.005)
        box((length, 0.035, 0.04), (0, sy * depth / 2, base + height - 0.02), mat, bevel=0.005)
    for sx in (-1, 1):
        box((0.03, depth * 0.5, height - 0.16), (sx * length / 2, 0, base + height / 2 + 0.01), dark, bevel=0.005)


def stones():
    return material(STONE, 0.32, (11, 11, 11), vary=0.05), material(STONE_DARK, 0.32, (11, 11, 11), vary=0.05)


def sarcophagus():
    mat, dark = stones()
    chest_of_stone(mat, dark)
    lid(mat, dark, loc=(0, 0, 0.33))


def sarcophagus_open():
    """뚜껑이 비껴 밀려 어두운 안이 보이는 석관."""
    mat, dark = stones()
    chest_of_stone(mat, dark, hollow=True)
    lid(mat, dark, length=0.90, depth=0.46, loc=(0.05, 0.15, 0.335), rot=(0, 0, 12))


# 금고

def safe():
    """띠쇠와 못을 박은 검은 철제 금고. 앞문에 손잡이와 열쇠 구멍 판이 있다."""
    iron = material("4b4e52", 0.30, (16, 16, 16), rough=0.5, metal=0.35)
    band = material("2f3134", 0.25, (16, 16, 16), rough=0.5, metal=0.35)
    brass = material("a8873f", 0.2, (20, 20, 20), rough=0.4, metal=0.4)
    w, d, h, up = 0.62, 0.50, 0.66, 0.05
    for sx in (-1, 1):
        for sy in (-1, 1):
            box((0.09, 0.09, up), (sx * (w / 2 - 0.06), sy * (d / 2 - 0.06), up / 2), band)
    box((w, d, h), (0, 0, up + h / 2), iron, bevel=0.012)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box((0.05, 0.05, h + 0.012), (sx * (w / 2 - 0.018), sy * (d / 2 - 0.018), up + h / 2), band, bevel=0.006)
    for z in (up + 0.03, up + h - 0.03):
        box((w + 0.022, d + 0.022, 0.05), (0, 0, z), band, bevel=0.006)
    front = -d / 2
    box((w - 0.16, 0.035, h - 0.16), (0.01, front, up + h / 2), iron, bevel=0.008)
    for z in (up + 0.20, up + h - 0.20):
        box((w - 0.13, 0.025, 0.045), (0, front - 0.02, z), band, bevel=0.004)
        rod((-w / 2 + 0.075, front - 0.025, z - 0.045), (-w / 2 + 0.075, front - 0.025, z + 0.045), 0.020, band)
        for x in (-0.12, 0.0, 0.12, 0.20):
            rod((x, front - 0.03, z), (x, front - 0.042, z), 0.011, brass)
    middle = up + h / 2
    box((0.10, 0.02, 0.12), (0.12, front - 0.022, middle), brass, bevel=0.004)
    box((0.016, 0.02, 0.045), (0.12, front - 0.028, middle - 0.015), band, bevel=0)
    # 바퀴 손잡이
    for k in range(4):
        a = math.pi * k / 4
        rod((-0.05 - 0.075 * math.cos(a), front - 0.065, middle - 0.075 * math.sin(a)),
            (-0.05 + 0.075 * math.cos(a), front - 0.065, middle + 0.075 * math.sin(a)), 0.009, brass)
    rod((-0.05, front - 0.01, middle), (-0.05, front - 0.075, middle), 0.018, brass)
    for sx in (-1, 1):
        for z in (up + 0.13, middle, up + h - 0.13):
            for y in (-0.10, 0.10):
                rod((sx * w / 2, y, z), (sx * (w / 2 + 0.012), y, z), 0.012, band)


# 천 두루마리

CLOTHS = ("7c4a40", "96805a", "56626a", "6f7052", "9b907c", "62505a")


def bolt(centre, radius, length, colour, axis="y"):
    """둘둘 만 천 하나. 끝면에 말린 결이 보인다. centre 는 가운데."""
    cloth = material(colour, 0.25, (40, 6, 40) if axis == "y" else (6, 40, 40), rough=0.95)
    core = material("c9b48c", 0.2)
    x, y, z = centre
    step = (0, length / 2, 0) if axis == "y" else (length / 2, 0, 0)
    a, b = (x - step[0], y - step[1], z), (x + step[0], y + step[1], z)
    rod(a, b, radius, cloth, sides=28)
    grow = 1.012
    rod(tuple(centre[i] - step[i] * grow for i in range(3)), tuple(centre[i] + step[i] * grow for i in range(3)),
        radius * 0.62, material(colour, 0.6, (60, 60, 60)), sides=24)
    grow = 1.03
    rod(tuple(centre[i] - step[i] * grow for i in range(3)), tuple(centre[i] + step[i] * grow for i in range(3)),
        radius * 0.24, core, sides=16)


def garments(cx, cy, colours, rng):
    """대충 개켜 던져 쌓은 헌 옷더미. 위로 갈수록 작고, 저마다 비뚤게 기운다."""
    for k, colour in enumerate(colours):
        t = k / len(colours)
        size = (0.34 - 0.12 * t + rng.uniform(-0.02, 0.02), 0.44 - 0.20 * t + rng.uniform(-0.02, 0.02), 0.05)
        box(size, (cx + rng.uniform(-0.03, 0.03), cy + rng.uniform(-0.04, 0.04), 0.03 + k * 0.040),
            material(colour, 0.35, (18, 18, 18), rough=0.95),
            (rng.uniform(-7, 7), rng.uniform(-7, 7), rng.uniform(-24, 24)), bevel=0.022)


def cloth_bolts():
    """선반 둘에 천 두루마리를 눕혀 쌓고, 맨 위와 발치에 헌 옷을 쌓은 낮은 나무 선반."""
    rng = random.Random(7)
    post, plank = wood(WOOD_DARK, "z"), wood(WOOD, "x")
    for sx in (-1, 1):
        for y in (-0.12, 0.20):
            box((0.045, 0.045, 0.74), (sx * 0.45, y, 0.37), post)
    for z in (0.10, 0.42, 0.72):
        box((0.95, 0.38, 0.035), (0, 0.04, z), plank)
    for base, count in ((0.118, 5), (0.438, 5)):
        for i in range(count):
            r = 0.082 + rng.uniform(-0.006, 0.004)
            bolt((-0.35 + i * 0.175, 0.02, base + r), r, 0.40 + rng.uniform(-0.03, 0.05), CLOTHS[(i * 5 + (0 if base < 0.3 else 2)) % 6])
        for i in range(count - 1):
            if base < 0.3 or i % 2 == 0:
                r = 0.062
                bolt((-0.262 + i * 0.175, 0.03, base + 0.205), r, 0.36 + rng.uniform(-0.03, 0.05), CLOTHS[(i * 5 + 3) % 6])
    for i, (x, colour) in enumerate(((-0.24, CLOTHS[4]), (0.26, CLOTHS[2]))):
        for j in range(4):
            box((0.30 - rng.uniform(0, 0.03), 0.27, 0.036), (x + rng.uniform(-0.01, 0.01), 0.04, 0.757 + j * 0.038),
                material(CLOTHS[(i * 2 + j) % 6], 0.25, (20, 20, 20)), (0, 0, rng.uniform(-5, 5)), bevel=0.014)


def cloth_pile():
    """바닥에 널판을 깔고 쌓은 천 두루마리와 곁의 헌 옷더미."""
    rng = random.Random(9)
    plank = wood(WOOD_DARK, "x")
    for y in (-0.16, 0.20):
        box((0.62, 0.07, 0.04), (-0.17, y, 0.02), plank)
    r = 0.095
    k = 0
    for row, count in enumerate((3, 2, 1)):
        for i in range(count):
            bolt((-0.17 + (i - (count - 1) / 2) * 2 * r, 0.02 + rng.uniform(-0.02, 0.02), 0.04 + r + row * r * 1.73), r * 0.985,
                 0.60 + rng.uniform(-0.05, 0.05), CLOTHS[k])
            k += 1
    garments(0.31, -0.02, ("6b5a63", "7b6a55", "56626a", "8a6f50", "9b907c", "7c4a40"), rng)


SHAPES = {"wall_carving": wall_carving, "water_puddle": water_puddle, "water_pool": water_pool,
          "cave_pool": cave_pool, "sarcophagus": sarcophagus,
          "sarcophagus_open": sarcophagus_open, "safe": safe,
          "cloth_bolts": cloth_bolts, "cloth_pile": cloth_pile}
