class_name FigureCache
extends Node

## 외형 1단계 도형을 모습별로 한 번만 그려 두고 텍스처로 다시 쓴다(웹 20명 성능, 2단계 시범 보고서 3.2).
##
## `FigurePainter` 는 인물 하나에 다각형·선 40여 개를 그린다. 매 프레임 그리면 CPU(명령 만들기, 다각형
## 삼각형 나누기)와 그리기 호출(인물당 약 44)이 인원에 비례해 는다. 그래서 같은 모습(외형·장비·색조·쉬기·
## 무늬·배율)은 작은 SubViewport 에 한 번 그리고, 그 뒤에는 텍스처 한 장으로 그린다. 뷰포트는 다 그린 뒤
## 멈춰 두므로 매 프레임 비용이 없다. 모습이 바뀌면 열쇠가 바뀌어 새로 그린다.
##
## - 구워지기 전(처음 두 프레임)에는 지금처럼 바로 그린다. 보이는 모습은 같다
## - 그림자는 걸어도 바닥에 남으므로 굽지 않고 따로 그린다
## - 반투명(쓰러진 우리 편 등)은 굽지 않는다. 투명 뷰포트는 색을 알파로 곱해 두어 겹친 반투명이 어두워진다
## - 화면 배율(`pixel_scale`)마다 따로 굽는다. 방 화면 1, 전투 화면 2. 그리는 쪽의 변환 배율과 같아야 1:1 이다

## 인물 그림이 들어가는 로컬 상자(발이 원점). 머리 장식(-60)과 양옆 머리·팔(±20), 선 두께 여유
const BOX := Rect2(-24, -66, 48, 72)
## 이만큼 넘으면 오래 쓰지 않은 것부터 지운다
const LIMIT := 96
## 뷰포트를 한 번 그리라고 한 뒤 이 프레임 수가 지나면 다 그린 것으로 본다
const SETTLE_FRAMES := 2

## 열쇠 → {viewport, ready_at, used}
var _entries: Dictionary = {}


## 인물을 그린다. 그림자, 그다음 몸(구운 텍스처 또는 바로 그리기).
func draw(
	canvas: CanvasItem, foot: Vector2, figure: Dictionary, resting: bool, lift: float,
	modulate: Color, detail: bool, pixel_scale: float
) -> void:
	FigurePainter.draw_shadow(canvas, foot, modulate)
	foot.y -= lift
	var texture := _texture(figure, resting, modulate, detail, pixel_scale)
	if texture == null:
		FigurePainter.draw_body(canvas, foot, figure, resting, modulate, detail)
		return
	canvas.draw_texture_rect(texture, Rect2(foot + BOX.position, BOX.size), false)


func size() -> int:
	return _entries.size()


## 다 구운 텍스처. 아직이면 null 이고, 처음 보는 모습이면 굽기를 건다
func _texture(figure: Dictionary, resting: bool, modulate: Color, detail: bool, pixel_scale: float) -> Texture2D:
	if modulate != Color.WHITE or not is_inside_tree():
		return null
	var key := "%d|%s|%s|%s" % [figure.hash(), resting, detail, pixel_scale]
	var frame := Engine.get_process_frames()
	var entry: Dictionary = _entries.get(key, {})
	if entry.is_empty():
		entry = _bake(figure, resting, detail, pixel_scale, frame)
		_entries[key] = entry
		_evict()
	entry["used"] = frame
	if frame < int(entry["ready_at"]):
		return null
	var viewport: SubViewport = entry["viewport"]
	if viewport.render_target_update_mode != SubViewport.UPDATE_DISABLED:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	return viewport.get_texture()


func _bake(figure: Dictionary, resting: bool, detail: bool, pixel_scale: float, frame: int) -> Dictionary:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(ceili(BOX.size.x * pixel_scale), ceili(BOX.size.y * pixel_scale))
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var painter := _Painter.new()
	painter.figure = figure
	painter.resting = resting
	painter.detail = detail
	painter.scale = Vector2(pixel_scale, pixel_scale)
	painter.position = -BOX.position * pixel_scale
	viewport.add_child(painter)
	add_child(viewport)
	return {"viewport": viewport, "ready_at": frame + SETTLE_FRAMES, "used": frame}


func _evict() -> void:
	while _entries.size() > LIMIT:
		var oldest := ""
		var oldest_frame := 1 << 62
		for key: Variant in _entries:
			var used := int(Protocol.as_dict(_entries[key]).get("used"))
			if used < oldest_frame:
				oldest_frame = used
				oldest = String(key)
		var viewport: SubViewport = Protocol.as_dict(_entries[oldest]).get("viewport")
		viewport.queue_free()
		_entries.erase(oldest)


## 뷰포트 안에서 몸을 한 번 그린다(발이 원점)
class _Painter:
	extends Node2D

	var figure: Dictionary = {}
	var resting := false
	var detail := true

	func _draw() -> void:
		FigurePainter.draw_body(self, Vector2.ZERO, figure, resting, Color.WHITE, detail)
