class_name CreditsCatalog
extends RefCounted

## 정보 화면 목록(`resources/credits/credits.json`).
##
## `scripts/collect-licenses.py --write` 가 아셋 폴더의 CREDITS.md `## Summary` 표와 라이선스 원문으로 만든다.
## 화면용 목록을 따로 적지 않는다. 배포 빌드는 md·txt 를 담지 않으므로 원문도 이 파일에 들어 있다.
## Godot 엔진과 엔진이 쓰는 외부 구성 요소의 표기는 엔진 API 에서 바로 읽는다.

const PATH := "res://resources/credits/credits.json"
## 화면에 묶어 보이는 차례
const KINDS: Array[String] = ["art", "model", "icon", "font", "sound", "shader", "other"]
## 브라우저로 넘겨도 되는 주소의 최대 길이
const MAX_URL := 2048

var entries: Array[Dictionary] = []
var texts: Dictionary = {}


static func load_default() -> CreditsCatalog:
	return CreditsCatalog.from_json(FileAccess.get_file_as_string(PATH))


static func from_json(text: String) -> CreditsCatalog:
	var catalog := CreditsCatalog.new()
	var parsed: Variant = null if text.is_empty() else JSON.parse_string(text)
	var data := Protocol.as_dict(parsed)
	for value: Variant in Protocol.as_array(data.get("entries")):
		var entry := Protocol.as_dict(value)
		if not entry.is_empty():
			catalog.entries.append(entry)
	catalog.texts = Protocol.as_dict(data.get("texts"))
	return catalog


## 브라우저로 열어도 되는 주소인가. http·https 만, 공백·제어 문자 없이.
static func is_openable_url(url: String) -> bool:
	if url.length() > MAX_URL:
		return false
	var lower := url.to_lower()
	var rest := ""
	if lower.begins_with("https://"):
		rest = url.substr(8)
	elif lower.begins_with("http://"):
		rest = url.substr(7)
	if rest.is_empty() or rest.begins_with("/"):
		return false
	for i: int in url.length():
		var cp := url.unicode_at(i)
		if cp <= 0x20 or cp == 0x7F:
			return false
	return true


## 주소를 기본 브라우저(웹 빌드는 새 탭)로 연다. 열지 않은 주소면 거짓.
static func open_url(url: String) -> bool:
	if not is_openable_url(url):
		push_warning("열지 않는 주소: %s" % url)
		return false
	return OS.shell_open(url) == OK


func kinds() -> Array[String]:
	var out: Array[String] = []
	for kind: String in KINDS:
		if not of_kind(kind).is_empty():
			out.append(kind)
	return out


func of_kind(kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in entries:
		var entry_kind := Protocol.as_string(entry.get("kind"), "other")
		if entry_kind == kind or (kind == "other" and not KINDS.has(entry_kind)):
			out.append(entry)
	return out


## 항목의 라이선스 원문. 파일이 여럿이면 이어 붙인다.
func licence_text(entry: Dictionary) -> String:
	var parts: Array[String] = []
	for key: Variant in Protocol.as_array(entry.get("texts")):
		var body := Protocol.as_string(texts.get(key))
		if not body.is_empty():
			parts.append(body)
	return "\n\n".join(parts)


## 엔진 판 이름과 저작권 줄.
static func engine_heading() -> String:
	var lines: Array[String] = ["Godot Engine %s" % Protocol.as_string(Engine.get_version_info().get("string"))]
	for info: Dictionary in Engine.get_copyright_info():
		if Protocol.as_string(info.get("name")) != "Godot Engine":
			continue
		for part: Variant in Protocol.as_array(info.get("parts")):
			for holder: Variant in Protocol.as_array(Protocol.as_dict(part).get("copyright")):
				lines.append("© %s" % Protocol.as_string(holder))
	return "\n".join(lines)


## 엔진 구성 요소별 저작권과 라이선스 이름(`Engine.get_copyright_info`).
static func engine_components_text() -> String:
	var blocks: Array[String] = []
	for info: Dictionary in Engine.get_copyright_info():
		var lines: Array[String] = [Protocol.as_string(info.get("name"))]
		for value: Variant in Protocol.as_array(info.get("parts")):
			var part := Protocol.as_dict(value)
			for holder: Variant in Protocol.as_array(part.get("copyright")):
				lines.append("  © %s" % Protocol.as_string(holder))
			lines.append("  %s" % Protocol.as_string(part.get("license")))
		blocks.append("\n".join(lines))
	return "\n\n".join(blocks)


## 엔진 구성 요소가 쓰는 라이선스 원문 전부(`Engine.get_license_info`).
static func engine_licences_text() -> String:
	var info := Engine.get_license_info()
	var names: Array = info.keys()
	names.sort()
	var blocks: Array[String] = []
	for name: Variant in names:
		blocks.append("%s\n\n%s" % [Protocol.as_string(name), Protocol.as_string(info.get(name)).strip_edges()])
	return "\n\n\n".join(blocks)
