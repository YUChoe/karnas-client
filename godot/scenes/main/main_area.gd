class_name MainArea
extends Control

## 탐험 화면의 가운데 영역(UI/UX design "탐험 화면 틀", 아이소 design 9.1·9.6).
##
## 서버가 `room_cells` 를 알리고 방 레이아웃이 있으면 아이소 화면이 영역 전체를
## 차지하고, 목록은 왼쪽에 펼치는 아코디언 패널(`ListPanel`)과 손잡이(`ListHandle`),
## 월드 미니맵은 오른쪽 위 모서리(`MapCorner`)에 겹친다. 아니면 목록형 화면
## (`ListModeView`, 예전 본문 배치 그대로)이 영역을 채운다.
##
## 출구 버튼(`ExitsPad`)과 휴식 버튼은 두 배치 모두 미니맵 바로 아래에 둔다(이슈 #46).
## 미니맵과 형제라 미니맵을 접어도 그대로 보이고 누를 수 있다.
##
## 두 배치는 같은 컴포넌트(엔티티 목록 둘, 방 설명, 출구, 휴식, 미니맵, 대상 팝오버)를
## 옮겨 담는다. 컴포넌트는 탐험 화면이 한 번 묶고, 배치가 바뀌어도 신호 연결은
## 그대로다. 대화 모달의 막이 아래 층의 마우스 입력을 막는다. 대화 창 자체는 이 영역의
## 아래쪽부터 로그까지 걸쳐 그린다(`DialogueLayout`).
##
## 겹침 순서(아래가 뒤): RoomView, MapCorner, ListPanel·ListHandle, PopoverLayer,
## DialogueModal, 소지품 모달(`InventoryEntry` 가 맨 뒤에 붙인다).

signal panel_toggled(open: bool)

## 막으로 이 영역을 덮는 모달(대화, 소지품)의 그룹. 하나라도 열려 있으면 뒤 화면의
## 키 입력(방향키, 지도 M, V)을 막는다
const OVERLAY_GROUP := "main_area_overlay"

## 패널이 열리고 닫힐 때 아이소가 옆으로 비키는 시간(초)
const SLIDE_SECONDS := 0.15
## 아이소 위에 띄운 팝오버의 폭과 엔티티와의 간격
const FLOAT_WIDTH := 340.0
const FLOAT_GAP := 28.0
const FLOAT_MARGIN := 8.0

@onready var _room_view: RoomView = %RoomView
@onready var _list_view: Control = %ListModeView
@onready var _panel: ListPanel = %ListPanel
@onready var _handle: Button = %ListHandle
@onready var _corner: Control = %MapCorner
## 모서리 안에서 미니맵·출구·휴식을 위아래로 쌓는다
@onready var _corner_box: Control = %CornerBox
@onready var _popover_layer: Control = %PopoverLayer
@onready var _popover: ActionPopover = %ActionPopover
@onready var _creatures: EntityZone = %CreatureZone
@onready var _objects: EntityZone = %ObjectsZone
@onready var _description: Control = %DescriptionLabel
@onready var _exits: Control = %ExitsPad
@onready var _minimap: Control = %Minimap
@onready var _rest: Control = %RestButton
@onready var _torch: Control = %TorchButton
## 목록형 화면에서 컴포넌트가 사는 곳
@onready var _creature_home: Control = %CreaturePane
@onready var _object_home: Control = %ObjectPane
@onready var _description_home: Control = %DescriptionBox
@onready var _right_home: Control = %ListRight

var _translator: TranslatorService = null
var _iso := false
var _panel_open := false
var _slide: Tween = null


func _ready() -> void:
	clip_contents = true
	_handle.pressed.connect(toggle_panel)
	# 살펴보기로 팝오버가 커지면 영역 밖으로 나가지 않게 당긴다
	_popover.resized.connect(_keep_popover_inside)
	_panel.close_requested.connect(set_panel_open.bind(false))
	_panel.visible = false
	_handle.visible = false
	_corner.visible = false
	# 접거나 숨겨도 같은 값이라 방 화면이 좌우로 튀지 않는다
	_room_view.right_inset = -_corner.offset_left
	_room_view.speech.left_inset = _handle.custom_minimum_size.x


func bind(translator: TranslatorService) -> void:
	_translator = translator
	_panel.bind(translator)
	apply_texts()


func apply_texts() -> void:
	if _translator == null:
		return
	_panel.apply_texts()
	_handle.text = _translator.t("ui.list.close" if _panel_open else "ui.list.open")
	_handle.tooltip_text = _translator.t(
		"ui.list.close_hint" if _panel_open else "ui.list.open_hint")


func panel() -> ListPanel:
	return _panel


func is_iso() -> bool:
	return _iso


## 막을 덮는 모달이 하나라도 열려 있는가.
func overlay_open(except: Control = null) -> bool:
	for child: Node in get_children():
		if child != except and child.is_in_group(OVERLAY_GROUP) and (child as Control).visible:
			return true
	return false


func is_panel_open() -> bool:
	return _panel_open


## 아이소 배치와 목록형 배치를 오간다. 방마다 부른다.
func set_iso(iso: bool) -> void:
	if iso == _iso:
		return
	_iso = iso
	_list_view.visible = not iso
	_handle.visible = iso
	_corner.visible = iso
	if iso:
		_adopt(_creatures, _panel.creature_body())
		_adopt(_objects, _panel.object_body())
		_adopt(_description, _panel.description_body())
		_stack_under_minimap(_corner_box)
	else:
		set_panel_open(false)
		_adopt(_creatures, _creature_home)
		_adopt(_objects, _object_home)
		_adopt(_description, _description_home, 0)
		_stack_under_minimap(_right_home)
	place_popover("")


## 미니맵, 출구 버튼, 휴식 버튼, 횃불 버튼 순으로 쌓는다.
func _stack_under_minimap(parent: Control) -> void:
	_adopt(_minimap, parent, 0)
	_adopt(_exits, parent, 1)
	_adopt(_rest, parent, 2)
	_adopt(_torch, parent, 3)


func toggle_panel() -> void:
	set_panel_open(not _panel_open)


## 목록 패널을 열고 닫는다. 열면 아이소를 남은 폭으로 비킨다. 덮인 칸이 생기지 않게
## 한다(남은 폭 980px 이 마름모 폭 864px 보다 넓다).
func set_panel_open(open: bool) -> void:
	open = open and _iso
	var changed := open != _panel_open
	_panel_open = open
	_panel.visible = open
	_handle.offset_left = ListPanel.WIDTH if open else 0.0
	_handle.offset_right = _handle.offset_left + _handle.custom_minimum_size.x
	apply_texts()
	_slide_room(ListPanel.WIDTH if open else 0.0)
	if _popover.visible:
		place_popover(_popover.target_id())
	if changed:
		panel_toggled.emit(open)


## 팝오버 자리. 목록형이면 방 설명 아래, 아이소에서 패널이 열려 있으면 그 행 바로
## 아래, 닫혀 있으면 아이소 엔티티 옆에 띄운다.
func place_popover(entity_id: String) -> void:
	_popover.custom_minimum_size.x = 0.0
	if not _iso:
		_adopt(_popover, _description_home, 1)
		return
	if _panel_open and not entity_id.is_empty():
		for zone: EntityZone in [_creatures, _objects]:
			if zone.host(_popover, entity_id):
				_panel.reveal(_popover)
				return
	_adopt(_popover, _popover_layer)
	_popover.custom_minimum_size.x = TextSize.px(FLOAT_WIDTH)
	_float_popover(entity_id)


## 엔티티 사본이 바뀌었다. 떠 있는 팝오버는 연 자리에 둔다. 대상을 따라 옮기면 누르려던 동사 버튼이
## 달아난다. 패널 안 팝오버는 행이 다시 만들어졌을 수 있어 그 행 아래로 다시 붙인다.
func keep_popover(entity_id: String) -> void:
	if _popover.get_parent() != _popover_layer:
		place_popover(entity_id)


## 엔티티 오른쪽(넘치면 왼쪽)에 붙이고 빈 자리(`_free_span`) 안으로 당긴다. 크기가 정해진 다음
## 프레임에 자리를 잡는다. 그 뒤로는 대상이 걸어도 옮기지 않는다.
func _float_popover(entity_id: String) -> void:
	_popover.reset_size()
	if not is_inside_tree():
		return
	await get_tree().process_frame
	# 패널이 열리거나 닫히며 아이소가 비키는 중이면 다 비킨 자리로 계산한다
	if _slide != null and _slide.is_running():
		await _slide.finished
	if _popover.get_parent() != _popover_layer or not _popover.visible:
		return
	_popover.reset_size()
	var box := _popover.size
	var foot: Variant = _room_view.actor_position(entity_id)
	var at := Vector2(_room_view.position.x + FLOAT_GAP, FLOAT_MARGIN)
	if foot is Vector2:
		var foot_at: Vector2 = foot
		var anchor := _room_view.position + foot_at
		at = Vector2(anchor.x + FLOAT_GAP, anchor.y - box.y * 0.5)
		if at.x + box.x > _free_span().y:
			at.x = anchor.x - FLOAT_GAP - box.x
	_popover.position = _inside(at, box)


func _keep_popover_inside() -> void:
	if _popover.get_parent() != _popover_layer or not _popover.visible:
		return
	_popover.position = _inside(_popover.position, _popover.size)


## 팝오버를 둘 수 있는 가로 범위(x 왼쪽, y 오른쪽). 목록 손잡이와 지도 모서리(미니맵·출구·휴식)를 뺀다
func _free_span() -> Vector2:
	var left := _handle.offset_right if _handle.visible else 0.0
	var right := _corner.position.x if _corner.visible else size.x
	return Vector2(left + FLOAT_MARGIN, right - FLOAT_MARGIN)


## 크기 `box` 의 팝오버를 빈 자리 안으로 당긴 위치
func _inside(at: Vector2, box: Vector2) -> Vector2:
	var span := _free_span()
	return Vector2(clampf(at.x, span.x, maxf(span.x, span.y - box.x)),
		clampf(at.y, FLOAT_MARGIN, maxf(FLOAT_MARGIN, size.y - box.y - FLOAT_MARGIN)))


func _slide_room(left: float) -> void:
	if _slide != null:
		_slide.kill()
	if not is_inside_tree() or is_equal_approx(_room_view.offset_left, left):
		_room_view.offset_left = left
		return
	_slide = create_tween()
	_slide.tween_property(_room_view, "offset_left", left, SLIDE_SECONDS)


static func _adopt(node: Node, parent: Node, index: int = -1) -> void:
	if node.get_parent() != parent:
		node.reparent(parent, false)
	if index >= 0:
		parent.move_child(node, index)
