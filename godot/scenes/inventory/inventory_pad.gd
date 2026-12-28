class_name InventoryPad
extends Node

## 소지품·장비 창과 시체·상자 창의 게임패드 조작(게임패드 design 2.3, 5.4, 5.5, 12절 3단계).
##
## 포커스 되찾기·테두리·A 유예는 `FocusKeeper` 가 맡고, 여기서는 이 창만의 버튼을 둔다.
##   방향 패드·스틱: 칸 이동(엔진 포커스 이동). 아이템 칸은 패드를 쓸 때만 포커스를 받는다
##   A: 칸이면 그 아이템을 고르고 동작 버튼으로 옮긴다. 버리기로는 옮기지 않는다(A 두 번에 버려지지 않게)
##      동작 버튼이면 누른다. 버리기는 동작 목록에서 골라 누르는 것만 된다
##   X: 장착·벗기 바로 하기(장착할 수 있는 것만)
##   Y: 상자가 열려 있으면 모두 꺼내기, 아니면 창 닫기
##   LB·RB: 분류 넘기기. 상자가 열려 있으면 상자와 내 소지품 사이를 건너뛴다
##   B: 동작 버튼에서는 그 아이템 칸으로, 그 밖에서는 창 닫기(화면 라우터의 Esc 길)

const ITEM := "item:"
const VERB := "verb:"
const TAKE := "take:"

var keeper: FocusKeeper = null
var _screen: InventoryScreen = null
## A 로 고른 아이템. 동작 버튼이 그려지면 그리로 옮긴다
var _pending := ""


static func attach(screen: InventoryScreen) -> InventoryPad:
	var pad := InventoryPad.new()
	pad.name = "InventoryPad"
	pad._screen = screen
	screen.add_child(pad)
	pad.keeper = FocusKeeper.attach(screen, pad.first_control, pad.hint_text)
	return pad


## 처음(또는 되찾을 곳이 없을 때) 포커스: 열린 상자의 첫 줄, 고른 아이템 칸, 장착한 무기, 격자 첫 칸, [닫기].
func first_control() -> Control:
	if _screen.container_open():
		var take := keeper.nearest(TAKE, Vector2.ZERO)
		if take != null:
			return take
	if not _screen.selected_id().is_empty():
		var cell := keeper.find_key(ITEM + _screen.selected_id())
		if cell != null:
			return cell
	for slot: String in ["right_hand", "left_hand"]:
		var weapon := Protocol.as_string(_screen.equipped_id(slot))
		if not weapon.is_empty() and keeper.find_key(ITEM + weapon) != null:
			return keeper.find_key(ITEM + weapon)
	var any := keeper.nearest(ITEM, Vector2.ZERO)
	return any if any != null else _screen.close_button()


func hint_text() -> String:
	var translator := _screen.translator()
	if translator == null:
		return ""
	return translator.t("ui.pad.hint.container" if _screen.container_open() else "ui.pad.hint.inventory")


func _process(_delta: float) -> void:
	if _pending.is_empty() or not PadInput.using_pad:
		return
	if _screen.selected_id() != _pending:
		return
	var verbs := _screen.verb_buttons()
	if verbs.is_empty():
		return
	_pending = ""
	for button: Button in verbs:
		if str(button.get_meta("pad_key")) != VERB + ActionRules.DROP:
			keeper.focus_to(button)
			return


func _input(event: InputEvent) -> void:
	if not _screen.is_visible_in_tree() or not PadInput.is_pad_event(event) or not event.is_pressed():
		return
	if handle(event):
		get_viewport().set_input_as_handled()


## 패드 입력 하나. 삼켰으면 참이다. A 를 칸에서 누르면 버튼이 받도록 넘기고 참을 돌려주지 않는다.
func handle(event: InputEvent) -> bool:
	if is_inside_tree() and PadDialogs.top(get_viewport()) != null:
		return false
	var focus := keeper.current_focus()
	var key := str(focus.get_meta("pad_key", "")) if focus != null else ""
	if event.is_action_pressed(PadInput.CONFIRM):
		if key.begins_with(ITEM) and not keeper.guarded():
			_pending = key.trim_prefix(ITEM)
		return false
	if event.is_action_pressed(KeyBindings.CLOSE):
		if key.begins_with(VERB) and not _screen.selected_id().is_empty():
			keeper.focus_to(keeper.find_key(ITEM + _screen.selected_id()))
			return true
		return false
	if event.is_action_pressed(PadInput.MORE):
		var item_id := key.trim_prefix(ITEM) if key.begins_with(ITEM) else _screen.selected_id()
		_screen.pad_toggle_equip(item_id)
		return true
	if event.is_action_pressed(KeyBindings.TOGGLE_INVENTORY):
		if _screen.container_open():
			_screen.pad_take_all()
		else:
			_screen.close()
		return true
	if event.is_action_pressed(PadInput.NEXT) or event.is_action_pressed(PadInput.PREV):
		var step := 1 if event.is_action_pressed(PadInput.NEXT) else -1
		if _screen.container_open():
			var target := keeper.nearest(TAKE if step < 0 else ITEM, Vector2.ZERO)
			if target != null:
				keeper.focus_to(target)
		else:
			_screen.pad_next_filter(step)
		return true
	return false
