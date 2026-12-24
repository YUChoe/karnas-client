class_name TitleTimeline
extends RefCounted

## 시작 화면(noizze games 크레딧)의 시간 진행과 잡음 값. 그리기와 분리해 시간만 다룬다.
##
## 0~SNAP 초: 화면 전체에 깔린 노란 점과 옅은 보라 띠가 로고 쪽으로 좁아지며 줄고, 어긋난
## 로고 조각이 맞물린다. SNAP 에 로고가 맞고 번짐이 밝아졌다 가라앉으며 밑줄이 그어진다.
## SHAKE_START~SHAKE_END 에 한 번 흔들리고, FADE_START 부터 화면 전체가 사라진다.
##
## 잡음 값은 모두 시각과 번호만으로 정해진다. 같은 시각이면 늘 같은 그림이다.

## 로고가 맞는 시각(초)
const SNAP := 0.95
## 밑줄이 다 그어지는 시각, 번짐이 가라앉는 시각
const UNDERLINE_END := 1.2
const GLOW_END := 1.35
## 짧게 흔들리는 구간과 그때의 어긋남 세기
const SHAKE_START := 1.45
const SHAKE_END := 1.55
const SHAKE_LEVEL := 0.12
## 화면 전체가 사라지기 시작하는 시각과 전체 시간
const FADE_START := 2.0
const TOTAL := 2.4
## 잡음을 바꾸는 횟수(초당)
const NOISE_FPS := 18
const SPECKS := 1500
const BANDS := 48
const SLICES := 14
## 점 하나가 버퍼에서 차지하는 float 수: 변환 8(단위 행렬) + 사용자 값 4
const SPECK_STRIDE := 12

var elapsed := 0.0


func advance(delta: float) -> void:
	elapsed = minf(elapsed + delta, TOTAL)


## 클릭이나 키로 넘겼다. 사라지는 과정 없이 바로 끝낸다.
func skip() -> void:
	elapsed = TOTAL


func is_done() -> bool:
	return elapsed >= TOTAL


## a~b 구간에서 0~1 로 오르는 값
static func ramp(t: float, a: float, b: float) -> float:
	return clampf((t - a) / (b - a), 0.0, 1.0)


static func ease_out(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)


## 시각이 정하는 0~1 난수. 같은 입력이면 늘 같은 값이다.
static func rnd(seed_value: float) -> float:
	var x: float = sin(seed_value * 127.1 + 311.7) * 43758.5453
	return x - floorf(x)


## 로고가 맞는 정도(0~1)
static func snap_progress(t: float) -> float:
	return ramp(t, 0.0, SNAP)


## 점과 띠가 남은 정도. 1 에서 시작해 SNAP 에 0
static func noise_level(t: float) -> float:
	return pow(1.0 - snap_progress(t), 1.4)


## 로고 조각이 어긋나는 세기. 맞는 동안은 noise_level, 흔들릴 때는 SHAKE_LEVEL
static func jitter_level(t: float) -> float:
	var shake := SHAKE_LEVEL if t > SHAKE_START and t < SHAKE_END else 0.0
	return maxf(noise_level(t), shake)


## 노이즈 단계인가. 아니면 맞은 로고와 밑줄이 보인다.
static func is_noisy(t: float) -> bool:
	return jitter_level(t) > 0.0


## 잡음이 몇 번째 그림인가. 초당 NOISE_FPS 번만 바뀐다.
static func noise_frame(t: float) -> int:
	return floori(t * NOISE_FPS)


static func band_count(t: float) -> int:
	return ceili(BANDS * noise_level(t))


static func speck_count(t: float) -> int:
	return ceili(SPECKS * noise_level(t))


## 띠 i 의 사각형. area 는 화면 크기
static func band_rect(i: int, frame: int, area: Vector2) -> Rect2:
	var s := i * 5.3 + frame * 37.0
	var w := 160.0 + rnd(s + 0.2) * 620.0
	return Rect2(rnd(s + 0.4) * (area.x + w) - w, rnd(s + 0.6) * area.y, w, 2.0 + rnd(s + 0.8) * 9.0)


static func band_alpha(i: int, frame: int) -> float:
	return 0.05 + 0.13 * rnd(i * 5.3 + frame * 37.0)


## 로고 조각 i 가 가로로 어긋난 정도(px)
static func slice_offset(i: int, frame: int, t: float) -> float:
	return (rnd(i * 3.1 + frame * 7.7) - 0.5) * 1000.0 * jitter_level(t)


## 어긋난 로고 앞 조각의 불투명도. 맞을수록 짙다.
static func slice_alpha(t: float) -> float:
	return 0.35 + 0.65 * snap_progress(t)


## 점이 흩어진 범위의 절반 크기. 로고 쪽으로 좁아진다.
static func speck_extent(t: float, logo_width: float, area: Vector2) -> Vector2:
	var shrink := pow(1.0 - snap_progress(t), 0.6)
	return Vector2(
		logo_width / 2.0 + 60.0 + (area.x / 2.0 - logo_width / 2.0 - 60.0) * shrink,
		70.0 + (area.y / 2.0 - 70.0) * shrink)


## 한 그림의 점 값. MultiMesh 의 buffer 로 그대로 넘긴다. 점마다 SPECK_STRIDE 개:
## 단위 변환 8개, 그다음 가로 비율, 세로 비율, 폭 비율, 불투명도(셰이더가 읽는다).
static func speck_buffer(frame: int, count: int) -> PackedFloat32Array:
	var buffer := PackedFloat32Array()
	buffer.resize(SPECKS * SPECK_STRIDE)
	for i: int in mini(count, SPECKS):
		var s := float(i) + frame * 991.0
		var at := i * SPECK_STRIDE
		buffer[at] = 1.0
		buffer[at + 5] = 1.0
		buffer[at + 8] = rnd(s)
		buffer[at + 9] = rnd(s + 0.3)
		buffer[at + 10] = rnd(s + 0.7)
		buffer[at + 11] = 0.12 + 0.5 * rnd(s + 0.5)
	return buffer


## 밑줄이 그어진 정도(0~1)
static func underline_progress(t: float) -> float:
	return ease_out(ramp(t, SNAP, UNDERLINE_END))


## 번짐 세기 배율. 로고가 맞는 순간 4 배였다가 1 로 가라앉는다.
static func glow_boost(t: float) -> float:
	return 1.0 + 3.0 * (1.0 - ramp(t, SNAP, GLOW_END))


## 바탕을 포함한 화면 전체의 불투명도
static func screen_alpha(t: float) -> float:
	return 1.0 - ramp(t, FADE_START, TOTAL)
