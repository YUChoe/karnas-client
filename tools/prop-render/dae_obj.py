#!/usr/bin/env python3
"""COLLADA(.dae) 의 지오메트리 하나를 OBJ 로 바꾼다. Blender 5 에는 .dae 불러오기가 없다.

    python tools/prop-render/dae_obj.py <dae> <지오메트리 이름> <결과.obj> [--tint b3946c]

면과 UV 만 옮긴다. y 가 위인 모델이라 OBJ 관례와 같다. 텍스처는 .dae 옆의 `3td_<재질 이름 앞부분>*.jpg` 를 찾아
밝기 무늬만 남기고 --tint 색으로 물들인다(잿빛 벽돌을 폐허 벽의 모랫빛에 맞춘다).
"""

import argparse
import sys
import xml.etree.ElementTree as ElementTree
from pathlib import Path

from PIL import Image

NS = {"c": "http://www.collada.org/2005/11/COLLADASchema"}


def sources(mesh):
    """<source> 의 id → 값 묶음 목록. 꼭짓점 이름은 그 위치 <source> 를 가리킨다."""
    found = {}
    for s in mesh.findall("c:source", NS):
        stride = int(s.find(".//c:accessor", NS).get("stride"))
        values = [float(v) for v in s.find("c:float_array", NS).text.split()]
        found["#" + s.get("id")] = [values[i:i + stride] for i in range(0, len(values), stride)]
    verts = mesh.find("c:vertices", NS)
    found["#" + verts.get("id")] = found[verts.find("c:input", NS).get("source")]
    return found, "#" + verts.get("id")


def tinted(path, tint):
    """밝기를 평균으로 나눠 무늬만 남기고 tint(sRGB) 를 곱한다."""
    image = Image.open(path).convert("L")
    small = image.resize((64, 64))
    mean = sum(small.tobytes()) / (64 * 64)
    bands = [image.point([min(255, int(c * (0.45 + 0.55 * q / mean))) for q in range(256)]) for c in tint]
    return Image.merge("RGB", bands)


def convert(dae, name, out, tint):
    root = ElementTree.parse(dae).getroot()
    mesh = next(g for g in root.iter("{%s}geometry" % NS["c"]) if g.get("name") == name).find("c:mesh", NS)
    values, positions = sources(mesh)
    faces, uvs, materials = [], [], []
    for group in mesh.findall("c:triangles", NS) + mesh.findall("c:polylist", NS):
        inputs = group.findall("c:input", NS)
        width = max(int(i.get("offset")) for i in inputs) + 1
        at = {i.get("semantic"): int(i.get("offset")) for i in inputs if i.get("set") in (None, "0", "1")}
        uv = next(values[i.get("source")] for i in inputs if i.get("semantic") == "TEXCOORD")
        index = [int(v) for v in group.find("c:p", NS).text.split()]
        counts = group.find("c:vcount", NS)
        counts = [int(v) for v in counts.text.split()] if counts is not None else [3] * int(group.get("count"))
        materials.append(group.get("material"))
        faces.append("usemtl " + group.get("material"))
        k = 0
        for count in counts:
            corners = []
            for _ in range(count):
                uvs.append(uv[index[k + at["TEXCOORD"]]][:2])
                corners.append("%d/%d" % (index[k + at["VERTEX"]] + 1, len(uvs)))
                k += width
            faces.append("f " + " ".join(corners))
    out.parent.mkdir(parents=True, exist_ok=True)
    table = []
    for material in sorted(set(materials)):
        photo = sorted(p for p in dae.parent.glob("3td_*.jpg") if p.name[4:8] == material[:4])[0]
        tinted(photo, tint).save(out.parent / (photo.stem + ".png"))
        table += ["newmtl " + material, "map_Kd %s.png" % photo.stem]
    lines = ["mtllib %s.mtl" % out.stem] + ["v %g %g %g" % tuple(p[:3]) for p in values[positions]]
    lines += ["vt %g %g" % tuple(u) for u in uvs] + faces
    out.with_suffix(".mtl").write_text("\n".join(table) + "\n", encoding="utf-8")
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("dae", type=Path)
    parser.add_argument("name")
    parser.add_argument("out", type=Path)
    parser.add_argument("--tint", default="b3946c")
    args = parser.parse_args()
    convert(args.dae, args.name, args.out, [int(args.tint[i:i + 2], 16) for i in (0, 2, 4)])
    return 0


if __name__ == "__main__":
    sys.exit(main())
