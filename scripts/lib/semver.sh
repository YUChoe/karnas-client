# shellcheck shell=bash
#
# 클라이언트 버전 비교. 서버 게이트(utils/semver.py)와 같은 규칙이다.
#
# 두 형식을 받는다.
#   정수     N[-선행]        예 2, 2-dev.202612111530.abc1234   (N,0,0) 으로 읽는다
#   옛 형식  X.Y.Z[-선행]    예 0.1.0                           SemVer 2.0
# 선행 릴리스 비교는 SemVer 규칙 그대로다. 그래서 0.1.0 < 1 < 2-dev.x < 2 < 3.
# 빌드 메타데이터(`+...`), `v` 접두사, `0.2` 같은 두 자리 형식은 파싱 실패다.
#
#   semver_valid 2-dev.202612111530.abc1234   # 종료 코드 0
#   semver_cmp 2 2-dev.1.a                     # "1" 출력
#   semver_cmp 0.1.0 2                         # "-1" 출력

_SEMVER_NUM='(0|[1-9][0-9]*)'
_SEMVER_PRE='(-([0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*))?'
SEMVER_RE="^$_SEMVER_NUM\.$_SEMVER_NUM\.$_SEMVER_NUM$_SEMVER_PRE\$"
INT_VERSION_RE="^$_SEMVER_NUM$_SEMVER_PRE\$"

semver_valid() {
  [[ "$1" =~ $SEMVER_RE ]] || [[ "$1" =~ $INT_VERSION_RE ]]
}

# 버전 하나를 "주 부 수 선행" 네 칸으로 출력한다. 선행이 없으면 넷째 칸은 비어 있다.
# 파싱에 실패하면 종료 코드 2.
_semver_parts() {
  if [[ "$1" =~ $SEMVER_RE ]]; then
    echo "${BASH_REMATCH[1]} ${BASH_REMATCH[2]} ${BASH_REMATCH[3]} ${BASH_REMATCH[5]}"
  elif [[ "$1" =~ $INT_VERSION_RE ]]; then
    echo "${BASH_REMATCH[1]} 0 0 ${BASH_REMATCH[3]}"
  else
    return 2
  fi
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
  local pa_str pb_str
  pa_str="$(_semver_parts "$1")" || return 2
  pb_str="$(_semver_parts "$2")" || return 2
  local a1 a2 a3 ap b1 b2 b3 bp
  read -r a1 a2 a3 ap <<< "$pa_str"
  read -r b1 b2 b3 bp <<< "$pb_str"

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
