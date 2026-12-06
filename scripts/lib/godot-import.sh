# shellcheck shell=bash
#
# Godot 임포트 캐시 준비. godot-check.sh, godot-test.sh, godot-build.sh 가 source 한다.
#
# 전역 클래스 캐시나 `.import` 파일이 가리키는 임포트 결과(글꼴 .fontdata 등)가
# 하나라도 없으면 `--import` 를 돌린다. 첫 `--import` 는 간헐적으로 세그폴트로
# 끝나며 일부 결과를 남기지 않는다. `--editor --quit` 은 첫 프레임에 끝나 그것을
# 다시 임포트하지 않으므로, 그대로 두면 같은 실패가 계속된다. 그래서 `--import` 가
# 비정상 종료했거나 결과가 빠졌으면 임포트 캐시를 지우고 한 번 더 돌린다.

# 전역 클래스 캐시나 임포트 결과가 하나라도 없으면 0
godot_import_incomplete() {
  local project="$1" dest
  [ -f "$project/.godot/global_script_class_cache.cfg" ] || return 0
  while IFS= read -r dest; do
    [ -e "$project/${dest#res://}" ] || return 0
  done < <(find "$project" -name '*.import' -not -path '*/.godot/*' \
    -exec sed -n 's/^path="\(.*\)"$/\1/p' {} +)
  return 1
}

# 사용법: godot_ensure_import <godot 실행 파일> <프로젝트> <타임아웃 초>
# 두 번 돌려도 준비하지 못하면 1
godot_ensure_import() {
  local bin="$1" project="$2" limit="$3" try
  godot_import_incomplete "$project" || return 0
  for try in 1 2; do
    if [ "$try" -eq 2 ]; then
      echo "임포트가 불완전해 임포트 캐시를 지우고 다시 돌립니다" >&2
      rm -rf "$project/.godot/imported" "$project/.godot/global_script_class_cache.cfg"
    fi
    timeout "$limit" "$bin" --headless --path "$project" --import > /dev/null 2>&1 \
      && ! godot_import_incomplete "$project" && return 0
  done
  return 1
}
