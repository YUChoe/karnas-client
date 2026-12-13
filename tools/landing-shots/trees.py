# -*- coding: utf-8 -*-
"""랜딩 스크린샷 도구의 클라이언트·서버 작업 트리 캐시.

- 클라이언트: 커밋마다 `godot/` 를 `git archive` 로 풀고 `--import` 를 한 번 돌린 폴더를 둔다.
  같은 커밋이면 다시 풀거나 임포트하지 않는다. 폴더를 주면 그 폴더의 `godot/` 를 그대로 쓴다
- 서버: 커밋마다 서버 저장소의 git worktree(detached)를 하나 두고 다시 쓴다. 폴더를 주면 그대로 쓴다

캐시 자리는 `%LOCALAPPDATA%/karnas/landing-shots/{client,server}/<커밋 12자>` 이고 종류마다 최근 `KEEP` 개만 남긴다.
"""

import io
import shutil
import subprocess
import tarfile
import time
from pathlib import Path

import run  # tools/capture/run.py

CACHE = run.VENV_CACHE.parent / "landing-shots"
KEEP = 3


class TreeError(RuntimeError):
    pass


def _git(repo: Path, *args: str, binary: bool = False) -> str | bytes:
    proc = subprocess.run(["git", "-C", str(repo), *args], capture_output=True, check=False)
    if proc.returncode != 0:
        raise TreeError(f"git {' '.join(args)} 실패: {proc.stderr.decode('utf-8', 'replace').strip()}")
    return proc.stdout if binary else proc.stdout.decode("utf-8", "replace").strip()


def resolve_commit(repo: Path, spec: str) -> str:
    """브랜치·커밋 이름을 커밋으로. origin 을 먼저 fetch 한다(실패하면 로컬 참조로)"""
    try:
        _git(repo, "fetch", "-q", "origin")
    except TreeError as exc:
        run.log(f"fetch 실패, 로컬 참조로 계속한다: {exc}")
    for candidate in (spec, f"origin/{spec}"):
        try:
            return str(_git(repo, "rev-parse", "--verify", "-q", f"{candidate}^{{commit}}"))
        except TreeError:
            continue
    raise TreeError(f"{repo} 에서 커밋을 찾지 못했다: {spec}")


def _prune(kind: str, keep: Path, drop) -> None:
    """종류별 캐시를 최근 KEEP 개만 남긴다(지금 쓰는 것은 늘 남긴다)"""
    folders = sorted((p for p in (CACHE / kind).iterdir() if p.is_dir() and p != keep),
                     key=lambda p: p.stat().st_mtime, reverse=True)
    for old in folders[KEEP - 1:]:
        drop(old)


def client_project(spec: str) -> tuple[Path, str]:
    """(Godot 프로젝트 폴더, 설명). spec 이 폴더면 그 `godot/`, 아니면 커밋 캐시"""
    if Path(spec).is_dir():
        project = Path(spec).resolve() / "godot"
        if not (project / "project.godot").exists():
            raise TreeError(f"{spec} 에 godot/project.godot 이 없다")
        if project == run.GODOT_PROJECT:
            run.ensure_import()
        elif not (project / ".godot").exists():
            _import(project)
        return project, f"폴더 {project.parent}"
    commit = resolve_commit(run.CLIENT, spec)
    folder = CACHE / "client" / commit[:12]
    project = folder / "godot"
    if (folder / ".ready").exists():
        folder.touch()
        return project, f"{spec} = {commit[:7]} (캐시)"
    started = time.monotonic()
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    data = _git(run.CLIENT, "archive", "--format=tar", commit, "godot", binary=True)
    with tarfile.open(fileobj=io.BytesIO(data)) as tar:  # type: ignore[arg-type]
        tar.extractall(folder, filter="data")
    _import(project)
    (folder / ".ready").write_text(commit, encoding="utf-8")
    run.log(f"클라이언트 {commit[:7]} 를 풀고 임포트했다 {time.monotonic() - started:.1f}초")
    _prune("client", folder, lambda p: shutil.rmtree(p, ignore_errors=True))
    return project, f"{spec} = {commit[:7]} (새로 빌드)"


def _import(project: Path) -> None:
    proc = subprocess.run([run.GODOT, "--headless", "--path", str(project), "--import"], capture_output=True,
                          timeout=600, check=False)
    if not (project / ".godot/global_script_class_cache.cfg").exists():
        tail = proc.stdout.decode("utf-8", "replace")[-1500:]
        raise TreeError(f"Godot 임포트 실패({project}):\n{tail}")


def server_tree(spec: str) -> tuple[Path, str]:
    """(서버 작업 트리, 설명). spec 이 폴더면 그대로, 아니면 커밋별 worktree 캐시"""
    if Path(spec).is_dir():
        return Path(spec).resolve(), f"폴더 {Path(spec).resolve()}"
    commit = resolve_commit(run.SERVER_REPO, spec)
    tree = CACHE / "server" / commit[:12]
    if (tree / "scripts/harness/local_up.py").exists():
        tree.touch()
        return tree, f"{spec} = {commit[:7]} (캐시)"
    tree.parent.mkdir(parents=True, exist_ok=True)
    shutil.rmtree(tree, ignore_errors=True)
    _git(run.SERVER_REPO, "worktree", "prune")
    _git(run.SERVER_REPO, "worktree", "add", "--detach", "-q", str(tree), commit)

    def drop(old: Path) -> None:
        try:
            _git(run.SERVER_REPO, "worktree", "remove", "--force", str(old))
        except TreeError:
            shutil.rmtree(old, ignore_errors=True)

    _prune("server", tree, drop)
    return tree, f"{spec} = {commit[:7]} (새 worktree)"


def supports_time_of_day(tree: Path) -> bool:
    """서버의 local_up 이 `--time-of-day` 를 받는가(낮밤 고정)"""
    return "--time-of-day" in (tree / "scripts/harness/local_up.py").read_text(encoding="utf-8")
