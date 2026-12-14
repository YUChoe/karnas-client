class_name Looks
extends RefCounted

## 캐릭터 외형(look) 카탈로그와 값 규칙(spec.client.char-appearance requirements C3.2, 4.2).
##
## 외형은 키 13개다. 모양 부위 8(`body` 와 7부위)은 카탈로그 id, 색 자리 5는 팔레트 id 다.
## 플레이어가 고르는 것은 신체 5키(`CHOICE_KEYS`)뿐이다. 옷 8키는 서버가 착용 아이템과 맨몸 모습으로
## 정해 보이는 모습(`look` 13키)에 합쳐 보낸다(equip-look design-delta 2·3장).
## 표는 `resources/looks/catalog.json` 이고 서버 `configs/looks.json` 의 켜진 무료 값과 같다
## (계약 대조 `scripts/check-contract-coverage.py`). 모르는 id·빠진 키는 그 키의 기본값으로 본다.
## 판정에는 쓰지 않는다. 그리기와 만들기·바꾸기 화면만 쓴다.

const CATALOG_PATH := "res://resources/looks/catalog.json"
## 모양 부위. `body` 다음 7부위는 화면의 넘기기 줄 순서다
const SHAPE_KEYS: Array[String] = ["body", "hair", "beard", "torso", "arms", "hands", "legs", "feet"]
## 색 자리. 화면의 견본 줄 순서다
const COLOUR_KEYS: Array[String] = ["skin", "hair_c", "torso_c", "legs_c", "feet_c"]
## 플레이어가 고르는 신체 키. 서버 `configs/looks.json` 의 `choice` 와 같다(계약 대조)
const CHOICE_KEYS: Array[String] = ["body", "hair", "beard", "skin", "hair_c"]
const KEYS: Array[String] = [
	"body", "hair", "beard", "torso", "arms", "hands", "legs", "feet",
	"skin", "hair_c", "torso_c", "legs_c", "feet_c",
]

static var _catalog: Dictionary = {}


## 카탈로그. 처음 부를 때 읽는다. 읽지 못하면 빈 표이고 모든 값이 비어 보인다.
static func catalog() -> Dictionary:
	if _catalog.is_empty():
		var file := FileAccess.open(CATALOG_PATH, FileAccess.READ)
		if file == null:
			push_error("외형 카탈로그를 읽지 못했습니다: %s" % CATALOG_PATH)
			return {}
		_catalog = Protocol.as_dict(JSON.parse_string(file.get_as_text()))
	return _catalog


static func is_colour_key(key: String) -> bool:
	return COLOUR_KEYS.has(key)


## 그 키의 고를 수 있는 id. 카탈로그 순서다
static func values(key: String) -> Array[String]:
	var out: Array[String] = []
	if is_colour_key(key):
		for entry: Variant in _palette(key):
			out.append(Protocol.as_string(Protocol.as_dict(entry).get("id")))
	else:
		for id: Variant in Protocol.as_array(Protocol.as_dict(_parts().get(key)).get("values")):
			out.append(Protocol.as_string(id))
	return out


static func default_of(key: String) -> String:
	var table := Protocol.as_dict(catalog().get("colours")) if is_colour_key(key) else _parts()
	return Protocol.as_string(Protocol.as_dict(table.get(key)).get("default"))


## 색 자리 id 의 색. 모르는 id 는 기본값의 색이다
static func colour_of(key: String, id: String) -> Color:
	var fallback := Color.MAGENTA
	var default_id := default_of(key)
	for entry: Variant in _palette(key):
		var item := Protocol.as_dict(entry)
		var rgb := Color.html(Protocol.as_string(item.get("rgb"), "#ff00ff"))
		if Protocol.as_string(item.get("id")) == id:
			return rgb
		if Protocol.as_string(item.get("id")) == default_id:
			fallback = rgb
	return fallback


## 키 13개를 모두 채운 외형. 모르는 id·빠진 키는 기본값이다. Dictionary 가 아니면 모두 기본값이다
static func normalize(look: Variant) -> Dictionary:
	var source := Protocol.as_dict(look)
	var out: Dictionary = {}
	for key: String in KEYS:
		var id := Protocol.as_string(source.get(key))
		out[key] = id if values(key).has(id) else default_of(key)
	return out


## 값이 다른 신체 키. 키 순서(`CHOICE_KEYS`)다. 옷 키는 고르지 않으므로 세지 않는다
static func changed_keys(before: Variant, after: Variant) -> Array[String]:
	var a := normalize(before)
	var b := normalize(after)
	var out: Array[String] = []
	for key: String in CHOICE_KEYS:
		if a[key] != b[key]:
			out.append(key)
	return out


## 그 키의 값을 카탈로그 순서로 delta 만큼 넘긴다(끝에서 처음으로 돈다)
static func stepped(look: Dictionary, key: String, delta: int) -> Dictionary:
	var out := normalize(look)
	var ids := values(key)
	if ids.is_empty():
		return out
	var index := maxi(0, ids.find(Protocol.as_string(out.get(key))))
	out[key] = ids[posmod(index + delta, ids.size())]
	return out


## 1부터 센 순번. 화면의 "n / 전체" 가 쓴다
static func ordinal(key: String, id: String) -> int:
	return values(key).find(id) + 1


## keys 만 무작위로 고른다. 나머지 키는 base 값(정규화)이다
static func random_look(rng: RandomNumberGenerator, keys: Array[String] = KEYS, base: Variant = {}) -> Dictionary:
	var out := normalize(base)
	for key: String in keys:
		var ids := values(key)
		out[key] = ids[rng.randi_range(0, ids.size() - 1)] if not ids.is_empty() else ""
	return out


static func _parts() -> Dictionary:
	return Protocol.as_dict(catalog().get("parts"))


static func _palette(key: String) -> Array:
	var name := Protocol.as_string(Protocol.as_dict(Protocol.as_dict(catalog().get("colours")).get(key)).get("palette"))
	return Protocol.as_array(Protocol.as_dict(catalog().get("palettes")).get(name))
