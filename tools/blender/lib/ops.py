"""Blender 헤드리스 작업에 공통으로 쓰는 메시·뼈대 연산."""

import bpy
import numpy as np

from . import gltf_math

FINGERS = ("thumb", "index", "middle", "ring", "pinky")
# 손가락·끝 뼈를 빼고 남는 뼈로 가중치를 옮긴다
LEAF_TO = {"ball_leaf_l": "ball_l", "ball_leaf_r": "ball_r"}


def merged_bone(name: str) -> str | None:
    """빼는 뼈면 가중치를 넘길 뼈 이름, 남기는 뼈면 None."""
    if name in LEAF_TO:
        return LEAF_TO[name]
    for f in FINGERS:
        if name.startswith(f + "_"):
            return "hand_" + name[-1]
    return None


def import_gltf(path: str) -> list[bpy.types.Object]:
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path, merge_vertices=True, import_shading="SMOOTH")
    return [o for o in bpy.data.objects if o not in before]


def remove(objs) -> None:
    for o in list(objs):
        data = o.data if o.type == "MESH" else None
        bpy.data.objects.remove(o, do_unlink=True)
        if data is not None and data.users == 0:
            bpy.data.meshes.remove(data)


def meshes_of(objs, names=None) -> list[bpy.types.Object]:
    out = [o for o in objs if o.type == "MESH" and o.vertex_groups and not o.name.startswith("Icosphere")]
    if names is not None:
        out = [o for o in out if o.name.split(".")[0] in names]
    return out


def weights(obj) -> tuple[list[str], np.ndarray]:
    """(그룹 이름, 점 x 그룹 가중치 행렬)."""
    names = [g.name for g in obj.vertex_groups]
    w = np.zeros((len(obj.data.vertices), len(names)))
    for v in obj.data.vertices:
        for g in v.groups:
            w[v.index, g.group] = g.weight
    return names, w


def set_weights(obj, names: list[str], w: np.ndarray, limit: int = 4) -> None:
    """가중치를 통째로 다시 쓴다. 점마다 큰 것 limit 개만 남기고 합을 1 로."""
    for g in list(obj.vertex_groups):
        obj.vertex_groups.remove(g)
    groups = [obj.vertex_groups.new(name=n) for n in names]
    w = w.copy()
    if limit and w.shape[1] > limit:
        order = np.argsort(-w, axis=1, kind="stable")
        cut = order[:, limit:]
        np.put_along_axis(w, cut, 0.0, axis=1)
    w[w < 1e-4] = 0.0
    total = w.sum(axis=1, keepdims=True)
    total[total == 0] = 1.0
    w = w / total
    for gi, g in enumerate(groups):
        idx = np.nonzero(w[:, gi])[0]
        for i in idx:
            g.add([int(i)], float(w[i, gi]), "REPLACE")
    # 빈 그룹은 지운다
    for g in list(obj.vertex_groups):
        if not np.any(w[:, names.index(g.name)]):
            obj.vertex_groups.remove(g)


def retarget(obj, part_path: str, rig_globals: dict) -> None:
    """부위 메시를 rig 휴식 자세로 옮긴다(가중치 그대로)."""
    mats = gltf_math.retarget_matrices(part_path, rig_globals)
    names, w = weights(obj)
    mw = np.array(obj.matrix_world)
    co = np.array([mw @ np.array([*v.co, 1.0]) for v in obj.data.vertices])
    out = np.zeros_like(co)
    for gi, name in enumerate(names):
        if name not in mats or not np.any(w[:, gi]):
            continue
        out += w[:, gi:gi + 1] * (co @ mats[name].T)
    total = w.sum(axis=1)
    missing = total < 1e-6
    out[missing] = co[missing]
    out[~missing] /= total[~missing, None]
    inv = np.linalg.inv(mw)
    local = out @ inv.T
    obj.data.vertices.foreach_set("co", local[:, :3].astype(np.float32).ravel())
    obj.data.update()


def merge_finger_weights(obj) -> None:
    names, w = weights(obj)
    keep = [n for n in names if merged_bone(n) is None]
    for n in [merged_bone(n) for n in names if merged_bone(n)]:
        if n not in keep:
            keep.append(n)
    out = np.zeros((w.shape[0], len(keep)))
    for gi, n in enumerate(names):
        out[:, keep.index(merged_bone(n) or n)] += w[:, gi]
    set_weights(obj, keep, out)


def dominant_bones(obj) -> list[str]:
    names, w = weights(obj)
    return [names[i] if w[k, i] > 0 else "" for k, i in enumerate(np.argmax(w, axis=1))]


def delete_faces(obj, predicate) -> int:
    """predicate(면의 점 번호 목록) 가 참인 면을 지운다. 지운 수."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    doomed = [f for f in bm.faces if predicate([v.index for v in f.verts])]
    bmesh.ops.delete(bm, geom=doomed, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    return len(doomed)


def sort_faces(obj) -> None:
    """점 순서를 좌표로, 면 순서를 재질·중심 좌표로 고정한다. 대칭 도형을 줄일 때 같은 비용의 순서가 실행마다 달라
    삼각형 순서(glb 인덱스)만 바뀌는 것을 막는다(다시 돌리면 같은 바이트)."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    vorder = sorted(range(len(bm.verts)), key=lambda i: (tuple(round(x, 6) for x in bm.verts[i].co), i))
    vrank = {i: r for r, i in enumerate(vorder)}
    bm.verts.sort(key=lambda v: vrank[v.index])
    bm.verts.index_update()

    def key(f):
        c = f.calc_center_median()
        return (f.material_index, round(c.x, 5), round(c.y, 5), round(c.z, 5),
                tuple(sorted(v.index for v in f.verts)))

    bm.faces.ensure_lookup_table()
    order = sorted(range(len(bm.faces)), key=lambda i: key(bm.faces[i]))
    rank = {i: r for r, i in enumerate(order)}
    bm.faces.sort(key=lambda f: rank[f.index])
    bm.faces.index_update()
    bm.to_mesh(obj.data)
    bm.free()


def tris(obj) -> int:
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def apply_modifier(obj, mod) -> None:
    with bpy.context.temp_override(object=obj, active_object=obj, selected_objects=[obj]):
        bpy.ops.object.modifier_apply(modifier=mod.name)


def decimate(obj, target: int) -> None:
    """삼각형 target 개 안팎으로 줄인다(collapse). 가중치·UV 는 보간된다."""
    now = tris(obj)
    if now <= target:
        return
    mod = obj.modifiers.new("decimate", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = target / now
    mod.use_collapse_triangulate = True
    apply_modifier(obj, mod)
    obj.data.validate(clean_customdata=False)


def clear_custom_normals(obj) -> None:
    with bpy.context.temp_override(object=obj, active_object=obj, selected_objects=[obj]):
        if obj.data.has_custom_normals:
            bpy.ops.mesh.customdata_custom_splitnormals_clear()
    obj.data.shade_smooth()


def join(objs, name: str):
    """메시 여러 개를 하나로. 첫 객체가 남는다."""
    if len(objs) == 1:
        objs[0].name = name
        return objs[0]
    with bpy.context.temp_override(active_object=objs[0], selected_editable_objects=objs, selected_objects=objs):
        bpy.ops.object.join()
    objs[0].name = name
    return objs[0]


def bind(obj, rig) -> None:
    """rig 뼈대에 붙인다(부모 + Armature 모디파이어). 점의 전역 위치는 그대로.

    객체 변환을 메시에 넣어 부위마다 원점·축이 rig 와 같게 한다(rig 는 전역 원점, 단위 행렬).
    """
    assert rig.matrix_world == rig.matrix_world.Identity(4), "rig 가 원점에 있지 않다"
    mw = obj.matrix_world.copy()
    for m in list(obj.modifiers):
        obj.modifiers.remove(m)
    obj.parent = None
    obj.data.transform(mw)
    obj.matrix_world.identity()
    obj.parent = rig
    obj.matrix_parent_inverse.identity()
    obj.matrix_basis.identity()
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = rig


def rename_materials(obj, mapping: dict[str, str]) -> None:
    """원본 재질 이름(접미 .001 무시) → 형식 재질 이름. 같은 이름 재질은 하나로."""
    for slot in obj.material_slots:
        if slot.material is None:
            continue
        base = slot.material.name.split(".")[0]
        new = mapping.get(base)
        if new is None:
            raise KeyError(f"{obj.name}: 모르는 재질 {slot.material.name}")
        mat = bpy.data.materials.get(new) or bpy.data.materials.new(new)
        slot.material = mat


def fit_outside(obj, body, margin: float = 0.004, bones: set[str] | None = None, smooth: int = 2) -> None:
    """옷 메시를 몸 겉면 밖으로 민다(다른 체형 옷을 입힐 때). bones 가 있으면 그 뼈가 주인 점만.

    점마다 몸 겉면의 가장 가까운 점과 그 법선을 찾고, 겉면에서 margin 보다 안쪽이면 밖으로 옮긴다.
    옮긴 양은 이웃 점에도 퍼뜨려(smooth 번, 더 큰 쪽을 남김) 주름이 생기지 않게 한다.
    두 객체 모두 같은 좌표계(rig 휴식 자세, 객체 변환 단위 행렬)라고 본다.
    """
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    bm = bmesh_of(body)
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    dom = dominant_bones(obj) if bones else None
    n = len(obj.data.vertices)
    move = np.zeros((n, 3))
    for v in obj.data.vertices:
        if dom is not None and dom[v.index] not in bones:
            continue
        p, nb, _, _ = tree.find_nearest(v.co)
        if p is None:
            continue
        d = (v.co - p).dot(nb)
        if d < margin:
            move[v.index] = np.array(nb) * (margin - d)
    edges = np.array([e.vertices[:] for e in obj.data.edges])
    for _ in range(smooth):
        acc = move.copy()
        cnt = np.ones(n)
        np.add.at(acc, edges[:, 0], move[edges[:, 1]])
        np.add.at(acc, edges[:, 1], move[edges[:, 0]])
        np.add.at(cnt, edges[:, 0], 1)
        np.add.at(cnt, edges[:, 1], 1)
        avg = acc / cnt[:, None]
        keep = np.linalg.norm(move, axis=1) >= np.linalg.norm(avg, axis=1)
        move = np.where(keep[:, None], move, avg)
    for v in obj.data.vertices:
        if move[v.index].any():
            v.co += Vector(move[v.index])
    obj.data.update()


def bmesh_of(obj):
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.transform(obj.matrix_world)
    return bm
