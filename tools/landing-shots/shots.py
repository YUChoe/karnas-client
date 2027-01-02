#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""랜딩페이지 게임 화면을 장면 선언(scenes.json)대로 다시 만든다.

    python tools/landing-shots/shots.py --site C:/path/to/karnas-website
    python tools/landing-shots/shots.py --site <체크아웃> --only church          # 장면 하나만
    python tools/landing-shots/shots.py --site <체크아웃> --client . --server C:/path/to/server-worktree

1. 클라이언트·서버 작업 트리를 커밋별 캐시에서 고른다(trees.py). 같은 커밋이면 다시 빌드하지 않는다
2. 고른 장면 전부의 계정·외형·장비·칸·몬스터 고정을 시험 DB 에 한 번에 넣고 로컬 서버(낮 고정)·게이트웨이를 띄운다
3. 장면마다 봇을 붙이고 클라이언트를 띄워 장면을 세운 뒤, 장면의 언어(`locales`)마다 찍는다
4. 장면이 실패하면 서버를 새 DB 로 다시 띄워 그 장면만 다시 한다(`--attempts`). 끝내 안 되면 한 줄로 남기고 계속한다
5. 기존 이미지 관례(자르기, webp 82, og jpg)로 웹사이트 `public/img/` 에 쓰고 바뀐 파일 목록과 전후 대조표를 남긴다

PR·운영 반영은 하지 않는다. 로컬(127.0.0.1)만 쓴다.
"""

import argparse
import json
import shutil
import subprocess
import sys
import tempfile
import time
import uuid
from datetime import datetime
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "capture"))
sys.path.insert(0, str(HERE))

import images  # noqa: E402
import run  # noqa: E402
import scenes  # noqa: E402
import trees  # noqa: E402

BOT_READY_TIMEOUT = 40.0


class Stack:
    """로컬 서버(local_up --serve)와 게이트웨이 한 벌"""

    def __init__(self, tree: Path, python: str, setup: dict, fixed_time: bool) -> None:
        self.tree, self.python, self.setup, self.fixed_time = tree, python, setup, fixed_time
        self.time_of_day = ""
        self.tmp: Path | None = None
        self.server = self.gateway = None
        self.game_port = self.ws_port = 0

    def start(self, time_of_day: str) -> float:
        started = time.monotonic()
        self.tmp = Path(tempfile.mkdtemp(prefix="karnas-landing-"))
        self.time_of_day = time_of_day
        extra = ("--time-of-day", time_of_day) if self.fixed_time else ()
        self.server, ready = run.start_server(self.tree, self.python, self.tmp, self.setup, False, False, extra)
        self.game_port = ready["game_port"]
        self.gateway, self.ws_port = run.start_gateway(self.tmp, self.game_port)
        return time.monotonic() - started

    def alive(self) -> bool:
        return (self.server is not None and self.server.poll() is None and self.gateway is not None
                and self.gateway.poll() is None and run.port_open(self.game_port))

    def stop(self, keep_logs: Path | None = None) -> None:
        if self.gateway is not None:
            self.gateway.terminate()
            try:
                self.gateway.wait(10)
            except subprocess.TimeoutExpired:
                run.kill_tree(self.gateway)
        if self.server is not None:
            run.stop_server(self.server)
        if self.tmp is not None:
            if keep_logs is not None:
                keep_logs.mkdir(parents=True, exist_ok=True)
                for log in self.tmp.rglob("*.log"):
                    shutil.copy(log, keep_logs / f"{log.parent.name}-{log.name}")
            shutil.rmtree(self.tmp, ignore_errors=True)
        self.server = self.gateway = self.tmp = None


def start_bots(stack: Stack, cast: scenes.Cast, work: Path) -> tuple[list[subprocess.Popen], str]:
    """봇을 붙이고 모두 준비될 때까지 기다린다. (프로세스들, fight 봇이 연 몬스터 id)"""
    procs, ready_files = [], []
    env = dict(run.os.environ, PYTHONPATH=".", PYTHONIOENCODING="utf-8")
    for i, bot in enumerate(cast.bots()):
        conf, ready = work / f"bot{i}.json", work / f"bot{i}.ready"
        conf.write_text(json.dumps(bot), encoding="utf-8")
        # 자식이 핸들을 물려받으므로 여기서는 바로 닫는다(남은 핸들이 임시 폴더 지우기를 막지 않게)
        with open(work / f"bot{i}.log", "wb") as log:
            procs.append(subprocess.Popen(
                [stack.python, str(HERE / "bot.py"), str(stack.game_port), str(conf), str(ready)], cwd=stack.tree,
                env=env, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT))
        ready_files.append(ready)
    deadline = time.monotonic() + BOT_READY_TIMEOUT
    target = ""
    for i, ready in enumerate(ready_files):
        while not ready.exists():
            if time.monotonic() > deadline or procs[i].poll() is not None and not ready.exists():
                raise run.CaptureError(f"봇 {i} 가 준비되지 않았다")
            time.sleep(0.2)
        time.sleep(0.05)
        state = json.loads(ready.read_text(encoding="utf-8"))
        if not state.get("ok"):
            raise run.CaptureError(f"봇 {i}: {state.get('error')}")
        target = target or state.get("target", "")
    return procs, target


def run_scene(stack: Stack, cast: scenes.Cast, project: Path, raw: Path, dir_name: str, attempt: int) -> str:
    """장면 하나. 성공하면 "", 실패하면 이유 한 줄"""
    work = stack.tmp / f"{cast.scene['name']}-{attempt}"
    work.mkdir()
    bots: list[subprocess.Popen] = []
    try:
        bots, target = start_bots(stack, cast, work)
        scenario = cast.driver(target)
        for shot in cast.shots():
            (raw / f"{shot}.png").unlink(missing_ok=True)
        run.prepare_client(stack.ws_port, dir_name, project=project)
        try:
            code, lines = run.run_client(work, scenario, raw, scenario["timeout"] + 30, project=project)
        finally:
            run.override_of(None, project).unlink(missing_ok=True)
        fail = next((line for line in lines if line.startswith("fail ")), "")
        missing = [shot for shot in cast.shots() if not (raw / f"{shot}.png").exists()]
        if code != 0 or fail or missing:
            return fail or f"클라이언트 종료 코드 {code}, 없는 캡처 {missing}"
        return ""
    except (run.CaptureError, ValueError) as exc:
        return str(exc).splitlines()[0]
    finally:
        for bot in bots:
            run.kill_tree(bot)
        if not stack.alive():
            run.log("서버·게이트웨이가 내려가 있다")


def main() -> int:
    parser = argparse.ArgumentParser(description="랜딩페이지 게임 화면을 장면 선언대로 다시 만든다")
    parser.add_argument("--site", required=True, type=Path, help="웹사이트 체크아웃(public/img 에 쓴다)")
    parser.add_argument("--only", nargs="*", default=[], help="이 장면만(이름, scenes.json). 없으면 웹사이트 그림이 있는 장면 모두")
    parser.add_argument("--client", default="origin/mvp", help="클라이언트 커밋·브랜치 또는 저장소 폴더(기본 origin/mvp)")
    parser.add_argument("--server", default="origin/mvp", help="서버 커밋·브랜치 또는 작업 트리 폴더(기본 origin/mvp)")
    parser.add_argument("--scenes", type=Path, default=HERE / "scenes.json", help="장면 선언 파일")
    parser.add_argument("--out", type=Path, help="캡처 원본·대조표·보고 폴더(기본 캐시 아래 runs/<시각>)")
    parser.add_argument("--attempts", type=int, default=2, help="장면마다 시도 횟수(기본 2)")
    args = parser.parse_args()

    started = time.monotonic()
    site_img = args.site.resolve() / "public/img"
    if not site_img.is_dir():
        parser.error(f"{site_img} 가 없다")
    conf = scenes.load(args.scenes)
    chosen = scenes.select(conf, [n for item in args.only for n in item.split(",") if n])
    casts = [scenes.Cast(conf, scene, conf["scenes"].index(scene)) for scene in chosen]
    # 낮밤이 같은 장면끼리 이어 찍는다(낮밤이 바뀔 때만 서버를 다시 띄운다)
    order = list(dict.fromkeys(c.scene.get("time_of_day", conf["time_of_day"]) for c in casts))
    casts.sort(key=lambda c: order.index(c.scene.get("time_of_day", conf["time_of_day"])))
    out = (args.out or trees.CACHE / "runs" / datetime.now().strftime("%Y%m%d-%H%M%S")).resolve()
    raw = out / "raw"
    raw.mkdir(parents=True, exist_ok=True)
    report: list[str] = []
    timing: list[tuple[str, float]] = []

    def mark(name: str, since: float) -> float:
        now = time.monotonic()
        timing.append((name, now - since))
        return now

    t = time.monotonic()
    project, client_desc = trees.client_project(args.client)
    t = mark("클라이언트 준비", t)
    tree, server_desc = trees.server_tree(args.server)
    python = run.server_python(tree, None)
    fixed_time = trees.supports_time_of_day(tree)
    t = mark("서버 준비", t)
    run.log(f"클라이언트 {client_desc}, 서버 {server_desc}")
    report += [f"client: {client_desc}", f"server: {server_desc}"]
    if not fixed_time:
        report.append("warn: 서버 local_up 에 --time-of-day 가 없어 낮밤을 고정하지 못했다(벽시계 낮밤)")
        run.log(report[-1])

    stack = Stack(tree, python, scenes.setup(casts), fixed_time)
    dir_name = f"karnas-landing-{uuid.uuid4().hex[:8]}"
    done: set[str] = set()
    failures: list[str] = []
    try:
        for cast in casts:
            name = cast.scene["name"]
            time_of_day = cast.scene.get("time_of_day", conf["time_of_day"])
            reason = ""
            for attempt in range(1, args.attempts + 1):
                # 낮밤은 서버 기동 때 고정하므로 장면의 낮밤이 다르면 새 DB 로 다시 띄운다
                if not stack.alive() or (fixed_time and stack.time_of_day != time_of_day):
                    stack.stop()
                    run.log(f"로컬 서버 기동({time_of_day}) {stack.start(time_of_day):.1f}초 (게임 {stack.game_port})")
                    t = mark(f"서버 기동({name} {attempt})", t)
                reason = run_scene(stack, cast, project, raw, dir_name, attempt)
                t = mark(f"장면 {name} 시도 {attempt}", t)
                if not reason:
                    done.add(name)
                    run.log(f"장면 {name} 완료")
                    break
                run.log(f"장면 {name} 시도 {attempt} 실패: {reason}")
                # 몬스터·전투 상태가 남으므로 다음 시도는 새 DB 로
                stack.stop(keep_logs=out / "logs" / f"{name}-{attempt}")
            if reason:
                failures.append(f"FAIL {name}: {reason}")
    finally:
        stack.stop()
        shutil.rmtree(run.user_dir(dir_name), ignore_errors=True)

    files, uncut = images.build(conf, chosen, raw, done)
    failures += uncut
    changed, before = images.write(site_img, files)
    images.contact_sheet(out / "compare.png", files, before, changed)
    mark("이미지", t)
    total = time.monotonic() - started
    report += [f"written: {len(files)}, changed: {len(changed)}", *[f"changed {name}" for name in changed], *failures,
               *[f"time {name} {sec:.1f}s" for name, sec in timing], f"time total {total:.1f}s",
               f"compare: {out / 'compare.png'}"]
    (out / "report.txt").write_text("\n".join(report) + "\n", encoding="utf-8")
    print("\n".join(report))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
