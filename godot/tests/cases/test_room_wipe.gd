extends TestCase

## 방 전환 와이프의 타이밍과 연속 이동 처리 검증. 그리기는 보지 않는다.

const Phase := RoomWipeTimeline.Phase

var _timeline: RoomWipeTimeline = null
## 새 방을 그린 횟수. 람다가 원시값을 복사해 잡으므로 배열에 센다
var _applied: Array[int] = []


func before_each() -> void:
	_timeline = RoomWipeTimeline.new()
	_applied.clear()


func _apply() -> void:
	_applied.append(1)


func _step(seconds: float, frames: int = 10) -> void:
	for i: int in frames:
		_timeline.advance(seconds / frames)


func test_쉬는_상태는_아무것도_덮지_않는다() -> void:
	assert_false(_timeline.is_active())
	assert_eq(_timeline.cover, 0.0)
	assert_eq(_timeline.reveal, 1.0)


func test_응답이_빠르면_덮인_뒤에_새_방을_그리고_걷는다() -> void:
	_timeline.start_cover()
	_step(0.1)
	_timeline.arrive(_apply)
	assert_eq(_applied.size(), 0, "덮기 전에는 그리지 않는다")
	_step(RoomWipeTimeline.COVER_TIME - 0.1 + 0.001, 1)
	assert_eq(_applied.size(), 1)
	assert_eq(_timeline.phase, Phase.REVEALING)
	_step(RoomWipeTimeline.REVEAL_TIME + 0.001)
	assert_false(_timeline.is_active())


func test_전체_길이는_덮기와_걷기의_합이다() -> void:
	_timeline.start_cover()
	_timeline.arrive(_apply)
	var total := RoomWipeTimeline.COVER_TIME + RoomWipeTimeline.REVEAL_TIME
	assert_true(total >= 0.4 and total <= 0.6, "0.4~0.6초")
	_step(total - 0.02, 20)
	assert_true(_timeline.is_active())
	_step(0.05, 5)
	assert_false(_timeline.is_active())


func test_응답이_늦으면_덮인_채_기다린다() -> void:
	_timeline.start_cover()
	_step(2.0)
	assert_eq(_timeline.phase, Phase.HOLDING)
	assert_eq(_timeline.cover, 1.0)
	_timeline.arrive(_apply)
	assert_eq(_applied.size(), 1, "덮여 있으면 바로 그린다")
	assert_eq(_timeline.phase, Phase.REVEALING)


func test_걷는_도중_다시_이동하면_걷기를_멈추고_덮는다() -> void:
	_timeline.start_cover()
	_timeline.arrive(_apply)
	_step(RoomWipeTimeline.COVER_TIME + 0.001, 1)
	_step(RoomWipeTimeline.REVEAL_TIME * 0.5, 1)
	var frozen := _timeline.reveal
	_timeline.start_cover()
	assert_eq(_timeline.phase, Phase.COVERING)
	_step(0.05, 1)
	assert_eq(_timeline.reveal, frozen, "걷히지 않은 칸은 덮인 채 둔다")
	assert_true(_timeline.cover > 0.0)
	_timeline.arrive(_apply)
	_step(RoomWipeTimeline.COVER_TIME)
	assert_eq(_applied.size(), 2)
	assert_eq(_timeline.phase, Phase.REVEALING)


func test_이동_없이_방이_바뀌어도_덮고_걷는다() -> void:
	_timeline.arrive(_apply)
	assert_eq(_timeline.phase, Phase.COVERING)
	_step(RoomWipeTimeline.COVER_TIME + 0.001, 1)
	assert_eq(_applied.size(), 1)


func test_콜백이_쌓이면_마지막_방만_그린다() -> void:
	_timeline.start_cover()
	_timeline.arrive(_apply)
	_timeline.arrive(_apply)
	_step(RoomWipeTimeline.COVER_TIME + 0.001, 1)
	assert_eq(_applied.size(), 1)


func test_거절되면_덮던_물결을_거꾸로_거둔다() -> void:
	_timeline.start_cover()
	_step(0.1, 1)
	_timeline.cancel()
	assert_eq(_timeline.phase, Phase.UNCOVERING)
	_step(0.1 + 0.001, 1)
	assert_false(_timeline.is_active())
	assert_eq(_applied.size(), 0)


func test_덮인_채_거절되면_걷는다() -> void:
	_timeline.start_cover()
	_step(1.0)
	_timeline.cancel()
	assert_eq(_timeline.phase, Phase.REVEALING)


func test_새_방이_온_뒤의_거절은_무시한다() -> void:
	_timeline.start_cover()
	_timeline.arrive(_apply)
	_timeline.cancel()
	assert_eq(_timeline.phase, Phase.COVERING)
	_step(RoomWipeTimeline.COVER_TIME + 0.001, 1)
	assert_eq(_applied.size(), 1)


func test_끝내기는_효과_없이_새_방을_그린다() -> void:
	_timeline.start_cover()
	_timeline.arrive(_apply)
	_timeline.finish()
	assert_eq(_applied.size(), 1)
	assert_false(_timeline.is_active())


func test_칸_수는_긴_변을_8에서_12칸으로_나눈다() -> void:
	assert_eq(RoomWipe.grid_for(Vector2(760, 330)), Vector2(12, 5))
	assert_eq(RoomWipe.grid_for(Vector2(480, 480)), Vector2(9, 9))
	assert_eq(RoomWipe.grid_for(Vector2(200, 400)), Vector2(4, 8))
	assert_eq(RoomWipe.grid_for(Vector2.ZERO), Vector2(8, 8))


func test_마지막_이동의_거절만_효과를_거둔다() -> void:
	var wipe := RoomWipe.new()
	wipe.track(5)
	wipe.timeline.start_cover()
	wipe.settle(4)
	assert_eq(wipe.timeline.phase, Phase.COVERING, "앞선 이동의 무응답은 무시한다")
	wipe.settle(5)
	assert_eq(wipe.timeline.phase, Phase.UNCOVERING)
	wipe.free()


func test_새_방이_오면_앞선_이동_seq_를_잊는다() -> void:
	var wipe := RoomWipe.new()
	wipe.show_room("a", _apply)
	assert_eq(_applied.size(), 1, "첫 방은 바로 그린다")
	wipe.track(7)
	wipe.show_room("b", _apply)
	assert_eq(_applied.size(), 2, "트리 밖이면 효과 없이 그린다")
	wipe.timeline.start_cover()
	wipe.settle(7)
	assert_eq(wipe.timeline.phase, Phase.COVERING, "새 방 뒤 무응답은 거두지 않는다")
	wipe.free()
