extends TestCase

## 그린 초상화 고르기: 표와 그림, 값과 요청, 서버가 알릴 때만 보이는 칸, 얼굴 자리.

const ModalCase := preload("res://tests/cases/test_look_modal.gd")
const LooksCase := preload("res://tests/cases/test_looks.gd")

var _case: ModalCase = null


func before_each() -> void:
	# 앞 시험의 노드는 그 시험의 `before_each` 가 치운다
	if _case == null:
		_case = ModalCase.new()
	_case.before_each()


func _features(names: Array) -> void:
	_case._state.apply_welcome({"features": names})


func _player(fields: Dictionary, seq: int = 0) -> void:
	var player := {"id": "me", "display_name": "Rowan", "look": LooksCase.LOOK, "look_confirmed": true, "look_free": false}
	player.merge(fields, true)
	var message := {"type": "player_state", "player": player}
	if seq > 0:
		message["seq"] = seq
	_case._receive(message)


func _open_tailor() -> void:
	_case._tailor({"kind": "look", "max_length": 0, "cost_per_item": {"silver": 15}})


func _params() -> Dictionary:
	return Protocol.as_dict(_case._last_action().get("params"))


func _tile(id: String) -> Button:
	return _case._modal.find_child("LookPortrait_" + id, true, false) as Button


func test_표의_그림이_모두_있다() -> void:
	assert_eq(Portraits.table().size(), 38)
	for id: String in Portraits.table():
		assert_true(ResourceLoader.exists(Portraits.IMAGE_DIR + id + ".webp"), id)
		for edge: float in [46.0, 128.0]:
			var box := Portraits.region(id, edge)
			assert_true(Rect2(0, 0, 256, 256).encloses(box) and is_equal_approx(box.size.x, box.size.y), id)


func test_체형에_맞는_그림이_앞이고_넷은_두_체형에서_앞이다() -> void:
	var men := Portraits.ordered("body_1")
	var women := Portraits.ordered("body_2")
	assert_eq(men.size(), 38)
	assert_eq(women.size(), 38)
	assert_eq(men.find("f_01"), 20, "남자 16장과 두 체형 4장 다음")
	assert_eq(men[0], "m_01", "그 체형에만 맞는 그림이 맨 앞")
	assert_eq(women[0], "f_01")
	assert_eq(women.find("m_01"), 22)
	for id: String in ["f_13", "f_15", "f_16", "f_18"]:
		assert_true(men.find(id) >= 16 and men.find(id) < 20, id)
		assert_true(women.find(id) >= 18 and women.find(id) < 22, id)


func test_서버가_알리지_않으면_칸이_없고_보내지도_않는다() -> void:
	_player({"portrait": "f_01"})
	_open_tailor()
	assert_eq(_tile("f_01"), null)
	assert_eq(_case._modal.find_child("LookTab_portrait", true, false), null)
	_case._modal.edit().set_value("hair", "hair_bun")
	_case._modal.submit(false)
	assert_false(_params().has("portrait"))
	assert_eq(_params()["expected_cost"], 15)


func test_재단사에게서_고르면_한_항목으로_세고_내_얼굴로_되돌린다() -> void:
	_features(["portraits"])
	_player({})
	_open_tailor()
	_case._modal.show_tab("portrait")
	_tile("m_03").pressed.emit()
	assert_true(_tile("m_03").button_pressed)
	assert_false(_tile("own").button_pressed)
	_case._modal.edit().set_value("hair", "hair_bun")
	_case._modal.submit(false)
	var sent: Dictionary = _case._last_action()
	assert_eq(_params()["portrait"], "m_03")
	assert_eq(_params()["expected_cost"], 30)
	_player({"portrait": "m_03"}, Protocol.as_int(sent.get("seq")))
	assert_false(_case._modal.is_active())
	_case._tailor(null)
	_open_tailor()
	assert_true(_tile("m_03").button_pressed, "고른 그림에서 시작한다")
	_tile("own").pressed.emit()
	_case._modal.submit(false)
	sent = _case._last_action()
	assert_true(_params().has("portrait"))
	assert_eq(_params()["portrait"], null)
	assert_eq(_params()["expected_cost"], 15)


func test_만들기에서_고르고_그대로는_보내지_않는다() -> void:
	_features(["portraits"])
	_player({"look_confirmed": false, "look_free": true})
	assert_eq(_case._modal.mode(), LookEdit.Mode.CREATE)
	_tile("f_05").pressed.emit()
	assert_false(_case._modal.edit().params(true).has("portrait"))
	_case._modal.submit(false)
	assert_eq(_params()["portrait"], "f_05")
	assert_eq(_params()["expected_cost"], 0)


func test_서버가_모르는_그림이라고_하면_처음_것으로_돌린다() -> void:
	_features(["portraits"])
	_player({"portrait": "f_01"})
	_open_tailor()
	_tile("f_02").pressed.emit()
	_case._modal.submit(false)
	_case._receive({"type": "action_rejected", "seq": _case._last_action().get("seq"), "verb": "look_set",
		"reason_code": "INVALID_LOOK", "message": {"key": "look.reject.invalid", "params": {"key": "portrait"}}})
	assert_eq(_case._modal.edit().portrait, "f_01")


func test_얼굴_자리() -> void:
	var entity := {"kind": "player", "look": LooksCase.LOOK, "portrait": "f_01"}
	assert_eq(Faces.face_of(entity), {Faces.PORTRAIT: "f_01"})
	for value: Variant in [null, "", "f_99"]:
		entity["portrait"] = value
		assert_false(Faces.face_of(entity).has(Faces.PORTRAIT), "없거나 모르는 id 는 외형의 얼굴")
		assert_false(Faces.face_of(entity).is_empty())
	assert_eq(EntityGroups.self_entity({"id": "me", "portrait": "m_01"}).get("portrait"), "m_01")
	assert_false(EntityGroups.self_entity({"id": "me"}).has("portrait"))
