"""Kenney 3D 모델(glb)을 아이소 미니어처와 같은 각도·크기·빛으로 N/E/S/W 네 장 렌더한다.

Blender 헤드리스 진입점이다. `tools/prop-render/build.py` 가 부른다.

    blender -b --factory-startup -P render.py -- <jobs.json>

jobs.json: [{"glb": 경로, "out": "<폴더>/<이름>", "scale": 1.0, "turn": 0}, ...]
결과: <out>_N.png, _E.png, _S.png, _W.png (256x512, 투명 배경, 칸 중심 (128, 448)).

카메라: 정사영, 고도 30도(칸 마름모 2:1), 방위 45도. 1 Blender 단위 칸이 256x128 마름모다.
빛: 화면 오른쪽 앞에서 비추는 해 하나와 옅은 하늘빛. 그림자는 그림자 받이 바닥에 떨어져
미니어처처럼 왼쪽 뒤로 눕는다. Cycles 로 굽는다(같은 입력이면 같은 결과).
"""

import json
import math
import os
import sys

import bpy
from mathutils import Vector

W, H = 256, 512
# 칸 중심이 그림 아래에서 64px 위(미니어처 원본 (128, 448))
FOOT_PX = 64
# 1 단위 칸 대각선(√2)이 256px
PX_PER_UNIT = 256 / math.sqrt(2)
# 파일 방향 → 모델을 돌리는 각(도). S 는 앞면이 화면 왼쪽 아래(남), E 는 오른쪽 아래(동)를 본다.
# 벽 줄 조각(북 _s, 서 _e)과 벽 붙이 사물로 확인했다
DIR_TURN = {"S": 0, "E": 90, "N": 180, "W": 270}
SUN_ROT = (math.radians(35), 0, math.radians(-25))
SUN_STRENGTH = 3.2
SKY = 0.55
SAMPLES = 48


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = SAMPLES
    scene.cycles.use_denoising = True
    scene.cycles.seed = 1
    scene.render.resolution_x = W
    scene.render.resolution_y = H
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (SKY, SKY, SKY * 1.05, 1)
    scene.world = world
    return scene


def camera(scene):
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = H / PX_PER_UNIT
    # 칸 중심을 그림 가운데(256)에서 아래로 192px 옮긴다
    cam_data.shift_y = (H / 2 - FOOT_PX) / H
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    elev = math.radians(30)
    azim = math.radians(45)
    dist = 20
    cam.location = (
        dist * math.cos(elev) * math.sin(azim) * -1,
        dist * math.cos(elev) * math.cos(azim) * -1,
        dist * math.sin(elev),
    )
    direction = Vector((0, 0, 0)) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam


def lights(scene):
    sun_data = bpy.data.lights.new("sun", "SUN")
    sun_data.energy = SUN_STRENGTH
    sun_data.angle = math.radians(6)
    sun = bpy.data.objects.new("sun", sun_data)
    sun.rotation_euler = SUN_ROT
    scene.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=8, location=(0, 0, 0))
    plane = bpy.context.active_object
    plane.is_shadow_catcher = True


def load(glb, scale, blend_object=None, parts=None, wall=None):
    before = set(bpy.data.objects)
    if blend_object:
        # .blend 안의 물체 하나를 덧붙인다. 텍스처 경로(//...)는 원본 .blend 기준으로 고친다.
        # factory-startup 이라 파일 안 스크립트는 돌지 않는다
        with bpy.data.libraries.load(glb, link=False) as (src, dst):
            dst.objects = [blend_object]
        base = os.path.dirname(glb)
        for o in dst.objects:
            bpy.context.scene.collection.objects.link(o)
            o.location = (0, 0, 0)
        for image in bpy.data.images:
            if image.filepath.startswith("//"):
                image.filepath = os.path.join(base, image.filepath[2:])
                image.reload()
    else:
        bpy.ops.import_scene.gltf(filepath=glb)
    for part in parts or []:
        # 덧붙일 모델(무기 걸이에 무기를 거는 식). 원본 단위(m)로 자리·회전(도)을 준다
        mark = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=part["glb"])
        holder = bpy.data.objects.new("part", None)
        bpy.context.scene.collection.objects.link(holder)
        for o in [o for o in bpy.data.objects if o not in mark and o is not holder]:
            if o.parent is None:
                o.parent = holder
        holder.location = part.get("loc", (0, 0, 0))
        holder.rotation_euler = [math.radians(a) for a in part.get("rot", (0, 0, 0))]
    objs = [o for o in bpy.data.objects if o not in before]
    root = bpy.data.objects.new("root", None)
    bpy.context.scene.collection.objects.link(root)
    for o in objs:
        if o.parent is None:
            o.parent = root
    root.scale = (scale, scale, scale)
    bpy.context.view_layer.update()
    # 바닥 면 중심을 칸 중심에 둔다
    pts = [o.matrix_world @ Vector(c) for o in objs if o.type == "MESH" for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    root.location = (-(lo.x + hi.x) / 2, -(lo.y + hi.y) / 2, -lo.z)
    if wall:
        # 벽에 붙이는 물건: 뒷면을 칸의 뒤쪽 변(칸 중심에서 0.5 단위)에 대고 up 만큼 올린다.
        # back 은 모델의 뒷면이 향하는 축(+x 또는 +y, 음수면 반대)이다
        axis = wall.get("back", "x")
        sign = -1.0 if axis.startswith("-") else 1.0
        i = "xyz".index(axis[-1])
        depth = (hi - lo)[i]
        loc = list(root.location)
        loc[i] += sign * (0.5 - depth / 2 - float(wall.get("gap", 0.02)))
        loc[2] += float(wall.get("up", 0.0))
        root.location = loc
    print("bbox", glb, tuple(round(v, 3) for v in (hi - lo)))
    return root, objs


def grain(objs, strength):
    """평면 색 모델에 잔 무늬를 곱한다(미니어처의 나뭇결·돌 얼룩 대신)."""
    done = set()
    for o in objs:
        for slot in getattr(o, "material_slots", []):
            mat = slot.material
            if mat is None or mat.name in done or not mat.use_nodes:
                continue
            done.add(mat.name)
            nt = mat.node_tree
            bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf is None or not bsdf.inputs["Base Color"].links:
                continue
            src = bsdf.inputs["Base Color"].links[0].from_socket
            coord = nt.nodes.new("ShaderNodeTexCoord")
            noise = nt.nodes.new("ShaderNodeTexNoise")
            noise.inputs["Scale"].default_value = 90.0
            noise.inputs["Detail"].default_value = 6.0
            nt.links.new(coord.outputs["Object"], noise.inputs["Vector"])
            ramp = nt.nodes.new("ShaderNodeMapRange")
            ramp.inputs["From Min"].default_value = 0.35
            ramp.inputs["From Max"].default_value = 0.65
            ramp.inputs["To Min"].default_value = 1.0 - strength
            ramp.inputs["To Max"].default_value = 1.0 + strength * 0.3
            nt.links.new(noise.outputs["Fac"], ramp.inputs["Value"])
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs[0].default_value = 1.0
            # ShaderNodeMix 의 RGBA 입출력은 같은 이름의 셋째 소켓이다
            nt.links.new(src, mix.inputs[6])
            nt.links.new(ramp.outputs["Result"], mix.inputs[7])
            nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
            bsdf.inputs["Roughness"].default_value = 0.85


def retexture(objs, path):
    """옛 Blender 재질(노드 없음)이라 색이 빠진 모델에 텍스처 한 장을 바탕색으로 입힌다."""
    image = bpy.data.images.load(path)
    mat = bpy.data.materials.new("retex")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = image
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.85
    for o in objs:
        if o.type == "MESH":
            o.data.materials.clear()
            o.data.materials.append(mat)


def tone_materials(objs):
    """텍스처 없는 재질 색(Kenney Nature Kit 등)을 `recolour.py` 와 같은 규칙으로 바꾼다."""
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import recolour  # noqa: PLC0415

    def to_srgb(c):
        return 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055

    def to_lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    done = set()
    for o in objs:
        for slot in getattr(o, "material_slots", []):
            mat = slot.material
            if mat is None or mat.name in done or not mat.use_nodes:
                continue
            done.add(mat.name)
            bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf is None or bsdf.inputs["Base Color"].links:
                continue
            col = bsdf.inputs["Base Color"].default_value
            rgb = tuple(int(round(to_srgb(col[i]) * 255)) for i in range(3))
            new = recolour.shift(rgb)
            bsdf.inputs["Base Color"].default_value = tuple(to_lin(c / 255) for c in new[:3]) + (1.0,)


def main():
    jobs = json.load(open(sys.argv[sys.argv.index("--") + 1], encoding="utf-8"))
    for job in jobs:
        scene = reset()
        camera(scene)
        lights(scene)
        root, objs = load(job["glb"], float(job.get("scale", 1.0)), job.get("object"), job.get("parts"), job.get("wall"))
        if job.get("texture"):
            retexture(objs, job["texture"])
        if job.get("tone"):
            tone_materials(objs)
        if job.get("grain"):
            grain(objs, float(job["grain"]))
        pivot = bpy.data.objects.new("pivot", None)
        scene.collection.objects.link(pivot)
        bpy.context.view_layer.update()
        mat = root.matrix_world.copy()
        root.parent = pivot
        root.matrix_world = mat
        for letter, turn in DIR_TURN.items():
            if letter not in job.get("dirs", "NESW"):
                continue
            pivot.rotation_euler = (0, 0, math.radians(turn + float(job.get("turn", 0))))
            scene.render.filepath = "%s_%s.png" % (job["out"], letter)
            bpy.ops.render.render(write_still=True)
        print("done", job["out"])


main()
