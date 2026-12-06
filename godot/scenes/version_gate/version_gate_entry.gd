class_name VersionGateEntry
extends RefCounted

## 버전 거부 안내 화면 조립. 조립 지점(`boot.gd`)이 한 줄로 부른다.
##
## `CLIENT_VERSION_MISMATCH` 를 받으면 재연결을 멈추고(사용자가 끊은 것과 같게) 이 화면만 보인다.
## 연결이 끊기면 조립 지점이 로그인 화면으로 돌리므로 끊은 뒤에 화면을 바꾼다. 다른 `error`
## (`CLIENT_INFO_REQUIRED` 포함)는 디스패처의 경고 로그만 남기는 기존 처리 그대로다.

const SCENE := preload("res://scenes/version_gate/version_gate.tscn")
const REASON_MISMATCH := "CLIENT_VERSION_MISMATCH"


static func build(parent: Node, translator: TranslatorService, connection: Connection,
		dispatcher: Dispatcher, router: ScreenRouter) -> VersionGateScreen:
	var gate: VersionGateScreen = SCENE.instantiate()
	parent.add_child(gate)
	gate.visible = false
	gate.bind(translator)
	router.add(gate)
	dispatcher.protocol_error.connect(func(payload: Dictionary) -> void:
		if Protocol.as_string(payload.get("reason_code")) != REASON_MISMATCH:
			return
		connection.close("client version mismatch")
		gate.show_rejection(payload)
		router.show_only(gate))
	return gate
