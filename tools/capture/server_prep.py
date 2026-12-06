# -*- coding: utf-8 -*-
"""캡처 장면의 `setup` 을 시험 DB 에 적용한다(서버 기동 전).

local_up `--serve --pre-start` 가 서버 저장소의 venv·작업 트리에서 `python server_prep.py <DB>` 로 부른다.
장면의 `setup` 은 환경 변수 CAPTURE_SETUP(local_up 이 KARNAS_* 를 걸러 내므로 접두사 없이)이 가리키는 JSON 파일이다. 서버 코드(AuthService, 템플릿 로더,
item_quality.create_item)를 그대로 써서 계정과 아이템을 만든다.

    {"accounts": [{"username": "...", "password": "...", "locale": "ko", "display_name": "...",
                   "room": [x, y] 또는 "near_npc": "<npc_key>", "stats": {"strength": 3},
                   "items": [{"template": "silver_coin", "quantity": 30}],
                   "quests": [{"id": "...", "status": "completed", "stage": "done", "rewards_granted": 1}],
                   "flags": {"key": "value"}}]}
"""

import asyncio
import json
import os
import sqlite3
import sys
from pathlib import Path
from typing import Any

import src.mud_engine.game  # noqa: F401 - 모델 등록
from src.mud_engine.config.template_loader import TemplateLoader
from src.mud_engine.database.connection import DatabaseManager
from src.mud_engine.game.auth import AuthService
from src.mud_engine.game.item_quality import SOURCE_REWARD, create_item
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
    for stat, value in acc.get("stats", {}).items():
        updates[f"stat_{stat}"] = value
    unknown = set(updates) - columns
    if unknown:
        raise SystemExit(f"players 에 없는 칼럼: {sorted(unknown)}")
    if updates:
        assigns = ", ".join(f"{name} = ?" for name in updates)
        con.execute(f"UPDATE players SET {assigns} WHERE id = ?", (*updates.values(), pid))

    for spec in acc.get("items", []):
        item = create_item(loader, spec["template"], "inventory", pid, SOURCE_REWARD)
        if item is None:
            raise SystemExit(f"아이템 템플릿 {spec['template']} 이 없다")
        if "quantity" in spec:
            item.properties["quantity"] = spec["quantity"]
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
    return {"username": acc["username"], "room": room, "items": len(acc.get("items", []))}


def main() -> int:
    db_path = Path(sys.argv[1])
    setup = json.loads(Path(os.environ["CAPTURE_SETUP"]).read_text(encoding="utf-8"))
    accounts = setup.get("accounts", [])
    if not accounts:
        return 0
    asyncio.run(create_accounts(db_path, accounts))
    loader = TemplateLoader("configs")
    asyncio.run(loader.load_all_templates())
    con = sqlite3.connect(str(db_path))
    try:
        done = [apply_account(con, loader, acc) for acc in accounts]
        con.commit()
    finally:
        con.close()
    print(f"[capture] 준비 {json.dumps(done, ensure_ascii=False)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
