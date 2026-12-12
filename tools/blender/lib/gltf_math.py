"""glTF 파일에서 뼈 행렬을 직접 읽는다(Blender 가져오기의 뼈 방향 보정과 무관한 원래 값).

부위 메시를 rig(Universal Animation Library 뼈대)의 휴식 자세로 옮길 때 쓴다.
점 v(glTF 공간) → sum_j w_j * G_rig(j) @ IBM_part(j) @ v. 시범에서 Godot 가 실행 중에 하던
계산(뼈 이름으로 묶기)과 같다.
"""

import json
import struct
from pathlib import Path

import numpy as np

# glTF(Y 위, +Z 앞) → Blender(Z 위, -Y 앞)
TO_BLENDER = np.array([[1, 0, 0, 0], [0, 0, -1, 0], [0, 1, 0, 0], [0, 0, 0, 1]], dtype=np.float64)
TO_GLTF = TO_BLENDER.T

_COMPONENTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
_DTYPES = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}


def load(path: str) -> tuple[dict, list[bytes]]:
    """gltf(외부 .bin) 또는 glb 를 읽어 (JSON, 버퍼 목록)을 돌려준다."""
    p = Path(path)
    data = p.read_bytes()
    if data[:4] == b"glTF":
        length = struct.unpack_from("<I", data, 12)[0]
        doc = json.loads(data[20:20 + length])
        rest = data[20 + length:]
        bin_len = struct.unpack_from("<I", rest, 0)[0]
        return doc, [rest[8:8 + bin_len]]
    doc = json.loads(data)
    buffers = [(p.parent / b["uri"]).read_bytes() for b in doc.get("buffers", [])]
    return doc, buffers


def accessor(doc: dict, buffers: list[bytes], index: int) -> np.ndarray:
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    n = _COMPONENTS[acc["type"]]
    dtype = _DTYPES[acc["componentType"]]
    offset = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    arr = np.frombuffer(buffers[view["buffer"]], dtype=dtype, count=acc["count"] * n, offset=offset)
    return arr.reshape(acc["count"], n).astype(np.float64)


def _local(node: dict) -> np.ndarray:
    if "matrix" in node:
        return np.array(node["matrix"], dtype=np.float64).reshape(4, 4).T
    t = node.get("translation", [0, 0, 0])
    x, y, z, w = node.get("rotation", [0, 0, 0, 1])
    s = node.get("scale", [1, 1, 1])
    r = np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ])
    m = np.eye(4)
    m[:3, :3] = r * np.array(s)
    m[:3, 3] = t
    return m


def node_globals(doc: dict) -> dict[int, np.ndarray]:
    nodes = doc["nodes"]
    parent = {}
    for i, n in enumerate(nodes):
        for c in n.get("children", []):
            parent[c] = i
    out: dict[int, np.ndarray] = {}

    def glob(i: int) -> np.ndarray:
        if i not in out:
            m = _local(nodes[i])
            out[i] = glob(parent[i]) @ m if i in parent else m
        return out[i]

    for i in range(len(nodes)):
        glob(i)
    return out


def joint_globals(path: str) -> dict[str, np.ndarray]:
    """뼈 이름 → 휴식 자세 전역 행렬(glTF 공간). 첫 skin 의 joints."""
    doc, _ = load(path)
    g = node_globals(doc)
    joints = doc["skins"][0]["joints"]
    return {doc["nodes"][j]["name"]: g[j] for j in joints}


def inverse_binds(path: str) -> dict[str, np.ndarray]:
    """뼈 이름 → inverseBindMatrix. 모든 skin 을 모으고, 같은 이름이 다르면 오류."""
    doc, buffers = load(path)
    out: dict[str, np.ndarray] = {}
    for skin in doc.get("skins", []):
        mats = accessor(doc, buffers, skin["inverseBindMatrices"])
        for j, m in zip(skin["joints"], mats):
            name = doc["nodes"][j]["name"]
            mat = m.reshape(4, 4).T
            if name in out and not np.allclose(out[name], mat, atol=1e-4):
                raise ValueError(f"{path}: 뼈 {name} 의 inverseBindMatrix 가 skin 마다 다르다")
            out[name] = mat
    return out


def retarget_matrices(part_path: str, rig_globals: dict[str, np.ndarray]) -> dict[str, np.ndarray]:
    """뼈 이름 → Blender 공간에서 점에 곱할 행렬(부위 바인드 자세 → rig 휴식 자세)."""
    ibm = inverse_binds(part_path)
    out = {}
    for name, inv in ibm.items():
        if name in rig_globals:
            out[name] = TO_BLENDER @ rig_globals[name] @ inv @ TO_GLTF
    return out
