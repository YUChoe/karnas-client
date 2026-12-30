"""코드로 만드는 방 사물 모양(Blender 안에서 `render.py` 가 부른다). 외부 모델이 없거나 맞지 않는 사물에 쓴다.

모든 모양은 칸 한 변을 1 로 하고 화면에 그려질 크기 그대로 만든다(캐릭터 키 1.02). 앞면은 -y, 바닥은 z=0 이다.
난수는 씨앗을 고정해 같은 입력이면 같은 모양이 나온다. 색은 sRGB 16진수로 적는다.
"""

import math
import random

import bmesh
import bpy

WOOD = "6c4b2a"
WOOD_DARK = "4e3420"
WOOD_OLD = "7d6a55"
IRON = "4a4a4c"


def linear(hex_colour):
    values = [int(hex_colour[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in values) + (1.0,)


def shade(hex_colour, factor):
    """밝기를 factor 배 한 16진수 색."""
    return "".join("%02x" % min(255, int(int(hex_colour[i:i + 2], 16) * factor)) for i in (0, 2, 4))


def material(colour, contrast=0.35, scale=(14, 14, 14), rough=0.85, metal=0.0, vary=0.0, spread=0.15):
    """바탕색에 무늬를 곱한 재질. scale 을 축마다 다르게 주면 결이 된다. vary 는 물체마다 밝기를 달리한다."""
    mat = bpy.data.materials.new("shape")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    coord = nt.nodes.new("ShaderNodeTexCoord")
    info = nt.nodes.new("ShaderNodeObjectInfo")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = scale
    nt.links.new(coord.outputs["Object"], mapping.inputs["Vector"])
    # 물체마다 무늬 자리를 옮겨 판자가 서로 똑같지 않게 한다
    shift = nt.nodes.new("ShaderNodeVectorMath")
    shift.operation = "SCALE"
    shift.inputs[0].default_value = (17.0, 31.0, 23.0)
    nt.links.new(info.outputs["Random"], shift.inputs["Scale"])
    nt.links.new(shift.outputs["Vector"], mapping.inputs["Location"])
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 1.0
    noise.inputs["Detail"].default_value = 5.0
    nt.links.new(mapping.outputs["Vector"], noise.inputs["Vector"])
    grain = nt.nodes.new("ShaderNodeMapRange")
    grain.inputs["From Min"].default_value = 0.5 - spread
    grain.inputs["From Max"].default_value = 0.5 + spread
    grain.inputs["To Min"].default_value = 1.0 - contrast
    grain.inputs["To Max"].default_value = 1.0 + contrast * 0.5
    nt.links.new(noise.outputs["Fac"], grain.inputs["Value"])
    each = nt.nodes.new("ShaderNodeMapRange")
    each.inputs["To Min"].default_value = 1.0 - vary
    each.inputs["To Max"].default_value = 1.0 + vary
    nt.links.new(info.outputs["Random"], each.inputs["Value"])
    product = nt.nodes.new("ShaderNodeMath")
    product.operation = "MULTIPLY"
    nt.links.new(grain.outputs["Result"], product.inputs[0])
    nt.links.new(each.outputs["Result"], product.inputs[1])
    mix = nt.nodes.new("ShaderNodeVectorMath")
    mix.operation = "SCALE"
    mix.inputs[0].default_value = linear(colour)[:3]
    nt.links.new(product.outputs["Value"], mix.inputs["Scale"])
    nt.links.new(mix.outputs["Vector"], bsdf.inputs["Base Color"])
    return mat


def wood(colour=WOOD, axis="x", contrast=0.5, vary=0.16):
    """나뭇결이 axis 를 따라 흐르는 판자 재질."""
    return material(colour, contrast, tuple(5 if a == axis else 55 for a in "xyz"), vary=vary)


def link(name, data, mat, loc=(0, 0, 0), rot=(0, 0, 0)):
    obj = bpy.data.objects.new(name, data)
    obj.location = loc
    obj.rotation_euler = [math.radians(a) for a in rot]
    data.materials.append(mat)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def mesh(name, verts, faces, mat, loc=(0, 0, 0), rot=(0, 0, 0), smooth=False):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    data.update()
    if smooth:
        data.polygons.foreach_set("use_smooth", [True] * len(data.polygons))
    return link(name, data, mat, loc, rot)


def bevelled(obj, width, segments=2):
    mod = obj.modifiers.new("bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    return obj


def box(size, loc, mat, rot=(0, 0, 0), bevel=0.006):
    """loc 은 상자 가운데."""
    x, y, z = (v / 2 for v in size)
    verts = [(sx * x, sy * y, sz * z) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    obj = mesh("box", verts, faces, mat, loc, rot)
    return bevelled(obj, min(bevel, min(size) * 0.45)) if bevel else obj


def loft(rings, mat, loc=(0, 0, 0), rot=(0, 0, 0), smooth=True):
    """같은 점 수의 고리를 차례로 잇고 양 끝을 막는다."""
    n = len(rings[0])
    verts = [p for ring in rings for p in ring]
    faces = [(r * n + i, r * n + (i + 1) % n, (r + 1) * n + (i + 1) % n, (r + 1) * n + i)
             for r in range(len(rings) - 1) for i in range(n)]
    faces += [tuple(reversed(range(n))), tuple((len(rings) - 1) * n + i for i in range(n))]
    return mesh("loft", verts, faces, mat, loc, rot, smooth)


def rod(a, b, radius, mat, radius_end=None, sides=14):
    """a 에서 b 까지의 둥근 막대."""
    from mathutils import Vector  # noqa: PLC0415
    a, b = Vector(a), Vector(b)
    turn = (b - a).to_track_quat("Z", "Y")
    rings = [[tuple(centre + turn @ Vector((r * math.cos(t), r * math.sin(t), 0)))
              for t in (2 * math.pi * i / sides for i in range(sides))]
             for centre, r in ((a, radius), (b, radius if radius_end is None else radius_end))]
    return loft(rings, mat)


def counter():
    """좌우 끝이 칸 변에 딱 맞는 술 카운터 한 칸. 이어 놓으면 상판과 앞판이 한 줄이 된다."""
    front, top, dark = wood("6a4724", "z"), wood("875e2e", "x"), wood(WOOD_DARK, "x")
    boards = 5
    for i in range(boards):
        # 띠·상판의 끝면과 같은 평면에 겹치지 않게 조금 안으로 들인다
        w = 0.996 / boards
        box((w, 0.34, 0.50), (-0.498 + w * (i + 0.5), 0.02, 0.285), front, bevel=0.008)
    # 띠와 상판은 칸 끝까지 곧게 가서 옆 칸과 이어진다
    box((1.0, 0.385, 0.07), (0, 0.02, 0.035), dark, bevel=0)
    box((1.0, 0.385, 0.05), (0, 0.02, 0.50), dark, bevel=0)
    for k, y in enumerate((-0.135, 0.02, 0.175)):
        box((1.0, 0.153, 0.05), (0, y, 0.565), top, bevel=0)


def coat(x, z, colour, rng, length=0.56, width=0.115):
    """어깨에서 밑단으로 퍼지며 주름이 지는 외투. 소매 둘이 옆으로 늘어진다."""
    cloth = material(colour, 0.3, (30, 30, 30), rough=0.95)
    lining = material(shade(colour, 0.78), 0.2, (30, 30, 30), rough=0.95)
    phase = rng.random() * 6
    rings = []
    for k in range(13):
        t = k / 12
        shoulder = min(1.0, 0.35 + t * 7)
        half = width * shoulder * (1 + 0.28 * t)
        deep = 0.052 * min(1.0, 0.5 + t * 5) * (1 + 0.55 * t)
        fold = 0.16 * t
        rings.append([(half * math.cos(a) * (1 + fold * 0.4 * math.sin(7 * a + phase)),
                       deep * math.sin(a) * (1 + fold * 1.6 * math.sin(7 * a + phase)), -length * t)
                      for a in (2 * math.pi * i / 56 for i in range(56))])
    loft(list(reversed(rings)), cloth, (x, -0.055, z))
    for side in (-1, 1):
        rod((x + side * width * 0.88, -0.055, z - 0.045), (x + side * width * 1.32, -0.075, z - length * 0.66),
            0.036, cloth, 0.030)
    # 앞섶과 옷깃
    box((0.010, 0.02, length * 0.80), (x, -0.118, z - length * 0.56), lining, (-5, 0, 0), bevel=0)
    for side in (-1, 1):
        box((0.024, 0.02, 0.085), (x + side * 0.020, -0.108, z - 0.075), lining, (-10, side * 24, 0), bevel=0.004)


def coat_rack():
    """기둥 둘에 가로대를 얹은 옷걸이에 외투 셋이 걸린 모습."""
    rng = random.Random(4)
    post, rail = wood(WOOD, "z"), wood(WOOD, "x")
    foot = wood(WOOD_DARK, "y")
    for side in (-1, 1):
        box((0.045, 0.045, 0.98), (side * 0.44, 0, 0.49), post)
        box((0.055, 0.34, 0.045), (side * 0.44, 0, 0.023), foot)
    box((0.96, 0.05, 0.055), (0, 0, 0.93), rail)
    box((0.86, 0.03, 0.035), (0, 0, 0.13), rail)
    for x, colour, length in ((-0.285, "6b4a35", 0.62), (0.0, "4d5a66", 0.55), (0.285, "86703f", 0.60)):
        rod((x, -0.02, 0.925), (x, -0.085, 0.94), 0.011, post)
        coat(x, 0.91, colour, rng, length)


def leaf(size, bend):
    """끝이 뾰족한 잎 하나의 점(+x 로 뻗는다)."""
    return [(0, 0, 0), (size * 0.45, size * 0.27, bend * 0.4), (size, 0, -bend), (size * 0.45, -size * 0.27, bend * 0.4)]


def scatter(items, mat):
    """(점 목록, 자리, 방향 오일러) 여럿을 한 메시로 묶는다."""
    from mathutils import Euler, Vector  # noqa: PLC0415
    verts, faces = [], []
    for points, at, rot in items:
        turn = Euler(rot).to_matrix()
        base = len(verts)
        verts += [tuple(turn @ Vector(p) + Vector(at)) for p in points]
        faces.append(tuple(range(base, base + len(points))))
    return mesh("scatter", verts, faces, mat)


def flowerbed():
    """잔잎이 빽빽한 낮은 관목 셋에 작은 꽃이 드문드문 핀 모습."""
    rng = random.Random(11)
    greens = [material(c, 0.25, (20, 20, 20), rough=0.9) for c in ("587a35", "6d9040", "86a550")]
    core = material("3c5427", 0.3)
    petals = [material(c, 0.12, (30, 30, 30), rough=0.9) for c in ("cf8f98", "e6dabd", "ab93b8")]
    heart = material("b99a4a", 0.1)
    leaves = [[], [], []]
    blooms = [[], [], []]
    hearts = []
    for n, (cx, cy, r, h) in enumerate(((-0.17, 0.05, 0.17, 0.25), (0.15, 0.11, 0.16, 0.22), (0.05, -0.14, 0.15, 0.19))):
        rings = [[(cx + r * 0.80 * math.cos(p) * math.cos(a), cy + r * 0.80 * math.cos(p) * math.sin(a),
                   h * 0.80 * math.sin(p)) for a in (2 * math.pi * i / 16 for i in range(16))]
                 for p in (math.radians(d) for d in (0, 20, 40, 60, 80))]
        loft(rings, core)
        for _ in range(420):
            a, up = rng.uniform(0, 2 * math.pi), math.asin(rng.uniform(0.0, 1.0))
            wide = rng.uniform(0.82, 1.06)
            at = (cx + r * wide * math.cos(up) * math.cos(a), cy + r * wide * math.cos(up) * math.sin(a),
                  h * wide * math.sin(up) + 0.004)
            rot = (rng.uniform(-0.6, 0.6), -up * 0.6 + rng.uniform(-0.5, 0.4), a + rng.uniform(-0.8, 0.8))
            leaves[rng.choice((0, 1, 1, 2))].append((leaf(rng.uniform(0.040, 0.062), 0.008), at, rot))
        for k in range(8):
            # 고르게 퍼지되 줄이 서지 않게 황금각으로 돌린다
            a = k * 2.39996 + n
            up = math.asin(0.30 + 0.66 * (k + 0.5) / 8)
            at = [cx + r * 1.08 * math.cos(up) * math.cos(a), cy + r * 1.08 * math.cos(up) * math.sin(a),
                  h * 1.08 * math.sin(up) + 0.008]
            tilt = (math.pi / 2 - up) * 0.55
            for i in range(5):
                b = 2 * math.pi * i / 5
                size = 0.043
                points = [(0, 0, 0), (size * math.cos(b - 0.55), size * math.sin(b - 0.55), 0.008),
                          (size * 1.12 * math.cos(b), size * 1.12 * math.sin(b), 0.010),
                          (size * math.cos(b + 0.55), size * math.sin(b + 0.55), 0.008)]
                blooms[n].append((points, at, (0, tilt, a)))
            hearts.append(([(0.009 * math.cos(t), 0.009 * math.sin(t), 0.012)
                            for t in (2 * math.pi * i / 8 for i in range(8))], at, (0, tilt, a)))
    for group, mat in zip(leaves, greens):
        scatter(group, mat)
    for group, mat in zip(blooms, petals):
        scatter(group, mat)
    scatter(hearts, heart)


def imported(path):
    """모델 파일(glTF 나 OBJ)을 불러와 새로 생긴 물체를 돌려준다."""
    before = set(bpy.data.objects)
    if path.lower().endswith(".obj"):
        bpy.ops.wm.obj_import(filepath=path)
    else:
        bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def held(objs, loc=(0, 0, 0), rot=(0, 0, 0), scale=1.0):
    """불러온 물체들을 한 손잡이에 묶어 자리·회전·크기를 준다."""
    holder = bpy.data.objects.new("held", None)
    bpy.context.scene.collection.objects.link(holder)
    for o in objs:
        if o.parent is None:
            o.parent = holder
    holder.location = loc
    holder.rotation_euler = [math.radians(a) for a in rot]
    holder.scale = (scale,) * 3
    return holder


def wheel(radius, mat, tyre, hub):
    """쇠테 두른 살 여덟 개짜리 나무 바퀴의 물체들. 가운데가 원점이고 축은 y 다."""
    parts = []
    for inner, outer, half, m in ((0.80, 0.95, 0.024, mat), (0.95, 1.0, 0.028, tyre)):
        rings = [[(radius * r * math.cos(a), y, radius * r * math.sin(a)) for a in (2 * math.pi * i / 40 for i in range(40))]
                 for r, y in ((inner, -half), (outer, -half), (outer, half), (inner, half))]
        verts = [q for ring in rings for q in ring]
        faces = [(k * 40 + i, k * 40 + (i + 1) % 40, (k + 1) % 4 * 40 + (i + 1) % 40, (k + 1) % 4 * 40 + i)
                 for k in range(4) for i in range(40)]
        parts.append(mesh("wheel", verts, faces, m))
    for k in range(8):
        a = math.pi * k / 4
        parts.append(rod((0, 0, 0), (radius * 0.84 * math.cos(a), 0, radius * 0.84 * math.sin(a)), 0.013, mat))
    parts.append(rod((0, -0.040, 0), (0, 0.040, 0), 0.040, hub))
    return parts


def cart_upturned():
    """바퀴 빠진 헌 수레를 엎어 놓은 모습. 바닥 널이 위로 와 탁자처럼 평평하고, 빠진 바퀴 하나가 옆판에 기대어 있다."""
    deck, side = wood(WOOD_OLD, "x"), wood(shade(WOOD_OLD, 0.86), "x")
    beam, iron = wood(WOOD_DARK, "x"), material(IRON, 0.3, metal=0.3, rough=0.6)
    # 위로 온 바닥 널. 폭이 조금씩 다르고 끝이 가지런하지 않다
    y = -0.27
    for w, end in ((0.105, 0.0), (0.115, 0.012), (0.10, -0.01), (0.11, 0.006), (0.105, -0.004)):
        box((0.86 + end, w - 0.006, 0.032), (end / 2, y + w / 2, 0.424), deck)
        y += w
    for sy in (-1, 1):
        for k, z in enumerate((0.345, 0.225)):
            box((0.84, 0.026, 0.105), (0, sy * 0.245, z), side, (0, 0.8 * sy * (1 - 2 * k), 0))
        for x in (-0.36, 0.0, 0.36):
            box((0.045, 0.030, 0.40), (x, sy * 0.268, 0.20), wood(WOOD_DARK, "z"))
        # 끌채는 한쪽 끝에서 바닥으로 기운다
        rod((0.36, sy * 0.20, 0.385), (0.62, sy * 0.19, 0.27), 0.020, beam, 0.016)
    for sx in (-1, 1):
        box((0.026, 0.46, 0.20), (sx * 0.405, 0, 0.29), wood(shade(WOOD_OLD, 0.8), "y"))
    # 바퀴가 빠져 드러난 굴대 끝
    rod((-0.10, -0.335, 0.385), (-0.10, 0.335, 0.385), 0.022, iron)
    held(wheel(0.205, wood(WOOD, "z"), iron, beam), (0.16, -0.355, 0.198), (-15, 0, 0))


def stall(models):
    """천막 친 좌판. 진열대 앞 천과 천막 줄무늬의 원색을 바랜 천 색으로 낮춘다."""
    objs = imported(models["stall"])
    for o in objs:
        if o.type == "MESH":
            # 천막의 아랫면이 처진 윗면을 뚫고 나와 검은 얼룩이 생긴다. 천은 윗면 한 겹만 남긴다
            grid = bmesh.new()
            grid.from_mesh(o.data)
            under = [f for f in grid.faces if f.normal.z < -0.3 and f.calc_center_median().z > 1.55]
            bmesh.ops.delete(grid, geom=under, context="FACES")
            grid.to_mesh(o.data)
            grid.free()
    fade_palette(objs)


def fade_palette(objs):
    """색표의 파랑·청록·빨강을 바랜 흙빛 붉은색으로, 흰색을 때 탄 베 색으로 바꾼다. 나무 색은 그대로 둔다."""
    import colorsys  # noqa: PLC0415
    images = {n.image for o in objs for slot in o.material_slots for n in slot.material.node_tree.nodes
              if n.type == "TEX_IMAGE" and n.image}
    for image in images:
        px = list(image.pixels)
        cache = {}
        for i in range(0, len(px), 4):
            c = tuple(px[i:i + 3])
            if c not in cache:
                h, s, v = colorsys.rgb_to_hsv(*c)
                deg = h * 360
                if s < 0.22 and v > 0.6:
                    h, s, v = 40 / 360, 0.26, v * 0.72
                elif s > 0.3 and (130 < deg < 270 or deg > 340 or deg < 8):
                    h, s, v = 14 / 360, 0.46, 0.30 + v * 0.28
                cache[c] = colorsys.hsv_to_rgb(h, s, v)
            px[i:i + 3] = cache[c]
        image.pixels = px
        image.update()


def bricks(x0, x1, y0, y1, z0, courses, mat, height=0.085, length=0.20):
    """네모난 기둥의 둘레를 켜마다 반 장씩 어긋나게 벽돌로 쌓는다. 속과 줄눈은 상자 하나다."""
    joint, deep = 0.012, 0.07
    box((x1 - x0 - 0.02, y1 - y0 - 0.02, courses * height), ((x0 + x1) / 2, (y0 + y1) / 2, z0 + courses * height / 2),
        material("6e665c", 0.2), bevel=0)
    for k in range(courses):
        z = z0 + (k + 0.5) * height
        for axis, lo, hi, sides in (("x", x0, x1, (y0, y1)), ("y", y0, y1, (x0, x1))):
            cuts = [lo] + [c for c in (lo + length * (i + (0.5 if k % 2 else 1.0)) for i in range(20)) if c < hi - 0.05] + [hi]
            for a, b in zip(cuts, cuts[1:]):
                for n, side in enumerate(sides):
                    mid, inset = (a + b) / 2, side + (deep / 2 if n == 0 else -deep / 2)
                    size = (b - a - joint, deep, height - joint) if axis == "x" else (deep, b - a - joint, height - joint)
                    box(size, (mid, inset, z) if axis == "x" else (inset, mid, z), mat, bevel=0.007)


def glowing(colour, strength):
    """스스로 빛나는 재질(달군 숯과 쇠)."""
    mat = bpy.data.materials.new("glow")
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = linear(colour)
    bsdf.inputs["Emission Color"].default_value = linear(colour)
    bsdf.inputs["Emission Strength"].default_value = strength
    return mat


def forge():
    """대장간 화덕: 허리 높이 벽돌 단 위의 열린 숯불, 뒷벽에 단 쇠 연기 갓과 굴뚝, 옆의 풀무."""
    rng = random.Random(4)
    brick = material("7d4f3e", 0.35, (12, 12, 12), vary=0.16)
    stone = material("8a8378", 0.3, (12, 12, 12), vary=0.08)
    iron = material("45464a", 0.3, (14, 14, 14), rough=0.55, metal=0.3)
    x0, x1, y0, y1, top = -0.48, 0.20, -0.36, 0.40, 0.425
    cx = (x0 + x1) / 2
    bricks(x0, x1, y0, y1, 0.0, 5, brick)
    # 불자리를 두른 돌 테. 뒤쪽은 연기 갓을 받치는 벽이다
    for y in (y0 + 0.045, y1 - 0.20):
        box((x1 - x0 + 0.03, 0.10, 0.07), (cx, y, top + 0.035), stone, bevel=0.012)
    for x in (x0 + 0.04, x1 - 0.04):
        box((0.10, y1 - y0 - 0.345, 0.07), (x, (y0 + y1 - 0.155) / 2, top + 0.035), stone, bevel=0.012)
    bricks(x0, x1, y1 - 0.17, y1, top, 6, brick)
    # 숯: 달아오른 바닥 위에 검은 숯과 붉은 숯을 섞어 얹는다
    bed = (cx, (y0 + y1 - 0.17) / 2)
    box((x1 - x0 - 0.14, y1 - y0 - 0.32, 0.03), (bed[0], bed[1], top + 0.02), glowing("ff5a14", 2.2), bevel=0)
    coals = [material("241d1a", 0.3), glowing("d8330c", 1.4), glowing("ff6a1a", 2.4), glowing("ffa53a", 3.0)]
    for _ in range(110):
        u, v = rng.uniform(-1, 1), rng.uniform(-1, 1)
        mound = 0.075 * max(0.0, 1 - u * u) * max(0.0, 1 - v * v)
        size = rng.uniform(0.035, 0.062)
        heat = 1.2 - math.hypot(u, v) + rng.uniform(-0.45, 0.35)
        box((size, size * 0.85, size * 0.8), (bed[0] + u * 0.24, bed[1] + v * 0.19, top + 0.04 + mound),
            coals[0 if heat < 0.35 else 1 if heat < 0.6 else 2 if heat < 1.0 else 3],
            tuple(rng.uniform(0, 90) for _ in range(3)), bevel=0.012)
    # 연기 갓: 앞으로 내민 쇠 갓이 위로 좁아져 굴뚝에 붙는다

    def ring(half, front, z):
        return [(cx - half, front, z), (cx + half, front, z), (cx + half, y1, z), (cx - half, y1, z)]

    hood = top + 6 * 0.085
    loft([ring(0.35, -0.20, hood), ring(0.35, -0.20, hood + 0.06), ring(0.13, 0.17, hood + 0.32), ring(0.13, 0.17, hood + 0.50)],
         iron, smooth=False)
    box((0.31, 0.28, 0.05), (cx, y1 - 0.12, hood + 0.50), iron, bevel=0.008)
    for x in (cx - 0.325, cx + 0.325):
        rod((x, -0.17, top + 0.07), (x, -0.17, hood), 0.014, iron)
    # 불에 꽂아 달구는 쇠막대와 앞면에 건 집게
    rod((cx + 0.02, bed[1], top + 0.13), (cx + 0.07, y0 + 0.08, top + 0.10), 0.016, glowing("ff8a2a", 2.2))
    rod((cx + 0.07, y0 + 0.08, top + 0.10), (cx + 0.12, y0 - 0.12, top + 0.075), 0.016, iron)
    box((0.22, 0.02, 0.02), (cx - 0.12, y0 - 0.02, top - 0.03), iron, bevel=0.004)
    for side in (-1, 1):
        rod((cx - 0.12 + side * 0.030, y0 - 0.035, top - 0.03), (cx - 0.12 - side * 0.012, y0 - 0.035, 0.14), 0.010, iron)
        rod((cx - 0.12 - side * 0.012, y0 - 0.035, 0.14), (cx - 0.12 + side * 0.022, y0 - 0.035, 0.06), 0.012, iron)
    # 풀무: 넓은 쪽이 앞, 좁은 쪽의 쇠관이 불자리 옆으로 들어간다
    bx = 0.36
    leather, plank = material("4c3024", 0.4, (30, 8, 30), rough=0.9), wood(WOOD, "y")

    def leaf_shape(grow, z):
        half = [(0.030, 0.24), (0.070, 0.12), (0.115, -0.04), (0.125, -0.18), (0.085, -0.29)]
        right = [(bx + w * grow, y, z) for w, y in half]
        return right + [(bx - w * grow, y, z) for w, y in reversed(half)]

    for z in (0.30, 0.50):
        loft([leaf_shape(1.0, z - 0.014), leaf_shape(1.0, z + 0.014)], plank, smooth=False)
    loft([leaf_shape(k, z) for k, z in ((0.92, 0.314), (0.76, 0.345), (0.92, 0.376), (0.76, 0.407), (0.92, 0.438), (0.90, 0.486))],
         leather, smooth=False)
    box((0.045, 0.16, 0.03), (bx, -0.35, 0.515), plank, bevel=0.008)
    rod((bx, 0.22, 0.40), (bx, 0.30, 0.40), 0.026, iron)
    rod((bx, 0.29, 0.40), (x1 - 0.02, 0.29, 0.40), 0.024, iron)
    for x in (bx - 0.09, bx + 0.09):
        for y in (-0.20, 0.10):
            box((0.035, 0.035, 0.29), (x * 0.96 + bx * 0.04, y, 0.145), wood(WOOD_DARK, "z"), bevel=0.004)
    # 숯불이 뒷벽과 갓 아래를 비춘다
    lamp = bpy.data.lights.new("fire", "POINT")
    lamp.energy, lamp.color, lamp.shadow_soft_size = 9.0, (1.0, 0.38, 0.10), 0.12
    fire = bpy.data.objects.new("fire", lamp)
    fire.location = (bed[0], bed[1] - 0.02, top + 0.26)
    bpy.context.scene.collection.objects.link(fire)


# 외부 모델을 쓰는 모양은 {이름: 경로} 를 받는다
SHAPES = {"counter": counter, "coat_rack": coat_rack, "flowerbed": flowerbed, "cart_upturned": cart_upturned,
          "stall": stall, "forge": forge}


def build(name, models):
    if models:
        SHAPES[name](models)
    else:
        SHAPES[name]()
