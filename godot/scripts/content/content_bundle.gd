class_name ContentBundle
extends RefCounted

## 콘텐츠 묶음 한 판의 조립과 검증.
##
## 서버(`karnas-server` `content/bundles.py`)는 묶음 원본을 정규화 JSON 으로 만들고
## 그 바이트의 SHA-256 을 버전으로 삼는다. 전송은 gzip → base64 → 조각이다.
## 클라이언트는 조각을 `index` 자리에 모아 이어 붙이고 거꾸로 풀어, 해제한 바이트의
## SHA-256 이 서버가 알린 버전과 같을 때만 받아들인다.
##
## 묶음 이름은 아래 표로만 해석한다. 캐시 파일 경로에 이름이 들어가므로 모르는
## 이름은 받지 않는다. 키 규칙은 서버와 같은 정규식이다.

## 묶음 구조의 판. 모르는 판은 받지 않고 캐시를 그대로 둔다(R3.6)
const FORMAT := 1
const ENCODING := "gzip+base64"
## 해제 상한. 서버의 정규화 바이트 상한과 같다
const MAX_BYTES := 4 * 1024 * 1024

const DIALOGUE := "dialogue"
const QUEST := "quest"

## 묶음 이름 → 키 규칙
const KEY_RULES := {
	DIALOGUE: r"^npc\.(?!talk\.|trade\.|dialogue\.)[a-z0-9_]+\.",
	QUEST: r"^quest\.[a-z0-9_]+\.",
}

## 검증 결과 코드
const OK_CODE := ""
const ERR_DECODE := "decode_failed"
const ERR_TOO_LARGE := "too_large"
const ERR_CHECKSUM := "checksum_mismatch"
const ERR_PARSE := "parse_failed"
const ERR_KEY_RULE := "key_rule"

static var _rules: Dictionary = {}

var name := ""
var version := ""
var count := 0
var _parts: Dictionary = {}


func _init(bundle_name: String = "", bundle_version: String = "", total: int = 0) -> void:
	name = bundle_name
	version = bundle_version
	count = total


static func is_known(bundle_name: String) -> bool:
	return KEY_RULES.has(bundle_name)


## 키가 그 묶음의 키 규칙에 맞는가. 모르는 묶음이면 거짓이다.
static func key_matches(bundle_name: String, key: String) -> bool:
	if not is_known(bundle_name):
		return false
	if not _rules.has(bundle_name):
		_rules[bundle_name] = RegEx.create_from_string(str(KEY_RULES[bundle_name]))
	var rule: RegEx = _rules[bundle_name]
	return rule.search(key) != null


## 바이트의 SHA-256 16진수 소문자 64자
static func sha256_hex(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()


## 조각 하나를 넣는다. 같은 자리는 덮어쓴다. 다 모였으면 참.
func add(index: int, data: String) -> bool:
	if index < 0 or index >= count:
		push_warning("묶음 %s 조각 번호가 범위를 벗어났습니다: %d/%d" % [name, index, count])
		return is_complete()
	_parts[index] = data
	return is_complete()


func is_complete() -> bool:
	return count > 0 and _parts.size() == count


func joined() -> String:
	var out := PackedStringArray()
	for index: int in range(count):
		out.append(Protocol.as_string(_parts.get(index)))
	return "".join(out)


## 모인 조각을 풀어 검증한다. 결과는 `{error, bytes, entries}` 다.
##
## `error` 가 빈 문자열이면 통과다. `bytes` 는 서버가 해시한 정규화 바이트이며
## 캐시에 그대로 쓴다. 해시는 해제한 바이트로 잰다. 압축 결과는 판마다 같다는
## 보장이 없고 서버도 정규화 바이트로 버전을 만든다.
func decode() -> Dictionary:
	return ContentBundle.decode_data(name, version, joined())


static func decode_data(bundle_name: String, expected: String, data: String) -> Dictionary:
	if data.is_empty():
		return _failure(ERR_DECODE)
	var packed := Marshalls.base64_to_raw(data)
	if packed.is_empty():
		return _failure(ERR_DECODE)
	var bytes := packed.decompress_dynamic(MAX_BYTES, FileAccess.COMPRESSION_GZIP)
	if bytes.is_empty():
		# 상한을 넘으면 Godot 은 빈 배열을 돌려준다. 손상된 gzip 도 같다
		return _failure(ERR_DECODE)
	if bytes.size() > MAX_BYTES:
		return _failure(ERR_TOO_LARGE)
	return ContentBundle.verify_bytes(bundle_name, expected, bytes)


## 해제한 바이트(또는 캐시 파일)를 버전과 키 규칙으로 검증한다.
static func verify_bytes(
	bundle_name: String, expected: String, bytes: PackedByteArray
) -> Dictionary:
	if bytes.size() > MAX_BYTES:
		return _failure(ERR_TOO_LARGE)
	var actual := ContentBundle.sha256_hex(bytes)
	if actual != expected.to_lower():
		var failure := _failure(ERR_CHECKSUM)
		failure["actual"] = actual
		return failure

	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not (parsed is Dictionary):
		return _failure(ERR_PARSE)
	var entries: Dictionary = parsed
	for key: Variant in entries:
		if not (key is String) or not ContentBundle.key_matches(bundle_name, str(key)):
			var failure := _failure(ERR_KEY_RULE)
			failure["key"] = str(key)
			return failure
		if not (entries[key] is Dictionary):
			return _failure(ERR_PARSE)

	return {"error": OK_CODE, "bytes": bytes, "entries": entries}


static func _failure(code: String) -> Dictionary:
	return {"error": code, "bytes": PackedByteArray(), "entries": {}}
