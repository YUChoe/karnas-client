extends SceneTree

## 시작 타이틀(noizze games)을 지정한 시각에서 멈춰 PNG 로 저장한다. 창을 띄워야 하므로
## `--headless` 는 쓰지 않는다. 잡음 값이 시각으로 정해져 같은 시각이면 늘 같은 그림이다.
##
##   godot --path godot --script res://tools/title_capture/title_capture.gd -- <출력 폴더> <시각 목록>
##
## 시각 목록은 쉼표로 이은 초(`0.10,0.45,1.80`)이거나 `fps:<초당 장면 수>` 이다. 뒤쪽은 0 초부터
## 끝까지 일정한 간격으로 저장해 GIF 를 만드는 데 쓴다. 파일 이름은 t<밀리초 4자리>.png.
## 타이틀 밑에는 로그인 화면 자리에 어두운 판을 깐다. 실제 로그인 화면은 띄우지 않는다.

const UNDERLAY := Color("#1d1d2b")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		push_error("사용: -- <출력 폴더> <시각 목록|fps:N>")
		quit(2)
		return
	var times := _parse_times(args[1])
	if times.is_empty():
		push_error("시각 목록을 읽지 못했습니다: %s" % args[1])
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(args[0])
	_run(args[0], times)


func _parse_times(spec: String) -> PackedFloat32Array:
	var times := PackedFloat32Array()
	if spec.begins_with("fps:"):
		var fps := spec.substr(4).to_float()
		if fps <= 0.0:
			return times
		var count := int(TitleTimeline.TOTAL * fps) + 1
		for i: int in count:
			times.append(minf(i / fps, TitleTimeline.TOTAL))
		return times
	for part: String in spec.split(",", false):
		times.append(part.to_float())
	return times


func _run(out_dir: String, times: PackedFloat32Array) -> void:
	var underlay := ColorRect.new()
	underlay.color = UNDERLAY
	underlay.size = Vector2(1280, 720)
	root.add_child(underlay)
	var title := (load("res://scenes/title/title.tscn") as PackedScene).instantiate() as TitleScreen
	root.add_child(title)
	title.set_process(false)
	title.set_process_input(false)
	await process_frame

	for t: float in times:
		title.seek(t)
		# 크기 반영과 그리기가 끝나도록 두 프레임 기다린다
		await process_frame
		title.seek(t)
		await process_frame
		var path := "%s/t%04d.png" % [out_dir, roundi(t * 1000.0)]
		if root.get_texture().get_image().save_png(path) != OK:
			push_error("저장하지 못했습니다: %s" % path)
		print("저장: ", path)
	quit(0)
