class_name FieldNote
extends RefCounted

## 입력 칸 아래 한 줄. 평소에는 규칙 안내, 틀리면 그 사유를 오류 색으로 보인다.
##
## 가입 화면과 이름 변경 칸이 같은 모양을 쓴다.

## 오류 문구 색. 어두운 바탕에서 읽히는 붉은 갈색이다
const ERROR_COLOUR := Color(0.93, 0.48, 0.4)


static func show_rule(label: Label, text: String) -> void:
	label.text = text
	label.remove_theme_color_override("font_color")


static func show_error(label: Label, text: String) -> void:
	label.text = text
	label.add_theme_color_override("font_color", ERROR_COLOUR)
