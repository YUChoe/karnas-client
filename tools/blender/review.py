"""검수 장면: 카탈로그 모양 값 전부 x 체형 2 를 한 장에 렌더한다(Blender 헤드리스, EEVEE).

blender -b --factory-startup -P tools/blender/review.py -- <자산 폴더> <클라이언트 catalog.json> <출력 png>

결과 자산(manifest.json, rig.glb, parts/*.glb, tex/*.png)을 다시 읽어 그린다. 색은 클라이언트 셰이더와 같은
식이다: 회색조 x (마스크 채널별 팔레트 색), 옷이 덮는 몸 구역은 지운다. 모양이 없는 값은 catalog.STAND_IN
의 대신 모양으로 그리고 이름 뒤에 "*" 와 대신 쓴 값을 적는다. 자세는 Idle_Loop 첫 장면이다.
"""

import json
import math
import sys
from pathlib import Path

import bmesh
import bpy

# 저장소에 __pycache__ 를 남기지 않는다
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import catalog  # noqa: E402

ORDER = ["body", "hair", "beard", "torso", "arms", "hands", "legs", "feet"]
SLOT = {"hair": "hair_c", "beard": "hair_c", "torso": "torso_c", "arms": "torso_c", "legs": "legs_c", "feet": "feet_c"}
# 검수용 색(기본값보다 구역이 잘 보이게)
PICK = {"skin": "skin_4", "hair_c": "hc_copper", "torso_c": "cl_teal", "legs_c": "cl_ochre", "feet_c": "fc_tan"}
PER_ROW = 12
CELL_W, FIG_W, ROW_H = 1.5, 0.62, 2.75
PX_PER_M = 120


def srgb_to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_rgb(h: str) -> tuple:
    h = h.lstrip("#")
    return tuple(srgb_to_linear(int(h[i:i + 2], 16) / 255) for i in (0, 2, 4)) + (1.0,)


class Library:
    def __init__(self, root: Path, manifest: dict):
        self.root = root
        self.manifest = manifest
        self.coll = bpy.data.collections.new("lib")
        self.meshes: dict[str, list] = {}
        self.culled: dict = {}
        self.materials: dict = {}
        self.images: dict = {}
        objs = self._import(root / manifest["rig"])
        self.rig = next(o for o in objs if o.type == "ARMATURE")
        for o in objs:
            if o.type == "MESH":
                bpy.data.objects.remove(o, do_unlink=True)

    def _import(self, path: Path) -> list:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=str(path))
        objs = [o for o in bpy.data.objects if o not in before]
        for o in objs:
            for c in list(o.users_collection):
                c.objects.unlink(o)
            self.coll.objects.link(o)
        return objs

    def part(self, rel: str) -> list:
        if rel not in self.meshes:
            objs = self._import(self.root / rel)
            # 가져오기가 뼈 모양으로 만드는 Icosphere 는 뺀다
            self.meshes[rel] = [o for o in objs if o.type == "MESH" and o.vertex_groups]
            for o in objs:
                if o not in self.meshes[rel]:
                    bpy.data.objects.remove(o, do_unlink=True)
        return self.meshes[rel]

    def body_mesh(self, obj, hidden: frozenset):
        """덮인 구역의 점(가장 큰 가중치 뼈 기준)을 지운 메시 사본."""
        key = (obj.name, hidden)
        if key not in self.culled:
            me = obj.data.copy()
            if hidden:
                names = {g.index: g.name for g in obj.vertex_groups}
                bm = bmesh.new()
                bm.from_mesh(me)
                layer = bm.verts.layers.deform.verify()
                doomed = []
                for v in bm.verts:
                    d = v[layer]
                    if d and names.get(max(d.items(), key=lambda kv: kv[1])[0]) in hidden:
                        doomed.append(v)
                bmesh.ops.delete(bm, geom=doomed, context="VERTS")
                bm.to_mesh(me)
                bm.free()
            self.culled[key] = me
        return self.culled[key]

    def image(self, rel: str, colour: bool):
        if rel not in self.images:
            img = bpy.data.images.load(str(self.root / rel))
            img.colorspace_settings.name = "sRGB" if colour else "Non-Color"
            img.alpha_mode = "CHANNEL_PACKED"
            self.images[rel] = img
        return self.images[rel]

    def material(self, name: str, tints: dict):
        """tints: skin, hair, slot, torso_c, legs_c, feet_c → 선형 RGBA. 형식 2판 mask_colours 를 따른다."""
        entry = self.manifest["materials"][name]
        mid = srgb_to_linear(entry.get("mid", 0.5))
        neutral = (mid, mid, mid, 1.0)

        def colour_of(key: str):
            named = {"skin": tints["skin"], "hair": tints["hair"], "slot": tints.get("slot", neutral),
                     "torso": tints["torso_c"], "legs": tints["legs_c"], "feet": tints["feet_c"], "none": neutral}
            return named[key] if key in named else hex_rgb(key)

        base = colour_of(entry["colour"])
        channels = {"r": "skin", "g": "hair", "b": "slot", "a": entry.get("accent", "none")}
        channels.update(entry.get("mask_colours", {}))
        chan_rgb = {c: colour_of(v) for c, v in channels.items()}
        key = (name, base, tuple(sorted(chan_rgb.items())))
        if key in self.materials:
            return self.materials[key]
        mat = bpy.data.materials.new(name)
        nt = mat.node_tree
        nodes, links = nt.nodes, nt.links
        bsdf = nodes["Principled BSDF"]
        bsdf.inputs["Roughness"].default_value = 0.9
        gray = nodes.new("ShaderNodeTexImage")
        gray.image = self.image(entry["tex"], True)
        div = nodes.new("ShaderNodeMath")
        div.operation = "DIVIDE"
        div.inputs[1].default_value = mid
        links.new(gray.outputs["Color"], div.inputs[0])
        k = nodes.new("ShaderNodeMath")
        k.operation = "MINIMUM"
        k.inputs[1].default_value = 1.7
        links.new(div.outputs[0], k.inputs[0])

        def rgb(c):
            n = nodes.new("ShaderNodeRGB")
            n.outputs[0].default_value = c
            return n.outputs[0]

        tint = rgb(base)
        if "mask" in entry:
            mask = nodes.new("ShaderNodeTexImage")
            mask.image = self.image(entry["mask"], False)
            sep = nodes.new("ShaderNodeSeparateColor")
            links.new(mask.outputs["Color"], sep.inputs[0])
            chans = [(sep.outputs[0], chan_rgb["r"]), (sep.outputs[1], chan_rgb["g"]),
                     (sep.outputs[2], chan_rgb["b"]), (mask.outputs["Alpha"], chan_rgb["a"])]
            for weight, c in chans:
                mix = nodes.new("ShaderNodeMix")
                mix.data_type = "RGBA"
                mix.clamp_factor = True
                links.new(weight, mix.inputs["Factor"])
                links.new(tint, mix.inputs[6])
                mix.inputs[7].default_value = c
                tint = mix.outputs[2]
        out = nodes.new("ShaderNodeVectorMath")
        out.operation = "SCALE"
        links.new(tint, out.inputs[0])
        links.new(k.outputs[0], out.inputs["Scale"])
        links.new(out.outputs[0], bsdf.inputs["Base Color"])
        self.materials[key] = mat
        return mat


def resolve(manifest: dict, value: str, body: str):
    seen = []
    while value and value not in seen:
        seen.append(value)
        entry = manifest["parts"].get(value)
        if entry is not None and body in entry:
            return value, entry
        value = catalog.STAND_IN.get(value, "")
    return None, None


def figure(lib: Library, look: dict, tints: dict, x: float, z: float, action, yaw: float = -25.0) -> None:
    # 동작이 뼈대 객체의 변환도 움직이므로 빈 객체를 부모로 두고 그것을 옮기고 돌린다
    pivot = bpy.data.objects.new("pivot", None)
    bpy.context.scene.collection.objects.link(pivot)
    pivot.location = (x, 0, z)
    pivot.rotation_euler = (0, 0, math.radians(yaw))
    arm = lib.rig.copy()
    bpy.context.scene.collection.objects.link(arm)
    arm.parent = pivot
    arm.animation_data_create()
    arm.animation_data.action = action
    arm.animation_data.action_slot = action.slots[0]
    body = look["body"]
    hidden = set()
    pieces = []
    for part in ORDER:
        drawn, entry = resolve(lib.manifest, look[part], body)
        if entry is None:
            continue
        for c in entry.get("covers", []):
            hidden.update(lib.manifest["body_regions"][c])
        pieces += [(part, rel) for rel in entry[body]]
    for part, rel in pieces:
        for src in lib.part(rel):
            o = src.copy()
            if part == "body":
                o.data = lib.body_mesh(src, frozenset(hidden))
            bpy.context.scene.collection.objects.link(o)
            o.parent = arm
            for m in o.modifiers:
                if m.type == "ARMATURE":
                    m.object = arm
            t = dict(tints)
            if part in SLOT:
                t["slot"] = tints[SLOT[part]]
            for slot in o.material_slots:
                name = slot.material.name.split(".")[0]
                slot.link = "OBJECT"
                slot.material = lib.material(name, t)


def label(text: str, x: float, z: float, size: float = 0.16) -> None:
    curve = bpy.data.curves.new("label", "FONT")
    curve.body = text
    curve.size = size
    curve.align_x = "CENTER"
    obj = bpy.data.objects.new("label", curve)
    obj.location = (x, -1.0, z)
    obj.rotation_euler = (math.radians(90), 0, 0)
    mat = bpy.data.materials.get("label") or bpy.data.materials.new("label")
    mat.diffuse_color = (0, 0, 0, 1)
    nodes = mat.node_tree.nodes
    nodes["Principled BSDF"].inputs["Base Color"].default_value = (0, 0, 0, 1)
    nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    curve.materials.append(mat)
    bpy.context.scene.collection.objects.link(obj)


def main() -> int:
    argv = sys.argv[sys.argv.index("--") + 1:]
    root, cat_path, out = (Path(a).resolve() for a in argv[:3])
    bpy.ops.wm.read_factory_settings(use_empty=False)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    manifest = json.loads((root / "manifest.json").read_text(encoding="utf-8"))
    cat = json.loads(cat_path.read_text(encoding="utf-8"))
    rgb = {c["id"]: c["rgb"] for pal in cat["palettes"].values() for c in pal}
    tints = {"skin": hex_rgb(rgb[PICK["skin"]]), "hair": hex_rgb(rgb[PICK["hair_c"]])}
    for key in ("hair_c", "torso_c", "legs_c", "feet_c"):
        tints[key] = hex_rgb(rgb[PICK[key]])
    lib = Library(root, manifest)
    action = bpy.data.actions[manifest["anims"]["idle"]]
    default = {p: cat["parts"][p]["default"] for p in ORDER}

    rows = []
    for part in ORDER:
        values = cat["parts"][part]["values"]
        for i in range(0, len(values), PER_ROW):
            rows.append((part, values[i:i + PER_ROW]))
    for r, (part, values) in enumerate(rows):
        z = -r * ROW_H
        label(part, -0.9, z + 0.9, 0.3)
        for c, value in enumerate(values):
            cx = c * CELL_W + CELL_W / 2
            bodies = [value] if part == "body" else ["body_1", "body_2"]
            for b, body in enumerate(bodies):
                look = dict(default, body=body)
                look[part] = value
                x = cx + (b - (len(bodies) - 1) / 2) * FIG_W
                figure(lib, look, tints, x, z, action)
            drawn, _ = resolve(manifest, value, "body_1" if part != "body" else value)
            label(value.split("_", 1)[1] if part != "body" else value, cx, z - 0.22)
            if drawn != value:
                label("* " + (drawn.split("_", 1)[1] if drawn else "-"), cx, z - 0.42, 0.13)

    scene = bpy.context.scene
    scene.frame_set(int(action.frame_range[0]))
    width = PER_ROW * CELL_W + 1.6
    height = len(rows) * ROW_H + 0.4
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = max(width, height)
    cam = bpy.data.objects.new("cam", cam_data)
    tilt = math.radians(12)
    cx, cz = width / 2 - 1.2, -(len(rows) - 1) * ROW_H / 2 + 0.6
    cam.location = (cx, -30 * math.cos(tilt), cz + 30 * math.sin(tilt))
    cam.rotation_euler = (math.radians(90) - tilt, 0, 0)
    scene.collection.objects.link(cam)
    scene.camera = cam
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
    scene.collection.objects.link(sun)
    scene.world = bpy.data.worlds.new("world")
    scene.world.color = (0.55, 0.55, 0.55)
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = int(width * PX_PER_M)
    scene.render.resolution_y = int(height * PX_PER_M)
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str(out)
    bpy.ops.render.render(write_still=True)
    print("검수 장면", out, scene.render.resolution_x, "x", scene.render.resolution_y)
    return 0


if __name__ == "__main__":
    try:
        code = main()
    except Exception:
        import traceback
        traceback.print_exc()
        code = 1
    sys.stdout.flush()
    import os
    os._exit(code)
