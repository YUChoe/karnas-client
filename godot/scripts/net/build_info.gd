class_name BuildInfo
extends RefCounted

## 빌드가 기록한 자기 버전과 채널.
##
## `scripts/godot-build.sh` 가 내보내기 직전에 `res://build_info.cfg` 를 쓰고
## 내보낸 뒤 지운다. 그래서 파일은 산출물 안에만 있고 작업 트리에는 남지 않는다.
## `project.godot` 의 버전을 빌드마다 고치면 작업 트리가 더러워지기 때문이다.
##
## 파일이 없으면(편집기 실행, 스크립트를 거치지 않은 내보내기) 프로젝트 설정의
## `application/config/version` 과 채널 `dev` 로 본다.

const PATH := "res://build_info.cfg"
const SECTION := "build"

const CHANNEL_WEB := "web"
const CHANNEL_WINDOWS_STABLE := "windows-stable"
const CHANNEL_WINDOWS_DEV := "windows-dev"
## 빌드 정보가 없을 때의 채널. 서버가 아는 채널 이름이 아니다
const CHANNEL_DEV := "dev"

var client_version := "0"
var channel := CHANNEL_DEV
var commit := ""
## 파일에서 읽었는가. 거짓이면 기본값이다
var from_file := false


static func load_current() -> BuildInfo:
	return BuildInfo.load_from(PATH)


static func load_from(path: String) -> BuildInfo:
	var info := BuildInfo.new()
	info.client_version = Protocol.as_string(
		ProjectSettings.get_setting("application/config/version"), "0")

	var file := ConfigFile.new()
	if not FileAccess.file_exists(path) or file.load(path) != OK:
		return info

	info.client_version = Protocol.as_string(
		file.get_value(SECTION, "client_version", info.client_version),
		info.client_version)
	info.channel = Protocol.as_string(
		file.get_value(SECTION, "channel", CHANNEL_DEV), CHANNEL_DEV)
	info.commit = Protocol.as_string(file.get_value(SECTION, "commit", ""))
	info.from_file = true
	return info


## 화면 구석에 작게 보이는 표시(배포 tasks 5.4, UI/UX 2.5).
## 예: `v2 · web`, `v2-dev.202612111530.abc1234 · windows-dev`
func short_label() -> String:
	return "v%s · %s" % [client_version, channel]


## 로그 한 줄. 배포 확인 때 이 줄로 채널을 본다
func describe() -> String:
	var source := "build_info.cfg" if from_file else "기본값"
	return "클라이언트 버전: %s (채널 %s, %s)" % [client_version, channel, source]
