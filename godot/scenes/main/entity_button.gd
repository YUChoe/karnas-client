class_name EntityButton
extends Button

## 방 안의 엔티티 하나를 나타내는 버튼.
##
## uuid 를 사용자에게 노출하지 않는다. 전송에만 쓴다.
##
## 아이콘은 초기 구현용 이모지다. 몬스터는 `disposition`, 오브젝트는 `category`
## 로 고른다. 최종적으로 스프라이트로 교체하되 이 매핑 구조는 유지한다.

signal selected(entity_id: String)
## 더블클릭했거나 `direct` 인 행을 눌렀다. 탐험 화면이 그 대상의 기본 동작을 누른다(owner item 128)
signal activated(entity_id: String)

const DISPOSITION_ICONS := {
	"friendly": "👤",
	"neutral": "🐾",
	"hostile": "⚔",
}
const CATEGORY_ICONS := {
	"weapon": "🗡",
	"armor": "🛡",
	"consumable": "🍞",
	"misc": "📦",
}
const ICON_PLAYER := "🧍"
const ICON_CONTAINER := "📦"
const ICON_CURRENCY := "💰"
const ICON_FALLBACK := "❔"

var entity_id := ""
## 서버가 걸어가게 하는 접근의 대상인가(`approach`)
var approaching := false
## 참이면 우클릭이 아닌 누르기가 바로 기본 동작이다(경매인)
var direct := false
## 마지막 누름이 우클릭인가
var _right_press := false
## 더블클릭으로 기본 동작을 보냈다. 이어지는 `pressed` 를 건너뛴다
var _skip_press := false

var _entity: Dictionary = {}
var _translator: TranslatorService = null
## 내 엔티티 id. 나를 쫓는 몹(`ChaseMark`)을 가린다
var _my_id := ""


func _ready() -> void:
	# 눌린 모습으로 선택을 보인다. 누름 상태는 화면이 정하고 버튼이 스스로
	# 바꾸지 않는다. 같은 버튼을 다시 눌러도 선택이 풀려서는 안 된다.
	toggle_mode = true
	# 우클릭도 고르기다(메뉴). 설명은 툴팁으로 보이지 않는다. 살펴보기의 몫이다
	button_mask = MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT
	pressed.connect(_on_pressed)
	gui_input.connect(_on_gui_input)


## 더블클릭의 둘째 누름은 떼는 `pressed` 대신 누를 때 기본 동작으로 보낸다. 그 뒤의
## `pressed` 는 건너뛴다. 대화 모달이 열린 뒤 팝오버를 다시 띄우지 않게 한다.
func _on_gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if event.is_pressed():
		_right_press = button != null and button.button_index == MOUSE_BUTTON_RIGHT
	if button != null and button.pressed and button.double_click 			and button.button_index == MOUSE_BUTTON_LEFT:
		_skip_press = true
		activated.emit(entity_id)


func _on_pressed() -> void:
	if _skip_press:
		# 떼면서 뒤집힌 눌림 모양을 되돌린다. 선택 모양은 화면이 정한다
		_skip_press = false
		set_pressed_no_signal(not button_pressed)
		return
	(activated if direct and not _right_press else selected).emit(entity_id)


## 선택 여부를 겉모습에 반영한다.
func set_selected(value: bool) -> void:
	button_pressed = value


## 접근 대상 표시. 바뀔 때만 다시 그린다.
func set_approaching(value: bool) -> void:
	if approaching == value:
		return
	approaching = value
	refresh()


## 엔티티를 담는다. 트리에 넣은 뒤 부른다.
func setup(entity: Dictionary, translator: TranslatorService, my_id: String = "") -> void:
	_entity = entity
	_my_id = my_id
	_translator = translator
	entity_id = Protocol.as_string(entity.get("id"))
	refresh()


func refresh() -> void:
	if _translator == null:
		return

	# 서버 8 개체는 조립 이름(`display_name`)을 쓰고 수량도 그 안에 있다
	var assembled := ItemQuality.has_assembled(_entity)
	var label := (ItemQuality.display_name(_entity, _translator) if assembled
		else _translator.pick(_entity.get("name")))
	if label.is_empty():
		label = entity_id
	# 다른 플레이어의 칭호·이름 색 스킨(서버 wallet R8.2). 숨기기를 켜면 기본 모습이다
	label = Appearance.display_name(_entity, label, _translator)
	# 무리 우두머리는 살아 있는 구성원 수(MonsterPacks)
	label = MonsterPacks.suffixed(label, _entity)
	var colour: Variant = Appearance.name_colour(_entity)
	# 접근 대상 행은 아이소의 접근 고리와 같은 색이다
	if approaching:
		colour = RoomPainter.APPROACH_RING
	if colour is Color:
		add_theme_color_override("font_color", colour)
	else:
		remove_theme_color_override("font_color")

	var stack := Protocol.as_int(_entity.get("stack_count"), 1)
	if stack > 1 and not assembled:
		label = "%s ×%d" % [label, stack]

	# 방의 플레이어 목록에서 자신을 가려낸다. 화면이 `is_me` 를 붙인다
	if Protocol.as_bool(_entity.get("is_me")):
		label = "%s%s" % [label, _translator.t("ui.zone.me")]

	# 플레이어만 쉰다. `entity_update` 의 `resting` 이 사본에 병합된다
	if Protocol.as_bool(_entity.get("resting")):
		label = "%s · %s" % [label, _translator.t("ui.entity.resting")]

	if approaching:
		label = "%s · %s" % [label, _translator.t("ui.entity.approaching")]

	var mark := ChaseMark.of(_entity, _my_id)
	if mark != ChaseMark.NONE:
		label = "%s · %s" % [label, _translator.t(Protocol.as_string(ChaseMark.TEXT_KEYS[mark]))]

	text = "%s %s" % [_icon(), label]


func _icon() -> String:
	match Protocol.as_string(_entity.get("kind")):
		ActionRules.KIND_PLAYER:
			return ICON_PLAYER
		ActionRules.KIND_MONSTER:
			return Protocol.as_string(
				DISPOSITION_ICONS.get(
					Protocol.as_string(_entity.get("disposition"))),
				ICON_FALLBACK)
		ActionRules.KIND_OBJECT:
			return _object_icon()
	return ICON_FALLBACK


func _object_icon() -> String:
	if Protocol.as_int(_entity.get("stack_count"), 1) > 1:
		# 현재 stack_count 가 1을 넘는 것은 화폐뿐이다
		return ICON_CURRENCY
	if Protocol.as_bool(_entity.get("is_container")):
		return ICON_CONTAINER
	return Protocol.as_string(
		CATEGORY_ICONS.get(Protocol.as_string(_entity.get("category"))),
		ICON_FALLBACK)
