# 외형 도형 측정 장면

`look_bench.gd` 는 실제 `RoomView`·`CombatStage` 에 외형이 있는 플레이어 N 명을 세우고 프레임 시간을 잰다.
`tools/*` 는 내보내기에서 빠지고 `boot.gd` 도 이 장면을 부르지 않으므로 평소 실행과 배포 빌드에는 영향이 없다.

## 편집기 실행 파일로

```bash
godot --path godot res://tools/look_bench/look_bench.tscn -- lookbench=room,20,10
godot --path godot res://tools/look_bench/look_bench.tscn -- lookbench=room,6,1,preset,still shot=C:/tmp/room6.png
```

인자 `lookbench=<room|combat>,<N>[,<초>][,preset][,still]`, `shot=<png>`, `out=<jsonl>`. 결과는 표준 출력
`LOOK_BENCH {json}`(fps, 프레임 평균·p50·p95 ms, 그리기 호출 수 등).

## 내보낸 빌드로(Windows·웹)

릴리스 빌드에서 잴 때만 `bench_build.py` 로 잠깐 고친다. 고친 것은 커밋하지 않는다.

```bash
python godot/tools/look_bench/bench_build.py godot apply    # boot.gd 에 측정 장면 갈림길, 내보내기에 이 폴더 포함
godot --headless --path godot --export-release "Windows Desktop" <폴더>/karnas.exe
godot --headless --path godot --export-release "Web" <폴더>/index.html
python godot/tools/look_bench/bench_build.py godot revert   # 되돌린다
<폴더>/karnas.exe -- lookbench=room,20,10 out=<결과.jsonl>  # 웹은 index.html?lookbench=room,20,10
```

웹은 로컬(127.0.0.1)에서 내보낸 폴더를 제공하고 브라우저로 연다. 운영 서버에는 붙지 않는다(측정 장면은 서버 없이
상태 저장소에 가짜 방을 넣는다). 창이 가려지면 브라우저가 프레임을 멈추므로 Edge·Chrome 은
`--disable-backgrounding-occluded-windows --disable-renderer-backgrounding` 로 띄운다. 화면 주사율 제한을 풀려면
`--disable-gpu-vsync --disable-frame-rate-limit` 를 더한다.
