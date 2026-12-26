#!/usr/bin/env bash
#
# 스크립트 검사 두 가지의 판정을 종류별로 비교한다.
#
#   옛 검사  파일마다 `godot --check-only --script`   (godot-check.sh --per-file)
#   새 검사  프로세스 하나로 `reload(true)`            (godot/tools/check/check_scripts.gd)
#
# 일부러 틀린 파일을 `godot/zz_check_cases/<종류>/` 에 만들어 두 검사를 돌리고,
# 끝나면 지운다. 종류마다 기대하는 판정(OK/FAIL)을 적어 두었다. 두 검사가 같고
# 기대와 같으면 일치다. 하나라도 어긋나면 종료 코드 1.
#
# 오류로 올린 경고 항목은 godot/project.godot 의 `[debug]` 에서 값이 2 인 것을 뽑는다.
# 그 항목마다 틀린 파일이 있어야 하고, 없으면 실패한다(항목이 늘면 여기도 늘린다).
#
# 사용법: bash scripts/dev/check-equivalence.sh

set -uo pipefail

GODOT_BIN="${GODOT_BIN:-/c/Users/USER/Documents/Godot_v4.7.1-stable_win64/Godot_v4.7.1-stable_win64_console.exe}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PROJECT_DIR="$ROOT/godot"
CASES="$PROJECT_DIR/zz_check_cases"

[ -x "$GODOT_BIN" ] || { echo "Godot 실행 파일을 찾을 수 없습니다: $GODOT_BIN" >&2; exit 2; }
[ ! -e "$CASES" ] || { echo "$CASES 가 이미 있습니다. 지우고 다시 돌리십시오" >&2; exit 2; }

mkdir -p "$CASES"
out_dir="$(mktemp -d)"
trap 'rm -rf "$CASES" "$out_dir"' EXIT

# make_case <종류> <기대 OK|FAIL> <파일명> <<'EOF' ... EOF  (파일 여러 개면 여러 번)
make_case() {
  mkdir -p "$CASES/$1"
  echo "$2" > "$CASES/$1/.expect"
  cat > "$CASES/$1/$3"
}

# ---- 기대 OK ----
make_case ok_clean OK a.gd <<'EOF'
extends Node


func f(n: int) -> int:
	var total: int = n
	return total + 1
EOF

make_case ok_warning_level1 OK a.gd <<'EOF'
extends Node


func take(n: int) -> int:
	return n


func f(v: Variant) -> void:
	take(v)
	take(1)
EOF

make_case ok_class_name_mutual OK a.gd <<'EOF'
class_name ZzMutualA
extends RefCounted


func other() -> ZzMutualB:
	return ZzMutualB.new()
EOF
make_case ok_class_name_mutual OK b.gd <<'EOF'
class_name ZzMutualB
extends RefCounted


func other() -> ZzMutualA:
	return ZzMutualA.new()
EOF

make_case ok_autoload_by_path OK a.gd <<'EOF'
extends Node


func f() -> GameStateStore:
	return get_node("/root/GameState") as GameStateStore
EOF

# 프로젝트 규칙: autoload 식별자를 직접 쓰지 않는다. 옛 검사는 모르는 식별자로 거절한다
make_case autoload_identifier_use FAIL a.gd <<'EOF'
extends Node


func f() -> GameStateStore:
	return GameState
EOF

# ---- 오류로 올린 경고 항목(level 2) ----
make_case warn_untyped_declaration FAIL a.gd <<'EOF'
extends Node


func f() -> void:
	var x = 1
	print(x)
EOF

make_case warn_unsafe_property_access FAIL a.gd <<'EOF'
extends Node


func f(n: Node) -> void:
	print(n.no_such_property)
EOF

make_case warn_unsafe_method_access FAIL a.gd <<'EOF'
extends Node


func f(n: Node) -> void:
	n.no_such_method()
EOF

make_case warn_unsafe_cast FAIL a.gd <<'EOF'
extends Node


func f(v: Variant) -> int:
	return v as int
EOF

# ---- 오류 종류 ----
make_case syntax_error FAIL a.gd <<'EOF'
extends Node


func f( -> void:
	pass
EOF

make_case unknown_name FAIL a.gd <<'EOF'
extends Node


func f() -> void:
	print(no_such_name)
EOF

make_case type_mismatch FAIL a.gd <<'EOF'
extends Node


func f() -> void:
	var n: int = "text"
	print(n)
EOF

make_case preload_missing FAIL a.gd <<'EOF'
extends Node

const Missing: GDScript = preload("res://zz_check_cases/preload_missing/no_such_file.gd")
EOF

make_case class_name_duplicate FAIL a.gd <<'EOF'
class_name ZzDuplicate
extends RefCounted
EOF
make_case class_name_duplicate FAIL b.gd <<'EOF'
class_name ZzDuplicate
extends RefCounted
EOF

make_case preload_cycle OK a.gd <<'EOF'
extends Node

const Other: GDScript = preload("res://zz_check_cases/preload_cycle/b.gd")
EOF
make_case preload_cycle OK b.gd <<'EOF'
extends Node

const Other: GDScript = preload("res://zz_check_cases/preload_cycle/a.gd")
EOF

make_case abstract_missing FAIL base.gd <<'EOF'
@abstract
class_name ZzAbstractBase
extends RefCounted


@abstract func run() -> void
EOF
make_case abstract_missing FAIL child.gd <<'EOF'
class_name ZzAbstractChild
extends ZzAbstractBase
EOF

make_case autoload_bad_member FAIL a.gd <<'EOF'
extends Node


func f() -> void:
	var state: GameStateStore = GameState
	print(state.no_such_member)
EOF

make_case autoload_unknown_name FAIL a.gd <<'EOF'
extends Node


func f() -> void:
	NoSuchAutoload.run()
EOF

# preload 순환은 이 엔진에서 둘 다 통과한다(기대 OK로 둔 것은 현재 판정을 고정하려는 것)
# 한 종류 안의 파일이 깨져도 같은 종류의 정상 파일은 살아 있어야 한다(다른 파일 판정)
make_case mixed_one_bad FAIL good.gd <<'EOF'
extends Node
EOF
make_case mixed_one_bad FAIL bad.gd <<'EOF'
extends Node


func f() -> void:
	print(no_such_name)
EOF

# 깨진 스크립트에 기대는 정상 스크립트. 옛 검사는 파일마다 따로 보므로 둘 다 실패일 수 있다
make_case depends_on_broken FAIL a.gd <<'EOF'
class_name ZzBrokenBase
extends RefCounted


func f() -> void:
	print(no_such_name)
EOF
make_case depends_on_broken FAIL b.gd <<'EOF'
extends Node


func f() -> ZzBrokenBase:
	return ZzBrokenBase.new()
EOF
# 새 클래스 이름을 전역 캐시에 올린다. 두 검사 모두 이것이 있어야 같은 조건이다
timeout 120 "$GODOT_BIN" --headless --path "$PROJECT_DIR" --editor --quit > "$out_dir/import.out" 2>&1

printf '%-30s %-6s %-6s %-6s %s\n' "종류" "기대" "옛" "새" "판정"
mismatch=0
for dir in "$CASES"/*/; do
  kind="$(basename "$dir")"
  expect="$(cat "$dir/.expect")"

  # 깨진 파일 목록을 비교한다. 종류 판정(OK/FAIL)은 목록이 비었는지다
  old_files=""
  for f in "$dir"*.gd; do
    rel="${f#"$PROJECT_DIR"/}"
    timeout 60 "$GODOT_BIN" --headless --path "$PROJECT_DIR" --check-only \
      --script "res://$rel" > "$out_dir/old.$kind.log" 2>&1 || old_files="$old_files $(basename "$f")"
  done

  timeout 60 "$GODOT_BIN" --headless --path "$PROJECT_DIR" \
    --script res://tools/check/check_scripts.gd -- "--check-root=res://zz_check_cases/$kind" \
    > "$out_dir/new.$kind.log" 2>&1
  new_files="$(sed -n 's|^CHECK_FAIL res://zz_check_cases/[^/]*/||p' "$out_dir/new.$kind.log" | tr -d '\r' | sort)"
  # 단어 분리로 앞뒤 공백을 없앤다
  old_files="$(echo $(echo $old_files | tr ' ' '\n' | sort))"
  new_files="$(echo $new_files)"
  old=OK; [ -z "${old_files// /}" ] || old=FAIL
  new=OK; [ -z "${new_files// /}" ] || new=FAIL

  verdict="일치"
  if [ "$old_files" != "$new_files" ]; then
    verdict="어긋남(옛 [$old_files] 새 [$new_files])"
    mismatch=$((mismatch + 1))
  elif [ "$old" != "$expect" ]; then
    verdict="기대와 다름"
    mismatch=$((mismatch + 1))
  elif [ -n "${old_files// /}" ]; then
    verdict="일치 [$old_files]"
  fi
  printf '%-30s %-6s %-6s %-6s %s\n' "$kind" "$expect" "$old" "$new" "$verdict"
done

# project.godot 의 오류 승격 항목마다 위에 warn_<항목> 종류가 있는지 확인한다
echo
echo "== 오류로 올린 경고 항목 =="
while IFS= read -r item; do
  if [ -d "$CASES/warn_$item" ]; then
    echo "있음   $item"
  else
    echo "없음   $item  (이 항목의 틀린 파일을 추가하십시오)"
    mismatch=$((mismatch + 1))
  fi
done < <(sed -n 's|^gdscript/warnings/\([a-z_]*\)=2$|\1|p' "$PROJECT_DIR/project.godot")

echo
if [ "$mismatch" -eq 0 ]; then
  echo "전체 일치"
  exit 0
fi
echo "어긋남 ${mismatch}건"
exit 1
