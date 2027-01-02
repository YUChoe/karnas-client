class_name TradeFilter
extends HBoxContainer

## 거래 창의 분류 단추 한 줄. 상인 쪽과 내 쪽이 하나씩 쓴다.

signal picked()

const ALL := "all"

var current := ALL
var _buttons: Dictionary = {}


func _init() -> void:
	add_theme_constant_override("separation", 4)
	var names: Array[String] = [ALL]
	names.append_array(Items.CATEGORIES)
	for name_key: String in names:
		var button := Button.new()
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.button_pressed = name_key == current
		button.pressed.connect(pick.bind(name_key))
		TextSize.apply(button, 12)
		add_child(button)
		_buttons[name_key] = button


func apply_texts(translator: TranslatorService) -> void:
	for name_key: String in _buttons:
		var button: Button = _buttons[name_key]
		button.text = translator.t("ui.filter.%s" % name_key)


func pick(name_key: String) -> void:
	current = name_key
	for other: String in _buttons:
		var button: Button = _buttons[other]
		button.set_pressed_no_signal(other == current)
	picked.emit()


func shows(lot: Dictionary) -> bool:
	return current == ALL or Items.category_of(Protocol.as_dict(lot.get("item"))) == current
