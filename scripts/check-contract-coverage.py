#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""계약 문서의 메시지 타입을 클라이언트가 모두 다루는지 확인한다.

프로토콜 계약은 서버 저장소 `docs/protocol/` 에 있고 클라이언트는
`godot/scripts/net/protocol.gd` 에 상수로 옮겨 둔다. 둘이 어긋나면 계약에 있는
메시지를 클라이언트가 조용히 무시한다. 계약에 없는 `type` 은 무시하고 경고만
남기는 규칙 때문에 실행 중에도 드러나지 않는다.

서버 저장소의 `scripts/check_protocol_consistency.py` 가 계약과 서버 구현을
대조하므로, 이 스크립트는 계약과 클라이언트를 대조해 남은 한 변을 덮는다.

서버 Python 코드가 보내는 번역 키도 클라이언트 번역 파일과 대조한다. 계약 문서
예시만 보면 문서에 없는 키(`obj.use.used` 등)의 누락을 놓친다. 서버 저장소는
비공개이므로 서버 코드나 거기서 뽑은 키 목록을 이 저장소에 두지 않는다. 실행할
때마다 로컬 사본을 읽는다.

사용법:
    python scripts/check-contract-coverage.py [서버 저장소 경로]
    SERVER_REPO=/path/to/server python scripts/check-contract-coverage.py
"""

from __future__ import annotations

import ast
import json
import os
import re
import sys
from pathlib import Path

CLIENT_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_SERVER = CLIENT_ROOT.parent / "karnas-server"
TRANSLATIONS = CLIENT_ROOT / "godot" / "resources" / "translations"
KEY_ALLOWLIST = Path(__file__).resolve().parent / "server-key-allowlist.txt"

# 클라이언트가 읽는 필드(전투 UI D6, 서버 dec318d). 계약 문서의 그 절에 이름이 없으면
# 계약이 바뀌었는데 클라이언트가 모르는 것이다. 절 이름 → 필드
CLIENT_FIELDS = {
    "combat_state": ("combat_id", "round", "turn_number", "current_turn", "is_my_turn",
                     "turn_order", "allies", "enemies", "is_over", "stamina", "max_stamina",
                     # 플레이어 참가자 외형(item 139, 서버 PR #120), 장비 재질 겉모습(equip-look)
                     "look", "gear_look"),
    # 공격 굴림 내역·짐 단계·등급 공개 강화값(spec.server.nethack-items design 4.4, 서버 PR #132)
    "event": ("actor_id", "target_id", "parts", "stage", "ench"),
    # 캐릭터 외형(spec.client.char-appearance, 서버 PR #117), 장비 재질 겉모습(equip-look),
    # 짐 단계·무기 숙련과 숙련 이름·흡수 비용·쥔 무기(nethack-items, 서버 PR #132 60d4d76)
    "player_state": ("look", "look_confirmed", "look_free", "gear_look", "carry_stage", "skills",
                     "eol_cost", "wielded",
                     # 진행 중인 던전 인스턴스 요약(instance-dungeon design 9장, 서버 S3 계약)
                     "dungeon"),
    "dialogue": ("input", "cost_per_item"),
    # 던전 인스턴스 방 `room.instance`(spec.server.instance-dungeon design 9장, 서버 S3 계약).
    # `event` 아래 하위 절이다
    "인스턴스 던전": ("instance", "dungeon_id", "name", "index", "total",
                # 던전 표시줄의 남은 시간(item 173 C3)
                "instance_id", "expires_in",
                # 클리어 보상 패널·클리어 뒤 표시줄·실패 사유(item 173 C4, 서버 S5 e7d8f44)
                "state", "rewards", "first_clear", "eject_in", "reason"),
}
# 엔티티 계약(entities.md)의 절 → 클라이언트가 읽는 필드(넷핵 방식 1단계, 서버 PR #132)
ENTITY_FIELDS = {
    # 아이템 정의의 아이콘 번호(spec.server.content-editor R4.1, 서버 PR #137 fa7ae26)
    "object": ("display_name", "group_key", "ench", "pname", "icon",
               # 나가는 빛·회차 획득물·본인 전용 시체(instance-dungeon, 서버 S4 e76f24a)
               "dungeon_leave", "run_loot", "corpse_owner_id"),
    # NPC 자세와 앉거나 누울 방 배치 사물(posture-text, `NpcPoses`), 선 NPC 가 보는 쪽(`NpcFacing`, 서버 PR #355)
    "monster": ("pose", "seat", "facing"),
}
LOOK_CATALOG = CLIENT_ROOT / "godot" / "resources" / "looks" / "catalog.json"
LOOKS_GD = CLIENT_ROOT / "godot" / "scripts" / "rules" / "looks.gd"
CHOICE_KEYS = re.compile(r"const CHOICE_KEYS: Array\[String\] = \[(.*?)\]", re.S)

TABLE_ROW = re.compile(r"\|\s*`([a-z_]+)`\s*\|")
GD_CONST = re.compile(r'^const ([A-Z_]+) := "([a-z_]+)"$', re.M)


def table_before_first_section(text: str) -> set[str]:
    """문서 앞머리의 타입 표만 읽는다.

    verb 표가 같은 모양이라 문서 전체를 훑으면 verb 가 섞인다.
    """
    head = text.split("\n## ", 1)[0]
    return {m.group(1) for line in head.splitlines()
            if (m := TABLE_ROW.match(line))}


def contract_types(docs: Path) -> tuple[set[str], set[str]]:
    server = table_before_first_section(
        (docs / "server-to-client.md").read_text(encoding="utf-8"))
    client = table_before_first_section(
        (docs / "client-to-server.md").read_text(encoding="utf-8"))
    return server, client


def client_types(protocol: Path) -> tuple[set[str], set[str]]:
    text = protocol.read_text(encoding="utf-8")
    consts = dict(GD_CONST.findall(text))

    def group(name: str) -> set[str]:
        match = re.search(name + r": Array\[String\] = \[(.*?)\]", text, re.S)
        if not match:
            return set()
        return {consts[token] for token in re.findall(r"\b([A-Z_]+)\b", match.group(1))
                if token in consts}

    return group("SERVER_TYPES"), group("CLIENT_TYPES")


EMOTE_TUPLE = re.compile(r"EMOTE_IDS = \((.*?)\)", re.S)
GD_ARRAY = re.compile(r"const IDS: Array\[String\] = \[(.*?)\]", re.S)
QUOTED = re.compile(r'"([a-z_]+)"')


def emote_ids(server_repo: Path) -> tuple[list[str], list[str]]:
    """서버와 클라이언트의 감정 표현·빠른 대화 목록을 읽는다.

    서버가 `emote_id` 를 목록으로 제한하므로 둘이 어긋나면 클라이언트가 보낸
    항목이 `INVALID_PARAMS` 로 거절된다. 화면에는 버튼이 있는데 눌러도 아무 일이
    없다.
    """
    server_text = (
        server_repo / "src" / "mud_engine" / "commands" / "actions" / "social.py"
    ).read_text(encoding="utf-8")
    client_text = (
        CLIENT_ROOT / "godot" / "scripts" / "rules" / "emotes.gd"
    ).read_text(encoding="utf-8")

    server_block = EMOTE_TUPLE.search(server_text)
    client_block = GD_ARRAY.search(client_text)

    server_ids = QUOTED.findall(server_block.group(1)) if server_block else []
    client_ids = QUOTED.findall(client_block.group(1)) if client_block else []
    return server_ids, client_ids


# 번역 키 모양. 동적 부분은 `*` 로 바꾼 뒤 본다
KEY_SHAPE = re.compile(r"^(?:[a-z][a-z0-9_]*|\*)(?:\.(?:[a-z0-9_]+|\*))+$")
KEY_ARGS = {"key", "message_key"}


def literal_key(node: ast.AST) -> str | None:
    """문자열 리터럴은 그대로, f-string 은 치환 부분을 `*` 로 바꿔 돌려준다."""
    if isinstance(node, ast.Constant) and isinstance(node.value, str):
        text = node.value
    elif isinstance(node, ast.JoinedStr):
        text = "".join(
            part.value if isinstance(part, ast.Constant) else "*"
            for part in node.values)
    else:
        return None
    return text if KEY_SHAPE.match(text) else None


def in_key_context(node: ast.AST, parents: dict[ast.AST, ast.AST]) -> bool:
    """키 자리에 놓인 값인지 본다.

    `message_key=`·`key=` 인자, `{"key": ...}` 값, `*_KEY = ...` 상수가 그
    자리다. 조건식(`a if c else b`)은 바깥 자리를 따른다.
    """
    parent = parents.get(node)
    while isinstance(parent, ast.IfExp):
        node, parent = parent, parents.get(parent)
    if isinstance(parent, ast.keyword):
        return parent.arg in KEY_ARGS
    if isinstance(parent, ast.Dict):
        for k, v in zip(parent.keys, parent.values):
            if v is node:
                return isinstance(k, ast.Constant) and k.value in KEY_ARGS
    if isinstance(parent, ast.Assign):
        return any(isinstance(target, ast.Name) and target.id.endswith("_KEY")
                   for target in parent.targets)
    return False


def server_keys(server_repo: Path, namespaces: set[str]
                ) -> dict[str, list[str]]:
    """서버 `src/` 의 Python 코드에서 번역 키와 그 위치를 뽑는다.

    키 자리에 놓인 리터럴은 모두 키로 본다. 그 밖의 리터럴은 첫 마디가 번역
    파일의 이름공간(`combat`, `obj` 등)일 때만 키로 본다. `build_event("...")`
    처럼 위치 인자로 넘기는 키를 함수 목록 없이 잡으면서 파일명·로거 이름 같은
    점 찍힌 문자열은 거른다. f-string 은 `emote.*.self` 같은 패턴이 된다.
    """
    src = server_repo / "src"
    found: dict[str, list[str]] = {}
    for path in sorted(src.rglob("*.py")):
        tree = ast.parse(path.read_text(encoding="utf-8"), str(path))
        parents = {child: node for node in ast.walk(tree)
                   for child in ast.iter_child_nodes(node)}
        for node in ast.walk(tree):
            if isinstance(parents.get(node), ast.JoinedStr):
                continue
            key = literal_key(node)
            if key is None:
                continue
            if (key.split(".", 1)[0] in namespaces
                    or in_key_context(node, parents)):
                where = "%s:%d" % (path.relative_to(server_repo).as_posix(),
                                   node.lineno)
                found.setdefault(key, []).append(where)
    return found


def client_keys() -> set[str]:
    keys: set[str] = set()
    for path in TRANSLATIONS.glob("*.json"):
        keys |= set(json.loads(path.read_text(encoding="utf-8")))
    return keys


def read_allowlist() -> set[str]:
    if not KEY_ALLOWLIST.is_file():
        return set()
    lines = KEY_ALLOWLIST.read_text(encoding="utf-8").splitlines()
    return {line.split("#", 1)[0].strip() for line in lines} - {""}


def pattern_regex(pattern: str) -> re.Pattern[str]:
    return re.compile(".+".join(map(re.escape, pattern.split("*"))) + "$")


def check_server_keys(server_repo: Path) -> int:
    """서버가 보내는 키 중 번역 파일에 없는 것을 보고하고 실패 수를 돌려준다.

    정적 키는 번역 파일에 그대로 있어야 한다. 동적 패턴은 번역 키 하나 이상과
    맞으면 통과로 보되 무엇이 들어올지는 모르므로 목록으로 보여 준다. 허용 목록
    (`scripts/server-key-allowlist.txt`)에 적은 키·패턴은 실패로 세지 않는다.
    """
    known = client_keys()
    namespaces = {key.split(".", 1)[0] for key in known if "." in key}
    found = server_keys(server_repo, namespaces)
    allowed = read_allowlist()

    static = {k: v for k, v in found.items() if "*" not in k}
    dynamic = {k: v for k, v in found.items() if "*" in k}

    missing = sorted(k for k in static if k not in known and k not in allowed)
    unmatched = sorted(
        k for k in dynamic if k not in allowed
        and not any(pattern_regex(k).match(name) for name in known))

    print("%s 서버 번역 키: 정적 %d종, 동적 패턴 %d종, 누락 %d종"
          % ("OK  " if not missing and not unmatched else "FAIL",
             len(static), len(dynamic), len(missing) + len(unmatched)))
    for key in missing:
        print("       - %s  (%s)" % (key, ", ".join(static[key])))
    for key in unmatched:
        print("       - %s  (맞는 번역 키 없음, %s)"
              % (key, ", ".join(dynamic[key])))
    for key in sorted(set(dynamic) - set(unmatched)):
        count = sum(1 for name in known if pattern_regex(key).match(name))
        print("       ~ %s  (동적, 번역 키 %d개와 맞음)" % (key, count))
    for key in sorted(allowed - set(found)):
        print("       ? 허용 목록의 %s 를 서버 코드에서 찾지 못했습니다" % key)
    return len(missing) + len(unmatched)


def section(text: str, name: str) -> str:
    """`## name` 절 본문. 하위 절(`###`)은 포함하고 다음 `## ` 에서 끊는다.

    `## name` 이 없으면 `### name` 하위 절을 찾아 다음 `## `·`### ` 에서 끊는다. 없으면 빈 문자열.
    """
    for level, stops in (("## ", ("\n## ",)), ("### ", ("\n## ", "\n### "))):
        head = "\n%s%s\n" % (level, name)
        start = text.find(head)
        if start < 0:
            continue
        ends = [i for i in (text.find(stop, start + len(head)) for stop in stops) if i >= 0]
        return text[start:min(ends) if ends else len(text)]
    return ""


def check_fields(docs: Path) -> int:
    failures = 0
    for file_name, table in (("server-to-client.md", CLIENT_FIELDS), ("entities.md", ENTITY_FIELDS)):
        failures += check_section_fields((docs / file_name).read_text(encoding="utf-8"), table)
    return failures


def check_section_fields(text: str, table: dict[str, tuple[str, ...]]) -> int:
    failures = 0
    for name, fields in table.items():
        body = section(text, name)
        missing = [f for f in fields if not re.search(r'["`]%s["`]' % re.escape(f), body)]
        status = "OK  " if not missing else "FAIL"
        print("%s %s 필드: 클라이언트가 읽는 %d종, 누락 %d종" % (status, name, len(fields), len(missing)))
        for field in missing:
            print("       -", field)
        failures += len(missing)
    return failures


def free_values(values: list[dict]) -> list[str]:
    """켜진 무료 값의 id. 스킨 값(`sku`)은 1단계 화면에서 고르지 않는다"""
    return [v["id"] for v in values if v.get("enabled", True) and not v.get("sku")]


def check_outfit(server_repo: Path, server: dict, client: dict) -> tuple[list[str], int]:
    """고르는 신체 키와 서버가 합쳐 보내는 옷 값(맨몸 `bare`, 아이템 템플릿 `look`)이 클라이언트와 맞는가.

    서버가 보내는 옷 값이 클라이언트 표에 없으면 클라이언트가 기본값(견습 튜닉)으로 그린다(equip-look).
    어긋남과 대조한 아이템 템플릿 수를 돌려준다.
    """
    problems: list[str] = []
    block = CHOICE_KEYS.search(LOOKS_GD.read_text(encoding="utf-8"))
    mine = QUOTED.findall(block.group(1)) if block else []
    if server.get("choice") != mine:
        problems.append("choice(고르는 신체 키): 서버 %s, 클라이언트 %s" % (server.get("choice"), mine))
    known = {k: set(p["values"]) for k, p in client["parts"].items()}
    for key, colour in client["colours"].items():
        known[key] = {v["id"] for v in client["palettes"].get(colour["palette"], [])}
    looks = [("bare", server.get("bare") or {})]
    if not server.get("bare"):
        problems.append("bare(맨몸 모습)가 서버에 없음")
    for path in sorted(server_content(server_repo, "items", "items").glob("*.json")):
        look = json.loads(path.read_text(encoding="utf-8")).get("look")
        if isinstance(look, dict):
            looks.append(("items/" + path.name, look))
    for where, look in looks:
        for key, value in look.items():
            if key in known and value not in known[key]:
                problems.append("%s 의 %s=%s 는 클라이언트 표에 없음" % (where, key, value))
    return problems, len(looks) - 1


def server_content(server_repo: Path, legacy: str, split: str) -> Path:
    """서버 콘텐츠 정의 경로. 콘텐츠 분리(서버 PR #134) 뒤에는 시험 콘텐츠 루트
    `tests/fixtures/content` 에 있고, 그 전 서버는 `configs` 에 있다"""
    path = server_repo / "tests" / "fixtures" / "content" / split
    return path if path.exists() else server_repo / "configs" / legacy


def check_looks(server_repo: Path) -> int:
    """외형 카탈로그: 클라이언트 표가 서버 `looks.json` 의 켜진 무료 값·색·기본값과 같은가"""
    path = server_content(server_repo, "looks.json", "tables/looks.json")
    if not path.is_file():
        print("FAIL 외형 카탈로그: 서버에 %s 이 없습니다" % path.relative_to(server_repo).as_posix())
        return 1
    server = json.loads(path.read_text(encoding="utf-8"))
    client = json.loads(LOOK_CATALOG.read_text(encoding="utf-8"))
    problems: list[str] = []
    for key, part in server["parts"].items():
        mine = client["parts"].get(key, {})
        if mine.get("values") != free_values(part["values"]):
            problems.append("parts.%s 값 목록(순서 포함)" % key)
        if mine.get("default") != part["default"]:
            problems.append("parts.%s 기본값" % key)
    for key in set(client["parts"]) - set(server["parts"]):
        problems.append("parts.%s 는 서버에 없음" % key)
    for name, values in server["palettes"].items():
        theirs = [(v["id"], v["rgb"]) for v in values if v["id"] in free_values(values)]
        ours = [(v["id"], v["rgb"]) for v in client["palettes"].get(name, [])]
        if ours != theirs:
            problems.append("palettes.%s id·색" % name)
    if client["colours"] != server["colours"]:
        problems.append("colours(색 자리 → 팔레트·기본값)")
    outfit_problems, outfits = check_outfit(server_repo, server, client)
    problems += outfit_problems
    known = client_keys()
    ids = [i for p in client["parts"].values() for i in p["values"]]
    ids += [v["id"] for vs in client["palettes"].values() for v in vs]
    unnamed = [i for i in ids if "look.value." + i not in known]
    if unnamed:
        problems.append("이름 번역 없는 값 %d종(look.value.*): %s" % (len(unnamed), ", ".join(unnamed[:5])))
    skus = sum(1 for p in server["parts"].values() for v in p["values"] if v.get("sku"))
    skus += sum(1 for vs in server["palettes"].values() for v in vs if v.get("sku"))
    status = "OK  " if not problems else "FAIL"
    print("%s 외형 카탈로그: 서버 rev %s, 클라이언트 rev %s, 값 %d종, 스킨 값 %d종(1단계 화면 밖), "
          "겉모습 있는 옷 템플릿 %d종, 어긋남 %d건"
          % (status, server.get("rev"), client.get("rev"), len(ids), skus, outfits, len(problems)))
    for problem in problems:
        print("       -", problem)
    return len(problems)


SPRITE_KEY = re.compile(r'"(monster/[a-z0-9_]+)"')
NPC_SHEET_PATHS = CLIENT_ROOT / "godot" / "scripts" / "room" / "npc_sheet_paths.gd"
ENTITY_SPRITES = CLIENT_ROOT / "godot" / "scripts" / "room" / "entity_sprites.gd"


def check_template_sprites(server_repo: Path) -> int:
    """서버 몬스터 템플릿마다 클라이언트가 그림을 가졌는가(item 211).

    서버는 템플릿 행에 `monster/<template_id>` 그림 열쇠를 보낸다. 구운 그림 표(`NpcSheetPaths`)에도
    기본 도형 표(`EntitySprites.SHAPES`)에도 없으면 그 템플릿은 기본 도형(관계에 따라 청록 등 단색)으로 떨어진다.
    """
    folder = server_content(server_repo, "monsters", "monsters")
    templates = sorted(
        json.loads(path.read_text(encoding="utf-8")).get("template_id", "") for path in folder.glob("*.json"))
    have = set(SPRITE_KEY.findall(NPC_SHEET_PATHS.read_text(encoding="utf-8")))
    have |= set(SPRITE_KEY.findall(ENTITY_SPRITES.read_text(encoding="utf-8")))
    missing = [t for t in templates if t and "monster/" + t not in have]
    print("%s 몬스터 템플릿 그림: 서버 %d종, 그림 없는 템플릿 %d종"
          % ("OK  " if not missing else "FAIL", len(templates), len(missing)))
    for template_id in missing:
        print("       - monster/%s  (그림 표에도 기본 도형 표에도 없음)" % template_id)
    return len(missing)


NPC_POSES_GD = CLIENT_ROOT / "godot" / "scripts" / "room" / "npc_poses.gd"
POSE_ROW = re.compile(r'"((?:monster|npc)/[a-z0-9_]+)": \{([^}]*)\}')


def _pose_rows(node: object, out: list[dict]) -> None:
    if isinstance(node, dict):
        props = node.get("properties") if isinstance(node.get("properties"), dict) else node
        if isinstance(props.get("pose"), str):
            out.append({**node, "pose": props["pose"]})
        for key, value in node.items():
            if not (key == "properties" and props is value):
                _pose_rows(value, out)
    elif isinstance(node, list):
        for value in node:
            _pose_rows(value, out)


def check_pose_values(server_repo: Path) -> int:
    """서버 콘텐츠(계획·시험 콘텐츠의 JSON)에 적힌 NPC 자세 `pose` 가 클라이언트 자세 표에 있고, 그 행의 그림 열쇠
    (`npc/<npc_key>` 또는 `monster/<template_id>`)에 구운 자세 그림이 있는가(posture-text). 없으면 그 NPC 는 선 그림이다"""
    known = set(GD_CONST.findall(NPC_POSES_GD.read_text(encoding="utf-8")))
    known = {value for _, value in known}
    paths_text = NPC_SHEET_PATHS.read_text(encoding="utf-8")
    poses_block = paths_text.split("const POSES", 1)[1] if "const POSES" in paths_text else ""
    baked = {key: set(re.findall(r'"([a-z_]+)": "', body)) for key, body in POSE_ROW.findall(poses_block)}
    rows: list[dict] = []
    for folder in (server_repo / "scripts", server_repo / "tests" / "fixtures" / "content"):
        for path in sorted(folder.rglob("*.json")) if folder.is_dir() else []:
            try:
                _pose_rows(json.loads(path.read_text(encoding="utf-8")), rows)
            except (ValueError, UnicodeDecodeError):
                continue
    problems: list[str] = []
    for row in rows:
        pose = row["pose"]
        who = row.get("key") or row.get("npc_key") or row.get("template_id") or "?"
        if pose not in known:
            problems.append("%s: 클라이언트가 모르는 자세 %s" % (who, pose))
            continue
        sprite = "npc/" + row["npc_key"] if row.get("npc_key") else "monster/" + str(row.get("template_id", ""))
        if pose not in baked.get(sprite, set()):
            problems.append("%s: %s 에 %s 자세 그림이 없음" % (who, sprite, pose))
    print("%s NPC 자세: 서버 행 %d개, 어긋남 %d건" % ("OK  " if not problems else "FAIL", len(rows), len(problems)))
    for problem in problems:
        print("       -", problem)
    return len(problems)


def main() -> int:
    server_repo = Path(sys.argv[1] if len(sys.argv) > 1
                       else os.environ.get("SERVER_REPO", DEFAULT_SERVER))
    docs = server_repo / "docs" / "protocol"
    if not docs.is_dir():
        print(f"계약 문서를 찾을 수 없습니다: {docs}", file=sys.stderr)
        print("인자나 SERVER_REPO 환경 변수로 서버 저장소 경로를 지정하세요.",
              file=sys.stderr)
        return 2

    server, client = contract_types(docs)
    inbound, outbound = client_types(
        CLIENT_ROOT / "godot" / "scripts" / "net" / "protocol.gd")

    print("계약: 서버 메시지 %d종, 클라이언트 메시지 %d종"
          % (len(server), len(client)))
    print("클라이언트: 수신 %d종, 송신 %d종\n" % (len(inbound), len(outbound)))

    failures = 0
    checks = (
        ("서버 메시지 수신 처리", server, inbound),
        ("클라이언트 메시지 송신 상수", client, outbound),
    )
    for title, expected, actual in checks:
        missing = sorted(expected - actual)
        status = "OK  " if not missing else "FAIL"
        print("%s %s: 누락 %d종" % (status, title, len(missing)))
        for name in missing:
            print("       -", name)
        failures += len(missing)

    server_emotes, client_emotes = emote_ids(server_repo)
    same = server_emotes == client_emotes
    print("%s 감정 표현·빠른 대화: 서버 %d종, 클라이언트 %d종"
          % ("OK  " if same else "FAIL", len(server_emotes), len(client_emotes)))
    if not same:
        failures += 1
        for name in sorted(set(server_emotes) ^ set(client_emotes)):
            print("       -", name)
        if set(server_emotes) == set(client_emotes):
            print("       - 순서가 다릅니다")

    failures += check_fields(docs)
    failures += check_looks(server_repo)
    failures += check_server_keys(server_repo)
    failures += check_template_sprites(server_repo)
    failures += check_pose_values(server_repo)

    print()
    print("전체 통과" if failures == 0 else "누락 %d종" % failures)
    return 0 if failures == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
