extends TestCase

## 치장 지갑 상태와 외형 규칙(서버 wallet R5.4, R8.2, tasks W2.5).

const CATALOG := {
	"type": "store_catalog", "currency": "EUR", "micro_per_unit": 1000,
	"account_url": "https://karnas.noizze.net/account/#wallet",
	"skins": [
		{"id": "ember_name", "slot": "name_color", "price": 300, "swap_cost": 20, "free": false,
			"on_sale": true, "name": {"en": "Ember", "ko": "잉걸불"}, "value": "#f2a56b"},
		{"id": "tide_name", "slot": "name_color", "price": 300, "swap_cost": 20, "free": false,
			"on_sale": true, "name": {"en": "Tide", "ko": "물결"}, "value": "#9fd3f0"},
		{"id": "gilded_title", "slot": "title", "price": 500, "swap_cost": 35, "free": false,
			"on_sale": true, "name": {"en": "Gilded", "ko": "금빛"}, "value": {"en": "the [b]Gilded", "ko": "금빛"}},
		{"id": "mist_arrive", "slot": "arrive", "price": 250, "swap_cost": 17, "free": false, "on_sale": true,
			"name": {"en": "Mist", "ko": "안개"},
			"value": {"arrive": {"en": "emerges from the mist.", "ko": "안개 속에서 나타난다."},
				"leave": {"en": "fades into the mist.", "ko": "안개 속으로 사라진다."}}},
		{"id": "ember_tint", "slot": "tint", "price": 300, "swap_cost": 20, "free": false,
			"on_sale": true, "name": {"en": "Ember Glow", "ko": "잉걸 빛"}, "value": "#e07a4a"},
	],
	"packs": [],
}


func _store() -> WalletStore:
	var store := WalletStore.new()
	store.apply_catalog(CATALOG)
	return store


func before_each() -> void:
	Appearance.hidden = false


func test_잔액과_환산값() -> void:
	var store := _store()
	store.apply_wallet_state({"type": "wallet_state", "available": 280, "pending": 90, "reserved": 0,
		"negative": 0, "pending_release_at": [], "refundable": []})
	assert_eq(store.available(), 280)
	assert_eq(store.minor_value(300), 300)
	assert_eq(store.money_text(300), "€3.00")
	assert_eq(store.money_text(20), "€0.20")


func test_교체_비용_규칙() -> void:
	var store := _store()
	store.apply_skin_state({"owned": [
		{"id": "ember_name", "slot": "name_color", "status": "active", "equipped_before": true},
		{"id": "tide_name", "slot": "name_color", "status": "active", "equipped_before": false},
	], "equipped": {"name_color": "ember_name"}})
	# 처음 장착하는 스킨, 같은 스킨, 해제는 무료
	assert_eq(store.swap_cost("name_color", "tide_name", 1000.0), 0)
	assert_eq(store.swap_cost("name_color", "ember_name", 1000.0), 0)
	assert_eq(store.swap_cost("name_color", "", 1000.0), 0)
	store.apply_skin_state({"owned": [
		{"id": "ember_name", "slot": "name_color", "status": "active", "equipped_before": true},
		{"id": "tide_name", "slot": "name_color", "status": "active", "equipped_before": true},
	], "equipped": {"name_color": "tide_name"}})
	assert_eq(store.swap_cost("name_color", "ember_name", 1000.0), 20)
	# 빈 슬롯은 무료
	store.apply_skin_state({"owned": store.owned, "equipped": {"name_color": null}})
	assert_eq(store.swap_cost("name_color", "ember_name", 1000.0), 0)


func test_다른_플레이어_외형() -> void:
	var _store_ := _store()
	var entity := {"kind": "player", "name": {"en": "Ann", "ko": "Ann"},
		"appearance": {"name_color": "ember_name", "title": "gilded_title", "arrive": "mist_arrive",
			"tint": "ember_tint"}}
	assert_eq(Appearance.name_colour(entity), Color.html("#f2a56b"))
	assert_true(Appearance.tint(entity) != Color.WHITE)
	# 모르는 id 와 슬롯이 틀린 id 는 무시한다
	assert_eq(Appearance.name_colour({"appearance": {"name_color": "gilded_title"}}), null)
	assert_eq(Appearance.name_colour({"appearance": {"name_color": "nope"}}), null)
	Appearance.hidden = true
	assert_eq(Appearance.name_colour(entity), null)
	assert_eq(Appearance.tint(entity), Color.WHITE)


func test_서식_문자를_거른다() -> void:
	assert_eq(Appearance.plain("the [b]Gilded"), "the bGilded")
	assert_eq(Appearance.escape_bbcode("[color=red]x"), "[lb]color=red]x")
	assert_eq(Appearance.coloured_bbcode("A[", Color.html("#ffffff")), "[color=#ffffff]A[lb][/color]")
	assert_eq(Appearance.coloured_bbcode("B", null), "B")
