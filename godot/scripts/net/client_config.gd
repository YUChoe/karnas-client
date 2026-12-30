class_name ClientConfig
extends RefCounted

## 접속 설정. `user://client.cfg` 에 보관한다.
##
## 파일이 없으면 기본값으로 만든다. 사용자가 편집기 없이도 접속 대상을 바꿀 수
## 있어야 하므로 ProjectSettings 가 아니라 쓰기 가능한 위치를 쓴다.
##
## 접속 대상은 프로파일로 고른다. `dev` 는 같은 기계의 게이트웨이, `production`
## 은 배포된 도메인이다. 프로파일이 host·port·secure 를 덮으므로 환경을 바꾸는
## 일이 한 줄 편집이 된다. 셋을 직접 정하려면 `custom` 을 쓴다.
##
## 기본 프로파일은 실행 형태로 정한다. 편집기에서 돌리면 `dev`, 그 밖에는
## `production` 이다. 배포한 실행 파일이 localhost 를 보는 사고를 막는다.
## 개발 빌드(itch.io `windows-dev`)도 `production` 이다. 서비스 오픈 전에는
## 운영 서버가 개발 서버이고, 그 빌드는 운영 서버에서 e2e 시험을 하는 용도다.
## 개발 빌드는 내보내기 프리셋 `Windows Desktop Dev` 가 만들며 기능 태그
## `devbuild` 로 자신을 밝힌다. 로컬 서버에 붙으려면 `--profile=dev` 를 준다.
##
## 파일에 적힌 프로파일은 그것을 쓴 빌드가 지금 도는 빌드와 같은 종류일 때만
## 따른다. 프로파일을 고르는 UI 가 없으므로 저장된 값은 사용자의 선택이 아니라
## 이전 실행이 남긴 메아리다. 편집기로 한 번 돌린 기계에서 상용 실행 파일이
## localhost 를 보는 일이 실제로 있었다. 명령줄로 고른 프로파일도 같은 이유로
## 저장하지 않는다. 한 번 `--profile=dev` 로 띄운 뒤 계속 localhost 를 보게 된다.
##
## 명령줄로도 바꿀 수 있다. 한 빌드로 두 환경을 오갈 때 쓴다.
##
##     "The Karnas Chronicles.exe" --profile=dev
##     godot --path godot -- --profile=production
##
## 화면 언어는 영어다. 실행 옵션으로만 바꾸고 파일에 저장하지 않는다(`launch_locale`).
##
##     "The Karnas Chronicles.exe" --language=ko
##     https://<주소>/play/?language=ko

const CONFIG_PATH := "user://client.cfg"
const SECTION_NETWORK := "network"
const SECTION_UI := "ui"

const SECTION_AUTH := "auth"
const SECTION_PAD := "pad"

const PROFILE_DEV := "dev"
const PROFILE_PRODUCTION := "production"
## host·port·secure 를 파일 값 그대로 쓴다
const PROFILE_CUSTOM := "custom"

## 프로파일별 접속 대상.
##
## `secure` 가 참이면 `wss` 다. nginx 가 TLS 를 끝내고 평문으로 게이트웨이에
## 넘긴다. 클라이언트가 보는 것은 nginx 쪽이므로 여기서는 참이어야 한다.
const PROFILES := {
	PROFILE_DEV: {"host": "localhost", "port": 3000, "secure": false},
	PROFILE_PRODUCTION: {"host": "mud.noizze.net", "port": 443, "secure": true},
}

## 개발 빌드가 자신을 밝히는 기능 태그. 내보내기 프리셋의 `custom_features` 다
const FEATURE_DEV := "devbuild"

## 빌드 종류. 저장된 설정을 따를지 가르는 기준이다
##
## 편집기(`dev`)와 개발 빌드(`devbuild`)를 나눈다. 둘의 기본 대상이 달라
## 편집기가 남긴 `profile="dev"` 를 개발 빌드가 물려받으면 안 된다
const FLAVOUR_DEV := "dev"
const FLAVOUR_DEVBUILD := "devbuild"
const FLAVOUR_PRODUCTION := "production"
const FLAVOUR_WEB := "web"

const DEFAULT_LOCALE := "en"
## 언어 실행 옵션. 명령줄과 웹 주소가 같은 이름을 쓴다
const LANGUAGE_FLAG := "--language"
const LANGUAGE_QUERY := "language"

var profile := PROFILE_DEV
var host := "localhost"
var port := 3000
var secure := false
## 이번 실행의 언어. 저장하지 않는다
var locale := DEFAULT_LOCALE
var auto_login := false
## 미니맵 현재 칸 테두리의 맥박. 움직임이 거슬리면 설정에서 끈다
var minimap_pulse := true
## 방을 옮길 때 가운데 칸 전환 효과. 접근성 설정에서 끌 수 있다
var room_transition := true
## 어두운 곳의 밝기(0 기본, 1 조금 밝게, 2 밝게). 화면만 밝아진다
var dark_brightness := 0
## 다른 플레이어의 치장(스킨)을 그리지 않는다(서버 wallet tasks W2.5)
var hide_skins := false
## 게임패드 설정(게임패드 design 7절 첫 판). PadSettings 가 PadInput·PadGlyphs 에 건다
var pad_swap := false
var pad_glyphs := "auto"
var pad_deadzone := 0.3
var pad_rumble := true
var _path := CONFIG_PATH


## 지금 도는 빌드의 종류.
static func build_flavour() -> String:
	if OS.has_feature("editor"):
		return FLAVOUR_DEV
	if OS.has_feature(FEATURE_DEV):
		return FLAVOUR_DEVBUILD
	if OS.has_feature("web"):
		return FLAVOUR_WEB
	return FLAVOUR_PRODUCTION


## 지금 빌드의 기본 프로파일.
static func default_profile() -> String:
	return ClientConfig.profile_for_flavour(ClientConfig.build_flavour())


## 편집기면 개발, 그 밖에는 상용이다. 개발 빌드도 상용이다.
static func profile_for_flavour(flavour: String) -> String:
	if flavour == FLAVOUR_DEV:
		return PROFILE_DEV
	return PROFILE_PRODUCTION


## 명령줄에서 `--profile=<이름>` 을 찾는다. 없거나 모르는 이름이면 빈 문자열.
##
## 엔진이 삼키는 인자가 있어 `--` 앞뒤를 모두 본다.
static func profile_from_cmdline() -> String:
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()

	for arg: String in args:
		if not arg.begins_with("--profile="):
			continue
		var name := arg.substr("--profile=".length())
		if name == PROFILE_CUSTOM or PROFILES.has(name):
			return name
		push_warning("모르는 프로파일: %s" % name)

	return ""


## 이번 실행의 언어. 옵션이 없거나 모르는 언어면 영어다.
static func launch_locale() -> String:
	var search := ""
	if OS.has_feature("web"):
		search = str(JavaScriptBridge.eval("window.location.search", true))
	return ClientConfig.locale_from(OS.get_cmdline_args() + OS.get_cmdline_user_args(),
		TranslationServer.get_locale(), search)


## 명령줄 인자, 엔진 locale, 웹 주소의 `?` 뒤에서 언어를 고른다.
##
## 엔진에도 `--language <값>` 이 있어 띄어 쓴 모양은 엔진이 가져가고 인자 목록에
## 남지 않는다. 대신 그 값이 엔진 locale 이 된다. `project.godot` 의
## `internationalization/locale/test` 가 `en` 이라 옵션이 없으면 운영체제 언어와
## 상관없이 엔진 locale 은 `en` 이다. `--` 뒤의 인자는 엔진이 건드리지 않는다.
static func locale_from(args: PackedStringArray, engine_locale: String, search: String) -> String:
	var asked := engine_locale
	for pair: String in search.trim_prefix("?").split("&", false):
		if pair.get_slice("=", 0) == LANGUAGE_QUERY:
			asked = pair.substr(LANGUAGE_QUERY.length() + 1).uri_decode()
	for i: int in args.size():
		if args[i].begins_with(LANGUAGE_FLAG + "="):
			asked = args[i].substr(LANGUAGE_FLAG.length() + 1)
		elif args[i] == LANGUAGE_FLAG:
			asked = args[i + 1] if i + 1 < args.size() else ""

	if TranslatorService.SUPPORTED_LOCALES.has(asked):
		return asked
	push_warning("모르는 언어: %s" % asked)
	return DEFAULT_LOCALE


## `path` 는 테스트가 임시 파일을 줄 때만 쓴다.
static func load_or_create(path: String = CONFIG_PATH) -> ClientConfig:
	var config := ClientConfig.new()
	config._path = path
	config.locale = ClientConfig.launch_locale()
	var file := ConfigFile.new()
	var loaded := file.load(path) == OK

	if loaded:
		config.auto_login = Protocol.as_bool(
			file.get_value(SECTION_AUTH, "auto_login", false))
		config.minimap_pulse = Protocol.as_bool(
			file.get_value(SECTION_UI, "minimap_pulse", true))
		config.room_transition = Protocol.as_bool(
			file.get_value(SECTION_UI, "room_transition", true))
		config.dark_brightness = clampi(Protocol.as_int(file.get_value(SECTION_UI, "dark_brightness", 0)), 0, 2)
		config.hide_skins = Protocol.as_bool(file.get_value(SECTION_UI, "hide_skins", false))
		config.pad_swap = Protocol.as_bool(file.get_value(SECTION_PAD, "swap", false))
		config.pad_glyphs = Protocol.as_string(file.get_value(SECTION_PAD, "glyphs", "auto"), "auto")
		config.pad_deadzone = Protocol.as_float(file.get_value(SECTION_PAD, "deadzone", 0.3), 0.3)
		config.pad_rumble = Protocol.as_bool(file.get_value(SECTION_PAD, "rumble", true))

	# 같은 종류의 빌드가 쓴 설정만 따른다. 상용 실행 파일이 편집기 실행의
	# 잔재를 물려받으면 배포한 클라이언트가 localhost 를 본다
	var flavour := ClientConfig.build_flavour()
	var stored := ""
	if Protocol.as_string(
			file.get_value(SECTION_NETWORK, "flavour", "")) == flavour:
		stored = Protocol.as_string(
			file.get_value(SECTION_NETWORK, "profile", ""))

	var from_cmdline := ClientConfig.profile_from_cmdline()
	var chosen := from_cmdline

	if chosen.is_empty():
		chosen = stored
	if chosen.is_empty():
		chosen = ClientConfig.default_profile()

	config.profile = chosen

	if chosen == PROFILE_CUSTOM:
		# 파일 값이 진실이다. 프로파일에 없는 대상에 붙을 때 쓴다
		config.host = Protocol.as_string(
			file.get_value(SECTION_NETWORK, "host", "localhost"), "localhost")
		config.port = Protocol.as_int(
			file.get_value(SECTION_NETWORK, "port", 3000), 3000)
		config.secure = Protocol.as_bool(
			file.get_value(SECTION_NETWORK, "secure", false))
	else:
		config.apply_profile(chosen)

	# 다른 빌드가 쓴 파일이면 지금 값으로 덮는다. 다음 실행에 같은 판정을
	# 되풀이하지 않는다. 명령줄로 고른 값은 이번 실행에만 쓴다
	if (not loaded or stored.is_empty()) and from_cmdline.is_empty():
		config.save()

	return config


## 프로파일의 접속 대상을 host·port·secure 에 옮긴다.
func apply_profile(name: String) -> bool:
	if not PROFILES.has(name):
		push_warning("모르는 프로파일: %s" % name)
		return false

	var target: Dictionary = PROFILES[name]
	profile = name
	host = Protocol.as_string(target.get("host"), host)
	port = Protocol.as_int(target.get("port"), port)
	secure = Protocol.as_bool(target.get("secure"))
	return true


func save() -> void:
	var file := ConfigFile.new()
	file.set_value(SECTION_NETWORK, "flavour", ClientConfig.build_flavour())
	file.set_value(SECTION_NETWORK, "profile", profile)
	# 프로파일이 덮어쓰는 값이지만 함께 적는다. 파일만 보고도 어디에 붙는지
	# 알 수 있어야 한다. custom 일 때만 이 값들이 읽힌다
	file.set_value(SECTION_NETWORK, "host", host)
	file.set_value(SECTION_NETWORK, "port", port)
	file.set_value(SECTION_NETWORK, "secure", secure)
	file.set_value(SECTION_UI, "minimap_pulse", minimap_pulse)
	file.set_value(SECTION_UI, "room_transition", room_transition)
	file.set_value(SECTION_UI, "dark_brightness", dark_brightness)
	file.set_value(SECTION_UI, "hide_skins", hide_skins)
	file.set_value(SECTION_AUTH, "auto_login", auto_login)
	file.set_value(SECTION_PAD, "swap", pad_swap)
	file.set_value(SECTION_PAD, "glyphs", pad_glyphs)
	file.set_value(SECTION_PAD, "deadzone", pad_deadzone)
	file.set_value(SECTION_PAD, "rumble", pad_rumble)

	var status := file.save(_path)
	if status != OK:
		push_warning("설정 저장 실패: %s (%d)" % [_path, status])


## 접속 주소를 만든다. 스킴 기본 포트는 적지 않는다.
##
## `wss://host:443/ws` 도 동작하지만 로그와 오류 메시지에 그대로 나오므로
## 사람이 읽는 자리에서 잡음이 된다.
static func url_for(
	target_host: String, target_port: int, target_secure: bool, path: String
) -> String:
	var scheme := "wss" if target_secure else "ws"
	var default_port := 443 if target_secure else 80

	if target_port == default_port:
		return "%s://%s%s" % [scheme, target_host, path]

	return "%s://%s:%d%s" % [scheme, target_host, target_port, path]


## 게임 채널 접속 주소
func game_url() -> String:
	return ClientConfig.url_for(host, port, secure, Protocol.PATH_GAME)

