class_name StonePanel
extends PanelContainer

## 어두운 돌 판(소지품 모달 창, item 114). 그림 파일 없이 코드로 그린다.
##
## 줄마다 너비가 다른 돌덩이를 엇갈려 깔고, 돌마다 밝기를 조금씩 달리한 뒤 위 가장자리는
## 밝게, 아래는 어둡게 그어 결을 낸다. 바깥은 가죽 띠와 가는 금빛 선 두 겹 테두리다.
## 난수는 고정 씨앗이라 크기가 같으면 늘 같은 무늬다.

const STONE := Color(0.125, 0.112, 0.1)
const MORTAR := Color(0.05, 0.045, 0.04)
const LIGHT := Color(1, 1, 1, 0.05)
const SHADE := Color(0, 0, 0, 0.25)
const LEATHER := Color(0.2, 0.135, 0.08)
const TRIM := Color(0.48, 0.38, 0.2)
const ROW := 26.0
const MIN_STONE := 38.0
const MAX_STONE := 92.0
## 가죽 띠 두께. 안쪽 여백도 이만큼 더 준다
const BAND := 6.0
const SEED := 114


func _ready() -> void:
	var style := StyleBoxEmpty.new()
	var margin := BAND + 10.0
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = BAND + 6.0
	style.content_margin_bottom = margin
	add_theme_stylebox_override("panel", style)
	resized.connect(queue_redraw)


func _draw() -> void:
	var area := Rect2(Vector2.ZERO, size)
	draw_rect(area, MORTAR)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var y := 0.0
	var row := 0
	while y < size.y:
		var x := -rng.randf_range(0.0, MAX_STONE) if row % 2 == 1 else 0.0
		while x < size.x:
			var width := rng.randf_range(MIN_STONE, MAX_STONE)
			_draw_stone(Rect2(x + 1, y + 1, width - 2, ROW - 2).intersection(area),
				rng.randf_range(-0.025, 0.025))
			x += width
		y += ROW
		row += 1
	draw_rect(area.grow(-BAND * 0.5), LEATHER, false, BAND)
	draw_rect(area.grow(-BAND - 1.0), TRIM, false, 1.0)
	draw_rect(area.grow(-0.5), MORTAR, false, 1.0)


func _draw_stone(rect: Rect2, tone: float) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	draw_rect(rect, STONE.lightened(maxf(tone, 0.0)).darkened(maxf(-tone, 0.0)))
	draw_line(rect.position, Vector2(rect.end.x, rect.position.y), LIGHT, 1.0)
	draw_line(Vector2(rect.position.x, rect.end.y), rect.end, SHADE, 1.0)
