class_name MarketOverlay
extends Control

## 경매장 창 위의 작은 창 하나: 확인, 인증 코드 입력, 2단계 인증을 켜라는 안내.
##
## 셋 중 하나만 뜬다. 인증 코드 칸은 입력을 가리고(`secret`), 보내면 곧바로 비운다. 코드는 이 노드의
## 신호 인자로만 지나가고 어디에도 기억하지 않는다. 로그나 디버그 출력에도 쓰지 않는다.

signal accepted()
signal cancelled()
signal code_submitted(code: String)
signal open_account_requested()

enum Mode { NONE, CONFIRM, CODE, ENROLL }

@onready var _title: Label = %OverlayTitle
@onready var _text: Label = %OverlayText
@onready var _code: LineEdit = %CodeEdit
@onready var _note: Label = %OverlayNote
@onready var _ok: Button = %OverlayOk
@onready var _open: Button = %OverlayOpen
@onready var _cancel: Button = %OverlayCancel

var _mode := Mode.NONE


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_code.secret = true
	_code.max_length = 16
	_code.virtual_keyboard_enabled = false
	_code.text_submitted.connect(func(_t: String) -> void: _on_ok())
	_ok.pressed.connect(_on_ok)
	_cancel.pressed.connect(_on_cancel)
	_open.pressed.connect(func() -> void: open_account_requested.emit())
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func mode() -> Mode:
	return _mode


func is_active() -> bool:
	return visible


func show_confirm(title: String, text: String, ok_text: String, cancel_text: String) -> void:
	_show(Mode.CONFIRM, title, text, ok_text, cancel_text)


func show_code(title: String, text: String, placeholder: String, ok_text: String, cancel_text: String) -> void:
	_show(Mode.CODE, title, text, ok_text, cancel_text)
	_code.placeholder_text = placeholder
	_code.visible = true
	_code.grab_focus()


func show_enroll(title: String, text: String, open_text: String, cancel_text: String) -> void:
	_show(Mode.ENROLL, title, text, "", cancel_text)
	_ok.visible = false
	_open.text = open_text
	_open.visible = true


func set_note(text: String, colour: Color = MarketView.WARN) -> void:
	_note.text = text
	_note.add_theme_color_override("font_color", colour)
	_note.visible = not text.is_empty()


## 닫는다. 코드 칸은 비운다
func close() -> void:
	_code.clear()
	_mode = Mode.NONE
	visible = false


## 글자 갱신(언어 바꿈). 모드는 그대로 둔다
func retitle(title: String, text: String) -> void:
	_title.text = title
	_text.text = text


func _show(new_mode: Mode, title: String, text: String, ok_text: String, cancel_text: String) -> void:
	_mode = new_mode
	_code.clear()
	_code.visible = false
	_ok.visible = true
	_open.visible = false
	_note.text = ""
	_note.visible = false
	_title.text = title
	_text.text = text
	_ok.text = ok_text
	_cancel.text = cancel_text
	visible = true
	# 패드는 [취소]에 처음 포커스를 둔다(재화가 나가는 확인을 A 한 번으로 하지 않게, 게임패드 5단계)
	(_cancel if PadInput.using_pad else _ok).grab_focus()


func _on_ok() -> void:
	match _mode:
		Mode.CONFIRM:
			close()
			accepted.emit()
		Mode.CODE:
			var code := _code.text
			_code.clear()
			code_submitted.emit(code)


func _on_cancel() -> void:
	close()
	cancelled.emit()
