extends SceneTree

## 3D 외형 검수: 정해 둔 외형 여러 개를 대각선 4방향(줄)으로 세워 한 장 PNG 로 저장한다(자산·색 확인).
## 짝수 줄은 걷기, 홀수 줄은 서기 동작의 한 순간이다. 창이 있어야 그린다(헤드리스 아님).
## godot --path godot --script res://tools/look3d_sheet/look3d_sheet.gd -- <out.png>

const LOOKS: Array[Dictionary] = [
	{"body": "body_1", "torso": "torso_tunic", "legs": "legs_trousers", "feet": "feet_shoes", "hair": "hair_short"},
	{"body": "body_2", "torso": "torso_vest", "arms": "arms_rolled", "hands": "hands_wraps", "legs": "legs_long_skirt",
		"feet": "feet_boots", "hair": "hair_braid", "torso_c": "cl_rust", "legs_c": "cl_navy", "hair_c": "hc_copper"},
	{"body": "body_1", "torso": "torso_jerkin", "legs": "legs_reinforced", "feet": "feet_boots", "hair": "hair_buzz",
		"beard": "beard_full", "skin": "skin_8"},
	{"body": "body_2", "torso": "torso_robe", "legs": "legs_robe", "feet": "feet_wraps", "hair": "hair_twin_buns",
		"torso_c": "cl_forest", "legs_c": "cl_forest", "skin": "skin_10", "hair_c": "hc_white"},
	{"body": "body_1", "torso": "torso_torn", "arms": "arms_bare", "legs": "legs_shorts", "feet": "feet_bare",
		"hair": "hair_none", "beard": "beard_stubble"},
	{"body": "body_2", "torso": "torso_padded", "legs": "legs_pleated_skirt", "feet": "feet_shoes", "hair": "hair_mane",
		"torso_c": "cl_ochre", "legs_c": "cl_wine", "hair_c": "hc_black", "skin": "skin_3", "hands": "hands_leather"},
]


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var viewport := Look3DStudio.make_viewport(4, LOOKS.size())
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	root.add_child(viewport)
	for col: int in LOOKS.size():
		var spec := Look3DParts.resolve(LookLayers.figure(LOOKS[col]))
		for row: int in 4:
			var c := Look3DCharacter.build(spec)
			viewport.add_child(c)
			c.position = Look3DStudio.cell_position(viewport, row, col)
			c.rotation.y = Look3DStudio.yaw_of(Look3DStudio.DIAGONALS[row])
			c.pose("walk" if row % 2 == 0 else "idle", 0.25)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	var bg := Image.create(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
	bg.fill(Color(0.35, 0.4, 0.35))
	bg.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i.ZERO)
	bg.save_png(out)
	quit(0)
