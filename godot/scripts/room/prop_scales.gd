class_name PropScales
extends RefCounted

## 방 사물 그림의 크기 배율 표(item 176). 사물 크기를 캐릭터 키에 맞추는 곳은 여기 하나다.
##
## 기준: 캐릭터 키(1.75m)를 1.0 으로 둔다. 외형 3D 굽기 그림에서 키는 화면 60px 다
## (`Look3DStudio.HEIGHT_PX` 120 을 절반으로 그린다). 투영은 2:1(고도 30도)이라 세로 1m 가 34.3px,
## 바닥 칸(96x48 마름모)의 한 변은 1.71m 로 키의 0.98배다. 칸 한 변을 세운 높이는 58.8px 다.
##
## Kenney 미니어처는 칸 한 변이 약 2.5m 인 세계로 그려져 우리 칸에 그대로 놓으면 실물의 0.6~0.7배로
## 보인다. 그래서 대부분 1.5 안팎으로 키운다. 칸 가장자리에 붙은 조각(울타리·버팀목·사다리·굴뚝·문기둥)은
## 키우면 가장자리에서 떨어지므로 1 로 둔다. 바닥 층(깔개)·벽 층 그림은 이 표를 쓰지 않는다(늘 1).
## 벽 높이는 `WallSets.WALL_SCALE` 로 키의 약 1.5배다(item 175). 책장은 그보다 낮은 1.16 이다.
##
## 높이 재기(`height_of`): Kenney 미니어처는 칸에 놓인 상자로 보고 (그림 높이 - 그림 폭/2) 다.
## 바닥 면이 화면에서 폭의 절반 높이를 차지하기 때문이다. 한 방향 자연물(`KenneyArt` 의 mirror)은
## 발에서 맨 위까지다. 기준 표와 잰 값은 docs/kenney-art.md "크기 배율" 과 같다.

## 캐릭터 키(배율 1 화면 px)
const CHARACTER_PX := 60.0
## 이 알파(0..1) 이하는 그림자로 보고 재지 않는다
const SOLID_ALPHA := 0.5
## 종류 → 캐릭터 키 대비 높이 범위 [최소, 최대]
const KINDS := {
	# 바닥에 붙은 것: 어린 작물·꽃밭·판자 단
	"ground": [0.0, 0.25],
	# 무릎: 자루·닫힌 궤·나무 더미·뼈 무더기·쓰러진 가구·풀포기·짚단 한 층
	"low": [0.15, 0.45],
	# 앉는 것: 등받이 없는 긴 의자 0.3, 등받이 의자 0.55
	"seat": [0.25, 0.65],
	# 허리: 통·상자·탁자·진열장·계산대·제단·모루·수레·쌓은 짚·관목
	"waist": [0.35, 0.65],
	# 가슴: 반 책장·독서대·촛대·횃대·다 자란 작물·덤불·바위·수정
	"chest": [0.6, 1.0],
	# 키보다 큰 것: 책장·대장로
	"tall": [1.0, 1.4],
	# 기둥: 돌기둥·조각 기둥·버섯 기둥
	"pillar": [1.3, 1.8],
	# 나무
	"tree": [2.0, 4.0],
	# 칸 가장자리 조각. 배율 1 고정이고 높이는 가늠만 한다
	"edge": [0.4, 1.6],
}
const KIND_EDGE := "edge"
const KIND_TREE := "tree"
## 그린 폭이 이 칸 수를 넘지 않는다(나무 제외). 넘으면 옆 칸을 덮는다. 여러 칸을 덮는 사물(`tiles_of`)은 그 칸 수까지다
const MAX_WIDTH_TILES := 1.1

## 사물 키(방향 접미사 없이) → [종류, 배율] 또는 [종류, 배율, 덮는 칸]. object 층 사물만 둔다.
## 덮는 칸 n 은 사물 칸을 가운데로 한 n x n 칸이다(홀수, 없으면 1). 여러 칸짜리 사물은 여기 한 곳에만 적는다
const PROPS := {
	# 서재 팩
	"prop/shelf": ["chest", 1.35],
	"prop/bookcase": ["tall", 1.35],
	"prop/bookcase_wide": ["tall", 1.35],
	"prop/bookcase_empty": ["tall", 1.35],
	"prop/bookcase_glass": ["tall", 1.35],
	"prop/bookcase_destroyed": ["tall", 1.35],
	"prop/cloth_bolts": ["chest", 1.0],
	"prop/cloth_pile": ["waist", 1.0],
	"prop/bookcase_fallen": ["low", 1.2],
	"prop/broken_furniture": ["low", 1.2],
	"prop/display_case": ["waist", 1.25],
	"prop/display_case_sword": ["waist", 1.25],
	"prop/display_case_open": ["waist", 1.25],
	"prop/display_case_books": ["waist", 1.25],
	"prop/weapon_rack": ["waist", 1.25],
	"prop/shield_rack": ["waist", 1.25],
	"prop/sarcophagus": ["low", 1.0],
	"prop/sarcophagus_open": ["low", 1.0],
	"prop/records_pile": ["waist", 1.25],
	"prop/table": ["waist", 1.8],
	"prop/map_table": ["waist", 1.8],
	"prop/table_decorated": ["waist", 1.8],
	"prop/altar": ["waist", 1.8],
	"prop/altar_stone": ["waist", 1.8],
	"prop/table_chairs": ["waist", 1.8],
	"prop/table_decorated_chairs": ["waist", 1.8],
	"prop/table_large": ["waist", 1.6],
	"prop/candles": ["chest", 1.4],
	"prop/candle_stand": ["chest", 1.4],
	"prop/torch": ["chest", 1.5],
	"prop/lectern": ["chest", 1.6],
	"prop/signpost": ["chest", 1.8],
	"prop/chair": ["seat", 1.7],
	"prop/pew": ["seat", 1.7],
	# 농장 팩
	"prop/hay": ["waist", 1.5],
	"prop/hay_bales": ["low", 1.5],
	"prop/straw_pallet": ["low", 1.5],
	"prop/crates": ["low", 1.6],
	"prop/bundles": ["low", 1.5],
	"prop/sack": ["low", 1.5],
	"prop/crop_row": ["chest", 1.4],
	"prop/corn_young": ["ground", 1.5],
	"prop/plank_stage": ["ground", 1.0],
	"prop/horse_stall": [KIND_EDGE, 1.0],
	"prop/fence_low": [KIND_EDGE, 1.0],
	"prop/fence_low_broken": [KIND_EDGE, 1.0],
	"prop/fence_high": [KIND_EDGE, 1.0],
	"prop/fence_high_broken": [KIND_EDGE, 1.0],
	"prop/ladder": [KIND_EDGE, 1.0],
	"prop/tool_rack": [KIND_EDGE, 1.0],
	"prop/chimney": [KIND_EDGE, 1.0],
	"prop/forge": ["tall", 1.0],
	"prop/hearth": [KIND_EDGE, 1.0],
	# Dungeon 팩
	"prop/barrel": ["waist", 1.5],
	"prop/barrels": ["waist", 1.5],
	"prop/barrels_stacked": ["waist", 1.5],
	"prop/chest": ["low", 1.5],
	"prop/safe": ["chest", 1.0],
	"prop/chest_open": ["waist", 1.5],
	"prop/wooden_crate": ["waist", 1.5],
	"prop/anvil": ["waist", 1.5],
	"prop/wooden_crates": ["waist", 1.5],
	"prop/wooden_pile": ["low", 1.5],
	"prop/junk_pile": ["low", 1.5],
	"prop/bone_pile": ["low", 1.0],
	"prop/table_short": ["waist", 1.75],
	"prop/table_short_chairs": ["waist", 1.75],
	"prop/table_round": ["waist", 1.75],
	"prop/table_round_chairs": ["waist", 1.75],
	"prop/table_broken": ["low", 1.75],
	"prop/bench": ["seat", 1.25],
	"prop/stool": ["seat", 1.7],
	"prop/stone_pillar": ["pillar", 1.5],
	"prop/mushroom_pillar": ["pillar", 1.0],
	"prop/stalagmite": ["chest", 1.0],
	"prop/wooden_posts": [KIND_EDGE, 1.0],
	"prop/wooden_frame": [KIND_EDGE, 1.0],
	"prop/banner": [KIND_EDGE, 1.0],
	"prop/tack_rack": [KIND_EDGE, 1.0],
	"prop/gate_pillar": [KIND_EDGE, 1.0],
	# 야외 자연물(한 방향 그림)
	"prop/rock": ["chest", 1.0],
	"prop/shrub": ["waist", 1.0],
	"prop/bush": ["chest", 1.0],
	"prop/crystal": ["chest", 1.2],
	"prop/grass_tuft": ["low", 0.5],
	"prop/tree": [KIND_TREE, 1.6],
	# 코볼드 굴(item 173 C5, `tools/den-art.py`). 뼈 무더기·버섯 기둥과 함께 기준 크기로 그려 배율 1 이다
	"prop/dawn_shaft": ["pillar", 1.0],
	"prop/kobold_snare": ["ground", 1.0],
	"prop/kobold_snare_sprung": ["low", 1.0],
	"prop/alva_table": ["waist", 1.0],
	"prop/claw_marks": ["ground", 1.0],
	# 들 수 있는 바닥 물건(item 184, `tools/item-art.py`). 기준 크기로 그려 배율 1 이다
	"prop/dead_rat": ["ground", 1.0],
	# 3D 모델 팩을 구운 그림(`tools/prop-render`). 미니어처와 같은 세계 크기로 구워 미니어처처럼 키운다
	"prop/bucket": ["low", 2.0],
	"prop/fire_pit": ["ground", 1.5],
	"prop/handcart": ["low", 2.0],
	"prop/cart_wheel": ["low", 1.5],
	# 광장 한가운데의 큰 분수대. 서버가 둘레 여덟 칸을 `blocked` 로 막는다
	"prop/fountain": ["low", 1.0, 3],
	"prop/bedroll": ["ground", 1.5],
	"prop/jar": ["waist", 2.0],
	"prop/fingerpost": ["chest", 1.6],
	"prop/coffin": ["low", 1.5],
	"prop/altar_block": ["waist", 1.5],
	"prop/smith_anvil": ["waist", 2.0],
	"prop/stump": ["low", 1.5],
	"prop/rock_spire": ["chest", 2.0],
	"prop/hanging_banner": [KIND_EDGE, 1.0],
	"prop/straw_mat": ["ground", 1.5],
	# 짚자리 그림 위에 누운 사람을 얹은 그림이라 짚자리와 같은 배율이다
	"prop/sleeper_mat_a": ["ground", 1.5],
	"prop/sleeper_mat_b": ["ground", 1.5],
	"prop/sleeper_mat_c": ["ground", 1.5],
	"prop/sleeper_wall_b": ["seat", 1.0],
	"prop/sleeper_wall_c": ["seat", 1.0],
	"prop/plank_screen": ["chest", 1.0],
	"prop/long_bench": ["low", 2.0],
	"prop/cot": ["low", 1.5],
	"prop/brazier": ["low", 2.0],
	"prop/trough": ["ground", 1.6],
	"prop/campfire": ["low", 1.5],
	"prop/cauldron": ["low", 2.0],
	"prop/well": ["chest", 1.0],
	"prop/scarecrow": ["chest", 1.5],
	"prop/weapon_stand": ["chest", 1.0],
	# 화면 크기 그대로 구운 그림(item 270). 카운터는 폭이 꼭 한 칸이라 배율을 바꾸면 이어지지 않는다
	"prop/flowerbed": ["low", 1.0],
	"prop/coat_rack": ["chest", 1.0],
	"prop/counter": ["waist", 1.0],
	"prop/cart": ["low", 1.0],
	"prop/stall": ["chest", 1.0],
	# 게시판은 서 있는 판이라 판 위가 사람 어깨쯤이다(배율 1 이면 허리 높이로 작게 보였다)
	"prop/notice_board": ["chest", 1.5],
	"prop/inn_sign": [KIND_EDGE, 1.0],
	"prop/wall_torch": [KIND_EDGE, 1.0],
	"prop/fireplace": [KIND_EDGE, 1.0],
	# 방 채우기에서 고른 사물(item 281). tavern_table 은 table 과 배율이 같아야 이어진다
	"prop/rat_trap": ["low", 1.0],
	"prop/banner_pole": ["tall", 1.0],
	"prop/washtub": ["low", 1.0],
	"prop/tavern_table": ["waist", 1.8],
	"prop/inn_sign_post": ["tall", 1.0],
	# 방 채우기에서 고른 사물 둘째 묶음(item 281, 294). 벼랑 턱과 담, 아치는 칸 변에 닿는 조각이라 배율을 바꾸면 틈이 생긴다
	"prop/cliff_lip": ["ground", 1.0],
	"prop/cliff_lip_b": ["ground", 1.0],
	"prop/cliff_lip_c": ["ground", 1.0],
	"prop/fallen_log": ["low", 1.0],
	"prop/wildflowers": ["low", 1.0],
	"prop/reeds": ["chest", 1.0],
	"prop/bramble": ["low", 1.0],
	"prop/hanging_herbs": ["low", 1.0],
	"prop/low_wall": ["waist", 1.0],
	"prop/low_wall_broken": ["chest", 1.0],
	"prop/ruin_arch_left": [KIND_EDGE, 1.0],
	"prop/ruin_arch_middle": [KIND_EDGE, 1.0],
	"prop/ruin_arch_right": [KIND_EDGE, 1.0],
	"prop/firewood": ["low", 1.0],
	"prop/debris_heap": ["low", 1.0],
	# 방 채우기에서 고른 사물 셋째 묶음(item 324). 목재 더미와 벽 밑동은 옆 칸과 이어져 배율을 바꾸면 틈이 생긴다
	"prop/lumber_stack": ["low", 1.0],
	"prop/dressed_stone": ["waist", 1.0],
	"prop/wall_footing": ["ground", 1.0],
	"prop/candle_shelf": ["low", 1.0],
	"prop/stall_ruined": ["chest", 1.0],
}


## sprite 키(방향 접미사 포함)의 배율. 표에 없으면 1.
static func scale_of(sprite: String) -> float:
	var row := _row(sprite)
	return float(row[1]) if row.size() >= 2 else 1.0


## sprite 키의 종류. 표에 없으면 빈 문자열.
static func kind_of(sprite: String) -> String:
	var row := _row(sprite)
	return Protocol.as_string(row[0]) if row.size() >= 2 else ""


## 그림이 덮는 칸 수 n(n x n). 그림의 발 기준점(`KenneyArt.draw_rect`), 막힌 칸 그리기(`RoomShape`), 폭 상한이 쓴다.
static func tiles_of(sprite: String) -> int:
	var row := _row(sprite)
	return Protocol.as_int(row[2], 1) if row.size() >= 3 else 1


## 사물이 덮는 칸 → true. 사물 칸이 가운데이고 격자 밖은 뺀다.
static func footprint_of(sprite: String, cell: Vector2i) -> Dictionary:
	var result: Dictionary = {}
	var reach := tiles_of(sprite) / 2
	for dy: int in range(-reach, reach + 1):
		for dx: int in range(-reach, reach + 1):
			var at := cell + Vector2i(dx, dy)
			if IsoGrid.in_bounds(at):
				result[at] = true
	return result


## sprite 키의 잰 크기 {height, width: 배율 1 화면 px, ratio: 배율을 곱한 키 대비 높이}.
## 그림이 없거나 object 층이 아니면 빈 사전. 앞면(`s`) 그림으로 잰다.
static func measure(sprite: String) -> Dictionary:
	var entry := KenneyArt.prop_entry(sprite)
	if Protocol.as_string(entry.get("layer")) != KenneyArt.LAYER_OBJECT:
		return {}
	var texture := KenneyArt.texture_of(Protocol.as_string(entry.get("ref")))
	if texture == null:
		return {}
	var image := texture.get_image()
	if image == null:
		return {}
	var key := Protocol.as_string(KenneyArt.split_key(sprite).get("key"))
	var upright := Protocol.as_bool(Protocol.as_dict(KenneyArt.PROPS.get(key)).get("mirror"))
	var height := height_of(image, upright)
	return {"height": height, "width": width_of(image), "ratio": height * scale_of(sprite) / CHARACTER_PX}


## 그림(배율 1)의 사물 높이(화면 px). upright: 한 방향 자연물처럼 발에서 맨 위까지 잰다.
## 아니면 칸에 놓인 상자로 보고 (높이 - 폭/2) 다. 눈에 보이는 픽셀이 없으면 0.
static func height_of(image: Image, upright: bool) -> float:
	var solid := solid_rect(image)
	if solid.size == Vector2i.ZERO:
		return 0.0
	if upright:
		var foot_y := image.get_height() - KenneyArt.FOOT_ABOVE_BOTTOM / KenneyArt.DRAW_SCALE
		return (foot_y - solid.position.y) * KenneyArt.DRAW_SCALE
	return (solid.size.y - solid.size.x * 0.5) * KenneyArt.DRAW_SCALE


## 그림(배율 1)의 그린 폭(화면 px).
static func width_of(image: Image) -> float:
	return solid_rect(image).size.x * KenneyArt.DRAW_SCALE


## 알파가 `SOLID_ALPHA` 를 넘는 픽셀의 범위. Kenney 그림 옆 옅은 그림자는 뺀다.
static func solid_rect(image: Image) -> Rect2i:
	if image.is_compressed():
		image.decompress()
	var left := image.get_width()
	var top := image.get_height()
	var right := -1
	var bottom := -1
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			if image.get_pixel(x, y).a > SOLID_ALPHA:
				left = mini(left, x)
				right = maxi(right, x)
				top = mini(top, y)
				bottom = maxi(bottom, y)
	if right < 0:
		return Rect2i()
	return Rect2i(left, top, right - left + 1, bottom - top + 1)


static func _row(sprite: String) -> Array:
	var key := Protocol.as_string(KenneyArt.split_key(sprite).get("key"))
	return Protocol.as_array(PROPS.get(key))
