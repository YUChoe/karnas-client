class_name ContentSync
extends Node

## 연결 단위 콘텐츠 동기화.
##
## 서버는 인증 전 `client_info` 뒤에 `content_manifest` 를 한 번 보낸다. 묶음마다
## 캐시 버전과 비교해 다르거나 없으면 `content_fetch` 를 보내고, 돌아온
## `content_chunk` 를 모아 검증한 뒤 캐시와 번역 계층에 넣는다. 로그인 화면 입력과
## 자동 로그인은 막지 않는다. 게임 화면 전환만 `is_done()` 을 기다린다.
##
## 해제한 바이트의 SHA-256 이 서버가 알린 버전과 다르면 한 번 다시 받는다. 그래도
## 다르면 버리고 캐시(없으면 대체 문장)로 진행하며 경고를 남긴다. 서버 오류 응답,
## 30초 초과도 같은 실패 처리다.
##
## 같은 연결에서 로그아웃 뒤 다시 로그인하면 결과를 그대로 쓴다. 연결이 끊기면
## 진행 중 조립을 버리고 다음 READY 에서 다시 시작한다.

## 이 연결의 동기화가 끝났다. 실패가 하나라도 있으면 거짓이다
signal finished(ok: bool)
## 묶음을 받는 중인가. 로그인 화면 진행 표시에 쓴다
signal syncing_changed(syncing: bool)

enum Phase { IDLE, WAITING_MANIFEST, FETCHING, DONE }

## 요청 하나가 끝나기를 기다리는 시간(R7.1)
const FETCH_TIMEOUT := 30.0
## 매니페스트를 보내지 않는 옛 서버에서 스냅샷 뒤 기다리는 시간(R7.6)
const LEGACY_WAIT := 2.0
## 같은 묶음 요청 횟수 상한. 체크섬 불일치면 한 번 다시 받는다. 서버 상한은 3
const MAX_ATTEMPTS := 2

## 메시지 송신과 seq 발급. `bind` 가 연결로 채우고 테스트는 바꿔 끼운다
var send_message: Callable
var next_seq: Callable
var cache: ContentCache = null

var _translator: TranslatorService = null
var _phase: Phase = Phase.IDLE
## 묶음 이름 → {seq, version, attempts, elapsed, assembly}
var _pending: Dictionary = {}
var _failed: Array[String] = []
var _legacy_remaining := -1.0


## 부모 노드 아래에 만들어 배선하고 기동 캐시를 번역 계층에 합친다.
static func attach(parent: Node, connection: Connection, dispatcher: Dispatcher,
		translator: TranslatorService) -> ContentSync:
	var sync := ContentSync.new()
	parent.add_child(sync)
	sync.bind(connection, dispatcher, translator, ContentCache.new())
	sync.load_cache()
	return sync


func bind(connection: Connection, dispatcher: Dispatcher,
		translator: TranslatorService, content_cache: ContentCache) -> void:
	send_message = connection.send
	next_seq = connection.next_seq
	connection.state_changed.connect(_on_state_changed)
	dispatcher.content_manifest_received.connect(handle_manifest)
	dispatcher.content_chunk_received.connect(handle_chunk)
	dispatcher.protocol_error.connect(handle_error)
	set_translator(translator)
	cache = content_cache


func set_translator(translator: TranslatorService) -> void:
	_translator = translator


## 기동 때 검증된 캐시를 번역 계층에 합친다. 합친 묶음 수를 돌려준다.
func load_cache() -> int:
	var names := cache.load_all()
	for bundle_name: String in names:
		var added := _translator.apply_bundle(bundle_name, cache.entries_of(bundle_name))
		print("콘텐츠 캐시 %s 사용: 버전 %s, 키 %d" % [
			bundle_name, cache.version_of(bundle_name).substr(0, 12), added])
	return names.size()


func get_phase() -> Phase:
	return _phase


func is_done() -> bool:
	return _phase == Phase.DONE


func is_syncing() -> bool:
	return _phase == Phase.FETCHING


func failed_bundles() -> Array[String]:
	return _failed.duplicate()


## 새 연결이 READY 가 됐다. 매니페스트를 기다린다.
func begin_connection() -> void:
	_reset()
	_phase = Phase.WAITING_MANIFEST


## 연결이 끊겼다. 진행 중 조립을 버린다.
func end_connection() -> void:
	var was_syncing := is_syncing()
	_reset()
	if was_syncing:
		syncing_changed.emit(false)


## 로그인 스냅샷이 다 왔다. 매니페스트가 아직이면 옛 서버로 보고 잠시 기다린다.
func on_snapshots_ready() -> void:
	if _phase != Phase.WAITING_MANIFEST or _legacy_remaining >= 0.0:
		return
	print("콘텐츠 매니페스트를 아직 받지 못했습니다. %.0f초 뒤 캐시로 진행합니다" % LEGACY_WAIT)
	_legacy_remaining = LEGACY_WAIT


func handle_manifest(payload: Dictionary) -> void:
	if _phase != Phase.WAITING_MANIFEST:
		push_warning("콘텐츠 매니페스트를 %s 단계에서 받아 무시합니다" % Phase.keys()[_phase])
		return
	_legacy_remaining = -1.0

	for value: Variant in Protocol.as_array(payload.get("bundles")):
		var entry := Protocol.as_dict(value)
		var bundle_name := Protocol.as_string(entry.get("name"))
		var version := Protocol.as_string(entry.get("version")).to_lower()
		var format := Protocol.as_int(entry.get("format"), -1)
		if not ContentBundle.is_known(bundle_name):
			push_warning("모르는 콘텐츠 묶음을 건너뜁니다: %s" % bundle_name)
			continue
		if format != ContentBundle.FORMAT:
			push_warning("콘텐츠 묶음 %s 의 형식 %d 를 모릅니다. 캐시를 그대로 둡니다"
				% [bundle_name, format])
			continue
		if version.length() != 64:
			push_warning("콘텐츠 묶음 %s 의 버전이 잘못됐습니다: %s" % [bundle_name, version])
			continue
		if cache.version_of(bundle_name) == version:
			print("콘텐츠 %s 는 캐시와 같습니다: %s" % [bundle_name, version.substr(0, 12)])
			continue
		_request(bundle_name, version, 0)

	if _pending.is_empty():
		_finish()
		return
	_phase = Phase.FETCHING
	syncing_changed.emit(true)


func handle_chunk(payload: Dictionary) -> void:
	var bundle_name := Protocol.as_string(payload.get("bundle"))
	if not _pending.has(bundle_name):
		push_warning("요청하지 않은 콘텐츠 조각을 무시합니다: %s" % bundle_name)
		return
	var pending := Protocol.as_dict(_pending[bundle_name])
	var version := Protocol.as_string(payload.get("version")).to_lower()
	var count := Protocol.as_int(payload.get("count"))
	if Protocol.as_int(payload.get("format"), -1) != ContentBundle.FORMAT or count <= 0:
		_fail(bundle_name, "bad_chunk_header")
		return

	# 다른 판의 조각이 오면 이전 조립을 버린다. 서버는 요청 뒤 원본이 바뀌면
	# 매니페스트와 다른 현재 판을 보낸다(R5.9). 검증은 조각이 담은 판으로 한다
	var assembly: ContentBundle = pending.get("assembly")
	if assembly == null or assembly.version != version or assembly.count != count:
		assembly = ContentBundle.new(bundle_name, version, count)
		pending["assembly"] = assembly
	pending["elapsed"] = 0.0
	if assembly.add(Protocol.as_int(payload.get("index"), -1),
			Protocol.as_string(payload.get("data"))):
		_complete(bundle_name, assembly)


## `content_fetch` 에 대한 `error`(COOLDOWN, INVALID_PARAMS 등)
func handle_error(payload: Dictionary) -> void:
	var seq := Protocol.as_int(payload.get("seq"), 0)
	for bundle_name: String in _pending.keys():
		if Protocol.as_int(Protocol.as_dict(_pending[bundle_name]).get("seq")) == seq:
			_fail(bundle_name, "server_error " + Protocol.as_string(payload.get("reason_code")))
			return


## 시간을 흘린다. `_process` 가 부르고 테스트는 직접 부른다.
func advance(delta: float) -> void:
	if _legacy_remaining >= 0.0:
		_legacy_remaining -= delta
		if _legacy_remaining < 0.0 and _phase == Phase.WAITING_MANIFEST:
			push_warning("콘텐츠 매니페스트 없이 진행합니다(옛 서버). 캐시 묶음 %d개"
				% cache.bundle_names().size())
			_finish()
	for bundle_name: String in _pending.keys():
		var pending := Protocol.as_dict(_pending[bundle_name])
		var elapsed := Protocol.as_float(pending.get("elapsed")) + delta
		pending["elapsed"] = elapsed
		if elapsed > FETCH_TIMEOUT:
			_fail(bundle_name, "timeout")


func _process(delta: float) -> void:
	if _phase == Phase.FETCHING or _legacy_remaining >= 0.0:
		advance(delta)


func _request(bundle_name: String, version: String, attempts: int) -> void:
	var seq := int(next_seq.call())
	_pending[bundle_name] = {
		"seq": seq, "version": version, "attempts": attempts + 1,
		"elapsed": 0.0, "assembly": null,
	}
	var sent := bool(send_message.call({
		"type": Protocol.CONTENT_FETCH, "seq": seq,
		"bundle": bundle_name, "version": version,
	}))
	if not sent:
		_fail(bundle_name, "send_failed")
		return
	print("콘텐츠 %s 요청(%d회째): %s" % [bundle_name, attempts + 1, version.substr(0, 12)])


func _complete(bundle_name: String, assembly: ContentBundle) -> void:
	var result := assembly.decode()
	var error := Protocol.as_string(result.get("error"))
	if error.is_empty():
		var entries := Protocol.as_dict(result.get("entries"))
		var bytes: PackedByteArray = result.get("bytes")
		cache.store(bundle_name, assembly.version, ContentBundle.FORMAT, bytes, entries)
		var added := _translator.apply_bundle(bundle_name, entries)
		print("콘텐츠 %s 적용: 버전 %s, 키 %d" % [bundle_name, assembly.version.substr(0, 12), added])
		_pending.erase(bundle_name)
		_finish_if_idle()
		return

	var pending := Protocol.as_dict(_pending[bundle_name])
	var attempts := Protocol.as_int(pending.get("attempts"))
	var retryable := error == ContentBundle.ERR_CHECKSUM or error == ContentBundle.ERR_DECODE
	push_warning("콘텐츠 %s 검증 실패(%s, %d회째): 서버 %s, 받은 값 %s" % [
		bundle_name, error, attempts, assembly.version.substr(0, 12),
		Protocol.as_string(result.get("actual"), "-").substr(0, 12)])
	if retryable and attempts < MAX_ATTEMPTS:
		_request(bundle_name, Protocol.as_string(pending.get("version")), attempts)
		return
	_fail(bundle_name, error)


func _fail(bundle_name: String, reason: String) -> void:
	_pending.erase(bundle_name)
	if not _failed.has(bundle_name):
		_failed.append(bundle_name)
	var fallback := ("캐시 %s 로 진행" % cache.version_of(bundle_name).substr(0, 12)
		if cache.has_bundle(bundle_name) else "캐시 없음, 대체 문장으로 진행")
	push_warning("콘텐츠 %s 내려받기 실패(%s): %s" % [bundle_name, reason, fallback])
	_finish_if_idle()


func _finish_if_idle() -> void:
	if _pending.is_empty() and _phase == Phase.FETCHING:
		_finish()


func _finish() -> void:
	var was_syncing := is_syncing()
	_phase = Phase.DONE
	_legacy_remaining = -1.0
	if was_syncing:
		syncing_changed.emit(false)
	finished.emit(_failed.is_empty())


func _reset() -> void:
	_phase = Phase.IDLE
	_pending = {}
	_failed = []
	_legacy_remaining = -1.0


func _on_state_changed(state: Connection.State) -> void:
	if state == Connection.State.READY:
		begin_connection()
	elif state == Connection.State.DISCONNECTED:
		end_connection()
