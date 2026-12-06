# 실행 화면 캡처

로컬 서버·게이트웨이·클라이언트를 띄워 화면을 찍을 때는 구동 스크립트(drive.py, cap.gd 등)를 새로 짜지 말고
`tools/capture/run.py` 를 쓴다. 한 명령이 서버(local_up `--serve`, 빈 포트·새 시험 DB)·게이트웨이·Godot 를 띄우고,
장면 파일대로 조작해 PNG 를 남긴 뒤 자기가 띄운 것만 정리한다. 장면 하나에 약 35~50초다.

```bash
python tools/capture/run.py --scenario tools/capture/scenarios/nell-ring.json --out <폴더>
python tools/capture/run.py --server origin/<서버 브랜치> --scenario <장면.json> --out <폴더>
```

- 장면은 `tools/capture/scenarios/` 의 예시를 복사해 고친다. 계정·아이템·시작 방은 `setup`, 조작은 `steps` 다.
  단계 종류와 형식은 `tools/capture/README.md`
- 필요한 단계가 없으면 `godot/tools/capture/capture_driver.gd` 에 더한다(일회용 사본을 만들지 않는다)
- 실패하면 `<out>/_fail-<n>.png` 와 로그 폴더를 먼저 본다. 같은 작업 공간에서 두 캡처를 동시에 돌리지 않는다
- 서버 없이 방 레이아웃만 찍을 때는 `godot/tools/room_capture`
