extends TestCase

## 어둠과 빛의 순수 규칙(`RoomLight`)과 든 횃불의 그림 열쇠.

const LayoutCase := preload("res://tests/cases/test_room_layout.gd")


func _fire(pos: Vector2, radius: float = 3.0) -> Dictionary:
	return RoomLight.light(pos, radius, RoomLight.FIRE, 1.0)


func test_방의_밝기_값과_낮밤() -> void:
	assert_eq(RoomLight.darkness("dark", false), 1.0)
	assert_eq(RoomLight.darkness("dark", true), 1.0)
	assert_eq(RoomLight.darkness("sky", false), 0.0)
	assert_eq(RoomLight.darkness("sky", true), 1.0)
	assert_eq(RoomLight.darkness("lit", true), 0.0)
	assert_eq(RoomLight.darkness("", true), 0.0, "값이 없으면 밝다")
	assert_eq(RoomLight.darkness("foggy", true), 0.0, "모르는 값이면 밝다")


func test_빛은_가운데가_온전하고_가장자리에서_끝난다() -> void:
	var at := Vector2(100, 100)
	assert_eq(RoomLight.at([_fire(at)], at), 1.0)
	assert_eq(RoomLight.at([_fire(at)], at + Vector2(3.0 * IsoGrid.TILE_W, 0)), 0.0)
	var middle := RoomLight.at([_fire(at)], at + Vector2(1.5 * IsoGrid.TILE_W, 0))
	assert_true(middle > 0.0 and middle < 1.0)
	assert_eq(RoomLight.at([], at), 0.0)


func test_겹친_빛은_밝아지지만_1_을_넘지_않는다() -> void:
	var at := Vector2(100, 100)
	var point := at + Vector2(1.4 * IsoGrid.TILE_W, 0)
	var one := RoomLight.at([_fire(at)], point)
	var two := RoomLight.at([_fire(at), _fire(at)], point)
	assert_true(two > one and two <= 1.0)


func test_빛이_너무_많으면_가까운_것만_남긴다() -> void:
	var lights: Array[Dictionary] = []
	for i: int in 40:
		lights.append(_fire(Vector2((40 - i) * 10.0, 0)))
	var kept := RoomLight.nearest(lights, Vector2.ZERO)
	assert_eq(kept.size(), RoomLight.MAX_LIGHTS)
	for light: Dictionary in kept:
		var pos: Vector2 = light.get("pos")
		assert_true(pos.x <= RoomLight.MAX_LIGHTS * 10.0)
	assert_eq(lights.size(), 40, "받은 목록은 그대로다")


func test_든_빛의_반경을_자르고_모르는_종류도_읽는다() -> void:
	assert_eq(RoomLight.held_by({}), {})
	assert_eq(RoomLight.held_by({"light": null}), {})
	assert_eq(RoomLight.held_by({"light": "torch"}), {})
	assert_eq(RoomLight.held_by({"light": {"kind": "torch", "radius": 2}}), {"radius": 2.0})
	assert_eq(RoomLight.held_by({"light": {"kind": "lantern", "radius": 99}}), {"radius": 6.0})
	assert_eq(RoomLight.held_by({"light": {"kind": "torch", "radius": -1}}), {"radius": 0.0})


func test_불_켜진_사물만_빛을_낸다() -> void:
	var doc := LayoutCase.sample()
	doc["props"] = [
		{"id": "a", "sprite": "prop/wall_torch_n", "cell": [3, 8], "blocks": false},
		{"id": "b", "sprite": "prop/fire_pit", "cell": [5, 5], "blocks": true},
		{"id": "c", "sprite": "prop/campfire", "cell": [2, 2], "blocks": true},
	]
	assert_eq(RoomLight.of_layout(RoomLayout.parse(doc)).size(), 2)
	assert_eq(RoomLight.of_layout(null).size(), 0)


func test_등록표의_사물은_모두_있는_그림이다() -> void:
	for key: String in RoomLight.PROP_LIGHTS:
		assert_eq(KenneyArt.split_key(key).get("key"), key, key)
		assert_true(FileAccess.get_file_as_string("res://scripts/room/kenney_art.gd").contains('"%s":' % key), key)


func test_어둠_막의_식과_수가_규칙과_같다() -> void:
	var code := RoomDark.SHADER.code
	assert_true(code.contains("MAX_LIGHTS = %d;" % RoomLight.MAX_LIGHTS))
	assert_true(code.contains("smoothstep(%s, 1.0, d)" % RoomLight.PLATEAU))


func test_횃불을_든_모습은_굽기_열쇠가_다르고_들지_않으면_그대로다() -> void:
	var look := {"look": {"body": "m"}}
	var plain := LookLayers.of_entity(look)
	assert_false(plain.has("held"))
	look["light"] = {"kind": "lantern", "radius": 2}
	var held := LookLayers.of_entity(look)
	assert_eq(held.get("held"), Look3DTorch.KIND)
	assert_false(LookLayers.self_figure(look.merged({"id": "me"})).has("held"), "초상에는 그리지 않는다")
	look["light"] = null
	assert_eq(LookLayers.of_entity(look), plain)
