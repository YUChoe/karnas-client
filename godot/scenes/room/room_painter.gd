class_name RoomPainter
extends RefCounted

## 아이소 방의 자리표시자 그림(아이소 tasks 1.6).
##
## 그림 자산이 정해지기 전까지 단색 도형으로 그린다(design 10절, Q7 의 D).
## 엔티티는 그림 열쇠의 그림(`EntitySprites`)이 있으면 도형 대신 그것을 그린다.
## 모든 좌표는 `IsoGrid` 의 로컬 좌표다. 화면 배율은 호출하는 쪽이
## `draw_set_transform_matrix` 로 정한다.

## 뒤쪽 벽(북·서) 높이. 캐릭터 키(60px)의 1.5배(item 175, owner 결정)
const WALL_HEIGHT := 90.0
## 앞쪽 낮은 벽(남·동) 높이
const FRONT_HEIGHT := 12.0
## 사람 모양의 몸통 크기와 머리 반지름. 발이 칸 중심에 온다
const BODY_SIZE := Vector2(24, 34)
const HEAD_RADIUS := 10.0
## 엔티티 그림의 전체 높이. 이름표와 누름 영역이 쓴다
const ACTOR_HEIGHT := 56.0
const OBJECT_SIZE := Vector2(20, 14)
## 바닥 물건 아이콘의 한 변. 칸(96x48)보다 작게 그린다
const ICON_SIZE := 32.0
## 그림이 없을 때 기본 도형(`EntitySprites.shape_of`)의 배율. 짐승 도형은 배율 1 이 몸길이 약 30 이다
const SHAPE_SCALES := {
	EntitySprites.SHAPE_SMALL_PERSON: 0.72,
	EntitySprites.SHAPE_GOBLIN: 0.72,
	EntitySprites.SHAPE_GOBLIN_WARREN: 0.72,
	EntitySprites.SHAPE_GOBLIN_SPEARMAN: 0.74,
	EntitySprites.SHAPE_GOBLIN_SLINGER: 0.68,
	EntitySprites.SHAPE_GOBLIN_BOSS: 0.95,
	EntitySprites.SHAPE_KOBOLD: 0.62,
	EntitySprites.SHAPE_KOBOLD_SCAVENGER: 0.62,
	EntitySprites.SHAPE_KOBOLD_SLINGER: 0.62,
	EntitySprites.SHAPE_KOBOLD_TRAPPER: 0.62,
	EntitySprites.SHAPE_KOBOLD_CHIEF: 0.86,
	EntitySprites.SHAPE_SMALL_BEAST: 1.3,
	EntitySprites.SHAPE_BEAST: 1.7,
	EntitySprites.SHAPE_FERAL_DOG: 1.5,
	EntitySprites.SHAPE_WILD_BOAR: 1.8,
	EntitySprites.SHAPE_CAVE_LURKER: 1.8,
}
## 기본 도형의 크기(너비, 높이). 이름표 높이와 누름 영역이 쓴다. 없으면 사람 크기
## 도형 고유 색. 묶음 색보다 먼저 쓴다. 적대는 무기 표식으로 보인다
const SHAPE_COLOURS := {
	EntitySprites.SHAPE_GOBLIN: Color("6a9f3a"),
	EntitySprites.SHAPE_GOBLIN_WARREN: Color("7c9a4a"),
	EntitySprites.SHAPE_GOBLIN_SPEARMAN: Color("6d8f3c"),
	EntitySprites.SHAPE_GOBLIN_SLINGER: Color("84a04f"),
	EntitySprites.SHAPE_GOBLIN_BOSS: Color("557a30"),
	EntitySprites.SHAPE_KOBOLD: Color("b5653a"),
	EntitySprites.SHAPE_KOBOLD_SCAVENGER: Color("b5653a"),
	EntitySprites.SHAPE_KOBOLD_SLINGER: Color("b5653a"),
	EntitySprites.SHAPE_KOBOLD_TRAPPER: Color("b5653a"),
	EntitySprites.SHAPE_KOBOLD_CHIEF: Color("9c4a2c"),
	EntitySprites.SHAPE_FERAL_DOG: Color("9a8462"),
	EntitySprites.SHAPE_WILD_BOAR: Color("5e4636"),
	EntitySprites.SHAPE_CAVE_LURKER: Color("7f7788"),
}
const WEAPON_BLADE := Color("dfe3e8")
const WEAPON_HILT := Color("6d4c41")
const SHAPE_SIZES := {
	EntitySprites.SHAPE_SMALL_PERSON: Vector2(18, 40),
	EntitySprites.SHAPE_GOBLIN: Vector2(18, 40),
	EntitySprites.SHAPE_GOBLIN_WARREN: Vector2(18, 40),
	EntitySprites.SHAPE_GOBLIN_SPEARMAN: Vector2(18, 40),
	EntitySprites.SHAPE_GOBLIN_SLINGER: Vector2(18, 40),
	EntitySprites.SHAPE_GOBLIN_BOSS: Vector2(24, 52),
	EntitySprites.SHAPE_KOBOLD: Vector2(15, 35),
	EntitySprites.SHAPE_KOBOLD_SCAVENGER: Vector2(15, 35),
	EntitySprites.SHAPE_KOBOLD_SLINGER: Vector2(15, 35),
	EntitySprites.SHAPE_KOBOLD_TRAPPER: Vector2(15, 35),
	EntitySprites.SHAPE_KOBOLD_CHIEF: Vector2(21, 48),
	EntitySprites.SHAPE_SMALL_BEAST: Vector2(39, 26),
	EntitySprites.SHAPE_BEAST: Vector2(50, 34),
	EntitySprites.SHAPE_FERAL_DOG: Vector2(45, 36),
	EntitySprites.SHAPE_WILD_BOAR: Vector2(52, 32),
	EntitySprites.SHAPE_CAVE_LURKER: Vector2(76, 28),
}

## `unknown` 과 모르는 바닥 키의 임시 중립 바닥(owner 결정: 따로 강조하지 않는다)
const NEUTRAL_FLOOR := Color("5e5a52")
const EXIT_MARK := Color("e8d27a")
## 출구 칸 바닥을 밝히는 정도. 체커(0.05)보다 조금 밝다
const EXIT_TINT := 0.14
## 그림 타일 위 막힌 칸을 덮는 검은색의 불투명도. 코드 바닥의 `darkened(0.45)` 와 같다
const BLOCKED_SHADE := 0.45
## 야외 덩어리 칸(덤불·울타리 너머, `RoomShape`)의 그늘. 땅이 이어져 보이게 옅다
const OUTDOOR_SHADE := 0.2
const PASSAGE := Color("2a2420")
const WALL_TOP := Color("9a9387")
const WALL_FACE := Color("6e695f")
const WALL_SIDE := Color("5a564d")
const OUTLINE := Color(0, 0, 0, 0.55)
const SHADOW := Color(0, 0, 0, 0.35)
const SELECT_RING := Color("fff176")
const SELF_RING := Color("f2c14e")
## 고리 밑의 어두운 테(`draw_ring`)
const RING_BACK := Color(0.12, 0.08, 0.02, 0.7)
## 서버가 걸어가게 하는 접근의 대상(`approach`). 선택 고리 바깥에 겹쳐 그린다
const APPROACH_RING := Color("ff9f43")
## 다가오는 몹의 느낌표(`ChaseMark`): 나를 쫓음, 남을 쫓음
const CHASE_ME := Color("ff5252")
const CHASE_OTHER := Color("cfd8dc")
const HOVER := Color(1, 1, 1, 0.45)
const PATH := Color(0.95, 0.85, 0.45, 0.8)
const REFUSED := Color("ef5350")

## 묶음 → 몸통 색
const ZONE_COLOURS := {
	EntityGroups.PEOPLE: Color("80cbc4"),
	EntityGroups.ANIMALS: Color("a1887f"),
	EntityGroups.ENEMIES: Color("e57373"),
	EntityGroups.PLAYERS: Color("64b5f6"),
	EntityGroups.OBJECTS: Color("bcaaa4"),
}
const SELF_COLOUR := Color("f2c14e")


static func floor_colour(floor_key: String) -> Color:
	if floor_key == Terrain.UNKNOWN or not Terrain.is_known(floor_key):
		return NEUTRAL_FLOOR
	return Terrain.color_of(floor_key)


## 바닥, 출구, 통로, 막힌 칸, 가리킨 칸.
static func draw_floor(
	canvas: CanvasItem, layout: RoomLayout, night: bool, hover: Vector2i
) -> void:
	var base := floor_colour(layout.floor_key)
	if night:
		base = base.darkened(0.35)
	var line := base.darkened(0.3)
	# 등록표에 있는 바닥은 그림 타일을 깔고, 출구 칸만 위에 옅게 덧칠한다
	var tiles := RoomArt.draw_floor_tiles(canvas, layout, night)

	for cy: int in range(IsoGrid.SIZE):
		for cx: int in range(IsoGrid.SIZE):
			var cell := Vector2i(cx, cy)
			# 벽 방의 막힌 칸 덩어리와 북·서 문 칸은 바닥이 없다(item 175)
			if layout.is_hidden(cell):
				continue
			var shape := IsoGrid.diamond(cell)
			var colour := base.lightened(0.05) if (cx + cy) % 2 == 0 else base
			# 출구 칸은 화살표 없이 아주 옅게만 밝힌다. 야외 방은 벽 틈이 없어 이것이 유일한 표시다
			var is_exit := not layout.exit_at(cell).is_empty()
			var shade := 0.0
			# 여러 칸을 덮는 사물 밑은 막힌 칸이어도 보통 바닥이다
			if layout.blocked.has(cell) and not layout.footprint.has(cell):
				shade = OUTDOOR_SHADE if layout.solid.has(cell) else BLOCKED_SHADE
			if is_exit:
				colour = base.lightened(EXIT_TINT)
			elif shade > 0.0:
				colour = base.darkened(shade)
			if not tiles:
				canvas.draw_colored_polygon(shape, colour)
				canvas.draw_polyline(_closed(shape), line, 1.0)
			elif is_exit:
				canvas.draw_colored_polygon(shape, Color(1, 1, 1, EXIT_TINT))
			elif shade > 0.0:
				# 그림 타일 위에서도 막힌 칸(다리 밑 물 등)을 코드 바닥처럼 어둡게 한다
				canvas.draw_colored_polygon(shape, Color(0, 0, 0, shade))
			if not is_exit and layout.is_passage(cell):
				_draw_passage(canvas, cell)

	RoomArt.draw_floor_props(canvas, layout, night)

	if IsoGrid.in_bounds(hover) and not layout.is_hidden(hover):
		canvas.draw_polyline(_closed(IsoGrid.diamond(hover)), HOVER, 2.0)


## 뒤쪽 벽. 북쪽 변(cy=8)과 서쪽 변(cx=0) 바깥 모서리에 세운다. 출구 칸은 비운다.
## 막힌 칸 덩어리와의 경계 벽은 깊이 정렬 안에서 그린다(`RoomArt.sorted_walls`).
static func draw_back_walls(canvas: CanvasItem, layout: RoomLayout) -> void:
	if not layout.has_walls():
		return
	var up := Vector2(0, -WALL_HEIGHT)
	# 세트가 모서리 칸을 코드 벽으로 남기면 조각보다 먼저(뒤에) 그린다
	if WallSets.code_corner(layout):
		var shape := IsoGrid.diamond(WallSets.CORNER)
		_draw_wall(canvas, shape[3], shape[0], up, WALL_SIDE)
		_draw_wall(canvas, shape[0], shape[1], up, WALL_FACE)
	var drawn := RoomArt.draw_back_walls(canvas, layout)
	RoomArt.draw_wall_props(canvas, layout, drawn)
	if drawn:
		return
	_draw_outer_code_walls(canvas, layout, false)


## 앞쪽 낮은 벽. 남쪽 변(cy=0)과 동쪽 변(cx=8) 바깥 모서리. 엔티티 앞에 그린다.
static func draw_front_walls(canvas: CanvasItem, layout: RoomLayout) -> void:
	if not layout.has_front_walls() or RoomArt.draw_front_walls(canvas, layout):
		return
	_draw_outer_code_walls(canvas, layout, true)


## 칸 한 변의 코드 벽. w·n 은 높은 뒤쪽 벽, s·e 는 낮은 앞벽이다.
static func draw_code_wall(canvas: CanvasItem, cell: Vector2i, edge: String) -> void:
	var shape := IsoGrid.diamond(cell)
	var back := Vector2(0, -WALL_HEIGHT)
	var front := Vector2(0, -FRONT_HEIGHT)
	match edge:
		"w":  # 왼쪽 → 위 꼭짓점
			_draw_wall(canvas, shape[3], shape[0], back, WALL_SIDE)
		"n":  # 위 → 오른쪽 꼭짓점
			_draw_wall(canvas, shape[0], shape[1], back, WALL_FACE)
		"s":
			_draw_wall(canvas, shape[3], shape[2], front, WALL_FACE)
		"e":
			_draw_wall(canvas, shape[2], shape[1], front, WALL_SIDE)


static func _draw_outer_code_walls(canvas: CanvasItem, layout: RoomLayout, front: bool) -> void:
	for piece: Dictionary in WallSets.code_pieces(layout, front):
		if not piece.get("inner"):
			draw_code_wall(canvas, piece.get("cell"), Protocol.as_string(piece.get("edge")))


## 장식물. 등록표(`KenneyArt`)에 그림이 있으면 그것을, 아니면 횃불만 모양이 있고
## 나머지는 막는 상자 또는 작은 표식이다.
static func draw_prop(canvas: CanvasItem, prop: Dictionary) -> void:
	var cell: Vector2i = prop.get("cell")
	var foot := IsoGrid.cell_to_local(cell)
	# 들 수 있는 바닥 물건은 같은 칸에 쌓인 차례만큼 어긋난다(`RoomActors._apply_object_art`)
	var offset: Variant = prop.get("offset")
	if offset is Vector2:
		foot += offset
	var texture := RoomArt.object_texture(prop)
	if texture != null:
		var sprite := Protocol.as_string(prop.get("sprite"))
		KenneyArt.draw(canvas, texture, foot, Color.WHITE, RoomArt.is_flipped(prop),
			PropScales.scale_of(sprite), PropScales.tiles_of(sprite))
		return
	if Protocol.as_string(prop.get("sprite")) == "prop/torch":
		canvas.draw_rect(Rect2(foot + Vector2(-2, -34), Vector2(4, 34)), Color("5d4037"))
		canvas.draw_circle(foot + Vector2(0, -38), 12.0, Color(1.0, 0.7, 0.3, 0.25))
		canvas.draw_circle(foot + Vector2(0, -38), 6.0, Color("ffb74d"))
		return
	var colour := WALL_FACE if Protocol.as_bool(prop.get("blocks")) else WALL_TOP
	canvas.draw_rect(Rect2(foot + Vector2(-10, -16), Vector2(20, 16)), colour)


## 발밑 고리. 선택이면 노란색, 자신이면 금색.
static func draw_ring(canvas: CanvasItem, foot: Vector2, colour: Color) -> void:
	var ring := _closed(ellipse(foot, 30.0, 14.0))
	# 어두운 테를 먼저 그려 노란 돌길·밝은 바닥 위에서도 금색 고리가 묻히지 않게 한다
	canvas.draw_polyline(ring, RING_BACK, 6.0, true)
	canvas.draw_polyline(ring, colour, 3.0, true)


## 접근 대상 표시. 선택 고리보다 큰 고리 두 겹이라 선택과 함께 보인다.
static func draw_approach(canvas: CanvasItem, foot: Vector2) -> void:
	canvas.draw_polyline(_closed(ellipse(foot, 38.0, 18.0)), RING_BACK, 6.0, true)
	canvas.draw_polyline(_closed(ellipse(foot, 38.0, 18.0)), APPROACH_RING, 3.0, true)
	canvas.draw_polyline(_closed(ellipse(foot, 44.0, 21.0)), Color(APPROACH_RING, 0.45), 2.0, true)


## 생물 자리표시자. 도형은 사람형(작은 사람형 포함) 또는 네발 짐승이다.
## armed: 사람형 손에 무기 표식을 더한다(적대 사람형 몬스터). 쉬는 중이면 몸을 낮춘다. lift: 걷는 동안 몸이 뜨는 높이. 그림자는 바닥에 남는다.
## texture: 그림 열쇠의 그림(`EntitySprites`). 있으면 도형 대신 그것을 그린다.
static func draw_actor(
	canvas: CanvasItem, foot: Vector2, colour: Color, resting: bool, lift: float = 0.0,
	texture: Texture2D = null, tint: Color = Color.WHITE,
	shape: String = EntitySprites.SHAPE_PERSON, armed: bool = false
) -> void:
	var scale: float = SHAPE_SCALES.get(shape, 1.0)
	var beast := (shape == EntitySprites.SHAPE_BEAST or shape == EntitySprites.SHAPE_SMALL_BEAST
		or BeastPainter.has_shape(shape))
	var shadow := Vector2(13, 5) if beast else Vector2(18, 7)
	canvas.draw_colored_polygon(ellipse(foot, shadow.x * scale, shadow.y * scale), SHADOW)
	foot.y -= lift
	if texture != null:
		draw_texture_on_foot(canvas, foot, texture, tint)
		return
	var base: Color = SHAPE_COLOURS.get(shape, colour)
	colour = base * tint
	if KoboldPainter.has_shape(shape):
		KoboldPainter.draw(canvas, foot, colour, resting, scale, shape, armed)
	elif BeastPainter.has_shape(shape):
		BeastPainter.draw(canvas, foot, colour, resting, scale, shape)
	elif beast:
		_draw_beast(canvas, foot, colour, resting, scale)
	elif GoblinPainter.has_shape(shape):
		_draw_person(canvas, foot, colour, resting, scale, false)
		GoblinPainter.draw_gear(canvas, foot, resting, scale, shape, armed)
	else:
		_draw_person(canvas, foot, colour, resting, scale, armed)


## 도형(`EntitySprites.SHAPE_*`)의 크기. 모르는 값이면 사람 크기
static func actor_size(shape: Variant) -> Vector2:
	return SHAPE_SIZES.get(shape, Vector2(BODY_SIZE.x, ACTOR_HEIGHT))


## 바닥 물건. 같은 칸에 여럿이면 조금씩 비켜 쌓는다.
static func draw_object(
	canvas: CanvasItem, cell: Vector2i, index: int, texture: Texture2D = null,
	icon: Texture2D = null
) -> void:
	var foot := object_foot(cell, index)
	if texture != null:
		draw_texture_on_foot(canvas, foot, texture)
		return
	# 아이템 아이콘(`ItemIcons`). 그림자 위에 작게 얹고 선택 고리와 깊이 순서는 그대로다
	if icon != null:
		canvas.draw_colored_polygon(ellipse(foot, 12.0, 5.0), SHADOW)
		canvas.draw_texture_rect(icon,
			Rect2(foot + Vector2(-ICON_SIZE * 0.5, -ICON_SIZE - 1.0), Vector2(ICON_SIZE, ICON_SIZE)),
			false)
		return
	var colour: Color = ZONE_COLOURS[EntityGroups.OBJECTS]
	var rect := Rect2(foot + Vector2(-OBJECT_SIZE.x * 0.5, -OBJECT_SIZE.y), OBJECT_SIZE)
	canvas.draw_rect(rect, colour)
	canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x, 4)), colour.darkened(0.3))
	canvas.draw_rect(rect, OUTLINE, false, 1.0)


## 바닥 물건의 크기. 아이콘이 있으면 아이콘 크기다. 이름표 높이와 누름 영역이 쓴다
static func object_size(has_icon: bool) -> Vector2:
	return Vector2(ICON_SIZE, ICON_SIZE) if has_icon else OBJECT_SIZE


## 바닥 물건의 누름 영역. 발이 아래 가운데다
static func object_box(foot: Vector2, has_icon: bool) -> Rect2:
	var size := object_size(has_icon)
	return Rect2(foot - Vector2(size.x * 0.5, size.y), size)


## 그림의 아래 가운데를 발에 맞춘다.
static func draw_texture_on_foot(
	canvas: CanvasItem, foot: Vector2, texture: Texture2D, tint: Color = Color.WHITE
) -> void:
	var size := texture.get_size()
	canvas.draw_texture(texture, foot - Vector2(size.x * 0.5, size.y), tint)


static func object_foot(cell: Vector2i, index: int) -> Vector2:
	return IsoGrid.cell_to_local(cell) + Vector2(index * 6.0, -index * 5.0)


## 걸어갈 미리보기 선과 목표 칸 표시.
static func draw_path(canvas: CanvasItem, points: PackedVector2Array, goal: Vector2i) -> void:
	if points.size() >= 2:
		canvas.draw_polyline(points, PATH, 3.0, true)
	canvas.draw_polyline(_closed(IsoGrid.diamond(goal)), PATH, 2.0, true)
	canvas.draw_circle(IsoGrid.cell_to_local(goal), 5.0, PATH)


## 갈 수 없는 칸 표시. 잠깐 보였다가 흐려진다(alpha 1 → 0).
static func draw_refused(canvas: CanvasItem, cell: Vector2i, alpha: float) -> void:
	var colour := Color(REFUSED, alpha)
	var centre := IsoGrid.cell_to_local(cell)
	canvas.draw_polyline(_closed(IsoGrid.diamond(cell)), colour, 3.0, true)
	canvas.draw_line(centre + Vector2(-12, -6), centre + Vector2(12, 6), colour, 3.0)
	canvas.draw_line(centre + Vector2(-12, 6), centre + Vector2(12, -6), colour, 3.0)


## 뒤(화면 위)에서 앞으로. 같은 칸이면 뒤쪽 벽, 물건, 쌓인 물건은 아래부터, 앞벽 순이다.
static func draws_before(a: Dictionary, b: Dictionary) -> bool:
	var a_cell: Vector2i = a.get("cell")
	var b_cell: Vector2i = b.get("cell")
	var a_depth := IsoGrid.depth(a_cell)
	var b_depth := IsoGrid.depth(b_cell)
	if a_depth != b_depth:
		return a_depth < b_depth
	# 덩어리 경계 벽: 뒤쪽 벽(-1)은 그 칸의 엔티티보다 먼저, 앞벽(1)은 나중이다
	var a_order := Protocol.as_int(a.get("order"))
	var b_order := Protocol.as_int(b.get("order"))
	if a_order != b_order:
		return a_order < b_order
	# 같은 칸의 방 사물은 자세 NPC 보다 먼저 그린다(침상·짚자리 위에 앉거나 누운 NPC). 선 엔티티는 지금 순서 그대로다
	if (a.has("prop") and b.has("pose")) or (b.has("prop") and a.has("pose")):
		return a.has("prop")
	var a_object := Protocol.as_string(a.get("zone")) == EntityGroups.OBJECTS
	var b_object := Protocol.as_string(b.get("zone")) == EntityGroups.OBJECTS
	if a_object != b_object:
		return a_object
	return Protocol.as_int(a.get("stack")) < Protocol.as_int(b.get("stack"))


static func zone_colour(zone: String, is_me: bool) -> Color:
	if is_me:
		return SELF_COLOUR
	var value: Color = ZONE_COLOURS.get(zone, ZONE_COLOURS[EntityGroups.PEOPLE])
	return value


static func ellipse(centre: Vector2, rx: float, ry: float, segments: int = 24) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i: int in range(segments):
		var angle := TAU * i / segments
		points.append(centre + Vector2(cos(angle) * rx, sin(angle) * ry))
	return points


static func _draw_wall(
	canvas: CanvasItem, from: Vector2, to: Vector2, up: Vector2, face: Color
) -> void:
	var quad := PackedVector2Array([from, to, to + up, from + up])
	canvas.draw_colored_polygon(quad, face)
	canvas.draw_line(from + up, to + up, WALL_TOP, 3.0)
	canvas.draw_polyline(_closed(quad), OUTLINE, 1.0)


static func _draw_passage(canvas: CanvasItem, cell: Vector2i) -> void:
	var centre := IsoGrid.cell_to_local(cell)
	canvas.draw_colored_polygon(ellipse(centre, 26.0, 12.0), PASSAGE)
	for i: int in range(3):
		var y := -6.0 + i * 5.0
		canvas.draw_line(centre + Vector2(-16 + i * 3, y), centre + Vector2(16 - i * 3, y),
			EXIT_MARK.darkened(0.4), 2.0)


## 어두운 방에서도 보이는 출구 칸의 테두리. amount: 어두운 정도(0~1)
static func draw_exit_edges(canvas: CanvasItem, layout: RoomLayout, amount: float) -> void:
	for direction: String in layout.exits:
		canvas.draw_polyline(_closed(IsoGrid.diamond(layout.exits[direction])), Color(EXIT_MARK, 0.55 * amount), 2.0, true)


static func _draw_person(
	canvas: CanvasItem, foot: Vector2, colour: Color, resting: bool, scale: float,
	armed: bool = false
) -> void:
	var body := BODY_SIZE * scale
	if resting:
		body.y = 18.0 * scale
	var rect := Rect2(foot + Vector2(-body.x * 0.5, -body.y), body)
	canvas.draw_rect(rect, colour)
	canvas.draw_rect(rect, OUTLINE, false, 1.5)
	var radius := HEAD_RADIUS * scale
	var head := foot + Vector2(0, -body.y - radius + 2.0 * scale)
	canvas.draw_circle(head, radius, colour.lightened(0.15))
	canvas.draw_circle(head, radius, OUTLINE, false, 1.5, true)
	if armed:
		_draw_weapon(canvas, foot + Vector2(body.x * 0.5 + 1.0 * scale, -body.y * 0.45), scale)


## 오른손에 쥔 작은 칼. hand: 손잡이 자리
static func _draw_weapon(canvas: CanvasItem, hand: Vector2, scale: float) -> void:
	var tip := hand + Vector2(9, -25) * scale
	canvas.draw_line(hand, tip, OUTLINE, 5.0 * scale)
	canvas.draw_line(hand, tip, WEAPON_BLADE, 3.0 * scale)
	var guard := hand + Vector2(1, -4) * scale
	canvas.draw_line(guard + Vector2(-5, -2) * scale, guard + Vector2(5, 2) * scale,
		WEAPON_HILT, 3.0 * scale)
	canvas.draw_line(hand + Vector2(-1, 3) * scale, guard, WEAPON_HILT, 3.0 * scale)


## 낮은 네발 짐승. 오른쪽을 본다. 쉬는 중이면 다리를 접는다.
static func _draw_beast(
	canvas: CanvasItem, foot: Vector2, colour: Color, resting: bool, scale: float
) -> void:
	var dark := colour.darkened(0.25)
	var light := colour.lightened(0.15)
	var centre := foot + Vector2(0, (-5.0 if resting else -9.0) * scale)
	if not resting:
		for x: float in [-7.0, -3.5, 4.0, 7.5]:
			canvas.draw_line(centre + Vector2(x * scale, 2.0 * scale),
				Vector2(centre.x + x * scale, foot.y), dark, 2.0 * scale)
	var tail := PackedVector2Array([centre + Vector2(-10, 0) * scale,
		centre + Vector2(-16, -3) * scale, centre + Vector2(-20, 1) * scale])
	canvas.draw_polyline(tail, dark, 1.5 * scale, true)
	var body := ellipse(centre, 11.0 * scale, 5.5 * scale)
	canvas.draw_colored_polygon(body, colour)
	canvas.draw_polyline(_closed(body), OUTLINE, 1.5, true)
	var head := centre + Vector2(11, -3) * scale
	canvas.draw_circle(head + Vector2(-1, -4) * scale, 2.2 * scale, light)
	canvas.draw_colored_polygon(PackedVector2Array([head + Vector2(2, -3) * scale,
		head + Vector2(8, 1) * scale, head + Vector2(2, 3) * scale]), light)
	canvas.draw_circle(head, 4.5 * scale, light)
	canvas.draw_circle(head, 4.5 * scale, OUTLINE, false, 1.5, true)
	canvas.draw_circle(head + Vector2(2, -1) * scale, 0.9 * scale, OUTLINE)


static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var result := points.duplicate()
	result.append(points[0])
	return result
