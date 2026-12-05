extends TestCase

## 거절 코드별 처리 방침 검증.


func test_계약의_코드를_모두_안다() -> void:
	for code: String in Protocol.REJECTION_CODES:
		assert_true(RejectionPolicy.EFFECTS.has(code), "누락: %s" % code)


func test_적용_불가는_버튼만_지운다() -> void:
	assert_eq(RejectionPolicy.effect_for(Protocol.NOT_APPLICABLE),
		RejectionPolicy.Effect.REMOVE_BUTTON)


func test_적용_불가는_사용자에게_보이지_않는다() -> void:
	# 낙관적 버튼 구성의 정상 동작 범위다
	assert_false(RejectionPolicy.is_user_facing(Protocol.NOT_APPLICABLE))
	assert_eq(RejectionPolicy.notice_key(Protocol.NOT_APPLICABLE), "")


func test_대상_없음은_방을_재동기화한다() -> void:
	assert_eq(RejectionPolicy.effect_for(Protocol.NOT_FOUND),
		RejectionPolicy.Effect.RESYNC_ROOM)


func test_미인증은_로그인_화면으로_보낸다() -> void:
	assert_eq(RejectionPolicy.effect_for(Protocol.NOT_AUTHENTICATED),
		RejectionPolicy.Effect.RETURN_TO_LOGIN)


func test_클라이언트_버그_코드는_로그만_남긴다() -> void:
	assert_eq(RejectionPolicy.effect_for(Protocol.TARGET_REQUIRED),
		RejectionPolicy.Effect.LOG_CLIENT_BUG)
	assert_eq(RejectionPolicy.effect_for(Protocol.INVALID_PARAMS),
		RejectionPolicy.Effect.LOG_CLIENT_BUG)
	assert_eq(RejectionPolicy.notice_key(Protocol.INVALID_PARAMS), "")


func test_턴이_아니면_턴_대기를_표시한다() -> void:
	assert_eq(RejectionPolicy.effect_for(Protocol.NOT_YOUR_TURN),
		RejectionPolicy.Effect.SHOW_TURN_WAIT)


func test_화폐_부족은_안내를_표시한다() -> void:
	# 상점을 두지 않으므로 부족액을 그릴 자리가 없다
	assert_eq(RejectionPolicy.effect_for(Protocol.INSUFFICIENT_FUNDS),
		RejectionPolicy.Effect.SHOW_NOTICE)


func test_슬롯_사용_중은_교체를_제안한다() -> void:
	assert_eq(RejectionPolicy.effect_for(Protocol.SLOT_OCCUPIED),
		RejectionPolicy.Effect.CONFIRM_REPLACE)


func test_물건_이동과_서버_바쁨은_서버_문구로_안내한다() -> void:
	# 서버 docs/protocol/entities.md 의 ITEM_MOVED·BUSY 거절
	assert_eq(RejectionPolicy.effect_for(Protocol.ITEM_MOVED),
		RejectionPolicy.Effect.SHOW_NOTICE)
	assert_eq(RejectionPolicy.effect_for(Protocol.BUSY),
		RejectionPolicy.Effect.SHOW_NOTICE)
	var translator := TranslatorService.new()
	translator.load_translations()
	for key: String in ["obj.item_moved", "server.busy"]:
		var notice := RejectionPolicy.notice_message({
			"reason_code": Protocol.BUSY, "message": {"key": key, "params": {}},
		})
		assert_eq(notice["key"], key)
		assert_ne(translator.t(key), key, "번역 키 없음: %s" % key)


func test_모르는_코드는_안내를_표시한다() -> void:
	assert_eq(RejectionPolicy.effect_for("SOMETHING_NEW"),
		RejectionPolicy.Effect.SHOW_NOTICE)
	assert_eq(RejectionPolicy.notice_key("SOMETHING_NEW"),
		"ui.rejection.unknown")


func test_사용자에게_보이는_코드는_번역_키가_있다() -> void:
	var translator := TranslatorService.new()
	translator.load_translations()

	for code: String in Protocol.REJECTION_CODES:
		var key := RejectionPolicy.notice_key(code)
		if key.is_empty():
			continue
		assert_ne(translator.t(key), key, "번역 키 없음: %s" % key)


func test_사유_문장이_있으면_그_키와_params_로_표시한다() -> void:
	# 서버 docs/protocol/server-to-client.md 의 도주 거절 예시
	var notice := RejectionPolicy.notice_message({
		"type": "action_rejected",
		"seq": 45,
		"verb": "flee",
		"reason_code": Protocol.WRONG_STATE,
		"message": {
			"key": "combat.flee_no_stamina",
			"params": {"required": 3.0},
		},
	})
	assert_eq(notice, {
		"key": "combat.flee_no_stamina",
		"params": {"required": 3.0},
	})


func test_사유_문장은_번역된다() -> void:
	var translator := TranslatorService.new()
	translator.load_translations()
	translator.set_locale("ko")

	var notice := RejectionPolicy.notice_message({
		"verb": "flee",
		"reason_code": Protocol.WRONG_STATE,
		"message": {"key": "combat.flee_no_stamina", "params": {"required": 3}},
	})
	var key: String = notice["key"]
	var params: Dictionary = notice["params"]
	var text := translator.t(key, params)
	assert_ne(text, key)
	assert_contains(text, "3")


func test_사유_문장이_없으면_코드별_일반_문구다() -> void:
	var notice := RejectionPolicy.notice_message({
		"verb": "flee",
		"reason_code": Protocol.WRONG_STATE,
	})
	assert_eq(notice, {
		"key": "ui.rejection.WRONG_STATE",
		"params": {"reason_code": Protocol.WRONG_STATE},
	})


func test_사유_문장의_키가_비었으면_코드별_일반_문구다() -> void:
	var notice := RejectionPolicy.notice_message({
		"reason_code": Protocol.WRONG_STATE,
		"message": {"key": "", "params": {}},
	})
	assert_eq(notice.get("key"), "ui.rejection.WRONG_STATE")


func test_문구가_없는_코드는_띄울_것이_없다() -> void:
	assert_true(RejectionPolicy.notice_message({
		"reason_code": Protocol.NOT_APPLICABLE,
	}).is_empty())


func test_적용_불가여도_사유_문장이_있으면_띄운다() -> void:
	# 고정 사물 줍기 거절. 버튼을 지운 뒤 이 문장을 알림 줄에 보인다
	var name := {"en": "Bridge Rules Board", "ko": "다리 통행 규칙 판"}
	var notice := RejectionPolicy.notice_message({
		"verb": "get",
		"reason_code": Protocol.NOT_APPLICABLE,
		"message": {"key": "obj.get.fixed", "params": {"name": name}},
	})
	assert_eq(notice, {"key": "obj.get.fixed", "params": {"name": name}})
	assert_eq(RejectionPolicy.effect_for(Protocol.NOT_APPLICABLE),
		RejectionPolicy.Effect.REMOVE_BUTTON)

	var translator := TranslatorService.new()
	translator.load_translations()
	translator.set_locale("ko")
	var key: String = notice["key"]
	var params: Dictionary = notice["params"]
	assert_contains(translator.t(key, params), "다리 통행 규칙 판")


func test_이름_변경_거절은_상태_화면이_안내한다() -> void:
	assert_true(RejectionPolicy.handled_by_status("changename", true))
	# 상태 화면이 닫혀 있으면 일반 경로로 떨어진다
	assert_false(RejectionPolicy.handled_by_status("changename", false))
	assert_false(RejectionPolicy.handled_by_status("flee", true))


## 거절·안내는 떠 있는 화면의 로그 한 곳에 남는다(이슈 #45, item 79). 알림 줄은 로그가
## 없는 화면에서만 쓴다
func test_거절_안내는_떠_있는_화면의_로그에_남는다() -> void:
	assert_eq(RejectionPolicy.sink_for(true, false), RejectionPolicy.Sink.MAIN_LOG)
	assert_eq(RejectionPolicy.sink_for(false, true), RejectionPolicy.Sink.COMBAT_LOG)
	assert_eq(RejectionPolicy.sink_for(false, false), RejectionPolicy.Sink.NOTICE)


## 대화 선택 거절은 모달 기록에 남으므로 공통 경로가 다시 남기지 않는다
func test_대화_선택_거절은_대화_모달이_안내한다() -> void:
	assert_true(RejectionPolicy.handled_by_dialogue("dialogue_choice"))
	assert_false(RejectionPolicy.handled_by_dialogue("rest"))


## 상점 구매·장착 거절은 상점 안내 줄 한 곳에 남는다. 공통 경로가 알림 줄에 또 띄우면
## 같은 문장이 두 줄로 나온다(item 105)
func test_상점_거절은_상점_화면이_안내한다() -> void:
	assert_true(RejectionPolicy.handled_by_shop("skin_buy", true))
	assert_true(RejectionPolicy.handled_by_shop("skin_equip", true))
	# 상점이 닫혀 있으면 일반 경로로 떨어진다
	assert_false(RejectionPolicy.handled_by_shop("skin_buy", false))
	assert_false(RejectionPolicy.handled_by_shop("rest", true))
	# 공통 경로는 대화 모달과 상점이 맡는 거절을 다시 남기지 않는다
	assert_true(RejectionPolicy.handled_by_screen("skin_buy", true))
	assert_true(RejectionPolicy.handled_by_screen("dialogue_choice", false))
	assert_false(RejectionPolicy.handled_by_screen("skin_buy", false))
