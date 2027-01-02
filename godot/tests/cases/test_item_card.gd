extends TestCase

## 아이템 정보 창(`ItemCard`)과 장착한 것과의 견줌(`ItemCompare`).

var _translator: TranslatorService = null
var _state: GameStateStore = null
var _nodes: Array[Node] = []


func before_each() -> void:
	for node: Node in _nodes:
		node.free()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_state = GameStateStore.new()
	_nodes = [_translator, _state]


static func _item(id: String, extra: Dictionary = {}) -> Dictionary:
	return {"id": id, "template_id": id, "name": {"en": id, "ko": id}}.merged(extra)


static func _sword(id: String, dice: String, extra: Dictionary = {}) -> Dictionary:
	return _item(id, {"class": "weapon", "equipment_slot": "right_hand", "dice": dice, "quality": 3}.merged(extra))


static func _ring(id: String, slot: String, worn: bool) -> Dictionary:
	return _item(id, {"class": "ring", "equipment_slot": slot, "is_equipped": worn})


func _card(item: Dictionary, options: Dictionary = {}) -> ItemCard:
	var card := ItemCard.make(item, _translator, 232.0, options)
	_nodes.append(card)
	return card


## 그림 칸 안의 작은 이름을 뺀 글
static func _texts(root: Node) -> Array[String]:
	var out: Array[String] = []
	for label: Label in root.find_children("*", "Label", true, false):
		if not label.get_parent() is PanelContainer:
			out.append(label.text)
	return out


# 견줄 것

func test_같은_칸에_장착한_것과_견준다() -> void:
	var worn := _sword("검", "1d6", {"is_equipped": true})
	var hat := _item("모자", {"equipment_slot": "head", "is_equipped": true})
	var club := _sword("곤봉", "1d4")
	assert_eq(ItemCompare.worn_against(club, [hat, worn, club]), worn)
	assert_eq(ItemCompare.worn_against(club, [hat, club]), {}, "빈 칸")
	assert_eq(ItemCompare.worn_against(worn, [worn, _sword("검2", "1d8", {"is_equipped": true})]), {}, "장착한 것은 견주지 않는다")
	assert_eq(ItemCompare.worn_against(_item("발톱"), [worn]), {}, "장착할 수 없는 것")


func test_반지는_두_칸이_다_찼을_때만_첫_칸과_견준다() -> void:
	var first := _ring("가", "ring", true)
	var second := _ring("나", "ring2", true)
	var spare := _ring("다", "ring", false)
	assert_eq(ItemCompare.worn_against(spare, [spare, second, first]), first)
	assert_eq(ItemCompare.worn_against(spare, [spare, first]), {})
	assert_eq(ItemCompare.worn_against(spare, [spare, second]), {})
	assert_eq(ItemCompare.worn_against(spare, [_ring("옛", "RING", true), second]).get("id"), "옛", "옛 이름은 첫 칸이다")


func test_주사위의_범위와_평균() -> void:
	assert_eq(ItemCompare.dice_range("2d6+1"), Vector2i(3, 13))
	assert_eq(ItemCompare.dice_range("1d4-1"), Vector2i(0, 3))
	assert_eq(ItemCompare.dice_range("이상"), Vector2i.ZERO)
	assert_eq(ItemCompare.dice_average("2d6+1"), 8.0)


# 그리는 것

func test_무기는_종류와_피해와_차이를_적는다() -> void:
	var worn := _sword("검", "1d6", {"ench": 1, "stat_bonuses": {"strength": 2}})
	var item := _sword("곤봉", "1d4", {"ench": 1, "stat_bonuses": {"strength": 3}, "weight": 2.0,
		"required_str": 4, "description": {"ko": "나무 곤봉입니다."}})
	assert_eq(_texts(_card(item, {"worn": worn, "strength": 4, "band": "가방"})), [
		"가방", "곤봉", "보통 무기 · 오른손", "피해", "1–4  (1d4)", "▼ 1", "강화", "+1", "=", "힘", "+3", "▲ 1",
		"필요한 힘", "4", "무게", "2", "나무 곤봉입니다."] as Array[String])


func test_보내지_않은_값은_줄이_없다() -> void:
	assert_eq(_texts(_card(_item("돌"))), ["돌", "기타"] as Array[String])
	var old := _item("모자", {"category": "armor", "defense": 1, "equipment_slot": "head"})
	assert_eq(_texts(_card(old)), ["모자", "보통 방어구 · 머리", "방어", "1"] as Array[String], "옛 서버는 강화와 힘이 없다")


func test_모르는_강화와_모자란_힘과_묶음_무게와_효과() -> void:
	var item := _sword("검", "1d6", {"ench": null, "required_str": 6, "weight": 0.05,
		"effects": [{"kind": "hp_restore", "amount": 10.0}, {"kind": "새로운 것", "amount": 1}]})
	var texts := _texts(_card(item, {"strength": 3, "count": 23, "worn": _sword("옛", "1d6", {"ench": 1})}))
	for text: String in ["모름", "6  (내 힘 3)", "0.05 × 23 = 1.15", "체력 +10"]:
		assert_true(texts.has(text), "%s: %s" % [text, texts])
	assert_eq(texts.count("쓰면"), 1, "모르는 효과는 적지 않는다")
	assert_eq(texts.count("="), 1, "모르는 강화는 견주지 않는다")


func test_모든_종류의_이름이_두_언어로_있다() -> void:
	for locale: String in ["en", "ko"]:
		_translator.set_locale(locale)
		for kind: String in ItemCard.CLASSES + ["misc"]:
			var key := "ui.item_card.class." + kind
			assert_ne(_translator.t(key), key, locale)


func test_소지품은_장착한_것을_나란히_두고_머리_높이를_맞춘다() -> void:
	var worn := _sword("검", "1d6", {"is_equipped": true})
	var club := _sword("아주 긴 이름이라서 두 줄이 되는 커다란 나무 곤봉", "1d4", {"template_id": "club"})
	var twin := club.merged({"id": "쌍둥이"}, true)
	_state.inventory = {"items": [worn, club, twin]}
	_state.player = {"base_stats": {"strength": 2}}
	var box := HBoxContainer.new()
	_nodes.append(box)
	ItemCards.fill(box, club, _state, _translator, 228.0, true, {})
	assert_eq(box.get_child_count(), 2)
	assert_eq(_texts(box.get_child(0))[0], "가방")
	assert_eq(_texts(box.get_child(1))[0], "지금 장착한 것")
	var heads: Array = box.get_children().map(func(card: ItemCard) -> float: return card._head.custom_minimum_size.y)
	assert_eq(heads[0], heads[1])
	assert_eq(Items.grouped_count(club, [worn, club, twin]), 2)
	ItemCards.fill(box, club, _state, _translator, 228.0, false)
	assert_eq(box.get_child_count(), 1, "상자를 열면 하나만 둔다")
