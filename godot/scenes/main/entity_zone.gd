class_name EntityZone
extends VBoxContainer

## 엔티티 버튼 목록 하나. 왼쪽 칸에 둘을 쓴다. 생물과 물건이다.
##
## 버튼을 세로로 쌓는다. 가로로 흘리면 이름 길이에 따라 줄이 바뀌어 같은 자리를
## 다시 누르기 어렵다. 세로로 두면 순서가 안정적이다.
##
## 제목은 옵션이다. 사람·동물·적을 따로 묶어 제목을 달던 것을 없앴다. 종류는
## 버튼의 아이콘이 알려주고, 제목 넉 줄이 목록보다 자리를 더 차지했다.
##
## 스크롤은 목록이 아니라 묶음이 갖는다. 목록마다 두면 버튼이 한 줄씩만 보이고
## 스크롤이 겹친다.
##
## 엔티티가 없으면 목록째 숨긴다.

signal entity_selected(entity_id: String)
signal entity_activated(entity_id: String)

const BUTTON_SCENE := preload("res://scenes/main/entity_button.tscn")

@onready var _title: Label = %ZoneTitle
@onready var _buttons: VBoxContainer = %ZoneButtons

var _translator: TranslatorService = null
var _title_key := ""
var _count := 0
## 서버가 걸어가게 하는 접근의 대상(`approach`). 그 행에 표시를 붙인다
var _approaching_id := ""


func bind(title_key: String, translator: TranslatorService) -> void:
	_title_key = title_key
	_translator = translator
	apply_texts()


func apply_texts() -> void:
	# 제목을 쓰지 않는 목록이다. 빈 라벨이 자리를 차지하지 않게 감춘다
	_title.visible = not _title_key.is_empty()
	if _translator == null or _title_key.is_empty():
		return
	_title.text = _translator.t(_title_key)


## 버튼을 전부 다시 만든다. 부분 갱신은 Task 5.6 이 다룬다.
## 목록 패널의 인라인 팝오버처럼 빌려 둔 노드는 지우지 않는다.
## my_id: 내 엔티티 id. 나를 쫓는 몹의 행을 가린다
## market_enabled: 서버가 `market` 기능을 알렸는가. 경매인의 행은 누르면 바로 기본 동작이다
func set_entities(entities: Array, my_id: String = "", market_enabled: bool = false) -> void:
	for child: Node in _buttons.get_children():
		if child is EntityButton:
			child.queue_free()

	for value: Variant in entities:
		var entity: Dictionary = Protocol.as_dict(value)
		var button: EntityButton = BUTTON_SCENE.instantiate()
		_buttons.add_child(button)
		button.setup(entity, _translator, my_id)
		button.direct = MarketRules.offers_market(entity, market_enabled)
		button.set_approaching(button.entity_id == _approaching_id)
		button.selected.connect(_on_button_selected)
		button.activated.connect(func(id: String) -> void: entity_activated.emit(id))

	_count = entities.size()
	visible = not entities.is_empty()


## 지금 목록의 엔티티 수.
func entity_count() -> int:
	return _count


## 선택된 하나만 눌린 모습으로 둔다.
func set_selected(entity_id: String) -> void:
	for child: Node in _buttons.get_children():
		if child is EntityButton:
			var button := child as EntityButton
			button.set_selected(button.entity_id == entity_id)


## 접근 대상 행에만 표시를 붙인다. 빈 id 면 모두 뗀다. 목록을 다시 만들어도 남는다.
func set_approaching(entity_id: String) -> void:
	_approaching_id = entity_id
	for child: Node in _buttons.get_children():
		if child is EntityButton:
			var button := child as EntityButton
			button.set_approaching(button.entity_id == entity_id)


## 그 엔티티 행 바로 아래에 node 를 둔다(목록 패널의 인라인 팝오버). 행이 없으면 거짓.
func host(node: Control, entity_id: String) -> bool:
	for child: Node in _buttons.get_children():
		if child is EntityButton and not child.is_queued_for_deletion() 				and (child as EntityButton).entity_id == entity_id:
			if node.get_parent() != _buttons:
				node.reparent(_buttons, false)
			# 끝으로 보낸 뒤 행 다음 자리로 옮긴다. 앞에 있던 노드를 옮길 때 순번이 밀리지 않게 한다
			_buttons.move_child(node, -1)
			_buttons.move_child(node, child.get_index() + 1)
			return true
	return false


func _on_button_selected(entity_id: String) -> void:
	entity_selected.emit(entity_id)
