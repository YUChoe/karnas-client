extends TestCase

## 던전 인스턴스 표시 기초(item 173 C1, instance-dungeon design 9장·R9.9·R9.10).
## 새 필드가 없는 옛 서버에서도 그대로 동작해야 한다.

const MINIMAP_SCENE := preload("res://scenes/main/minimap.tscn")
## 코볼드 굴 조각이 쓰는 사물. 모두 그림이 있다(C5 에서 새벽빛 기둥까지)
const KOBOLD_PROPS: Array[String] = [
	"prop/bone_pile", "prop/crystal", "prop/mushroom_pillar", "prop/puddle", "prop/rock",
	"prop/sack", "prop/dawn_shaft",
]
## 계약(server-to-client.md "인스턴스 던전", entities.md 거절 키)의 키와 코볼드 굴 문장 키
const CONTRACT_KEYS: Array[String] = [
	"dungeon.entered", "dungeon.resumed", "dungeon.cleared", "dungeon.failed", "dungeon.left",
	"dungeon.tier.0", "dungeon.tier.1", "dungeon.tier.2", "dungeon.tier.3",
	"dungeon.unavailable", "dungeon.in_combat", "dungeon.busy", "dungeon.already_active",
	"dungeon.capacity", "dungeon.offer_not_allowed", "dungeon.offer_not_found",
	"dungeon.offer_insufficient", "dungeon.leave_confirm", "dungeon.not_inside",
	"dungeon.kobold_den.enter", "dungeon.kobold_den.cleared", "dungeon.kobold_den.fade",
	"dungeon.name.kobold_den", "dungeon.position",
	"trap.triggered", "trap.death.self", "trap.death.other",
]

var _translator: TranslatorService = null
var _minimap: Minimap = null


func before_each() -> void:
	if _minimap != null:
		_minimap.free()
		_minimap = null
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")


func _instance_room(index: int = 2) -> Dictionary:
	return {"id": "r-inst", "x": -12, "y": 2, "room_type": "cave", "exits": ["north"],
		"blocked_exits": [], "has_passage": false,
		"instance": {"dungeon_id": "kobold_den", "instance_id": "i1", "index": index,
			"total": 5, "state": "active", "local": [1, 1], "expires_in": 2710}}


func _world_room() -> Dictionary:
	return {"id": "r-altar", "x": -12, "y": 2, "room_type": "ruins", "exits": ["north"],
		"blocked_exits": [], "has_passage": false}


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _open_minimap() -> Minimap:
	_minimap = MINIMAP_SCENE.instantiate()
	_notify_ready(_minimap)
	_minimap.bind(_translator)
	return _minimap


# 필드

func test_instance_가_없거나_null_이면_던전_인스턴스_방이_아니다() -> void:
	assert_false(DungeonView.is_instance_room(_world_room()), "옛 서버")
	var room := _world_room()
	room["instance"] = null
	assert_false(DungeonView.is_instance_room(room), "null")
	assert_eq(DungeonView.instance_of(room), {})
	assert_true(DungeonView.is_instance_room(_instance_room()))
	assert_eq(DungeonView.instance_of(_instance_room()).get("total"), 5)


func test_player_dungeon_은_없거나_null_이면_빈_요약이다() -> void:
	assert_eq(DungeonView.active_of({"id": "me"}), {})
	assert_eq(DungeonView.active_of({"id": "me", "dungeon": null}), {})
	var summary := {"dungeon_id": "kobold_den", "instance_id": "i1"}
	assert_eq(DungeonView.active_of({"id": "me", "dungeon": summary}), summary)


func test_위치는_던전_이름과_방_순서다() -> void:
	assert_eq(DungeonView.position_value(_world_room()), {})
	var named := _instance_room(4)
	var instance := DungeonView.instance_of(named)
	instance["name"] = {"en": "Den", "ko": "굴"}
	assert_eq(_translator.render(DungeonView.position_value(named)), "굴 · 방 4/5",
		"서버가 실은 이름이 먼저다")
	assert_eq(_translator.render(DungeonView.position_value(_instance_room(3))),
		"코볼드 굴 · 방 3/5")
	_translator.set_locale("en")
	assert_eq(_translator.render(DungeonView.position_value(_instance_room(3))),
		"Kobold Den · Room 3/5")


# 이벤트

func test_입장_알림은_서버가_실은_이름으로_보인다() -> void:
	var state := GameStateStore.new()
	state.apply_event({"type": "event", "category": "system", "message": {
		"key": "dungeon.entered", "params": {"dungeon_id": "kobold_den",
			"dungeon": {"en": "Kobold Den", "ko": "코볼드 굴"}, "instance_id": "i1",
			"tier": 1, "total": 5}}})
	state.apply_event({"type": "event", "category": "system", "message": {
		"key": "dungeon.failed", "params": {"instance_id": "i1", "dungeon_id": "kobold_den",
			"reason": "abandon"}}})
	assert_eq(state.event_log.size(), 2)
	var entered := Protocol.as_dict(state.event_log[0])
	assert_eq(_translator.render(Protocol.as_dict(entered.get("message"))),
		"코볼드 굴에 들어섰습니다.")
	var failed := Protocol.as_dict(state.event_log[1])
	assert_eq(_translator.render(Protocol.as_dict(failed.get("message"))),
		"굴을 그만두고 돌상 앞으로 물러났습니다. 바친 물건은 돌아오지 않습니다.", "사유별 문구(C4)")
	_translator.set_locale("en")
	assert_eq(_translator.render(Protocol.as_dict(entered.get("message"))),
		"You enter the Kobold Den.")
	state.free()


func test_계약의_이벤트와_거절_키가_ko_en_에_있다() -> void:
	for key: String in CONTRACT_KEYS:
		for locale: String in ["en", "ko"]:
			_translator.set_locale(locale)
			assert_ne(_translator.t(key), key, "%s %s" % [key, locale])


# 지도 기억과 도착 줄

func test_던전_인스턴스_방은_도착_줄에_좌표_대신_던전_위치를_쓴다() -> void:
	var line := ActionLog.arrival_line("move", "north", _instance_room(2))
	var position: Dictionary = Protocol.as_dict(Protocol.as_dict(line.get("params")).get("position"))
	assert_eq(position.get("key"), DungeonView.POSITION_KEY)
	assert_contains(_translator.render(line), "코볼드 굴 · 방 2/5")
	var world := ActionLog.arrival_line("move", "north", _world_room())
	assert_contains(_translator.render(world), "(-12, 2)", "일반 방은 그대로 좌표")


func test_던전_인스턴스_방은_지도_기억에_쓰지_않는다() -> void:
	var minimap := _open_minimap()
	# 계약: 던전 인스턴스 방이면 nearby_rooms 는 빈 배열, nearby_radius 는 null 이다
	minimap.show_room(_instance_room(), [], null, "day")
	assert_eq(minimap.memory().size(), 0, "제단 방 좌표로 가려 온 던전 방")
	assert_false(minimap.visible, "던전 방에서는 미니맵·좌표·지도 버튼을 숨긴다(R9.4)")
	minimap.show_room(_world_room(), [_world_room()], 2, "day")
	assert_true(minimap.visible, "세계로 나오면 다시 보인다")
	assert_eq(minimap.memory().size(), 1, "세계로 나오면 다시 기억한다")
	assert_eq(minimap.memory().get_cell(Vector2i(-12, 2)).get("terrain"), "ruins",
		"제단 방 칸은 세계 지형이다")
	minimap.show_room(_instance_room(), [], null, "day")
	assert_eq(minimap.memory().get_cell(Vector2i(-12, 2)).get("terrain"), "ruins",
		"다시 들어가도 덮지 않는다")


# 코볼드 굴 기본 표시

func test_코볼드_넷은_고유_색의_작은_사람형이고_우두머리가_더_크다() -> void:
	var shapes := {
		"template_kobold_scavenger": EntitySprites.SHAPE_KOBOLD_SCAVENGER,
		"template_kobold_slinger": EntitySprites.SHAPE_KOBOLD_SLINGER,
		"template_kobold_trapper": EntitySprites.SHAPE_KOBOLD_TRAPPER,
	}
	var small := RoomPainter.actor_size(EntitySprites.SHAPE_KOBOLD)
	var chief := RoomPainter.actor_size(EntitySprites.SHAPE_KOBOLD_CHIEF)
	for template: String in shapes:
		var kobold := {"kind": "monster", "disposition": "hostile", "faction_id": "kobolds",
			"sprite": "monster/" + template}
		var shape := EntitySprites.shape_of(kobold)
		assert_eq(shape, shapes[template], template)
		assert_true(EntitySprites.is_armed(kobold), template + " 적대면 무기 표식")
		assert_true(RoomPainter.SHAPE_COLOURS.has(shape), template)
		assert_eq(RoomPainter.actor_size(shape), small, template)
	var boss := {"kind": "monster", "disposition": "hostile",
		"sprite": "monster/template_kobold_chieftain"}
	assert_eq(EntitySprites.shape_of(boss), EntitySprites.SHAPE_KOBOLD_CHIEF)
	assert_true(RoomPainter.SHAPE_COLOURS.has(EntitySprites.SHAPE_KOBOLD))
	assert_true(RoomPainter.SHAPE_COLOURS.has(EntitySprites.SHAPE_KOBOLD_CHIEF))
	assert_true(small.y < RoomPainter.actor_size(EntitySprites.SHAPE_SMALL_PERSON).y)
	assert_true(chief.y > small.y)
	assert_true(chief.y < RoomPainter.ACTOR_HEIGHT)


func test_동굴_벽과_바닥과_사물은_그림으로_그린다() -> void:
	assert_true(WallSets.has_set("cave"))
	assert_eq(KenneyArt.floor_ref("cave"), "den/caveFloor")
	for key: String in KOBOLD_PROPS:
		var entry := KenneyArt.prop_entry(key)
		assert_false(entry.is_empty(), key)
		assert_true(KenneyArt.texture_of(entry.get("ref"), "s") != null, key)
	var layout := RoomLayout.parse({
		"version": 1, "size": [9, 9], "floor": "cave",
		"walls": {"style": "cave", "front": "low"},
		"exits": {"north": [4, 8]}, "blocked": [], "passage": null, "entry": [4, 4], "props": [],
	})
	assert_true(WallSets.back_pieces(layout) != null)
	assert_true(WallSets.front_pieces(layout) != null)
	for piece: Variant in Protocol.as_array(WallSets.back_pieces(layout)):
		var ref := Protocol.as_string(Protocol.as_dict(piece).get("ref"))
		assert_true(KenneyArt.texture_of(ref, "s") != null, ref)
