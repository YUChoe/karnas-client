extends SceneTree

## 아이소 방 확인 캡처. 서버 없이 `room_info` 를 `GameStateStore` 에 먹여 `RoomView` 를 그리고
## 그림 파일로 저장한다. 창을 띄워야 하므로 `--headless` 를 쓰지 않는다.
##
##   godot --path godot --script res://tools/room_capture/room_capture.gd -- <cases.json> <출력 폴더>
##
## cases.json: [{"name": "inn", "layout": {...}, "self_cell": [4, 1], "entities": [...],
##   "night": false}]. layout 은 `room_info.room.layout` 과 같다.

const PREFIX := "ca000000-0000-0000-0000-"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		push_error("사용법: -- <cases.json> <출력 폴더>")
		quit(2)
		return
	var cases: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not (cases is Array):
		push_error("cases.json 을 읽지 못했습니다: %s" % args[0])
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(args[1])
	_run(cases, args[1])


func _run(cases: Array, out_dir: String) -> void:
	var state := GameStateStore.new()
	var dispatcher := Dispatcher.new()
	dispatcher.state = state
	dispatcher.handle_frame(JSON.stringify({
		"type": "welcome", "protocol_version": 1, "channel": "game",
		"server_version": "capture", "features": ["room_cells"], "move_tick_ms": 300,
	}))
	var view := RoomView.new()
	view.size = Vector2(1280, 720)
	root.add_child(view)
	view.bind(state, null)
	await process_frame

	var index := 0
	for value: Variant in cases:
		var item := Protocol.as_dict(value)
		index += 1
		dispatcher.handle_frame(JSON.stringify({
			"type": "room_info",
			"room": {"id": "%s%012d" % [PREFIX, index], "x": 0, "y": 0, "room_type": "capture",
				"exits": [], "blocked_exits": [], "has_passage": false,
				"layout": item.get("layout")},
			"self_cell": item.get("self_cell", [4, 4]),
			"time_of_day": "night" if Protocol.as_bool(item.get("night")) else "day",
			"entities": item.get("entities", []),
		}))
		# 내 캐릭터를 그려 카메라가 그 자리를 가운데에 두게 한다
		dispatcher.handle_frame(JSON.stringify({"type": "player_state", "player": {
			"id": "%sffffffffffff" % PREFIX, "display_name": "나",
			"cell": item.get("self_cell", [4, 4])}}))
		view.show_room()
		for _i: int in range(3):
			await process_frame
		var image := root.get_texture().get_image()
		var path := "%s/%s.png" % [out_dir, Protocol.as_string(item.get("name"), "room")]
		if image.save_png(path) != OK:
			push_error("저장하지 못했습니다: %s" % path)
		print("저장: ", path)
		# 캡션을 붙일 수 있게 칸의 화면 좌표를 남긴다
		var cells: Dictionary = {}
		for cy: int in range(IsoGrid.SIZE):
			for cx: int in range(IsoGrid.SIZE):
				var pos := view.cell_position(Vector2i(cx, cy))
				cells["%d,%d" % [cx, cy]] = [pos.x, pos.y]
		var file := FileAccess.open(path.replace(".png", ".cells.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(cells))
	quit(0)
