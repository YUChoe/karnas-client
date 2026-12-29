extends TestCase

## 싸움 화면 목록에서 긴 이름이 다 보이고 막대의 세로 줄이 맞는다(item 271).

const LONG_NAMES: Array[String] = [
	"Crested Kobold Chieftain A", "Rust-helmed Goblin Boss B", "볏 달린 코볼드 우두머리 A", "가나다라마바사아자차카타",
]
## 전투 화면에서 두 목록이 받는 폭
const ENEMY_WIDTH := 356.0
const ALLY_WIDTH := 578.0

var _roster: CombatRoster = null


func before_each() -> void:
	if _roster != null:
		_roster.free()
	_roster = CombatRoster.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_roster)


## 목록을 그리고 줄(가로 상자)들을 돌려준다
func _show(names: Array[String], columns: bool) -> Array[Node]:
	var rows: Array[Dictionary] = []
	for name: String in names:
		rows.append({"id": name, "name": name, "hp": 30, "max_hp": 30, "alive": true, "stamina": [5.0, 5.0], "status": ""})
	_roster.size = Vector2(ALLY_WIDTH if columns else ENEMY_WIDTH, 160)
	_roster.show_rows(rows, columns)
	_roster.notification(Container.NOTIFICATION_SORT_CHILDREN)
	var found: Array[Node] = []
	for button: Node in _roster.get_children():
		var line := button.get_child(0) as HBoxContainer
		line.notification(Container.NOTIFICATION_SORT_CHILDREN)
		found.append(line)
	return found


func _bar(line: Node) -> ProgressBar:
	return line.get_child(2) as ProgressBar


func test_긴_이름이_잘리지_않고_막대가_줄을_맞춘다() -> void:
	for columns: bool in [false, true]:
		for name: String in LONG_NAMES:
			var rows := _show([name, "작은 쥐"], columns)
			var label := rows[0].get_child(1) as Label
			var needed := label.get_theme_font("font").get_string_size(
				name, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
			assert_true(label.size.x >= needed, "%s: 칸 %s, 글자 %s" % [name, label.size.x, needed])
			var first := _bar(rows[0])
			var second := _bar(rows[1])
			assert_eq(first.position.x, second.position.x, name)
			assert_eq(first.size.x, second.size.x, name)
			assert_true(first.size.x >= CombatRoster.BAR_MIN_WIDTH, name)


func test_짧은_이름이면_막대를_줄이지_않고_너무_길면_하한에서_멈춘다() -> void:
	assert_eq(_bar(_show(["작은 쥐"], false)[0]).size.x, CombatRoster.BAR_SIZE.x)
	assert_eq(_bar(_show(["W".repeat(60)], false)[0]).size.x, CombatRoster.BAR_MIN_WIDTH)
