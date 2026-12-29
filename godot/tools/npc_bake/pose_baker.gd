extends RefCounted

## NPC 자세 그림 굽기(posture-text): 외형 하나를 자세(`NpcPoses.POSES`)로 세워 방 대각선 4줄 x 자세 장을 한 장에 굽는다.
## `npc_bake.gd` 가 쓴다. 줄마다 뷰포트 하나를 만들어 한 번 그리고 곧바로 읽는다(창이 있어야 그린다).
##
## 몸 점(`anchor`)을 칸 발 자리로 옮겨 굽는다: 앉기는 엉덩이, 눕기는 머리와 발 가운데. 그래서 가구 자리
## (`NpcPoses.SEATS`)는 엉덩이·몸 가운데가 놓일 화면 자리만 적으면 된다.
## 손에 든 것은 `NpcLooks.POSE_PROPS` 다(무기 3D 자산이 없어 이 도구가 상자·원기둥으로 짓는다).

const STEEL := Color("9aa0a6")
const DARK := Color("3b3430")
const WOOD := Color("6b4a2f")
const STONE := Color("7c7a76")
const CLOTH := Color("c9c2b0")
const SACK := Color("8a7354")


## 외형 spec(`Look3DParts.resolve`)을 자세로 구운 그림. props: 손에 든 것(`PROPS`)
func bake(root: Node, spec: Dictionary, pose: String, props: Array) -> Image:
	var info := NpcPoses.spec_of(pose)
	var times := Protocol.as_array(info.get("times"))
	var wide := NpcPoses.wide_of(pose)
	var cell := NpcPoses.cell_of(pose)
	var size := NpcPoses.sheet_size(pose)
	var sheet := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for row: int in Look3DStudio.DIAGONALS.size():
		var viewport := Look3DStudio.make_viewport(1, times.size() * wide)
		viewport.size = Vector2i(cell.x * times.size(), cell.y)
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		root.add_child(viewport)
		for i: int in times.size():
			var character := Look3DCharacter.build(spec)
			if character == null:
				viewport.queue_free()
				return null
			viewport.add_child(character)
			character.pose(Protocol.as_string(info.get("anim")), Protocol.as_float(times[i]))
			_bend(character, Protocol.as_dict(info.get("bend")))
			for bone: Variant in Protocol.as_array(info.get("straight")):
				# 바인드 자세(곧은 다리)로 되돌린다
				var index := character.skeleton.find_bone(Protocol.as_string(bone))
				if index >= 0:
					character.skeleton.set_bone_pose_rotation(index,
						character.skeleton.get_bone_rest(index).basis.get_rotation_quaternion())
			character.rotation = Vector3(deg_to_rad(Protocol.as_float(info.get("tilt"))),
				Look3DStudio.yaw_of(NpcPoses.ANGLES[row]), 0.0)
			var foot := Look3DStudio.cell_position(viewport, 0, i * wide).lerp(
				Look3DStudio.cell_position(viewport, 0, i * wide + wide - 1), 0.5)
			# 화면 px(굽기 칸의 절반 크기) 만큼 발 자리를 화면 위로 올린다
			character.position = foot + _screen_up() * Protocol.as_float(info.get("raise")) * 2.0 * _metres_per_px()
			character.skeleton.force_update_all_bone_transforms()
			var anchor := _anchor(character, Protocol.as_string(info.get("anchor")))
			character.position -= Vector3(anchor.x - character.global_position.x, 0.0, anchor.z - character.global_position.z)
			if info.has("floor_y"):
				# 바닥에 닿는 자세(눕기·땅바닥 앉기): 가장 낮은 뼈가 바닥(이 인물의 원점 높이)에서 floor_y(m) 위에 오게 한다
				var ground := character.position.y
				character.skeleton.force_update_all_bone_transforms()
				character.position.y += Protocol.as_float(info.get("floor_y")) - (_floor_height(character, info) - ground)
			character.skeleton.force_update_all_bone_transforms()
			for prop: Variant in props:
				_add_prop(viewport, character, Protocol.as_string(prop))
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(0, row * cell.y))
		viewport.queue_free()
	return sheet


## 뼈 이름 → 동작 자세 위에 더 돌릴 각도(뼈 자기 축 기준 오일러, 도)
static func _bend(character: Look3DCharacter, bend: Dictionary) -> void:
	for bone: Variant in bend:
		var index := character.skeleton.find_bone(Protocol.as_string(bone))
		var degrees: Variant = bend[bone]
		if index < 0 or not (degrees is Vector3):
			continue
		var euler: Vector3 = degrees
		var extra := Quaternion.from_euler(euler * (PI / 180.0))
		character.skeleton.set_bone_pose_rotation(index, character.skeleton.get_bone_pose_rotation(index) * extra)


## 뼈의 세계 자리
static func bone_at(character: Look3DCharacter, bone: String) -> Vector3:
	var index := character.skeleton.find_bone(bone)
	if index < 0:
		return character.global_position
	return character.skeleton.global_transform * character.skeleton.get_bone_global_pose(index).origin


## 바닥에 맞출 높이: `floor_bone` 이 있으면 그 뼈, 없으면 가장 낮은 뼈
static func _floor_height(character: Look3DCharacter, info: Dictionary) -> float:
	var bone := Protocol.as_string(info.get("floor_bone"))
	return bone_at(character, bone).y if not bone.is_empty() else _lowest_bone(character)


## 뼈 가운데 가장 낮은 세계 높이
static func _lowest_bone(character: Look3DCharacter) -> float:
	var lowest := INF
	for index: int in character.skeleton.get_bone_count():
		var at := character.skeleton.global_transform * character.skeleton.get_bone_global_pose(index).origin
		lowest = minf(lowest, at.y)
	return lowest


## 굽기 무대의 화면 위쪽(카메라 평면)과 굽기 px 당 미터(`Look3DStudio` 와 같은 계산)
static func _screen_up() -> Vector3:
	var b := Look3DStudio.back()
	var right := Vector3.UP.cross(b).normalized()
	return b.cross(right).normalized()


static func _metres_per_px() -> float:
	return Look3DStudio.HEIGHT_M * cos(deg_to_rad(Look3DStudio.ELEVATION)) / Look3DStudio.HEIGHT_PX


static func _anchor(character: Look3DCharacter, kind: String) -> Vector3:
	match kind:
		"pelvis":
			return bone_at(character, "pelvis")
		"body":
			var feet := (bone_at(character, "foot_l") + bone_at(character, "foot_r")) * 0.5
			return (feet + bone_at(character, "Head")) * 0.5
	return character.global_position


func _add_prop(viewport: SubViewport, character: Look3DCharacter, kind: String) -> void:
	match kind:
		"sword_planted":
			# 칼끝을 바닥에 세우고 오른손을 칼자루 끝에 얹는다
			var hand := bone_at(character, "hand_r")
			var floor_at := Vector3(hand.x, character.global_position.y + 0.02, hand.z)
			_sword(viewport, hand + Vector3(0, 0.04, 0), floor_at)
		"sword_knees":
			# 칼집 든 칼을 두 무릎 위에 가로로 걸친다(칼자루는 오른쪽)
			var knee_l := bone_at(character, "calf_l")
			var knee_r := bone_at(character, "calf_r")
			var across := (knee_r - knee_l).normalized()
			var mid := (knee_l + knee_r) * 0.5 + Vector3(0, 0.09, 0)
			_sword(viewport, mid + across * 0.45, mid - across * 0.5)
		"axe_hone":
			# 오른손에 도끼 자루, 날은 무릎 앞, 왼손에 숫돌
			var right := bone_at(character, "hand_r")
			var left := bone_at(character, "hand_l")
			var head := (right + left) * 0.5 + (left - right).normalized() * 0.12
			_rod(viewport, right + (right - head).normalized() * 0.18, head, 0.018, WOOD)
			_box(viewport, head, Vector3(0.07, 0.2, 0.17), STEEL, right.direction_to(head))
			_box(viewport, left, Vector3(0.06, 0.05, 0.13), STONE, Vector3.UP)
		"sword_hone":
			# 오른손에 칼자루, 칼날은 왼손의 숫돌 위를 지나 앞으로
			var right := bone_at(character, "hand_r")
			var left := bone_at(character, "hand_l")
			_sword(viewport, right, right + right.direction_to(left) * 0.95)
			_box(viewport, left + Vector3(0, -0.04, 0), Vector3(0.06, 0.05, 0.13), STONE, Vector3.UP)
		"laundry":
			# 두 손 아래 바닥에 넓적한 돌, 그 위에 젖은 천
			var hands := (bone_at(character, "hand_r") + bone_at(character, "hand_l")) * 0.5
			var ground := character.global_position.y
			var at := Vector3(hands.x, ground + 0.06, hands.z)
			_box(viewport, at, Vector3(0.42, 0.12, 0.34), STONE, Vector3.UP)
			_box(viewport, at + Vector3(0, 0.07, 0), Vector3(0.34, 0.02, 0.28), CLOTH, Vector3.UP)
		"bundle":
			# 품에 안은 보따리(두 손 사이)
			var hands := (bone_at(character, "hand_r") + bone_at(character, "hand_l")) * 0.5
			_box(viewport, hands + Vector3(0, 0.03, 0), Vector3(0.28, 0.2, 0.24), SACK, Vector3.UP)


## 칼자루 끝(hilt)에서 칼끝(tip)까지
func _sword(viewport: SubViewport, hilt: Vector3, tip: Vector3) -> void:
	var along := hilt.direction_to(tip)
	var grip_end := hilt + along * 0.16
	_rod(viewport, hilt, grip_end, 0.016, DARK)
	_box(viewport, grip_end, Vector3(0.2, 0.025, 0.035), STEEL, along)
	_box(viewport, grip_end.lerp(tip, 0.5), Vector3(0.045, grip_end.distance_to(tip), 0.012), STEEL, along)


func _rod(viewport: SubViewport, from: Vector3, to: Vector3, radius: float, colour: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = from.distance_to(to)
	mesh.radial_segments = 8
	_place(viewport, mesh, (from + to) * 0.5, from.direction_to(to), colour)


## size.y 가 axis 방향 길이다
func _box(viewport: SubViewport, centre: Vector3, size: Vector3, colour: Color, axis: Vector3,
		side_hint: Vector3 = Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_place(viewport, mesh, centre, axis, colour, side_hint)


## axis 가 메시의 y 축, side_hint 를 주면 그쪽이 x 축이다
func _place(viewport: SubViewport, mesh: Mesh, centre: Vector3, axis: Vector3, colour: Color,
		side_hint: Vector3 = Vector3.ZERO) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.6
	material.metallic = 0.3 if colour == STEEL else 0.0
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	viewport.add_child(node)
	var up := axis.normalized() if axis.length() > 0.001 else Vector3.UP
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	if side_hint.length() > 0.001:
		side = (side_hint - up * side_hint.dot(up)).normalized()
	node.global_transform = Transform3D(Basis(side, up, side.cross(up)).orthonormalized(), centre)


## 판자 가림막 사물 그림(폐허 초소, 192x384, 배율 1). 세로 판자 일곱 장을 가로대 둘로 엮어 칸 한쪽 가장자리에
## 세운다. facing: 앞면이 보는 칸 방향(`s` 면 칸 북쪽 가장자리에 서서 남쪽을 본다, `e` 면 서쪽 가장자리)
func bake_planks(root: Node, facing: String) -> Image:
	var viewport := Look3DStudio.make_viewport(2, 1)
	viewport.size = Vector2i(192, 384)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(viewport)
	# 칸 가운데가 그림 (96, 336) 에 오게 한다(`KenneyArt.draw_rect`)
	var b := Look3DStudio.back()
	var right := Vector3.UP.cross(b).normalized()
	var up := b.cross(right).normalized()
	var per_px := _metres_per_px()
	var centre := right * (96.0 - 96.0) * per_px - up * (336.0 - 192.0) * per_px
	var angles := {"s": [26.565, 153.435], "e": [333.435, 26.565]}
	var pair: Array = angles.get(facing, angles["s"])
	var along := _ground_dir(float(pair[0]))
	var front := _ground_dir(float(pair[1]))
	var base := centre - front * 0.62
	var heights := [1.42, 1.55, 1.48, 1.6, 1.38, 1.52, 1.45]
	for i: int in heights.size():
		var h: float = heights[i]
		var at := base + along * ((i - 3) * 0.19) + Vector3.UP * (h * 0.5)
		var shade := WOOD.lerp(Color("8a6a48"), float(i % 3) / 3.0)
		_box(viewport, at, Vector3(0.17, h, 0.035), shade, Vector3.UP, along)
	for y: float in [0.35, 1.1]:
		var bar := base + front * 0.03 + Vector3.UP * y
		_box(viewport, bar, Vector3(0.05, 1.42, 0.04), DARK, along, Vector3.UP)
	for side: float in [-0.7, 0.7]:
		_rod(viewport, base + along * side - front * 0.03, base + along * side - front * 0.03 + Vector3.UP * 1.7, 0.035, DARK)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	viewport.queue_free()
	return image


## 화면 각도(도)가 가리키는 땅 위 방향(단위 벡터). 칸 동쪽은 26.565, 남쪽 153.435(`NpcPoses.ANGLES`)
static func _ground_dir(screen_degrees: float) -> Vector3:
	var yaw := Look3DStudio.yaw_of(screen_degrees)
	return Vector3(sin(yaw), 0.0, cos(yaw))
