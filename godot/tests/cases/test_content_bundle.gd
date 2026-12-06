extends TestCase

## 콘텐츠 묶음 조립과 체크섬 검증(content-download tasks 4.2, 4.8).
##
## 고정값 `dialogue_sample.chunks.json` 은 서버와 같은 방식(Python 정규화 JSON →
## gzip level 9, mtime 0 → base64)으로 만들었다. Godot 이 그 출력을 풀고 같은
## SHA-256 을 내는지가 tasks 0.4 의 확인이다.

const FIXTURE := "res://tests/fixtures/content/dialogue_sample.chunks.json"
const SAMPLE := "res://tests/fixtures/content/dialogue_sample.json"


static func fixture() -> Dictionary:
	return Protocol.as_dict(JSON.parse_string(FileAccess.get_file_as_string(FIXTURE)))


## 바이트를 서버 전송 형식으로 만든다. `{version, data}`
static func encode(bytes: PackedByteArray) -> Dictionary:
	return {
		"version": ContentBundle.sha256_hex(bytes),
		"data": Marshalls.raw_to_base64(bytes.compress(FileAccess.COMPRESSION_GZIP)),
	}


## base64 한 글자를 바꿔 조각을 망가뜨린다.
static func corrupt(data: String, at: int = 40) -> String:
	var ch := data[at]
	return data.substr(0, at) + ("A" if ch != "A" else "B") + data.substr(at + 1)


func test_파이썬_gzip_조각을_풀어_서버_체크섬과_맞춘다() -> void:
	var fx := fixture()
	var result := ContentBundle.decode_data(
		"dialogue", str(fx["version"]), str(fx["data"]))
	assert_eq(result["error"], "")
	var bytes: PackedByteArray = result["bytes"]
	assert_eq(bytes.size(), int(fx["size"]))
	var entries: Dictionary = result["entries"]
	var sample := Protocol.as_dict(JSON.parse_string(FileAccess.get_file_as_string(SAMPLE)))
	assert_eq(entries, sample)


func test_조각을_순서와_무관하게_모으고_중복은_덮어쓴다() -> void:
	var fx := fixture()
	var data := str(fx["data"])
	var bundle := ContentBundle.new("dialogue", str(fx["version"]), 3)
	var third := data.length() / 3
	assert_false(bundle.add(2, data.substr(third * 2)))
	assert_false(bundle.add(0, "망가진 값"))
	assert_false(bundle.add(0, data.substr(0, third)))
	assert_true(bundle.add(1, data.substr(third, third)))
	assert_eq(bundle.joined(), data)
	assert_eq(bundle.decode()["error"], "")


func test_범위를_벗어난_조각은_버린다() -> void:
	var bundle := ContentBundle.new("dialogue", "0".repeat(64), 1)
	assert_false(bundle.add(1, "x"))
	assert_false(bundle.add(-1, "x"))
	assert_false(bundle.is_complete())


func test_일부러_망가뜨린_조각은_체크섬이_다르다() -> void:
	var text := JSON.stringify({"npc.sample_npc.long.text.1": {
		"en": "word ".repeat(200), "ko": "낱말 ".repeat(200)}})
	var bytes := text.to_utf8_buffer()
	var encoded := encode(bytes)
	var good := ContentBundle.decode_data("dialogue", encoded["version"], encoded["data"])
	assert_eq(good["error"], "")

	# gzip 본문을 바꾸면 해제가 깨지거나 다른 바이트가 나온다. 어느 쪽도 통과하지 않는다
	var broken := ContentBundle.decode_data(
		"dialogue", encoded["version"], corrupt(encoded["data"]))
	assert_true([ContentBundle.ERR_CHECKSUM, ContentBundle.ERR_DECODE].has(broken["error"]),
		"오류 %s" % broken["error"])
	assert_true(Protocol.as_dict(broken["entries"]).is_empty())


func test_매니페스트_버전과_다르면_체크섬_불일치다() -> void:
	var fx := fixture()
	var result := ContentBundle.decode_data("dialogue", "f".repeat(64), str(fx["data"]))
	assert_eq(result["error"], ContentBundle.ERR_CHECKSUM)
	assert_eq(result["actual"], fx["version"])


func test_base64_가_아니면_해독_실패다() -> void:
	var result := ContentBundle.decode_data("dialogue", "0".repeat(64), "!!!!")
	assert_eq(result["error"], ContentBundle.ERR_DECODE)


func test_해제_상한을_넘으면_받지_않는다() -> void:
	var bytes := PackedByteArray()
	bytes.resize(ContentBundle.MAX_BYTES + 1)
	var encoded := encode(bytes)
	var result := ContentBundle.decode_data("dialogue", encoded["version"], encoded["data"])
	assert_ne(result["error"], "")


func test_키_규칙을_어기면_받지_않는다() -> void:
	for key: String in ["npc.talk.greeting", "npc.dialogue.farewell", "ui.login.title", "quest.x.y"]:
		var encoded := encode(JSON.stringify({key: {"en": "a", "ko": "가"}}).to_utf8_buffer())
		var result := ContentBundle.decode_data("dialogue", encoded["version"], encoded["data"])
		assert_eq(result["error"], ContentBundle.ERR_KEY_RULE, key)


func test_묶음별_키_규칙() -> void:
	assert_true(ContentBundle.key_matches("dialogue", "npc.farmer.intro.text.1"))
	assert_false(ContentBundle.key_matches("dialogue", "npc.trade.buy"))
	assert_true(ContentBundle.key_matches("quest", "quest.ch1_fields.title"))
	assert_false(ContentBundle.key_matches("quest", "npc.farmer.intro.text.1"))
	assert_false(ContentBundle.key_matches("unknown", "npc.farmer.x"))


func test_JSON_이_아니면_파싱_실패다() -> void:
	var encoded := encode("not json".to_utf8_buffer())
	var result := ContentBundle.decode_data("dialogue", encoded["version"], encoded["data"])
	assert_eq(result["error"], ContentBundle.ERR_PARSE)


## NPC 대사와 퀘스트 문장은 서버 묶음으로만 온다(content-download 5.2, item 54).
## 실행 파일 번역에 묶음 키가 다시 들어가면 그 문장이 .pck 에 실린다
func test_실행_파일_번역에는_묶음_키가_없다() -> void:
	var dir_path := TranslatorService.TRANSLATION_DIR
	assert_false(FileAccess.file_exists(dir_path.path_join("dialogue.json")), "옛 대사 파일")
	var dir := DirAccess.open(dir_path)
	assert_true(dir != null, dir_path)
	var found: Array[String] = []
	for file_name: String in dir.get_files():
		if not file_name.ends_with(".json"):
			continue
		var path := dir_path.path_join(file_name)
		var entries := Protocol.as_dict(JSON.parse_string(FileAccess.get_file_as_string(path)))
		for key: Variant in entries:
			for bundle_name: String in ContentBundle.KEY_RULES:
				if ContentBundle.key_matches(bundle_name, str(key)):
					found.append("%s: %s" % [file_name, key])
	assert_eq(found, [] as Array[String])
