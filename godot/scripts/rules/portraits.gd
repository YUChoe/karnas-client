class_name Portraits
extends RefCounted

## 고를 수 있는 그린 초상화. 표는 `resources/looks/portraits.json`, 그림은 `assets/portraits/<id>.webp`(256px)이고
## id 는 서버 카탈로그의 `portraits` 와 같다.
##
## 서버는 고른 그림을 `portrait` 필드로 보낸다. 없거나 null 이거나 여기 없는 id 면 외형에서 만든 얼굴을 쓴다.

const TABLE_PATH := "res://resources/looks/portraits.json"
const IMAGE_DIR := "res://assets/portraits/"
## 칸이 이보다 작으면 머리만 남는 좁은 자르기(`head`)를 쓴다
const HEAD_BELOW := 64.0

static var _table: Dictionary = {}


## id → {bodies, face, head}. 표의 순서를 지킨다
static func table() -> Dictionary:
	if _table.is_empty():
		var file := FileAccess.open(TABLE_PATH, FileAccess.READ)
		if file == null:
			push_error("초상화 표를 읽지 못했습니다: %s" % TABLE_PATH)
			return {}
		for entry: Variant in Protocol.as_array(Protocol.as_dict(JSON.parse_string(file.get_as_text())).get("portraits")):
			var item := Protocol.as_dict(entry)
			_table[Protocol.as_string(item.get("id"))] = item
	return _table


static func has(id: String) -> bool:
	return table().has(id)


## 모든 id. 그 체형에만 맞는 그림, 두 체형에 맞는 그림, 나머지 순이다
static func ordered(body: String) -> Array[String]:
	var only: Array[String] = []
	var both: Array[String] = []
	var rest: Array[String] = []
	for id: String in table():
		var bodies := Protocol.as_array(Protocol.as_dict(table()[id]).get("bodies"))
		if not bodies.has(body):
			rest.append(id)
		elif bodies.size() == 1:
			only.append(id)
		else:
			both.append(id)
	return only + both + rest


static func texture(id: String) -> Texture2D:
	return load(IMAGE_DIR + id + ".webp") as Texture2D


## 한 변이 edge 인 칸에 그릴 그림 안의 자리
static func region(id: String, edge: float) -> Rect2:
	var box := Protocol.as_array(Protocol.as_dict(table().get(id)).get("head" if edge < HEAD_BELOW else "face"))
	if box.size() != 4:
		return Rect2(0, 0, 256, 256)
	var from := Vector2(Protocol.as_float(box[0]), Protocol.as_float(box[1]))
	return Rect2(from, Vector2(Protocol.as_float(box[2]), Protocol.as_float(box[3])) - from)
