"""부위 메시 읽기(rig 휴식 자세로 옮기기 · 손가락 가중치 합치기)와 glb 내보내기."""

import bpy

from . import ops

UBC = "ubc/Base Characters/Godot - UE/"
HAIR = "ubc/Hairstyles/Rigged to Head Bone/glTF (Godot -Unreal)/"
MCO = "mco/Legacy/Exports/glTF (Godot-Unreal)/Modular Parts/"

# 원본 재질 → 형식 재질(manifest materials 열쇠)
MAT = {
    "MI_Superhero_Male": "M_Skin_M", "MI_Superhero_Female": "M_Skin_F",
    "MI_Regular_Male": "M_SkinR_M", "MI_Regular_Female": "M_SkinR_F",
    "MI_Hair_1": "M_Hair_1", "MI_Hair_2": "M_Hair_2", "MI_Eyes": "M_Eyes",
    "MI_Peasant": "M_Peasant", "MI_Ranger": "M_Ranger",
}


class Context:
    """한 번 돌리는 동안 함께 쓰는 값: 팩을 푼 폴더, rig, rig 뼈 전역 행렬."""

    def __init__(self, packs: str, rig, rig_globals: dict):
        self.packs = packs.rstrip("/\\") + "/"
        self.rig = rig
        self.rig_globals = rig_globals
        # 무늬 텍스처 작업: 이름 → (바탕 회색조 이름, 회색조 → 회색조 함수). textures.build 가 그린다
        self.textures: dict = {}


def load(ctx: Context, rel: str, meshes: list[str] | None = None, materials: dict[str, str] = MAT):
    """팩 안 gltf 하나의 메시들을 rig 휴식 자세로 옮겨 돌려준다(뼈대·나머지는 지운다)."""
    path = ctx.packs + rel
    objs = ops.import_gltf(path)
    keep = ops.meshes_of(objs, meshes)
    if meshes is not None and len(keep) != len(meshes):
        raise KeyError(f"{rel}: 메시 {meshes} 중 {[o.name for o in keep]} 만 있다")
    ops.remove([o for o in objs if o not in keep])
    for o in keep:
        ops.retarget(o, path, ctx.rig_globals)
        # 객체 변환을 메시에 넣는다(모든 조각이 rig 와 같은 좌표계)
        mw = o.matrix_world.copy()
        o.parent = None
        o.data.transform(mw)
        o.matrix_world.identity()
        ops.merge_finger_weights(o)
        ops.clear_custom_normals(o)
        if materials:
            ops.rename_materials(o, materials)
    return keep


def finish(ctx: Context, objs: list, name: str):
    """하나로 합쳐 rig 에 붙인다(삼각형 줄이기는 조각마다 미리 한다)."""
    obj = ops.join(objs, name)
    obj.data.name = name
    ops.sort_faces(obj)
    # 줄인 뒤 가중치를 다시 4 개 이하·합 1 로
    names, w = ops.weights(obj)
    ops.set_weights(obj, names, w)
    ops.bind(obj, ctx.rig)
    return obj


def export(ctx: Context, obj, path: str) -> dict:
    """부위 하나(메시 + rig 뼈대)를 glb 로. 재질은 이름만(텍스처 없음)."""
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    ctx.rig.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_animations=False,
        export_skins=True, export_morph=False, export_materials="EXPORT", export_image_format="NONE",
        export_def_bones=False, export_tangents=False, export_vertex_color="NONE", export_extras=False,
    )
    return {"tris": ops.tris(obj), "materials": sorted({s.material.name for s in obj.material_slots if s.material})}
