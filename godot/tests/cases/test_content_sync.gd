extends TestCase

## 연결 단위 콘텐츠 동기화(content-download tasks 4.4, 4.8).
##
## 송신을 가짜로 바꿔 끼우고 매니페스트·조각·오류를 직접 넣는다. 체크섬 비교는
## owner 요구(2026-12-02)대로 일부러 망가뜨린 조각으로 확인한다.

const DIR := "user://test_content_sync"
const UNAVAILABLE := "(This line could not be loaded.)"
const NEW_KEY := "npc.sample_npc.greet.text.1"

var _sync: ContentSync = null
var _translator: TranslatorService = null
var _sent: Array[Dictionary] = []
var _seq := 0
var _finished: Array[bool] = []
var _fx: Dictionary = {}


func before_each() -> void:
	_translator = TranslatorService.new()
	_translator.load_translations()
	_sent = []
	_seq = 0
	_finished = []
	var cache := ContentCache.new(DIR, true)
	cache.clear()
	_sync = _new_sync(cache)
	_fx = Protocol.as_dict(JSON.parse_string(FileAccess.get_file_as_string(
		"res://tests/fixtures/content/dialogue_sample.chunks.json")))


func _new_sync(cache: ContentCache) -> ContentSync:
	var sync := ContentSync.new()
	sync.cache = cache
	sync.set_translator(_translator)
	sync.send_message = func(payload: Dictionary) -> bool:
		_sent.append(payload)
		return true
	sync.next_seq = func() -> int:
		_seq += 1
		return _seq
	sync.finished.connect(func(ok: bool) -> void: _finished.append(ok))
	return sync


func _manifest(version: String = "", format: int = 1) -> Dictionary:
	return {"type": "content_manifest", "bundles": [{
		"name": "dialogue", "version": version if not version.is_empty() else str(_fx["version"]),
		"format": format, "encoding": "gzip+base64", "chunks": 1,
	}]}


func _chunk(seq: int, data: String, index: int = 0, count: int = 1) -> Dictionary:
	return {"type": "content_chunk", "seq": seq, "bundle": "dialogue",
		"version": _fx["version"], "format": 1, "index": index, "count": count, "data": data}


## base64 한 글자를 바꿔 조각을 망가뜨린다.
func _corrupt(data: String, at: int = 40) -> String:
	var ch := data[at]
	return data.substr(0, at) + ("A" if ch != "A" else "B") + data.substr(at + 1)


func _start(manifest: Dictionary) -> void:
	_sync.begin_connection()
	_sync.handle_manifest(manifest)


func _cleanup() -> void:
	_sync.cache.clear()
	_sync.free()


func test_캐시가_없으면_받아_검증하고_적용한다() -> void:
	_start(_manifest())
	assert_eq(_sent.size(), 1)
	assert_eq(_sent[0]["type"], "content_fetch")
	assert_eq(_sent[0]["bundle"], "dialogue")
	assert_eq(_sent[0]["version"], _fx["version"])
	assert_true(_sync.is_syncing())
	assert_false(_sync.is_done())

	_sync.handle_chunk(_chunk(int(_sent[0]["seq"]), str(_fx["data"])))
	assert_true(_sync.is_done())
	assert_eq(_finished, [true] as Array[bool])
	assert_eq(_translator.t(NEW_KEY, {"player_name": "Ann"}), "Hello, Ann.")
	assert_eq(_sync.cache.version_of("dialogue"), _fx["version"])
	assert_true(FileAccess.file_exists(DIR + "/dialogue.json"))
	_cleanup()


func test_여러_조각이_로그인_응답과_섞여_와도_모은다() -> void:
	_start(_manifest())
	var seq := int(_sent[0]["seq"])
	var data := str(_fx["data"])
	_sync.handle_chunk(_chunk(seq, data.substr(80), 1, 2))
	assert_false(_sync.is_done())
	_sync.handle_chunk(_chunk(seq, data.substr(0, 80), 0, 2))
	assert_true(_sync.is_done())
	assert_eq(_translator.t("npc.sample_npc.greet.choice.1"), "Bye.")
	_cleanup()


func test_캐시와_버전이_같으면_요청하지_않는다() -> void:
	_start(_manifest())
	_sync.handle_chunk(_chunk(int(_sent[0]["seq"]), str(_fx["data"])))
	_sent.clear()

	# 다음 실행: 디스크 캐시를 다시 검증해 합치고 같은 매니페스트를 받는다
	var translator_before := _translator
	_translator = TranslatorService.new()
	_translator.load_translations()
	var next := _new_sync(ContentCache.new(DIR, true))
	assert_eq(next.load_cache(), 1)
	next.begin_connection()
	next.handle_manifest(_manifest())
	assert_true(_sent.is_empty(), "두 번째 접속은 content_fetch 를 보내지 않는다")
	assert_true(next.is_done())
	assert_eq(_translator.t("npc.sample_npc.greet.choice.1"), "Bye.")
	next.free()
	_translator = translator_before
	_cleanup()


func test_망가진_조각은_한_번_다시_받아_통과하면_적용한다() -> void:
	_start(_manifest())
	_sync.handle_chunk(_chunk(int(_sent[0]["seq"]), _corrupt(str(_fx["data"]))))
	assert_eq(_sent.size(), 2, "체크섬이 다르면 한 번 다시 요청한다")
	assert_false(_sync.is_done())
	assert_eq(_sync.cache.version_of("dialogue"), "", "망가진 사본은 저장하지 않는다")

	_sync.handle_chunk(_chunk(int(_sent[1]["seq"]), str(_fx["data"])))
	assert_true(_sync.is_done())
	assert_eq(_finished, [true] as Array[bool])
	assert_eq(_sync.cache.version_of("dialogue"), _fx["version"])
	_cleanup()


func test_두_번_다_망가지면_버리고_대체_문장으로_진행한다() -> void:
	_start(_manifest())
	var broken := _corrupt(str(_fx["data"]))
	_sync.handle_chunk(_chunk(int(_sent[0]["seq"]), broken))
	_sync.handle_chunk(_chunk(int(_sent[1]["seq"]), broken))
	assert_eq(_sent.size(), 2, "재요청은 한 번뿐이다")
	assert_true(_sync.is_done())
	assert_eq(_finished, [false] as Array[bool])
	assert_eq(_sync.failed_bundles(), ["dialogue"] as Array[String])
	assert_eq(_sync.cache.version_of("dialogue"), "")
	assert_false(FileAccess.file_exists(DIR + "/dialogue.json"))
	assert_eq(_translator.t(NEW_KEY), UNAVAILABLE)
	_cleanup()


func test_새_판이_망가지면_옛_캐시를_그대로_쓴다() -> void:
	var old_bytes := JSON.stringify({NEW_KEY: {"en": "Old line.", "ko": "옛 대사."}}).to_utf8_buffer()
	var old_version := ContentBundle.sha256_hex(old_bytes)
	_sync.cache.store("dialogue", old_version, 1, old_bytes,
		Protocol.as_dict(JSON.parse_string(old_bytes.get_string_from_utf8())))
	_sync.load_cache()
	assert_eq(_translator.t(NEW_KEY), "Old line.")

	_start(_manifest())
	var broken := _corrupt(str(_fx["data"]))
	_sync.handle_chunk(_chunk(int(_sent[0]["seq"]), broken))
	_sync.handle_chunk(_chunk(int(_sent[1]["seq"]), broken))
	assert_true(_sync.is_done())
	assert_eq(_sync.cache.version_of("dialogue"), old_version)
	assert_eq(_translator.t(NEW_KEY), "Old line.")
	var reloaded := ContentCache.new(DIR, true)
	reloaded.load_all()
	assert_eq(reloaded.version_of("dialogue"), old_version, "디스크 캐시도 그대로다")
	_cleanup()


func test_서버_오류_응답이면_실패로_진행한다() -> void:
	_start(_manifest())
	_sync.handle_error({"type": "error", "seq": _sent[0]["seq"], "reason_code": "COOLDOWN"})
	assert_true(_sync.is_done())
	assert_eq(_finished, [false] as Array[bool])
	_cleanup()


func test_30초_안에_조각이_다_오지_않으면_실패다() -> void:
	_start(_manifest())
	_sync.advance(29.0)
	assert_false(_sync.is_done())
	_sync.advance(2.0)
	assert_true(_sync.is_done())
	assert_eq(_sync.failed_bundles(), ["dialogue"] as Array[String])
	_cleanup()


func test_모르는_형식과_모르는_묶음은_받지_않는다() -> void:
	_start(_manifest("", 2))
	assert_true(_sent.is_empty())
	assert_true(_sync.is_done())
	_sync.begin_connection()
	_sync.handle_manifest({"bundles": [{"name": "../x", "version": "a".repeat(64), "format": 1}]})
	assert_true(_sent.is_empty())
	_cleanup()


func test_빈_매니페스트는_곧바로_끝난다() -> void:
	_start({"type": "content_manifest", "bundles": []})
	assert_true(_sync.is_done())
	assert_eq(_translator.t(NEW_KEY), UNAVAILABLE)
	_cleanup()


func test_매니페스트를_안_보내는_옛_서버는_스냅샷_뒤_2초_기다린다() -> void:
	_sync.begin_connection()
	_sync.advance(10.0)
	assert_false(_sync.is_done(), "스냅샷 전에는 기다린다")
	_sync.on_snapshots_ready()
	_sync.advance(1.5)
	assert_false(_sync.is_done())
	_sync.advance(1.0)
	assert_true(_sync.is_done())
	_cleanup()


func test_연결이_끊기면_조립을_버리고_새_연결에서_다시_한다() -> void:
	_start(_manifest())
	var data := str(_fx["data"])
	_sync.handle_chunk(_chunk(int(_sent[0]["seq"]), data.substr(0, 80), 0, 2))
	_sync.end_connection()
	_sync.handle_chunk(_chunk(int(_sent[0]["seq"]), data.substr(80), 1, 2))
	assert_false(_sync.is_done())
	assert_eq(_sync.cache.version_of("dialogue"), "")

	_start(_manifest())
	assert_eq(_sent.size(), 2)
	_sync.handle_chunk(_chunk(int(_sent[1]["seq"]), data))
	assert_true(_sync.is_done())
	_cleanup()


func test_게임_화면은_스냅샷과_동기화가_모두_끝나야_열린다() -> void:
	var gate := EntryGate.new(_sync)
	var opened: Array[bool] = []
	gate.opened.connect(func() -> void: opened.append(true))
	_start(_manifest())
	for kind: String in EntryGate.REQUIRED_SNAPSHOTS:
		gate.on_snapshot(kind)
	assert_true(opened.is_empty(), "자동 로그인이 내려받기보다 먼저 끝나도 기다린다")
	_sync.handle_chunk(_chunk(int(_sent[0]["seq"]), str(_fx["data"])))
	assert_eq(opened.size(), 1)

	# 같은 연결에서 로그아웃 뒤 다시 로그인하면 동기화를 다시 하지 않는다
	gate.reset()
	for kind: String in EntryGate.REQUIRED_SNAPSHOTS:
		gate.on_snapshot(kind)
	assert_eq(opened.size(), 2)
	assert_eq(_sent.size(), 1)
	_cleanup()
