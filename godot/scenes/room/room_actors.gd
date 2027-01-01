class_name RoomActors
extends RefCounted

## 아이소 방에 그릴 엔티티 항목(`RoomView`). 그림 열쇠, 스킨 색, 외형 모습을 한 번에 정한다.
##
## 플레이어는 외형(`look`)으로 그리므로 옷 색이 몸 색을 대신한다. 그래서 묶음은 발밑 고리
## (나 `RoomPainter.SELF_RING`, 다른 플레이어 `PLAYER_RING`)와 이름표 색으로 가른다
## (spec.client.char-appearance requirements C3.4). NPC·몬스터는 지금 도형과 묶음 색 그대로다.

const PLAYER_RING := Color(0.39, 0.71, 0.96, 0.8)
## 스킨 이름 색이 없을 때 플레이어 이름표 색
const SELF_LABEL := Color("f6dc8c")
const PLAYER_LABEL := Color("a9d4fa")


## 엔티티 하나. 장비 가림은 엔티티의 `gear_look` 이다(나도 `player_state` 에서 옮긴 것)
## layout: 지금 방 배치. 고정 사물 그림(`ObjectArt`)이 같은 칸 장식과 겹치는지 본다
static func build(
	entity: Dictionary, cell: Variant, zone: String, stack: int, translator: TranslatorService,
	layout: RoomLayout = null
) -> Dictionary:
	var name := ""
	if translator != null:
		name = Appearance.display_name(entity, translator.pick(entity.get("name")), translator)
		name = MonsterPacks.suffixed(name, entity)
	var sprite := EntitySprites.resolve(entity)
	var is_me := Protocol.as_bool(entity.get("is_me"))
	var texture := EntitySprites.texture_of(sprite)
	var figure: Dictionary = {}
	if zone == EntityGroups.PLAYERS and texture == null:
		figure = LookLayers.of_entity(entity)
	var colour: Variant = Appearance.name_colour(entity)
	if colour == null and not figure.is_empty():
		colour = SELF_LABEL if is_me else PLAYER_LABEL
	var actor := {
		"id": Protocol.as_string(entity.get("id")), "cell": cell, "zone": zone, "name": name,
		"resting": Protocol.as_bool(entity.get("resting")), "is_me": is_me,
		"stack": stack, "light": RoomLight.held_by(entity), "colour": colour, "tint": Appearance.tint(entity),
		# 그림 열쇠와 그 그림. 그림이 없으면 null 이고 자리표시자 도형으로 그린다
		"sprite": sprite, "shape": EntitySprites.shape_of(entity), "armed": EntitySprites.is_armed(entity),
		"texture": texture, "figure": figure,
		# 미리 구운 NPC 그림(`NpcSheet`)이 있으면 참. 도형이나 플레이어 표시(고리·이름표 색)를 쓰지 않는다
		"sheet": texture != null and Protocol.as_string(entity.get("kind")) == ActionRules.KIND_MONSTER,
		"icon": IconSheet.room_texture_of(ItemIcons.number_of_item(entity)) if zone == EntityGroups.OBJECTS else null,
	}
	if zone == EntityGroups.OBJECTS:
		_apply_object_art(actor, ObjectArt.art_of(entity, cell, layout), stack)
	elif Protocol.as_bool(actor.get("sheet")) and cell is Vector2i:
		_apply_pose(actor, entity, cell, layout)
		actor["stand_row"] = NpcFacing.row_of(cell, layout, Protocol.as_string(entity.get("facing")))
	return actor


## 서버가 보낸 자세(`pose`)의 미리 구운 자세 그림과 가구 자리. 모르는 자세나 그림이 없으면 아무것도 달지 않는다(선 그림)
static func _apply_pose(actor: Dictionary, entity: Dictionary, cell: Vector2i, layout: RoomLayout) -> void:
	var sprite := Protocol.as_string(actor.get("sprite"))
	var pose := NpcPoses.pose_of(entity, sprite)
	if pose.is_empty():
		return
	var texture := EntitySprites.texture_of(sprite, {sprite: NpcPoses.path_of(sprite, pose)})
	if texture == null:
		return
	actor["pose"] = pose
	actor["pose_texture"] = texture
	actor["seat"] = NpcPoses.seat_of(pose, cell, layout, Protocol.as_string(entity.get("seat")))


## 생물이 지금 그려지는 발 자리: 걷는 중이면 보간한 자리, 자세가 있는 NPC 는 칸 발 자리에 가구 자리(화면 px)를 더한다.
## 고리·이름표·누름이 모두 이 자리를 따른다
static func posed_foot(actor: Dictionary, cell: Vector2i, walks: WalkAnimator) -> Vector2:
	var id := Protocol.as_string(actor.get("id"))
	var foot := walks.position_of(id, IsoGrid.cell_to_local(cell))
	if walks.is_walking(id) or not actor.has("pose"):
		return foot
	var offset: Variant = Protocol.as_dict(actor.get("seat")).get("offset")
	if offset is Vector2:
		var shift: Vector2 = offset
		return foot + shift
	return foot


## 고정 사물 그림. 방 사물 그림이 있으면 `prop` 으로 그리고(`RoomView` 가 장식처럼 그린다),
## 같은 칸 장식이 보여 주면 빈 그림으로 둔다(이름표·누름 영역은 그대로). 둘 다 `bounds` 에 그림 사물을 둔다.
## 들 수 있는 물건(`loose`)은 같은 칸의 몇 번째인지(stack)만큼 바닥 물건 자리(`RoomPainter.object_foot`)로 민다
static func _apply_object_art(actor: Dictionary, art: Dictionary, stack: int = 0) -> void:
	if art.has("sprite"):
		if Protocol.as_bool(art.get("loose")) and art.get("cell") is Vector2i:
			var cell: Vector2i = art.get("cell")
			art["offset"] = RoomPainter.object_foot(cell, stack) - IsoGrid.cell_to_local(cell)
		actor["prop"] = art
		actor["bounds"] = art
	elif Protocol.as_bool(art.get("covered")):
		actor["texture"] = IconSheet.blank()
		actor["icon"] = null
		# 누름 영역과 이름표는 가린 장식의 그림 크기로 잡는다(`PropBounds`)
		actor["bounds"] = art.get("cover")


## 발밑 고리 색. 없으면 null(나는 `RoomView` 가 따로 그린다)
static func ring_of(actor: Dictionary) -> Variant:
	if Protocol.as_bool(actor.get("is_me")) or Protocol.as_dict(actor.get("figure")).is_empty():
		return null
	return PLAYER_RING


## 발밑 고리들. 나는 금색, 선택은 노란색, 그 밖의 플레이어는 `ring_of`. 서버 접근의 대상(`approach_id`)은
## 그 바깥에 접근 고리를 더한다
static func draw_rings(canvas: CanvasItem, actor: Dictionary, foot: Vector2, selected_id: String, approach_id: String) -> void:
	var id := Protocol.as_string(actor.get("id"))
	if Protocol.as_bool(actor.get("is_me")):
		RoomPainter.draw_ring(canvas, foot, RoomPainter.SELF_RING)
	if id == selected_id:
		RoomPainter.draw_ring(canvas, foot, RoomPainter.SELECT_RING)
	elif ring_of(actor) is Color:
		RoomPainter.draw_ring(canvas, foot, ring_of(actor))
	if not approach_id.is_empty() and id == approach_id:
		RoomPainter.draw_approach(canvas, foot)


## 장식물·덩어리 경계 벽과 엔티티를 깊이 순서로 섞어 그린다. foot: 항목 → 지금 그려지는 발 자리
static func draw_all(
	canvas: CanvasItem, actors: Array[Dictionary], foot: Callable, walls: Array[Dictionary], layout: RoomLayout,
	looks: Look3DSprites, walks: WalkAnimator
) -> void:
	var boxes: Array[Dictionary] = []
	for actor: Dictionary in actors:
		var body := RoomPainter.actor_size(actor.get("shape"))
		var at: Vector2 = foot.call(actor)
		boxes.append({"cell": actor.get("cell"), "rect": Rect2(at - Vector2(body.x * 0.5, body.y), body)})
	var items: Array[Dictionary] = RoomArt.fade_walls(walls, boxes)
	for prop: Dictionary in RoomArt.sorted_props(layout):
		items.append({"prop": prop, "cell": prop.get("cell"), "zone": "", "stack": 0})
	items.append_array(actors)
	items.sort_custom(RoomPainter.draws_before)

	for item: Dictionary in items:
		var cell: Vector2i = item.get("cell")
		var texture: Texture2D = item.get("texture")
		var icon: Texture2D = item.get("icon")
		if item.has("wall"):
			RoomArt.draw_sorted_wall(canvas, item)
		elif item.has("prop"):
			RoomPainter.draw_prop(canvas, Protocol.as_dict(item.get("prop")))
		elif Protocol.as_string(item.get("zone")) == EntityGroups.OBJECTS:
			RoomPainter.draw_object(canvas, cell, Protocol.as_int(item.get("stack")), texture, icon)
		else:
			draw(canvas, item, foot.call(item), walks.bob_of(Protocol.as_string(item.get("id"))), looks, walks)


## 엔티티를 그린다. 외형이 있으면 3D 굽기 그림(굽기 전·자산 없음이면 외형 도형), 미리 구운 NPC 그림이 있으면 그 칸,
## 아니면 `RoomPainter.draw_actor`
## looks: 외형 그리기(`Look3DSprites`). 없으면 도형을 바로 그린다. walks: 걷기·방향(`WalkAnimator`)
static func draw(
	canvas: CanvasItem, actor: Dictionary, foot: Vector2, lift: float, looks: Look3DSprites = null,
	walks: WalkAnimator = null
) -> void:
	var figure := Protocol.as_dict(actor.get("figure"))
	if Protocol.as_bool(actor.get("sheet")) and actor.get("texture") is Texture2D:
		var pose := pose_of(actor, walks)
		var clock := Time.get_ticks_msec() / 1000.0
		if actor.get("pose_texture") is Texture2D and Protocol.as_string(pose.get("role")) != "walk":
			var posed: Texture2D = actor["pose_texture"]
			var name := Protocol.as_string(actor.get("pose"))
			NpcPoses.draw(canvas, foot, posed, name, Protocol.as_dict(actor.get("seat")),
				NpcPoses.frame_at(name, clock, Protocol.as_float(pose.get("phase"))))
			if looks != null:
				looks.note_drawn()
			return
		var sheet: Texture2D = actor["texture"]
		NpcSheet.draw(canvas, foot, sheet, Look3DBaker.ROOM, Protocol.as_int(pose.get("row")),
			NpcSheet.frame_of(clock, Protocol.as_float(pose.get("phase"))))
		if looks != null:
			looks.note_drawn()
		return
	if not figure.is_empty() and looks != null:
		looks.draw(canvas, foot, figure, pose_of(actor, walks), lift, Color.WHITE, false, IsoCamera.SCALE)
		return
	if not figure.is_empty():
		FigurePainter.draw(canvas, foot, figure, Protocol.as_bool(actor.get("resting")), lift, Color.WHITE, false)
		return
	RoomPainter.draw_actor(canvas, foot,
		RoomPainter.zone_colour(Protocol.as_string(actor.get("zone")), Protocol.as_bool(actor.get("is_me"))),
		Protocol.as_bool(actor.get("resting")), lift, actor.get("texture"), actor.get("tint", Color.WHITE),
		Protocol.as_string(actor.get("shape")), Protocol.as_bool(actor.get("armed")))


## 3D 외형의 장면: 방향은 마지막 걸음(from → to, 없으면 선 NPC 는 `NpcFacing`, 그 밖은 남서), 걷는 중이면 걷기, 쉬면 쉬기, 아니면 서기
static func pose_of(actor: Dictionary, walks: WalkAnimator) -> Dictionary:
	var id := Protocol.as_string(actor.get("id"))
	var role := "idle"
	if walks != null and walks.is_walking(id):
		role = "walk"
	elif Protocol.as_bool(actor.get("resting")):
		role = "rest"
	var facing := walks.facing_of(id) if walks != null else Vector2.ZERO
	var stand := Protocol.as_int(actor.get("stand_row"), Look3DStudio.SOUTH_WEST)
	return {
		"set": Look3DBaker.ROOM, "row": Look3DStudio.diagonal_of(facing, stand), "role": role,
		"phase": float(posmod(hash(id), 1000)) / 1000.0,
	}


## 이름표를 둘 높이(발에서 머리 위). 3D 외형 인물과 미리 구운 NPC 그림은 `Look3DSprites.HEIGHT`, 그 밖은 도형 크기
static func height_of(actor: Dictionary, looks: Look3DSprites = null) -> float:
	if actor.has("pose"):
		var spec := NpcPoses.spec_of(Protocol.as_string(actor.get("pose")))
		return Protocol.as_float(spec.get("height")) + Protocol.as_float(Protocol.as_dict(actor.get("seat")).get("lift"))
	if Protocol.as_bool(actor.get("sheet")):
		return Look3DSprites.HEIGHT
	if looks != null and looks.enabled and not Protocol.as_dict(actor.get("figure")).is_empty():
		return Look3DSprites.HEIGHT
	return RoomPainter.actor_size(actor.get("shape")).y


## 누름 영역. 사물은 바닥 물건 상자(`RoomPainter.object_box`), 그 밖은 도형 크기다. 그림 사물(`PropBounds`)이면
## 그림의 불투명한 사각형을 더한다. pad: 상자 둘레 여유(그림 사각형에는 더하지 않는다)
static func hit_box(actor: Dictionary, foot: Vector2, pad: float) -> Rect2:
	var size := actor_box_size(actor)
	var box := Rect2(foot - Vector2(size.x * 0.5, size.y), size).grow(pad)
	var art := PropBounds.of_actor(actor)
	return box.merge(art) if art.has_area() else box


## 이름표 높이. 그림 사물은 그림 꼭대기 위, 그 밖의 사물은 상자 위, 생물은 `height_of`
static func label_height(actor: Dictionary, foot: Vector2, looks: Look3DSprites = null) -> float:
	var art := PropBounds.of_actor(actor)
	if art.has_area():
		return foot.y - art.position.y + 4.0
	if Protocol.as_string(actor.get("zone")) == EntityGroups.OBJECTS:
		return RoomPainter.object_size(actor.get("icon") != null).y + 4.0
	return height_of(actor, looks)


static func actor_box_size(actor: Dictionary) -> Vector2:
	if Protocol.as_string(actor.get("zone")) == EntityGroups.OBJECTS:
		return RoomPainter.object_size(actor.get("icon") != null)
	if actor.has("pose"):
		var box: Variant = NpcPoses.spec_of(Protocol.as_string(actor.get("pose"))).get("box")
		if box is Vector2:
			var size: Vector2 = box
			return size + Vector2(0, Protocol.as_float(Protocol.as_dict(actor.get("seat")).get("lift")))
	return RoomPainter.actor_size(actor.get("shape"))
