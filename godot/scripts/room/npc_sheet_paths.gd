class_name NpcSheetPaths
extends RefCounted

## 자동 생성: `tools/npc_bake/npc_bake.gd` 가 `resources/looks/npc_looks.json` 을 읽어 쓴다. 손으로 고치지 않는다.
## 그림 열쇠 → 미리 구운 그림(`NpcSheet` 짜임). `EntitySprites.PATHS` 가 이 표다.

const PATHS: Dictionary = {
	"monster/template_crypt_keeper": "res://assets/npc_sheets/monster/template_crypt_keeper.png",
	"monster/template_fort_soldier": "res://assets/npc_sheets/monster/template_fort_soldier.png",
	"monster/template_fort_worker": "res://assets/npc_sheets/monster/template_fort_worker.png",
	"monster/template_harbor_guide": "res://assets/npc_sheets/monster/template_harbor_guide.png",
	"monster/template_heavy_armored_guard": "res://assets/npc_sheets/monster/template_heavy_armored_guard.png",
	"monster/template_light_armored_guard": "res://assets/npc_sheets/monster/template_light_armored_guard.png",
	"monster/template_mercenary": "res://assets/npc_sheets/monster/template_mercenary.png",
	"monster/template_refugee": "res://assets/npc_sheets/monster/template_refugee.png",
	"monster/template_square_guard": "res://assets/npc_sheets/monster/template_square_guard.png",
	"monster/template_town_guard": "res://assets/npc_sheets/monster/template_town_guard.png",
	"monster/template_town_merchant": "res://assets/npc_sheets/monster/template_town_merchant.png",
	"npc/altar_hermit": "res://assets/npc_sheets/npc/altar_hermit.png",
	"npc/auctioneer_osric": "res://assets/npc_sheets/npc/auctioneer_osric.png",
	"npc/banker_goldwin": "res://assets/npc_sheets/npc/banker_goldwin.png",
	"npc/blacksmith_aldric": "res://assets/npc_sheets/npc/blacksmith_aldric.png",
	"npc/brother_marcus": "res://assets/npc_sheets/npc/brother_marcus.png",
	"npc/disgruntled_farmer": "res://assets/npc_sheets/npc/disgruntled_farmer.png",
	"npc/drunken_refugee": "res://assets/npc_sheets/npc/drunken_refugee.png",
	"npc/former_merchant": "res://assets/npc_sheets/npc/former_merchant.png",
	"npc/gamekeeper_owin": "res://assets/npc_sheets/npc/gamekeeper_owin.png",
	"npc/general_store_nell": "res://assets/npc_sheets/npc/general_store_nell.png",
	"npc/healer_idel": "res://assets/npc_sheets/npc/healer_idel.png",
	"npc/innkeeper_elena": "res://assets/npc_sheets/npc/innkeeper_elena.png",
	"npc/junkyard_drifter": "res://assets/npc_sheets/npc/junkyard_drifter.png",
	"npc/knight_lieutenant": "res://assets/npc_sheets/npc/knight_lieutenant.png",
	"npc/knight_recruiter": "res://assets/npc_sheets/npc/knight_recruiter.png",
	"npc/merchant_wilmer": "res://assets/npc_sheets/npc/merchant_wilmer.png",
	"npc/necropolis_monk": "res://assets/npc_sheets/npc/necropolis_monk.png",
	"npc/priest": "res://assets/npc_sheets/npc/priest.png",
	"npc/quartermaster_volk": "res://assets/npc_sheets/npc/quartermaster_volk.png",
	"npc/refugee": "res://assets/npc_sheets/npc/refugee.png",
	"npc/royal_adviser": "res://assets/npc_sheets/npc/royal_adviser.png",
	"npc/ruins_scavenger": "res://assets/npc_sheets/npc/ruins_scavenger.png",
	"npc/sentry_rolf": "res://assets/npc_sheets/npc/sentry_rolf.png",
	"npc/sergeant_bran": "res://assets/npc_sheets/npc/sergeant_bran.png",
	"npc/smuggler": "res://assets/npc_sheets/npc/smuggler.png",
	"npc/tailor_britta": "res://assets/npc_sheets/npc/tailor_britta.png",
	"npc/veteran_guard": "res://assets/npc_sheets/npc/veteran_guard.png",
	"npc/village_tavern_keeper": "res://assets/npc_sheets/npc/village_tavern_keeper.png",
	"npc/villager_lark": "res://assets/npc_sheets/npc/villager_lark.png",
	"npc/wandering_bard": "res://assets/npc_sheets/npc/wandering_bard.png",
	"npc/weapon_tender_thorin": "res://assets/npc_sheets/npc/weapon_tender_thorin.png",
}

## 그림 열쇠 → 자세 → 미리 구운 자세 그림(`NpcPoses` 짜임)
const POSES: Dictionary = {
	"monster/template_crypt_keeper": {"pray": "res://assets/npc_sheets/monster/template_crypt_keeper@pray.png"},
	"monster/template_fort_soldier": {"sit": "res://assets/npc_sheets/monster/template_fort_soldier@sit.png", "lie": "res://assets/npc_sheets/monster/template_fort_soldier@lie.png"},
	"monster/template_fort_worker": {"sit_ground": "res://assets/npc_sheets/monster/template_fort_worker@sit_ground.png"},
	"monster/template_mercenary": {"sit": "res://assets/npc_sheets/monster/template_mercenary@sit.png", "hone": "res://assets/npc_sheets/monster/template_mercenary@hone.png"},
	"monster/template_refugee": {"sleep_wall": "res://assets/npc_sheets/monster/template_refugee@sleep_wall.png", "beat": "res://assets/npc_sheets/monster/template_refugee@beat.png"},
	"npc/altar_hermit": {"sit_ground": "res://assets/npc_sheets/npc/altar_hermit@sit_ground.png"},
	"npc/gamekeeper_owin": {"sit_ground": "res://assets/npc_sheets/npc/gamekeeper_owin@sit_ground.png"},
	"npc/royal_adviser": {"squat": "res://assets/npc_sheets/npc/royal_adviser@squat.png"},
	"npc/weapon_tender_thorin": {"hone": "res://assets/npc_sheets/npc/weapon_tender_thorin@hone.png"},
}
