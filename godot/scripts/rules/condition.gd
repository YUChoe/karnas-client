class_name Condition
extends RefCounted

## HP·기력 상태 서술(Condition_Text) 규칙(UI/UX R1, N4).
##
## HP 가 최대치의 30% 이하면 "상처가 깊다", 기력이 20% 이하면 "숨이 차다" 다.
## 문턱 위로 돌아오면 HP 는 "상처를 추스른다", 기력은 "숨을 고른다" 를 한 번 남긴다.
## 판정은 직전 `player_state` 와 비교해 클라이언트가 한다. 같은 구간 안의 변화는 로그
## 줄을 만들지 않는다. 문턱 근처에서 오가면 그때마다 남긴다(히스테리시스 없음,
## owner 2026-12-03). 일반 로그에는 수치를 쓰지 않는다.

const HP_RATIO := 0.3
const STAMINA_RATIO := 0.2

const KEY_WOUNDED := "ui.condition.wounded"
const KEY_WINDED := "ui.condition.winded"
const KEY_HP_RECOVERED := "ui.condition.hp_recovered"
const KEY_RECOVERED := "ui.condition.recovered"
## HUD 꼬리표. 영어 로그 문장은 둘이 함께면 HUD 가 1232 폭을 넘어 짧은 낱말로 따로 둔다(test_hud_width.gd)
const TAG_WOUNDED := "ui.hud.tag.wounded"
const TAG_WINDED := "ui.hud.tag.winded"

## 구간. 최대치를 모르면 판정하지 않는다
const BAND_UNKNOWN := -1
const BAND_OK := 0
const BAND_LOW := 1


static func hp_band(player: Dictionary) -> int:
	return _band(player.get("hp"), player.get("max_hp"), HP_RATIO)


static func stamina_band(player: Dictionary) -> int:
	return _band(player.get("stamina"), player.get("max_stamina"), STAMINA_RATIO)


## HUD 꼬리표 키. 문턱 아래인 것만 HP → 기력 순으로 담는다.
static func tag_keys(player: Dictionary) -> Array[String]:
	var keys: Array[String] = []
	if hp_band(player) == BAND_LOW:
		keys.append(TAG_WOUNDED)
	if stamina_band(player) == BAND_LOW:
		keys.append(TAG_WINDED)
	return keys


## 직전 상태에서 지금 상태로 바뀔 때 로그에 남길 키. 문턱을 넘나든 것만 담는다.
## 어느 쪽이든 구간을 모르면(첫 상태, 최대치 없음) 넘나듦으로 보지 않는다.
static func log_keys(previous: Dictionary, current: Dictionary) -> Array[String]:
	var keys: Array[String] = []
	var pairs := [
		[hp_band(previous), hp_band(current), KEY_WOUNDED, KEY_HP_RECOVERED],
		[stamina_band(previous), stamina_band(current), KEY_WINDED, KEY_RECOVERED],
	]
	for pair: Array in pairs:
		var before: int = pair[0]
		var after: int = pair[1]
		if before == BAND_UNKNOWN or after == BAND_UNKNOWN or before == after:
			continue
		keys.append(pair[2] if after == BAND_LOW else pair[3])
	return keys


## 기력 수치. 0.5 단위로 쓰고 회복하므로 정수가 아니면 소수 한 자리로 보인다. 반올림하면 덜 찬 기력이
## 가득으로 보여(4.5 → 5/5) 막대와 어긋난다. 버림이라 최대치와 같은 글자는 가득 찼을 때만 나온다
static func amount_text(value: float) -> String:
	var shown := floorf(value * 10.0 + 0.001) / 10.0
	return str(int(shown)) if is_equal_approx(shown, roundf(shown)) else "%.1f" % shown


static func _band(value: Variant, maximum: Variant, ratio: float) -> int:
	if value == null or maximum == null:
		return BAND_UNKNOWN
	var top := Protocol.as_float(maximum)
	if top <= 0.0:
		return BAND_UNKNOWN
	return BAND_LOW if Protocol.as_float(value) / top <= ratio else BAND_OK
