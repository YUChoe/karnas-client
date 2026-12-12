"""rig: Universal Animation Library 뼈대에서 손가락·끝 뼈를 빼고 쓸 동작만 남긴다."""

import bpy

from . import ops


def channelbags(action):
    for layer in action.layers:
        for strip in layer.strips:
            yield from strip.channelbags


def build(ual_path: str, keep_anims: list[str]):
    objs = ops.import_gltf(ual_path)
    rig = next(o for o in objs if o.type == "ARMATURE")
    ops.remove([o for o in objs if o is not rig])
    rig.name = "Armature"
    rig.data.name = "Armature"
    with bpy.context.temp_override(active_object=rig, object=rig, selected_objects=[rig]):
        bpy.ops.object.mode_set(mode="EDIT")
        for eb in list(rig.data.edit_bones):
            if ops.merged_bone(eb.name) is not None:
                rig.data.edit_bones.remove(eb)
        bpy.ops.object.mode_set(mode="OBJECT")
    bones = {b.name for b in rig.data.bones}
    for action in list(bpy.data.actions):
        if action.name not in keep_anims:
            bpy.data.actions.remove(action)
            continue
        for cb in channelbags(action):
            for fc in list(cb.fcurves):
                # pose.bones["이름"].…
                name = fc.data_path.split('"')[1] if fc.data_path.startswith("pose.bones") else None
                if name is not None and name not in bones:
                    cb.fcurves.remove(fc)
    missing = [a for a in keep_anims if a not in bpy.data.actions]
    if missing:
        raise KeyError(f"동작이 없다: {missing}")
    rig.animation_data_clear()
    for pb in rig.pose.bones:
        pb.matrix_basis.identity()
    return rig


def export_name(action: str) -> str:
    """내보낼 동작 이름. Godot 가져오기는 이름 끝 `_Loop` 를 떼고 반복으로 바꾸므로 미리 뗀다(반복은 클라이언트가 정한다)."""
    return action.removesuffix("_Loop")


def export(rig, path: str, anims: list[str]) -> None:
    """뼈대 + 동작만 담는다. Godot 가 Skeleton3D 를 만들도록 뼈 하나에 묶인 아주 작은 삼각형을 하나 둔다."""
    me = bpy.data.meshes.new("RigAnchor")
    me.from_pydata([(0, 0, 0), (0.001, 0, 0), (0, 0, 0.001)], [], [(0, 1, 2)])
    anchor = bpy.data.objects.new("RigAnchor", me)
    bpy.context.scene.collection.objects.link(anchor)
    g = anchor.vertex_groups.new(name="root")
    g.add([0, 1, 2], 1.0, "REPLACE")
    ops.bind(anchor, rig)
    # 동작마다 NLA 트랙 하나(내보내기가 트랙 이름을 동작 이름으로 쓴다)
    rig.animation_data_create()
    for name in anims:
        track = rig.animation_data.nla_tracks.new()
        track.name = export_name(name)
        action = bpy.data.actions[name]
        strip = track.strips.new(export_name(name), int(action.frame_range[0]), action)
        strip.name = export_name(name)
        track.mute = True
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    anchor.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_animations=True,
        export_animation_mode="NLA_TRACKS", export_skins=True, export_morph=False,
        export_materials="NONE", export_def_bones=False, export_anim_slide_to_zero=True,
        export_force_sampling=True, export_optimize_animation_size=True,
    )
    ops.remove([anchor])
    rig.animation_data_clear()
