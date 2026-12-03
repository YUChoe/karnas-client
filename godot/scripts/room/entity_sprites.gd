class_name EntitySprites
extends RefCounted

## 엔티티 그림 열쇠(sprite) → 그림 경로 표(아이소 tasks 4.2).
##
## 서버 계약은 `docs/protocol/entities.md` "그림 열쇠" 다. 서버가 보낸 `sprite` 의 그림이
## 표에 없으면 다음 단계로 떨어뜨린다.
##
## - 몬스터: `sprite` → `sprite_template` → `default/monster_<disposition>` → `default/monster`
## - 그 밖(물건·플레이어): `sprite` → `default/<kind>`
##
## `sprite` 가 없는 옛 서버의 엔티티는 기본 열쇠부터 본다. 마지막 기본 열쇠까지 표에
## 그림이 없으면 그 기본 열쇠를 돌려주고, 화면은 지금의 자리표시자 도형(`RoomPainter`)
## 으로 그린다. 아이소 화면과 초상화가 같은 열쇠·표를 쓴다. 초상화가 다른 그림을
## 쓰게 되면 같은 열쇠로 표만 따로 두고 `resolve` 의 `paths` 로 넘긴다.

const DEFAULT_PREFIX := "default/"
const DEFAULT_MONSTER := "default/monster"
## 서버 계약과 같은 열쇠 형식
const KEY_PATTERN := "^[a-z0-9_]+(/[a-z0-9_]+)*$"

## 그림 열쇠 → 리소스 경로. 그림 파일이 생기면 한 줄씩 더한다.
## 예: "npc/merchant_wilmer": "res://resources/sprites/npc/merchant_wilmer.png",
const PATHS: Dictionary = {}

static var _key_regex: RegEx = null


## 고를 열쇠를 앞에서부터. 형식이 틀린 값과 겹치는 값은 뺀다.
static func candidates(entity: Dictionary) -> Array[String]:
	var keys: Array[String] = []
	var kind := Protocol.as_string(entity.get("kind"))
	_add(keys, Protocol.as_string(entity.get("sprite")))
	if kind == ActionRules.KIND_MONSTER:
		_add(keys, Protocol.as_string(entity.get("sprite_template")))
		var disposition := Protocol.as_string(entity.get("disposition"))
		if not disposition.is_empty():
			_add(keys, DEFAULT_MONSTER + "_" + disposition)
		_add(keys, DEFAULT_MONSTER)
	elif not kind.is_empty():
		_add(keys, DEFAULT_PREFIX + kind)
	return keys


## 표에 그림이 있는 첫 열쇠. 없으면 마지막 기본 열쇠, 열쇠가 하나도 없으면 빈 문자열.
static func resolve(entity: Dictionary, paths: Dictionary = PATHS) -> String:
	var keys := candidates(entity)
	for key: String in keys:
		if paths.has(key):
			return key
	return keys.back() if not keys.is_empty() else ""


## 열쇠의 그림. 표에 없거나 파일이 없으면 null(자리표시자 도형으로 그린다).
static func texture_of(key: String, paths: Dictionary = PATHS) -> Texture2D:
	var path := Protocol.as_string(paths.get(key))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


static func is_valid_key(key: String) -> bool:
	if _key_regex == null:
		_key_regex = RegEx.create_from_string(KEY_PATTERN)
	return _key_regex.search(key) != null


static func _add(keys: Array[String], key: String) -> void:
	if is_valid_key(key) and not keys.has(key):
		keys.append(key)
