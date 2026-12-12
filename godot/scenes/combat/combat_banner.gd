class_name CombatBanner
extends PanelContainer

## 무대 위쪽 띠(spec.client.combat-ui.design 2장, 6장).
##
## 평소에는 안내 문구("행동을 고르세요" 등)를 보인다. 행동 이름("작은 쥐 · 날카로운 이빨")과
## 전투 시작은 잠깐 띄우는 문구로 안내를 덮는다. 새 문구는 지금 문구를 바로 바꾼다. 다만
## `hold` 로 띄운 문구(전투 시작)는 제 시간을 채우고, 그동안 온 문구는 가장 새 것 하나만 뒤에 둔다.

@onready var _label: Label = $Band

var _guide := ""
## [{"text", "seconds", "hold"}]
var _queue: Array[Dictionary] = []
var _left := 0.0


func _ready() -> void:
	set_process(false)
	_refresh()


## 안내 문구. 빈 문자열이면 띠를 감춘다(잠깐 문구가 없을 때).
func show_guide(text: String) -> void:
	_guide = text
	_refresh()


## 잠깐 띄우는 문구. `hold` 면 다음 문구가 와도 제 시간을 채운다.
func flash(text: String, seconds: float, hold: bool = false) -> void:
	if text.is_empty():
		return
	var keep := 1 if not _queue.is_empty() and Protocol.as_bool(_queue[0].get("hold")) else 0
	_queue.resize(keep)
	_queue.append({"text": text, "seconds": seconds, "hold": hold})
	if _queue.size() == 1:
		_left = seconds
	set_process(true)
	_refresh()


## 잠깐 문구를 모두 지운다. 전투가 끝나거나 바뀔 때 쓴다.
func clear_flash() -> void:
	_queue.clear()
	set_process(false)
	_refresh()


## 지금 보이는 문구. 시험이 쓴다.
func text() -> String:
	return _label.text if _label != null else ""


func _process(delta: float) -> void:
	if _queue.is_empty():
		set_process(false)
		return
	_left -= delta
	if _left > 0.0:
		return
	_queue.pop_front()
	if _queue.is_empty():
		set_process(false)
	else:
		_left = Protocol.as_float(_queue[0].get("seconds"), 1.0)
	_refresh()


func _refresh() -> void:
	if _label == null:
		return
	_label.text = Protocol.as_string(_queue[0].get("text")) if not _queue.is_empty() else _guide
	visible = not _label.text.is_empty()
