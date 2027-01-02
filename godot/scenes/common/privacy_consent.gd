class_name PrivacyConsent
extends HBoxContainer

## 개인정보 보관 약관의 동의 칸과 글을 여는 링크. 가입 화면과 로그인 화면이 함께 쓴다(item 316).
##
## 물을지와 글의 주소는 서버가 `welcome.privacy` 로 정한다. 알리지 않는 서버에서는 보이지 않는다.
## 늘 꺼진 채 시작한다. 켜는 것은 사용자뿐이다.

signal toggled(on: bool)

@onready var _check: CheckBox = %PrivacyCheck
@onready var _link: LinkButton = %PrivacyLink

## 주소를 여는 함수. 시험이 바꿔 끼운다
var url_opener: Callable = CreditsCatalog.open_url
## 서버가 알린 `welcome.privacy`(`version`, `url`)
var _terms: Dictionary = {}


func _ready() -> void:
	_check.toggled.connect(func(on: bool) -> void: toggled.emit(on))
	_link.pressed.connect(func() -> void: url_opener.call(_url()))


func apply_texts(translator: TranslatorService) -> void:
	_check.text = translator.t("ui.privacy.agree")
	_link.text = translator.t("ui.privacy.view")


## 글이 바뀌었으면 켜 둔 것을 끈다. 보지 않은 글에 동의한 것이 되지 않게 한다.
func set_terms(terms: Dictionary) -> void:
	if terms != _terms:
		clear()
	_terms = terms
	_link.visible = CreditsCatalog.is_openable_url(_url())


func agreed() -> bool:
	return visible and _check.button_pressed


func clear() -> void:
	_check.button_pressed = false


func set_busy(busy: bool) -> void:
	_check.disabled = busy


func _url() -> String:
	return Protocol.as_string(_terms.get("url"))


func focus_check() -> void:
	if _check.is_visible_in_tree():
		_check.grab_focus()
