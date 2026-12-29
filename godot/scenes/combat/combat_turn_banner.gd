class_name CombatTurnBanner
extends PanelContainer

## 차례가 바뀔 때 무대 가운데에 "<이름>의 턴" 을 잠깐 띄운다(owner item 194).
##
## 내 차례, 동료 차례, 몹 차례가 모두 같다. 서서히 나타나고 서서히 사라진다. 그동안 다음 이벤트는
## `CombatPlayback` 이 붙잡는다. 새 문구는 지금 문구를 바로 바꾼다. 전투가 끝나거나 바뀌면 `cancel`.

## 보이는 전체 시간(초). 나타나는 시간과 사라지는 시간을 포함한다
const SECONDS := 0.9
const FADE_IN := 0.12
const FADE_OUT := 0.3

@onready var _label: Label = $TurnText

var _age := -1.0
var _seconds := SECONDS


func _ready() -> void:
	visible = false
	TextSize.apply(_label, 30)
	set_process(false)


## 문구를 띄운다.
func play(text: String, seconds: float = SECONDS) -> void:
	if text.is_empty():
		return
	_label.text = text
	_age = 0.0
	_seconds = seconds
	modulate.a = alpha_at(0.0, seconds)
	visible = true
	set_process(true)


## 바로 거둔다.
func cancel() -> void:
	_age = -1.0
	visible = false
	set_process(false)


func is_playing() -> bool:
	return visible


## 보이는 문구. 시험이 쓴다.
func text() -> String:
	return _label.text if _label != null else ""


## `age` 초째의 불투명도(0~1).
static func alpha_at(age: float, seconds: float = SECONDS) -> float:
	if age < FADE_IN:
		return clampf(age / FADE_IN, 0.0, 1.0)
	var left := seconds - age
	if left < FADE_OUT:
		return clampf(left / FADE_OUT, 0.0, 1.0)
	return 1.0


func _process(delta: float) -> void:
	_age += delta
	if _age >= _seconds:
		cancel()
		return
	modulate.a = alpha_at(_age, _seconds)
