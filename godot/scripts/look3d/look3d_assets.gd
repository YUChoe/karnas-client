class_name Look3DAssets
extends RefCounted

## 외형 2단계 3D 자산 목록(`assets/look3d/manifest.json`)을 읽는다(spec.client.char-appearance design 5.2).
##
## 형식은 작업 공간 `stage2-impl/asset-format.md` 다. 자산 폴더는 자산 worker 가 Blender 스크립트로
## 만들고 클라이언트는 읽기만 한다. 목록이 없거나 모르는 형식이면 3D 를 끄고 1단계 도형으로 그린다.
##
## - `parts`: 카탈로그 모양 값 id → 체형(`body_1`, `body_2`)별 메시 파일 목록과 `covers`(덮는 몸 구역)
## - `materials`: 표면 재질 이름 → 텍스처·색 자리
## - `rig`: 뼈대와 동작이 든 장면. `anims`: 역할(idle, walk, rest, attack, hit, death) → 동작 이름

const ROOT := "res://assets/look3d/"
const MANIFEST := ROOT + "manifest.json"
const FORMAT := 1
const BODIES: Array[String] = ["body_1", "body_2"]
## 필수 역할. 나머지 역할은 없으면 idle 로 대신한다
const REQUIRED_ANIMS: Array[String] = ["idle", "walk"]
const LOOPED_ANIMS: Array[String] = ["idle", "walk", "rest"]

static var _manifest: Dictionary = {}
static var _loaded := false
## 경로 → 리소스, 메시 파일 → [{mesh, skin, materials}]
static var _resources: Dictionary = {}
static var _pieces: Dictionary = {}


## 목록. 처음 부를 때 읽는다. 없거나 형식이 다르면 빈 표다
static func manifest() -> Dictionary:
	if not _loaded:
		_loaded = true
		_manifest = {}
		if FileAccess.file_exists(MANIFEST):
			var parsed := Protocol.as_dict(JSON.parse_string(FileAccess.get_file_as_string(MANIFEST)))
			if _valid(parsed):
				_manifest = parsed
			else:
				push_warning("3D 외형 자산 목록 형식이 맞지 않아 도형으로 그립니다: %s" % MANIFEST)
	return _manifest


## 시험용: 목록을 바꿔 넣는다. 형식이 맞지 않거나 빈 표면 자산이 없는 것으로 본다
static func use_manifest(value: Dictionary) -> void:
	_manifest = value if _valid(value) else {}
	_loaded = true
	_pieces.clear()


## 다음에 부를 때 목록을 파일에서 다시 읽는다
static func reload() -> void:
	_loaded = false
	_pieces.clear()


static func available() -> bool:
	return not manifest().is_empty()


## 자산 판 이름. 굽기 캐시 열쇠에 들어간다
static func rev() -> String:
	return Protocol.as_string(manifest().get("rev"))


## 그 값의 그 체형 모양이 있는가(빈 목록도 "있음")
static func has_shape(value: String, body: String) -> bool:
	return Protocol.as_dict(Protocol.as_dict(manifest().get("parts")).get(value)).has(body)


static func files_of(value: String, body: String) -> Array[String]:
	var out: Array[String] = []
	for file: Variant in Protocol.as_array(Protocol.as_dict(Protocol.as_dict(manifest().get("parts")).get(value)).get(body)):
		out.append(Protocol.as_string(file))
	return out


static func covers_of(value: String) -> Array[String]:
	var out: Array[String] = []
	for region: Variant in Protocol.as_array(Protocol.as_dict(Protocol.as_dict(manifest().get("parts")).get(value)).get("covers")):
		out.append(Protocol.as_string(region))
	return out


static func region_bones(region: String) -> Array[String]:
	var out: Array[String] = []
	for bone: Variant in Protocol.as_array(Protocol.as_dict(manifest().get("body_regions")).get(region)):
		out.append(Protocol.as_string(bone))
	return out


static func material(name: String) -> Dictionary:
	return Protocol.as_dict(Protocol.as_dict(manifest().get("materials")).get(name))


## 역할의 동작 이름. 없는 역할은 idle 이다
static func anim_name(role: String) -> String:
	var anims := Protocol.as_dict(manifest().get("anims"))
	return Protocol.as_string(anims.get(role, anims.get("idle")))


static func has_anim(role: String) -> bool:
	return Protocol.as_dict(manifest().get("anims")).has(role)


## 뼈대 장면(Skeleton3D 와 AnimationPlayer)
static func rig() -> PackedScene:
	return load_resource(ROOT + Protocol.as_string(manifest().get("rig"))) as PackedScene


## 메시 파일 하나의 조각들: [{mesh, skin, materials: [표면 재질 이름]}]. 장면을 한 번 펼쳐 읽고 둔다
static func pieces(file: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _pieces.has(file):
		out.assign(_pieces[file])
		return out
	var scene := load_resource(ROOT + file) as PackedScene
	if scene == null:
		push_warning("3D 외형 메시를 읽지 못했습니다: %s" % file)
		_pieces[file] = out
		return out
	var root := scene.instantiate()
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var names: Array[String] = []
		for i: int in mi.mesh.get_surface_count():
			var surface := mi.get_active_material(i)
			names.append(surface.resource_name if surface != null else "")
		out.append({"mesh": mi.mesh, "skin": mi.skin, "materials": names})
	root.free()
	_pieces[file] = out
	return out


static func load_resource(path: String) -> Resource:
	if not _resources.has(path):
		_resources[path] = load(path) if ResourceLoader.exists(path) else null
	return _resources[path]


## 동작 반복 여부는 클라이언트가 정한다(서기·걷기·쉬기 반복)
static func prepare_animations(player: AnimationPlayer) -> void:
	for role: String in LOOPED_ANIMS:
		if not has_anim(role):
			continue
		var name := anim_name(role)
		if player.has_animation(name):
			player.get_animation(name).loop_mode = Animation.LOOP_LINEAR


static func _valid(value: Dictionary) -> bool:
	if Protocol.as_int(value.get("format")) != FORMAT or Protocol.as_string(value.get("rig")).is_empty():
		return false
	var anims := Protocol.as_dict(value.get("anims"))
	for role: String in REQUIRED_ANIMS:
		if not anims.has(role):
			return false
	return not Protocol.as_dict(value.get("parts")).is_empty()
