class_name SocialBar
extends VBoxContainer

## 대상이 없는 사회 동작.
##
## `unfollow` 와 `emote` 는 엔티티를 대상으로 하지 않으므로 규칙 테이블이 아니라
## 화면 버튼으로 배치한다.
##
## 자리는 로그 아래다. 채팅 입력과 같은 줄에 놓인다. 로그 탭이 "전체" 일 때
## 채팅이 감춰지고 그 자리를 빠른 대화가 대신하므로 둘이 같은 곳에 있어야 눈이
## 옮겨 가지 않는다.
##
## `emote` 는 정해진 목록에서만 고른다. 서버가 `emote_id` 를 정해진 목록으로 제한하고
## 그 밖의 값을 `INVALID_PARAMS` 로 거절한다.
##
## 항목이 56개라 한 줄에 다 놓을 수 없다. 그룹을 먼저 고르고, 그 그룹의 항목마다
## 버튼 하나를 한 줄에 놓아 바로 누른다(이슈 #47). 그룹은 `Emotes.GROUPS` 가 정한다.
## 줄을 넘치면 다음 줄로 감싼다(owner 결정 2026-12-03, item 76). 늘어난 높이는
## `extra_height` 로 알리고 탐험 화면이 그만큼 로그 본문을 줄여 가운데 영역 높이를
## 지킨다. 스크롤과 달리 버튼이 모두 보인다.
##
## 버튼은 초점을 받지 않는다. 초점이 가면 방향키가 버튼 사이를 옮겨 다녀 아이소
## 이동 키를 먹는다.

signal verb_requested(verb: String)
signal emote_requested(emote_id: String)

@onready var _unfollow: Button = %UnfollowButton
@onready var _groups: OptionButton = %GroupOptions
@onready var _row: HFlowContainer = %EmoteRow

var _translator: TranslatorService = null


func _ready() -> void:
	_unfollow.pressed.connect(func() -> void: verb_requested.emit("unfollow"))
	_groups.item_selected.connect(_on_group_selected)


func bind(translator: TranslatorService) -> void:
	_translator = translator
	_translator.locale_changed.connect(_on_locale_changed)

	_groups.clear()
	for group: String in Emotes.GROUPS:
		_groups.add_item("")
	_groups.selected = 0

	_rebuild_emotes()
	apply_texts()


func apply_texts() -> void:
	if _translator == null:
		return
	_unfollow.text = _translator.t("ui.social.unfollow")

	for index: int in range(Emotes.GROUPS.size()):
		_groups.set_item_text(index,
			_translator.t(Emotes.group_label_key(Emotes.GROUPS[index])))

	for child: Node in _row.get_children():
		var button := child as Button
		button.text = _translator.t(Emotes.label_key(String(button.name)))


## 따라가는 대상이 있을 때만 중단 버튼을 노출한다.
func set_following(following: bool) -> void:
	_unfollow.visible = following


## 감정 표현 줄이 한 줄보다 높아진 만큼(px). 한 줄이면 0 이다. 줄 높이는 그룹 선택
## 상자와 버튼 중 높은 쪽이다.
func extra_height() -> float:
	var line := _groups.get_combined_minimum_size().y
	if _row.get_child_count() > 0:
		line = maxf(line, (_row.get_child(0) as Control).get_combined_minimum_size().y)
	return maxf(0.0, _row.get_combined_minimum_size().y - line)


## 지금 줄에 놓인 감정 표현 버튼. 노드 이름이 `emote_id` 다. 테스트가 쓴다.
func emote_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	for child: Node in _row.get_children():
		buttons.append(child as Button)
	return buttons


## 고른 그룹의 항목. 그룹 선택이 없으면 첫 그룹이다.
func _current_ids() -> Array:
	var index := maxi(0, _groups.selected)
	if index >= Emotes.GROUPS.size():
		return []
	return Emotes.ids_of(Emotes.GROUPS[index])


func _rebuild_emotes() -> void:
	for child: Node in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	for value: Variant in _current_ids():
		var emote_id := Protocol.as_string(value)
		var button := Button.new()
		button.name = emote_id
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func() -> void: emote_requested.emit(emote_id))
		_row.add_child(button)


func _on_group_selected(_index: int) -> void:
	_rebuild_emotes()
	apply_texts()


func _on_locale_changed(_locale: String) -> void:
	apply_texts()
