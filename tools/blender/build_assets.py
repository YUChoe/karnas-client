"""외형 2단계 3D 자산을 만든다(Blender 헤드리스).

blender -b --factory-startup -P tools/blender/build_assets.py -- <팩을 푼 폴더> <출력 폴더> <보고 JSON>

출력 폴더(godot/assets/look3d)에 rig.glb, parts/*.glb, tex/*.png, manifest.json 을 쓴다.
보고 JSON 에는 부위별 삼각형 수를 적는다(저장소 밖에 둔다).
"""

import hashlib
import json
import sys
from pathlib import Path

import bpy

# 저장소에 __pycache__ 를 남기지 않는다
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import catalog  # noqa: E402
import textures  # noqa: E402
from lib import gltf_math, parts, rig  # noqa: E402

UAL = "ual/Unreal-Godot/UAL1_Standard.glb"
ANIMS = {"idle": "Idle_Loop", "walk": "Walk_Loop", "rest": "Sitting_Idle_Loop",
         "attack": "Sword_Attack", "hit": "Hit_Chest", "death": "Death01",
         # NPC 자세 그림(npc_bake 의 자세 묶음)만 쓴다. 플레이어 굽기는 쓰지 않는다
         "kneel": "Fixing_Kneeling", "crouch": "Crouch_Idle_Loop"}
# 자산 판 이름 앞부분. 뒤에 결과 파일 내용의 해시를 붙여 자산이 바뀌면 rev 도 바뀐다
REV_LABEL = "s2"


def main() -> int:
    argv = sys.argv[sys.argv.index("--") + 1:]
    packs, out, report = Path(argv[0]), Path(argv[1]), Path(argv[2])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for sub in ("parts", "tex"):
        (out / sub).mkdir(parents=True, exist_ok=True)
        for old in (out / sub).glob("*.glb" if sub == "parts" else "*.png"):
            old.unlink()

    rig_obj = rig.build(str(packs / UAL), list(ANIMS.values()))
    rig.export(rig_obj, str(out / "rig.glb"), list(ANIMS.values()))
    ctx = parts.Context(str(packs), rig_obj, gltf_math.joint_globals(str(packs / UAL)))

    meta = {}
    for name, (fn, *args) in catalog.OUTPUTS.items():
        objs = fn(ctx, *args)
        obj = parts.finish(ctx, objs, name)
        meta[name] = parts.export(ctx, obj, str(out / "parts" / f"{name}.glb"))
        bpy.data.objects.remove(obj, do_unlink=True)
        print(f"부위 {name}: 삼각형 {meta[name]['tris']} 재질 {meta[name]['materials']}")

    used = {m for v in meta.values() for m in v["materials"]}
    materials = textures.build(str(packs), str(out / "tex"), used, ctx.textures)
    missing = used - set(materials)
    if missing:
        raise KeyError(f"manifest 재질 표에 없는 재질: {sorted(missing)}")

    manifest_parts = {}
    for value, entry in catalog.VALUES.items():
        item = {}
        if "covers" in entry:
            item["covers"] = entry["covers"]
        for body in ("body_1", "body_2"):
            if body in entry:
                item[body] = [f"parts/{n}.glb" for n in entry[body]]
                for n in entry[body]:
                    if n not in meta:
                        raise KeyError(f"{value}: 만들지 않은 부위 {n}")
        manifest_parts[value] = item

    digest = hashlib.sha256()
    for f in sorted([out / "rig.glb", *(out / "parts").glob("*.glb"), *(out / "tex").glob("*.png")]):
        digest.update(f.name.encode())
        digest.update(f.read_bytes())
    manifest = {
        "format": 1,
        "rev": f"{REV_LABEL}-{digest.hexdigest()[:10]}",
        "rig": "rig.glb",
        "anims": {role: rig.export_name(a) for role, a in ANIMS.items()},
        "body_regions": catalog.BODY_REGIONS,
        "materials": materials,
        "parts": manifest_parts,
    }
    (out / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
                                       encoding="utf-8", newline="\n")
    report.write_text(json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("manifest", manifest["rev"], "부위", len(meta), "값", len(manifest_parts))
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
