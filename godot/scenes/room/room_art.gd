class_name RoomArt
extends RefCounted

## 아이소 방의 Kenney 그림 그리기(바닥 타일·깔개·벽 조각·사물). 등록표는 `KenneyArt`,
## 벽 조각 계산은 `WallSets` 다. 그릴 수 없으면 false(또는 null 그림)를 돌려주고
## `RoomPainter` 가 지금의 코드 그리기로 떨어진다. 좌표는 `IsoGrid` 로컬이다.

## 밤에 바닥을 어둡게 하는 정도. 코드 바닥의 `darkened(0.35)` 와 같다
const NIGHT := Color(0.65, 0.65, 0.65)
## 밤의 노란 큰길(`GroundTiles.YELLOW`). 길가보다 덜 어둡게 해 밤에도 길이 보인다
const ROAD_NIGHT := Color(0.82, 0.8, 0.74)
## 뒤에 엔티티가 가려진 덩어리 뒤쪽 벽의 불투명도(`fade_walls`)
const FADE_ALPHA := 0.45

## 큰 성문 밖의 길이 한 칸마다 어두워지는 정도
const GATE_FADE := 0.2

static var _cell_order: Array[Vector2i] = []


## 바닥 타일을 칸마다 깐다. 이 `floor` 값이 등록표에 없거나 그림이 없으면 false.
## 칸별 바닥(`layout.ground`)이 있는 칸은 그 타일을 깔고, 포장 길은 북·서 문 칸까지 잇는다.
static func draw_floor_tiles(canvas: CanvasItem, layout: RoomLayout, night: bool) -> bool:
	var ref_of_room := KenneyArt.floor_ref(layout.floor_key)
	# 암반은 칸마다 다른 조각이 이어진 한 장이다
	var rock := ref_of_room == RockWalls.FLOOR
	var texture := KenneyArt.texture_of(RockWalls.floor_ref(Vector2i.ZERO) if rock else ref_of_room)
	if texture == null:
		return false
	var shade := NIGHT if night else Color.WHITE
	var tint := KenneyArt.floor_tint(layout.floor_key) * shade
	_draw_gate_ground(canvas, layout, night)
	for cell: Vector2i in _cells_back_to_front():
		if layout.is_hidden(cell) and not _shows_ground(layout, cell):
			continue
		var foot := IsoGrid.cell_to_local(cell)
		if rock:
			texture = KenneyArt.texture_of(RockWalls.floor_ref(cell))
		if layout.ground.is_empty():
			KenneyArt.draw(canvas, texture, foot, tint)
			continue
		var tile := GroundTiles.tile_of(layout.ground, cell)
		var ref := Protocol.as_string(tile.get("ref"))
		var tile_texture: Texture2D = null
		if not ref.is_empty():
			tile_texture = KenneyArt.texture_of(ref, Protocol.as_string(tile.get("dir")))
		if tile_texture == null:
			KenneyArt.draw(canvas, texture, foot, tint)
			continue
		var tile_tint: Color = tile.get("tint")
		var tile_shade := shade
		# 노란 큰길은 밤에도 길가와 갈리게 덜 어둡게 한다
		if night and layout.ground.get(cell, "") == GroundTiles.YELLOW:
			tile_shade = ROAD_NIGHT
		KenneyArt.draw(canvas, tile_texture, foot, tile_tint * tile_shade)
	return true


## 큰 성문의 통로로 내다보이는 바깥 길. 멀수록 어둡다. 통로 밖에서는 벽과 성문에 가려진다.
static func _draw_gate_ground(canvas: CanvasItem, layout: RoomLayout, night: bool) -> void:
	for item: Dictionary in WallSets.gate_ground(layout):
		var tile := GroundTiles.tile_of(layout.ground, item.get("from"))
		var texture := KenneyArt.texture_of(Protocol.as_string(tile.get("ref")), Protocol.as_string(tile.get("dir")))
		if texture == null:
			continue
		var tint: Color = tile.get("tint") * (ROAD_NIGHT if night else Color.WHITE)
		KenneyArt.draw(canvas, texture, IsoGrid.cell_to_local(item.get("cell")),
			tint.darkened(GATE_FADE * Protocol.as_int(item.get("far"))))


## 바닥을 그리지 않는 문 칸이라도 돌길이면 깐다(길이 문 너머 방 경계까지 이어진다).
static func _shows_ground(layout: RoomLayout, cell: Vector2i) -> bool:
	return not layout.solid.has(cell) and GroundTiles.is_road_cell(layout.ground, cell)


## `floor` 층 사물(깔개·흙 자국). 깊이 정렬 밖이고 바닥 바로 위에 그린다.
static func draw_floor_props(canvas: CanvasItem, layout: RoomLayout, night: bool) -> void:
	var tint := NIGHT if night else Color.WHITE
	var props: Array[Dictionary] = []
	for prop: Dictionary in layout.props:
		if layer_of(prop) == KenneyArt.LAYER_FLOOR:
			props.append(prop)
	props.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return IsoGrid.depth(a.get("cell")) < IsoGrid.depth(b.get("cell")))
	for prop: Dictionary in props:
		var entry := KenneyArt.prop_entry(Protocol.as_string(prop.get("sprite")))
		var texture := KenneyArt.texture_of(
			Protocol.as_string(entry.get("ref")), Protocol.as_string(entry.get("dir")))
		if texture != null:
			KenneyArt.draw(canvas, texture, IsoGrid.cell_to_local(prop.get("cell")), tint,
				is_flipped(prop), 1.0, Protocol.as_int(entry.get("tiles"), 1))


## 사물 그림을 좌우 반전하는가(한 방향 그림의 `_w` 와 칸 좌표 변주).
static func is_flipped(prop: Dictionary) -> bool:
	var cell: Variant = prop.get("cell")
	return cell is Vector2i and KenneyArt.is_flipped(Protocol.as_string(prop.get("sprite")), cell)


## 깊이 정렬에 들어가는 사물 그림. 등록표에 없거나 그림이 없으면 null.
static func object_texture(prop: Dictionary) -> Texture2D:
	var entry := KenneyArt.prop_entry(Protocol.as_string(prop.get("sprite")))
	if entry.is_empty() or Protocol.as_string(entry.get("layer")) != KenneyArt.LAYER_OBJECT:
		return null
	var dir := Protocol.as_string(entry.get("dir"))
	var cell: Variant = prop.get("cell")
	if Protocol.as_bool(entry.get("vary")) and cell is Vector2i:
		dir = KenneyArt.varied_dir(cell)
	return KenneyArt.texture_of(Protocol.as_string(entry.get("ref")), dir)


## 깊이 정렬에 넣을 사물. 바닥·벽 층 그림은 따로 그리므로 뺀다.
static func sorted_props(layout: RoomLayout) -> Array[Dictionary]:
	var props: Array[Dictionary] = []
	for prop: Dictionary in layout.props:
		if not is_separate_layer(prop):
			props.append(prop)
	return props


## 사물이 깊이 정렬 밖(floor·wall 층)에서 따로 그려지는가. 그림이 없으면 거짓이다.
static func is_separate_layer(prop: Dictionary) -> bool:
	var entry := KenneyArt.prop_entry(Protocol.as_string(prop.get("sprite")))
	var layer := Protocol.as_string(entry.get("layer"))
	if layer != KenneyArt.LAYER_FLOOR and layer != KenneyArt.LAYER_WALL:
		return false
	return KenneyArt.texture_of(
		Protocol.as_string(entry.get("ref")), Protocol.as_string(entry.get("dir"))) != null


## `floor` 층 사물에 `blocks: true` 가 오면 경고만 남긴다(깔개 위는 막지 않는다).
static func warn_floor_blocks(layout: RoomLayout) -> void:
	for prop: Dictionary in layout.props:
		if layer_of(prop) == KenneyArt.LAYER_FLOOR and Protocol.as_bool(prop.get("blocks")):
			push_warning("floor 층 사물에 blocks 가 켜져 있습니다: %s" % prop.get("id"))


static func layer_of(prop: Dictionary) -> String:
	var entry := KenneyArt.prop_entry(Protocol.as_string(prop.get("sprite")))
	return Protocol.as_string(entry.get("layer"))


## 격자 둘레의 북·서 벽 조각. 세트가 없거나 그림을 못 읽으면 false.
static func draw_back_walls(canvas: CanvasItem, layout: RoomLayout) -> bool:
	return _draw_outer(canvas, WallSets.back_pieces(layout))


## 격자 둘레의 남·동 앞벽 조각. 세트에 앞벽이 없거나 그림을 못 읽으면 false.
static func draw_front_walls(canvas: CanvasItem, layout: RoomLayout) -> bool:
	return _draw_outer(canvas, WallSets.front_pieces(layout))


## 깊이 정렬에 넣을 덩어리 경계의 벽·울타리와 덤불(`WallSets.sorted_pieces`).
static func sorted_walls(layout: RoomLayout) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	for piece: Dictionary in WallSets.sorted_pieces(layout):
		items.append({"wall": piece, "cell": piece.get("cell"), "zone": "", "stack": 0,
			"order": piece.get("order")})
	return items


## 덩어리 뒤쪽 벽(order -1)이 그보다 먼저 그린(뒤에 선) 엔티티를 덮으면 `fade` 를 단 사본을
## 돌려준다. boxes: [{cell, rect}] 엔티티 몸의 로컬 사각형. 높아진 벽 뒤 구석의 엔티티가 보이게 한다.
static func fade_walls(walls: Array[Dictionary], boxes: Array[Dictionary]) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	for item: Dictionary in walls:
		var piece := Protocol.as_dict(item.get("wall"))
		var cell: Vector2i = piece.get("cell")
		var fade := false
		if Protocol.as_int(item.get("order")) < 0:
			var foot := IsoGrid.cell_to_local(cell)
			var left := foot.x if piece.get("edge") == "n" else foot.x - IsoGrid.TILE_W * 0.5
			var top := foot.y - IsoGrid.TILE_H * 0.5 - RoomPainter.WALL_HEIGHT
			var rect := Rect2(left, top, IsoGrid.TILE_W * 0.5, foot.y - top)
			for box: Dictionary in boxes:
				var box_cell: Vector2i = box.get("cell")
				if IsoGrid.depth(box_cell) < IsoGrid.depth(cell) and rect.intersects(box.get("rect")):
					fade = true
					break
		items.append(item.merged({"fade": true}) if fade else item)
	return items


## 깊이 정렬 안의 조각 하나. 그림이 없으면 벽 변은 코드 벽으로 그린다.
static func draw_sorted_wall(canvas: CanvasItem, item: Dictionary) -> void:
	var piece := Protocol.as_dict(item.get("wall"))
	var cell: Vector2i = piece.get("cell")
	var texture := KenneyArt.texture_of(
		Protocol.as_string(piece.get("ref")), Protocol.as_string(piece.get("dir")))
	if texture != null:
		draw_piece(canvas, texture, piece,
			Color(1, 1, 1, FADE_ALPHA) if Protocol.as_bool(item.get("fade")) else Color.WHITE)
	elif not Protocol.as_string(piece.get("edge")).is_empty():
		RoomPainter.draw_code_wall(canvas, cell, Protocol.as_string(piece.get("edge")))


## 둘레 조각만 그린다. 덩어리 경계 조각(`inner`)은 깊이 정렬 안에서 그린다. 둘레 조각이 없으면
## (둘레가 모두 덩어리) 그린 것으로 본다.
static func _draw_outer(canvas: CanvasItem, pieces: Variant) -> bool:
	if pieces == null:
		return false
	var outer: Array = Protocol.as_array(pieces).filter(
		func(p: Dictionary) -> bool: return not p.get("inner"))
	return outer.is_empty() or _draw_pieces(canvas, outer)


## 벽 줄 조각을 대신하지 못한 벽 층 사물. 조각을 그린 뒤에 얹는다.
static func draw_wall_props(canvas: CanvasItem, layout: RoomLayout, set_drawn: bool) -> void:
	for prop: Dictionary in WallSets.extra_wall_props(layout, set_drawn):
		var texture := KenneyArt.texture_of(
			Protocol.as_string(prop.get("ref")), Protocol.as_string(prop.get("dir")))
		if texture != null:
			KenneyArt.draw(canvas, texture, IsoGrid.cell_to_local(prop.get("cell")), Color.WHITE, false, 1.0,
				Protocol.as_int(prop.get("tiles"), 1))


## 조각을 뒤에서 앞으로 그린다. 조각의 그림이 하나도 없으면 false.
static func _draw_pieces(canvas: CanvasItem, pieces: Array) -> bool:
	var items: Array[Dictionary] = []
	for value: Variant in pieces:
		var piece := Protocol.as_dict(value)
		var texture := KenneyArt.texture_of(
			Protocol.as_string(piece.get("ref")), Protocol.as_string(piece.get("dir")))
		if texture != null:
			items.append({"cell": piece.get("cell"), "texture": texture, "order": items.size(),
				"piece": piece})
	if items.is_empty():
		return false
	# 같은 칸이면 나온 순서대로(모서리 기둥이 벽 위에 온다)
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var depth_a := IsoGrid.depth(a.get("cell"))
		var depth_b := IsoGrid.depth(b.get("cell"))
		return depth_a < depth_b or (depth_a == depth_b
			and Protocol.as_int(a.get("order")) < Protocol.as_int(b.get("order"))))
	for item: Dictionary in items:
		draw_piece(canvas, item.get("texture"), Protocol.as_dict(item.get("piece")))
	return true


## 조각 그림 하나. `raise`(`WallSets.WALL_SCALE`)가 있으면 칸 변의 밑선을 그대로 두고 높이만
## 늘린다. 밑선은 북 변이 위 → 오른쪽, 서 변이 왼쪽 → 위 꼭짓점이고 모서리 기둥은 위 꼭짓점이다.
## 문·창 조각도 같은 배율이라 벽 줄과 어긋나지 않는다.
static func draw_piece(
	canvas: CanvasItem, texture: Texture2D, piece: Dictionary, modulate: Color = Color.WHITE
) -> void:
	var foot := IsoGrid.cell_to_local(piece.get("cell"))
	var flip := Protocol.as_bool(piece.get("flip"))
	var raise := Protocol.as_float(piece.get("raise"), 1.0)
	if is_equal_approx(raise, 1.0):
		KenneyArt.draw(canvas, texture, foot, modulate, flip, 1.0, Protocol.as_int(piece.get("foot_tiles"), 1))
		return
	var slope := 0.0
	if not Protocol.as_bool(piece.get("corner")):
		slope = 0.5 if piece.get("edge") == "n" else -0.5
	var top_y := foot.y - IsoGrid.TILE_H * 0.5
	var rect := KenneyArt.draw_rect(texture.get_size(), foot, flip)
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for uv: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		var point := rect.position + rect.size * uv
		var base_y := top_y + slope * (point.x - foot.x)
		points.append(Vector2(point.x, base_y + (point.y - base_y) * raise))
		uvs.append(uv)
	canvas.draw_polygon(points, PackedColorArray([modulate]), uvs, texture)


## 칸을 뒤(화면 위)에서 앞으로.
static func _cells_back_to_front() -> Array[Vector2i]:
	if _cell_order.is_empty():
		for cy: int in range(IsoGrid.SIZE):
			for cx: int in range(IsoGrid.SIZE):
				_cell_order.append(Vector2i(cx, cy))
		_cell_order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return IsoGrid.depth(a) < IsoGrid.depth(b))
	return _cell_order
