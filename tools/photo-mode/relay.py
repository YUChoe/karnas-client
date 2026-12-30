# -*- coding: utf-8 -*-
"""게이트웨이와 게임 서버 사이에서 오가는 JSON 줄을 그대로 넘기며 적어 두는 중계(로컬 전용).

게이트웨이는 줄 하나를 프레임 하나로 바꾸기만 하므로 여기서 적은 줄이 클라이언트가 받는 메시지와 같다.
바이트는 고치지 않는다. 적을 때만 telnet 제어 바이트를 뺀다.
"""

import json
import re
import socket
import threading
import time
from typing import Any

HOST = "127.0.0.1"
# IAC 명령(3바이트)과 그 밖의 2바이트 명령. UTF-8 글에는 0xFF 가 없다
_IAC = re.compile(rb"\xff[\xfb-\xfe].|\xff.", re.DOTALL)


class Relay:
    """접속 하나마다 기록 목록 하나. 기록은 {"t": 시각(epoch), "d": "in"(서버→클라이언트)|"out", "m": 메시지}"""

    def __init__(self, target_port: int) -> None:
        self._target = target_port
        self._sessions: list[list[dict[str, Any]]] = []
        self._server = socket.create_server((HOST, 0))
        self.port: int = self._server.getsockname()[1]
        threading.Thread(target=self._accept, daemon=True).start()

    def take(self) -> list[dict[str, Any]]:
        """로그인까지 간 마지막 접속의 기록. 넘겨준 기록은 비운다"""
        sessions, self._sessions = self._sessions, []
        logged_in = [s for s in sessions if any(f["d"] == "out" and f["m"].get("type") == "login" for f in s)]
        return logged_in[-1] if logged_in else []

    def close(self) -> None:
        self._server.close()

    def _accept(self) -> None:
        while True:
            try:
                near, _ = self._server.accept()
            except OSError:
                return
            try:
                far = socket.create_connection((HOST, self._target), 10)
            except OSError:
                near.close()
                continue
            far.settimeout(None)
            session: list[dict[str, Any]] = []
            self._sessions.append(session)
            for source, sink, way in ((far, near, "in"), (near, far, "out")):
                threading.Thread(target=self._pump, args=(source, sink, way, session), daemon=True).start()

    @staticmethod
    def _pump(source: socket.socket, sink: socket.socket, way: str, session: list[dict[str, Any]]) -> None:
        rest = b""
        while True:
            try:
                chunk = source.recv(65536)
                if chunk:
                    sink.sendall(chunk)
            except OSError:
                chunk = b""
            if not chunk:
                for sock in (source, sink):
                    try:
                        sock.shutdown(socket.SHUT_RDWR)
                    except OSError:
                        pass
                return
            now = time.time()
            *lines, rest = (rest + chunk).split(b"\n")
            for line in lines:
                message = parse_line(line)
                if message is not None:
                    session.append({"t": now, "d": way, "m": message})


def parse_line(line: bytes) -> dict[str, Any] | None:
    """JSON 메시지 줄이면 사전, 아니면(telnet 협상 등) None"""
    try:
        message = json.loads(_IAC.sub(b"", line).decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError):
        return None
    return message if isinstance(message, dict) and message.get("type") else None
