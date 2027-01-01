extends RefCounted

## 장식 키(`KenneyArt.PROPS`)의 한국어 이름. 조작 창의 목록에만 쓴다. 없는 키는 키를 그대로 보인다.

const NAMES := {
	"shelf": "선반", "display_case": "진열장", "table": "탁자", "map_table": "지도 탁자", "candles": "촛불",
	"broken_furniture": "부서진 가구", "hay": "건초", "crates": "상자 더미", "bundles": "꾸러미", "crop_row": "밭이랑",
	"dug_soil": "파낸 흙", "horse_stall": "마구간 칸", "bookcase": "책장", "bookcase_wide": "넓은 책장",
	"bookcase_empty": "빈 책장", "bookcase_fallen": "쓰러진 책장", "lectern": "독서대", "candle_stand": "촛대",
	"chair": "의자", "table_chairs": "탁자와 의자", "display_case_sword": "검 진열장", "carpet": "양탄자",
	"carpet_end": "양탄자 끝", "carpet_small": "작은 양탄자", "fence_low": "낮은 울타리",
	"fence_low_broken": "부서진 낮은 울타리", "fence_high": "높은 울타리", "fence_high_broken": "부서진 높은 울타리",
	"corn_young": "어린 옥수수", "hay_bales": "건초 더미", "sack": "자루", "ladder": "사다리", "chimney": "굴뚝",
	"plank_stage": "널빤지 단", "wall_window": "창문 벽", "wall_hole": "구멍 난 벽", "wall_support": "벽 받침",
	"stone_window": "돌벽 창문", "stone_window_bars": "돌벽 창살", "stone_hole": "구멍 난 돌벽", "stone_column": "돌기둥 벽",
	"barrel": "통", "barrels": "통 여러 개", "barrels_stacked": "쌓은 통", "chest": "궤짝", "chest_open": "열린 궤짝",
	"wooden_crate": "나무 상자", "wooden_crates": "나무 상자 여러 개", "wooden_pile": "나무 더미", "table_short": "짧은 탁자",
	"table_short_chairs": "짧은 탁자와 의자", "table_round": "둥근 탁자", "table_round_chairs": "둥근 탁자와 의자",
	"table_broken": "부서진 탁자", "stool": "걸상", "stone_pillar": "돌기둥", "wooden_posts": "나무 말뚝",
	"wooden_frame": "나무 틀", "table_large": "큰 탁자", "table_decorated": "차린 탁자",
	"table_decorated_chairs": "차린 탁자와 의자", "display_case_open": "열린 진열장", "display_case_books": "책 진열장",
	"bookcase_glass": "유리 책장", "bookcase_destroyed": "망가진 책장", "torch": "횃불", "bench": "벤치",
	"pew": "교회 긴 의자", "straw_pallet": "짚자리", "gate_pillar": "문기둥", "weapon_rack": "무기 걸이",
	"shield_rack": "방패 걸이", "tool_rack": "연장 걸이", "tack_rack": "마구 걸이", "cloth_bolts": "천 두루마리",
	"cloth_pile": "천 더미", "junk_pile": "잡동사니", "safe": "금고", "altar": "제단", "altar_stone": "돌 제단",
	"sarcophagus": "석관", "sarcophagus_open": "열린 석관", "records_pile": "기록 더미", "anvil": "모루", "forge": "화덕",
	"hearth": "난로", "banner": "깃발", "signpost": "표지판", "puddle": "웅덩이", "water_puddle": "물웅덩이",
	"water_pool": "연못", "cave_pool": "동굴 못", "wall_carving": "벽 조각", "rock_cleft": "바위 틈", "great_gate": "큰 성문", "bone_pile": "뼈 더미",
	"mushroom_pillar": "버섯 기둥", "dawn_shaft": "새벽빛 기둥", "kobold_snare": "코볼드 올가미",
	"kobold_snare_sprung": "튕긴 코볼드 올가미", "alva_table": "알바의 바치는 탁자", "claw_marks": "발톱 자국",
	"stalagmite": "석순", "dead_rat": "죽은 쥐", "rock": "바위", "shrub": "떨기나무", "crystal": "수정", "tree": "나무",
	"bush": "덤불", "grass_tuft": "풀 포기", "bucket": "양동이", "fire_pit": "불구덩이", "handcart": "손수레",
	"cart_wheel": "수레바퀴", "fountain": "분수대", "bedroll": "침낭", "jar": "항아리", "fingerpost": "이정표",
	"coffin": "관", "altar_block": "제단 돌", "smith_anvil": "대장간 모루", "stump": "그루터기", "rock_spire": "바위 기둥",
	"hanging_banner": "걸린 깃발", "straw_mat": "멍석", "long_bench": "긴 벤치", "cot": "간이침대", "brazier": "화로",
	"trough": "여물통", "campfire": "모닥불", "cauldron": "가마솥", "well": "우물", "scarecrow": "허수아비",
	"weapon_stand": "무기 받침대", "notice_board": "게시판", "sleeper_mat_a": "자리에 누운 사람 1",
	"sleeper_mat_b": "자리에 누운 사람 2", "sleeper_mat_c": "자리에 누운 사람 3", "sleeper_wall_b": "벽에 기댄 사람 1",
	"sleeper_wall_c": "벽에 기댄 사람 2", "plank_screen": "널빤지 가림막", "flowerbed": "꽃밭", "coat_rack": "옷걸이",
	"counter": "계산대", "cart": "수레", "stall": "노점", "inn_sign": "여관 간판", "wall_torch": "벽 횃불",
	"fireplace": "벽난로", "rat_trap": "쥐덫", "banner_pole": "깃대", "washtub": "빨래통", "tavern_table": "주점 탁자",
	"inn_sign_post": "여관 간판 기둥",
}


## 사물 키(방향 접미사가 있어도 된다)의 이름
static func of(sprite: String) -> String:
	var key := Protocol.as_string(KenneyArt.split_key(sprite)["key"]).trim_prefix("prop/")
	return Protocol.as_string(NAMES.get(key), key)
