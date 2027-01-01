class_name DialogueFocus
extends RefCounted

## 대화 선택지 사이의 포커스 이동(방향키, 게임패드).
##
## 엔진은 화면 자리로 다음 컨트롤을 찾아, 긴 목록에서 스크롤에 가려진 줄을 건너뛰고 창 밖의
## 로그 버튼으로 나간다. 줄끼리 이웃을 직접 이어 목록 끝까지 옮겨 가게 한다.


## 선택지 버튼을 차례로 잇는다. 첫 줄에서 더 올라가거나 마지막 줄에서 더 내려가지 않는다. 대사 칸으로 나가면
## Enter 가 아무 일도 하지 않는다. 대사는 PageUp·PageDown 과 휠로 굴린다. 입력칸(above)이 보이면 첫 줄 위가 입력칸이다.
static func link(choices: VBoxContainer, scroll: ScrollContainer, above: Control = null) -> void:
	var previous: Button = null
	for child: Node in choices.get_children():
		var button: Button = child
		button.focus_neighbor_bottom = ^"."
		button.focus_neighbor_top = button.get_path_to(above) if above != null else ^"."
		if previous != null:
			previous.focus_neighbor_bottom = NodePath("../" + button.name)
			button.focus_neighbor_top = NodePath("../" + previous.name)
		button.focus_entered.connect(_show.bind(button, scroll))
		previous = button


## 옮긴 줄이 보이게 스크롤한다. 누르는 중에 줄이 움직이면 클릭이 빗나가므로 마우스·터치는 뺀다
static func _show(button: Button, scroll: ScrollContainer) -> void:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		scroll.ensure_control_visible(button)


## 대화 위에 다른 창이 열린 동안 대화 안의 컨트롤이 포커스를 받지 않게 한다. 포커스가 남거나 방향키로
## 넘어오면 Enter 가 가려진 선택지를 고른다. 패드는 닫을 때 그 자리로 돌아가야 해서 `FocusKeeper` 에 맡긴다.
static func cover(modal: Control, covered: bool) -> void:
	var off := covered and not PadInput.using_pad
	if off and modal.is_inside_tree():
		var focus := modal.get_viewport().gui_get_focus_owner()
		if focus != null and modal.is_ancestor_of(focus):
			focus.release_focus()
	modal.focus_behavior_recursive = (Control.FOCUS_BEHAVIOR_DISABLED if off
		else Control.FOCUS_BEHAVIOR_INHERITED)
