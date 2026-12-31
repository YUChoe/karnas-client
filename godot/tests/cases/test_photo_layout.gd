extends TestCase

const LAYOUT := preload("res://scripts/photo/photo_layout.gd")
const FIGURE := preload("res://scenes/photo/photo_figure.gd")


static func _base() -> Dictionary:
	# 실제 메시지처럼 JSON 을 거친 값(수는 실수)으로 만든다
	return JSON.parse_string(JSON.stringify({
		"type": "room_info", "self_cell": [4, 2], "time_of_day": "day",
		"room": {"id": "r", "layout": {"blocked": [[0, 0], [3, 3], [4, 3], [5, 3], [3, 4], [5, 4], [3, 5], [4, 5], [5, 5]],
			"props": [{"id": "f", "sprite": "prop/fountain", "cell": [4, 4], "blocks": true},
				{"id": "b", "sprite": "prop/bench_s", "cell": [1, 7], "blocks": true}]}},
		"entities": [
			{"id": "monster/a", "kind": "monster", "name": {"ko": "가", "en": "A"}, "cell": [1, 1], "pose": "sit", "pack_id": "p"},
			{"id": "object/o", "kind": "object", "name": {"ko": "물건", "en": "Thing"}, "cell": [2, 2]}],
	}))


static func _entity(info: Dictionary, id: String) -> Dictionary:
	for value: Variant in Protocol.as_array(info["entities"]):
		if Protocol.as_dict(value).get("id") == id:
			return value
	return {}


func test_빈_배치는_기록한_방을_바꾸지_않는다() -> void:
	assert_eq(LAYOUT.room_info(_base(), LAYOUT.empty("s", {}), "me"), _base())


func test_옮기고_이름을_바꾸고_더하고_뺀다() -> void:
	var layout := LAYOUT.empty("s", {})
	LAYOUT.edit_of(layout, "monster/a").merge({"cell": [6, 6], "name": {"ko": "나", "en": "B"}})
	LAYOUT.edit_of(layout, "me")["cell"] = [5, 1]
	LAYOUT.remove(layout, "object/o")
	Protocol.as_array(layout["added"]).append({"id": LAYOUT.new_id([], "player"), "kind": "player", "cell": [7, 7]})
	layout["time"] = "night"

	var info := LAYOUT.room_info(_base(), layout, "me")

	assert_eq(info["self_cell"], [5, 1])
	assert_eq(info["time_of_day"], "night")
	var moved := _entity(info, "monster/a")
	assert_eq(moved["cell"], [6, 6])
	assert_eq(Protocol.as_dict(moved["name"])["ko"], "나")
	assert_false(moved.has("pose"), "옮긴 NPC 는 앉은 자세를 버린다")
	assert_eq(_entity(info, "object/o"), {})
	assert_eq(_entity(info, "added/player/1")["cell"], [7, 7])

	LAYOUT.remove(layout, "added/player/1")
	assert_eq(layout["added"], [], "더한 것을 빼면 더한 목록에서 지운다")


func test_이름표를_숨겨도_조작_창의_이름은_남는다() -> void:
	var layout := LAYOUT.empty("s", {})
	layout["hide"] = [LAYOUT.HIDE_NAMES]
	var info := LAYOUT.room_info(_base(), layout, "me")
	var hidden := _entity(info, "monster/a")
	assert_eq(hidden["name"], {"ko": "", "en": ""})
	assert_eq(Protocol.as_dict(hidden[LAYOUT.SHOWN_NAME])["ko"], "가")
	assert_eq(Protocol.as_dict(_entity(info, "object/o")["name"])["ko"], "물건")
	assert_eq(LAYOUT.player({"id": "me", "display_name": "Me"}, layout, "ko")["display_name"], "")


func test_여러_칸_장식을_옮기면_막힌_칸도_옮긴다() -> void:
	var layout := LAYOUT.empty("s", {})
	LAYOUT.prop_edit_of(layout, "f")["cell"] = [6, 6]
	LAYOUT.remove_prop(layout, "b")
	var info := LAYOUT.room_info(_base(), layout, "me")
	var parsed := Protocol.as_dict(Protocol.as_dict(info["room"])["layout"])
	var blocked := Protocol.as_array(parsed["blocked"])
	assert_true(blocked.has([0.0, 0.0]))
	assert_false(blocked.has([3.0, 3.0]))
	assert_true(blocked.has([7.0, 7.0]))
	assert_eq(Protocol.as_array(parsed["props"]).size(), 1)


func test_파일에서_읽은_배치의_빠진_칸을_채운다() -> void:
	var layout := LAYOUT.complete({"scene": "s", "props": {"removed": ["b"]}})
	assert_eq(layout["hide"], [])
	assert_eq(Protocol.as_dict(layout["props"]), {"removed": ["b"], "edit": {}, "added": []})


func test_옷을_입히고_벗긴다() -> void:
	var catalog := {"bare": {"legs": "legs_torn", "legs_c": "c0"},
		"outfits": {"legs": [{"look": {"legs": "legs_x", "legs_c": "c1"}}, {"gear": "metal"}]}}
	var worn := FIGURE.dressed(catalog, "legs", 1, {"legs": "legs_torn", "legs_c": "c0"}, {})
	assert_eq(worn, {"look": {"legs": "legs_x", "legs_c": "c1"}, "gear_look": {}})
	assert_eq(FIGURE.worn_index(catalog, "legs", Protocol.as_dict(worn["look"]), {}), 1)
	worn = FIGURE.dressed(catalog, "legs", 2, Protocol.as_dict(worn["look"]), {})
	assert_eq(worn, {"look": {"legs": "legs_torn", "legs_c": "c0"}, "gear_look": {"legs": "metal"}})
	assert_eq(FIGURE.worn_index(catalog, "legs", Protocol.as_dict(worn["look"]), Protocol.as_dict(worn["gear_look"])), 2)
	assert_eq(FIGURE.dressed(catalog, "legs", 0, Protocol.as_dict(worn["look"]), {"legs": "metal"})["gear_look"], {})
