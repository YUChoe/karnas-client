"""릴리스 빌드에서 측정 장면을 쓰도록 잠깐 고치고 되돌린다(README.md). 고친 상태는 커밋하지 않는다.

사용: python bench_build.py <godot 폴더> apply|revert

- apply: boot.gd 맨 앞에 `lookbench=` 인자(웹은 주소의 ?lookbench=)가 있으면 측정 장면만 띄우는 갈림길을 넣고,
  내보내기 제외 목록에서 tools/look_bench 만 뺀다. 원본은 `.benchbak` 로 남긴다
- revert: `.benchbak` 로 되돌린다
"""
import os
import shutil
import sys

HOOK = (
    "\tif not LookBench.request().is_empty():\n"
    "\t\tget_tree().root.add_child.call_deferred("
    "(load(\"res://tools/look_bench/look_bench.tscn\") as PackedScene).instantiate())\n"
    "\t\tqueue_free()\n"
    "\t\treturn\n"
)
EXCLUDE_OLD = 'exclude_filter="tests/*,tools/*,addons/*"'
EXCLUDE_NEW = 'exclude_filter="tests/*,tools/capture/*,tools/dialogue/*,tools/room_capture/*,addons/*"'


def main() -> int:
    root, action = sys.argv[1], sys.argv[2]
    boot = os.path.join(root, "scenes", "boot", "boot.gd")
    preset = os.path.join(root, "export_presets.cfg")
    if action == "revert":
        for path in (boot, preset):
            shutil.move(path + ".benchbak", path)
        return 0
    for path in (boot, preset):
        shutil.copy(path, path + ".benchbak")
    text = open(boot, encoding="utf-8").read()
    text = text.replace("func _ready() -> void:\n", "func _ready() -> void:\n" + HOOK, 1)
    open(boot, "w", encoding="utf-8", newline="\n").write(text)
    text = open(preset, encoding="utf-8").read().replace(EXCLUDE_OLD, EXCLUDE_NEW)
    open(preset, "w", encoding="utf-8", newline="\n").write(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
