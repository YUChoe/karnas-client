# -*- coding: utf-8 -*-
"""캡처 장면의 `setup` 을 시험 DB 에 적용한다(서버 기동 전).

local_up `--serve --pre-start` 가 서버 저장소의 venv·작업 트리에서 `python server_prep.py <DB>` 로 부른다.
장면의 `setup` 은 환경 변수 CAPTURE_SETUP(local_up 이 KARNAS_* 를 걸러 내므로 접두사 없이)이 가리키는 JSON 파일이다. 서버 코드(AuthService, 템플릿 로더,
item_quality.create_item)를 그대로 써서 계정과 아이템을 만든다.

    {"accounts": [{"username": "...", "password": "...", "locale": "ko", "display_name": "...",
                   "room": [x, y] 또는 "near_npc": "<npc_key>", "cell": [x, y], "stats": {"strength": 3},
                   "look": {"body": "body_2", "hair": "hair_bob", ...},
                   "items": [{"template": "silver_coin", "quantity": 30}],
                   "quests": [{"id": "...", "status": "completed", "stage": "done", "rewards_granted": 1}],
                   "flags": {"key": "value"}, "skills": {"weapon:club": [1, 25]}}],
     "monsters": [{"room": [x, y], "name": "Veteran Guard", "cell": [x, y], "roam": false}],
     "checkpoints": [{"account": "qa_den_ready", "checkpoint": "den_ready"}]}

- `cell`: 로그인 칸(`players.last_cell_x/y`). 걸을 수 없거나 차 있으면 서버가 가까운 빈 칸에 둔다
- `items[].properties`: 개체 상태 덮어쓰기(`quality`, `ench`, `k_ench` 등)
- `items[].equipped`: true 면 입은 채로 시작한다. 로그인 뒤 장착하면 남는 기록 문장이 없다. 힘 요구를 채우지 못하면 서버가 로그인 때 벗긴다
- `skills`: 무기 숙련 `[단계, 연습치]`(nethack-items 서버의 `player_skills`)
- `look`: 외형을 정한 캐릭터로 만든다(`player_looks`). 빠진 키는 카탈로그 기본값, 없는 키·값은 실패
- `monsters`: 그 방에서 영어 이름이 같은 몬스터·NPC 의 칸을 고정한다. `roam: false` 면 배회하지 않는다.
  같은 이름이 여럿이면 `nth`(id 순 0부터)로, 또는 `id` 로 고른다. `properties` 는 행 properties 에 덮어쓴다(예 `{"pose": "sit"}`)
- `spawn`: `[{"room": [x, y], "template": "template_square_guard", "cell": [x, y]}]` 템플릿 그대로 몬스터 행을 그 방에 더한다(시험 DB 에 서 있는 곳이 없는 템플릿을 찍을 때). `properties.template_id` 가 채워진다. `"aggro": true` 면 템플릿의 감지 거리(`aggro_range`)를 넣어 선공 몬스터로 세운다(기본은 0, 선공 없음). `"pack": "<id>"`(와 우두머리 하나의 `"pack_leader": true`)면 그 무리 표식을 단다(서버 PR 266 이상)
- `checkpoints`: 서버 저장소의 체크포인트(`qa/checkpoints/<id>.json`, 서버 item 182)로 qa 계정을 만들고 그 상태로 맞춘다.
  비밀번호는 서버의 `scripts.qa.ops.QA_PASSWORD`(`qa-local-pass`). 체크포인트가 없는 서버(PR #161 전)면 실패한다
- `layouts`: `[{"room": [x, y], "layout": {...}}]` 그 방의 `rooms.layout` 을 바꾼다(새 사물 그림을 실제 방에서 찍을 때)
- 경매장(게임패드 5단계): `market_units`(시험 재화 수, 시험 표시 lot 으로 지급), `mfa_secret_env`(base32 TOTP 비밀이 든 환경
  변수 이름. 그 비밀로 2단계 인증을 켠 계정이 된다. 비밀은 기록에 남기지 않는다). 해금은 `flags` 의 `unlock.eol_stat_raise`,
  경매인 방은 `near_npc: auctioneer_osric`. 시험 서버(local_up)는 `configs/market.test.json` 으로 경매장을 켠다
- `objects`: `[{"room": [x, y], "template": "common_well", "cell": [x, y]}]` 고정 사물을 그 칸에 둔다. 같은 템플릿 행이 있으면 칸만
  바꾼다. 템플릿 정의가 없으면 `name`·`description`({"ko", "en"})으로 행을 만든다
"""

import asyncio
import json
import os
import sqlite3
import sys
import uuid
from pathlib import Path
from typing import Any

import src.mud_engine.game  # noqa: F401 - 모델 등록
from src.mud_engine.config.template_loader import TemplateLoader
from src.mud_engine.database.connection import DatabaseManager
from src.mud_engine.game.auth import AuthService
from src.mud_engine.game.item_quality import SOURCE_REWARD, create_item
from src.mud_engine.game.looks.catalog import get_catalog
from src.mud_engine.game.repositories import PlayerRepository


async def create_accounts(db_path: Path, accounts: list[dict[str, Any]]) -> None:
    db = DatabaseManager(f"sqlite:///{db_path.as_posix()}")
    await db.initialize()
    try:
        auth = AuthService(PlayerRepository(db))
        for acc in accounts:
            await auth.create_account(acc["username"], acc["password"], preferred_locale=acc.get("locale", "ko"))
    finally:
        await db.close()


def apply_account(con: sqlite3.Connection, loader: TemplateLoader, acc: dict[str, Any]) -> dict[str, Any]:
    pid = con.execute("SELECT id FROM players WHERE username = ?", (acc["username"],)).fetchone()[0]
    columns = {row[1] for row in con.execute("PRAGMA table_info(players)")}
    updates: dict[str, Any] = {}
    if "display_name" in acc:
        updates["display_name"] = acc["display_name"]
    room = acc.get("room")
    if "near_npc" in acc:
        row = con.execute("SELECT x, y FROM monsters WHERE npc_key = ?", (acc["near_npc"],)).fetchone()
        if row is None:
            raise SystemExit(f"npc_key {acc['near_npc']} 가 없다")
        room = list(row)
    if room is not None:
        updates["last_room_x"], updates["last_room_y"] = room
    if "cell" in acc:
        updates["last_cell_x"], updates["last_cell_y"] = acc["cell"]
    for stat, value in acc.get("stats", {}).items():
        updates[f"stat_{stat}"] = value
    unknown = set(updates) - columns
    if unknown:
        raise SystemExit(f"players 에 없는 칼럼: {sorted(unknown)}")
    if updates:
        assigns = ", ".join(f"{name} = ?" for name in updates)
        con.execute(f"UPDATE players SET {assigns} WHERE id = ?", (*updates.values(), pid))

    if "look" in acc:
        catalog = get_catalog()
        unknown_keys = set(acc["look"]) - set(catalog.slots)
        shown, replaced = catalog.shown(acc["look"])
        bad = sorted(unknown_keys | (replaced & set(acc["look"])))
        if bad:
            raise SystemExit(f"외형 값이 카탈로그에 없다: {bad}")
        con.execute("INSERT INTO player_looks (player_id, look, catalog_rev) VALUES (?, ?, ?)",
                    (pid, json.dumps(shown), catalog.rev))
    for spec in acc.get("items", []):
        item = create_item(loader, spec["template"], "inventory", pid, SOURCE_REWARD)
        if item is None:
            raise SystemExit(f"아이템 템플릿 {spec['template']} 이 없다")
        if "quantity" in spec:
            item.properties["quantity"] = spec["quantity"]
        # 개체 상태 덮어쓰기(등급 quality, 강화값 ench·수치 앎 k_ench 등). 서버가 그대로 읽는다
        item.properties.update(spec.get("properties", {}))
        item.is_equipped = bool(spec.get("equipped"))
        row = item.to_dict()
        con.execute(f"INSERT INTO game_objects ({', '.join(row)}) VALUES ({', '.join('?' * len(row))})",
                    tuple(row.values()))
    for quest in acc.get("quests", []):
        con.execute(
            "INSERT INTO player_quests (player_id, quest_id, status, stage, rewards_granted, completed_at)"
            " VALUES (?, ?, ?, ?, ?, CASE WHEN ? = 'completed' THEN CURRENT_TIMESTAMP END)",
            (pid, quest["id"], quest.get("status", "in_progress"), quest.get("stage"),
             int(quest.get("rewards_granted", 0)), quest.get("status")),
        )
    for key, value in acc.get("flags", {}).items():
        con.execute("INSERT INTO player_flags (player_id, key, value) VALUES (?, ?, ?)", (pid, key, str(value)))
    # 무기 숙련(nethack-items, 스키마 v12 player_skills). {"weapon:club": [단계, 연습치]}
    for skill_id, (tier, practice) in acc.get("skills", {}).items():
        con.execute("INSERT INTO player_skills (player_id, skill_id, tier, practice, source) VALUES (?, ?, ?, ?, ?)",
                    (pid, skill_id, int(tier), int(practice), "capture"))
    if "mfa_secret_env" in acc:
        enroll_mfa(con, pid, acc["mfa_secret_env"])
    return {"username": acc["username"], "room": room, "items": len(acc.get("items", [])), "id": pid}


def enroll_mfa(con: sqlite3.Connection, pid: str, env_name: str) -> None:
    """환경 변수의 base32 TOTP 비밀로 2단계 인증을 켠 계정으로 만든다(웹 등록과 같은 암호문). 비밀은 출력하지 않는다."""
    import base64

    from src.mud_engine.web.auth.crypto import MfaCipher
    from src.mud_engine.web.config import load_mfa_keys

    secret = os.environ.get(env_name, "").strip().upper()
    if not secret:
        raise SystemExit(f"환경 변수 {env_name} 가 비었다")
    key_id, keys = load_mfa_keys(os.environ)
    raw = base64.b32decode(secret + "=" * (-len(secret) % 8))
    used_key, blob = MfaCipher(keys, key_id).encrypt(raw, pid)
    con.execute("INSERT OR REPLACE INTO account_mfa (player_id, status, secret_enc, key_id, last_step, activated_at)"
                " VALUES (?, 'active', ?, ?, 0, CURRENT_TIMESTAMP)", (pid, blob, used_key))


async def grant_units(db_path: Path, grants: list[tuple[str, int]]) -> None:
    """시험 재화(시험 표시 lot)를 준다. 경매장 시험 재화 기간에만 경매에 쓸 수 있다."""
    from src.mud_engine.game.wallet import admin_ops

    db = DatabaseManager(f"sqlite:///{db_path.as_posix()}")
    await db.initialize()
    try:
        for pid, units in grants:
            await admin_ops.grant(db, pid, units, "capture", test_units=True)
    finally:
        await db.close()


def pin_monster(con: sqlite3.Connection, spec: dict[str, Any]) -> None:
    x, y = spec["room"]
    if "id" in spec:
        rows = con.execute("SELECT id, properties FROM monsters WHERE id = ?", (spec["id"],)).fetchall()
    else:
        rows = con.execute("SELECT id, properties FROM monsters WHERE x = ? AND y = ? AND name_en = ? ORDER BY id",
                           (x, y, spec["name"])).fetchall()
    nth = int(spec.get("nth", 0))
    if len(rows) <= nth:
        raise SystemExit(f"방 {x},{y} 에 몬스터 {spec.get('id') or spec.get('name')} 이 없다")
    row_id, raw = rows[nth]
    updates: dict[str, Any] = {}
    if "cell" in spec:
        updates["cell_x"], updates["cell_y"] = spec["cell"]
    if spec.get("roam") is False:
        updates["roaming_range"] = 0
    if "properties" in spec:
        # 몬스터 행 properties 에 덮어쓴다(자세 `pose` 등 서버가 실어 보내는 값을 시험할 때)
        merged = json.loads(raw) if raw else {}
        merged.update(spec["properties"])
        updates["properties"] = json.dumps(merged, ensure_ascii=False)
    if updates:
        assigns = ", ".join(f"{name} = ?" for name in updates)
        con.execute(f"UPDATE monsters SET {assigns} WHERE id = ?", (*updates.values(), row_id))


def spawn_monster(con: sqlite3.Connection, loader: TemplateLoader, spec: dict[str, Any]) -> None:
    """템플릿 그대로 몬스터 행 하나를 그 방에 더한다. 시험 DB 에 서 있는 곳이 없는 템플릿(광장 경비병 등)을 찍는다.

    `properties.template_id` 를 채우므로 서버가 `monster/<template_id>` 그림 열쇠를 보낸다(item 211)
    """
    x, y = spec["room"]
    template_id = spec["template"]
    tpl = loader.get_monster_template(template_id)
    if tpl is None:
        raise SystemExit(f"템플릿 {template_id} 이(가) 없다")
    name, description = tpl.get("name", {}), tpl.get("description", {})
    cell = spec.get("cell") or [None, None]
    properties = {"template_id": template_id, "is_template": False, "unarmed_attack": tpl.get("unarmed_attack", {})}
    # 몹 무리(서버 PR 266 이상): 같은 `pack` 값이 한 무리, `pack_leader` 가 우두머리
    if spec.get("pack"):
        properties["pack_id"] = str(spec["pack"])
        if spec.get("pack_leader"):
            properties["pack_leader"] = True
    con.execute(
        "INSERT INTO monsters (id, name_en, name_ko, description_en, description_ko, monster_type, behavior, stats, "
        "drop_items, x, y, respawn_time, is_alive, aggro_range, roaming_range, properties, faction_id, cell_x, cell_y) "
        "VALUES (?, ?, ?, ?, ?, ?, ?, ?, '[]', ?, ?, ?, 1, ?, 0, ?, ?, ?, ?)",
        (str(uuid.uuid4()), name.get("en", ""), name.get("ko", ""), description.get("en", ""), description.get("ko", ""),
         str(tpl.get("monster_type", "PASSIVE")).lower(), "stationary", json.dumps(tpl.get("stats", {})),
         # 선공 몬스터는 템플릿의 리스폰 시간도 쓴다. 0 이면 쓰러뜨린 곳에 바로 다시 서서 곧장 다시 덤빈다
         x, y, int(tpl.get("respawn_time", 300)) if spec.get("aggro") else 0,
         int(tpl.get("aggro_range", 0)) if spec.get("aggro") else 0,
         json.dumps(properties, ensure_ascii=False), tpl.get("faction_id"), cell[0], cell[1]),
    )


def set_layout(con: sqlite3.Connection, spec: dict[str, Any]) -> None:
    """방 레이아웃(`rooms.layout`, 서버 migration_v3)을 바꾼다. `text`(`{"ko", "en"}`)를 주면 방 글도 바꾼다."""
    x, y = spec["room"]
    done = con.execute("UPDATE rooms SET layout = ? WHERE x = ? AND y = ?",
                       (json.dumps(spec["layout"], ensure_ascii=False), x, y))
    if done.rowcount != 1:
        raise SystemExit(f"방 {x},{y} 이 없다")
    if "text" in spec:
        con.execute("UPDATE rooms SET description_ko = ?, description_en = ? WHERE x = ? AND y = ?",
                    (spec["text"]["ko"], spec["text"]["en"], x, y))


def place_object(con: sqlite3.Connection, loader: TemplateLoader, spec: dict[str, Any]) -> None:
    """고정 사물을 방 칸에 둔다. 그 방에 같은 템플릿 행이 있으면 칸만 바꾸고, 없으면 행을 더한다.

    템플릿 정의가 없는 사물(운영 DB 에만 있는 행)은 `name`·`description`({"ko", "en"})으로 행을 만든다
    """
    x, y = spec["room"]
    template_id = spec["template"]
    room = con.execute("SELECT id FROM rooms WHERE x = ? AND y = ?", (x, y)).fetchone()
    if room is None:
        raise SystemExit(f"방 {x},{y} 이 없다")
    cell = spec.get("cell") or [None, None]
    done = con.execute(
        "UPDATE game_objects SET cell_x = ?, cell_y = ? WHERE location_type = 'room' AND location_id = ?"
        " AND json_extract(properties, '$.template_id') = ?", (cell[0], cell[1], room[0], template_id))
    if done.rowcount:
        return
    item = create_item(loader, template_id, "room", room[0], SOURCE_REWARD) if "name" not in spec else None
    if item is not None:
        row = item.to_dict()
        row["cell_x"], row["cell_y"] = cell
    else:
        name, description = spec.get("name") or {}, spec.get("description") or {}
        if not name:
            raise SystemExit(f"아이템 템플릿 {template_id} 이 없다(name 을 준다)")
        row = {"id": str(uuid.uuid4()), "name_en": name.get("en", ""), "name_ko": name.get("ko", ""),
               "description_en": description.get("en", ""), "description_ko": description.get("ko", ""),
               "location_type": "room", "location_id": room[0], "weight": 0.0, "cell_x": cell[0], "cell_y": cell[1],
               "properties": json.dumps({"fixed": True, "template_id": template_id, "is_template": False})}
    con.execute(f"INSERT INTO game_objects ({', '.join(row)}) VALUES ({', '.join('?' * len(row))})",
                tuple(row.values()))


def main() -> int:
    db_path = Path(sys.argv[1])
    setup = json.loads(Path(os.environ["CAPTURE_SETUP"]).read_text(encoding="utf-8"))
    accounts = setup.get("accounts", [])
    monsters = setup.get("monsters", [])
    spawns = setup.get("spawn", [])
    layouts = setup.get("layouts", [])
    objects = setup.get("objects", [])
    checkpoints = setup.get("checkpoints", [])
    if checkpoints:
        from scripts.qa.ops import create_and_apply  # 서버 저장소(item 182)

        pairs = [(c["account"], c["checkpoint"]) for c in checkpoints]
        done_cp = asyncio.run(create_and_apply(db_path, pairs, "capture"))
        print(f"[capture] 체크포인트 {[(d['username'], d['checkpoint']) for d in done_cp]}")
    if not accounts and not monsters and not spawns and not layouts and not objects:
        return 0
    if accounts:
        asyncio.run(create_accounts(db_path, accounts))
    # 기본 경로: 콘텐츠 분리(서버 PR #134) 뒤에는 콘텐츠 루트, 그 전 서버는 configs
    loader = TemplateLoader()
    asyncio.run(loader.load_all_templates())
    con = sqlite3.connect(str(db_path))
    try:
        done = [apply_account(con, loader, acc) for acc in accounts]
        for spec in spawns:
            spawn_monster(con, loader, spec)
        for spec in monsters:
            pin_monster(con, spec)
        for spec in layouts:
            set_layout(con, spec)
        for spec in objects:
            place_object(con, loader, spec)
        con.commit()
    finally:
        con.close()
    grants = [(d["id"], int(acc["market_units"])) for d, acc in zip(done, accounts) if acc.get("market_units")]
    if grants:
        asyncio.run(grant_units(db_path, grants))
    for d in done:
        d.pop("id", None)
    print(f"[capture] 준비 {json.dumps(done, ensure_ascii=False)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
