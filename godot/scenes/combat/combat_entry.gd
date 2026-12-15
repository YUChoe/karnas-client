class_name CombatEntry
extends RefCounted

## 전투 화면 조립(spec.client.combat-ui.design 3장, 4.1).
##
## boot 가 부른다. 화면을 만들어 상태 저장소·송신에 잇고, 전투 화면으로 바뀌기 직전의 방
## 화면(`%RoomView`)을 떠서 흐린 배경으로 넘긴다. 뜨는 연결은 boot 의 화면 전환
## (`combat_changed` → `_show_combat`)보다 먼저 걸어야 한다. 그래야 마지막으로 그린 화면이
## 아직 탐험 화면이다.

const COMBAT_SCENE := preload("res://scenes/combat/combat.tscn")
## 흐리게 할 때 반으로 줄이는 횟수(16 분의 1)
const BLUR_HALVINGS := 4
const BASE_SIZE := Vector2(1280, 720)
## 전투 복귀 알림(서버 `GameEngine.try_rejoin_combat`)
const REJOINED_KEY := "combat.rejoined"


static func build(
	screens: Control, state: GameStateStore, translator: TranslatorService, main: Control,
	sender: ActionSender, on_action: Callable, report: Callable
) -> CombatScreen:
	var combat: CombatScreen = COMBAT_SCENE.instantiate()
	screens.add_child(combat)
	combat.bind(state, translator)
	combat.action_requested.connect(on_action)
	combat.notice_requested.connect(report)
	# 보낸 행동이 거절되거나 시간이 넘으면 잠금을 푼다. 성공하면 새 combat_state 가 푼다
	sender.request_rejected.connect(func(_seq: int, _payload: Dictionary) -> void: combat.release_lock())
	sender.request_timed_out.connect(func(_seq: int, _label: String) -> void: combat.release_lock())
	state.combat_changed.connect(func() -> void: _on_combat_changed(combat, main, state))
	# 옛 서버(2026-12 전)는 전투 복귀 때 `combat_state` 없이 알림만 보낸다. 상태가 없으면
	# 요청해 전투 화면을 연다. 새 서버는 상태를 알림보다 먼저 보내므로 요청하지 않는다
	state.event_received.connect(func(entry: Dictionary) -> void:
		if wants_state(entry, state.combat):
			sender.send_action("request_combat_state"))
	return combat


## 전투 복귀 알림을 받았는데 진행 중인 전투 상태가 없는가
static func wants_state(entry: Dictionary, combat: Dictionary) -> bool:
	var key := Protocol.as_string(Protocol.as_dict(entry.get("message")).get("key"))
	return key == REJOINED_KEY and (combat.is_empty() or Protocol.as_bool(combat.get("is_over")))


static func _on_combat_changed(combat: CombatScreen, main: Control, state: GameStateStore) -> void:
	if state.combat.is_empty() or Protocol.as_bool(state.combat.get("is_over")) or combat.visible:
		return
	combat.set_backdrop(room_backdrop(main))


## 탐험 화면의 아이소 영역을 떠서 흐리게 한 그림. 뜰 수 없으면 null.
static func room_backdrop(main: Control) -> Texture2D:
	if DisplayServer.get_name() == "headless" or not main.is_visible_in_tree():
		return null
	var view: Control = main.get_node_or_null("%RoomView")
	if view == null or not view.is_visible_in_tree():
		return null
	var image := main.get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return null
	# 창 크기가 기준 화면과 다르면 같은 비율로 늘이고 남는 곳은 가운데 정렬로 비운다(stretch keep)
	var pixels := Vector2(image.get_size())
	var scale := minf(pixels.x / BASE_SIZE.x, pixels.y / BASE_SIZE.y)
	var offset := (pixels - BASE_SIZE * scale) * 0.5
	var rect := view.get_global_rect()
	# 오른쪽 위 지도 칸은 아이소 위에 겹쳐 있다. 그 왼쪽까지만 뜬다
	var corner: Control = main.get_node_or_null("MainArea/MapCorner")
	if corner != null and corner.is_visible_in_tree():
		rect.end.x = minf(rect.end.x, corner.get_global_rect().position.x)
	var region := Rect2i(Rect2(offset + rect.position * scale, rect.size * scale)).intersection(
		Rect2i(Vector2i.ZERO, image.get_size()))
	if region.size.x < 16 or region.size.y < 16:
		return null
	# 반씩 평균 내어 줄이면(상자 필터) 건너뛴 화소가 없어 계단 없이 흐려진다
	var crop := image.get_region(region)
	for i: int in BLUR_HALVINGS:
		if crop.get_width() < 4 or crop.get_height() < 4:
			break
		crop.shrink_x2()
	crop.resize(region.size.x, region.size.y, Image.INTERPOLATE_CUBIC)
	return ImageTexture.create_from_image(crop)
