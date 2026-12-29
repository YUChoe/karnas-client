"""동굴 그림을 굽는 Blender 헤드리스 진입점. `cave_build.py` 가 부른다. 모양은 `cave_shapes.py` 다.

    blender -b --factory-startup -P cave_render.py -- <jobs.json>

jobs.json: [{"out": 경로, "kind": "wall|ledge|floor|stalagmite", ...}]. 각도와 빛은 `render.py` 와 같다.
벽과 앞턱은 그림 크기의 두 배로 구워 `cave_build.py` 가 줄이고 세로줄에서 자른다.
"""

import json
import math
import os
import sys
import time

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cave_shapes as cave  # noqa: E402
import render  # noqa: E402
from shapes_more import carving_marks  # noqa: E402

# 보는 사람 쪽(카메라 방위 45도)의 수평 단위 벡터
TOWARD = np.array([-math.sqrt(0.5), -math.sqrt(0.5)])
# 변 → (화면 왼쪽 끝, 오른쪽으로 가는 방향). 북은 +x, 서는 +y 다(`render.py` 의 DIR_TURN 과 같은 자리)
EDGES = {
    "n": ((0.5, 0.5), (0.0, -1.0)), "w": ((-0.5, 0.5), (1.0, 0.0)),
    "s": ((-0.5, 0.5), (0.0, -1.0)), "e": ((-0.5, -0.5), (1.0, 0.0)),
}
SCALE = 2
TILE = 192 * SCALE
SAMPLES = 14


def camera(scene, height, foot, width=1):
    """폭 width 칸, 높이 height, 칸 중심이 아래에서 foot 위인 그림(줄이기 전 px 는 SCALE 배)."""
    scene.render.resolution_x, scene.render.resolution_y = TILE * width, height * SCALE
    span = max(TILE * width, height * SCALE)
    render.camera(scene)
    data = scene.camera.data
    data.ortho_scale = span / (TILE / math.sqrt(2))
    data.shift_y = (height / 2 - foot) * SCALE / span


def material(rough, specular):
    mat = bpy.data.materials.new("cave")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Specular IOR Level"].default_value = specular
    source = nt.nodes.new("ShaderNodeAttribute")
    source.attribute_name = "tone"
    nt.links.new(source.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def add(points, rgb, faces, mat):
    data = bpy.data.meshes.new("cave")
    verts = points.reshape(-1, 3)
    data.vertices.add(len(verts))
    data.vertices.foreach_set("co", verts.astype(np.float32).ravel())
    data.loops.add(len(faces) * 4)
    data.loops.foreach_set("vertex_index", faces.astype(np.int32).ravel())
    data.polygons.add(len(faces))
    data.polygons.foreach_set("loop_start", np.arange(0, len(faces) * 4, 4, dtype=np.int32))
    data.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    data.update(calc_edges=True)
    layer = data.color_attributes.new("tone", "FLOAT_COLOR", "POINT")
    colours = np.ones((len(verts), 4), np.float32)
    colours[:, :3] = np.clip(rgb.reshape(-1, 3), 0.003, 1)
    layer.data.foreach_set("color", colours.ravel())
    data.materials.append(mat)
    bpy.context.scene.collection.objects.link(bpy.data.objects.new("cave", data))


def on_edge(edge, c, z, d):
    (x0, y0), (dx, dy) = EDGES[edge]
    return np.stack([x0 + c * dx + d * TOWARD[0], y0 + c * dy + d * TOWARD[1], z], axis=-1)


def catcher(edge, near, far):
    """그림자를 받는 바닥. 벽 앞(방 안쪽)에만 둔다."""
    c, d = np.meshgrid(np.array([-1.0, 2.0]), np.array([near, far]), indexing="ij")
    points = on_edge(edge, c, np.zeros_like(c), d)
    data = bpy.data.meshes.new("ground")
    data.from_pydata([tuple(p) for p in points.reshape(-1, 3)], [], [(0, 2, 3, 1)])
    obj = bpy.data.objects.new("ground", data)
    obj.is_shadow_catcher = True
    bpy.context.scene.collection.objects.link(obj)


def depth_in(x, y, polygon):
    """점마다 다각형 변까지의 거리. 안쪽이면 양수(`shapes_more.distance` 의 배열판)."""
    best, hit = np.full(x.shape, 9.0), np.zeros(x.shape, bool)
    for (x1, y1), (x2, y2) in zip(polygon, polygon[1:] + polygon[:1]):
        dx, dy = x2 - x1, y2 - y1
        t = np.clip(((x - x1) * dx + (y - y1) * dy) / (dx * dx + dy * dy), 0, 1)
        best = np.minimum(best, np.hypot(x - x1 - t * dx, y - y1 - t * dy))
        if y1 != y2:
            hit ^= ((y1 > y) != (y2 > y)) & (x < dx * (y - y1) / dy + x1)
    return np.where(hit, best, -best)


def carving(part):
    """새김판 세 칸 가운데 part(0..2)째 조각의 매끈한 면과 도안. 도안은 승인된 벽 새김(`shapes_more`)과 같다."""
    marks = carving_marks()

    def cut(c, z):
        u, v = c + part - 1.5, z - 0.13
        wob = 0.10 * cave.fbm((c + part) * 3, z * 3, 640, 3)
        flat = cave.smooth((1.06 - np.hypot(u / 0.98, (v - 0.60) / 0.86) + wob) / 0.22)
        chip = 0.006 * cave.fbm((c + part) * 24, z * 24, 641, 2)
        best = np.max([depth_in(u, v, polygon) for polygon in marks], axis=0)
        mark = np.clip((best + chip) / 0.014 + 0.4, 0, 1)
        return flat, mark

    return cut


def build(job):
    kind = job["kind"]
    if kind == "floor":
        # 다섯 칸 사방을 한 번에 굽는다. 칸 (동 i, 북 j) 의 가운데가 (j, -i) 다
        n = cave.FLOOR_CELLS
        axis = np.linspace(-1.2, n + 0.2, 860)
        x, y = np.meshgrid(axis, -axis[::-1], indexing="ij")
        z, rgb = cave.floor(x, y)
        add(np.stack([x - (n - 1) / 2, y + (n - 1) / 2, z], axis=-1), rgb, cave.grid_faces(860, 860), material(0.8, 0.3))
        return
    if kind == "stalagmite":
        for (x, y, z), rgb, faces in cave.stalagmite(job["name"]):
            add(np.stack([x, y, z], axis=-1), rgb, faces, material(0.42, 0.45))
        bpy.ops.mesh.primitive_plane_add(size=8)
        bpy.context.active_object.is_shadow_catcher = True
        return
    if kind == "ledge":
        parts = cave.ledge(job["ends"], job["seed"])
        catcher(job["edge"], 0.0, -1.0)
    else:
        carve = carving(job["carve"]) if "carve" in job else None
        dense = {"nc": 700, "nt": 420} if carve else {}
        parts = cave.wall(job["ends"], job["seed"], job.get("door", False), carve, **dense)
        catcher(job["edge"], -0.05, 1.0)
    mat = material(0.78, 0.35)
    for (c, z, d), rgb, faces in parts:
        add(on_edge(job["edge"], c, z, d), rgb, faces, mat)


def main():
    for job in json.load(open(sys.argv[sys.argv.index("--") + 1], encoding="utf-8")):
        start = time.time()
        scene = render.reset()
        scene.cycles.samples = SAMPLES
        camera(scene, job["height"], job["foot"], job.get("width", 1))
        if job.get("edge"):
            # 쓰는 반쪽만 굽는다
            scene.render.use_border = True
            left = job["edge"] in "ne"
            scene.render.border_min_x, scene.render.border_max_x = (0.49, 1.0) if left else (0.0, 0.51)
        render.lights(scene, shadow=False)
        build(job)
        scene.render.filepath = job["out"]
        bpy.ops.render.render(write_still=True)
        print("done %.1fs" % (time.time() - start), job["out"], flush=True)


main()
