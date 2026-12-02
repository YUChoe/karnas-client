extends TestCase

## 빌드 정보 파일 읽기 검증.
##
## 빌드 스크립트가 쓰는 파일 형식과 클라이언트가 읽는 키가 갈라지면 배포한
## 빌드가 자기 채널을 `dev` 로 알게 된다.

const TEST_PATH := "user://test_build_info.cfg"


func test_파일이_없으면_프로젝트_버전과_dev_다() -> void:
	var info := BuildInfo.load_from("user://없는_파일.cfg")
	assert_false(info.from_file)
	assert_eq(info.channel, BuildInfo.CHANNEL_DEV)
	assert_eq(info.client_version,
		ProjectSettings.get_setting("application/config/version"))


func test_파일의_버전과_채널을_읽는다() -> void:
	var file := ConfigFile.new()
	file.set_value("build", "client_version", "0.1.0-dev.202612021530.abc1234")
	file.set_value("build", "channel", "windows-dev")
	file.set_value("build", "commit", "abc1234")
	assert_eq(file.save(TEST_PATH), OK)

	var info := BuildInfo.load_from(TEST_PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))

	assert_true(info.from_file)
	assert_eq(info.client_version, "0.1.0-dev.202612021530.abc1234")
	assert_eq(info.channel, BuildInfo.CHANNEL_WINDOWS_DEV)
	assert_eq(info.commit, "abc1234")


## 빌드 스크립트가 쓰는 경로와 같아야 한다(`scripts/lib/build-version.sh`)
func test_경로는_프로젝트_루트다() -> void:
	assert_eq(BuildInfo.PATH, "res://build_info.cfg")
