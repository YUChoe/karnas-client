extends TestCase

## 컨테이너를 열면 인벤토리 화면 배치가 바뀌는지 고정한다.
##
## 열리면 왼쪽 = 컨테이너, 오른쪽 = 내 소지품 열이고 장착 칸은 숨는다. 닫으면
## 장착 칸이 돌아온다. 화면을 실제로 트리에 붙여 `_ready` 와 신호 연결을 거친다.

const SCENE := preload("res://scenes/inventory/inventory.tscn")
const CORPSE_ID := "2be3c315-0000-0000-0000-00000000c0a5"
const DAGGER_ID := "2be3c315-0000-0000-0000-0000000000d1"
const TORCH_ID := "2be3c315-0000-0000-0000-0000000000a1"

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _screen: InventoryScreen = null
## [verb, target, params]
var _actions: Array = []


func before_each() -> void:
	if _screen != null:
		_screen.free()
	if _state != null:
		_state.free()
	if _translator != null:
		_translator.free()

	_state = GameStateStore.new()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_actions = []

	_screen = SCENE.instantiate()
	_notify_ready(_screen)
	_screen.bind(_state, _translator)
	_screen.action_requested.connect(
		func(verb: String, target: String, params: Dictionary) -> void:
			_actions.append([verb, target, params]))

	_state.entities[CORPSE_ID] = {
		"id": CORPSE_ID, "kind": "object",
		"name": {"en": "Rat corpse", "ko": "쥐의 시체"},
	}
	_state.apply_inventory({
		"total_weight": 0.5, "max_weight": 10.0, "silver": 0,
		"items": [{"id": TORCH_ID, "template_id": "torch",
			"name": {"en": "Torch", "ko": "횃불"}, "weight": 0.5}],
	})


## 러너는 `_initialize` 안에서 돌아 루트가 아직 트리에 들어가지 않았다. 붙여도
## `_ready` 가 불리지 않으므로 스크립트가 붙은 노드에 엔진처럼 자식부터 READY
## 알림을 보낸다. 그래야 `@onready` 가 채워진다
func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _node(unique_name: String) -> Control:
	return _screen.get_node("%" + unique_name) as Control


## 컨테이너 씬 안의 고유 이름은 그 씬이 주인이다
func _container_node(unique_name: String) -> Control:
	return _node("ContainerPanel").get_node("%" + unique_name) as Control


func _open_corpse() -> void:
	_state.apply_container_contents({
		"container_id": CORPSE_ID,
		"items": [{"id": DAGGER_ID, "name": {"en": "Rusty dagger",
			"ko": "녹슨 단검"}}],
	})


func test_닫힌_상태는_장착_칸을_보이고_컨테이너를_숨긴다() -> void:
	assert_false(_node("ContainerPanel").visible, "컨테이너가 보임")
	assert_true(_node("EquipmentColumn").visible, "장착 칸이 숨음")


func test_열면_컨테이너가_왼쪽_내_소지품이_오른쪽이다() -> void:
	_open_corpse()

	var container := _node("ContainerPanel")
	var main := _node("MainColumn")
	assert_true(container.visible, "컨테이너가 숨음")
	assert_eq(container.get_parent(), main.get_parent(), "같은 행이 아님")
	assert_true(container.get_index() < main.get_index(), "컨테이너가 오른쪽")
	assert_false(_node("EquipmentColumn").visible, "장착 칸이 남아 있음")
	assert_true(main.is_ancestor_of(_node("ItemGrid")), "소지품 격자가 오른쪽 열 밖")
	assert_true(main.is_ancestor_of(_node("WeightLabel")), "무게가 오른쪽 열 밖")
	assert_true(main.is_ancestor_of(_node("SilverLabel")), "실버가 오른쪽 열 밖")


func test_컨테이너_제목은_시체_이름이다() -> void:
	_open_corpse()
	assert_eq((_container_node("ContainerTitle") as Label).text, "쥐의 시체")


func test_닫기를_누르면_원래_배치로_돌아간다() -> void:
	_open_corpse()
	(_container_node("ContainerClose") as Button).pressed.emit()

	assert_false(_node("ContainerPanel").visible, "컨테이너가 남아 있음")
	assert_true(_node("EquipmentColumn").visible, "장착 칸이 돌아오지 않음")


func test_꺼내기는_컨테이너_uuid_를_실어_보낸다() -> void:
	_open_corpse()
	var take := _find_button(_container_node("ContainerRows"), "꺼내기")
	assert_true(take != null, "꺼내기 버튼 없음")
	if take == null:
		return
	take.pressed.emit()
	assert_eq(_actions.back(),
		["take_from", DAGGER_ID, {"container": CORPSE_ID}])


func test_열려_있으면_내_아이템에_넣기가_있다() -> void:
	_open_corpse()
	var row := _find_cell(_node("ItemGrid"), "횃불")
	assert_true(row != null, "횃불 줄 없음")
	if row == null:
		return
	row.pressed.emit()

	var put := _find_button(_node("DetailVerbs"), "넣기")
	assert_true(put != null, "넣기 버튼 없음")
	if put == null:
		return
	put.pressed.emit()
	assert_eq(_actions.back(), ["put", TORCH_ID, {"container": CORPSE_ID}])


## 격자 칸은 글자 대신 아이콘이라 툴팁으로 찾는다. 지워질 예정인 칸은 건너뛴다
func _find_cell(root: Node, prefix: String) -> Button:
	for node: Node in root.get_children():
		var button := node as Button
		if button != null and not button.is_queued_for_deletion() 				and button.tooltip_text.begins_with(prefix):
			return button
	return null


## 지워질 예정(queue_free)인 이전 버튼을 건너뛴다
func _find_button(root: Node, prefix: String) -> Button:
	for node: Node in root.find_children("*", "Button", true, false):
		var button := node as Button
		if button.is_queued_for_deletion():
			continue
		if button.text.begins_with(prefix):
			return button
	return null
