extends TestCase

## 창 공통 패드 포커스(게임패드 3단계): 열면 처음 포커스, 사라지면 같은 키·가까운 같은 종류, 옮긴 직후 A 유예,
## 패드 전용 칸, 닫으면 돌아가기.

var _host: Control = null
var _window: Control = null
var _list: VBoxContainer = null
var _keeper: FocusKeeper = null
var _outside: Button = null
var _now := 1000


func before_each() -> void:
	if _host != null:
		_host.free()
	PadInput.using_pad = true
	_now = 1000
	_host = Control.new()
	_outside = Button.new()
	_host.add_child(_outside)
	_window = Control.new()
	_window.visible = false
	_host.add_child(_window)
	_list = VBoxContainer.new()
	_window.add_child(_list)
	for i: int in 3:
		_list.add_child(_button("row:%d" % i, Vector2(0, i * 40)))
	var cell := _button("cell:0", Vector2(200, 0))
	cell.focus_mode = Control.FOCUS_NONE
	cell.set_meta("pad_focus_only", true)
	_window.add_child(cell)
	_keeper = FocusKeeper.attach(_window, func() -> Control: return _list.get_child(0) as Control)
	_keeper.now_ms = func() -> int: return _now


func _button(key: String, at: Vector2) -> Button:
	var button := Button.new()
	button.set_meta("pad_key", key)
	button.position = at
	button.size = Vector2(100, 30)
	return button


func _focused_key() -> String:
	var focus := _keeper.current_focus()
	return "" if focus == null else str(focus.get_meta("pad_key", ""))


func _open() -> void:
	_keeper._current = _outside
	_window.visible = true
	_keeper.tick()


func test_패드로_열면_처음_자리에_포커스를_둔다() -> void:
	_open()
	assert_eq(_focused_key(), "row:0")
	assert_true(_keeper.guarded(), "창을 연 A 는 받지 않는다")
	_now += FocusKeeper.GUARD_MS
	assert_false(_keeper.guarded())
	PadInput.using_pad = false


func test_마우스_키보드로_열면_포커스를_건드리지_않는다() -> void:
	PadInput.using_pad = false
	_open()
	assert_eq(_keeper.current_focus(), _outside)
	assert_eq((_window.get_child(1) as Control).focus_mode, Control.FOCUS_NONE, "패드 전용 칸")


func test_패드를_쓰면_패드_전용_칸도_포커스를_받는다() -> void:
	_open()
	assert_eq((_window.get_child(1) as Control).focus_mode, Control.FOCUS_ALL)
	PadInput.using_pad = false
	_keeper.tick()
	assert_eq((_window.get_child(1) as Control).focus_mode, Control.FOCUS_NONE)


func test_포커스가_있던_것이_사라지면_가까운_같은_종류로_간다() -> void:
	_open()
	_keeper.focus_to(_list.get_child(2) as Control)
	_now += FocusKeeper.GUARD_MS
	var gone := _list.get_child(2)
	_list.remove_child(gone)
	gone.free()
	_keeper.tick()
	assert_eq(_focused_key(), "row:1", "아래 줄이 사라지면 바로 위")
	assert_true(_keeper.guarded(), "옮긴 직후 연달아 누른 A")
	PadInput.using_pad = false


func test_다시_그려도_같은_키로_돌아간다() -> void:
	_open()
	_keeper.focus_to(_list.get_child(1) as Control)
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.free()
	for i: int in 3:
		_list.add_child(_button("row:%d" % (2 - i), Vector2(0, i * 40)))
	_keeper.tick()
	assert_eq(_focused_key(), "row:1")
	PadInput.using_pad = false


func test_창_밖으로_나간_포커스를_되찾는다() -> void:
	_open()
	_keeper._current = _outside
	_keeper.tick()
	assert_eq(_focused_key(), "row:0")
	PadInput.using_pad = false


func test_닫으면_연_때의_자리로_돌아간다() -> void:
	_open()
	_window.visible = false
	_keeper.tick()
	assert_eq(_keeper.current_focus(), _outside)
	PadInput.using_pad = false


func test_버리기_같은_칸으로는_저절로_옮기지_않는다() -> void:
	_open()
	(_list.get_child(1) as Control).set_meta("pad_no_auto", true)
	_keeper.focus_to(_list.get_child(2) as Control)
	var gone := _list.get_child(2)
	_list.remove_child(gone)
	gone.free()
	_keeper.tick()
	assert_eq(_focused_key(), "row:0", "가장 가까운 row:1 은 건너뛴다")
	PadInput.using_pad = false


func test_on_으로_묶은_버튼은_그_일을_한다() -> void:
	var log: Array[String] = []
	_keeper.on(PadInput.NEXT, func() -> void: log.append("next"))
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_RIGHT_SHOULDER
	event.pressed = true
	assert_true(_keeper.handle_action(event))
	assert_eq(log, ["next"] as Array[String])
	event.button_index = JOY_BUTTON_LEFT_SHOULDER
	assert_false(_keeper.handle_action(event), "묶지 않은 버튼은 넘긴다")
	PadInput.using_pad = false


func test_오른쪽_스틱은_스크롤_칸을_굴린다() -> void:
	var scroll := ScrollContainer.new()
	_window.add_child(scroll)
	_open()
	assert_eq(_keeper.scroll_target(), scroll)
	assert_false(_keeper.scroll_by(0.0))
	assert_true(_keeper.scroll_by(40.0))
	PadInput.using_pad = false


func test_되돌리기_어려운_버튼은_확인_창의_확인으로만_누른다() -> void:
	var risky := _button("risky:0", Vector2(0, 200))
	risky.set_meta("pad_confirm", "ui.pad.confirm.quit")
	_window.add_child(risky)
	var log: Array[String] = []
	risky.pressed.connect(func() -> void: log.append("pressed"))
	var dialog := _keeper.ask(risky)
	assert_eq(log, [] as Array[String], "A 한 번으로는 누르지 않는다")
	dialog.confirmed.emit()
	assert_eq(log, ["pressed"] as Array[String])
	_open()
	_keeper.focus_to(_list.get_child(0) as Control)
	var gone := _list.get_child(0)
	_list.remove_child(gone)
	gone.free()
	_keeper.tick()
	assert_ne(_focused_key(), "risky:0", "사라진 칸 대신 확인을 묻는 버튼으로 저절로 가지 않는다")
	PadInput.using_pad = false


func test_위에_겹친_창의_포커스를_뺏지_않는다() -> void:
	_open()
	var over := Control.new()
	_host.add_child(over)
	var inner := _button("over:0", Vector2(0, 0))
	over.add_child(inner)
	var other := FocusKeeper.attach(over, func() -> Control: return inner)
	other.focus_to(inner)
	_keeper._current = inner
	_keeper.tick()
	assert_eq(_keeper.current_focus(), inner, "정보 창처럼 위에 뜬 창의 포커스는 그대로")
	PadInput.using_pad = false


func test_키가_없는_컨트롤은_다시_그린_뒤_가까운_자리로_간다() -> void:
	var plain := Button.new()
	plain.position = Vector2(0, 300)
	plain.size = Vector2(100, 30)
	_window.add_child(plain)
	_open()
	_keeper.focus_to(plain)
	_window.remove_child(plain)
	plain.free()
	var again := Button.new()
	again.position = Vector2(0, 300)
	again.size = Vector2(100, 30)
	_window.add_child(again)
	_keeper.tick()
	assert_eq(_keeper.current_focus(), again)
	PadInput.using_pad = false

func test_고르기_단추는_왼쪽_오른쪽으로_항목을_고른다() -> void:
	var option := OptionButton.new()
	_window.add_child(option)
	option.add_item("5")
	option.add_item("10")
	option.select(-1)
	var picked: Array[int] = []
	option.item_selected.connect(func(index: int) -> void: picked.append(index))
	FocusKeeper.step_option(option, 1)
	assert_eq(option.selected, 0, "고르지 않았으면 첫 항목")
	FocusKeeper.step_option(option, 1)
	FocusKeeper.step_option(option, 1)
	assert_eq(option.selected, 1, "끝에서 멈춘다")
	assert_eq(picked, [0, 1] as Array[int], "마우스로 고른 것처럼 알린다")
	PadInput.using_pad = false