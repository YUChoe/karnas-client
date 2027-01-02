"""코드로 만드는 방 사물 모양(작업장과 폐허): 목재 더미, 깎다 만 돌, 밑동만 남은 벽, 초를 놓은 벽 선반, 부서진 좌판.

규칙은 `shapes.py` 와 같다. 벽 밑동과 선반은 받은 모델을 쓰고 {이름: 경로} 를 받는다. 앞면은 -y 다.
"""

import math
import random

import bmesh
import bpy
from mathutils import Vector, noise

from shapes import IRON, WOOD, WOOD_DARK, WOOD_OLD, box, held, imported, material, mesh, rod, shade, wood
from shapes_outdoor import meshes, put, spot

SAND = "b3946c"
FRESH = "b08a58"      # 갓 켠 나무
STONE = "a08f76"      # 깎는 돌: 벽의 모랫빛보다 잿빛


def lumber_stack():
    """굄목 위에 켠 각재 한 층, 그 위에 널을 사잇목을 끼워 쌓은 더미. 폭이 꼭 한 칸이라 옆 칸과 이어진다."""
    rng = random.Random(11)
    beam, plank, old, stick = (wood(c, a, 0.5, v) for c, a, v in (
        (shade(FRESH, 0.92), "x", 0.10), (FRESH, "x", 0.16), (shade(FRESH, 0.74), "x", 0.10), (WOOD_DARK, "y", 0.1)))
    deep = 0.66
    for x in (-0.33, 0.33):
        box((0.075, deep + 0.05, 0.05), (x, 0, 0.025), stick, bevel=0.005)
    z = 0.05
    for k in range(5):
        y = -deep / 2 + (k + 0.5) * deep / 5
        box((1.0, deep / 5 - 0.012, 0.118), (0, y, z + 0.059), beam, bevel=0.005)
    z += 0.118
    for layer in range(3):
        for x in (-0.33, 0.33):
            box((0.03, deep - 0.03, 0.018), (x, 0, z + 0.009), stick, bevel=0.002)
        z += 0.018
        y = -deep / 2 + rng.uniform(0, 0.02)
        for w in (0.165, 0.150, 0.175, 0.145):
            top = layer == 2
            if top and w == 0.145:
                break
            box((1.0, w - 0.010, 0.032), (0, y + w / 2, z + 0.016), old if rng.random() < 0.18 else plank,
                (rng.uniform(-0.6, 0.6), 0, 0), bevel=0.003)
            y += w
        z += 0.032
    # 맨 위에 비껴 얹은 널 한 장
    box((0.80, 0.14, 0.030), (0.03, 0.06, z + 0.016), plank, (0, 0, 9), bevel=0.003)


def rough_block(size, loc, rot, seed, smooth, rough):
    """네모난 돌. 윗면과 오른쪽은 반듯하게 깎였고 나머지는 거칠게 떼어 낸 그대로다. smooth(x, y, z) 가 참이면 깎은 자리다."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=17, use_grid_fill=True)
    off = Vector((seed * 5.3, seed * 2.9, seed * 7.7))
    for v in bm.verts:
        p = v.co.copy()
        if smooth(p.x, p.y, p.z):
            continue
        q = Vector(p[i] * size[i] for i in range(3)) * 7 + off
        bump = 0.022 * (noise.noise(q * 0.7) + 0.4) + 0.012 * noise.noise(q * 2.2)
        for i in range(3):
            if abs(p[i]) > 0.499:
                p[i] += math.copysign(bump / size[i], p[i])
        v.co = p
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    data = bpy.data.meshes.new("block")
    bm.to_mesh(data)
    bm.free()
    data.materials.append(rough[0])
    data.materials.append(rough[1])
    for f in data.polygons:
        c = f.center
        f.material_index = 1 if smooth(c.x * 1.001, c.y * 1.001, c.z * 1.001) else 0
    obj = bpy.data.objects.new("block", data)
    obj.scale, obj.location, obj.rotation_euler = size, loc, [math.radians(a) for a in rot]
    bpy.context.scene.collection.objects.link(obj)


def dressed_stone():
    """반쯤 깎은 돌 넷과 돌 부스러기, 나무망치와 정."""
    spot()
    rng = random.Random(6)
    pair = (material(shade(STONE, 0.80), 0.4, (14, 14, 14)), material(shade(STONE, 1.22), 0.22, (30, 30, 30)))
    done = (material(shade(STONE, 1.05), 0.3, (20, 20, 20)), material(shade(STONE, 1.24), 0.22, (30, 30, 30)))
    rough_block((0.44, 0.36, 0.27), (-0.17, 0.12, 0.150), (0, 0, 4), 1, lambda x, y, z: z > 0.44 and x > -0.16 or y < -0.44 and x > -0.10, pair)
    rough_block((0.34, 0.32, 0.24), (0.27, 0.15, 0.135), (0, 0, -8), 2, lambda x, y, z: z > 0.44 or y < -0.44 or x > 0.44, done)
    rough_block((0.36, 0.28, 0.21), (0.02, 0.14, 0.385), (0, 0, 12), 3, lambda x, y, z: z > 0.44 and y < 0.12 or y < -0.44 and z > -0.05, pair)
    rough_block((0.30, 0.22, 0.17), (-0.10, -0.27, 0.100), (0, 0, -14), 4, lambda x, y, z: z > 0.44 and x > 0.05, pair)
    for _ in range(26):
        s = rng.uniform(0.018, 0.045)
        box((s * 1.5, s, s * 0.6), (rng.uniform(-0.40, 0.42), rng.uniform(-0.42, -0.05), s * 0.3), rng.choice(pair),
            (rng.uniform(-20, 20), rng.uniform(-20, 20), rng.uniform(0, 180)), bevel=0.004)
    # 돌 앞 바닥에 놓인 나무망치와 정
    handle, head = wood(WOOD_OLD, "z", 0.4), wood(WOOD, "x", 0.5)
    rod((0.14, -0.22, 0.02), (0.37, -0.30, 0.03), 0.014, handle)
    rod((0.345, -0.375, 0.05), (0.395, -0.225, 0.05), 0.048, head)
    rod((0.10, -0.36, 0.014), (0.28, -0.40, 0.014), 0.011, material(IRON, 0.3, metal=0.3, rough=0.5), 0.006)


def wall_footing(models):
    """3TD Fantasy Ruins Pack 의 foundationRuin_01 에서 밑 두 켜만 한 칸 길이로 잘라 낸다. 잘린 자리는 안에 넣은 돌 상자가 메운다."""
    spot()
    objs = imported(models["ruin"])
    x0, x1, top, k = -8.0, 6.8, -2.4, 1 / 14.8
    bpy.context.view_layer.update()
    for o in meshes(objs):
        bm = bmesh.new()
        bm.from_mesh(o.data)
        back = o.matrix_world.inverted()
        for co, no in (((x0, 0, 0), (-1, 0, 0)), ((x1, 0, 0), (1, 0, 0)), ((0, 0, top), (0, 0, 1))):
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=back @ Vector(co),
                                   plane_no=(back.to_3x3() @ Vector(no)).normalized(), clear_outer=True)
        bm.to_mesh(o.data)
        bm.free()
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ v.co for o in meshes(objs) for v in o.data.vertices]
    lo, hi = [min(p[i] for p in pts) for i in range(3)], [max(p[i] for p in pts) for i in range(3)]
    held(objs, tuple(-k * v for v in ((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2])), (0, 0, 0), k)
    size = [k * (hi[i] - lo[i]) for i in range(3)]
    box((size[0] - 0.004, size[1] - 0.006, size[2] - 0.002), (0, 0, size[2] / 2), material(shade(SAND, 1.0), 0.35, (13, 13, 13)), bevel=0)


def warm(objs):
    """KayKit 던전 묶음의 차가운 흰색을 밀랍 쪽으로 데운다. 채도와 밝기는 굽기 표에서 누른다."""
    for mat in {s.material for o in meshes(objs) for s in o.material_slots}:
        nt = mat.node_tree
        for n in [n for n in nt.nodes if n.type == "BSDF_PRINCIPLED" and not n.get("warmed")]:
            n["warmed"] = True
            n.inputs["Roughness"].default_value = 0.9
            if n.inputs["Base Color"].links:
                mix = nt.nodes.new("ShaderNodeMix")
                mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
                mix.inputs[0].default_value = 1.0
                nt.links.new(n.inputs["Base Color"].links[0].from_socket, mix.inputs[6])
                mix.inputs[7].default_value = (1.0, 0.86, 0.60, 1)
                nt.links.new(mix.outputs[2], n.inputs["Base Color"])


def candle_shelf(models):
    """KayKit 던전 묶음의 넓은 벽 선반(shelf_large)에 같은 묶음의 불 없는 초를 늘어놓은 것."""
    objs = imported(models["shelf"])
    warm(objs)
    bpy.context.view_layer.update()
    top = max((o.matrix_world @ v.co).z for o in meshes(objs) for v in o.data.vertices)
    k = 0.92 / 2.0
    held(objs, (0, 0, 0), (0, 0, 0), k)
    mids = [(-0.36, "candle"), (-0.24, "thin"), (-0.14, "candle"), (-0.02, "melted"), (0.10, "thin"), (0.18, "thin"), (0.31, "candle")]
    for i, (x, key) in enumerate(mids):
        part = imported(models[key])
        warm(part)
        put(part, (x, 0.012 * (-1) ** i, top * k), (0, 0, i * 50), 0.30)


def rag(points, colour, seed):
    """바닥이나 탁자에 걸친 찢긴 천."""
    n = 14
    a, b, c, d = (Vector(p) for p in points)
    verts = []
    for j in range(n + 1):
        for i in range(n + 1):
            u, v = i / n, j / n
            p = (a * (1 - u) + b * u) * (1 - v) + (d * (1 - u) + c * u) * v
            p.z += 0.045 * noise.noise(Vector((u * 4, v * 4, seed))) + 0.02
            p.z = max(p.z, 0.006)
            verts.append(tuple(p))
    faces = [(j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i) for j in range(n) for i in range(n)
             if noise.noise(Vector((i * 0.5, j * 0.5, seed + 3))) > -0.28 or 2 < i < n - 3 and 2 < j < n - 3]
    mesh("rag", verts, faces, material(colour, 0.3, (26, 26, 26), rough=0.95), smooth=True)


def stall_ruined():
    """천막은 떨어지고 틀만 남은 좌판. 기둥 하나가 부러졌고 진열대 널이 빠졌고 찢긴 천이 걸려 있다."""
    spot()
    post, board = wood(WOOD_OLD, "z", 0.5, 0.12), wood(shade(WOOD_OLD, 0.92), "x", 0.5, 0.18)
    w, d = 0.80, 0.46
    rod((-w / 2, d / 2, 0), (-w / 2 - 0.01, d / 2, 1.02), 0.024, post)
    rod((w / 2, d / 2, 0), (w / 2 + 0.02, d / 2, 0.94), 0.024, post)
    rod((-w / 2, -d / 2, 0), (-w / 2 - 0.02, -d / 2, 0.86), 0.024, post)
    rod((w / 2, -d / 2, 0), (w / 2, -d / 2, 0.44), 0.024, post, 0.016)          # 부러진 기둥
    rod((-0.10, -0.40, 0.022), (0.36, -0.36, 0.022), 0.022, post)                # 떨어진 토막
    rod((-w / 2 - 0.05, d / 2, 1.00), (w / 2 + 0.06, d / 2, 0.92), 0.018, board)
    rod((-w / 2 - 0.02, -d / 2 - 0.03, 0.84), (-w / 2 - 0.01, d / 2 + 0.04, 1.00), 0.018, board)
    rod((w / 2 + 0.02, d / 2, 0.92), (w / 2 - 0.20, -d / 2 + 0.02, 0.43), 0.018, board)   # 처진 서까래
    for y, x0, x1, tilt in ((-0.17, -0.40, 0.40, 0), (-0.06, -0.40, 0.08, 0), (0.05, -0.40, 0.40, 2), (0.16, -0.10, 0.40, 0)):
        box((x1 - x0, 0.10, 0.026), ((x0 + x1) / 2, y, 0.40), board, (0, tilt, 0), bevel=0.004)
    box((w, 0.022, 0.13), (0, -d / 2 + 0.01, 0.32), board, (0, 2, 0), bevel=0.004)
    for y in (-d / 2, d / 2):
        box((w, 0.03, 0.035), (0, y * 0.92, 0.37), board, bevel=0.004)
    box((0.42, 0.09, 0.024), (0.10, 0.02, 0.10), board, (0, 24, 20), bevel=0.004)
    rag(((-0.43, 0.26, 0.98), (-0.02, 0.26, 0.95), (-0.10, 0.00, 0.72), (-0.42, -0.10, 0.84)), "7d4b3d", 2)
    rag(((-0.42, -0.24, 0.43), (-0.14, -0.26, 0.43), (-0.16, -0.30, 0.16), (-0.40, -0.29, 0.10)), "a3957a", 5)
    rag(((0.02, -0.46, 0.01), (0.40, -0.44, 0.01), (0.36, -0.22, 0.02), (0.06, -0.24, 0.02)), "7d4b3d", 9)


SHAPES = {"lumber_stack": lumber_stack, "dressed_stone": dressed_stone, "wall_footing": wall_footing, "candle_shelf": candle_shelf,
          "stall_ruined": stall_ruined}
