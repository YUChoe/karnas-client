extends RefCounted

## 무대를 그림 파일로 찍는다. 조작 창의 단추와 명령으로 찍기가 함께 쓴다.

const STAGE := preload("res://scenes/photo/photo_stage.gd")
const FILES := preload("res://scripts/photo/photo_files.gd")
const LAYOUT := preload("res://scripts/photo/photo_layout.gd")


static func layout_of(scene: String, layout_name: String, doc: Dictionary) -> Dictionary:
	if layout_name.is_empty():
		return LAYOUT.empty(scene, Protocol.as_dict(doc.get("view")))
	return LAYOUT.complete(FILES.read(FILES.layout_path(scene, layout_name)))


## 언어마다 한 장씩 찍는다. 저장하지 못한 파일 이름을 돌려준다.
static func shoot(stage: STAGE, folder: String, stem: String, layout: Dictionary, locales: Array) -> PackedStringArray:
	var failed := PackedStringArray()
	DirAccess.make_dir_recursive_absolute(folder)
	for locale: String in locales:
		stage.set_locale(locale)
		stage.apply(layout)
		await stage.settle()
		await stage.show_moment(layout)
		await RenderingServer.frame_post_draw
		var file := "%s-%s.png" % [stem, locale]
		var image := stage.get_viewport().get_texture().get_image()
		if image.get_size() != WindowPolicy.FIXED_SIZE or image.save_png(folder.path_join(file)) != OK:
			failed.append(file)
	return failed


## 명령으로 찍기. {out, shots: [{name: `장면` 또는 `장면/배치`, file: 확장자 없는 이름, locales, view: 덮어쓸 화면 상태}]}.
## 끝낼 때의 종료 코드를 돌려준다.
static func shoot_list(stage: STAGE, request: Dictionary) -> int:
	var failed := PackedStringArray()
	for value: Variant in Protocol.as_array(request.get("shots")):
		var shot := Protocol.as_dict(value)
		var name := Protocol.as_string(shot.get("name"))
		var scene := name.get_slice("/", 0)
		var layout_name := name.trim_prefix(scene).trim_prefix("/")
		var doc := FILES.read(FILES.scene_path(scene))
		if doc.is_empty() or not layout_name.is_empty() and not FILES.layouts(scene).has(layout_name):
			failed.append(name)
			continue
		var locales := Protocol.as_array(shot.get("locales"))
		var layout := layout_of(scene, layout_name, doc)
		Protocol.as_dict(layout["view"]).merge(Protocol.as_dict(shot.get("view")), true)
		stage.locale = Protocol.as_string(locales[0])
		await stage.open(doc)
		failed.append_array(await shoot(stage, Protocol.as_string(request.get("out")),
			Protocol.as_string(shot.get("file")), layout, locales))
	for name: String in failed:
		printerr("PHOTO FAIL ", name)
	print("PHOTO DONE ", failed.size())
	return 0 if failed.is_empty() else 1
