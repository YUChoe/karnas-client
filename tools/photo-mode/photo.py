#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""포토 모드 명령: 장면 기록과 명령으로 찍기(README.md).

    python tools/photo-mode/photo.py record              # 장면을 새로 기록(로컬 시험 서버를 한 번 띄운다)
    python tools/photo-mode/photo.py shoot itch website  # 묶음을 정해진 파일 이름과 크기로 찍는다
    python tools/photo-mode/photo.py shoot square church # 장면·배치를 사람 손 없이 찍는다. 이름이 없으면 모든 장면

포토 폴더는 `--dir`, 환경 변수 KARNAS_PHOTO_DIR, `~/karnas-dev/photo` 순으로 고른다.
"""

import argparse
import os
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))


def main() -> int:
    sys.stdout.reconfigure(errors="replace")
    parser = argparse.ArgumentParser(description="포토 모드: 장면 기록, 명령으로 찍기")
    parser.add_argument("--dir", type=Path, default=Path(os.environ.get("KARNAS_PHOTO_DIR") or
                                                        Path.home() / "karnas-dev/photo"), help="포토 폴더")
    commands = parser.add_subparsers(dest="command", required=True)

    rec = commands.add_parser("record", help="장면을 새로 기록한다")
    rec.add_argument("--only", nargs="*", default=[], help="이 장면만(tools/photo-mode/scenes.json 의 name)")
    rec.add_argument("--scenes", type=Path, default=HERE.parent / "landing-shots/scenes.json", help="landing-shots 장면 선언")
    rec.add_argument("--client", default=str(HERE.parents[1]), help="클라이언트 폴더 또는 커밋(기본 이 저장소)")
    rec.add_argument("--server", default="origin/mvp", help="서버 커밋 또는 작업 트리 폴더")
    rec.add_argument("--refs", type=Path, help="같은 실행에서 지금 방식으로 찍은 그림을 둘 폴더(대조용)")

    sho = commands.add_parser("shoot", help="장면이나 저장한 배치를 찍는다")
    sho.add_argument("names", nargs="*", help="묶음(itch, website), `장면`, `장면/배치`. 없으면 모든 장면")
    sho.add_argument("--out", type=Path, help="그림을 둘 폴더(기본 포토 폴더의 shots/auto)")
    sho.add_argument("--locales", default="ko,en")
    sho.add_argument("--project", action="store_true", help="게임 실행 파일 대신 이 저장소를 Godot 으로 돌린다(개발용)")

    args = parser.parse_args()
    folder = args.dir.expanduser().resolve()
    if args.command == "record":
        from record import record
        return record(folder, args.only, args.scenes, args.client, args.server, args.refs)
    from shoot import shoot
    return shoot(folder, args.names, (args.out or folder / "shots/auto").expanduser().resolve(), args.locales.split(","), args.project)


if __name__ == "__main__":
    sys.exit(main())
