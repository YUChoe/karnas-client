class_name DialogueIO
extends RefCounted

## 대화 문서를 읽고 쓰고, 생성 결과를 서버 쪽에 내보낸다.
##
## Lua 는 서버 저장소로, 문장은 콘텐츠 루트의 대사 묶음 원본(`translations/dialogue.json`)
## 으로 간다. 클라이언트 실행 파일에는 NPC 대사를 두지 않는다(content-download, item 54).
## 한쪽만 쓰고 끝나면 도구를 만든 이유가 없어지므로 두 곳이 모두 성공해야 성공으로 본다.

## 문서를 두는 곳. 대사 문장을 담으므로 git 에 넣지 않는다(.gitignore)
const DOCUMENT_DIR := "res://tools/dialogue/documents"

## 콘텐츠 루트 안의 대사 묶음 원본
const TRANSLATION_SUBPATH := "translations/dialogue.json"
## 콘텐츠 루트를 직접 지정하는 환경 변수. 서버와 같은 이름이다
const CONTENT_DIR_ENV := "KARNAS_CONTENT_DIR"

## 서버 저장소를 형제 경로에서 찾는다. check-contract-coverage.py 와 같은 규칙이다.
const SERVER_REPO_NAME := "karnas-server"

## 서버 저장소 안에서 Lua 가 놓이는 곳
const LUA_SUBDIR := "configs/dialogues"


static func document_path(slug: String) -> String:
	return "%s/%s.json" % [DOCUMENT_DIR, slug]


static func list_documents() -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(DOCUMENT_DIR)
	if dir == null:
		return out
	for name: String in dir.get_files():
		if name.ends_with(".json"):
			out.append(name.trim_suffix(".json"))
	out.sort()
	return out


static func load_document(slug: String) -> Dictionary:
	var path := document_path(slug)
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		var document: Dictionary = parsed
		return document
	return {}


static func save_document(document: Dictionary) -> String:
	var slug: String = document.get("slug", "")
	if slug.is_empty():
		return "슬러그가 없어 저장할 수 없습니다"

	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(DOCUMENT_DIR))
	var path := document_path(slug)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "문서를 열 수 없습니다: %s" % path
	file.store_string(JSON.stringify(document, "\t") + "\n")
	file.close()
	return ""


## 서버 저장소의 경로. 찾지 못하면 빈 문자열을 돌려준다.
static func server_repo() -> String:
	var override := OS.get_environment("SERVER_REPO")
	if not override.is_empty() and DirAccess.dir_exists_absolute(override):
		return override

	var here := ProjectSettings.globalize_path("res://")
	var client_root := here.rstrip("/").get_base_dir()
	var sibling := client_root.get_base_dir().path_join(SERVER_REPO_NAME)
	if DirAccess.dir_exists_absolute(sibling):
		return sibling
	return ""


## 대사 묶음 원본 경로. `KARNAS_CONTENT_DIR` 이 먼저이고, 없으면 서버 저장소의 `configs`.
## 찾지 못하면 빈 문자열이다.
static func translation_path() -> String:
	var content_dir := OS.get_environment(CONTENT_DIR_ENV).strip_edges()
	if content_dir.is_empty():
		var repo := server_repo()
		if repo.is_empty():
			return ""
		content_dir = repo.path_join("configs")
	return content_dir.path_join(TRANSLATION_SUBPATH)


static func lua_path(npc_id: String) -> String:
	var repo := server_repo()
	if repo.is_empty():
		return ""
	return repo.path_join(LUA_SUBDIR).path_join("%s.lua" % npc_id)


## 문서를 두 저장소에 내보낸다. 빈 문자열이면 성공이다.
##
## Lua 를 먼저 쓴다. 문장만 들어가고 분기가 빠지면 화면에 아무것도 나오지 않지만,
## 분기만 들어가고 문장이 빠지면 번역 키가 그대로 보인다. 뒤쪽이 눈에 띄므로 먼저
## 실패하게 둔다.
static func export_document(document: Dictionary) -> String:
	var npc_id: String = document.get("npc_id", "")
	var target := lua_path(npc_id)
	if target.is_empty():
		return "서버 저장소를 찾을 수 없습니다. SERVER_REPO 를 지정하십시오"

	var lua := DialogueLua.generate(document)
	var error := _write_absolute(target, lua)
	if not error.is_empty():
		return error

	return merge_translations(DialogueModel.translations(document))


## 생성한 키만 갈아 끼우고 나머지는 그대로 둔다.
##
## 이 파일은 도구가 만들지 않은 NPC 의 문장도 담고 있다. 통째로 다시 쓰면 그것들이
## 사라진다.
static func merge_translations(entries: Dictionary) -> String:
	var path := translation_path()
	if path.is_empty():
		return "콘텐츠 루트를 찾을 수 없습니다. KARNAS_CONTENT_DIR 이나 SERVER_REPO 를 지정하십시오"
	var text := FileAccess.get_file_as_string(path)
	var current: Dictionary = {}
	if not text.is_empty():
		var parsed: Variant = JSON.parse_string(text)
		if parsed is Dictionary:
			current = parsed
		else:
			return "%s 를 읽을 수 없습니다" % path

	for key: String in entries:
		current[key] = entries[key]

	return _write_absolute(path, JSON.stringify(current, "  ", false) + "\n")


static func _write_absolute(path: String, content: String) -> String:
	var dir := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		return "경로가 없습니다: %s" % dir
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "쓸 수 없습니다: %s" % path
	file.store_string(content)
	file.close()
	return ""
