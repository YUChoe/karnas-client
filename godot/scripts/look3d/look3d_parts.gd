class_name Look3DParts
extends RefCounted

## 그릴 모습(`LookLayers.figure`) → 3D 인물에 붙일 부위와 색(design 5.2).
##
## 모양 값은 `Look3DFallback` 으로 자산에 있는 모양을 고른다. 색은 모습의 색(색조 스킨을 섞은 것)을
## 그대로 쓴다. 장비가 덮는 부위는 장비 대신 모양을 장비 색으로 칠한다(스킨 → 장비 → 외형).
## 같은 부위·색이면 열쇠가 같아 굽기를 함께 쓴다(고른 값이 달라도 대신 그린 모양이 같으면 같다).

## 모양 키 → 그 부위 색 자리(모습의 `*_rgb`). hands 는 색 자리가 없다
const SLOT_COLOURS := {
	"body": "skin_rgb", "hair": "hair_rgb", "beard": "hair_rgb", "torso": "torso_rgb", "arms": "sleeve_rgb",
	"legs": "legs_rgb", "feet": "feet_rgb",
}
## 모양 키 → 장비가 덮을 때 쓰는 그림 부위(`LookLayers.COVERS` 값)
const GEAR_PARTS := {"hair": "head", "torso": "torso", "hands": "hands", "legs": "legs", "feet": "feet"}


## {"body": "body_1"|"body_2", "parts": [{"key", "value", "colour"}], "covers": [몸 구역],
## "palette": {skin, hair, torso, legs, feet}, "key"}.
## 자산이 없으면 빈 Dictionary 다
static func resolve(figure: Dictionary) -> Dictionary:
	if not Look3DAssets.available():
		return {}
	var body := _body_of(Protocol.as_string(figure.get("body")))
	if body.is_empty():
		return {}
	var gear := Protocol.as_dict(figure.get("gear"))
	var skin: Color = figure.get("skin_rgb", Color.WHITE)
	var hair: Color = figure.get("hair_rgb", Color.BLACK)
	var parts: Array[Dictionary] = [{"key": "body", "value": body, "colour": skin}]
	var covers: Array[String] = []
	for key: String in Looks.SHAPE_KEYS:
		if key == "body":
			continue
		var value := Protocol.as_string(figure.get(key))
		var colour: Variant = figure.get(SLOT_COLOURS.get(key, ""))
		var gear_part: String = GEAR_PARTS.get(key, "")
		if gear.get(gear_part) is Color:
			value = Protocol.as_string(Protocol.as_array(Look3DFallback.GEAR[gear_part])[1])
			colour = gear[gear_part]
		var shape := Look3DFallback.resolve(key, value, body)
		if shape.is_empty():
			continue
		for region: String in Look3DAssets.covers_of(shape):
			if not covers.has(region):
				covers.append(region)
		if Look3DAssets.files_of(shape, body).is_empty():
			continue
		parts.append({"key": key, "value": shape, "colour": colour if colour is Color else null})
	var palette := {"skin": skin, "hair": hair}
	for slot: String in ["torso", "legs", "feet"]:
		palette[slot] = figure.get(slot + "_rgb", Color.GRAY)
	var held := Protocol.as_string(figure.get("held"))
	var key := _key_of(body, parts, palette)
	if not held.is_empty():
		key += "|held:%s:%d" % [held, Look3DTorch.SHAPE]
	return {"body": body, "parts": parts, "covers": covers, "palette": palette, "held": held, "key": key}


## 체형 값. 그 체형 몸이 없으면 있는 몸
static func _body_of(value: String) -> String:
	if Look3DAssets.has_shape(value, value):
		return value
	for body: String in Look3DAssets.BODIES:
		if Look3DAssets.has_shape(body, body):
			return body
	return ""


static func _key_of(body: String, parts: Array[Dictionary], palette: Dictionary) -> String:
	var words: Array[String] = [body]
	for slot: String in ["skin", "hair", "torso", "legs", "feet"]:
		var c: Color = palette[slot]
		words.append(c.to_html(false))
	for part: Dictionary in parts:
		var colour: Variant = part.get("colour")
		var hex := "-"
		if colour is Color:
			var c: Color = colour
			hex = c.to_html(false)
		words.append("%s:%s" % [part["value"], hex])
	return "|".join(words)
