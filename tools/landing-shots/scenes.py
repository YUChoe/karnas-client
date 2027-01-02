# -*- coding: utf-8 -*-
"""장면 선언 파일(scenes.json)을 서버 준비(`server_prep.py` 의 setup), 봇 설정, 캡처 드라이버 장면으로 바꾼다.

장면 형식은 README.md 에 있다. 계정 이름은 장면 순서로 정하고 비밀번호는 실행마다 새로 만든다(파일에 남기지 않는다).
"""

import json
import secrets
from pathlib import Path
from typing import Any

import crops

PERSON_KEYS = ("room", "near_npc", "cell", "stats", "items", "flags", "market_units", "mfa_secret_env")
TARGET = "@TARGET@"


def load(path: Path) -> dict[str, Any]:
    conf = json.loads(path.read_text(encoding="utf-8"))
    names = [scene["name"] for scene in conf["scenes"]]
    if len(names) != len(set(names)):
        raise ValueError(f"장면 이름이 겹친다: {names}")
    for scene in conf["scenes"]:
        for out in scene.get("outputs", []):
            if out["crop"] not in (*conf["crops"], *crops.PARTS):
                raise ValueError(f"{scene['name']}: 모르는 자르기 영역 {out['crop']}")
    return conf


def select(conf: dict[str, Any], only: list[str]) -> list[dict[str, Any]]:
    """이름을 주지 않으면 웹사이트 그림(outputs)이 있는 장면만"""
    if not only:
        return [scene for scene in conf["scenes"] if scene.get("outputs")]
    known = {scene["name"]: scene for scene in conf["scenes"]}
    missing = [name for name in only if name not in known]
    if missing:
        raise ValueError(f"없는 장면: {missing} (있는 것: {list(known)})")
    return [known[name] for name in only]


class Cast:
    """장면 하나의 계정들. people[0] 이 클라이언트로 찍는 캐릭터, 나머지는 봇"""

    def __init__(self, conf: dict[str, Any], scene: dict[str, Any], index: int) -> None:
        self.conf = conf
        self.scene = scene
        specs = [scene["player"], *scene.get("others", [])]
        self.locales = scene.get("locales", conf["locales"])
        self.people = [dict(spec, username=spec.get("username", f"lshot{index}u{i}"), password=secrets.token_hex(8))
                       for i, spec in enumerate(specs)]

    def _look(self, spec: dict[str, Any]) -> dict[str, str] | None:
        look = spec.get("look")
        if isinstance(look, str):
            return dict(self.conf["looks"][look])
        return look

    def accounts(self) -> list[dict[str, Any]]:
        out = []
        for person in self.people:
            acc = {"username": person["username"], "password": person["password"], "display_name": person["name"]}
            acc.update({key: person[key] for key in PERSON_KEYS if key in person})
            outfit = person.get("outfit")
            if outfit:
                worn = [{"template": template, "equipped": True} for template in self.conf["outfits"][outfit]]
                acc["items"] = worn + acc.get("items", [])
            look = self._look(person)
            if look:
                acc["look"] = look
            out.append(acc)
        return out

    def bots(self) -> list[dict[str, Any]]:
        return [{"username": p["username"], "password": p["password"], "mode": p.get("mode", "idle"),
                 "target": p.get("target", "")} for p in self.people[1:]]

    def driver(self, target: str = "") -> dict[str, Any]:
        """캡처 드라이버 장면. `{"shot": "x"}` 는 언어마다 `x-<언어>.png` 로 늘린다"""
        locales = self.locales
        player = self.people[0]
        steps: list[dict[str, Any]] = [{"login": {"username": player["username"], "password": player["password"]}}]
        steps += [{"equip": name} for name in player.get("equip", [])]
        for step in self.scene["steps"]:
            if "shot" not in step:
                text = json.dumps(step, ensure_ascii=False)
                if TARGET in text:
                    if not target:
                        raise ValueError(f"{self.scene['name']}: {TARGET} 를 채울 봇 대상이 없다")
                    step = json.loads(text.replace(TARGET, target))
                steps.append(step)
                continue
            for locale in locales:
                steps += [{"locale": locale}, {"wait": 0.4}, {"wait_for": "baked", "timeout": 40},
                          {"shot": f"{step['shot']}-{locale}"}]
            steps += [{"locale": locales[0]}, {"wait": 0.3}]
        return {"locale": locales[0], "window": self.conf["window"], "settle": 1.0,
                "timeout": self.scene.get("timeout", 150), "steps": steps}

    def shots(self) -> list[str]:
        """이 장면이 남겨야 할 PNG 이름(확장자 없이)"""
        return [f"{step['shot']}-{locale}" for step in self.scene["steps"] if "shot" in step
                for locale in self.locales]


def setup(casts: list[Cast]) -> dict[str, Any]:
    """서버 기동 전에 시험 DB 에 넣을 것(모든 장면의 계정·몬스터 고정)"""
    return {"accounts": [acc for cast in casts for acc in cast.accounts()],
            "monsters": [m for cast in casts for m in cast.scene.get("monsters", [])]}
