extends TestCase

## 아이템 아이콘(item 113 단계 1): 시트 칸 계산, 그림 열쇠 대응표, 종류별 기본 아이콘, HUD 상태 아이콘.
## 번호와 좌표는 `icons-index.md` 의 표와 같다.

const HUD_SCENE := preload("res://scenes/main/hud_vitals.tscn")


func test_시트_번호는_1부터_284까지다() -> void:
	assert_eq(IconSheet.count(), 284)
	assert_eq(IconSheet.region_of(0), Rect2i(), "0 은 범위 밖")
	assert_eq(IconSheet.region_of(285), Rect2i(), "285 는 범위 밖")
	assert_eq(IconSheet.region_of(-3), Rect2i())


func test_번호가_표의_좌표로_바뀐다() -> void:
	var expected := {
		1: Vector2i(0, 0), 11: Vector2i(320, 0), 12: Vector2i(0, 32), 39: Vector2i(480, 96),
		49: Vector2i(0, 160), 76: Vector2i(352, 192), 102: Vector2i(288, 256),
		103: Vector2i(0, 288), 118: Vector2i(480, 288), 119: Vector2i(0, 320),
		182: Vector2i(480, 416), 213: Vector2i(448, 480), 228: Vector2i(448, 512),
		245: Vector2i(160, 576), 246: Vector2i(0, 608), 257: Vector2i(352, 608),
		258: Vector2i(0, 640), 270: Vector2i(384, 640), 271: Vector2i(0, 672),
		284: Vector2i(416, 672),
	}
	for number: int in expected:
		var region := IconSheet.region_of(number)
		assert_eq(region.position, expected[number], "번호 %d" % number)
		assert_eq(region.size, Vector2i(32, 32))


func test_모든_칸이_시트_안에_있다() -> void:
	var sheet := IconSheet.sheet()
	assert_true(sheet != null, "시트를 못 읽음")
	if sheet == null:
		return
	assert_eq(sheet.get_size(), Vector2(512, 867))
	for number: int in range(1, IconSheet.count() + 1):
		var region := IconSheet.region_of(number)
		assert_true(Rect2i(Vector2i.ZERO, Vector2i(sheet.get_size())).encloses(region),
			"번호 %d 가 시트 밖" % number)


func test_아이콘은_시트를_자른_조각이다() -> void:
	var atlas := IconSheet.texture_of(103) as AtlasTexture
	assert_true(atlas != null, "AtlasTexture 가 아님")
	if atlas == null:
		return
	assert_eq(atlas.atlas, IconSheet.sheet(), "칸마다 파일이 아니라 시트 한 장")
	assert_eq(atlas.region, Rect2(0, 288, 32, 32))
	assert_eq(IconSheet.texture_of(103), atlas, "같은 칸은 한 번만 만든다")
	assert_eq(IconSheet.texture_of(0), null)
	assert_eq(IconSheet.texture_of(285), null)


func test_방_그림은_2배로_키운다() -> void:
	var texture := IconSheet.room_texture_of(103)
	assert_true(texture != null)
	if texture != null:
		assert_eq(texture.get_size(), Vector2(64, 64))
	assert_eq(IconSheet.room_texture_of(0), null)


func test_대응표의_키는_칸_번호를_고른다() -> void:
	assert_eq(ItemIcons.number_of("object/health_potion"), 103)
	assert_eq(ItemIcons.number_of("object/stamina_potion"), 106)
	assert_eq(ItemIcons.number_of("object/silver_coin"), 160)
	assert_eq(ItemIcons.number_of("object/torch"), 129)
	assert_eq(ItemIcons.number_of("object/guard_sword"), 53)
	assert_eq(ItemIcons.number_of("object/leather_cap"), 79)


func test_장신구_아이콘() -> void:
	assert_eq(ItemIcons.number_of("object/brass_ring"), 97)
	assert_eq(ItemIcons.number_of("object/soldiers_ring"), 97)
	assert_eq(ItemIcons.number_of("object/blue_glass_ring"), 98)
	assert_eq(ItemIcons.number_of("object/warden_ring"), 98)
	assert_eq(ItemIcons.number_of("object/prayer_beads"), 100)
	assert_eq(ItemIcons.number_of("object/tooth_cord"), 101)


func test_대응표_값은_모두_시트_번호다() -> void:
	assert_eq(ItemIcons.CELLS.size(), 73, "후보가 있는 템플릿 72(코볼드 굴 보상 넷, 고블린 굴 보상 넷, 찢긴 장부 쪽, 소탕대 게시문 포함) + 시체")
	for key: String in ItemIcons.CELLS:
		var number := Protocol.as_int(ItemIcons.CELLS[key])
		assert_true(number >= 1 and number <= IconSheet.count(), key)
		assert_true(EntitySprites.is_valid_key(key), key)
	for kind: String in ItemIcons.KIND_ICONS:
		var number := Protocol.as_int(ItemIcons.KIND_ICONS[kind])
		assert_true(number >= 1 and number <= IconSheet.count(), kind)


func test_후보가_없는_템플릿은_종류별_기본_아이콘이다() -> void:
	assert_eq(ItemIcons.DEFAULT_KINDS.size(), 36, "후보가 없는 템플릿(첫 장 고정 사물 열하나(작은 상자 포함, 소탕대 게시문 제외), 코볼드 굴 고정 사물 일곱, 고블린 굴 고정 사물 여섯 포함)")
	for key: String in ItemIcons.DEFAULT_KINDS:
		assert_false(ItemIcons.CELLS.has(key), "두 표에 모두 있음: " + key)
	assert_eq(ItemIcons.number_of("object/guard_spear"), ItemIcons.KIND_ICONS[ItemIcons.KIND_WEAPON])
	assert_eq(ItemIcons.number_of("object/cloth_hood"), ItemIcons.KIND_ICONS[ItemIcons.KIND_ARMOR])
	assert_eq(ItemIcons.number_of("object/leather_shoulder_guard"),
		ItemIcons.KIND_ICONS[ItemIcons.KIND_ARMOR])
	assert_eq(ItemIcons.number_of("object/oats"), ItemIcons.KIND_ICONS[ItemIcons.KIND_FOOD])
	assert_eq(ItemIcons.number_of("object/hay_bale"), ItemIcons.KIND_ICONS[ItemIcons.KIND_MATERIAL])
	assert_eq(ItemIcons.number_of("object/saddle"), ItemIcons.KIND_ICONS[ItemIcons.KIND_MISC])


func test_고정_사물과_모르는_키는_아이콘이_없다() -> void:
	assert_eq(ItemIcons.number_of("object/common_well"), 0, "고정 사물은 방 사물 그림")
	assert_eq(ItemIcons.number_of("object/ration_board"), 0)
	assert_eq(ItemIcons.number_of("object/not_in_table"), 0, "표에 없는 키는 지금 그리기")
	assert_eq(ItemIcons.number_of("default/object"), 0)
	assert_eq(ItemIcons.number_of(""), 0)


func test_아이템은_sprite_로_고르고_없으면_template_id_로_고른다() -> void:
	assert_eq(ItemIcons.number_of_item({"sprite": "object/health_potion"}), 103)
	assert_eq(ItemIcons.number_of_item({"template_id": "health_potion"}), 103, "옛 서버")
	assert_eq(ItemIcons.number_of_item(
		{"sprite": "default/object", "template_id": "bread"}), 196, "기본 열쇠면 템플릿")
	assert_eq(ItemIcons.number_of_item({"sprite": "monster/template_small_rat"}), 0)
	assert_eq(ItemIcons.number_of_item({}), 0)


func test_서버가_보낸_icon_을_고정_표보다_먼저_쓴다() -> void:
	assert_eq(ItemIcons.number_of_item({"sprite": "object/health_potion", "icon": 7}), 7)
	assert_eq(ItemIcons.number_of_item({"sprite": "object/health_potion", "icon": 7.0}), 7,
		"JSON 숫자는 float 으로 온다")
	assert_eq(ItemIcons.number_of_item({"sprite": "object/not_in_table", "icon": 284}), 284,
		"표에 없는 아이템도 정의 아이콘")
	assert_eq(ItemIcons.number_of_item({"sprite": "object/common_well", "icon": 1}), 1,
		"고정 사물도 정의에 있으면 그린다")
	assert_eq(ItemIcons.number_of_item({"template_id": "bread", "icon": 103}), 103)


func test_icon_이_없거나_범위_밖이면_고정_표다() -> void:
	assert_eq(ItemIcons.number_of_item({"sprite": "object/health_potion", "icon": null}), 103)
	assert_eq(ItemIcons.number_of_item({"sprite": "object/health_potion", "icon": 0}), 103)
	assert_eq(ItemIcons.number_of_item({"sprite": "object/health_potion", "icon": 285}), 103)
	assert_eq(ItemIcons.number_of_item({"sprite": "object/health_potion", "icon": "7"}), 103,
		"정수가 아니면 무시")
	assert_eq(ItemIcons.number_of_item({"sprite": "object/not_in_table", "icon": -1}), 0)


func test_목록_아이콘은_정의_icon_을_따른다() -> void:
	var rect := ItemIcons.list_icon({"sprite": "object/health_potion", "icon": 7})
	assert_eq(rect.texture, IconSheet.texture_of(7))
	rect.free()


func test_목록_아이콘은_없어도_같은_크기의_칸이다() -> void:
	var potion := ItemIcons.list_icon({"sprite": "object/health_potion"})
	var unknown := ItemIcons.list_icon({"sprite": "object/not_in_table"})
	assert_true(potion.texture != null)
	assert_eq(unknown.texture, null)
	assert_eq(potion.custom_minimum_size, unknown.custom_minimum_size)
	assert_eq(potion.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST, "픽셀 아트는 nearest")
	potion.free()
	unknown.free()


func test_시체는_해골_아이콘이다() -> void:
	assert_eq(ItemIcons.number_of_item({"sprite": "object/corpse", "template_id": null}), 1)


func test_상점_줄은_params_sprite_로_아이콘을_고른다() -> void:
	var line := {"key": "npc.shop.item_plain",
		"params": {"item": {"en": "Health Potion"}, "price": 20, "sprite": "object/health_potion"}}
	assert_eq(ItemIcons.number_of_text(line), 103)
	var sell := {"key": "npc.shop.sell_item", "params": {"sprite": "object/guard_sword"}}
	assert_eq(ItemIcons.number_of_text(sell), 53)
	assert_eq(ItemIcons.number_of_text({"key": "npc.shop.item_plain",
		"params": {"sprite": "default/object"}}), 0, "템플릿 없는 줄은 글자만")
	assert_eq(ItemIcons.number_of_text({"key": "npc.shop.choice.back", "params": {}}), 0)
	assert_eq(ItemIcons.number_of_text("plain text"), 0)


func test_상점_목록의_아이콘_없는_줄은_빈_칸을_받는다() -> void:
	var back := {"index": 8, "text": {"key": "npc.shop.choice.back", "params": {}}}
	var potion := {"index": 101, "text": {"key": "npc.shop.item_plain",
		"params": {"sprite": "object/health_potion"}}}
	var icons := DialogueModal.choice_icons([back, potion])
	assert_eq(icons[0], IconSheet.blank(), "돌아가기 줄은 빈 그림")
	assert_eq(icons[1], IconSheet.texture_of(103))
	assert_eq(icons[0].get_size(), icons[1].get_size(), "같은 폭")
	var plain := DialogueModal.choice_icons([back, back])
	assert_eq(plain, [null, null] as Array[Texture2D], "아이콘 없는 대화는 그대로")


func test_바닥_물건은_아이콘이_있으면_더_크다() -> void:
	assert_eq(RoomPainter.object_size(false), RoomPainter.OBJECT_SIZE)
	assert_eq(RoomPainter.object_size(true), Vector2(RoomPainter.ICON_SIZE, RoomPainter.ICON_SIZE))


func _hud(player: Dictionary) -> HudVitals:
	var state := GameStateStore.new()
	state.player = player
	var translator := TranslatorService.new()
	translator.load_translations()
	var hud: HudVitals = HUD_SCENE.instantiate()
	_notify_ready(hud)
	hud.bind(state, translator)
	return hud


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _visible_statuses(hud: HudVitals) -> Array[String]:
	var names: Array[String] = []
	for status: String in hud._status_icons:
		if hud._status_icons[status].visible:
			names.append(status)
	return names


func test_HUD_상태_아이콘은_지금_있는_상태만_보인다() -> void:
	var calm := _hud({"hp": 50, "max_hp": 50, "stamina": 20, "max_stamina": 20})
	assert_eq(_visible_statuses(calm), [] as Array[String])
	var tired := _hud({"hp": 5, "max_hp": 50, "stamina": 2, "max_stamina": 20,
		"resting": true, "overweight": 1.5})
	assert_eq(_visible_statuses(tired),
		["resting", "overweight", "wounded", "winded"] as Array[String])
	assert_eq(ItemIcons.STATUS_RESTING, 42, "휴식은 모닥불")
	for hud: HudVitals in [calm, tired]:
		hud.free()


func test_묶음_개수는_어두운_바탕에_적는다() -> void:
	var cell := ItemCell.make(Vector2(44, 44))
	ItemCell.add_count(cell, 1)
	assert_eq(cell.get_child_count(), 0, "하나면 달지 않는다")
	ItemCell.add_count(cell, 75)
	var label := cell.get_child(0) as Label
	assert_eq(label.text, "×75")
	var plate := label.get_theme_stylebox("normal") as StyleBoxFlat
	assert_true(plate != null and plate.bg_color.a >= 0.8, "밝은 아이콘 위에서도 읽힌다")
	cell.free()
