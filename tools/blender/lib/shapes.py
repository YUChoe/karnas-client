"""머리·수염 스크립트 변형: 두피 쪽으로 줄이기, 기본 도형(타원체·관) 덧붙이기, 구역 자르기.

좌표는 rig 휴식 자세(Blender, Z 위, 앞 -Y, 미터). 머리 틀(HeadFrame)은 그 체형의 짧게 깎은 머리(Buzzed)의
경계 상자로 정해, 덧붙이는 도형을 체형마다 두피에 맞춰 놓는다.
"""

import math

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

from . import ops

# 높이(z) → 뼈 가중치. 머리 아래로 늘어지는 꼬리·땋음이 목·등을 따라가게
HEIGHT_BONES = [(1.60, "Head"), (1.52, "neck_01"), (1.42, "spine_03")]


class HeadFrame:
    """두피에 붙는 짧은 머리 메시의 경계 상자: 가운데와 반지름. at(nx, ny, nz) 는 정규 좌표 → 위치."""

    def __init__(self, cap):
        co = np.array([v.co for v in cap.data.vertices])
        lo, hi = co.min(axis=0), co.max(axis=0)
        self.center = Vector((lo + hi) / 2)
        self.radius = Vector((hi - lo) / 2)

    def at(self, nx: float, ny: float, nz: float) -> Vector:
        r = self.radius
        return self.center + Vector((nx * r.x, ny * r.y, nz * r.z))


def surface(body) -> BVHTree:
    bm = ops.bmesh_of(body)
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    return tree


def on_surface(tree: BVHTree, points: list[Vector], lift: float) -> list[Vector]:
    """점을 몸 겉면의 가장 가까운 점에서 법선 쪽으로 lift 만큼 띄운 자리로."""
    out = []
    for p in points:
        q, n, _, _ = tree.find_nearest(p)
        out.append(q + n * lift if q is not None else p)
    return out


def shrink_to(obj, tree: BVHTree, factor, offset: float = 0.0015) -> None:
    """점을 몸 겉면 쪽으로 당긴다: p + (v - p) * factor(v). 겉면에서 offset 보다 안으로는 들어가지 않는다."""
    for v in obj.data.vertices:
        p, n, _, _ = tree.find_nearest(v.co)
        if p is None:
            continue
        k = factor(v.co) if callable(factor) else factor
        d = v.co - p
        out = max(d.dot(n) * k, offset)
        v.co = p + n * out + (d - n * d.dot(n)) * k
    obj.data.update()


def mirror_x(obj) -> None:
    obj.data.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
    obj.data.flip_normals()
    # 좌우 뼈 이름은 머리 메시에 없다(Head 하나)
    obj.data.update()


def rotate_region(obj, pivot: Vector, axis: str, angle_of) -> None:
    """점마다 angle_of(co) 라디안만큼 pivot 둘레로 돌린다."""
    for v in obj.data.vertices:
        a = angle_of(v.co)
        if a:
            v.co = pivot + Matrix.Rotation(a, 3, axis) @ (v.co - pivot)
    obj.data.update()


def keep_faces(obj, inside) -> None:
    """inside(점 좌표) 가 모든 꼭짓점에서 참인 면만 남긴다."""
    cos = [v.co.copy() for v in obj.data.vertices]
    ops.delete_faces(obj, lambda vs: not all(inside(cos[i]) for i in vs))


class Builder:
    """기본 도형을 쌓아 메시 하나로 만든다. UV 는 기준 머리 메시의 가장 가까운 점에서, 가중치는 높이로."""

    def __init__(self):
        self.bm = bmesh.new()

    def ellipsoid(self, center: Vector, radii, rot=(0, 0, 0), segments=(10, 6)) -> None:
        tmp = bmesh.new()
        bmesh.ops.create_uvsphere(tmp, u_segments=segments[0], v_segments=segments[1], radius=1.0)
        m = Matrix.Translation(center) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Diagonal((*radii, 1.0))
        bmesh.ops.transform(tmp, matrix=m, verts=tmp.verts)
        self._merge(tmp)

    def tube(self, points: list[Vector], radii: list[float], sides: int = 8, cap: bool = True) -> None:
        """점을 잇는 관. 끝은 막는다."""
        tmp = bmesh.new()
        rings = []
        for i, p in enumerate(points):
            a = points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]
            a.normalize()
            side = a.orthogonal().normalized()
            up = a.cross(side)
            ring = []
            for k in range(sides):
                t = 2 * math.pi * k / sides
                ring.append(tmp.verts.new(p + (side * math.cos(t) + up * math.sin(t)) * radii[i]))
            rings.append(ring)
        for r0, r1 in zip(rings, rings[1:]):
            for k in range(sides):
                tmp.faces.new((r0[k], r0[(k + 1) % sides], r1[(k + 1) % sides], r1[k]))
        if cap:
            tmp.faces.new(list(reversed(rings[0])))
            tmp.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        self._merge(tmp)

    def braid(self, points: list[Vector], radius: float, taper: float = 0.6, closed: bool = False) -> None:
        """땋은 머리: 길을 따라 엇갈려 기운 타원체를 서로 겹치게 잇는다."""
        total = sum((points[i + 1] - points[i]).length for i in range(len(points) - 1))
        n = max(3, math.ceil(total / (radius * 1.25)) + 1)
        path = _resample(points, n)
        if closed:
            path = path[:-1]
        step = total / (n - 1)
        for i, p in enumerate(path):
            a = path[(i + 1) % len(path)] - path[i - 1] if closed else                 path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
            r = radius * (1 - (1 - taper) * i / max(1, len(path) - 1))
            q = a.to_track_quat("Z", "Y")
            tilt = Matrix.Rotation(0.5 if i % 2 else -0.5, 4, "Y")
            m = Matrix.Translation(p) @ q.to_matrix().to_4x4() @ tilt @                 Matrix.Diagonal((r, r * 0.8, max(r * 1.1, step * 0.85), 1))
            tmp = bmesh.new()
            bmesh.ops.create_uvsphere(tmp, u_segments=8, v_segments=5, radius=1.0)
            bmesh.ops.transform(tmp, matrix=m, verts=tmp.verts)
            self._merge(tmp)

    def _merge(self, tmp) -> None:
        me = bpy.data.meshes.new("tmp")
        tmp.to_mesh(me)
        tmp.free()
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)

    def finish(self, name: str, like) -> bpy.types.Object:
        """like(기준 머리 메시)의 재질·가장 가까운 점 UV 를 받고, 높이로 뼈 가중치를 단 객체."""
        me = bpy.data.meshes.new(name)
        self.bm.to_mesh(me)
        self.bm.free()
        obj = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(obj)
        for slot in like.material_slots:
            obj.data.materials.append(slot.material)
        _transfer_uv(like, obj)
        names = [b for _, b in HEIGHT_BONES]
        w = np.array([height_weights(v.co.z) for v in me.vertices])
        ops.set_weights(obj, names, w)
        me.shade_smooth()
        return obj


def height_weights(z: float) -> list[float]:
    (z0, _), (z1, _), (z2, _) = HEIGHT_BONES
    if z >= z0:
        return [1, 0, 0]
    if z >= z1:
        t = (z0 - z) / (z0 - z1)
        return [1 - t, t, 0]
    if z >= z2:
        t = (z1 - z) / (z1 - z2)
        return [0, 1 - t, t]
    return [0, 0, 1]


def _resample(points: list[Vector], n: int) -> list[Vector]:
    seg = [(points[i + 1] - points[i]).length for i in range(len(points) - 1)]
    total = sum(seg)
    out = []
    for k in range(n):
        d = total * k / max(1, n - 1)
        for i, s in enumerate(seg):
            if d <= s or i == len(seg) - 1:
                out.append(points[i].lerp(points[i + 1], min(1.0, d / s if s else 0)))
                break
            d -= s
    return out


def _transfer_uv(src, dst) -> None:
    """dst 꼭짓점마다 src 의 가장 가까운 꼭짓점 UV(그 점의 첫 루프)를 쓴다."""
    uv_src = src.data.uv_layers[0].data
    first = {}
    for loop in src.data.loops:
        first.setdefault(loop.vertex_index, uv_src[loop.index].uv.copy())
    kd = KDTree(len(src.data.vertices))
    for v in src.data.vertices:
        kd.insert(v.co, v.index)
    kd.balance()
    layer = dst.data.uv_layers.new(name="UVMap")
    for loop in dst.data.loops:
        _, idx, _ = kd.find(dst.data.vertices[loop.vertex_index].co)
        layer.data[loop.index].uv = first.get(idx, (0.5, 0.5))


def join_to(base, extra) -> bpy.types.Object:
    """base 에 extra 를 합친다(재질은 이름이 같으면 같은 칸)."""
    return ops.join([base, extra], base.name)
