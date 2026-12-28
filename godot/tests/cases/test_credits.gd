extends TestCase

## 정보 창 목록(credits.json)과 창. 목록은 `scripts/collect-licenses.py --write` 가 아셋 출처 파일에서
## 만든다. 최신인지(다시 만든 것과 같은지)는 같은 스크립트의 `--check` 가 `scripts/check.sh` 에서 본다.

const ABOUT_SCENE := preload("res://scenes/about/about.tscn")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")
const ASSETS := "res://assets"
## assets 밖의 그림 폴더(로고, 앱 아이콘)도 출처 표가 있어야 한다
const RESOURCES := "res://resources"

var _catalog: CreditsCatalog = null
var _translator: TranslatorService = null


func before_each() -> void:
	if _translator != null:
		_translator.free()
		_translator = null
	_catalog = CreditsCatalog.load_default()


func test_목록_파일을_읽는다() -> void:
	assert_true(_catalog.entries.size() >= 20, "%d개" % _catalog.entries.size())
	assert_true(_catalog.kinds().has("art"))
	assert_true(_catalog.kinds().has("font"))
	for entry: Dictionary in _catalog.entries:
		for field: String in ["asset", "author", "license", "source"]:
			assert_false(Protocol.as_string(entry.get(field)).is_empty(),
				"%s 의 %s" % [Protocol.as_string(entry.get("asset")), field])


func test_모든_아셋_폴더가_목록에_있다() -> void:
	var listed: Array[String] = []
	for entry: Dictionary in _catalog.entries:
		listed.append(Protocol.as_string(entry.get("credits")).get_base_dir())
	var folders: Array[String] = []
	_asset_folders(ASSETS, folders)
	_asset_folders(RESOURCES, folders)
	assert_true(folders.has("res://resources/logo"))
	assert_true(folders.size() >= 10, "%d개" % folders.size())
	for folder: String in folders:
		var rel := folder.trim_prefix("res://")
		var covered := false
		for base: String in listed:
			if rel == base or rel.begins_with(base + "/"):
				covered = true
		assert_true(covered, "%s 의 출처가 목록에 없다(CREDITS.md 의 ## Summary 표)" % rel)


func test_CC_BY_항목에_필수_표기가_있다() -> void:
	var found := 0
	for entry: Dictionary in _catalog.entries:
		if not Protocol.as_string(entry.get("license")).to_upper().begins_with("CC BY"):
			continue
		found += 1
		var asset := Protocol.as_string(entry.get("asset"))
		assert_false(Protocol.as_string(entry.get("author")).is_empty(), asset)
		assert_true(Protocol.as_string(entry.get("license_url")).begins_with(
			"https://creativecommons.org/licenses/by"), asset)
		assert_false(Protocol.as_string(entry.get("changes")).is_empty(), asset)
		assert_false(_catalog.licence_text(entry).is_empty(), asset)
	# game-icons.net(CC BY 3.0)
	assert_true(found >= 1)


func test_OFL_글꼴에_저작권_줄과_원문이_있다() -> void:
	for entry: Dictionary in _catalog.of_kind("font"):
		var asset := Protocol.as_string(entry.get("asset"))
		assert_true(Protocol.as_array(entry.get("copyright")).size() >= 1, asset)
		assert_contains(_catalog.licence_text(entry), "SIL OPEN FONT LICENSE", asset)


func test_출처_주소는_http_https_만_연다() -> void:
	for url: String in ["https://kenney.nl/assets/x", "http://example.org/a?b=c"]:
		assert_true(CreditsCatalog.is_openable_url(url), url)
	for url: String in ["", "javascript:alert(1)", "file:///C:/x", "ftp://a.b", "https://",
			"https:///x", "https://a b", "https://a\nb", "data:text/html,x", "/relative"]:
		assert_false(CreditsCatalog.is_openable_url(url), url)
	assert_false(CreditsCatalog.open_url("file:///etc/passwd"))
	for entry: Dictionary in _catalog.entries:
		assert_true(CreditsCatalog.is_openable_url(Protocol.as_string(entry.get("source"))),
			Protocol.as_string(entry.get("asset")))
		var licence_url := Protocol.as_string(entry.get("license_url"))
		assert_true(licence_url.is_empty() or CreditsCatalog.is_openable_url(licence_url), licence_url)


func test_엔진_표기를_엔진에서_읽는다() -> void:
	assert_contains(CreditsCatalog.engine_heading(), "Godot Engine")
	assert_contains(Engine.get_license_text(), "Godot Engine contributors")
	assert_true(CreditsCatalog.engine_components_text().length() > 1000)
	assert_contains(CreditsCatalog.engine_licences_text(), "Expat")


func test_창이_모든_항목과_엔진_칸을_그린다() -> void:
	var about := _about("en")
	about.open()
	var texts := _texts(about.get_node("%Content"))
	for entry: Dictionary in _catalog.entries:
		assert_true(texts.has(Protocol.as_string(entry.get("asset"))), Protocol.as_string(entry.get("asset")))
	assert_true(texts.has("© 2026 noizze games"))
	assert_true(texts.has("Fonts"))
	assert_true(texts.has("Godot Engine"))
	# AI 표기는 AI 칸이 있는 항목에만, 그 수만큼 나온다
	var with_ai := 0
	for entry: Dictionary in _catalog.entries:
		if not Protocol.as_string(entry.get("ai")).is_empty():
			with_ai += 1
			assert_true(texts.has("AI assistance: %s" % Protocol.as_string(entry.get("ai"))))
	var ai_lines := 0
	for text: String in texts:
		if text.begins_with("AI assistance"):
			ai_lines += 1
	assert_eq(ai_lines, with_ai)
	about.free()


func test_원문을_나눠_그리고_Esc_로_목록_다음_닫기() -> void:
	var about := _about("ko")
	about.open()
	about.show_text("Godot", Engine.get_license_text() + "\n".repeat(100))
	var chunks := (about.get_node("%TextContent") as Node).get_children()
	assert_true(chunks.size() >= 3, "%d개" % chunks.size())
	assert_true(about.handle_escape())
	assert_true(about.is_open())
	assert_true((about.get_node("%Scroll") as Control).visible)
	assert_true(about.handle_escape())
	assert_false(about.is_open())
	assert_false(about.handle_escape())
	about.free()


func test_출처_주소를_누르면_그_주소로_넘어간다() -> void:
	var about := _about("en")
	var opened: Array[String] = []
	about.url_opener = func(url: String) -> bool:
		opened.append(url)
		return true
	about.open()
	var links: Array[LinkButton] = []
	_links(about.get_node("%Content"), links)
	assert_true(links.size() >= _catalog.entries.size() + 1, "%d개" % links.size())
	for link: LinkButton in links:
		link.pressed.emit()
	var expected: Array[String] = []
	for entry: Dictionary in _catalog.entries:
		expected.append(Protocol.as_string(entry.get("source")))
		var licence_url := Protocol.as_string(entry.get("license_url"))
		if not licence_url.is_empty():
			expected.append(licence_url)
	expected.append(AboutScreen.ENGINE_LICENCE_URL)
	assert_eq(opened, expected)
	about.free()


func _links(node: Node, out: Array[LinkButton]) -> void:
	for child: Node in node.get_children():
		if child is LinkButton:
			out.append(child as LinkButton)
		_links(child, out)


func _about(locale: String) -> AboutScreen:
	KeyBindings.ensure()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale(locale)
	var about: AboutScreen = ABOUT_SCENE.instantiate()
	ExploreCase.new()._notify_ready(about)
	about.bind(_translator, _catalog)
	return about


func _texts(node: Node) -> Array[String]:
	var out: Array[String] = []
	for child: Node in node.get_children():
		if child is Label:
			out.append_array((child as Label).text.split("\n"))
		elif child is Button:
			out.append((child as Button).text)
		elif child is LinkButton:
			out.append((child as LinkButton).text)
		out.append_array(_texts(child))
	return out


## 아셋 파일(.import 가 붙은 그림·모델 등)이 든 폴더
func _asset_folders(path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for name: String in dir.get_files():
		if name.ends_with(".import"):
			out.append(path)
			break
	for sub: String in dir.get_directories():
		_asset_folders(path.path_join(sub), out)
