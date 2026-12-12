"""옷 스크립트 변형(보고서 5.2): 상의 4(조끼·셔츠·기운·누빈), 소매 2(짧은·걷은), 손목 2(천 감개·남 가죽 손목),
하의 3(반바지·감은·기운). 무료 판 옷을 자르고, 몸 겉면에 맞추고, 띠(관)를 두르고, 무늬 텍스처를 그린다.
"""

import math

import bmesh
import bpy
import numpy as np
from mathutils import Vector

from lib import images, ops, shapes
from lib.parts import MAT, MCO, UBC, load

SEX = {"m": "Male", "f": "Female"}
BODY_MESH = {"m": "SuperHero_Male", "f": "Superhero_Female"}
ARM_BONES = {"upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r"}
BUDGET = {"torso": 900, "arms": 700, "legs": 560, "band": 160, "bracer": 300}
TEX = 512


def _body(ctx, sex):
    return load(ctx, UBC + f"Superhero_{SEX[sex]}_FullBody.gltf", [BODY_MESH[sex]])[0]


def _outfit(ctx, sex, outfit, kind, meshes=None, materials=MAT):
    name = f"{SEX[sex]}_{outfit}_{kind}"
    return load(ctx, MCO + name + ".gltf", meshes or [name], materials)


def _bone(ctx, name):
    b = ctx.rig.data.bones[name]
    return b.head_local.copy(), b.tail_local.copy()


def _along(ctx, name, co) -> float:
    """뼈 머리 0 → 꼬리 1 로 잰 co 의 자리."""
    h, t = _bone(ctx, name)
    d = t - h
    return (co - h).dot(d) / d.length_squared


def sleeves(ctx, sex, budget=BUDGET["arms"]):
    """긴 소매: 여 Peasant 팔에서 장갑(손이 주인인 면)을 지우고 그 체형 몸 팔 겉면 밖으로 맞춘다."""
    o = _outfit(ctx, "f", "Peasant", "Arms")[0]
    dom = ops.dominant_bones(o)
    ops.delete_faces(o, lambda vs: all(dom[v].startswith("hand_") for v in vs))
    # 남 팔은 더 굵어 남 몸에 맞추고, 여도 몸 팔이 소매 밖으로 비치지 않게 여 몸에 맞춘다
    body = _body(ctx, sex)
    ops.fit_outside(o, body, bones=ARM_BONES)
    ops.remove([body])
    if budget:
        ops.decimate(o, budget)
    return [o]


def _cut_arm(ctx, o, keep_lower: float | None, keep_upper: float = 1.0):
    """소매를 자리로 자른다(소매 점은 대부분 아래팔 가중치라 뼈 주인으로는 못 자른다).

    점을 가까운 쪽 윗팔 축에 투영해 머리 0 → 꼬리 1 자리가 keep_upper 이하면 남기고, 그보다 아래면
    아래팔 축 자리가 keep_lower 이하일 때만 남긴다(None 이면 아래팔 없음).
    """
    heads = {side: _bone(ctx, f"upperarm_{side}")[0] for side in "lr"}

    def kept(co):
        side = min("lr", key=lambda sd: (co - heads[sd]).length)
        t = _along(ctx, f"upperarm_{side}", co)
        if t <= 1.0:
            return t <= keep_upper
        return keep_lower is not None and _along(ctx, f"lowerarm_{side}", co) <= keep_lower

    cos = [v.co.copy() for v in o.data.vertices]
    ops.delete_faces(o, lambda vs: not all(kept(cos[i]) for i in vs))


def _bulge_edge(o, width: float, amount: float) -> None:
    """열린 끝(경계 모서리) 가까운 점을 법선 쪽으로 부풀린다(걷어 올린 소매 끝)."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    edge = [v.co.copy() for v in bm.verts if v.is_boundary]
    bm.free()
    if not edge:
        return
    pts = np.array(edge)
    for v in o.data.vertices:
        d = float(np.min(np.linalg.norm(pts - np.array(v.co), axis=1)))
        if d < width:
            v.co += v.normal * amount * (1 - d / width)
    o.data.update()


def arms_short(ctx, sex):
    o = sleeves(ctx, sex, budget=0)[0]
    _cut_arm(ctx, o, None, 0.8)
    ops.decimate(o, BUDGET["arms"])
    return [o]


def arms_rolled(ctx, sex):
    o = sleeves(ctx, sex, budget=0)[0]
    _cut_arm(ctx, o, 0.18)
    _bulge_edge(o, 0.035, 0.006)
    ops.decimate(o, BUDGET["arms"])
    return [o]


# ---- 띠(관)를 두르는 변형 ----

def _ring_object(name: str, rings: list[tuple[list[Vector], list[float], str]], material: str,
                 uv: tuple[float, float]):
    """rings: (중심선 점, 반지름, 뼈). 뼈 하나에 묶인 관들을 한 객체로. UV 는 uv 둘레 작은 칸."""
    b = shapes.Builder()
    bone_of_vert = []
    for points, radii, bone in rings:
        before = len(b.bm.verts)
        b.tube(points, radii, sides=10, cap=False)
        bone_of_vert += [bone] * (len(b.bm.verts) - before)
    me = bpy.data.meshes.new(name)
    b.bm.to_mesh(me)
    b.bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(bpy.data.materials.get(material) or bpy.data.materials.new(material))
    layer = me.uv_layers.new(name="UVMap")
    for loop in me.loops:
        co = me.vertices[loop.vertex_index].co
        layer.data[loop.index].uv = (uv[0] + (co.x * 0.3) % 0.02, uv[1] + (co.z * 0.3) % 0.02)
    names = sorted(set(bone_of_vert))
    w = np.zeros((len(me.vertices), len(names)))
    for i, bone in enumerate(bone_of_vert):
        w[i, names.index(bone)] = 1.0
    ops.set_weights(obj, names, w)
    me.shade_smooth()
    return obj


def _radius_at(tree, p: Vector) -> float:
    """뼈 축 위 p 에서 겉면까지의 대략 거리(가장 가까운 점)."""
    q, _, _, _ = tree.find_nearest(p)
    return (q - p).length if q is not None else 0.04


# 천 감개·다리 감개가 쓰는 Peasant 천 UV 한 곳(회색조 평균에 가까운 곳)
WRAP_UV = (0.355, 0.91)


def hands_wraps(ctx, sex):
    body = _body(ctx, sex)
    tree = shapes.surface(body)
    rings = []
    for side in "lr":
        h, t = _bone(ctx, f"lowerarm_{side}")
        axis = t - h
        for a, b in [(0.62, 0.74), (0.72, 0.84), (0.82, 0.96)]:
            p0, p1 = h + axis * a, h + axis * b
            r0 = _radius_at(tree, p0) + 0.004
            r1 = _radius_at(tree, p1) + 0.004
            rings.append(([p0, p1], [r0, r1], f"lowerarm_{side}"))
    ops.remove([body])
    return [_ring_object("wraps", rings, "M_Wrap", WRAP_UV)]


def hands_leather_m(ctx):
    """남 가죽 손목: 여 Ranger 보호대를 남 팔뚝 겉면 밖으로 맞춘다."""
    o = _outfit(ctx, "f", "Ranger", "Arms", ["Female_Ranger_Arms_Bracer"], {**MAT, "MI_Ranger": "M_Leather"})[0]
    body = _body(ctx, "m")
    ops.fit_outside(o, body, margin=0.003, smooth=3)
    ops.remove([body])
    ops.decimate(o, BUDGET["bracer"])
    return [o]


# ---- 상의 ----

def torso_vest(ctx, sex):
    """조끼: Ranger 몸통(허리띠 없이)에서 어깨 소매 머리를 지우고, 가죽은 상의 색·천은 아마 색(안의 셔츠)으로."""
    o = _outfit(ctx, sex, "Ranger", "Body", materials={**MAT, "MI_Ranger": "M_Ranger_Vest"})[0]
    dom = ops.dominant_bones(o)
    ops.delete_faces(o, lambda vs: all(dom[v].startswith("upperarm_") for v in vs))
    ops.decimate(o, BUDGET["torso"])
    return [o]


def torso_shirt(ctx, sex):
    """셔츠: Peasant 윗옷에서 허리띠 아래 자락을 지운다(바지 안으로 넣은 모양)."""
    o = _outfit(ctx, sex, "Peasant", "Body")[0]
    dom = ops.dominant_bones(o)
    ops.delete_faces(o, lambda vs: all(dom[v] in ("pelvis", "thigh_l", "thigh_r") for v in vs))
    ops.decimate(o, BUDGET["torso"])
    return [o]


def _uv_tris(o) -> np.ndarray:
    me = o.data
    me.calc_loop_triangles()
    uv = me.uv_layers[0].data
    return np.array([[tuple(uv[li].uv) for li in t.loops] for t in me.loop_triangles], dtype=np.float64)


def _spots(o, front_bones: set[str], count: int, world_size: float) -> list[tuple[float, float, float]]:
    """앞을 보는(법선 -Y) 큰 면 몇 개의 UV 가운데와 world_size(m) 에 맞는 UV 칸 크기(px)."""
    me = o.data
    me.calc_loop_triangles()
    dom = ops.dominant_bones(o)
    uv = me.uv_layers[0].data
    cands = []
    for t in me.loop_triangles:
        if t.normal.y > -0.5 or dom[t.vertices[0]] not in front_bones:
            continue
        uvs = [Vector(uv[li].uv) for li in t.loops]
        cos = [me.vertices[i].co for i in t.vertices]
        uv_area = abs((uvs[1] - uvs[0]).cross(uvs[2] - uvs[0])) / 2
        area = t.area
        if area < 1e-6 or uv_area < 1e-9:
            continue
        scale = math.sqrt(uv_area / area)
        c = sum(cos, Vector()) / 3
        cands.append((area, c, sum(uvs, Vector((0.0, 0.0))) / 3, scale))
    cands.sort(key=lambda x: -x[0])
    out = []
    for area, c, u, scale in cands:
        if all((c - oc).length > 0.12 for oc, _ in out):
            out.append((c, (u.x, u.y, world_size * scale * TEX)))
        if len(out) == count:
            break
    return [s for _, s in out]


def _patch_draw(region: np.ndarray, spots: list):
    """기운 조각: 구역 안 네모를 밝게·어둡게 번갈아 칠하고 바늘땀 테두리를 어둡게."""
    def draw(g):
        ys, xs = np.mgrid[0:TEX, 0:TEX] + 0.5
        for k, (u, v, size) in enumerate(spots):
            cx, cy = u * TEX, (1 - v) * TEX
            half = max(4.0, size / 2)
            box = (np.abs(xs - cx) <= half) & (np.abs(ys - cy) <= half * 0.85) & (region > 0.5)
            edge = box & ((np.abs(np.abs(xs - cx) - half) < 1.2) | (np.abs(np.abs(ys - cy) - half * 0.85) < 1.2))
            g = np.where(box, g * (1.35 if k % 2 == 0 else 0.7), g)
            g = np.where(edge, g * 0.5, g)
        return np.clip(g, 0, 1)
    return draw


def _quilt_draw(region: np.ndarray, spacing: float):
    """누빈 줄: 구역 안에 마름모 격자를 어둡게."""
    def draw(g):
        ys, xs = np.mgrid[0:TEX, 0:TEX] + 0.5
        lines = ((xs + ys) % spacing < 1.3) | ((xs - ys) % spacing < 1.3)
        g = np.where((region > 0.5) & lines, g * 0.55, np.where(region > 0.5, g * 1.08, g))
        return np.clip(g, 0, 1)
    return draw


def _add_job(ctx, name: str, base: str, draw) -> None:
    ctx.textures.setdefault(name, (base, []))[1].append(draw)


def _patterned(ctx, o, material: str, job: str, draw) -> None:
    for slot in o.material_slots:
        if slot.material and slot.material.name.startswith("M_Peasant"):
            slot.material = bpy.data.materials.get(material) or bpy.data.materials.new(material)
    _add_job(ctx, job, "peasant", draw)


TORSO_FRONT = {"spine_01", "spine_02", "spine_03", "pelvis"}
LEGS_FRONT = {"thigh_l", "thigh_r", "calf_l", "calf_r"}


def torso_patched(ctx, sex):
    o = _outfit(ctx, sex, "Peasant", "Body")[0]
    region = images.raster(_uv_tris(o), TEX)
    _patterned(ctx, o, "M_Peasant_Patched", "peasant_patched", _patch_draw(region, _spots(o, TORSO_FRONT, 2, 0.09)))
    ops.decimate(o, BUDGET["torso"])
    return [o]


def torso_padded(ctx, sex):
    o = _outfit(ctx, sex, "Peasant", "Body")[0]
    region = images.raster(_uv_tris(o), TEX)
    _patterned(ctx, o, "M_Peasant_Padded", "peasant_padded", _quilt_draw(region, 9.0))
    ops.decimate(o, BUDGET["torso"])
    return [o]


# ---- 하의 ----

def legs_shorts(ctx, sex):
    """반바지: Peasant 바지에서 종아리가 주인인 면을 지운다(무릎 길이)."""
    o = _outfit(ctx, sex, "Peasant", "Legs")[0]
    dom = ops.dominant_bones(o)
    ops.delete_faces(o, lambda vs: all(dom[v].startswith("calf_") for v in vs))
    ops.decimate(o, BUDGET["legs"])
    return [o]


def legs_patched(ctx, sex):
    o = _outfit(ctx, sex, "Peasant", "Legs")[0]
    region = images.raster(_uv_tris(o), TEX)
    _patterned(ctx, o, "M_Peasant_Patched", "peasant_patched", _patch_draw(region, _spots(o, LEGS_FRONT, 2, 0.09)))
    ops.decimate(o, BUDGET["legs"])
    return [o]


def legs_wrapped(ctx, sex):
    """감은 하의: Peasant 바지 무릎 아래 정강이에 천 띠 넷을 두른다(맨발·낮은 신발에서 보인다)."""
    o = _outfit(ctx, sex, "Peasant", "Legs")[0]
    ops.decimate(o, BUDGET["legs"] - BUDGET["band"])
    body = _body(ctx, sex)
    tree = shapes.surface(body)
    rings = []
    for side in "lr":
        h, t = _bone(ctx, f"calf_{side}")
        axis = t - h
        for a in (0.30, 0.42, 0.54, 0.66):
            p0, p1 = h + axis * a, h + axis * (a + 0.09)
            rings.append(([p0, p1], [_radius_at(tree, p0) + 0.014, _radius_at(tree, p1) + 0.014], f"calf_{side}"))
    ops.remove([body])
    return [o, _ring_object("wraps", rings, "M_Wrap_Legs", WRAP_UV)]


def arms_rolled_m(ctx):
    """남 걷은 소매: 남 Peasant 팔(팔꿈치 길이, 걷은 끝단)에서 맨살 면을 지운다(몸 팔·손이 보인다)."""
    o = _outfit(ctx, "m", "Peasant", "Arms")[0]
    skin = {i for i, slot in enumerate(o.material_slots) if slot.material and slot.material.name.startswith("M_SkinR")}
    faces = {p.index: p.material_index in skin for p in o.data.polygons}
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if faces[f.index]], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    for i in sorted(skin, reverse=True):
        o.data.materials.pop(index=i)
    ops.decimate(o, BUDGET["arms"])
    return [o]


TORSO = {"torso_vest": torso_vest, "torso_shirt": torso_shirt, "torso_patched": torso_patched,
         "torso_padded": torso_padded}
ARMS = {"arms_short": arms_short, "arms_rolled": arms_rolled}
LEGS = {"legs_shorts": legs_shorts, "legs_patched": legs_patched, "legs_wrapped": legs_wrapped}
