extends TestCase

## 어드민 화면이 자료량과 무관하게 창 안에 머무는지 고정한다.
##
## 자라는 내용이 ScrollContainer 밖에 있으면 그것을 담은 VBoxContainer 가 그만큼
## 늘어나고, 아래에 있던 조작 수단이 화면 밖으로 밀린다. MapView, StatsView,
## CrudForm 이 실제로 그랬다. 화면은 헤드리스로 볼 수 없으므로 씬 구조로 잡는다.

## 스크립트가 실행 중에 채우는 노드. 자라는 쪽이므로 스크롤 안에 있어야 한다.
const FILLED_NODES := {
	"res://scenes/admin/map_view.tscn":
		["MapGrid", "MapDetail", "MapBlocked", "MapFactions"],
	"res://scenes/admin/resource_table.tscn":
		["TableGrid"],
	"res://scenes/admin/crud_form.tscn":
		["FormFields", "FormReferences"],
	"res://scenes/admin/stats_view.tscn":
		["StatsCounts", "StatsRaw", "ActionParams", "ActionResult"],
	"res://scenes/admin/player_detail.tscn":
		["PlayerRow", "PlayerItems"],
}

## 어드민이 번갈아 보여 주는 탭 화면
const TAB_PANELS: Array[String] = [
	"MapView", "ResourceTable", "CrudForm", "StatsView", "PlayerDetail",
]

const ADMIN_SCENE := "res://scenes/admin/admin.tscn"


func test_어드민의_자라는_내용은_스크롤_안에_있다() -> void:
	for path: String in FILLED_NODES:
		var nodes: Dictionary = _parse_nodes(path)
		var names: Array = FILLED_NODES[path]
		for node_name: String in names:
			assert_true(nodes.has(node_name),
				"%s 에 %s 가 없다" % [path, node_name])
			assert_true(_under_scroll(nodes, node_name),
				"%s 의 %s 가 스크롤 밖에 있다" % [path, node_name])


func test_어드민_탭_화면이_세로로_늘어난다() -> void:
	# 확장 플래그가 없으면 내용만큼만 커져 스크롤이 최소 높이로 눌린다
	var text := FileAccess.get_file_as_string(ADMIN_SCENE)
	var blocks := text.split("[node ")
	for panel: String in TAB_PANELS:
		var found := false
		for block: String in blocks:
			if not block.begins_with('name="%s"' % panel):
				continue
			found = true
			assert_true(block.contains("size_flags_vertical = 3"),
				"%s 에 세로 확장 플래그가 없다" % panel)
		assert_true(found, "%s 에 %s 가 없다" % [ADMIN_SCENE, panel])


func _parse_nodes(path: String) -> Dictionary:
	var out: Dictionary = {}
	var text := FileAccess.get_file_as_string(path)
	for line: String in text.split("\n"):
		if not line.begins_with("[node "):
			continue
		out[_attr(line, "name")] = {
			"type": _attr(line, "type"),
			"parent": _attr(line, "parent"),
		}
	return out


func _under_scroll(nodes: Dictionary, node_name: String) -> bool:
	var entry: Dictionary = nodes[node_name]
	var parent: String = entry["parent"]
	while parent != "" and parent != ".":
		var parts := parent.split("/")
		var immediate: String = parts[parts.size() - 1]
		if not nodes.has(immediate):
			return false
		var up: Dictionary = nodes[immediate]
		var kind: String = up["type"]
		if kind == "ScrollContainer":
			return true
		parent = up["parent"]
	return false


func _attr(line: String, key: String) -> String:
	var needle := '%s="' % key
	var at := line.find(needle)
	if at < 0:
		return ""
	var start := at + needle.length()
	var end := line.find('"', start)
	return line.substr(start, end - start)
