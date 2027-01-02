"""Kenney 3D 모델(glb)을 아이소 미니어처와 같은 각도·크기·빛으로 N/E/S/W 네 장 렌더한다.

Blender 헤드리스 진입점이다. `tools/prop-render/build.py` 가 부른다.

    blender -b --factory-startup -P render.py -- <jobs.json>

jobs.json: [{"glb": 경로, "out": "<폴더>/<이름>", "scale": 1.0, "turn": 0}, ...]
glb 대신 "shape" 를 주면 `shapes.py`·`shapes_more.py`·`shapes_town.py`·`shapes_outdoor.py` 의 모양을 만든다("models": 그 모양이 쓰는 모델 파일).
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
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import shapes  # noqa: E402
import shapes_more  # noqa: E402
import shapes_outdoor  # noqa: E402
import shapes_town  # noqa: E402
import shapes_yard  # noqa: E402

shapes.SHAPES.update(shapes_more.SHAPES)
shapes.SHAPES.update(shapes_town.SHAPES)
shapes.SHAPES.update(shapes_outdoor.SHAPES)
shapes.SHAPES.update(shapes_yard.SHAPES)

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


def reset(tiles=1):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = SAMPLES
    scene.cycles.use_denoising = True
    scene.cycles.seed = 1
    scene.render.resolution_x = W * tiles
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


def camera(scene, tiles=1):
    # 여러 칸을 덮는 물건은 폭을 칸 수만큼 넓히고 칸 중심도 그만큼 위에 둔다. Blender 는 긴 변을 기준으로 잰다
    span = max(W * tiles, H)
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = span / PX_PER_UNIT
    # 칸 중심을 그림 가운데(256)에서 아래로 옮긴다(한 칸이면 192px)
    cam_data.shift_y = (H / 2 - FOOT_PX * tiles) / span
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


def lights(scene, shadow=True):
    """shadow: 바닥에 그림자를 받는가. 벽 그림 위에 얹는 새김은 받지 않는다."""
    sun_data = bpy.data.lights.new("sun", "SUN")
    sun_data.energy = SUN_STRENGTH
    sun_data.angle = math.radians(6)
    sun = bpy.data.objects.new("sun", sun_data)
    sun.rotation_euler = SUN_ROT
    scene.collection.objects.link(sun)
    if shadow:
        bpy.ops.mesh.primitive_plane_add(size=8, location=(0, 0, 0))
        plane = bpy.context.active_object
        plane.is_shadow_catcher = True


def water_material(color):
    mat = bpy.data.materials.new("jet")
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = tuple(color) + (1.0,)
    bsdf.inputs["Roughness"].default_value = 0.3
    # 가는 줄기가 그늘에서 돌 색에 묻히지 않게 조금 밝힌다
    bsdf.inputs["Emission Color"].default_value = tuple(color) + (1.0,)
    bsdf.inputs["Emission Strength"].default_value = 0.25
    return mat


def jet(spec):
    """분수의 가는 물줄기. 꼭지(0, 0, from)에서 rise 만큼 솟아 reach 밖의 수면(to)으로 떨어지는 포물선과,
    떨어진 자리의 잔물결을 만든다. 길이는 원본 모델 단위다."""
    mat = water_material(spec["color"])
    z0, rise, reach, z1 = spec["from"], spec["rise"], spec["reach"], spec["to"]
    # 솟는 시간과 떨어지는 시간의 비로 꼭짓점의 자리를 정한다(같은 중력)
    up, down = math.sqrt(rise), math.sqrt(z0 + rise - z1)
    for k in range(spec["arcs"]):
        turn = 2 * math.pi * k / spec["arcs"] + math.radians(spec.get("turn", 0))
        lines = [([(reach * t * math.cos(turn), reach * t * math.sin(turn),
                    z0 + rise - (t * (up + down) - up) ** 2) for t in (i / 24 for i in range(25))],
                  spec["thick"], False)]
        cx, cy = reach * math.cos(turn), reach * math.sin(turn)
        lines += [([(cx + r * math.cos(a), cy + r * math.sin(a), z1 + 0.004)
                    for a in (2 * math.pi * i / 24 for i in range(24))], spec["thick"] * 0.45, True)
                  for r in spec.get("ripples", ())]
        for points, thick, closed in lines:
            data = bpy.data.curves.new("jet", "CURVE")
            data.dimensions = "3D"
            data.bevel_depth = thick
            data.use_fill_caps = True
            line = data.splines.new("POLY")
            line.points.add(len(points) - 1)
            for point, co in zip(line.points, points):
                point.co = tuple(co) + (1.0,)
            line.use_cyclic_u = closed
            data.materials.append(mat)
            bpy.context.scene.collection.objects.link(bpy.data.objects.new("jet", data))


def load(glb, scale, blend_object=None, parts=None, wall=None, jet_spec=None, shape=None, models=None):
    before = set(bpy.data.objects)
    if shape:
        shapes.build(shape, models)
        bpy.context.view_layer.update()
    elif blend_object:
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
        holder.scale = part.get("scale", (1, 1, 1))
    if jet_spec:
        jet(jet_spec)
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


def neighbours(objs):
    """이어 놓는 사물(카운터)의 양옆 칸 복제. 구멍(holdout)으로 두어 내 그림자가 옆 칸 사물의 앞면을 덮지 않게 한다."""
    result = {}
    for side in (-1, 1):
        result[side] = []
        for o in objs:
            if o.hide_render:
                continue
            top = o
            while top.parent:
                top = top.parent
            # 배율이 걸린 부모 밑의 모형도 꼭 한 칸 옆으로 간다
            twin = o.copy()
            twin.parent = top
            twin.matrix_parent_inverse = Matrix.Identity(4)
            twin.matrix_basis = top.matrix_world.inverted() @ Matrix.Translation((side, 0, 0)) @ o.matrix_world
            twin.is_holdout = True
            # 옆 칸 사물의 그림자는 옆 칸 그림이 그린다. 여기서도 만들면 줄 끝 칸 밖으로 검은 줄이 남는다
            twin.visible_shadow = twin.visible_diffuse = False
            bpy.context.scene.collection.objects.link(twin)
            result[side].append(twin)
    return result


def grain(objs, strength, fine=1.0):
    """평면 색 모델에 잔 무늬를 곱한다(미니어처의 나뭇결·돌 얼룩 대신). fine: 크게 굽는 모델의 무늬를 잘게 한다."""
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
            noise.inputs["Scale"].default_value = 90.0 * fine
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


def recolour_stone_water(objs, stone, water):
    """텍스처가 이어진 재질(돌)에 stone 을 곱하고, 단색 `Water` 재질을 water 로 바꾼다(선형 색)."""
    done = set()
    for o in objs:
        for slot in getattr(o, "material_slots", []):
            mat = slot.material
            if mat is None or mat.name in done or not mat.use_nodes:
                continue
            done.add(mat.name)
            nt = mat.node_tree
            bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf is None:
                continue
            base = bsdf.inputs["Base Color"]
            if mat.name.startswith("Water"):
                base.default_value = tuple(water) + (1.0,)
                bsdf.inputs["Roughness"].default_value = 0.35
            elif base.links:
                mix = nt.nodes.new("ShaderNodeMix")
                mix.data_type = "RGBA"
                mix.blend_type = "MULTIPLY"
                mix.inputs[0].default_value = 1.0
                nt.links.new(base.links[0].from_socket, mix.inputs[6])
                mix.inputs[7].default_value = tuple(stone) + (1.0,)
                nt.links.new(mix.outputs[2], base)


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
        tiles = int(job.get("tiles", 1))
        scene = reset(tiles)
        camera(scene, tiles)
        lights(scene, job.get("shadow", True))
        root, objs = load(job["glb"], float(job.get("scale", 1.0)), job.get("object"), job.get("parts"), job.get("wall"),
                          job.get("jet"), job.get("shape"), job.get("models"))
        twins = neighbours(objs) if job.get("join") else {}
        if job.get("texture"):
            retexture(objs, job["texture"])
        if job.get("tone"):
            tone_materials(objs)
        if job.get("stone"):
            recolour_stone_water(objs, job["stone"], job["water"])
        if job.get("grain"):
            grain(objs, float(job["grain"]), float(job.get("grain_fine", 1.0)))
        pivot = bpy.data.objects.new("pivot", None)
        scene.collection.objects.link(pivot)
        bpy.context.view_layer.update()
        mat = root.matrix_world.copy()
        root.parent = pivot
        root.matrix_world = mat
        for letter, turn in DIR_TURN.items():
            if letter not in job.get("dirs", "NESW"):
                continue
            # 뒤쪽(먼저 그려지는) 옆 칸만 구멍으로 둔다. S 는 서쪽, E 는 북쪽이다
            for side, copies in twins.items():
                for o in copies:
                    o.hide_render = side != (-1 if letter in "SW" else 1)
            pivot.rotation_euler = (0, 0, math.radians(turn + float(job.get("turn", 0))))
            scene.render.filepath = "%s_%s.png" % (job["out"], letter)
            bpy.ops.render.render(write_still=True)
        print("done", job["out"])


if __name__ == "__main__":
    main()
