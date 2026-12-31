class_name PadWheel
extends Control

## 방 화면의 바퀴(게임패드 design 4.5, 12절 4단계 4-2). `MainPad` 가 방 화면에서 연다.
##
##   LT 누르고 있기: 동작 바퀴(쉬기·일어서기, 지도, 상태, 기록, 목록 패널, 상점, 따라가기 중단, 감정 표현 바퀴로, 어두운 방이면 횃불)
##   RT 누르고 있기: 감정 표현 바퀴(wave, bow, yes, no, thanks, sorry, need_help, follow_me)
## 스틱(왼쪽이나 오른쪽)으로 칸을 가리키고 트리거를 놓으면 실행한다. 가운데에 두고 놓으면 아무것도 하지 않는다.
## 동작 바퀴에서 감정 표현 바퀴로 가면 트리거를 놓은 뒤라 A 로 실행한다. B 는 언제나 취소다.
## 전투가 시작되거나 대화가 열리거나 탐험 화면이 가려지면 실행하지 않고 닫는다. 바퀴를 열었던 LT 가
## 전투의 LT+B(도주)로 이어지지 않게 `CombatPad` 는 전투 화면이 뜨기 전부터 누르던 LT 를 쓰지 않는다.

const ACTION := "action"
const EMOTE := "emote"
const EMOTES: Array[String] = ["wave", "bow", "yes", "no", "thanks", "sorry", "need_help", "follow_me"]
## 가리키기로 치는 스틱 기울기
const POINT_DEADZONE := 0.5
const RADIUS := 150.0
const GOLD := Color(0.95, 0.78, 0.32)
const BACK := Color(0.08, 0.06, 0.05, 0.88)
const FONT_SIZE := 14

## 지금 바퀴의 종류. 닫혀 있으면 빈 문자열
var kind := ""
## 놓으면 실행하는 트리거 액션. 비면 A 로 실행한다
var held := ""

var _main: MainScreen = null
var _translator: TranslatorService = null
## [{id, text, enabled, call}]
var _items: Array[Dictionary] = []
var _selected := -1


static func attach(main: MainScreen, state: GameStateStore, translator: TranslatorService) -> PadWheel:
	var wheel := PadWheel.new()
	wheel.name = "PadWheel"
	wheel._main = main
	wheel._translator = translator
	main.add_child(wheel)
	state.combat_changed.connect(func() -> void:
		if CombatEntry.in_combat(state.combat):
			wheel.cancel())
	state.dialogue_changed.connect(func() -> void:
		if not state.dialogue.is_empty():
			wheel.cancel())
	return wheel


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 탐험 화면은 컨테이너라 자식을 줄로 놓는다. 화면 전체에 겹쳐 그리려고 배치에서 뺀다
	top_level = true
	z_index = 50


## 지금 칸들. 테스트가 쓴다.
func items() -> Array[Dictionary]:
	return _items


func selected() -> int:
	return _selected


## 바퀴를 연다. `trigger` 는 누르고 있는 트리거 액션(놓으면 실행), 비면 A 로 실행한다.
func open(wheel_kind: String, trigger: String) -> void:
	kind = wheel_kind
	held = trigger
	_items = _action_items() if wheel_kind == ACTION else _emote_items()
	_selected = -1
	visible = true
	_fit()
	queue_redraw()


func _fit() -> void:
	if is_inside_tree():
		position = Vector2.ZERO
		size = get_viewport_rect().size


## 실행하지 않고 닫는다.
func cancel() -> void:
	kind = ""
	held = ""
	_selected = -1
	visible = false


## 스틱 방향으로 칸을 가리킨다(화면 좌표, 위가 -y). 가운데면 가리키지 않는다. 칸 0 은 위, 시계 방향.
## A 로 고르는 바퀴는 스틱을 놓아도 가리킨 칸이 남는다(가리킨 뒤 A 를 누른다).
func point(stick: Vector2) -> void:
	if held.is_empty() and stick.length() < POINT_DEADZONE:
		return
	var at := -1
	if stick.length() >= POINT_DEADZONE and not _items.is_empty():
		var angle := fposmod(atan2(stick.x, -stick.y), TAU)
		at = int(roundf(angle / (TAU / _items.size()))) % _items.size()
	if at != _selected:
		_selected = at
		queue_redraw()


## 가리킨 칸을 실행하고 닫는다. 못 쓰는 칸이나 가운데면 닫기만 한다.
func activate() -> void:
	var item: Dictionary = _items[_selected] if _selected >= 0 and _selected < _items.size() else {}
	cancel()
	if not item.is_empty() and bool(item.get("enabled")):
		var call: Callable = item.get("call")
		call.call()


func _process(_delta: float) -> void:
	if not visible:
		return
	if not _main.is_visible_in_tree():
		cancel()
		return
	_fit()
	var stick := PadInput.stick()
	var pads := Input.get_connected_joypads()
	var device := pads[0] if not pads.is_empty() else 0
	var right := Vector2(Input.get_joy_axis(device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y))
	point(stick if stick.length() >= right.length() else right)
	if not held.is_empty() and not Input.is_action_pressed(held):
		activate()


func _input(event: InputEvent) -> void:
	if visible and PadInput.is_pad_event(event) and handle(event):
		get_viewport().set_input_as_handled()


## 패드 입력 하나. 바퀴가 떠 있으면 다른 곳에 넘기지 않는다(삼킨다). 테스트가 직접 부른다.
func handle(event: InputEvent) -> bool:
	if event.is_action_pressed(KeyBindings.CLOSE):
		cancel()
	elif held.is_empty() and event.is_action_pressed(PadInput.CONFIRM):
		activate()
	return true


func _action_items() -> Array[Dictionary]:
	var rest := _main.get_node("%RestButton") as Button
	var journal := _main.get_node("%JournalButton") as Button
	var shop := _main.get_node("%ShopButton") as Button
	var social := _main.get_node("%SocialBar") as SocialBar
	var unfollow := social.get_node("%UnfollowButton") as Button
	var area := _main.get_node("%MainArea") as MainArea
	var minimap := _main.get_node("%Minimap") as Minimap
	var torch := _main.get_node("%TorchButton") as Button
	var out: Array[Dictionary] = [
		_item("rest", rest.text, not rest.disabled, func() -> void: rest.pressed.emit()),
		_item("map", _t("ui.map.world_title"), minimap.visible, minimap.open_world_map),
		_item("status", _t("ui.status.open"), true, func() -> void: _main.status_requested.emit()),
		_item("journal", _t("ui.journal.open"), journal.visible, func() -> void: journal.pressed.emit()),
		_item("list", _t("ui.pad.wheel.list"), true, area.toggle_panel),
		_item("shop", _t("ui.shop.open"), shop.visible, func() -> void: _main.shop_requested.emit()),
		_item("unfollow", _t("ui.social.unfollow"), unfollow.visible, func() -> void: unfollow.pressed.emit()),
		_item("emote", _t("ui.pad.wheel.emotes"), true, func() -> void: open(EMOTE, "")),
	]
	# 어두운 방에서 횃불이 있을 때만 는다
	if torch.visible:
		out.append(_item("torch", torch.text, true, func() -> void: torch.pressed.emit()))
	return out


func _emote_items() -> Array[Dictionary]:
	var social := _main.get_node("%SocialBar") as SocialBar
	var out: Array[Dictionary] = []
	for id: String in EMOTES:
		out.append(_item(id, _t(Emotes.label_key(id)), true, func() -> void: social.emote_requested.emit(id)))
	return out


func _item(id: String, text: String, enabled: bool, call: Callable) -> Dictionary:
	return {"id": id, "text": text, "enabled": enabled, "call": call}


func _t(key: String) -> String:
	return _translator.t(key) if _translator != null else key


func _draw() -> void:
	if _items.is_empty():
		return
	var centre := size / 2.0
	draw_circle(centre, RADIUS + 46.0, BACK)
	draw_arc(centre, RADIUS + 46.0, 0.0, TAU, 64, GOLD, 2.0)
	var font := get_theme_default_font()
	var hint := PadGlyphs.text(_t("ui.pad.hint.wheel" if not held.is_empty() else "ui.pad.hint.wheel_a"))
	var hint_w := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_CENTER, -1, TextSize.of(FONT_SIZE - 1)).x
	draw_string(font, centre + Vector2(-hint_w / 2.0, 5), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, TextSize.of(FONT_SIZE - 1), GOLD)
	for i: int in _items.size():
		var item := _items[i]
		var angle := TAU * i / _items.size()
		var at := centre + Vector2(sin(angle), -cos(angle)) * RADIUS
		var text := str(item.get("text"))
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TextSize.of(FONT_SIZE)).x + 16.0
		var box := Rect2(at - Vector2(width / 2.0, 14), Vector2(width, 28))
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.2, 0.16, 0.1, 0.95) if i == _selected else Color(0.12, 0.1, 0.08, 0.9)
		style.border_color = GOLD if i == _selected else Color(0.45, 0.38, 0.28)
		style.set_border_width_all(2 if i == _selected else 1)
		style.set_corner_radius_all(6)
		draw_style_box(style, box)
		var colour := Color.WHITE if bool(item.get("enabled")) else Color(0.5, 0.5, 0.5)
		draw_string(font, box.position + Vector2(8, 19), text, HORIZONTAL_ALIGNMENT_LEFT, -1, TextSize.of(FONT_SIZE), colour)
