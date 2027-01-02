#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""로컬 서버·게이트웨이·Godot 클라이언트를 띄워 장면 파일대로 조작하고 화면을 찍는다(item 97).

    python tools/capture/run.py --scenario tools/capture/scenarios/nell-ring.json --out <폴더>
    python tools/capture/run.py --server origin/feat/x --scenario <파일> --out <폴더>   # 서버 브랜치·커밋
    python tools/capture/run.py --server C:/path/to/server-worktree --scenario <파일> --out <폴더>

순서
 1. 서버: `--server` 가 폴더면 그대로, 아니면 서버 저장소를 fetch 해 그 커밋을 임시 git worktree 로 푼다
 2. 서버 저장소의 `python -m scripts.harness.local_up --serve` 로 빈 포트·새 시험 DB·KARNAS_ENV=test 게임 서버를
    띄운다. 장면의 `setup`(계정·아이템 등)은 `--pre-start server_prep.py` 로 서버 기동 전에 DB 에 넣는다
 3. 게이트웨이(karnas-gateway 의 dist)를 빈 포트로 띄운다
 4. 이 작업 공간의 Godot 클라이언트를 띄운다. 실행 동안만 `godot/override.cfg` 로 (a) 캡처 드라이버 autoload 와
    (b) 실행마다 새 user:// 폴더를 지정하고, 그 폴더의 client.cfg 에 게이트웨이 포트를 적는다(`--profile=custom`).
    저장소의 client.cfg·사용자 설정은 건드리지 않는다
 5. 끝나면 자기가 띄운 프로세스만 끄고 override.cfg·user:// 폴더·worktree·임시 폴더를 지운다

--scenario 에 장면을 여러 개 주면 서버·게이트웨이를 한 번 띄워 차례로 돌린다(plan_groups). 장면마다 클라이언트와
user:// 폴더는 새로 만들고 사진은 --out/<장면 이름>/ 에 둔다. 한 장면이 실패해도 나머지를 돌리고 종료 코드는 1 이다.

장면 파일 형식과 단계 종류는 같은 폴더의 README.md 에 있다.
"""

import argparse
import hashlib
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import uuid
from pathlib import Path

HERE = Path(__file__).resolve().parent
CLIENT = HERE.parents[1]
GODOT_PROJECT = CLIENT / "godot"
OVERRIDE = GODOT_PROJECT / "override.cfg"
DRIVER = "res://tools/capture/capture_driver.gd"
SERVER_REPO = Path(os.environ.get("KARNAS_SERVER_REPO", "C:/Users/USER/src/karnas-server"))
GATEWAY = Path(os.environ.get("KARNAS_GATEWAY", "C:/Users/USER/src/karnas-gateway"))
GODOT = os.environ.get(
    "GODOT_BIN", "C:/Users/USER/Documents/Godot_v4.7.1-stable_win64/Godot_v4.7.1-stable_win64_console.exe")
HOST = "127.0.0.1"
# 서버 venv 캐시. requirements 해시마다 하나를 만들어 다시 쓴다(다른 작업 공간의 .venv 를 빌리지 않는다)
VENV_CACHE = Path(os.environ.get("LOCALAPPDATA") or Path.home() / ".cache") / "karnas" / "capture-venv"
NEW_GROUP = subprocess.CREATE_NEW_PROCESS_GROUP if sys.platform == "win32" else 0


class CaptureError(RuntimeError):
    pass


def log(message: str) -> None:
    print(f"[capture] {message}", flush=True)


def free_port() -> int:
    with socket.socket() as sock:
        sock.bind((HOST, 0))
        return sock.getsockname()[1]


def port_open(port: int) -> bool:
    try:
        with socket.create_connection((HOST, port), 0.5):
            return True
    except OSError:
        return False


def kill_tree(proc: subprocess.Popen) -> None:
    """이 프로세스와 그 자식만 강제 종료한다"""
    if proc.poll() is not None:
        return
    if sys.platform == "win32":
        subprocess.run(["taskkill", "/T", "/F", "/PID", str(proc.pid)], capture_output=True, check=False)
    else:
        proc.kill()
    proc.wait()


def load_scenario(path: Path) -> dict:
    text = path.read_text(encoding="utf-8")
    if path.suffix in (".yaml", ".yml"):
        import yaml  # 선택 의존성. 없으면 JSON 을 쓴다
        return yaml.safe_load(text)
    return json.loads(text)


def git(*args: str) -> str:
    proc = subprocess.run(["git", "-C", str(SERVER_REPO), *args], capture_output=True, text=True,
                          encoding="utf-8", errors="replace", check=False)
    if proc.returncode != 0:
        raise CaptureError(f"git {' '.join(args)} 실패: {proc.stderr.strip()}")
    return proc.stdout.strip()


def resolve_server(spec: str, tmp: Path) -> tuple[Path, bool]:
    """(서버 작업 트리, 이 실행이 만든 worktree 인가)"""
    if Path(spec).is_dir():
        return Path(spec).resolve(), False
    try:
        git("fetch", "-q", "origin")
    except CaptureError as exc:
        log(f"fetch 실패, 로컬 참조로 계속한다: {exc}")
    commit = ""
    for candidate in (spec, f"origin/{spec}"):
        try:
            commit = git("rev-parse", "--verify", "-q", f"{candidate}^{{commit}}")
            break
        except CaptureError:
            continue
    if not commit:
        raise CaptureError(f"서버 커밋을 찾지 못했다: {spec}")
    tree = tmp / "server"
    git("worktree", "add", "--detach", "-q", str(tree), commit)
    log(f"서버 {spec} = {commit[:7]} 를 임시 worktree 로 풀었다")
    return tree, True


def venv_python(base: Path) -> Path:
    return base / ("Scripts/python.exe" if sys.platform == "win32" else "bin/python")


def server_python(tree: Path, override: str | None) -> str:
    """서버를 돌릴 python. `--python` > 작업 트리 자신의 .venv > requirements 해시별 캐시 venv"""
    if override:
        return override
    own = venv_python(tree / ".venv")
    if own.exists():
        return str(own)
    return str(cached_venv(tree))


def cached_venv(tree: Path) -> Path:
    """`VENV_CACHE/<해시>` 의 venv. 없으면 setup-worktree.sh 와 같은 방식(venv + pip install -r requirements.txt
    -r requirements-dev.txt)으로 만든다. 해시는 두 파일 내용과 venv 를 만드는 python 버전이다.

    다른 캡처와 동시에 만들 수 있으므로 `<해시>.build-<pid>` 에 만든 뒤 이름을 바꾼다. 먼저 끝난 쪽을 쓴다.
    """
    base = os.environ.get("PYTHON") or sys.executable
    reqs = [tree / name for name in ("requirements.txt", "requirements-dev.txt") if (tree / name).exists()]
    digest = hashlib.sha256((base + sys.version).encode())
    for req in reqs:
        digest.update(req.name.encode() + b"\0" + req.read_bytes())
    key = digest.hexdigest()[:16]
    target = VENV_CACHE / key
    if (target / ".ready").exists():
        log(f"서버 venv 캐시 {target}")
        return venv_python(target)

    started = time.monotonic()
    build = VENV_CACHE / f"{key}.build-{os.getpid()}"
    log(f"서버 venv 캐시가 없어 만든다: {target}")
    try:
        VENV_CACHE.mkdir(parents=True, exist_ok=True)
        steps = [[base, "-m", "venv", str(build)],
                 [str(venv_python(build)), "-m", "pip", "install", "--disable-pip-version-check", "-q",
                  *[arg for req in reqs for arg in ("-r", str(req))]]]
        for command in steps:
            proc = subprocess.run(command, cwd=tree, capture_output=True, text=True, encoding="utf-8",
                                  errors="replace", check=False)
            if proc.returncode != 0:
                raise CaptureError(f"{' '.join(command[:4])} 실패:\n{(proc.stdout + proc.stderr)[-2000:]}")
        (build / ".ready").write_text(key, encoding="utf-8")
        try:
            build.rename(target)
        except OSError:
            if not (target / ".ready").exists():
                raise CaptureError(f"서버 venv 캐시 {target} 를 만들지 못했다") from None
    finally:
        shutil.rmtree(build, ignore_errors=True)
    log(f"서버 venv 캐시 준비 {time.monotonic() - started:.1f}초")
    return venv_python(target)


def start_server(tree: Path, python: str, tmp: Path, setup: dict, web: bool, keep: bool,
                 extra: tuple[str, ...] = ()) -> tuple:
    """local_up --serve 를 띄운다. extra 는 local_up 에 더 넘길 인자(예: `--time-of-day day`)"""
    (tmp / "setup.json").write_text(json.dumps(setup, ensure_ascii=False), encoding="utf-8")
    ready = tmp / "ready.json"
    ready.unlink(missing_ok=True)
    command = [python, "-m", "scripts.harness.local_up", "--serve", "--ready-file", str(ready),
               "--pre-start", str(HERE / "server_prep.py"), *extra]
    if web:
        command.append("--web")
    if keep:
        command.append("--keep")
    env = dict(os.environ, PYTHONPATH=".", PYTHONIOENCODING="utf-8", PYTHONUTF8="1",
               CAPTURE_SETUP=str(tmp / "setup.json"))
    out = open(tmp / "local_up.log", "wb")  # noqa: SIM115 - 프로세스 수명 동안 열어 둔다
    proc = subprocess.Popen(command, cwd=tree, env=env, stdin=subprocess.PIPE, stdout=out,
                            stderr=subprocess.STDOUT, creationflags=NEW_GROUP)
    deadline = time.monotonic() + 180
    while not ready.exists():
        if proc.poll() is not None or time.monotonic() > deadline:
            out.flush()
            tail = (tmp / "local_up.log").read_text(encoding="utf-8", errors="replace")[-3000:]
            raise CaptureError(f"local_up --serve 가 준비되지 않았다(서버 커밋에 --serve 가 없으면 usage 오류가 난다):\n{tail}")
        time.sleep(0.2)
    time.sleep(0.1)
    return proc, json.loads(ready.read_text(encoding="utf-8"))


def stop_server(proc: subprocess.Popen) -> None:
    if proc.stdin is not None and not proc.stdin.closed:
        proc.stdin.close()
    try:
        proc.wait(timeout=40)
    except subprocess.TimeoutExpired:
        log("local_up 이 40초 안에 끝나지 않아 그 프로세스 트리만 강제 종료한다")
        kill_tree(proc)


def start_gateway(tmp: Path, game_port: int) -> tuple[subprocess.Popen, int]:
    ws_port, admin_port = free_port(), free_port()
    env = dict(os.environ, WS_PORT=str(ws_port), TELNET_HOST=HOST, TELNET_PORT=str(game_port),
               ADMIN_PORT=str(admin_port))
    proc = subprocess.Popen(["node", "dist/server/server/start.js"], cwd=GATEWAY, env=env,
                            stdout=open(tmp / "gateway.log", "wb"), stderr=subprocess.STDOUT)
    deadline = time.monotonic() + 30
    while not port_open(ws_port):
        if proc.poll() is not None or time.monotonic() > deadline:
            raise CaptureError("게이트웨이가 뜨지 않았다: " + (tmp / "gateway.log").read_text(errors="replace"))
        time.sleep(0.2)
    return proc, ws_port


def user_dir(name: str) -> Path:
    if sys.platform == "win32":
        return Path(os.environ["APPDATA"]) / name
    return Path.home() / ".local/share" / name


def override_of(exe: Path | None, project: Path | None = None) -> Path:
    """설정 덮어쓰기 파일 자리. 내보낸 실행 파일이면 그 옆(Godot 가 실행 파일 폴더의 override.cfg 를 읽는다)"""
    if exe is not None:
        return exe.parent / "override.cfg"
    return project / "override.cfg" if project is not None else OVERRIDE


def prepare_client(ws_port: int, dir_name: str, exe: Path | None = None,
                   project: Path | None = None, movie: bool = False) -> None:
    """project 는 다른 Godot 프로젝트 폴더(다른 커밋을 풀어 둔 캐시 등). 그때도 드라이버는 이 저장소 파일이다"""
    override = override_of(exe, project)
    if override.exists():
        raise CaptureError(f"{override} 가 이미 있다(다른 캡처가 도는 중이거나 남은 파일). 확인 뒤 지운다")
    # 내보낸 빌드는 tools/ 를 빼므로 드라이버를 저장소 파일 경로로 붙인다
    outside = exe is not None or (project is not None and project.resolve() != GODOT_PROJECT)
    driver = (GODOT_PROJECT / "tools/capture/capture_driver.gd").as_posix() if outside else DRIVER
    override.write_text(
        "[application]\n\nconfig/use_custom_user_dir=true\n"
        f'config/custom_user_dir_name="{dir_name}"\n\n'
        f'[autoload]\n\nCaptureDriver="*{driver}"\n'
        # 녹화(--movie): MJPEG 화질. 소리 48000Hz 는 30fps 로 나누어떨어진다
        + ('\n[editor]\n\nmovie_writer/video_quality=0.95\nmovie_writer/mix_rate=48000\n' if movie else ''),
        encoding="utf-8")
    folder = user_dir(dir_name)
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "client.cfg").write_text(
        f'[network]\n\nflavour="dev"\nprofile="custom"\nhost="{HOST}"\nport={ws_port}\nsecure=false\n\n'
        '[auth]\n\nauto_login=false\n', encoding="utf-8")


def ensure_import() -> None:
    """전역 클래스 캐시가 없거나 그보다 새 스크립트·리소스가 있으면 `--import` 를 먼저 돌린다.

    게임 실행은 캐시를 다시 만들지 않으므로, 병합으로 새 `class_name` 이 생기면 파스 오류로 첫 화면이 뜨지 않는다.
    """
    cache = GODOT_PROJECT / ".godot/global_script_class_cache.cfg"
    if cache.exists():
        built = cache.stat().st_mtime
        stale = any(path.stat().st_mtime > built for pattern in ("*.gd", "*.tscn", "*.tres")
                    for path in GODOT_PROJECT.rglob(pattern)
                    if not path.relative_to(GODOT_PROJECT).parts[0] in (".godot", "addons"))
        if not stale:
            return
    log("Godot 임포트 캐시가 없거나 오래돼 --import 를 먼저 돌린다")
    subprocess.run([GODOT, "--headless", "--path", str(GODOT_PROJECT), "--import"], capture_output=True,
                   timeout=300, check=False)


def run_client(tmp: Path, scenario: dict, out: Path, timeout: float, exe: Path | None = None,
               project: Path | None = None, movie: Path | None = None, fps: int = 30) -> tuple[int, list[str]]:
    (tmp / "scenario.json").write_text(json.dumps(scenario, ensure_ascii=False), encoding="utf-8")
    env = dict(os.environ, KARNAS_CAPTURE_SCENARIO=str(tmp / "scenario.json"), KARNAS_CAPTURE_OUT=out.as_posix())
    command = [str(exe)] if exe is not None else [GODOT, "--path", str(project or GODOT_PROJECT)]
    if scenario.get("window"):
        command += ["--resolution", "%dx%d" % tuple(scenario["window"])]
    if movie is not None:
        # 프레임 단위 녹화. 드라이버가 프레임마다 실제 시계를 기다려 서버와 속도를 맞춘다(capture_movie.gd)
        movie.parent.mkdir(parents=True, exist_ok=True)
        command += ["--write-movie", str(movie), "--fixed-fps", str(fps)]
        env["KARNAS_CAPTURE_FPS"] = str(fps)
        env.setdefault("KARNAS_CAPTURE_REALTIME", "1")  # 0 이면 기다리지 않는다(속도 비교용)
    command += ["--", "--profile=custom", f"--language={scenario.get('locale', 'ko')}"]
    with open(tmp / "client.log", "wb") as client_log:
        proc = subprocess.Popen(command, env=env, stdout=client_log, stderr=subprocess.STDOUT)
        try:
            code = proc.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            kill_tree(proc)
            code = -1
    text = (tmp / "client.log").read_text(encoding="utf-8", errors="replace")
    return code, [line[4:] for line in text.splitlines() if line.startswith("CAP ")]


def plan_groups(scenarios: list[tuple[Path, dict]]) -> list[list[tuple[Path, dict]]]:
    """서버 하나를 함께 쓸 장면 묶음. 낮밤 고정·웹이 같으면 한 서버에 올린다.

    `"fresh_server": true` 인 장면, `setup` 에 몬스터를 고정·추가하는 장면(`monsters`, `spawn`), 방 레이아웃을 바꾸는 장면
    (`layouts`)·사물을 놓는 장면(`objects`), 대화 입력칸에 이름을
    넣는 장면(`input`. 서버는 표시 이름이 겹치면 거절하고 다른 장면의 계정이 이미 그 이름을 쓴다)은 앞 장면이 바꾼
    세계에 기대거나 뒤 장면의 세계를 바꾸므로 혼자 새 서버를 쓴다. 한 묶음 안에서 계정 이름이 겹치면 실패한다.
    """
    groups: list[list[tuple[Path, dict]]] = []
    shared: dict[tuple, list[tuple[Path, dict]]] = {}
    for path, scenario in scenarios:
        setup = scenario.get("setup", {})
        named = any("input" in step for step in scenario.get("steps", []))
        if scenario.get("fresh_server") or setup.get("monsters") or setup.get("spawn") or setup.get("layouts") or setup.get("objects") or named:
            groups.append([(path, scenario)])
            continue
        key = (scenario.get("time_of_day"), bool(scenario.get("web")), scenario.get("radius"), scenario.get("privacy"))
        if key not in shared:
            shared[key] = []
            groups.append(shared[key])
        shared[key].append((path, scenario))
    for group in groups:
        seen: dict[str, str] = {}
        for path, scenario in group:
            setup = scenario.get("setup", {})
            names = [acc.get("username", "") for acc in setup.get("accounts", [])]
            names += [cp.get("account", "") for cp in setup.get("checkpoints", [])]
            for name in names:
                if name in seen:
                    raise CaptureError(f"계정 {name} 이 {seen[name]} 와 {path.name} 에 겹친다. 한쪽에 fresh_server 를 둔다")
                seen[name] = path.name
    return groups


def merged_setup(group: list[tuple[Path, dict]]) -> dict:
    setup: dict[str, list] = {}
    for _, scenario in group:
        for key, value in scenario.get("setup", {}).items():
            setup.setdefault(key, []).extend(value)
    return setup


def run_one(tmp: Path, path: Path, scenario: dict, out: Path, ws_port: int, args: argparse.Namespace) -> bool:
    """켜 둔 서버·게이트웨이에 클라이언트 하나를 붙여 장면 하나를 돌린다. user:// 폴더는 장면마다 새로 만든다"""
    exe = args.exe.resolve() if args.exe else None
    dir_name = f"karnas-capture-{uuid.uuid4().hex[:8]}"
    work = tmp / path.stem
    work.mkdir(exist_ok=True)
    out.mkdir(parents=True, exist_ok=True)
    try:
        movie = None
        if args.movie is not None:
            movie = args.movie.resolve() if len(args.scenario) == 1 else args.movie.resolve().with_stem(f"{args.movie.stem}-{path.stem}")
        prepare_client(ws_port, dir_name, exe, movie=movie is not None)
        started = time.monotonic()
        timeout = args.timeout or float(scenario.get("timeout", 300)) + 60
        exit_code, lines = run_client(work, scenario, out, timeout, exe, movie=movie, fps=args.fps)
        for line in lines:
            print(f"  {line}")
        shots = [line.split(" ")[2] for line in lines if " saved " in line]
        log(f"{path.name}: 클라이언트 종료 코드 {exit_code}, {time.monotonic() - started:.1f}초, 캡처 {len(shots)}장")
        return exit_code == 0
    except Exception as exc:  # noqa: BLE001 - 한 장면이 무엇으로 실패하든 다음 장면을 돌린다
        log(f"{path.name}: 실패: {exc!r}")
        return False
    finally:
        override_of(exe).unlink(missing_ok=True)
        shutil.rmtree(user_dir(dir_name), ignore_errors=True)


def run_group(tree: Path, group: list[tuple[Path, dict]], tmp: Path, out_of: dict[Path, Path],
              args: argparse.Namespace, results: dict[Path, bool]) -> None:
    """서버·게이트웨이를 한 번 띄워 묶음의 장면을 차례로 돌린다. 한 장면이 실패해도 나머지를 돌린다"""
    first = group[0][1]
    started = time.monotonic()
    server = gateway = None
    try:
        extra = ("--time-of-day", first["time_of_day"]) if first.get("time_of_day") else ()
        if first.get("radius"):
            extra += ("--radius", first["radius"])  # 방 안 거리 규칙. cell 이면 규칙을 켠 서버
        if first.get("privacy"):
            extra += ("--privacy", first["privacy"])  # on 이면 가입과 로그인에서 동의를 묻는 서버
        server, ready = start_server(tree, server_python(tree, args.python), tmp, merged_setup(group),
                                     args.web or bool(first.get("web")), args.keep, extra)
        log(f"서버 준비 {time.monotonic() - started:.1f}초 (게임 {ready['game_port']}, 장면 {len(group)}개)")
        gateway, ws_port = start_gateway(tmp, ready["game_port"])
        log(f"게이트웨이 {ws_port}")
        if args.exe is None:
            ensure_import()
        for path, scenario in group:
            results[path] = run_one(tmp, path, scenario, out_of[path], ws_port, args)
    except Exception as exc:  # noqa: BLE001 - 이 묶음만 실패로 두고 다음 묶음을 돌린다
        log(f"실패: {exc}")
    finally:
        if gateway is not None:
            gateway.terminate()
            try:
                gateway.wait(10)
            except subprocess.TimeoutExpired:
                kill_tree(gateway)
        if server is not None:
            stop_server(server)


def main() -> int:
    parser = argparse.ArgumentParser(description="로컬 서버·게이트웨이·클라이언트를 띄워 장면대로 화면을 찍는다")
    parser.add_argument("--scenario", required=True, type=Path, nargs="+",
                        help="장면 파일(JSON, PyYAML 이 있으면 YAML). 여러 개면 서버를 함께 쓰고 --out/<장면 이름>/ 에 찍는다")
    parser.add_argument("--out", required=True, type=Path, help="캡처 PNG 를 둘 폴더")
    parser.add_argument("--server", default="origin/mvp", help="서버 작업 트리 폴더 또는 커밋·브랜치(기본 origin/mvp)")
    parser.add_argument("--python", help="서버 venv python(기본: 작업 트리의 .venv, 없으면 requirements 해시별 캐시 venv)")
    parser.add_argument("--web", action="store_true", help="웹 서비스도 띄운다")
    parser.add_argument("--keep", action="store_true", help="임시 폴더(로그, 시험 DB)를 지우지 않는다")
    parser.add_argument("--timeout", type=float, default=0, help="클라이언트 제한 시간(초, 기본 장면 timeout+60)")
    parser.add_argument("--exe", type=Path, help="편집기 대신 내보낸 Windows 실행 파일(릴리스 빌드 확인). override.cfg 를 그 옆에 둔다")
    parser.add_argument("--movie", type=Path, help="영상으로도 남긴다(.avi 는 MJPEG+PCM, .ogv 는 Theora+Vorbis, .png 는 그림 묶음+WAV). 장면이 여럿이면 <이름>-<장면>.avi")
    parser.add_argument("--fps", type=int, default=30, help="--movie 의 초당 프레임(기본 30)")
    args = parser.parse_args()
    # 표준 출력을 파일로 돌리면 콘솔 코드 페이지가 되어 이벤트 문장의 그림 문자에서 print 가 죽는다
    sys.stdout.reconfigure(errors="replace")

    started = time.monotonic()
    out = args.out.resolve()
    scenarios = [(path, load_scenario(path)) for path in args.scenario]
    if len({path.stem for path, _ in scenarios}) != len(scenarios):
        log("실패: 장면 파일 이름이 겹친다(출력 폴더가 장면 이름이다)")
        return 1
    out_of = {path: out if len(scenarios) == 1 else out / path.stem for path, _ in scenarios}
    try:
        groups = plan_groups(scenarios)
    except CaptureError as exc:
        log(f"실패: {exc}")
        return 1
    out.mkdir(parents=True, exist_ok=True)
    tmp = Path(tempfile.mkdtemp(prefix="karnas-capture-"))
    tree: Path | None = None
    made_tree = False
    results: dict[Path, bool] = {}
    try:
        tree, made_tree = resolve_server(args.server, tmp)
        for index, group in enumerate(groups):
            group_tmp = tmp / f"group-{index}"
            group_tmp.mkdir()
            run_group(tree, group, group_tmp, out_of, args, results)
    except CaptureError as exc:
        log(f"실패: {exc}")
    finally:
        if made_tree and tree is not None:
            try:
                git("worktree", "remove", "--force", str(tree))
            except CaptureError as exc:
                log(str(exc))
        failed = [path.name for path, _ in scenarios if not results.get(path)]
        if len(scenarios) > 1:
            log(f"장면 {len(scenarios)}개, 서버 {len(groups)}번, 실패 {len(failed)}개 {' '.join(failed)}")
        if args.keep or failed:
            log(f"로그를 남겼다: {tmp} (group-*/local_up.log, gateway.log, <장면>/client.log)")
        else:
            shutil.rmtree(tmp, ignore_errors=True)
        log(f"전체 {time.monotonic() - started:.1f}초")
    return 0 if not failed else 1


if __name__ == "__main__":
    sys.exit(main())
