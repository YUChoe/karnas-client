class_name CombatEntry
extends RefCounted

## 전투 화면 조립(spec.client.combat-ui.design 3장, 4.1).
##
## boot 가 부른다. 화면을 만들어 상태 저장소·송신에 잇는다. 전투가 시작되면 boot 가 `open` 으로
## 전투 화면을 연다. 열기 직전에 방 화면(`%RoomView`)을 떠서 흐린 배경으로 넘긴다.
##
## 뜨는 그림은 마지막으로 그린 프레임이다. 재접속 복귀처럼 방 화면이 막 보이게 된 프레임에
## 전투 상태가 오면 그 그림은 아직 로그인 화면이다(item 169). 그때는 방 화면을 한 프레임 그린
## 뒤에 떠서 연다. 방을 옮기자마자 걸린 싸움도 같다(item 271). 새 방은 전환 효과(`RoomWipe`)가 다 덮은 뒤에야
## 그려지므로, 남은 효과를 끝내 새 방을 그리게 하고 그 프레임을 뜬다.

const COMBAT_SCENE := preload("res://scenes/combat/combat.tscn")
## 흐리게 할 때 반으로 줄이는 횟수(16 분의 1)
const BLUR_HALVINGS := 4
const BASE_SIZE := Vector2(1280, 720)
## 전투 복귀 알림(서버 `GameEngine.try_rejoin_combat`)
const REJOINED_KEY := "combat.rejoined"

## 마지막으로 그린 프레임에 보인 방의 id. 방 화면이 없었거나 전환 효과가 덮고 있었으면 비어 있다.
## 그린 프레임마다 `build` 가 건 연결이 적는다
static var _drawn_room := ""


static func build(
	screens: Control, state: GameStateStore, translator: TranslatorService, main: Control,
	sender: ActionSender, on_action: Callable, report: Callable
) -> CombatScreen:
	var combat: CombatScreen = COMBAT_SCENE.instantiate()
	screens.add_child(combat)
	combat.bind(state, translator)
	combat.action_requested.connect(on_action)
	combat.notice_requested.connect(report)
	# 게임패드 조작(게임패드 2단계). 키보드와 같은 길을 부른다
	CombatPad.attach(combat)
	# 보낸 행동이 거절되거나 시간이 넘으면 잠금을 푼다. 성공하면 새 combat_state 가 푼다
	sender.request_rejected.connect(func(_seq: int, _payload: Dictionary) -> void: combat.release_lock())
	sender.request_timed_out.connect(func(_seq: int, _label: String) -> void: combat.release_lock())
	# 렌더링 서버는 장면보다 오래 산다. 탐험 화면이 나가면 끊어 해제된 노드를 읽지 않게 한다
	var track := func() -> void: CombatEntry._drawn_room = shown_room(main)
	RenderingServer.frame_post_draw.connect(track)
	main.tree_exiting.connect(func() -> void: RenderingServer.frame_post_draw.disconnect(track))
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


## 진행 중인 전투의 화면을 연다. 방 배경을 뜬 뒤 `show` 로 화면을 바꾼다. 지금 방이 아직 그려지지
## 않았으면 한 프레임 기다리고, 그 사이 전투가 끝났거나 화면이 열렸으면 그만둔다.
static func open(combat: CombatScreen, main: Control, state: GameStateStore, show: Callable) -> void:
	if must_draw_first(_drawn_room, Protocol.as_string(state.room.get("id")), room_visible(main)):
		(main.get_node("%RoomWipe") as RoomWipe).finish()
		await RenderingServer.frame_post_draw
		if not in_combat(state.combat) or combat.visible:
			return
	combat.set_backdrop(room_backdrop(main))
	show.call()


## 배경을 뜨기 전에 방 화면을 한 프레임 그려야 하는가. 방 화면이 지금 보이는데 마지막으로 그린 프레임에
## 지금 방이 없었으면(재접속 복귀로 로그인 화면에서 막 넘어온 프레임, 방을 막 옮긴 프레임) 참이다.
static func must_draw_first(drawn_room: String, room_id: String, room_shown: bool) -> bool:
	return room_shown and (drawn_room.is_empty() or drawn_room != room_id)


## 지금 온전히 보이는 방의 id. 방 화면이 없거나 전환 효과가 덮고 있으면 빈 문자열
static func shown_room(main: Control) -> String:
	if not room_visible(main) or (main.get_node("%RoomWipe") as RoomWipe).is_active():
		return ""
	return (main.get_node("%RoomView") as RoomView).room_id


static func in_combat(combat: Dictionary) -> bool:
	return not combat.is_empty() and not Protocol.as_bool(combat.get("is_over"))


## 탐험 화면의 아이소 영역이 보이는가
static func room_visible(main: Control) -> bool:
	if not main.is_visible_in_tree():
		return false
	var view: Control = main.get_node_or_null("%RoomView")
	return view != null and view.is_visible_in_tree()


## 탐험 화면의 아이소 영역을 떠서 흐리게 한 그림. 뜰 수 없으면 null.
static func room_backdrop(main: Control) -> Texture2D:
	if DisplayServer.get_name() == "headless" or not room_visible(main):
		return null
	var view: Control = main.get_node("%RoomView")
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
