# shellcheck shell=bash
#
# SemVer 2.0 비교. 빌드 메타데이터(`+...`)는 받지 않는다.
#
#   semver_valid 0.1.0-dev.202612021530.abc1234   # 종료 코드 0
#   semver_cmp 0.1.0 0.1.0-dev.1.a                 # "1" 출력
#
# `v` 접두사, `0.2` 같은 짧은 형식은 파싱 실패다(design.md 6.2).

SEMVER_RE='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-([0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*))?$'

semver_valid() {
  [[ "$1" =~ $SEMVER_RE ]]
}

# 선행 릴리스 식별자 하나를 비교한다. 숫자끼리는 수로, 숫자는 문자보다 낮다
_semver_cmp_ident() {
  local a="$1" b="$2"
  local an=0 bn=0
  [[ "$a" =~ ^[0-9]+$ ]] && an=1
  [[ "$b" =~ ^[0-9]+$ ]] && bn=1

  if [ "$an" = 1 ] && [ "$bn" = 1 ]; then
    # 앞자리 0 이 있어도 10진수로 읽는다
    if (( 10#$a < 10#$b )); then echo -1; elif (( 10#$a > 10#$b )); then echo 1; else echo 0; fi
  elif [ "$an" = 1 ]; then
    echo -1
  elif [ "$bn" = 1 ]; then
    echo 1
  elif [[ "$a" < "$b" ]]; then
    echo -1
  elif [[ "$a" > "$b" ]]; then
    echo 1
  else
    echo 0
  fi
}

# -1, 0, 1 을 출력한다. 어느 쪽이든 파싱에 실패하면 종료 코드 2.
semver_cmp() {
  local LC_ALL=C
  local a="$1" b="$2"
  semver_valid "$a" || return 2
  local a1="${BASH_REMATCH[1]}" a2="${BASH_REMATCH[2]}" a3="${BASH_REMATCH[3]}" ap="${BASH_REMATCH[5]}"
  semver_valid "$b" || return 2
  local b1="${BASH_REMATCH[1]}" b2="${BASH_REMATCH[2]}" b3="${BASH_REMATCH[3]}" bp="${BASH_REMATCH[5]}"

  local i x y
  for i in 1 2 3; do
    eval "x=\$a$i; y=\$b$i"
    if (( x < y )); then echo -1; return 0; fi
    if (( x > y )); then echo 1; return 0; fi
  done

  # 선행 릴리스가 없는 쪽이 높다
  if [ -z "$ap" ] && [ -z "$bp" ]; then echo 0; return 0; fi
  if [ -z "$ap" ]; then echo 1; return 0; fi
  if [ -z "$bp" ]; then echo -1; return 0; fi

  local -a pa pb
  IFS='.' read -r -a pa <<< "$ap"
  IFS='.' read -r -a pb <<< "$bp"
  local n=${#pa[@]} r
  (( ${#pb[@]} > n )) && n=${#pb[@]}
  for (( i = 0; i < n; i++ )); do
    if (( i >= ${#pa[@]} )); then echo -1; return 0; fi
    if (( i >= ${#pb[@]} )); then echo 1; return 0; fi
    r="$(_semver_cmp_ident "${pa[$i]}" "${pb[$i]}")"
    if [ "$r" != 0 ]; then echo "$r"; return 0; fi
  done
  echo 0
}
