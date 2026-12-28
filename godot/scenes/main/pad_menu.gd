class_name PadMenu
extends Control

## 메뉴 창(게임패드 design 2.1 Menu, 12절 4단계). 방 화면에서 패드 Menu 로 연다(`MainPad`).
##
## 방 화면은 HUD 버튼에 패드 포커스를 두지 않는다(5.2). 그래서 HUD 가 여는 창을 여기서 연다:
## 상태, 기록(진입점이 켜졌을 때), 큰 지도, 치장 상점, 설정, 굴에서 나가기(던전 안), 로그아웃, 닫기.
## 로그아웃은 A 한 번으로 되지 않는다(`pad_confirm`, 확인 창의 처음 포커스는 [취소]).
## 굴에서 나가기는 표시줄 버튼과 같은 길이라 서버가 묻는 확인 창이 그대로 뜬다.
## B·Menu 로 닫는다. 여는 길이 패드뿐이므로 마우스·키보드 화면은 바뀌지 않는다.
## 전투가 시작되거나 대화가 열리거나 탐험 화면이 가려지면(로그인 화면으로 등) 닫는다. 띄운 확인 창도 함께 닫힌다.

const KEY := "menu:"
const STATUS := "status"
const JOURNAL := "journal"
const MAP := "map"
const SHOP := "shop"
const SETTINGS := "settings"
const LEAVE := "leave"
const LOGOUT := "logout"
const CLOSE := "close"
## 항목 → 문구 키
const TEXTS := {
	STATUS: "ui.status.open", JOURNAL: "ui.journal.open", MAP: "ui.map.world_title", SHOP: "ui.shop.open",
	SETTINGS: "ui.settings.title", LEAVE: "ui.dungeon.leave", LOGOUT: "ui.main.sign_out",
	CLOSE: "ui.pad.menu.close",
}

var keeper: FocusKeeper = null

var _main: MainScreen = null
var _translator: TranslatorService = null
var _status: StatusScreen = null
var _journal: JournalScreen = null
var _dungeon: DungeonBar = null
var _settings: SettingsScreen = null
var _panel := PanelContainer.new()
var _title := Label.new()
var _list := VBoxContainer.new()
var _buttons: Dictionary[String, Button] = {}


## 조립 지점(`boot.gd`)이 한 줄로 부른다. 연 것은 `MainPad` 에 넘긴다.
static func attach(root: Node, main: MainScreen, state: GameStateStore, translator: TranslatorService,
		status: StatusScreen, journal: JournalScreen, dungeon: DungeonBar, settings: SettingsScreen) -> PadMenu:
	var menu := PadMenu.new()
	menu.name = "PadMenu"
	menu._main = main
	menu._translator = translator
	menu._status = status
	menu._journal = journal
	menu._dungeon = dungeon
	menu._settings = settings
	root.add_child(menu)
	state.combat_changed.connect(func() -> void:
		if CombatEntry.in_combat(state.combat):
			menu.close())
	state.dialogue_changed.connect(func() -> void:
		if not state.dialogue.is_empty():
			menu.close())
	return menu


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	_panel.custom_minimum_size = Vector2(300, 0)
	centre.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_panel.add_child(box)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	box.add_child(_list)
	for id: String in [STATUS, JOURNAL, MAP, SHOP, SETTINGS, LEAVE, LOGOUT, CLOSE]:
		var button := Button.new()
		button.name = id.capitalize()
		button.set_meta("pad_key", KEY + id)
		button.pressed.connect(choose.bind(id))
		_list.add_child(button)
		_buttons[id] = button
	_buttons[LOGOUT].set_meta("pad_confirm", "ui.pad.confirm.logout")


func _ready() -> void:
	keeper = FocusKeeper.attach(_panel, func() -> Control: return _list.get_child(0) as Control,
		func() -> String: return _translator.t("ui.pad.hint.window") if _translator != null else "")
	keeper.translator = _translator
	if _translator != null:
		_translator.locale_changed.connect(func(_locale: String) -> void: apply_texts())
	apply_texts()


func apply_texts() -> void:
	if _translator == null:
		return
	_title.text = _translator.t("ui.pad.menu.title")
	for id: String in _buttons:
		_buttons[id].text = _translator.t(str(TEXTS[id]))


func button(id: String) -> Button:
	return _buttons.get(id)


func open() -> void:
	_buttons[JOURNAL].visible = _journal != null and (_main.get_node("%JournalButton") as Control).visible
	_buttons[SHOP].visible = (_main.get_node("%ShopButton") as Control).visible
	_buttons[LEAVE].visible = _dungeon != null and _dungeon.visible
	visible = true


func close() -> void:
	visible = false
	if keeper != null:
		keeper.dismiss()


## 탐험 화면이 가려지면(전투 화면, 끊겨 로그인 화면) 닫는다.
func _process(_delta: float) -> void:
	if visible and not _main.is_visible_in_tree():
		close()


## 항목 하나를 누른다. 메뉴를 닫고 그 창을 연다.
func choose(id: String) -> void:
	close()
	match id:
		STATUS:
			_status.open()
		JOURNAL:
			_journal.open()
		MAP:
			(_main.get_node("%Minimap") as Minimap).open_world_map()
		SHOP:
			_main.shop_requested.emit()
		SETTINGS:
			_main.settings_requested.emit()
		LEAVE:
			_dungeon.request_leave()
		LOGOUT:
			_settings.logout_requested.emit()


func _input(event: InputEvent) -> void:
	if visible and PadDialogs.top(get_viewport()) == null and handle(event):
		get_viewport().set_input_as_handled()


## B·Menu·Esc 면 닫고 참이다. 테스트가 직접 부른다.
func handle(event: InputEvent) -> bool:
	if event.is_action_pressed(KeyBindings.CLOSE) or event.is_action_pressed(PadInput.MENU):
		close()
		return true
	return false
