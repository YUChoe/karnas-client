# -*- coding: utf-8 -*-
"""랜딩 스크린샷 장면의 다른 플레이어(봇). 서버 작업 트리에서 서버 venv 로 돌린다(PYTHONPATH=.).

    python bot.py <게임 포트> <설정 JSON> <준비 파일>

설정: {"username", "password", "mode": "idle" | "fight", "target": "<몬스터 영어 이름>"}
외형·이름·자리는 서버 준비(server_prep.py)가 DB 에 넣었으므로 봇은 로그인만 한다.

- idle: 로그인해 그 방에 머문다
- fight: target 을 먼저 공격해 전투를 연다. 그 몬스터 id 를 준비 파일에 쓰면 도구가 장면의 `@TARGET@` 에 넣고
  클라이언트가 같은 전투에 합류한다. 전투가 이어지도록 자기 차례는 늘 넘긴다

준비되면 준비 파일에 `{"ok": true, "target": "<id>"}`, 실패하면 `{"ok": false, "error": "..."}` 를 쓴다.
표준 입력이 닫히거나 프로세스가 끝나면(도구가 끈다) 나간다.
"""

import json
import sys
import time
from pathlib import Path

from scripts.harness.client import HarnessClient

port, conf = int(sys.argv[1]), json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))
ready = Path(sys.argv[3])
client = HarnessClient(port=port, verbose=False)
inbox: list[dict] = []
room: dict = {}


def report(**data: object) -> None:
    ready.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")


def pull(ms: int = 100) -> None:
    global room
    for message in client.read_json(ms):
        if message.get("type") == "room_info":
            room = message
        inbox.append(message)


def wait(pred, timeout: float) -> dict:
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        for i, message in enumerate(inbox):
            if pred(message):
                return inbox.pop(i)
        pull(100)
        if client.closed_by_peer(0):
            raise SystemExit("서버가 연결을 닫았다")
    raise SystemExit(f"{timeout}초 안에 응답이 없다")


def act(verb: str, target: str = "") -> int:
    message: dict = {"type": "action", "verb": verb, "params": {}}
    if target:
        message["target"] = target
    return client.send_json(message) or 0


def login() -> None:
    client.connect()
    wait(lambda m: m.get("type") == "welcome", 10)
    seq = client.send_json({"type": "login", "username": conf["username"], "password": conf["password"]})
    reply = wait(lambda m: m.get("seq") == seq, 10)
    if reply.get("success") is not True:
        raise SystemExit(f"로그인 실패 {reply.get('reason_code')}")
    wait(lambda m: m.get("type") == "room_info", 10)
    pull(300)


def open_fight() -> str:
    """target 이름의 살아 있는 몬스터를 공격한다. 그 id"""
    end = time.monotonic() + 30
    while time.monotonic() < end:
        monster = next((e for e in room.get("entities") or [] if e.get("kind") == "monster" and e.get("is_alive")
                        and (e.get("name") or {}).get("en") == conf["target"]), None)
        if monster is not None:
            inbox.clear()
            act("attack", monster["id"])
            wait(lambda m: m.get("type") == "combat_state", 10)
            return str(monster["id"])
        inbox.clear()
        act("look")
        wait(lambda m: m.get("type") == "room_info", 10)
        time.sleep(0.5)
    raise SystemExit(f"방에 {conf['target']} 이 없다")


def stay() -> None:
    """서버가 닫거나 도구가 끌 때까지 머문다. fight 면 자기 차례를 넘긴다"""
    while not client.closed_by_peer(0):
        pull(200)
        while inbox:
            message = inbox.pop(0)
            if conf.get("mode") == "fight" and message.get("type") == "combat_state" \
                    and message.get("is_my_turn") and not message.get("is_over"):
                time.sleep(1.0)
                act("end_turn")


try:
    login()
    target = open_fight() if conf.get("mode") == "fight" else ""
    report(ok=True, target=target)
except SystemExit as exc:
    report(ok=False, error=str(exc))
    raise
stay()
