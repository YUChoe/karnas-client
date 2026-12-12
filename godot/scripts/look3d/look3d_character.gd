class_name Look3DCharacter
extends Node3D

## 외형 하나를 3D 인물로 짓는다(design 5.2). 자산 목록의 뼈대(`rig`) 하나에 부위 메시를 뼈 이름으로
## 묶고 색은 `look3d.gdshader` 로 입힌다. 원점이 발이고 +Z 가 앞이다.
##
## 실시간 미리보기는 `play`, 굽기는 `pose`(한 동작의 한 순간에 세워 둠)를 쓴다.

const SHADER := "res://scripts/look3d/look3d.gdshader"
const BLEND := 0.15

## 재질 열쇠 → ShaderMaterial(같은 재질을 함께 써 그리기 묶음을 줄인다), 텍스처 경로 → 평균 밝기
static var _materials: Dictionary = {}
static var _lum: Dictionary = {}

var player: AnimationPlayer = null
var skeleton: Skeleton3D = null
var _anim := ""


## spec: `Look3DParts.resolve` 결과. 비었거나 뼈대가 없으면 null
static func build(spec: Dictionary) -> Look3DCharacter:
	var rig_scene := Look3DAssets.rig()
	if spec.is_empty() or rig_scene == null:
		return null
	var character := Look3DCharacter.new()
	var rig := rig_scene.instantiate() as Node3D
	rig.name = "Rig"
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
	for value: Variant in Protocol.as_array(spec.get("parts")):
		var part := Protocol.as_dict(value)
		var is_body := Protocol.as_string(part.get("key")) == "body"
		for file: String in Look3DAssets.files_of(Protocol.as_string(part.get("value")), body):
			for piece: Dictionary in Look3DAssets.pieces(file):
				var mi := MeshInstance3D.new()
				mi.mesh = piece["mesh"]
				mi.skin = piece["skin"]
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				character.skeleton.add_child(mi)
				mi.skeleton = NodePath("..")
				var names: Array[String] = []
				names.assign(piece["materials"])
				var masks := _hide_masks(hide, mi.skin, character.skeleton) if is_body else [0, 0, 0]
				for i: int in names.size():
					mi.set_surface_override_material(i, material_for(names[i], spec, part, masks))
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


## 표면 재질. colour 자리: skin, hair, slot(부위 색), none(텍스처 그대로), #rrggbb(고정)
static func material_for(name: String, spec: Dictionary, part: Dictionary, masks: Array) -> ShaderMaterial:
	var info := Look3DAssets.material(name)
	var tex_path := Protocol.as_string(info.get("tex"))
	var mask_path := Protocol.as_string(info.get("mask"))
	var skin: Color = spec.get("skin", Color.WHITE)
	var hair: Color = spec.get("hair", Color.WHITE)
	var slot: Variant = part.get("colour")
	var slot_colour: Color = slot if slot is Color else Color.WHITE
	var source := Protocol.as_string(info.get("colour"), "none")
	var base := Color.WHITE
	var recolour := 1.0
	match source:
		"skin":
			base = skin
		"hair":
			base = hair
		"slot":
			base = slot_colour
			recolour = 1.0 if slot is Color else 0.0
		"none", "":
			recolour = 0.0
		_:
			base = Color.html(source) if Color.html_is_valid(source) else Color.WHITE
	var accent := Protocol.as_string(info.get("accent"))
	var key := "%s|%s|%s|%s|%s|%s|%s|%s" % [tex_path, mask_path, base.to_html(), recolour, skin.to_html(),
		hair.to_html(), slot_colour.to_html(), masks]
	if _materials.has(key):
		return _materials[key]
	var material := ShaderMaterial.new()
	material.shader = Look3DAssets.load_resource(SHADER) as Shader
	var texture := Look3DAssets.load_resource(Look3DAssets.ROOT + tex_path) as Texture2D
	material.set_shader_parameter("albedo_tex", texture)
	material.set_shader_parameter("base_colour", base)
	material.set_shader_parameter("recolour", recolour)
	material.set_shader_parameter("lum_mid", Protocol.as_float(info.get("mid"), _lum_of(tex_path, texture)))
	if not mask_path.is_empty():
		material.set_shader_parameter("use_mask", true)
		material.set_shader_parameter("mask_tex", Look3DAssets.load_resource(Look3DAssets.ROOT + mask_path))
		material.set_shader_parameter("skin_colour", skin)
		material.set_shader_parameter("hair_colour", hair)
		material.set_shader_parameter("slot_colour", slot_colour)
		if Color.html_is_valid(accent):
			material.set_shader_parameter("accent_colour", Color.html(accent))
			material.set_shader_parameter("accent_recolour", 1.0)
	material.set_shader_parameter("hide0", masks[0])
	material.set_shader_parameter("hide1", masks[1])
	material.set_shader_parameter("hide2", masks[2])
	_materials[key] = material
	return material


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
