class_name NpcLooks
extends RefCounted

## NPC 외형 데이터(`resources/looks/npc_looks.json`, item 174)를 읽는다. 굽기 도구와 시험이 쓴다.
##
## 데이터는 역할 묶음(`roles`: 13키 외형 + 착용 장비 외형)과 그림 열쇠별 NPC(`sprites`: 역할 하나와
## 덮어쓸 키)다. NPC 의 모습 = 역할의 look 위에 NPC 의 look 을 덮은 것이다. 장비 외형은 NPC 에 `gear` 가
## 있으면 그것이, 없으면 역할의 것이 쓰인다. 실행 중에는 쓰지 않는다. 그림은 도구가 미리 굽는다.

const DATA_PATH := "res://resources/looks/npc_looks.json"
## 구운 그림이 놓이는 곳. 그림 열쇠가 그대로 경로가 된다(`npc/sentry_rolf` → `.../npc/sentry_rolf.png`)
const SHEET_DIR := "res://assets/npc_sheets/"
## 도구가 쓰는 열쇠 → 그림 경로 표(`EntitySprites.PATHS`)
const PATHS_FILE := "res://scripts/room/npc_sheet_paths.gd"
const GEAR_SLOTS: Array[String] = ["head", "chest", "left_arm", "right_arm", "legs", "feet"]
const MATERIALS: Array[String] = [LookLayers.METAL, LookLayers.LEATHER, LookLayers.CLOTH]
## 자세 그림에 굽기 도구가 짓는 손에 든 것(`tools/npc_bake/pose_baker.gd`)
const POSE_PROPS: Array[String] = ["sword_planted", "sword_knees", "axe_hone", "sword_hone", "laundry", "bundle"]

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Protocol.as_dict(JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH)))
	return _data


## 시험용: 다른 데이터를 쓴다. 빈 값이면 파일을 다시 읽는다
static func use_data(value: Dictionary) -> void:
	_data = value


## 그림 열쇠들. 이름순이다
static func keys() -> Array[String]:
	var out: Array[String] = []
	for key: Variant in Protocol.as_dict(data().get("sprites")):
		out.append(Protocol.as_string(key))
	out.sort()
	return out


static func role_of(key: String) -> String:
	return Protocol.as_string(Protocol.as_dict(_entry(key)).get("role"))


## 열쇠의 구운 그림 경로
static func path_of(key: String) -> String:
	return SHEET_DIR + key + ".png"


## 13키를 모두 채운 외형(역할 위에 NPC 의 값을 덮은 것)
static func look_of(key: String) -> Dictionary:
	var merged: Dictionary = Protocol.as_dict(_role(key).get("look")).duplicate()
	merged.merge(Protocol.as_dict(_entry(key).get("look")), true)
	return Looks.normalize(merged)


## 착용 장비 외형(칸 → 재질)
static func gear_of(key: String) -> Dictionary:
	var entry := _entry(key)
	if entry.has("gear"):
		return Protocol.as_dict(entry.get("gear"))
	return Protocol.as_dict(_role(key).get("gear"))


## 구울 자세(`NpcPoses.POSES`) → {props: 손에 든 것}. 서버가 이 열쇠에 보낼 수 있는 자세만 적는다
static func poses_of(key: String) -> Dictionary:
	return Protocol.as_dict(_entry(key).get("poses"))


## 자세 그림 경로
static func pose_path_of(key: String, pose: String) -> String:
	return SHEET_DIR + key + "@" + pose + ".png"


## 얼굴 초상 경로(`Faces`)
static func face_path_of(key: String) -> String:
	return SHEET_DIR + key + "@face.webp"


## 굽기에 쓰는 그릴 모습(`LookLayers.figure`)
static func figure_of(key: String) -> Dictionary:
	return LookLayers.figure(look_of(key), gear_of(key))


## 데이터의 잘못. 비면 맞다. 모르는 id 는 그림에서 기본값으로 바뀌어 눈에 띄지 않으므로 여기서 잡는다
static func errors() -> Array[String]:
	var out: Array[String] = []
	var roles := Protocol.as_dict(data().get("roles"))
	for role: Variant in roles:
		var entry := Protocol.as_dict(roles[role])
		_check_look("역할 %s" % role, Protocol.as_dict(entry.get("look")), true, out)
		_check_gear("역할 %s" % role, Protocol.as_dict(entry.get("gear")), out)
	var sprites := Protocol.as_dict(data().get("sprites"))
	for key: Variant in sprites:
		var name := Protocol.as_string(key)
		var entry := Protocol.as_dict(sprites[key])
		if not EntitySprites.is_valid_key(name):
			out.append("그림 열쇠 형식: %s" % name)
		if not roles.has(Protocol.as_string(entry.get("role"))):
			out.append("%s: 없는 역할 %s" % [name, Protocol.as_string(entry.get("role"))])
		_check_look(name, Protocol.as_dict(entry.get("look")), false, out)
		_check_gear(name, Protocol.as_dict(entry.get("gear")), out)
		var poses := Protocol.as_dict(entry.get("poses"))
		for pose: Variant in poses:
			if not NpcPoses.is_known(Protocol.as_string(pose)):
				out.append("%s: 모르는 자세 %s" % [name, Protocol.as_string(pose)])
			for prop: Variant in Protocol.as_array(Protocol.as_dict(poses[pose]).get("props")):
				if not POSE_PROPS.has(Protocol.as_string(prop)):
					out.append("%s: 모르는 손에 든 것 %s" % [name, Protocol.as_string(prop)])
	return out


static func _check_look(where: String, look: Dictionary, complete: bool, out: Array[String]) -> void:
	for key: Variant in look:
		var name := Protocol.as_string(key)
		if not Looks.KEYS.has(name):
			out.append("%s: 모르는 외형 키 %s" % [where, name])
		elif not Looks.values(name).has(Protocol.as_string(look[key])):
			out.append("%s: %s 에 없는 값 %s" % [where, name, Protocol.as_string(look[key])])
	if complete:
		for name: String in Looks.KEYS:
			if not look.has(name):
				out.append("%s: 외형 키 %s 가 없다" % [where, name])


static func _check_gear(where: String, gear: Dictionary, out: Array[String]) -> void:
	for slot: Variant in gear:
		if not GEAR_SLOTS.has(Protocol.as_string(slot)):
			out.append("%s: 모르는 장비 칸 %s" % [where, Protocol.as_string(slot)])
		elif not MATERIALS.has(Protocol.as_string(gear[slot])):
			out.append("%s: 모르는 재질 %s" % [where, Protocol.as_string(gear[slot])])


static func _entry(key: String) -> Dictionary:
	return Protocol.as_dict(Protocol.as_dict(data().get("sprites")).get(key))


static func _role(key: String) -> Dictionary:
	return Protocol.as_dict(Protocol.as_dict(data().get("roles")).get(role_of(key)))
