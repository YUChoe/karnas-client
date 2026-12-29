extends TestCase

## 가입 화면의 입력칸 넷은 같은 자리에서 시작하고 폭이 같다. 이름 칸이 글자보다 좁으면 그 줄만
## 밀리므로(영어 Email (optional)) 두 언어의 글자가 모두 이름 칸 최소 폭 안인지 본다.

const REGISTER_SCENE := preload("res://scenes/register/register.tscn")
const ROWS: Array[String] = ["Username", "Password", "Confirm", "Email"]


func test_입력칸_넷은_같은_자리에서_같은_폭이다() -> void:
	var translator := TranslatorService.new()
	translator.load_translations()
	var screen: RegisterScreen = REGISTER_SCENE.instantiate()
	_notify_ready(screen)
	screen.bind(translator)
	var width := (screen.get_node("%UsernameLabel") as Label).custom_minimum_size.x
	for locale: String in ["en", "ko"]:
		translator.set_locale(locale)
		for row: String in ROWS:
			var label := screen.get_node("%%%sLabel" % row) as Label
			assert_eq(label.custom_minimum_size.x, width, "%s 이름 칸 폭" % row)
			assert_true(label.get_minimum_size().x <= width, "%s %s 가 이름 칸보다 넓다" % [locale, label.text])
			assert_eq((screen.get_node("%%%sEdit" % row) as LineEdit).custom_minimum_size.x, 240.0)
	screen.free()
	translator.free()


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)
