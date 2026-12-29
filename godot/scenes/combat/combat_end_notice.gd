class_name CombatEndNotice
extends PanelContainer

## "전투 종료" 알림(spec.client.combat-ui.design 8장, owner item 133 D4).
##
## 승리 창 대신 무대 가운데에 짧게 띄우고, 시간이 지나거나 키·클릭으로 넘기면 끝낸 뒤 할 일
## (방 화면으로)을 부른다. 패배·도주도 같은 방식이다. 새 전투가 열리면 끝낸 뒤 할 일 없이 거둔다.

const SECONDS := 1.6

@onready var _label: Label = $EndText

var _left := 0.0
var _done := Callable()


func _ready() -> void:
	visible = false
	TextSize.apply(_label, 30)
	set_process(false)


## 알림을 띄운다. `done` 은 끝나면 한 번 부른다.
func play(text: String, done: Callable, seconds: float = SECONDS) -> void:
	_label.text = text
	_left = seconds
	_done = done
	visible = true
	set_process(true)


func is_playing() -> bool:
	return visible


## 지금 끝낸다(키·클릭).
func skip() -> void:
	if not visible:
		return
	var done := _done
	_close()
	if done.is_valid():
		done.call()


## 끝낸 뒤 할 일 없이 거둔다(새 전투가 열렸다).
func cancel() -> void:
	_close()


## 보이는 문구. 시험이 쓴다.
func text() -> String:
	return _label.text if _label != null else ""


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		skip()


func _close() -> void:
	visible = false
	_done = Callable()
	set_process(false)
