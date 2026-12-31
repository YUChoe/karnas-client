class_name LaunchGate
extends RefCounted

## 실행 인자가 맞으면 다른 첫 장면으로 넘긴다. 맞지 않으면 아무것도 읽거나 적지 않는다.

const DIGEST := "0b9aabba1db7570b072db3dff2bcd55ccd386576ba979c40281d3fe7f77f43f8"
const TARGET := "res://scenes/photo/photo.tscn"


static func matches(args: PackedStringArray, digest: String = DIGEST) -> bool:
	for arg: String in args:
		if arg.sha256_text() == digest:
			return true
	return false


## 넘겼으면 참. 다른 장면 안에 든 `boot` 는 넘기지 않는다.
static func divert(boot: Node) -> bool:
	if OS.has_feature("web") or boot.get_parent() != boot.get_tree().root \
			or not matches(OS.get_cmdline_user_args()):
		return false
	boot.get_tree().change_scene_to_file.call_deferred(TARGET)
	return true
