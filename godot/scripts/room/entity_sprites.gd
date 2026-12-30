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

## 그림 열쇠 → 미리 구운 그림(item 174, `NpcSheet` 짜임). 표는 `tools/npc_bake` 가 `resources/looks/npc_looks.json` 에서
## 만든 `NpcSheetPaths` 다. 이 표의 그림은 모두 `NpcSheet` 한 장(방·전투 서기 칸)이고, 방·전투 화면이 그 칸을 그린다.
const PATHS: Dictionary = NpcSheetPaths.PATHS

## 그림이 없을 때 그리는 기본 도형(`RoomPainter.draw_actor`)
const SHAPE_PERSON := "person"
const SHAPE_SMALL_PERSON := "small_person"
## 작은 사람형에 고유 색(`RoomPainter.SHAPE_COLOURS`)을 쓴다
const SHAPE_GOBLIN := "goblin"
## 고블린 굴(item 193)의 고블린 넷. 수풀 고블린 몸에 역할 차림을 얹어 그린다(`GoblinPainter`)
const SHAPE_GOBLIN_WARREN := "goblin_warren"
const SHAPE_GOBLIN_SPEARMAN := "goblin_spearman"
const SHAPE_GOBLIN_SLINGER := "goblin_slinger"
const SHAPE_GOBLIN_BOSS := "goblin_boss"
## 코볼드(개만 한 비늘 사람형)와 머리 하나 큰 우두머리. 고유 색을 쓴다(R9.10).
## 넷은 차림과 손에 든 것으로 가른다(`KoboldPainter`). SHAPE_KOBOLD 는 역할 없는 코볼드다
const SHAPE_KOBOLD := "kobold"
const SHAPE_KOBOLD_SCAVENGER := "kobold_scavenger"
const SHAPE_KOBOLD_SLINGER := "kobold_slinger"
const SHAPE_KOBOLD_TRAPPER := "kobold_trapper"
const SHAPE_KOBOLD_CHIEF := "kobold_chief"
const SHAPE_BEAST := "beast"
const SHAPE_SMALL_BEAST := "small_beast"
## 바깥 소굴의 짐승 둘(BeastPainter). 작은 쥐와 실루엣으로 가른다
const SHAPE_FERAL_DOG := "feral_dog"
const SHAPE_WILD_BOAR := "wild_boar"
## 굴에 숨은 짐승(BeastPainter)
const SHAPE_CAVE_LURKER := "cave_lurker"
## 이 소속의 몬스터는 표에 없어도 짐승으로 그린다
const BEAST_FACTION := "animals"
## 이 도형의 몬스터가 적대면 무기 표식을 더한다(owner 결정 2026-12-04)
const HUMANOID_SHAPES: Array[String] = [
	SHAPE_PERSON, SHAPE_SMALL_PERSON, SHAPE_GOBLIN, SHAPE_KOBOLD, SHAPE_KOBOLD_SCAVENGER,
	SHAPE_KOBOLD_SLINGER, SHAPE_KOBOLD_TRAPPER, SHAPE_KOBOLD_CHIEF, SHAPE_GOBLIN_WARREN,
	SHAPE_GOBLIN_SPEARMAN, SHAPE_GOBLIN_SLINGER, SHAPE_GOBLIN_BOSS,
]
const ARMED_DISPOSITION := "hostile"
## 그림 열쇠 → 기본 도형. 서버가 체형·크기를 보내지 않아 템플릿 열쇠로 정한다.
## 표에 없는 몬스터는 소속이 `BEAST_FACTION` 이면 짐승, 아니면 사람형이다.
const SHAPES: Dictionary = {
	"monster/template_small_rat": SHAPE_SMALL_BEAST,
	"monster/template_cave_lurker": SHAPE_CAVE_LURKER,
	"monster/template_forest_goblin": SHAPE_GOBLIN,
	# 코볼드 굴(design-kobold-den 4장)
	"monster/template_kobold_scavenger": SHAPE_KOBOLD_SCAVENGER,
	"monster/template_kobold_slinger": SHAPE_KOBOLD_SLINGER,
	"monster/template_kobold_trapper": SHAPE_KOBOLD_TRAPPER,
	"monster/template_kobold_chieftain": SHAPE_KOBOLD_CHIEF,
	# 바깥 소굴(mob-lairs). 바깥 코볼드는 던전 뒤짐꾼과 같은 도형이다
	"monster/template_kobold_scavenger_surface": SHAPE_KOBOLD_SCAVENGER,
	"monster/template_feral_dog": SHAPE_FERAL_DOG,
	"monster/template_wild_boar": SHAPE_WILD_BOAR,
	# 고블린 굴(item 193)
	"monster/template_warren_goblin": SHAPE_GOBLIN_WARREN,
	"monster/template_goblin_spearman": SHAPE_GOBLIN_SPEARMAN,
	"monster/template_goblin_slinger": SHAPE_GOBLIN_SLINGER,
	"monster/template_goblin_rust_helm": SHAPE_GOBLIN_BOSS,
}

static var _key_regex: RegEx = null
## 경로 → 읽은 그림
static var _loaded: Dictionary = {}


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


## 그림이 없을 때 그릴 기본 도형. 몬스터만 열쇠 후보와 소속으로 고르고 나머지는 사람형이다.
static func shape_of(entity: Dictionary, shapes: Dictionary = SHAPES) -> String:
	if Protocol.as_string(entity.get("kind")) != ActionRules.KIND_MONSTER:
		return SHAPE_PERSON
	for key: String in candidates(entity):
		if shapes.has(key):
			return Protocol.as_string(shapes[key])
	if Protocol.as_string(entity.get("faction_id")) == BEAST_FACTION:
		return SHAPE_BEAST
	return SHAPE_PERSON


## 무기 표식을 더할지. 적대인 사람형 몬스터다. 고유 색 도형도 이것으로 적대임을 보인다.
static func is_armed(entity: Dictionary, shapes: Dictionary = SHAPES) -> bool:
	return (Protocol.as_string(entity.get("kind")) == ActionRules.KIND_MONSTER
		and Protocol.as_string(entity.get("disposition")) == ARMED_DISPOSITION
		and HUMANOID_SHAPES.has(shape_of(entity, shapes)))


## 몬스터·NPC 엔티티가 미리 구운 그림(`NpcSheet`)을 쓰는지. 표에 있고 파일이 있으면 참
static func is_sheet(entity: Dictionary, paths: Dictionary = PATHS) -> bool:
	if Protocol.as_string(entity.get("kind")) != ActionRules.KIND_MONSTER:
		return false
	return texture_of(resolve(entity, paths), paths) != null


## 열쇠의 그림. 표에 없거나 파일이 없으면 null(자리표시자 도형으로 그린다).
static func texture_of(key: String, paths: Dictionary = PATHS) -> Texture2D:
	var path := Protocol.as_string(paths.get(key))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	# 붙잡아 둔다. 그리는 쪽이 그리기 명령만 남기고 손을 놓으면 그림이 풀려 흰 칸으로 그려진다(전투 무대)
	var kept: Variant = _loaded.get(path)
	if kept is Texture2D:
		return kept
	var texture := load(path) as Texture2D
	if texture != null:
		_loaded[path] = texture
	return texture


static func is_valid_key(key: String) -> bool:
	if _key_regex == null:
		_key_regex = RegEx.create_from_string(KEY_PATTERN)
	return _key_regex.search(key) != null


static func _add(keys: Array[String], key: String) -> void:
	if is_valid_key(key) and not keys.has(key):
		keys.append(key)
