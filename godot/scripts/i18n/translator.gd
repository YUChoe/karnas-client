class_name TranslatorService
extends Node

## 번역 계층. autoload 이름은 `Translator` 다.
##
## 서버는 문장을 만들지 않고 `message_key` 와 `params` 만 보낸다. 키를 문장으로
## 바꾸는 것은 클라이언트 책임이다.
##
## Godot 내장 번역(`tr()`, `.po`)을 쓰지 않는다. 서버 리소스가 키 → locale →
## 문장 구조이고 서버가 보내는 `params` 값이 언어별 dict 인 경우가 있어 커스텀
## 계층이 어차피 필요하다. 그렇다면 리소스를 그대로 재사용하는 편이 싸다.
##
## 자리표시자는 `{name}` 과 `{name:.Nf}` 두 가지이고 어느 쪽이든 뒤에 `|조사` 를 붙일 수 있다. `String.format` 을 쓰지 않고
## `_render_placeholders` 가 직접 바꾼다. JSON 파서가 숫자를 모두 float 으로 읽어
## `String.format` 은 정수 3 을 "3.0" 으로 내기 때문이다.
##
## - `{name}`: 숫자면 정수로 보인다. 반올림은 0.5 에서 0 의 반대쪽으로 올린다
##   (2.5 → 3, -2.5 → -3). 문자열은 그대로 둔다.
## - `{name:.Nf}`: 숫자를 소수 N 자리(0~9)로 고정해 보인다(3 → "3.0"). 반올림은
##   `{name}` 과 같이 0 의 반대쪽이다. 숫자가 아닌 값에는 형식을 무시한다.
##
## - `{name|을}`: 바꾼 값 끝소리에 맞는 조사를 붙인다(`Josa`, 을/를·이/가·은/는·과/와·
##   으로/로. 어느 쪽 낱말을 적어도 같다). "곤봉을", "검을", "활을" 처럼 "을(를)" 을 대신한다.
##
## 그 밖의 Python 포맷 스펙(`{v:>10}`)과 `{{` 이스케이프는 지원하지 않는다. params 에
## 없는 자리는 원문 그대로 남는다.
##
## 클래스 이름이 autoload 이름과 다른 것은 Godot 이 충돌을 막기 때문이다. 다른
## 스크립트는 autoload 식별자를 직접 쓰지 않고 이 타입으로 주입받는다.

## locale 이 바뀌었다. 화면은 이 신호로 텍스트를 다시 그린다. 재접속하지 않는다.
signal locale_changed(locale: String)

const TRANSLATION_DIR := "res://resources/translations"
const FALLBACK_LOCALE := "en"
## 클라이언트 UI 가 지원하는 locale. 서버의 `supported_locales` 와는 별개다.
const SUPPORTED_LOCALES: Array[String] = ["en", "ko"]
## 자리표시자 문법. 1 번 그룹이 이름, 2 번 그룹이 소수 자리 수, 3 번 그룹이 조사다.
const PLACEHOLDER_PATTERN := r"\{(\w+)(?::\.(\d)f)?(?:\|([가-힣]+))?\}"
## 스탯 식별자로 오는 param 이름과 그 이름 키 접두어
const PARAM_STAT := "stat"
const STAT_KEY_PREFIX := "ui.stat."
## 퀄리티 등급(1~5)으로 오는 param 이름(`shop.quality_revealed`)
const PARAM_QUALITY := "quality"
## 평판 단계 알림. `from`·`to` 가 단계 키(`neutral`)로 오며 단계 이름으로 바꾼다.
## 다른 키의 `from`·`to` 는 숫자·이름이라 이 접두어의 키에서만 바꾼다
const STANDING_KEY_PREFIX := "reputation.standing."
const STANDING_PARAMS: Array[String] = ["from", "to"]
const STAGE_KEY_PREFIX := "reputation.stage."
## 무기 숙련 알림(`skill.tier_up`, `skill.absorb.success`). 단계 숫자로 오는 param
const SKILL_KEY_PREFIX := "skill."
const SKILL_TIER_PARAMS: Array[String] = ["tier", "from", "to"]
## 방향 값(`north`)을 문장 안에 넣는 키. `direction` 을 방향 이름 메시지로 바꾼다.
## `go.invalid_direction` 은 잘못 들어온 값을 그대로 보여야 하므로 넣지 않는다
const DIRECTION_KEYS: Array[String] = ["movement.no_exit", "movement.success"]
const PARAM_DIRECTION := "direction"
const DIRECTION_KEY_PREFIX := "movement.direction."

## 묶음이 없을 때 그 묶음 키 대신 보일 문장 키(R7.3)
const BUNDLE_FALLBACK_KEYS := {"dialogue": "ui.content.dialogue_unavailable"}

## 키 → {locale → 문장}
var _messages: Dictionary = {}
## 묶음 이름 → 그 묶음이 더한 키 목록. 교체 때 지운다
var _bundle_keys: Dictionary = {}
## 묶음 이름 → {키: 묶음이 가린 실행 파일 값}. 묶음을 지우면 되돌린다
var _shadowed: Dictionary = {}
var _locale := FALLBACK_LOCALE
var _placeholder := RegEx.create_from_string(PLACEHOLDER_PATTERN)


func _ready() -> void:
	load_translations()


func get_locale() -> String:
	return _locale


## 지원하지 않는 locale 은 무시한다. 같은 값이면 신호를 내지 않는다.
func set_locale(locale: String) -> bool:
	if not SUPPORTED_LOCALES.has(locale):
		push_warning("지원하지 않는 locale: %s" % locale)
		return false
	if locale == _locale:
		return false
	_locale = locale
	locale_changed.emit(locale)
	return true


func key_count() -> int:
	return _messages.size()


## 번역 리소스를 읽는다. autoload 는 `_ready` 에서 호출하고 테스트는 직접 부른다.
func load_translations(directory: String = TRANSLATION_DIR) -> int:
	_messages = {}
	_bundle_keys = {}
	_shadowed = {}

	var dir := DirAccess.open(directory)
	if dir == null:
		push_warning("번역 디렉터리를 열 수 없습니다: %s" % directory)
		return 0

	for file_name: String in dir.get_files():
		if not file_name.ends_with(".json"):
			continue
		_merge_file(directory.path_join(file_name))

	return _messages.size()


## 내려받은 묶음을 실행 파일 번역 위에 합친다. 합친 키 수를 돌려준다.
##
## 같은 묶음의 이전 키는 먼저 지운다. 실행 파일에 같은 키가 있으면 서버가 보낸
## 묶음 값이 이긴다(R8.2, item 115 후속 owner 2026-12-05). 서버가 대사를 고쳐도
## 옛 실행 파일 문장이 화면에 남지 않게 한다. 가린 실행 파일 값은 기억해 두고
## 묶음을 지우면 되돌린다. 묶음 키는 묶음 규칙(`ContentBundle.key_matches`)을
## 통과한 것만 오므로 화면 틀 문구(`ui.*`)를 덮지 않는다.
func apply_bundle(bundle_name: String, entries: Dictionary) -> int:
	clear_bundle(bundle_name)
	var added: Array[String] = []
	var shadowed: Dictionary = {}
	for key: Variant in entries:
		var key_text := Protocol.as_string(key)
		if key_text.is_empty():
			continue
		if _messages.has(key_text):
			shadowed[key_text] = _messages[key_text]
		_messages[key_text] = Protocol.as_dict(entries[key])
		added.append(key_text)
	_bundle_keys[bundle_name] = added
	_shadowed[bundle_name] = shadowed
	return added.size()


## 묶음이 더한 키를 모두 지운다. 묶음이 가린 실행 파일 값은 되돌린다.
func clear_bundle(bundle_name: String) -> void:
	var shadowed: Dictionary = Protocol.as_dict(_shadowed.get(bundle_name))
	for key: String in Protocol.as_array(_bundle_keys.get(bundle_name)):
		if shadowed.has(key):
			_messages[key] = shadowed[key]
		else:
			_messages.erase(key)
	_bundle_keys.erase(bundle_name)
	_shadowed.erase(bundle_name)


func has_bundle(bundle_name: String) -> bool:
	return _bundle_keys.has(bundle_name)


## 키를 현재 locale 문장으로 바꾼다.
##
## 키가 없으면 키 문자열을 그대로 돌려준다. 서버가 새 키를 쓰기 시작했는데
## 클라이언트가 갱신되지 않은 상황에서 화면이 비지 않게 한다.
func t(key: String, params: Dictionary = {}) -> String:
	if not _messages.has(key):
		var fallback := _bundle_fallback(key)
		if not fallback.is_empty():
			return t(fallback)
		push_warning("번역 키 없음: %s" % key)
		return key

	var by_locale: Dictionary = Protocol.as_dict(_messages[key])
	var text := Protocol.as_string(
		by_locale.get(_locale, by_locale.get(FALLBACK_LOCALE, key)), key)

	if params.is_empty():
		return text
	if key.begins_with(STANDING_KEY_PREFIX):
		params = _with_stage_names(params)
	elif key.begins_with(SKILL_KEY_PREFIX):
		params = _with_skill_names(params)
	elif DIRECTION_KEYS.has(key):
		params = _with_direction_name(params)
	return _render_placeholders(text, resolve_params(params))


## 번역 키가 있는가. 없을 때 다른 값으로 떨어지려는 화면이 쓴다.
func has_key(key: String) -> bool:
	return _messages.has(key)


## 단계 키 params 를 단계 이름 메시지로 바꾼다. 모르는 단계는 그대로 둔다.
func _with_stage_names(params: Dictionary) -> Dictionary:
	var out := params.duplicate()
	for name: String in STANDING_PARAMS:
		var value: Variant = params.get(name)
		if value is String and _messages.has(STAGE_KEY_PREFIX + str(value)):
			out[name] = {"key": STAGE_KEY_PREFIX + str(value)}
	return out


## 방향 값을 방향 이름 메시지로 바꾼다. 모르는 값은 받은 그대로 둔다.
func _with_direction_name(params: Dictionary) -> Dictionary:
	var value: Variant = params.get(PARAM_DIRECTION)
	if not (value is String):
		return params
	var name_key := DIRECTION_KEY_PREFIX + str(value).to_lower()
	if not _messages.has(name_key):
		return params
	var out := params.duplicate()
	out[PARAM_DIRECTION] = {"key": name_key}
	return out


## 숙련 알림 params: 단계 숫자를 단계 이름 메시지로, 숙련 id 문자열을 이름 값으로 바꾼다.
## 상태 저장소가 먼저 소지품 이름으로 바꿔 두므로(`WeaponSkills.named_message`) 여기서는
## 맨손과 template_id 로만 떨어진다.
func _with_skill_names(params: Dictionary) -> Dictionary:
	var out := params.duplicate()
	for name: String in SKILL_TIER_PARAMS:
		var value: Variant = params.get(name)
		if value is int or value is float:
			out[name] = {"key": WeaponSkills.tier_key(Protocol.as_int(value))}
	var skill: Variant = params.get(WeaponSkills.PARAM_SKILL)
	if skill is String and str(skill).begins_with(WeaponSkills.PREFIX):
		out[WeaponSkills.PARAM_SKILL] = WeaponSkills.name_value(str(skill), [])
	return out


## `{"key": ..., "params": {...}}` 형태의 서버 메시지를 문장으로 바꾼다.
##
## `event.message`, `login_result.message`, 대화 대사가 모두 이 형태다.
func render(message: Dictionary) -> String:
	var key := Protocol.as_string(message.get("key"))
	if key.is_empty():
		return ""
	return t(key, Protocol.as_dict(message.get("params")))


## 키 페이로드와 언어별 dict 를 모두 받아 문장으로 만든다.
##
## 대사와 선택지는 키 형태다. 이 함수가 언어별 dict 와 문자열도 받는 것은 엔티티
## 이름처럼 번역 대상이 아닌 값을 같은 자리에 놓는 화면이 있기 때문이다.
func text_of(value: Variant) -> String:
	# 4.7 은 `is` 로 좁힌 뒤의 `as` 캐스트를 안전하지 않다고 본다. 지역 변수에
	# 담아 형을 확정한다
	if value is Dictionary:
		var candidate: Dictionary = value
		if candidate.has("key"):
			return render(candidate)
	return pick(value)


## 언어별 dict 에서 현재 locale 값을 고른다. 스칼라면 문자열로 바꿔 돌려준다.
##
## 엔티티 이름과 설명, 방 설명이 모두 `{"en": ..., "ko": ...}` 형태다. 서버가
## 지원하는 언어가 클라이언트보다 적으면 `en` 으로 떨어진다.
##
## 이름을 정하지 않은 플레이어의 이름은 번역 메시지(`{"key": "player.nameless",
## "params": {"n": 3}}`)로 온다(계약 entities.md "이름 값"). 그런 값은 문장으로 바꾼다.
func pick(value: Variant) -> String:
	if value is Dictionary:
		var by_locale: Dictionary = value
		if by_locale.has("key"):
			return render(by_locale)
		return Protocol.as_string(
			by_locale.get(_locale, by_locale.get(FALLBACK_LOCALE, "")))
	if value is String:
		return value
	if value == null:
		return ""
	return format_value(value)


## 값을 화면 문자열로 바꾼다. 숫자는 `decimals` 가 음수면 정수로, 아니면 소수
## `decimals` 자리로 보인다. 숫자가 아니면 `str()` 결과다.
static func format_value(value: Variant, decimals: int = -1) -> String:
	if value is String:
		return value
	if not (value is int or value is float):
		return str(value)
	if value is int and decimals < 0:
		return str(value)
	# `%.Nf` 의 0.5 처리는 플랫폼 C 라이브러리를 따른다(Windows 는 0 의 반대쪽, Linux 는
	# 짝수 쪽). 그래서 `round` 로 먼저 반올림하고 `%.Nf` 에는 끝자리가 정해진 값만 넘긴다.
	# `roundi` 는 int 범위를 넘으면 깨지므로 float 그대로 둔다
	var places := maxi(decimals, 0)
	var scale := pow(10.0, places)
	var text := "%.*f" % [places, round(float(value) * scale) / scale]
	# -0.4 처럼 0 으로 반올림되는 음수는 "-0" 이 된다
	return text.substr(1) if text.begins_with("-") and text.to_float() == 0.0 else text


## params 값이 언어별 dict 면 현재 locale 값을 고르고 스칼라면 그대로 둔다.
##
## `stat` 은 서버가 스탯 식별자(`strength`)로 보낸다(EoL 흡수 이벤트·거절).
## `ui.stat.<id>` 가 있으면 그 이름으로 바꾼다. `quality` 는 숫자 등급(1~5)이며
## 등급 이름(`item.quality.<n>`)으로 바꾼다.
##
## 값이 `{"key": ..., "params": ...}` 이면 그 메시지를 문장으로 바꾼다. 클라이언트가
## 남기는 행동 줄이 방향·지형 이름을 키로 담아 locale 이 바뀌면 다시 번역되게 한다.
func resolve_params(params: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in params:
		var value: Variant = params[key]
		var localised := false
		var nested := false
		if value is Dictionary:
			var candidate: Dictionary = value
			localised = candidate.has(FALLBACK_LOCALE)
			nested = candidate.has("key")

		if nested:
			out[key] = render(value)
		elif localised:
			out[key] = pick(value)
		elif key == PARAM_STAT and value is String and _messages.has(STAT_KEY_PREFIX + str(value)):
			out[key] = t(STAT_KEY_PREFIX + str(value))
		elif key == PARAM_QUALITY and (value is int or value is float):
			out[key] = t(ItemQuality.grade_key(Protocol.as_int(value)))
		else:
			out[key] = value
	return out


## 묶음이 없는 동안 그 묶음 키에 보일 대체 문장 키. 해당 없으면 빈 문자열.
func _bundle_fallback(key: String) -> String:
	for bundle_name: String in BUNDLE_FALLBACK_KEYS:
		if _bundle_keys.has(bundle_name):
			continue
		if ContentBundle.key_matches(bundle_name, key):
			return str(BUNDLE_FALLBACK_KEYS[bundle_name])
	return ""


## 자리표시자를 한 번에 바꾼다. 치환된 값 안의 `{...}` 는 다시 보지 않는다.
func _render_placeholders(text: String, params: Dictionary) -> String:
	var out := ""
	var cursor := 0
	for match: RegExMatch in _placeholder.search_all(text):
		var name := match.get_string(1)
		if not params.has(name):
			continue
		var digits := match.get_string(2)
		var value := format_value(params[name], int(digits) if not digits.is_empty() else -1)
		var particle := match.get_string(3)
		# 값이 비면 조사도, 그 뒤의 빈칸도 뺀다("를 찾을 수 없습니다" 가 되지 않게)
		if not particle.is_empty() and not value.is_empty():
			value += Josa.pick(value, particle)
		out += text.substr(cursor, match.get_start() - cursor) + value
		cursor = match.get_end()
		if value.is_empty() and not particle.is_empty() and text.substr(cursor, 1) == " ":
			cursor += 1
	return out + text.substr(cursor)


func _merge_file(path: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_warning("번역 파일이 비었거나 읽을 수 없습니다: %s" % path)
		return

	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_warning("번역 파일 형식 오류: %s" % path)
		return

	var data: Dictionary = parsed
	for key: Variant in data:
		var key_text := Protocol.as_string(key)
		if _messages.has(key_text):
			push_warning("번역 키 중복: %s (%s)" % [key_text, path])
		_messages[key_text] = Protocol.as_dict(data[key])
