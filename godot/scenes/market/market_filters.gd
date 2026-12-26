class_name MarketFilters
extends VBoxContainer

## 거르기 칸(2차 `filters`): 최소 퀄리티, 지금 착용 가능만, 즐겨찾기만. 둘러보기 왼쪽 열에 들어간다.
##
## 서버가 `filters` 를 알릴 때만 보인다. 즐겨찾기만 보기는 `favorites` 도 있을 때만이다(즐겨찾기를 켤 수 없으면
## 걸러 볼 것이 없다). 값이 바뀌면 `changed` 로 알린다. 검색 params 는 `options` 가 만든다.

signal changed()

var _quality := OptionButton.new()
var _quality_title := Label.new()
var _usable := CheckBox.new()
var _favorites := CheckBox.new()


func _init() -> void:
	add_theme_constant_override("separation", 2)
	_quality.item_selected.connect(func(_i: int) -> void: changed.emit())
	_usable.toggled.connect(func(_on: bool) -> void: changed.emit())
	_favorites.toggled.connect(func(_on: bool) -> void: changed.emit())
	for node: Control in [_quality_title, _quality, _usable, _favorites]:
		add_child(node)
	visible = false


func apply_texts(translator: TranslatorService) -> void:
	var picked := _quality.selected
	_quality_title.text = translator.t("ui.market.filter.quality")
	_quality.clear()
	_quality.add_item(translator.t("ui.market.filter.any"))
	for grade: int in range(ItemQuality.MIN, ItemQuality.MAX + 1):
		_quality.add_item(translator.t("ui.market.filter.at_least", {"grade": translator.t(ItemQuality.grade_key(grade))}))
	_quality.select(maxi(picked, 0))
	_usable.text = translator.t("ui.market.filter.usable")
	_favorites.text = translator.t("ui.market.filter.favorites")


## 서버 기능에 맞춰 보이는 것을 정한다. 꺼진 기능의 값은 거르기에 싣지 않는다(`options`)
func apply_capabilities(store: MarketStore) -> void:
	var has_filters := store.has_capability("filters")
	visible = has_filters
	_favorites.visible = has_filters and store.has_capability("favorites")


func reset() -> void:
	_quality.select(0)
	_usable.set_pressed_no_signal(false)
	_favorites.set_pressed_no_signal(false)


## 검색 params 에 더할 값(`MarketRules.search_params` 의 `options`)
func options(store: MarketStore) -> Dictionary:
	var has_filters := store.has_capability("filters")
	return {
		"units": store.has_capability("units"),
		"filters": has_filters,
		"quality_min": _quality.selected if has_filters else 0,
		"usable_only": has_filters and _usable.button_pressed,
		"favorites_only": has_filters and store.has_capability("favorites") and _favorites.button_pressed,
	}
