#!/usr/bin/env python3
"""웹 산출물 파일 이름에 내용 해시를 붙인다(spec.client.client-distribution R6, tasks 2.2)

Godot 4.7.1 웹 로더는 `index.html` 의 `GODOT_CONFIG.executable` 하나로 나머지 이름을 만든다
(`<exe>.wasm`, `<exe>.pck`, `<exe>.audio.worklet.js`, `<exe>.audio.position.worklet.js`). 로더 자신은
`<script src="index.js">` 다. 그래서 아래만 바꾸면 된다(DEPLOYMENT.md 11장).

  1. 해시 대상 다섯 파일의 내용을 이름 순으로 이어 sha256 → 앞 12자(H)
  2. `index.<ext>` → `index.<H>.<ext>` 로 이름 변경
  3. `index.html` 의 `executable`, `fileSizes` 키, `<script src>` 를 새 이름으로
  4. `version.json` 에 `web_hash`, `web_files`(파일 → 크기) 추가
  5. 검증: `index.html` 이 가리키는 파일이 모두 있고 크기가 `fileSizes` 와 같다

`index.html` 과 `version.json` 은 이름을 바꾸지 않는다(nginx `no-cache`, 마지막에 올림). 아이콘(`index.png` 등)은
작고 바뀌어도 해가 없어 그대로 둔다. 이미 해시를 붙인 폴더에 다시 돌리면 실패한다.

    python scripts/web-hash.py build/web
    python scripts/web-hash.py --verify build/web     # 검증만
"""

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

BASE = "index"
# 로더가 executable 로 찾는 파일과 로더 자신. 확장자(점 뒤) 목록
HASHED = ["js", "wasm", "pck", "audio.worklet.js", "audio.position.worklet.js"]
CONFIG_RE = re.compile(r"const GODOT_CONFIG = (\{.*?\});\n")
SCRIPT_RE = re.compile(r'<script src="([^"]+)"></script>')
HASH_LEN = 12


class WebHashError(Exception):
    pass


def read_config(html: str) -> dict:
    match = CONFIG_RE.search(html)
    if match is None:
        raise WebHashError("index.html 에 GODOT_CONFIG 가 없습니다(Godot 웹 내보내기 형식이 바뀌었는지 보세요)")
    return json.loads(match.group(1))


def content_hash(folder: Path) -> str:
    digest = hashlib.sha256()
    for ext in HASHED:
        path = folder / f"{BASE}.{ext}"
        if not path.is_file():
            raise WebHashError(f"해시 대상이 없습니다: {path.name}(이미 해시를 붙였나요?)")
        digest.update(ext.encode() + b"\0" + path.read_bytes())
    return digest.hexdigest()[:HASH_LEN]


def referenced(folder: Path) -> tuple[str, dict[str, int]]:
    """index.html 이 가리키는 실행 이름과 파일 → 기대 크기(fileSizes 에 없으면 -1)"""
    html = (folder / "index.html").read_text(encoding="utf-8")
    config = read_config(html)
    exe = str(config.get("executable", ""))
    sizes = {str(k): int(v) for k, v in dict(config.get("fileSizes", {})).items()}
    files = {f"{exe}.{ext}": sizes.get(f"{exe}.{ext}", -1) for ext in HASHED if ext != "js"}
    scripts = SCRIPT_RE.findall(html)
    if len(scripts) != 1:
        raise WebHashError(f"index.html 의 <script src> 가 하나가 아닙니다: {scripts}")
    files[scripts[0]] = -1
    return exe, files


def verify(folder: Path) -> str:
    """참조가 모두 있고 크기가 맞으면 실행 이름. 아니면 WebHashError"""
    exe, files = referenced(folder)
    problems = []
    for name, size in files.items():
        path = folder / name
        if not path.is_file():
            problems.append(f"없음 {name}")
        elif size >= 0 and path.stat().st_size != size:
            problems.append(f"크기 다름 {name}: {path.stat().st_size} != {size}")
    if problems:
        raise WebHashError("; ".join(problems))
    return exe


def apply(folder: Path) -> str:
    index = folder / "index.html"
    html = index.read_text(encoding="utf-8")
    config = read_config(html)
    if config.get("executable") != BASE:
        raise WebHashError(f"executable 이 {config.get('executable')!r} 입니다. 이미 해시를 붙인 폴더인가요?")
    digest = content_hash(folder)
    exe = f"{BASE}.{digest}"
    for ext in HASHED:
        (folder / f"{BASE}.{ext}").rename(folder / f"{exe}.{ext}")
    config["executable"] = exe
    config["fileSizes"] = {name.replace(f"{BASE}.", f"{exe}.", 1): size
                           for name, size in dict(config.get("fileSizes", {})).items()}
    line = "const GODOT_CONFIG = " + json.dumps(config, separators=(",", ":")) + ";\n"
    html = CONFIG_RE.sub(lambda _m: line, html, count=1)
    html = html.replace(f'<script src="{BASE}.js"></script>', f'<script src="{exe}.js"></script>', 1)
    index.write_text(html, encoding="utf-8", newline="\n")
    verify(folder)

    version = folder / "version.json"
    if version.is_file():
        data = json.loads(version.read_text(encoding="utf-8"))
        data["web_hash"] = digest
        data["web_files"] = {f"{exe}.{ext}": (folder / f"{exe}.{ext}").stat().st_size for ext in HASHED}
        version.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    return digest


def main() -> int:
    parser = argparse.ArgumentParser(description="웹 산출물 해시 이름 붙이기")
    parser.add_argument("folder", type=Path)
    parser.add_argument("--verify", action="store_true", help="이름을 바꾸지 않고 참조만 검사한다")
    args = parser.parse_args()
    try:
        if args.verify:
            print(f"OK   참조 파일 모두 있음, 크기 일치 ({verify(args.folder)})")
        else:
            print(f"OK   웹 해시 {apply(args.folder)}")
    except (WebHashError, OSError, ValueError) as e:
        print(f"FAIL {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
