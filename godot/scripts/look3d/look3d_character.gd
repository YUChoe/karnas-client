class_name Look3DCharacter
extends Node3D

## 외형 하나를 3D 인물로 짓는다(design 5.2). 자산 목록의 뼈대(`rig`) 하나에 부위 메시를 뼈 이름으로
## 묶고 색은 `look3d.gdshader` 로 입힌다. 원점이 발이고 +Z 가 앞이다.
##
## 실시간 미리보기는 `play`, 굽기는 `pose`(한 동작의 한 순간에 세워 둠)를 쓴다.

const SHADER := "res://scripts/look3d/look3d.gdshader"
const BLEND := 0.15
## 얼굴 초상에만 더하는 목·가슴 위쪽 살갗(몸 메시는 옷이 덮는 면이 없어 목 아래 끝이 톱니다)
const BUST := "bust"
## 화면 밖인지 가릴 때 쓰는 범위(어느 자세든 담는 크기). 정해 두지 않으면 엔진이 같은 메시를 쓰는 다른 인물의 자세로
## 잰 범위를 돌려줄 때가 있어(GLES3 `mesh_get_aabb` 는 뼈대의 판 번호만 견준다) 얼굴 카메라에서 몸이 빠진다
const BOUNDS := AABB(Vector3(-3.0, -3.0, -3.0), Vector3(6.0, 6.0, 6.0))
## 얼굴 초상에서 살갗에 파묻히는 머리·수염과 옷깃을 밖으로 미는 거리(m)
const FACE_GROW := {"hair": 0.006, "beard": 0.003, "torso": 0.01}

## 재질 열쇠 → ShaderMaterial(같은 재질을 함께 써 그리기 묶음을 줄인다), 텍스처 경로 → 평균 밝기
static var _materials: Dictionary = {}
static var _lum: Dictionary = {}

var player: AnimationPlayer = null
var skeleton: Skeleton3D = null
var _anim := ""
## 왼손에 든 광원(`Look3DTorch`). 없으면 빈 문자열
var held := ""


## spec: `Look3DParts.resolve` 결과. 비었거나 뼈대가 없으면 null.
## close_up: 얼굴 초상용. 가까이서 봐도 목둘레와 짧은 머리에 틈이 없게 그린다
static func build(spec: Dictionary, close_up: bool = false) -> Look3DCharacter:
	var rig_scene := Look3DAssets.rig()
	if spec.is_empty() or rig_scene == null:
		return null
	var character := Look3DCharacter.new()
	character.held = Protocol.as_string(spec.get("held"))
	var rig := rig_scene.instantiate() as Node3D
	rig.name = "Rig"
	# rig 안의 메시(뼈대를 만들려고 넣은 아주 작은 삼각형 등)는 그리지 않는다
	for node: Node in rig.find_children("*", "MeshInstance3D", true, false):
		node.get_parent().remove_child(node)
		node.free()
	character.add_child(rig)
	var skeletons := rig.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		character.free()
		return null
	character.skeleton = skeletons[0]
	var players := rig.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		character.player = players[0]
		Look3DAssets.prepare_animations(character.player)
	var body := Protocol.as_string(spec.get("body"))
	var hide: Array[String] = []
	for region: Variant in Protocol.as_array(spec.get("covers")):
		hide.append_array(Look3DAssets.region_bones(Protocol.as_string(region)))
	var parts := Protocol.as_array(spec.get("parts")).duplicate()
	if close_up:
		parts.append({"key": BUST, "value": BUST})
	for value: Variant in parts:
		var part := Protocol.as_dict(value)
		var is_body := Protocol.as_string(part.get("key")) == "body"
		var grow: float = FACE_GROW.get(part.get("key"), 0.0) if close_up else 0.0
		for file: String in Look3DAssets.files_of(Protocol.as_string(part.get("value")), body):
			for piece: Dictionary in Look3DAssets.pieces(file):
				var mi := MeshInstance3D.new()
				mi.mesh = piece["mesh"]
				mi.skin = piece["skin"]
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.custom_aabb = BOUNDS
				character.skeleton.add_child(mi)
				mi.skeleton = NodePath("..")
				var names: Array[String] = []
				names.assign(piece["materials"])
				var masks := _hide_masks(hide, mi.skin, character.skeleton) if is_body else [0, 0, 0]
				for i: int in names.size():
					mi.set_surface_override_material(i, material_for(names[i], spec, part, masks, grow))
	character.idle()
	return character


## 역할(idle, walk, rest, attack, hit, death)의 동작을 튼다
func play(role: String) -> void:
	if player == null:
		return
	var anim := Look3DAssets.anim_name(role)
	if anim != _anim and player.has_animation(anim):
		_anim = anim
		player.play(anim, BLEND)


func idle() -> void:
	play("idle")


## 한 동작의 t(0~1) 순간으로 세워 둔다(굽기)
func pose(role: String, t: float) -> void:
	if player == null:
		return
	var anim := Look3DAssets.anim_name(role)
	if not player.has_animation(anim):
		return
	_anim = anim
	player.play(anim, 0.0)
	player.seek(player.get_animation(anim).length * clampf(t, 0.0, 1.0), true)
	player.pause()
	if held == Look3DTorch.KIND and role != "death":
		Look3DTorch.hold(skeleton)


## 표면 재질(asset-format 3장). 색 자리: skin, hair, slot(부위 색), torso, legs, feet(그 색 자리),
## none(텍스처 그대로), #rrggbb(고정). 마스크 채널은 `mask_colours` 로 바꿀 수 있고 기본은 R 피부, G 머리,
## B 부위 색, A `accent`(없으면 텍스처 그대로)다
static func material_for(name: String, spec: Dictionary, part: Dictionary, masks: Array, grow: float = 0.0) -> ShaderMaterial:
	var info := Look3DAssets.material(name)
	var tex_path := Protocol.as_string(info.get("tex"))
	var mask_path := Protocol.as_string(info.get("mask"))
	var base := colour_of(Protocol.as_string(info.get("colour"), "none"), spec, part)
	var channels: Array[Color] = []
	if not mask_path.is_empty():
		var custom := Protocol.as_dict(info.get("mask_colours"))
		var defaults := {"r": "skin", "g": "hair", "b": "slot", "a": Protocol.as_string(info.get("accent"), "none")}
		for channel: String in ["r", "g", "b", "a"]:
			channels.append(colour_of(Protocol.as_string(custom.get(channel, defaults[channel])), spec, part))
	var key := "%s|%s|%s|%s|%s|%s" % [tex_path, mask_path, base, channels, masks, grow]
	if _materials.has(key):
		return _materials[key]
	if _materials.size() > 512:
		_materials.clear()
	var material := ShaderMaterial.new()
	material.shader = Look3DAssets.load_resource(SHADER) as Shader
	var texture := Look3DAssets.load_resource(Look3DAssets.ROOT + tex_path) as Texture2D
	material.set_shader_parameter("albedo_tex", texture)
	material.set_shader_parameter("base_colour", base)
	material.set_shader_parameter("lum_mid", Protocol.as_float(info.get("mid"), _lum_of(tex_path, texture)))
	if not channels.is_empty():
		material.set_shader_parameter("use_mask", true)
		material.set_shader_parameter("mask_tex", Look3DAssets.load_resource(Look3DAssets.ROOT + mask_path))
		for i: int in 4:
			material.set_shader_parameter("mask_" + "rgba"[i], channels[i])
	material.set_shader_parameter("hide0", masks[0])
	material.set_shader_parameter("hide1", masks[1])
	material.set_shader_parameter("hide2", masks[2])
	material.set_shader_parameter("grow", grow)
	_materials[key] = material
	return material


## 색 자리 → 칠할 색. 알파는 다시 칠하는 정도다(0 이면 텍스처 그대로)
static func colour_of(source: String, spec: Dictionary, part: Dictionary) -> Color:
	var palette := Protocol.as_dict(spec.get("palette"))
	var colour: Variant = null
	match source:
		"slot":
			colour = part.get("colour")
		"skin", "hair", "torso", "legs", "feet":
			colour = palette.get(source)
		_:
			if source.begins_with("#") and Color.html_is_valid(source):
				colour = Color.html(source)
	if colour is Color:
		var out: Color = colour
		out.a = 1.0
		return out
	return Color(1, 1, 1, 0)


## 감출 뼈 이름 → Skin 묶음 번호의 비트(32개씩 셋)
static func _hide_masks(hide: Array[String], skin: Skin, skeleton: Skeleton3D) -> Array:
	var masks := [0, 0, 0]
	if hide.is_empty() or skin == null:
		return masks
	for i: int in mini(skin.get_bind_count(), 96):
		var bone := String(skin.get_bind_name(i))
		if bone.is_empty():
			bone = skeleton.get_bone_name(skin.get_bind_bone(i))
		if hide.has(bone):
			masks[i / 32] = int(masks[i / 32]) | (1 << (i % 32))
	return masks


## 텍스처 평균 밝기(32x32 로 줄여 잰다)
static func _lum_of(path: String, texture: Texture2D) -> float:
	if _lum.has(path):
		return _lum[path]
	var value := 0.5
	var image := texture.get_image() if texture != null else null
	if image != null:
		if image.is_compressed():
			image.decompress()
		image.resize(32, 32)
		var total := 0.0
		for y: int in 32:
			for x: int in 32:
				var c := image.get_pixel(x, y)
				total += c.r * 0.299 + c.g * 0.587 + c.b * 0.114
		value = maxf(0.05, total / 1024.0)
	_lum[path] = value
	return value
