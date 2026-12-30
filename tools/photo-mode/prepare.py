# -*- coding: utf-8 -*-
"""시험 DB 준비(`tools/capture/server_prep.py` 그대로)에 더해 포토 모드의 더하기 목록을 뽑는다.

local_up `--pre-start` 가 서버 작업 트리의 python 으로 부른다. `CAPTURE_PHOTO_CATALOG` 가 가리키는 파일에 쓴다.
목록은 시험 DB 의 몬스터·NPC·방 사물 행과 템플릿을 서버의 직렬화 함수로 바꾼 엔티티라, 서버가 방에 보내는 모양과 같다.

    {"monsters": [엔티티], "objects": [엔티티], "outfits": {"<칸>": [{"name", "look"|"gear"}]}, "bare": {옷 키}}
"""

import asyncio
import json
import os
import sqlite3
import sys
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "capture"))

import server_prep  # noqa: E402 - 서버 모델도 함께 등록한다
from src.mud_engine.config.template_loader import TemplateLoader  # noqa: E402
from src.mud_engine.game.looks.catalog import get_catalog  # noqa: E402
from src.mud_engine.game.looks.outfit import GEAR_SLOTS, material_kind  # noqa: E402
from src.mud_engine.game.models.gameobject import GameObject  # noqa: E402
from src.mud_engine.game.monster import Monster  # noqa: E402
from src.mud_engine.server.serialization.entity import serialize_monster, serialize_object  # noqa: E402

# 목록에서 고를 때 뜻이 없는 값. 던전 회차·시체처럼 그 자리에만 있는 것은 뺀다
SKIP_KEYS = ("corpse_owner_id", "run_loot")


def unique(entities: list[dict[str, Any]], keys: tuple[str, ...]) -> list[dict[str, Any]]:
    seen: dict[str, dict[str, Any]] = {}
    for entity in entities:
        if any(key in entity for key in SKIP_KEYS):
            continue
        for key in ("pack_id", "pack_leader", "seat", "cell"):
            entity.pop(key, None)
        entity["id"] = ""
        seen.setdefault(json.dumps([entity.get(k) for k in keys], ensure_ascii=False, sort_keys=True), entity)
    return sorted(seen.values(), key=lambda e: str((e.get("name") or {}).get("ko")))


def monsters(con: sqlite3.Connection, loader: TemplateLoader) -> list[dict[str, Any]]:
    out = []
    for row in con.execute("SELECT * FROM monsters"):
        monster = Monster.from_dict(dict(row))
        out.append(serialize_monster(monster, can_talk=bool(getattr(monster, "npc_key", None))))
    for template_id in loader.get_all_monster_templates():
        made = loader.create_monster_from_template(template_id, "", "")
        if made is not None:
            out.append(serialize_monster(made))
    for entity in out:
        entity["hp"], entity["is_alive"] = entity["max_hp"], True
    return unique(out, ("name", "sprite", "pose", "disposition"))


def objects(con: sqlite3.Connection, loader: TemplateLoader) -> list[dict[str, Any]]:
    out = [serialize_object(GameObject.from_dict(dict(row)))
           for row in con.execute("SELECT * FROM game_objects WHERE location_type = 'room'")]
    for template_id in loader.get_all_item_templates():
        made = loader.create_item_from_template(template_id, "")
        if made is not None:
            out.append(serialize_object(made))
    return unique(out, ("name", "sprite"))


def outfits(loader: TemplateLoader) -> dict[str, list[dict[str, Any]]]:
    """입으면 겉모습이 바뀌는 아이템. 칸 → [{name, look}] 또는 재질 겉모습 [{name, gear}]"""
    out: dict[str, list[dict[str, Any]]] = {}
    for template in loader.get_all_item_templates().values():
        slot = template.get("equipment_slot")
        if slot not in GEAR_SLOTS:
            continue
        entry: dict[str, Any] = {"name": {"ko": template.get("name_ko"), "en": template.get("name_en")}}
        look = template.get("look")
        if isinstance(look, dict) and look and slot != "head":
            entry["look"] = look
        else:
            entry["gear"] = material_kind(template)
        out.setdefault(slot, []).append(entry)
    for entries in out.values():
        entries.sort(key=lambda e: str(e["name"]["ko"]))
    return out


def write_catalog(db_path: Path, target: Path) -> None:
    loader = TemplateLoader()
    asyncio.run(loader.load_all_templates())
    con = sqlite3.connect(str(db_path))
    con.row_factory = sqlite3.Row
    try:
        data = {"monsters": monsters(con, loader), "objects": objects(con, loader), "outfits": outfits(loader),
                "bare": dict(get_catalog().bare)}
    finally:
        con.close()
    target.write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"[photo] 목록 몬스터 {len(data['monsters'])}, 사물 {len(data['objects'])}")


if __name__ == "__main__":
    code = server_prep.main()
    catalog = os.environ.get("CAPTURE_PHOTO_CATALOG")
    if code == 0 and catalog:
        write_catalog(Path(sys.argv[1]), Path(catalog))
    sys.exit(code)
