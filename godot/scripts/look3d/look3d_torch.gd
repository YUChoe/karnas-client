class_name Look3DTorch
extends RefCounted

## 왼손에 든 횃불. 새 자산 없이 원기둥과 구로 만든다. 굽기가 동작의 한 순간으로 세운 뒤
## 왼팔을 앞으로 들어 올리고 횃불을 손에 붙인다. 뼈대 좌표는 +X 가 왼쪽, +Z 가 앞이다.

const KIND := "torch"
## 모양이나 팔 자세를 고치면 올린다. 굽기 열쇠에 들어가 옛 그림을 다시 굽는다
const SHAPE := 1
const UPPER := Vector3(0.38, -0.86, 0.34)
const LOWER := Vector3(0.42, 0.22, 0.88)
const AIM := Vector3(0.18, 1.0, 0.16)
const LENGTH := 0.50

static var _flame_material: ShaderMaterial = null


static func hold(skeleton: Skeleton3D) -> void:
	_point(skeleton, "upperarm_l", "lowerarm_l", UPPER)
	_point(skeleton, "lowerarm_l", "hand_l", LOWER)
	var node: Node3D = skeleton.get_node_or_null("Torch")
	if node == null:
		node = _build()
		node.name = "Torch"
		skeleton.add_child(node)
	var hand := skeleton.get_bone_global_pose(skeleton.find_bone("hand_l")).origin + LOWER.normalized() * 0.07
	var y := AIM.normalized()
	var x := y.cross(Vector3.BACK).normalized()
	node.transform = Transform3D(Basis(x, y, x.cross(y)), hand)


## 뼈가 자식 뼈 쪽을 dir 로 보게 돌린다(뼈대 좌표)
static func _point(skeleton: Skeleton3D, bone: String, child: String, dir: Vector3) -> void:
	var at := skeleton.find_bone(bone)
	var pose := skeleton.get_bone_global_pose(at)
	var now := (skeleton.get_bone_global_pose(skeleton.find_bone(child)).origin - pose.origin).normalized()
	pose.basis = Basis(Quaternion(now, dir.normalized())) * pose.basis
	skeleton.set_bone_global_pose(at, pose)


static func _build() -> Node3D:
	var root := Node3D.new()
	var stick := CylinderMesh.new()
	stick.top_radius = 0.034
	stick.bottom_radius = 0.024
	stick.height = LENGTH
	stick.radial_segments = 8
	_add(root, stick, Color("6b4526"), Vector3(0, LENGTH * 0.28, 0), false)
	var head := CylinderMesh.new()
	head.top_radius = 0.062
	head.bottom_radius = 0.045
	head.height = 0.13
	head.radial_segments = 8
	_add(root, head, Color("2e2119"), Vector3(0, LENGTH * 0.78, 0), false)
	for flame: Array in [[0.098, 0.25, 1.0], [0.062, 0.36, 1.18]]:
		var drop := SphereMesh.new()
		drop.radius = flame[0]
		drop.height = flame[1]
		drop.radial_segments = 14
		drop.rings = 10
		var mi := _add(root, drop, Color.WHITE, Vector3(0, LENGTH * float(flame[2]), 0), true)
		mi.material_override = _flame()
	return root


## 불꽃: 카메라를 보는 가운데가 희고 가장자리로 갈수록 주황이다. 깊이는 그대로라 몸 뒤에서는 가려진다
static func _flame() -> ShaderMaterial:
	if _flame_material == null:
		_flame_material = ShaderMaterial.new()
		var shader := Shader.new()
		shader.code = """shader_type spatial;
render_mode unshaded, cull_back;
void fragment() {
	float k = clamp(NORMAL.z, 0.0, 1.0);
	vec3 c = mix(vec3(0.86, 0.17, 0.02), vec3(1.0, 0.50, 0.06), smoothstep(0.15, 0.6, k));
	ALBEDO = mix(c, vec3(1.0, 0.86, 0.45), smoothstep(0.6, 0.95, k));
}"""
		_flame_material.shader = shader
	return _flame_material


static func _add(root: Node3D, mesh: Mesh, colour: Color, at: Vector3, glow: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	if glow:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = material
	root.add_child(mi)
	return mi
