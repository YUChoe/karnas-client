class_name RoomLight
extends RefCounted

## 방의 어둠과 빛. 방이 어두운가, 빛을 내는 것들, 그 자리가 얼마나 밝은가를 정하는 순수 규칙이다.
##
## 빛은 {pos: 로컬 좌표(발), radius: 칸 수, colour: 색, power: 세기} 다. 어둠 막(`room_dark.gdshader`)과 `at` 이
## 같은 식을 쓰므로 눈에 보이는 것과 이름표·목록에 나오는 것이 같다.

## 방의 밝기(`room_info.room.light`). 모르는 값이나 없는 값은 늘 밝은 방으로 본다
const SKY := "sky"
const DARK := "dark"
## 가장 어두울 때 빛이 닿지 않는 곳에 곱하는 색. 설정 "어두운 곳의 밝기" 의 단계 순서다
const AMBIENT: Array[Color] = [Color(0.028, 0.032, 0.048), Color(0.056, 0.064, 0.096), Color(0.095, 0.108, 0.16)]
const FIRE := Color(1.0, 0.86, 0.62)
const CANDLE := Color(1.0, 0.88, 0.68)
const DAWN := Color(0.92, 0.95, 1.0)
const CRYSTAL := Color(0.55, 0.75, 1.0)
const SELF := Color(0.62, 0.66, 0.78)
## 불이 켜진 사물 → [반경(칸), 색, 세기]. 새 불 사물을 더하면 여기에 적는다
const PROP_LIGHTS := {
	"prop/torch": [2.0, CANDLE, 0.8], "prop/candle_stand": [2.0, CANDLE, 0.8], "prop/candles": [2.0, CANDLE, 0.8],
	"prop/wall_torch": [3.0, FIRE, 1.0], "prop/brazier": [3.0, FIRE, 1.0], "prop/campfire": [3.5, FIRE, 1.0],
	"prop/fireplace": [3.5, FIRE, 1.0], "prop/forge": [2.5, FIRE, 0.9], "prop/dawn_shaft": [3.0, DAWN, 1.0],
	"prop/crystal": [1.2, CRYSTAL, 0.35],
}
## 광원이 없는 나의 둘레(바로 곁 한 칸)
const SELF_RADIUS := 1.9
const SELF_POWER := 0.42
## 들고 있는 빛의 반경 상한(칸)
const MAX_HELD_RADIUS := 6.0
## 한 방에 그리는 빛의 수. 셰이더의 배열 크기와 같다
const MAX_LIGHTS := 32
## 빛의 가운데를 발에서 이만큼 올린다(로컬 px). 선 그림의 머리까지 빛이 닿는다
const LIFT := 26.0
## 반지름의 이 비율까지는 온전히 밝다
const PLATEAU := 0.35


## 방의 밝기 값과 낮밤으로 정한 어두운 정도. 0(밝음) 또는 1(어두움)
static func darkness(room_light: String, night: bool) -> float:
	return 1.0 if room_light == DARK or (room_light == SKY and night) else 0.0


static func ambient(amount: float, brightness: int = 0) -> Color:
	return Color.WHITE.lerp(AMBIENT[clampi(brightness, 0, AMBIENT.size() - 1)], clampf(amount, 0.0, 1.0))


## 엔티티가 든 빛 {radius}. 서버 필드 `light` 가 없거나 null 이면 빈 사전이다.
## 플레이어, 몬스터, NPC 를 가리지 않는다. 모르는 `kind` 도 횃불로 본다
static func held_by(entity: Dictionary) -> Dictionary:
	if not (entity.get("light") is Dictionary):
		return {}
	var radius := Protocol.as_float(Protocol.as_dict(entity.get("light")).get("radius"))
	return {"radius": clampf(radius, 0.0, MAX_HELD_RADIUS)}


## 사물이 내는 빛들
static func of_layout(layout: RoomLayout) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if layout == null:
		return out
	for prop: Dictionary in layout.props:
		var key := Protocol.as_string(KenneyArt.split_key(Protocol.as_string(prop.get("sprite"))).get("key"))
		if PROP_LIGHTS.has(key):
			var row: Array = PROP_LIGHTS[key]
			out.append(light(IsoGrid.cell_to_local(prop.get("cell")), row[0], row[1], row[2]))
	return out


static func light(pos: Vector2, radius: float, colour: Color, power: float) -> Dictionary:
	return {"pos": pos, "radius": radius, "colour": colour, "power": power}


## 그릴 수 있는 수를 넘으면 centre 에서 먼 것부터 뺀다
static func nearest(lights: Array[Dictionary], centre: Vector2) -> Array[Dictionary]:
	if lights.size() <= MAX_LIGHTS:
		return lights
	var out := lights.duplicate()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var from: Vector2 = a.get("pos")
		var to: Vector2 = b.get("pos")
		return from.distance_squared_to(centre) < to.distance_squared_to(centre))
	out.resize(MAX_LIGHTS)
	return out


## 빛 타원의 반지름(로컬 px)
static func half_size(radius: float) -> Vector2:
	return Vector2(radius * IsoGrid.TILE_W, radius * IsoGrid.TILE_H) * 0.7071 + Vector2(0, LIFT)


## 빛 하나가 그 발 자리에 선 몸 가운데(빛과 같은 `LIFT` 높이)에 주는 세기(0~1)
static func strength(source: Dictionary, foot: Vector2) -> float:
	var pos: Vector2 = source.get("pos")
	var d := ((foot - pos) / half_size(Protocol.as_float(source.get("radius")))).length()
	return Protocol.as_float(source.get("power")) * (1.0 - smoothstep(PLATEAU, 1.0, d))


## 그 발 자리에 선 것의 밝기(0~1, 둘레 어둠은 뺀 값)
static func at(lights: Array[Dictionary], foot: Vector2) -> float:
	var rest := 1.0
	for source: Dictionary in lights:
		rest *= 1.0 - strength(source, foot)
	return 1.0 - rest
