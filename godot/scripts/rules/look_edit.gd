class_name LookEdit
extends RefCounted

## 만들기·바꾸기 화면이 고치는 외형 초안(spec.client.char-appearance design 3장).
##
## 처음 값(`original`)은 서버가 보낸 지금 보이는 모습(13키, 입은 옷 포함)이다. 신체 5키만 고치고
## 보낸다(`Looks.CHOICE_KEYS`). 비용은 바뀐 신체 키 수 × 항목당 실버이고
## 튜토리얼 전·처음 정하기는 항목당 0 이다. 서버가 `COST_CHANGED` 로 다른 값을 알리면 그 값을
## 확인받을 비용으로 쓴다(`server_cost`). 초안을 다시 고치면 서버 값은 버린다.

## 만들기(처음 정하기), 튜토리얼 전 무료 바꾸기, 재단사 대화
enum Mode { CREATE, FREE, NPC }

var mode := Mode.CREATE
var original: Dictionary = {}
var draft: Dictionary = {}
var per_item := 0
## `COST_CHANGED` 가 알린 비용. 없으면 -1
var server_cost := -1


func _init(look: Variant = {}, edit_mode: Mode = Mode.CREATE, silver_per_item: int = 0) -> void:
	mode = edit_mode
	original = Looks.normalize(look)
	draft = original.duplicate()
	per_item = maxi(0, silver_per_item) if edit_mode == Mode.NPC else 0


func set_value(key: String, id: String) -> void:
	if Looks.CHOICE_KEYS.has(key) and Looks.values(key).has(id) and draft.get(key) != id:
		draft[key] = id
		server_cost = -1


func step(key: String, delta: int) -> void:
	set_value(key, Protocol.as_string(Looks.stepped(draft, key, delta).get(key)))


func randomize_draft(rng: RandomNumberGenerator) -> void:
	draft = Looks.random_look(rng, Looks.CHOICE_KEYS, original)
	server_cost = -1


func revert() -> void:
	draft = original.duplicate()
	server_cost = -1


func changed() -> Array[String]:
	return Looks.changed_keys(original, draft)


func is_changed(key: String) -> bool:
	return original.get(key) != draft.get(key)


## 확인받을 비용(실버)
func cost() -> int:
	return server_cost if server_cost >= 0 else changed().size() * per_item


## `look_set` 의 params. 신체 5키만 보낸다. keep: 받은 외형 그대로 보낸다(만들기의 "지금 모습 그대로")
func params(keep: bool = false) -> Dictionary:
	var source := original if keep else draft
	var look: Dictionary = {}
	for key: String in Looks.CHOICE_KEYS:
		look[key] = source[key]
	return {"look": look, "expected_cost": 0 if keep else cost()}
