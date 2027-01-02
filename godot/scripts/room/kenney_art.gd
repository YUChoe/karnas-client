class_name KenneyArt
extends RefCounted

## 아이소 방 그림 등록표. Kenney 아이소 미니어처 팩(서재·농장·Dungeon, CC0)과 야외 팩
## (Kenney Isometric Landscape, OpenGameArt rubberduck 의 CC0 자연물), 코볼드 굴 그림(`den`,
## `tools/den-art.py` 가 사물을, `tools/prop-render/cave_build.py` 가 바위 벽과 바닥을 만든 것), 들 수 있는 바닥
## 물건 그림(`items`, `tools/item-art.py` 가 코드로 그린 것), 3D 모델 팩(Kenney 3D 키트, Poly Haven, KayKit,
## OpenGameArt, CC0)을 `tools/prop-render` 가 미니어처와 같은 각도·빛으로 네 방향 구운 그림(`kenney3d`, `polyhaven`,
## `kaykit`, `oga3d`, itch.io 의 `avramania`, `foolsfoundry`, `quaternius`)이다. `shapes` 는 같은 도구가 코드로 만든 모양을 구운 것이다.
##
## 사물·바닥의 그림을 이 표에서 찾는다. 표에 없거나 파일을 못 읽으면 `RoomPainter`
## 가 지금의 코드 그리기로 떨어진다. 벽 조각 세트는 `WallSets` 가 갖는다.
## 그림 참조는 `팩/파일이름` 이다. 미니어처는 `tools/kenney-resize.py`, 야외 팩은
## `tools/outdoor-resize.py` 가 이 파일에서 참조를 읽어 `<팩 폴더>/<이름>_<N|E|S|W>.png`
## 를 만든다. 야외 팩은 한 방향뿐이라 `_S` 하나다.
##
## 서버 계약은 위키 isometric-room-space design 10.1 이다. sprite 키는 `prop/<키>` 이며
## 끝에 `_n|_e|_s|_w` 가 붙으면 방향이다. 앞면이 보는 쪽이고 없으면 `s` 다.
## `carpet_end` 처럼 한 글자 조각으로 끝나지 않는 이름은 방향이 없다.
## 한 방향 그림(`mirror`)은 `_e` 가 원본, `_w` 가 좌우 반전이고, 그 밖에는 칸 좌표로
## 반전을 정해 같은 그림이 줄지어 똑같이 보이지 않게 한다.

## 팩 → 그림 폴더
const PACK_DIRS := {
	"library": "res://assets/kenney/library/",
	"farm": "res://assets/kenney/farm/",
	"dungeon": "res://assets/kenney/dungeon/",
	"landscape": "res://assets/kenney/landscape/",
	"trees": "res://assets/oga/trees/",
	"grassland": "res://assets/oga/grassland/",
	"stylized": "res://assets/oga/stylized_grassland/",
	"cave": "res://assets/oga/cave_extras/",
	"den": "res://assets/den/",
	"items": "res://assets/items/",
	"kenney3d": "res://assets/kenney3d/",
	"polyhaven": "res://assets/polyhaven/",
	"kaykit": "res://assets/kaykit/",
	"oga3d": "res://assets/oga3d/",
	"avramania": "res://assets/avramania/",
	"foolsfoundry": "res://assets/foolsfoundry/",
	"quaternius": "res://assets/quaternius/",
	"figures": "res://assets/figures/",
	"shapes": "res://assets/shapes/",
	"road": "res://assets/road/",
	"ruin": "res://assets/ruin/",
	"gate": "res://assets/gate/",
}
## 그림을 절반 크기로 그린다(배율 1.0 에서 2배 여유). 미니어처 192x384 → 96x192
const DRAW_SCALE := 0.5
## 칸 중심은 그림 아래 가운데에서 이만큼 위다. 미니어처 원본 (128, 448) 이며 캡처로 확인했다
const FOOT_ABOVE_BOTTOM := 24.0

const LAYER_FLOOR := "floor"
const LAYER_OBJECT := "object"
const LAYER_WALL := "wall"
const DEFAULT_DIR := "s"
## 우리 방향 → Kenney 파일 방향. 캡처로 확인한 대응이다
const FILE_DIR := {"n": "N", "e": "E", "s": "S", "w": "W"}

## 사물 키 → {ref, layer}. layer 기본값은 object.
## vary: 방향 파일이 크기가 다른 그림이고 칸 자리로 고른다.
## span: 벽 층 그림 한 장이 대신하는 벽 조각의 수(홀수, 놓은 칸이 가운데). 문도 함께 대신하고 높이를 늘리지 않는다.
## overlay: 벽 층이지만 벽 조각을 대신하지 않고 그 위에 겹쳐 그린다. tiles: 벽·바닥 층 그림의 폭(칸 수).
## covers: [x, y, 너비, 높이]. 놓은 칸에서 센 덮인 칸이다. 막혀 있어도 벽 덩어리로 세우지 않는다(`RoomShape`).
## floor: 깔개·흙 자국(깊이 정렬 밖, 바닥 바로 위). wall: 벽 줄 칸의 벽 조각 변주.
const PROPS := {
	# 지금 키에 그림만 붙인다
	"prop/shelf": {"ref": "library/bookcaseHalfBooks"},
	"prop/display_case": {"ref": "library/displayCase"},
	"prop/table": {"ref": "library/longTable"},
	"prop/map_table": {"ref": "shapes/mapTable"},
	"prop/candles": {"ref": "library/candleStandDouble"},
	"prop/broken_furniture": {"ref": "library/bookcaseFallen"},
	"prop/hay": {"ref": "farm/hayBalesStacked"},
	"prop/crates": {"ref": "farm/sacksCrate"},
	"prop/bundles": {"ref": "farm/sack"},
	"prop/crop_row": {"ref": "farm/corn"},
	"prop/dug_soil": {"ref": "farm/dirtFarmland", "layer": "floor"},
	"prop/horse_stall": {"ref": "farm/fenceHigh"},
	# 새 키
	"prop/bookcase": {"ref": "library/bookcaseBooks"},
	"prop/bookcase_wide": {"ref": "library/bookcaseWideBooks"},
	"prop/bookcase_empty": {"ref": "library/bookcaseEmpty"},
	"prop/bookcase_fallen": {"ref": "library/bookcaseFallen"},
	"prop/lectern": {"ref": "library/bookStand"},
	"prop/candle_stand": {"ref": "library/candleStand"},
	"prop/chair": {"ref": "library/libraryChair"},
	"prop/table_chairs": {"ref": "library/longTableChairs"},
	"prop/display_case_sword": {"ref": "library/displayCaseSword"},
	"prop/carpet": {"ref": "library/floorCarpet", "layer": "floor"},
	"prop/carpet_end": {"ref": "library/floorCarpetEnd", "layer": "floor"},
	"prop/carpet_small": {"ref": "library/floorCarpetSmall", "layer": "floor"},
	"prop/fence_low": {"ref": "farm/fenceLow"},
	"prop/fence_low_broken": {"ref": "farm/fenceLowBroken"},
	"prop/fence_high": {"ref": "farm/fenceHigh"},
	"prop/fence_high_broken": {"ref": "farm/fenceHighBroken"},
	"prop/corn_young": {"ref": "farm/cornYoung"},
	"prop/hay_bales": {"ref": "farm/hayBales"},
	"prop/sack": {"ref": "farm/sack"},
	"prop/ladder": {"ref": "farm/ladderStand"},
	"prop/chimney": {"ref": "farm/chimneyBase"},
	"prop/plank_stage": {"ref": "farm/planksHigh"},
	# 벽 줄 변주(판자 벽 방). 같은 칸의 벽 조각을 대신한다
	"prop/wall_window": {"ref": "farm/woodWallWindow", "layer": "wall"},
	"prop/wall_hole": {"ref": "farm/woodWallHole", "layer": "wall"},
	"prop/wall_support": {"ref": "farm/woodWallSupport", "layer": "wall"},
	# 돌 벽 조각(돌 벽 세트용). 같은 칸의 벽 조각을 대신한다
	"prop/stone_window": {"ref": "dungeon/stoneWallWindow", "layer": "wall"},
	"prop/stone_window_bars": {"ref": "dungeon/stoneWallWindowBars", "layer": "wall"},
	"prop/stone_hole": {"ref": "dungeon/stoneWallHole", "layer": "wall"},
	"prop/stone_column": {"ref": "dungeon/stoneWallColumn", "layer": "wall"},
	# 큰 성문. 출구 칸에 놓으면 벽 다섯 칸을 대신한다(`tools/gate-art.py`)
	"prop/great_gate": {"ref": "gate/greatGate", "layer": "wall", "span": 5, "tiles": 4},
	# Dungeon 팩 사물
	"prop/barrel": {"ref": "dungeon/barrel"},
	"prop/barrels": {"ref": "dungeon/barrels"},
	"prop/barrels_stacked": {"ref": "dungeon/barrelsStacked"},
	"prop/chest": {"ref": "dungeon/chestClosed"},
	"prop/chest_open": {"ref": "dungeon/chestOpen"},
	"prop/wooden_crate": {"ref": "dungeon/woodenCrate"},
	"prop/wooden_crates": {"ref": "dungeon/woodenCrates"},
	"prop/wooden_pile": {"ref": "dungeon/woodenPile"},
	"prop/table_short": {"ref": "dungeon/tableShort"},
	"prop/table_short_chairs": {"ref": "dungeon/tableShortChairs"},
	"prop/table_round": {"ref": "dungeon/tableRound"},
	"prop/table_round_chairs": {"ref": "dungeon/tableRoundChairs"},
	"prop/table_broken": {"ref": "dungeon/tableChairsBroken"},
	"prop/stool": {"ref": "dungeon/chair"},
	"prop/stone_pillar": {"ref": "dungeon/stoneColumn"},
	"prop/wooden_posts": {"ref": "dungeon/woodenSupports"},
	"prop/wooden_frame": {"ref": "dungeon/woodenSupportsBeam"},
	# 서재 팩 변종
	"prop/table_large": {"ref": "library/longTableLarge"},
	"prop/table_decorated": {"ref": "library/longTableDecorated"},
	"prop/table_decorated_chairs": {"ref": "library/longTableDecoratedChairs"},
	"prop/display_case_open": {"ref": "library/displayCaseOpen"},
	"prop/display_case_books": {"ref": "library/displayCaseBooks"},
	"prop/bookcase_glass": {"ref": "library/bookcaseGlass"},
	"prop/bookcase_destroyed": {"ref": "library/bookcaseDestroyed"},
	# 그림이 없던 서버 키의 대용품(owner 결정 2026-12-05). 대응표는 docs/kenney-art.md
	"prop/torch": {"ref": "library/candleStand"},
	"prop/bench": {"ref": "dungeon/tableShort"},
	"prop/pew": {"ref": "library/libraryChair"},
	"prop/straw_pallet": {"ref": "farm/hayBales"},
	"prop/gate_pillar": {"ref": "dungeon/stoneWallColumn"},
	"prop/weapon_rack": {"ref": "library/displayCaseSword"},
	"prop/shield_rack": {"ref": "library/displayCase"},
	"prop/tool_rack": {"ref": "farm/ladderStand"},
	"prop/tack_rack": {"ref": "dungeon/woodenSupports"},
	"prop/cloth_bolts": {"ref": "shapes/clothBolts"},
	"prop/cloth_pile": {"ref": "shapes/clothPile"},
	"prop/junk_pile": {"ref": "dungeon/woodenPile"},
	"prop/safe": {"ref": "shapes/safe"},
	"prop/altar": {"ref": "library/longTableDecorated"},
	"prop/altar_stone": {"ref": "library/longTableDecorated"},
	"prop/sarcophagus": {"ref": "shapes/sarcophagus"},
	"prop/sarcophagus_open": {"ref": "shapes/sarcophagusOpen"},
	"prop/records_pile": {"ref": "library/displayCaseBooks"},
	"prop/anvil": {"ref": "dungeon/woodenCrate"},
	"prop/forge": {"ref": "shapes/forge"},
	"prop/hearth": {"ref": "farm/chimneyBase"},
	"prop/banner": {"ref": "dungeon/woodenSupportsBeam"},
	"prop/signpost": {"ref": "library/bookStand"},
	"prop/puddle": {"ref": "dungeon/stoneInset", "layer": "floor"},
	"prop/water_puddle": {"ref": "shapes/waterPuddle", "layer": "floor"},
	"prop/water_pool": {"ref": "shapes/waterPool", "layer": "floor", "tiles": 4},
	"prop/cave_pool": {"ref": "shapes/cavePool", "layer": "floor", "tiles": 4, "covers": [-1, -1, 3, 4]},
	# 바위 벽에 난 틈. 바위 벽 방에서는 `RockWalls` 가 그 변의 조각을 이 그림으로 바꾼다
	"prop/rock_cleft": {"ref": "den/rockMouth33", "layer": "wall", "overlay": true},
	"prop/wall_carving": {"ref": "shapes/wallCarving", "layer": "wall", "overlay": true, "tiles": 2},
	# 코볼드 굴(item 173 C5, `tools/den-art.py`). 한 방향 그림이라 칸마다 반전으로 변주한다.
	# 올무는 무장(`kobold_snare`)과 풀림(`kobold_snare_sprung`) 두 그림이다(`ObjectArt`)
	"prop/bone_pile": {"ref": "den/bonePile", "mirror": true},
	"prop/mushroom_pillar": {"ref": "den/mushroomPillar", "mirror": true},
	"prop/dawn_shaft": {"ref": "den/dawnShaft", "mirror": true},
	"prop/kobold_snare": {"ref": "den/koboldSnare", "mirror": true},
	"prop/kobold_snare_sprung": {"ref": "den/koboldSnareSprung", "mirror": true},
	"prop/alva_table": {"ref": "den/alvaTable"},
	"prop/claw_marks": {"ref": "den/clawMarks", "mirror": true},
	# 석순. 크기가 다른 세 벌이 방향 파일(S, E, N)에 들어 있고 칸 자리로 고른다
	"prop/stalagmite": {"ref": "den/stalagmite", "vary": true},
	# 들 수 있는 바닥 물건(item 184, `tools/item-art.py`). `ObjectArt.LOOSE` 가 그림 열쇠와 잇는다
	"prop/dead_rat": {"ref": "items/deadRat", "mirror": true},
	# 야외 자연물(owner 결정 2026-12-05). 한 방향 그림이라 반전으로 변주한다
	"prop/rock": {"ref": "grassland/rock", "mirror": true},
	"prop/shrub": {"ref": "stylized/shrub", "mirror": true},
	"prop/crystal": {"ref": "cave/crystal", "mirror": true},
	"prop/tree": {"ref": "trees/tree", "mirror": true},
	"prop/bush": {"ref": "trees/bush", "mirror": true},
	"prop/grass_tuft": {"ref": "stylized/grass_tuft", "mirror": true},
	# 3D 모델 팩을 미니어처 각도·빛으로 구운 그림(`tools/prop-render`). 네 방향이다
	"prop/bucket": {"ref": "polyhaven/bucket"},
	"prop/fire_pit": {"ref": "polyhaven/firePit"},
	"prop/handcart": {"ref": "kenney3d/cart"},
	"prop/cart_wheel": {"ref": "kenney3d/cartWheel"},
	"prop/fountain": {"ref": "kenney3d/fountain"},
	"prop/bedroll": {"ref": "kenney3d/bedroll"},
	"prop/jar": {"ref": "kenney3d/jar"},
	"prop/fingerpost": {"ref": "kenney3d/fingerpost"},
	"prop/coffin": {"ref": "kenney3d/coffin"},
	"prop/altar_block": {"ref": "kenney3d/altarBlock"},
	"prop/smith_anvil": {"ref": "kenney3d/smithAnvil"},
	"prop/stump": {"ref": "kenney3d/stump"},
	"prop/rock_spire": {"ref": "kenney3d/rockSpire"},
	"prop/hanging_banner": {"ref": "kaykit/hangingBanner"},
	"prop/straw_mat": {"ref": "kaykit/strawMat"},
	"prop/long_bench": {"ref": "oga3d/longBench"},
	"prop/cot": {"ref": "oga3d/cot"},
	"prop/brazier": {"ref": "oga3d/brazier"},
	"prop/trough": {"ref": "oga3d/trough"},
	"prop/campfire": {"ref": "oga3d/campfire"},
	"prop/cauldron": {"ref": "oga3d/cauldron"},
	"prop/well": {"ref": "avramania/well"},
	"prop/scarecrow": {"ref": "avramania/scarecrow"},
	"prop/weapon_stand": {"ref": "avramania/weaponRack"},
	"prop/notice_board": {"ref": "foolsfoundry/noticeBoard"},
	# 배경 사람(posture-text): 짚자리에 누운 부상병, 벽에 기대어 잠든 사람. 굽기 도구가 외형을 구워 만든 그림이다
	"prop/sleeper_mat_a": {"ref": "figures/sleeperMatA"},
	"prop/sleeper_mat_b": {"ref": "figures/sleeperMatB"},
	"prop/sleeper_mat_c": {"ref": "figures/sleeperMatC"},
	"prop/sleeper_wall_b": {"ref": "figures/sleeperWallB"},
	"prop/sleeper_wall_c": {"ref": "figures/sleeperWallC"},
	# 판자 가림막(폐허 초소). 굽기 도구가 판자 도형으로 만든 그림이다
	"prop/plank_screen": {"ref": "figures/plankScreen"},
	# 대용품이던 키를 이름대로 바꾼 그림(item 270)
	"prop/flowerbed": {"ref": "shapes/flowerbed"},
	"prop/coat_rack": {"ref": "shapes/coatRack"},
	"prop/counter": {"ref": "shapes/counter"},
	"prop/cart": {"ref": "shapes/cartUpturned"},
	"prop/stall": {"ref": "avramania/stall"},
	"prop/inn_sign": {"ref": "foolsfoundry/hangingSign"},
	"prop/wall_torch": {"ref": "foolsfoundry/wallTorch"},
	"prop/fireplace": {"ref": "foolsfoundry/fireplace"},
	# 방 채우기에서 고른 사물(item 281). tavern_table 은 긴 탁자 그림 위에 식기를 얹어 구워 옆 칸의 table 과 이어진다
	"prop/rat_trap": {"ref": "shapes/ratTrap"},
	"prop/banner_pole": {"ref": "quaternius/bannerPole"},
	"prop/washtub": {"ref": "shapes/washtub"},
	"prop/tavern_table": {"ref": "foolsfoundry/tavernTable"},
	"prop/inn_sign_post": {"ref": "shapes/innSignPost"},
	# 방 채우기에서 고른 사물 둘째 묶음(item 281, 294). ruin_arch 는 세 칸에 left, middle, right 를 나란히 놓아 아치 하나가 된다
	"prop/cliff_lip": {"ref": "shapes/cliffLip"},
	"prop/cliff_lip_b": {"ref": "shapes/cliffLipB"},
	"prop/cliff_lip_c": {"ref": "shapes/cliffLipC"},
	"prop/fallen_log": {"ref": "shapes/fallenLog"},
	"prop/wildflowers": {"ref": "shapes/wildflowers"},
	"prop/reeds": {"ref": "shapes/reeds"},
	"prop/bramble": {"ref": "shapes/bramble"},
	"prop/hanging_herbs": {"ref": "shapes/hangingHerbs"},
	"prop/low_wall": {"ref": "dungeon/stoneWallHalf"},
	"prop/low_wall_broken": {"ref": "dungeon/stoneWallBrokenLeft"},
	"prop/ruin_arch_left": {"ref": "ruin/archLeft"},
	"prop/ruin_arch_middle": {"ref": "ruin/archMiddle"},
	"prop/ruin_arch_right": {"ref": "ruin/archRight"},
	"prop/firewood": {"ref": "foolsfoundry/firewood"},
	"prop/debris_heap": {"ref": "kenney3d/debrisHeap"},
	# 방 채우기에서 고른 사물 셋째 묶음(item 324). candle_shelf 는 벽에 붙는다
	"prop/lumber_stack": {"ref": "shapes/lumberStack"},
	"prop/dressed_stone": {"ref": "shapes/dressedStone"},
	"prop/wall_footing": {"ref": "oga3d/wallFooting"},
	"prop/candle_shelf": {"ref": "kaykit/candleShelf"},
	"prop/stall_ruined": {"ref": "shapes/stallRuined"},
}

## `floor` 값 → 바닥 타일. 없는 값은 코드로 그린다. tint 는 타일에 곱하는 색이다.
const FLOORS := {
	"farmland": {"ref": "farm/dirtFarmland"},
	"stable": {"ref": "farm/dirt"},
	"dirt": {"ref": "farm/dirt"},
	"planks": {"ref": "farm/planks"},
	"planks_old": {"ref": "farm/planksOld"},
	# 돌 바닥(Dungeon 팩 사암). 서버 데이터의 floor 값 그대로 쓴다
	"building": {"ref": "dungeon/stone"},
	"stone": {"ref": "dungeon/stone"},
	"castle": {"ref": "dungeon/stone"},
	"gate": {"ref": "dungeon/stone"},
	"archive": {"ref": "dungeon/stone"},
	"crypt": {"ref": "dungeon/stone"},
	# 동굴의 암반. 칸마다 다른 조각이라 `RockWalls.floor_ref` 가 파일 이름을 정한다
	"cave": {"ref": "den/rockFloor"},
	"ruins": {"ref": "dungeon/stoneUneven"},
	# 야외(Kenney Isometric Landscape 블록 윗면). tint 는 지형 고유색(`Terrain`)에 가깝게 맞춘다
	"grassland": {"ref": "landscape/grass"},
	"pasture": {"ref": "landscape/grass"},
	"hedge": {"ref": "landscape/grass", "tint": "b3d1b3"},
	"forest": {"ref": "landscape/grass", "tint": "8ccca6"},
	"wilderness": {"ref": "landscape/grass", "tint": "99bf99"},
	"field": {"ref": "landscape/sand", "tint": "e3cc5e"},
	"coast": {"ref": "landscape/sand"},
	"town": {"ref": "landscape/sand", "tint": "decfff"},
	"road": {"ref": "landscape/dirt", "tint": "c2c9ff"},
	"trail": {"ref": "landscape/dirt", "tint": "ddf8ff"},
	"water": {"ref": "landscape/water"},
}

static var _textures: Dictionary[String, Texture2D] = {}
static var _key_dir_regex: RegEx = null


## sprite 키 → {key, dir}. 끝이 `_[nesw]` 한 글자면 방향이다. 없으면 `s`.
## 방향을 뗀 키가 등록표에 없으면 키 전체로 다시 찾는다(`prop/torch` 처럼).
static func split_key(sprite: String) -> Dictionary:
	if _key_dir_regex == null:
		_key_dir_regex = RegEx.create_from_string("^(.+)_([nesw])$")
	if PROPS.has(sprite):
		return {"key": sprite, "dir": DEFAULT_DIR}
	var found := _key_dir_regex.search(sprite)
	if found != null:
		return {"key": found.get_string(1), "dir": found.get_string(2)}
	return {"key": sprite, "dir": DEFAULT_DIR}


## 사물 sprite 키의 등록 정보 {ref, layer, dir, overlay, tiles, span}. 등록표에 없으면 빈 사전.
static func prop_entry(sprite: String) -> Dictionary:
	var parts := split_key(sprite)
	var key: String = parts.get("key")
	if not PROPS.has(key):
		return {}
	var entry: Dictionary = PROPS[key]
	return {
		"ref": Protocol.as_string(entry.get("ref")),
		"layer": Protocol.as_string(entry.get("layer"), LAYER_OBJECT),
		"dir": parts.get("dir"),
		"overlay": Protocol.as_bool(entry.get("overlay")),
		"vary": Protocol.as_bool(entry.get("vary")),
		"tiles": Protocol.as_int(entry.get("tiles"), 1),
		"span": Protocol.as_int(entry.get("span"), 1),
	}


## 벽·바닥 층 그림이 덮는 칸(`covers`) → true. 격자 밖은 뺀다. 적지 않은 키는 빈 사전.
## covers 는 `_s` 기준이고, 서버가 굴 방을 돌릴 때처럼 s → e → n → w 로 반시계 90도씩 돌린다.
static func covered_cells(sprite: String, cell: Vector2i) -> Dictionary:
	var result: Dictionary = {}
	var parts := split_key(sprite)
	var covers := Protocol.as_array(Protocol.as_dict(PROPS.get(parts.get("key"))).get("covers"))
	if covers.size() != 4:
		return result
	for dy: int in range(Protocol.as_int(covers[3])):
		for dx: int in range(Protocol.as_int(covers[2])):
			var offset := Vector2i(Protocol.as_int(covers[0]) + dx, Protocol.as_int(covers[1]) + dy)
			for turn: int in range("senw".find(Protocol.as_string(parts.get("dir")))):
				offset = Vector2i(-offset.y, offset.x)
			var at := cell + offset
			if IsoGrid.in_bounds(at):
				result[at] = true
	return result


## 바닥 값의 타일 참조. 없으면 빈 문자열.
static func floor_ref(floor_key: String) -> String:
	return Protocol.as_string(Protocol.as_dict(FLOORS.get(floor_key)).get("ref"))


## 바닥 타일에 곱하는 색. 없으면 흰색.
static func floor_tint(floor_key: String) -> Color:
	var tint := Protocol.as_string(Protocol.as_dict(FLOORS.get(floor_key)).get("tint"))
	return Color.html(tint) if Color.html_is_valid(tint) else Color.WHITE


## 칸 `cell` 의 사물 그림을 좌우 반전하는가. 한 방향 그림(`mirror`)만 반전한다.
## `_e` 는 원본, `_w` 는 반전, 그 밖에는 칸 좌표로 정한다.
static func is_flipped(sprite: String, cell: Vector2i) -> bool:
	var parts := split_key(sprite)
	if not Protocol.as_bool(Protocol.as_dict(PROPS.get(parts.get("key"))).get("mirror")):
		return false
	match parts.get("dir"):
		"e":
			return false
		"w":
			return true
	return posmod(cell.x * 5 + cell.y * 3, 7) % 2 == 1


## 크기가 다른 그림을 방향 파일에 담은 사물(`vary`)이 칸 자리로 고르는 파일 방향.
static func varied_dir(cell: Vector2i) -> String:
	return ["s", "e", "n"][posmod(cell.x * 3 + cell.y * 5 + cell.x * cell.y, 7) % 3]


## 팩의 그림 폴더. 모르는 팩이면 빈 문자열.
static func pack_dir(pack: String) -> String:
	return Protocol.as_string(PACK_DIRS.get(pack))


## 그림 파일 경로. 방향 파일이 없으면 `S`. 하나도 없으면 빈 문자열.
static func path_of(ref: String, dir: String) -> String:
	var parts := ref.split("/")
	if parts.size() != 2 or not PACK_DIRS.has(parts[0]):
		return ""
	for letter: String in [FILE_DIR.get(dir, "S"), "S"]:
		var path := "%s%s_%s.png" % [pack_dir(parts[0]), parts[1], letter]
		if ResourceLoader.exists(path):
			return path
	return ""


## 참조와 방향의 그림. 없으면 null(호출하는 쪽이 코드 그리기로 떨어진다).
static func texture_of(ref: String, dir: String = DEFAULT_DIR) -> Texture2D:
	var cache_key := ref + "|" + dir
	if _textures.has(cache_key):
		return _textures[cache_key]
	var path := path_of(ref, dir)
	var texture: Texture2D = null
	if not path.is_empty():
		texture = load(path) as Texture2D
	_textures[cache_key] = texture
	return texture


## 칸 중심 `foot` 에 그림을 놓는다. modulate 로 밤을 어둡게 한다. flip 이면 좌우 반전.
## scale: 사물 크기 배율, tiles: 덮는 칸 수(`PropScales`). 칸 중심을 기준으로 키운다.
static func draw(
	canvas: CanvasItem, texture: Texture2D, foot: Vector2, modulate: Color = Color.WHITE,
	flip: bool = false, scale: float = 1.0, tiles: int = 1
) -> void:
	canvas.draw_texture_rect(texture, draw_rect(texture.get_size(), foot, flip, scale, tiles), false, modulate)


## 그림 크기 `texture_size` 의 그리기 사각형. 그림 크기의 절반으로 그리고, 아래 가운데에서
## `FOOT_ABOVE_BOTTOM` 위가 칸 중심 `foot` 이다. flip 이면 폭만 음수다. Godot 는 폭이 음수면
## 같은 자리에서 좌우만 뒤집어 그리므로 위치를 옮기지 않는다(옮기면 폭만큼 오른쪽으로 밀린다).
## scale 은 그림 속 칸 중심이 `foot` 에 머물도록 키운다(발 기준점이 그대로다).
## 여러 칸을 덮는 그림(tiles)은 앞쪽 칸이 들어갈 만큼 칸 중심이 `tiles` 배 위에 있다.
static func draw_rect(
	texture_size: Vector2, foot: Vector2, flip: bool = false, scale: float = 1.0, tiles: int = 1
) -> Rect2:
	var size := texture_size * DRAW_SCALE * scale
	var position := foot - Vector2(size.x * 0.5, size.y - FOOT_ABOVE_BOTTOM * tiles * scale)
	if flip:
		size.x = -size.x
	return Rect2(position, size)
