extends SceneTree

## 방 사물 크기 재기(item 176). `PropScales` 표의 키마다 그림을 재서 캐릭터 키 대비 높이를 마크다운 표로 찍는다.
## 새 그림(예: 코볼드 굴 C5)을 등록표에 넣은 뒤 배율을 정할 때 쓴다.
##
##   godot --headless --path godot --script res://tools/prop_scale/prop_scale.gd


func _initialize() -> void:
	print("| 키 | 그림 | 종류(범위) | 배율 1 | 배율 | 고친 뒤 | 폭(칸) |")
	print("|---|---|---|---|---|---|---|")
	var out_of_range := 0
	for key: String in PropScales.PROPS:
		var measured := PropScales.measure(key)
		if measured.is_empty():
			print("| %s | 그림 없음 | | | | | |" % key)
			continue
		var kind := PropScales.kind_of(key)
		var range_: Array = PropScales.KINDS[kind]
		var scale := PropScales.scale_of(key)
		var ratio := Protocol.as_float(measured.get("ratio"))
		var inside := ratio >= float(range_[0]) and ratio <= float(range_[1])
		if not inside:
			out_of_range += 1
		print("| %s | %s | %s(%.2f~%.2f) | %.2f | %.2f | %.2f%s | %.2f |" % [
			key.trim_prefix("prop/"), KenneyArt.prop_entry(key).get("ref"), kind, range_[0], range_[1],
			Protocol.as_float(measured.get("height")) / PropScales.CHARACTER_PX, scale, ratio,
			"" if inside else " 범위 밖",
			Protocol.as_float(measured.get("width")) * scale / IsoGrid.TILE_W])
	print("범위 밖 %d개" % out_of_range)
	quit(1 if out_of_range > 0 else 0)
