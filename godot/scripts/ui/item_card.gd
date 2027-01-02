class_name ItemCard
extends PanelContainer

## 아이템 정보 창(item 322). 인벤토리와 경매 창이 함께 쓴다.
##
## 위에서부터 그림과 이름과 종류, 피해·방어·강화·능력치, 쓰면 생기는 일·필요한 힘·무게, 설명이다. 서버가 보내지
## 않은 값의 줄은 그리지 않는다. `worn` 을 주면 그것과의 차이를 줄 오른쪽에 ▲ ▼ = 과 숫자로 적는다.
##
## options
## - band: 맨 위의 작은 글("지금 장착한 것"). 없으면 줄이 없다
## - dim: 테두리를 흐리게 한다(견주는 쪽)
## - worn: 견줄 아이템. 비었거나 없으면 차이를 적지 않는다
## - strength: 내 힘(장비를 뺀 값. 서버의 장착 검사와 같다)
## - count: 묶음의 낱개 수
## - notes: 무게 아래에 한 줄씩 적는 글
## - corner: 이름 오른쪽에 둘 컨트롤
## - price: 맨 아래의 값 [이름, 글]

const UP := MarketView.GOOD
const DOWN := Color(0.9, 0.5, 0.42)
const MUTED := MarketView.MUTED
const BG := Color(0.06, 0.052, 0.045, 0.97)
const EDGE := Color(0.55, 0.44, 0.23)
const ICON := 40
const PAD := 9
const GAP := 8
const BIG := 16
const BODY := 13
const SMALL := 11
## 차이를 적는 칸의 너비
const DELTA := 40.0
const CLASSES: Array[String] = ["weapon", "armor", "potion", "scroll", "ring", "amulet", "tool", "charged", "food",
	"readable", "material", "fixture", "currency", "essence", "consumable"]
const EFFECTS := {"hp_restore": "ui.item_card.hp", "stamina_restore": "ui.item_card.stamina"}

var _box := VBoxContainer.new()
var _head := HBoxContainer.new()
var _names := VBoxContainer.new()
var _translator: TranslatorService = null


static func make(item: Dictionary, translator: TranslatorService, width: float, options: Dictionary = {}) -> ItemCard:
	var card := ItemCard.new()
	card._translator = translator
	card.custom_minimum_size.x = width
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card._build(item, options)
	return card


## 나란히 둔 두 정보 창의 머리 높이를 맞춰 같은 값이 같은 높이에 놓이게 한다.
static func align(first: ItemCard, second: ItemCard) -> void:
	var fit := func() -> void:
		if is_instance_valid(first) and is_instance_valid(second):
			var height := maxf(first._names.get_combined_minimum_size().y, second._names.get_combined_minimum_size().y)
			first._head.custom_minimum_size.y = height
			second._head.custom_minimum_size.y = height
	# 이름이 몇 줄이 되는지는 너비가 정해진 뒤에 안다
	first._names.minimum_size_changed.connect(fit)
	second._names.minimum_size_changed.connect(fit)
	fit.call()


func _build(item: Dictionary, options: Dictionary) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = BG
	style.border_color = MarketView.LINE if Protocol.as_bool(options.get("dim")) else EDGE
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.set_content_margin_all(PAD)
	add_theme_stylebox_override("panel", style)
	_box.add_theme_constant_override("separation", 3)
	add_child(_box)
	var band := Protocol.as_string(options.get("band"))
	if not band.is_empty():
		_box.add_child(MarketView.label(band, MUTED if Protocol.as_bool(options.get("dim")) else MarketView.GOLD, SMALL))
	var corner: Control = options.get("corner")
	_add_head(item, corner)
	_add_numbers(item, Protocol.as_dict(options.get("worn")))
	_add_rest(item, options)
	var description := _translator.pick(item.get("description"))
	if not description.is_empty():
		_box.add_child(MarketView.divider())
		_box.add_child(MarketView.wrapped(description, MUTED, 12))
	var price := Protocol.as_array(options.get("price"))
	if price.size() == 2:
		_box.add_child(MarketView.divider())
		_row(Protocol.as_string(price[0]), Protocol.as_string(price[1]), MarketView.GOLD)


func _add_head(item: Dictionary, corner: Control) -> void:
	_head.add_theme_constant_override("separation", GAP)
	_head.add_child(MarketView.icon_box(item, ICON, _translator))
	_names.add_theme_constant_override("separation", 0)
	_names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# 퀄리티는 둘째 줄에 적으므로 서버가 등급까지 조립한 `display_name` 이 아니라 `name` 이다
	_names.add_child(MarketView.wrapped(_translator.pick(item.get("name")), MarketView.quality_colour(item), BIG))
	_names.add_child(MarketView.wrapped(kind_text(item, _translator), MUTED, SMALL))
	_head.add_child(_names)
	if corner != null:
		corner.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_head.add_child(corner)
	_box.add_child(_head)
	_box.add_child(MarketView.divider())


## "보통 무기 · 오른손". 퀄리티는 무기와 방어구에만 적는다. 보통이 아니면 다른 종류에도 적는다.
static func kind_text(item: Dictionary, translator: TranslatorService) -> String:
	var named := Protocol.as_string(item.get("class"), Protocol.as_string(item.get("category")))
	var kind := translator.t("ui.item_card.class." + (named if CLASSES.has(named) else Items.CATEGORY_MISC))
	var quality := ItemQuality.of(item)
	if ItemQuality.is_gear(item) or quality != ItemQuality.STANDARD:
		kind = translator.t("ui.item_card.graded", {
			"grade": translator.t(ItemQuality.grade_key(quality)), "kind": kind.to_lower()})
	var slot := Protocol.as_string(item.get("equipment_slot"))
	return kind if slot.is_empty() else "%s · %s" % [kind, translator.t("ui.slot.%s" % slot)]


func _add_numbers(item: Dictionary, worn: Dictionary) -> void:
	var compare := not worn.is_empty()
	var dice := Protocol.as_string(item.get("dice"))
	if not dice.is_empty():
		var span := ItemCompare.dice_range(dice)
		_row("ui.item_card.damage", "%d–%d  (%s)" % [span.x, span.y, dice], null,
			ItemCompare.dice_average(dice) - ItemCompare.dice_average(Protocol.as_string(worn.get("dice"))) if compare else null, BIG)
	if item.get("defense") != null:
		var defense := Protocol.as_int(item.get("defense"))
		_row("ui.item_card.defence", str(defense), null,
			float(defense - Protocol.as_int(worn.get("defense"))) if compare else null, BIG)
	if ItemQuality.is_gear(item) and item.has("ench"):
		var ench: Variant = item.get("ench")
		if ench == null:
			_row("ui.item_card.enchantment", _translator.t("ui.item_card.unknown"), MUTED)
		else:
			_row("ui.item_card.enchantment", ItemQuality.signed(Protocol.as_int(ench)), null,
				float(Protocol.as_int(ench) - Protocol.as_int(worn.get("ench"))) if compare and worn.get("ench") != null else null)
	var bonuses := Protocol.as_dict(item.get("stat_bonuses"))
	var worn_bonuses := Protocol.as_dict(worn.get("stat_bonuses"))
	for stat: String in ItemQuality.BONUS_STATS:
		var value := Protocol.as_int(bonuses.get(stat))
		if value > 0:
			_row("ui.stat.%s" % stat, "+%d" % value, null,
				float(value - Protocol.as_int(worn_bonuses.get(stat))) if compare else null)


func _add_rest(item: Dictionary, options: Dictionary) -> void:
	for text: String in effect_texts(item, _translator):
		_row("ui.item_card.when_used", text, UP)
	var needed := Protocol.as_int(item.get("required_str"))
	if needed > 0:
		var mine := Protocol.as_int(options.get("strength"), needed)
		if mine < needed:
			_row("ui.item_card.needs_strength", _translator.t("ui.item_card.strength_short", {"need": needed, "have": mine}), DOWN)
		else:
			_row("ui.item_card.needs_strength", str(needed))
	if item.has("weight"):
		var weight := Protocol.as_float(item.get("weight"))
		var count := Protocol.as_int(options.get("count"), 1)
		_row("ui.item_card.weight", number(weight) if count <= 1
			else "%s × %d = %s" % [number(weight), count, number(weight * count)])
	for note: Variant in Protocol.as_array(options.get("notes")):
		_box.add_child(MarketView.wrapped(Protocol.as_string(note), null, BODY))


## 쓰면 생기는 일("체력 +10"). 모르는 종류는 뺀다
static func effect_texts(item: Dictionary, translator: TranslatorService) -> PackedStringArray:
	var out: PackedStringArray = []
	for entry: Variant in Protocol.as_array(item.get("effects")):
		var effect := Protocol.as_dict(entry)
		var kind := Protocol.as_string(effect.get("kind"))
		if EFFECTS.has(kind):
			out.append(translator.t(str(EFFECTS[kind]), {"n": number(Protocol.as_float(effect.get("amount")))}))
	return out


## 소수 둘째 자리까지 적고 끝의 0 을 뺀다. 2.0 → "2", 0.05 → "0.05"
static func number(value: float) -> String:
	return str(snappedf(value, 0.01)).trim_suffix(".0")


func _row(title_key: String, value: String, colour: Variant = null, delta: Variant = null, value_size: int = BODY) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", GAP)
	var title := MarketView.label(_translator.t(title_key), MUTED, BODY)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(title)
	line.add_child(MarketView.spacer())
	line.add_child(MarketView.label(value, colour, value_size))
	if delta != null:
		var change: float = delta
		var mark := MarketView.label(delta_text(change), MUTED if is_zero_approx(change) else (UP if change > 0.0 else DOWN), BODY)
		mark.custom_minimum_size.x = DELTA
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(mark)
	_box.add_child(line)


static func delta_text(change: float) -> String:
	return "=" if is_zero_approx(change) else "%s %s" % ["▲" if change > 0.0 else "▼", number(absf(change))]
