extends TestCase

## 미니맵 해석과 배치 검증. 중심 고정, 가장자리, 두 메시지 형식, 시설 표식.

var _translator: TranslatorService = null


func before_each() -> void:
	_translator = TranslatorService.new()
	_translator.load_translations()


## 지금 형식: 유클리드 거리 2 이내 13칸, 좌표와 지형만.
func _circle_rooms(cx: int, cy: int) -> Array:
	var rooms: Array = []
	for dy: int in range(-2, 3):
		for dx: int in range(-2, 3):
			if dx * dx + dy * dy <= 4:
				rooms.append({"x": cx + dx, "y": cy + dy, "room_type": "unknown"})
	return rooms


func _room(x: Variant, y: Variant, extra: Dictionary = {}) -> Dictionary:
	var room := {"x": x, "y": y, "room_type": "forest", "exits": [],
		"blocked_exits": [], "has_passage": false}
	room.merge(extra, true)
	return room


func test_지금_형식은_원_밖_모서리를_모름으로_본다() -> void:
	var nearby := NearbyMap.parse(_circle_rooms(0, 0), _room(0, 0))
	assert_false(nearby.square)
	assert_eq(nearby.cells.size(), 13)
	# 원 밖 모서리: 방이 있는지 모른다. 방 없음으로 그리면 길이 없어 보인다(D1)
	assert_eq(nearby.state_at(Vector2i(2, 2)), NearbyMap.CellState.UNSEEN)
	assert_eq(nearby.state_at(Vector2i(-2, 1)), NearbyMap.CellState.UNSEEN)
	assert_eq(nearby.state_at(Vector2i(1, 1)), NearbyMap.CellState.ROOM)


func test_지금_형식에서_원_안에_빠진_칸은_방_없음이다() -> void:
	var rooms := _circle_rooms(0, 0).filter(func(r: Dictionary) -> bool:
		return not (r["x"] == 0 and r["y"] == 2))
	var nearby := NearbyMap.parse(rooms, _room(0, 0))
	assert_eq(nearby.state_at(Vector2i(0, 2)), NearbyMap.CellState.EMPTY)


func test_칸에_exits_가_있으면_정사각_형식이다() -> void:
	var rooms: Array = [
		{"x": 0, "y": 0, "room_type": "road", "exits": ["north"]},
		{"x": 2, "y": 2, "room_type": "forest", "exits": []},
	]
	var nearby := NearbyMap.parse(rooms, _room(0, 0))
	assert_true(nearby.square)
	assert_eq(nearby.state_at(Vector2i(2, 2)), NearbyMap.CellState.ROOM)
	# 정사각 범위 안에서 빠진 칸은 방이 없다
	assert_eq(nearby.state_at(Vector2i(-2, -2)), NearbyMap.CellState.EMPTY)
	assert_eq(nearby.state_at(Vector2i(3, 0)), NearbyMap.CellState.UNSEEN)


func test_격자는_늘_5x5_이고_현재_위치가_가운데다() -> void:
	# 지도 끝: 서쪽과 남쪽에 방이 없다. 예전에는 열·행이 줄고 중심이 어긋났다(D2)
	var rooms: Array = []
	for dy: int in range(0, 3):
		for dx: int in range(0, 3):
			rooms.append({"x": 15 + dx, "y": -14 + dy, "room_type": "coast",
				"exits": []})
	var nearby := NearbyMap.parse(rooms, _room(15, -14))
	var view := Minimap.compose(nearby, MapMemory.new())
	var cells: Dictionary = view["cells"]
	var empty: Dictionary = view["empty"]
	assert_eq(cells.size(), 9)
	assert_eq(empty.size(), 16)
	assert_eq(cells.size() + empty.size(), 25)

	var canvas := MapCanvas.new()
	canvas.window_radius = NearbyMap.RADIUS
	canvas.cell_size = 24.0
	canvas.size = Vector2(120, 120)
	canvas.set_data(cells, nearby.center, true, empty)
	assert_eq(canvas.rect_of(Vector2i(15, -14)).get_center(), Vector2(60, 60))
	# 북쪽(y+1)이 위다
	assert_eq(canvas.rect_of(Vector2i(15, -13)).get_center(), Vector2(60, 36))
	assert_eq(canvas.cell_at(Vector2(108, 12)), Vector2i(17, -12))
	canvas.free()


func test_미니맵_격자는_이동해도_중심을_벗어나지_않는다() -> void:
	var canvas := MapCanvas.new()
	canvas.window_radius = NearbyMap.RADIUS
	canvas.size = Vector2(120, 120)
	canvas.zoom_by(1.0)
	for at: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(-29, 13)]:
		var nearby := NearbyMap.parse(_circle_rooms(at.x, at.y), _room(at.x, at.y))
		var view := Minimap.compose(nearby, MapMemory.new())
		canvas.set_data(view["cells"], nearby.center, true, view["empty"])
		assert_eq(canvas.rect_of(at).get_center(), Vector2(60, 60), str(at))
	canvas.free()


func test_좌표가_없는_방은_위치를_그리지_않는다() -> void:
	var room := _room(null, null)
	var nearby := NearbyMap.parse([{"room_type": "forest"}], room)
	assert_false(nearby.has_position)
	assert_eq(nearby.cells.size(), 0, "좌표 없는 칸을 (0,0) 으로 넣지 않는다")
	var view := Minimap.compose(nearby, MapMemory.new())
	var cells: Dictionary = view["cells"]
	assert_eq(cells.size(), 0)
	assert_eq(Minimap.position_text(nearby, _translator), "No coordinates here")


func test_현재_방의_막힌_길과_통로는_지금_형식에서도_싣는다() -> void:
	var room := _room(0, 0, {"exits": ["north"], "blocked_exits": ["west"],
		"has_passage": true})
	var nearby := NearbyMap.parse(_circle_rooms(0, 0), room)
	var cell: Dictionary = nearby.cells[Vector2i(0, 0)]
	assert_eq(cell["blocked_exits"], ["west"])
	assert_eq(cell["exits"], ["north"])
	assert_true(cell["has_passage"])
	assert_eq(cell["terrain"], "forest")


func test_모르는_지형과_빈_지형은_unknown_으로_떨어진다() -> void:
	var nearby := NearbyMap.parse([
		{"x": 1, "y": 0, "room_type": "swamp"},
		{"x": 0, "y": 1},
		{"x": 0, "y": -1, "room_type": 3},
	], _room(0, 0))
	for at: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var cell: Dictionary = nearby.cells[at]
		assert_eq(cell["terrain"], Terrain.UNKNOWN, str(at))


func test_지형을_모르면_위치_줄은_좌표만_보인다() -> void:
	var unknown := NearbyMap.parse([], {"x": 3, "y": -2, "room_type": "unknown"})
	assert_eq(Minimap.position_text(unknown, _translator), "(3, -2)")
	var forest := NearbyMap.parse([], {"x": 3, "y": -2, "room_type": "forest"})
	assert_eq(Minimap.position_text(forest, _translator), "Forest (3, -2)")
	_translator.set_locale("ko")
	assert_eq(Minimap.position_text(forest, _translator), "숲 (3, -2)")


func test_시설은_계약_순서로_싣고_모르는_값은_버린다() -> void:
	var rooms: Array = [
		{"x": 1, "y": 0, "room_type": "building", "exits": [],
			"facilities": ["shop", "respawn", "shop", "", "well", 7]},
		{"x": 0, "y": 1, "room_type": "building", "exits": [],
			"facilities": ["sanctuary"]},
	]
	var nearby := NearbyMap.parse(rooms, _room(0, 0), 2)
	var shop: Dictionary = nearby.cells[Vector2i(1, 0)]
	# 중복·빈 값·모르는 값을 버리고 부활 지점이 앞에 온다
	assert_eq(shop["facilities"], ["respawn", "shop"])
	var church: Dictionary = nearby.cells[Vector2i(0, 1)]
	assert_eq(church["facilities"], ["sanctuary"])


func test_현재_방_페이로드에_시설이_없으면_목록_값을_쓴다() -> void:
	var rooms: Array = [{"x": 0, "y": 0, "room_type": "building", "exits": [],
		"facilities": ["sanctuary"]}]
	var nearby := NearbyMap.parse(rooms, _room(0, 0))
	var cell: Dictionary = nearby.cells[Vector2i(0, 0)]
	assert_eq(cell["facilities"], ["sanctuary"])


func test_nearby_radius_가_있으면_그_정사각_창_안의_빈칸은_방_없음이다() -> void:
	var rooms: Array = [{"x": 0, "y": 0, "room_type": "road"}]
	var nearby := NearbyMap.parse(rooms, _room(0, 0), 2)
	assert_true(nearby.square, "exits 키가 없어도 nearby_radius 로 판정")
	assert_eq(nearby.state_at(Vector2i(2, 2)), NearbyMap.CellState.EMPTY)
	assert_eq(nearby.state_at(Vector2i(3, 3)), NearbyMap.CellState.UNSEEN)
	assert_eq(nearby.empty_cells().size(), 24)
	# 서버 반경이 커져도 미니맵 격자는 5x5 다
	var wide := NearbyMap.parse(rooms, _room(0, 0), 4)
	assert_eq(wide.state_at(Vector2i(4, -4)), NearbyMap.CellState.EMPTY)
	var view := Minimap.compose(wide, MapMemory.new())
	var empty: Dictionary = view["empty"]
	assert_eq(empty.size(), 24)


func test_시설마다_기호와_번역이_있다() -> void:
	for id: Variant in Facility.TYPES:
		var facility := Protocol.as_string(id)
		assert_false(Facility.glyph_of(facility).is_empty(), facility)
		for locale: String in ["en", "ko"]:
			_translator.set_locale(locale)
			var key := Facility.name_key(facility)
			assert_ne(_translator.t(key), key, "%s %s" % [locale, key])


func test_지형마다_번역이_있고_unknown_만_기호가_없다() -> void:
	for id: Variant in Terrain.TYPES:
		var terrain := Protocol.as_string(id)
		assert_eq(Terrain.glyph_of(terrain).is_empty(), terrain == Terrain.UNKNOWN,
			terrain)
		for locale: String in ["en", "ko"]:
			_translator.set_locale(locale)
			var key := Terrain.name_key(terrain)
			assert_ne(_translator.t(key), key, "%s %s" % [locale, key])


func test_툴팁은_번역된_지형과_시설과_막힌_길을_보인다() -> void:
	var canvas := MapCanvas.new()
	canvas.translator = _translator
	canvas.window_radius = NearbyMap.RADIUS
	canvas.size = Vector2(120, 120)
	var room := _room(0, 0, {"blocked_exits": ["east"], "facilities": ["shop"]})
	var nearby := NearbyMap.parse([], room)
	var view := Minimap.compose(nearby, MapMemory.new())
	canvas.set_data(view["cells"], nearby.center, true, view["empty"])
	var tip := canvas._get_tooltip(Vector2(60, 60))
	assert_contains(tip, "Forest (0, 0)")
	assert_contains(tip, "Shop")
	assert_contains(tip, "Blocked: East")
	# 지금 형식이라 원 밖은 모른다
	assert_contains(canvas._get_tooltip(Vector2(108, 12)), "Not seen yet")
	canvas.free()


func test_감춘_출구는_자리를_지키고_누를_수_없다() -> void:
	var button := Button.new()
	MainScreen._set_slot(button, false, false)
	assert_true(button.visible, "숨기면 GridContainer 가 칸을 당긴다")
	assert_eq(button.modulate.a, 0.0)
	assert_true(button.disabled)
	assert_eq(button.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	MainScreen._set_slot(button, true, false)
	assert_eq(button.modulate.a, 1.0)
	assert_false(button.disabled)
	button.free()


func test_현재_칸_맥박은_0_에서_1_사이를_천천히_오간다() -> void:
	var period := MapCanvas.PULSE_PERIOD
	assert_true(period >= 1.5, "빠르면 깜빡임으로 읽힌다")
	assert_true(is_zero_approx(MapCanvas.pulse_level(0.0)))
	assert_true(is_equal_approx(MapCanvas.pulse_level(period / 2.0), 1.0))
	for i: int in range(20):
		var level := MapCanvas.pulse_level(period * i / 20.0)
		assert_true(level >= 0.0 and level <= 1.0)


func test_플레이어_표시는_시설_배지를_피해_왼쪽_아래로_비킨다() -> void:
	var rect := Rect2(0, 0, 24, 24)
	assert_eq(MapCanvas.marker_center(rect, false), Vector2(12, 12))
	var shifted := MapCanvas.marker_center(rect, true)
	assert_true(shifted.x < 12.0 and shifted.y > 12.0, "배지는 오른쪽 위다")
	assert_true(rect.has_point(shifted))


func test_맥박을_켜고_끌_수_있다() -> void:
	var canvas := MapCanvas.new()
	canvas.pulse = true
	assert_true(canvas.is_processing())
	canvas.pulse = false
	assert_false(canvas.is_processing())
	canvas.free()
