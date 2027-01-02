class_name DialogueSide
extends RefCounted

## 대화 창의 얼굴과 그 아래 두 줄(HP·기력, 은화). 얼굴이 없는 화자면 얼굴 열을 숨기고 두 줄은 이름 오른쪽으로 간다.

## 화자 얼굴 한 변
const FACE_EDGE := 168.0

var _column: Control
var _header: Control
var _vitals: Label
var _silver: Label
var _face := FaceView.new(FACE_EDGE)


func _init(column: Control, header: Control, vitals: Label, silver: Label) -> void:
	_column = column
	_header = header
	_vitals = vitals
	_silver = silver
	column.add_child(_face)


func render_face(state: GameStateStore) -> void:
	var id := Protocol.as_string(Protocol.as_dict(state.dialogue.get("speaker")).get("id"))
	var face := Faces.face_of(Protocol.as_dict(state.entities.get(id)))
	_face.set_face(face)
	_column.visible = not face.is_empty()
	var home := _column if _column.visible else _header
	for label: Label in [_vitals, _silver]:
		if label.get_parent() != home:
			label.reparent(home, false)


## HP·기력은 일반 로그와 달리 수치로 보인다(R3.8, Q13). 은화의 값과 글은 인벤토리와 같다. 값을 치르는 대화가
## 상점만이 아니라 늘 보인다.
func render_numbers(state: GameStateStore, translator: TranslatorService) -> void:
	_silver.text = translator.t("ui.inventory.silver", {"silver": state.silver()})
	var player := state.player
	_vitals.text = translator.t("ui.dialogue.vitals", {
		"hp": Protocol.as_int(player.get("hp")),
		"max_hp": Protocol.as_int(player.get("max_hp")),
		"stamina": Condition.amount_text(Protocol.as_float(player.get("stamina"))),
		"max_stamina": Condition.amount_text(Protocol.as_float(player.get("max_stamina"))),
	})
