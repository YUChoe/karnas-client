extends TestCase

## 콘텐츠 캐시 저장과 기동 재검증(content-download tasks 4.3, 4.8).
##
## 실제 `user://content` 를 건드리지 않게 테스트 전용 디렉터리를 쓴다.

const DIR := "user://test_content_cache"

var _cache: ContentCache = null
var _sample: Dictionary = {}


func before_each() -> void:
	_cache = ContentCache.new(DIR, true)
	_cache.clear()
	var fx := Protocol.as_dict(JSON.parse_string(FileAccess.get_file_as_string(
		"res://tests/fixtures/content/dialogue_sample.chunks.json")))
	_sample = ContentBundle.decode_data("dialogue", str(fx["version"]), str(fx["data"]))
	_sample["version"] = fx["version"]


func _store_sample(cache: ContentCache) -> bool:
	return cache.store("dialogue", str(_sample["version"]), 1,
		_sample["bytes"], _sample["entries"])


func test_저장한_사본을_기동_때_다시_검증해_읽는다() -> void:
	assert_true(_store_sample(_cache))
	assert_true(FileAccess.file_exists(DIR + "/dialogue.json"))
	assert_true(FileAccess.file_exists(DIR + "/manifest.json"))
	assert_false(FileAccess.file_exists(DIR + "/dialogue.json.tmp"), "임시 파일이 남지 않는다")

	var reloaded := ContentCache.new(DIR, true)
	assert_eq(reloaded.load_all(), ["dialogue"] as Array[String])
	assert_eq(reloaded.version_of("dialogue"), _sample["version"])
	assert_eq(reloaded.entries_of("dialogue"), _sample["entries"])
	_cache.clear()


func test_사본이_망가지면_기동_때_지운다() -> void:
	assert_true(_store_sample(_cache))
	var file := FileAccess.open(DIR + "/dialogue.json", FileAccess.WRITE)
	file.store_string("{\"npc.sample_npc.greet.text.1\": {\"en\": \"tampered\", \"ko\": \"변조\"}}")
	file.close()

	var reloaded := ContentCache.new(DIR, true)
	assert_true(reloaded.load_all().is_empty())
	assert_false(reloaded.has_bundle("dialogue"))
	assert_false(FileAccess.file_exists(DIR + "/dialogue.json"), "망가진 사본을 지운다")
	var again := ContentCache.new(DIR, true)
	again.load_all()
	assert_eq(again.version_of("dialogue"), "", "기록에서도 빠진다")
	_cache.clear()


func test_기록된_버전이_다르면_버린다() -> void:
	assert_true(_cache.store("dialogue", "a".repeat(64), 1, _sample["bytes"], _sample["entries"]))
	var reloaded := ContentCache.new(DIR, true)
	assert_true(reloaded.load_all().is_empty())
	_cache.clear()


func test_모르는_형식의_기록은_버린다() -> void:
	assert_true(_cache.store("dialogue", str(_sample["version"]), 2,
		_sample["bytes"], _sample["entries"]))
	var reloaded := ContentCache.new(DIR, true)
	assert_true(reloaded.load_all().is_empty())
	_cache.clear()


func test_같은_묶음을_다시_저장하면_교체한다() -> void:
	assert_true(_store_sample(_cache))
	var bytes := JSON.stringify({"npc.sample_npc.next.text.1": {"en": "b", "ko": "나"}}).to_utf8_buffer()
	var version := ContentBundle.sha256_hex(bytes)
	var entries := Protocol.as_dict(JSON.parse_string(bytes.get_string_from_utf8()))
	assert_true(_cache.store("dialogue", version, 1, bytes, entries))

	var reloaded := ContentCache.new(DIR, true)
	reloaded.load_all()
	assert_eq(reloaded.version_of("dialogue"), version)
	assert_true(reloaded.entries_of("dialogue").has("npc.sample_npc.next.text.1"))
	_cache.clear()


func test_비영속이면_메모리에만_둔다() -> void:
	var memory := ContentCache.new(DIR, false)
	assert_true(_store_sample(memory))
	assert_eq(memory.version_of("dialogue"), _sample["version"])
	assert_false(FileAccess.file_exists(DIR + "/dialogue.json"))
	assert_true(memory.load_all().is_empty(), "다음 실행에는 남지 않는다")


func test_모르는_묶음은_저장하지_않는다() -> void:
	assert_false(_cache.store("../evil", "a".repeat(64), 1, PackedByteArray(), {}))
	assert_false(_cache.has_bundle("../evil"))
