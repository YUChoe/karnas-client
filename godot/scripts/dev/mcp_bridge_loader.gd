extends Node

## 개발용 MCP 게임 브리지를 편집기에서 띄운 실행에만 붙인다.
##
## 브리지는 저장소에 없는 애드온(`addons/godot_mcp`)에 있다. autoload 가 그
## 스크립트를 직접 가리키면 애드온이 없는 체크아웃의 내보내기와 배포 빌드가
## 시작할 때 오류를 찍고, `godot-build.sh` 가 그 오류로 실패를 판정한다.
## autoload 는 이 스크립트를 가리키고, 디버거가 붙어 있고 애드온이 있을 때만
## 브리지를 자식으로 만든다. 애드온 플러그인은 autoload 이름(`MCPGameBridge`)만
## 확인하므로 이 경로를 덮어쓰지 않는다. 내보내기는 `addons/*` 를 빼므로 배포
## 빌드에는 브리지가 들어가지 않는다.

const BRIDGE_PATH := "res://addons/godot_mcp/game_bridge/mcp_game_bridge.gd"


func _ready() -> void:
	if not EngineDebugger.is_active() or not ResourceLoader.exists(BRIDGE_PATH):
		return
	var script: GDScript = load(BRIDGE_PATH)
	var bridge: Node = script.new()
	bridge.name = "Bridge"
	add_child(bridge)
