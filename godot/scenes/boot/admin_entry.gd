class_name AdminEntry
extends RefCounted

## 어드민 패널 진입점.
##
## 패널은 편집기 실행과 관리자용 빌드(프리셋 `Windows Desktop Admin`)에만 있다.
## 배포 프리셋(상용, 개발, 웹)은 `scenes/admin/` 과 `scripts/admin/` 을 내보내지
## 않는다. 그 파일을 preload 하거나 클래스 이름으로 참조하면 배포 빌드가 파싱부터
## 실패하므로 경로로 불러오고 메서드와 신호는 이름으로 쓴다.
##
## 권한은 서버가 확인한다. 이것은 공개 빌드에 관리 화면을 싣지 않으려는 것이다.

## 관리자용 빌드가 자신을 밝히는 기능 태그. 내보내기 프리셋의 `custom_features` 다
const FEATURE := "admin"
const SCENE_PATH := "res://scenes/admin/admin.tscn"


## 이 빌드가 어드민 패널을 싣는가
static func included() -> bool:
	return OS.has_feature("editor") or OS.has_feature(FEATURE)


## 패널을 만들어 `parent` 에 넣는다. 이 빌드에 패널이 없으면 null 이다.
static func build(
	parent: Node, translator: TranslatorService, config: ClientConfig,
	on_closed: Callable, on_notice: Callable
) -> Control:
	if not AdminEntry.included():
		return null

	var scene := load(SCENE_PATH) as PackedScene
	if scene == null:
		push_error("어드민 패널을 불러오지 못했습니다: %s" % SCENE_PATH)
		return null

	var admin := scene.instantiate() as Control
	parent.add_child(admin)
	admin.call("bind", translator, config)
	admin.connect("closed", on_closed)
	admin.connect("notice_requested", on_notice)
	return admin
