extends TestCase

## 경매장 표시 규칙(`MarketRules`)과 하려는 일(`MarketIntents`). 서버 없이 도는 순수 계산이다.

var _translator: TranslatorService = null


func before_each() -> void:
	if _translator != null:
		_translator.free()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")


func test_인증_코드는_로그용_params_에서_가려진다() -> void:
	var redacted := MarketRules.redact("market_unlock", {"code": "123456"})
	assert_eq(redacted, {"code": "***"})
	# 원본은 그대로다(보낼 값)
	var original := {"code": "123456"}
	MarketRules.redact("market_unlock", original)
	assert_eq(original, {"code": "123456"})
	assert_eq(MarketRules.redact("market_buy", {"listing_id": "a", "expected_price": 5}),
		{"listing_id": "a", "expected_price": 5})


func test_코드_입력은_공백과_하이픈을_지우고_6자리_숫자만_받는다() -> void:
	assert_eq(MarketRules.clean_code("123 456"), "123456")
	assert_eq(MarketRules.clean_code("123-456"), "123456")
	assert_eq(MarketRules.clean_code("12345"), "")
	assert_eq(MarketRules.clean_code("12345a"), "")
	assert_eq(MarketRules.clean_code(""), "")


func test_검색_params_는_기본값을_싣지_않는다() -> void:
	assert_eq(MarketRules.search_params("", "", "", "ends", 1), {})
	assert_eq(MarketRules.search_params(" 검 ", "weapon", "fixed", "price_asc", 3),
		{"q": "검", "category": "weapon", "mode": "fixed", "sort": "price_asc", "page": 3})
	# 모르는 값은 버린다
	assert_eq(MarketRules.search_params("", "wow", "unit", "quality", 1), {})
	assert_eq(Protocol.as_string(MarketRules.search_params("a".repeat(80), "", "", "ends", 1).get("q")).length(), 50)


func test_쪽_수는_결과가_없어도_하나다() -> void:
	assert_eq(MarketRules.page_count({"total": 0, "page_size": 20}), 1)
	assert_eq(MarketRules.page_count({"total": 20, "page_size": 20}), 1)
	assert_eq(MarketRules.page_count({"total": 41, "page_size": 20}), 3)


func test_예상_수입은_설정_값으로_계산한다() -> void:
	var config := Protocol.as_dict(MarketFixtures.state().get("config"))
	# 판매가 48 의 10% = 4.8 → 내림 4, 등록비 5
	assert_eq(MarketRules.sale_estimate(48, config), {"listing_fee": 5, "sale_fee": 4, "net": 44})
	# 수수료 최소값
	assert_eq(MarketRules.sale_estimate(3, config).get("sale_fee"), 1)
	# 설정이 다르면 결과도 다르다(숫자를 박아 넣지 않는다)
	var other := {"fees": {"listing": 0, "sale_bp": 500, "sale_min": 2}}
	assert_eq(MarketRules.sale_estimate(100, other), {"listing_fee": 0, "sale_fee": 5, "net": 95})


func test_등록_입력_검사() -> void:
	var config := Protocol.as_dict(MarketFixtures.state().get("config"))
	assert_eq(MarketRules.post_problem("fixed", 1, 0, config), "ui.market.sell.err_price")
	assert_eq(MarketRules.post_problem("fixed", 2, 0, config), "")
	assert_eq(MarketRules.post_problem("auction", 10, 12, config), "ui.market.sell.err_duration")
	assert_eq(MarketRules.post_problem("auction", 10, 48, config), "")


func test_인증_상태() -> void:
	assert_eq(MarketRules.mfa_mode(MarketFixtures.state(false, true)), MarketRules.MFA_LOCKED)
	assert_eq(MarketRules.mfa_mode(MarketFixtures.state(true, true)), MarketRules.MFA_UNLOCKED)
	assert_eq(MarketRules.mfa_mode(MarketFixtures.state(false, false)), MarketRules.MFA_UNENROLLED)
	assert_eq(MarketRules.eligible_block(MarketFixtures.state(true, true, true, "account_age")), "account_age")
	assert_eq(MarketRules.eligible_block(MarketFixtures.state()), "")


func test_남은_시간_문구() -> void:
	var now := MarketRules.parse_time("2026-12-26T09:00:00Z")
	assert_true(now > 0.0)
	var in_hours := MarketRules.remaining("2026-12-27T09:30:00Z", now)
	assert_eq(in_hours.get("key"), "ui.market.time.hours")
	assert_eq(in_hours.get("params"), {"n": 25})
	assert_eq(MarketRules.remaining("2026-12-26T09:40:00Z", now).get("params"), {"n": 40})
	assert_eq(MarketRules.remaining("2026-12-26T09:00:30Z", now).get("key"), "ui.market.time.soon")
	assert_eq(MarketRules.remaining("2026-12-26T08:59:00Z", now).get("key"), "ui.market.time.ended")
	assert_eq(MarketRules.remaining("2027-01-05T09:00:00Z", now).get("key"), "ui.market.time.days")
	assert_eq(MarketRules.remaining("", now).get("key"), "ui.market.time.none")


func test_목록의_지금_가격() -> void:
	var results := MarketFixtures.results()
	var rows := Protocol.as_array(results.get("listings"))
	assert_eq(MarketRules.shown_price(Protocol.as_dict(rows[0])), 48, "즉시 구매가")
	assert_eq(MarketRules.shown_price(Protocol.as_dict(rows[1])), 11, "입찰이 있으면 현재가")
	var fresh := MarketFixtures.listing("x", "A", "가", "a", "auction", 3, 1, 9)
	assert_eq(MarketRules.shown_price(fresh), 9, "입찰 전에는 시작가")


func test_올릴_수_없는_이유_문구_키() -> void:
	var mine := MarketFixtures.mine()
	assert_eq(MarketRules.sell_reject_key(mine, "b8593baf-0001"), "")
	assert_eq(MarketRules.sell_reject_key(mine, "b8593baf-0003"), "ui.market.sell.reject.equipped")
	assert_eq(MarketRules.sell_reject_key(mine, "없는-물건"), "ui.market.sell.reject.unknown")
	assert_eq(MarketRules.sell_reject_key({}, "b8593baf-0001"), "ui.market.sell.reject.unknown",
		"서버 답을 받기 전에는 올릴 수 있다고 보지 않는다")


func test_거절_코드마다_안내_문구가_있다() -> void:
	for code: String in Protocol.MARKET_REJECTION_CODES:
		var key := "market.reject." + code.to_lower()
		assert_true(_translator.has_key(key), key)
		var message := MarketRules.reject_message(MarketFixtures.rejection("market_buy", 1, code), _translator)
		assert_eq(message.get("key"), key)


func test_서버_문구가_번역에_없으면_코드별_문구를_쓴다() -> void:
	var payload := {"reason_code": "BID_TOO_LOW", "message": {"key": "server.only.key", "params": {"min_bid": 12}}}
	var message := MarketRules.reject_message(payload, _translator)
	assert_eq(message.get("key"), "market.reject.bid_too_low")
	assert_eq(_translator.t(Protocol.as_string(message.get("key")), Protocol.as_dict(message.get("params"))),
		"최소 입찰가는 12입니다.")


func test_잠금_시간은_분으로_풀어_준다() -> void:
	var payload := MarketFixtures.rejection("market_unlock", 2, "LOCKED", {"retry_after": 600})
	var message := MarketRules.reject_message(payload, _translator)
	assert_eq(Protocol.as_dict(message.get("params")).get("minutes"), 10)
	var short := MarketRules.reject_message(MarketFixtures.rejection("market_unlock", 3, "LOCKED",
		{"retry_after": 20}), _translator)
	assert_eq(Protocol.as_dict(short.get("params")).get("minutes"), 1)


func test_자격_거절은_이유별_문구다() -> void:
	var payload := MarketFixtures.rejection("market_post", 4, "NOT_ELIGIBLE", {"reason": "account_age"})
	assert_eq(MarketRules.reject_message(payload, _translator).get("key"), "ui.market.eligible.account_age")


func test_경매인에만_경매장_열기가_붙는다() -> void:
	var npc := {"kind": "monster", "disposition": "friendly", "is_alive": true, "auction_house": true,
		"name": {"en": "Aldous", "ko": "올드"}}
	var plain := npc.duplicate()
	plain.erase("auction_house")
	# 기능이 있고 필드가 있을 때만
	assert_eq(ActionRules.for_room_entity(npc, {"market_enabled": true})[0], ActionRules.MARKET_OPEN)
	assert_false(ActionRules.for_room_entity(npc, {"market_enabled": false}).has(ActionRules.MARKET_OPEN),
		"서버가 기능을 알리지 않으면 필드가 있어도 내지 않는다")
	assert_false(ActionRules.for_room_entity(npc).has(ActionRules.MARKET_OPEN))
	assert_false(ActionRules.for_room_entity(plain, {"market_enabled": true}).has(ActionRules.MARKET_OPEN))
	# 대화 자리를 경매장 열기가 대신한다(owner 2027-01-02). 기능이 꺼지면 대화가 돌아온다
	assert_false(ActionRules.for_room_entity(npc, {"market_enabled": true}).has(ActionRules.TALK))
	assert_eq(ActionRules.for_room_entity(npc)[0], ActionRules.TALK)


func test_하려는_일은_보인_가격을_expected_price_로_보낸다() -> void:
	var row := Protocol.as_dict(Protocol.as_array(MarketFixtures.results().get("listings"))[0])
	var intent := MarketIntents.buy(row, "경비병의 검", "코인")
	assert_eq(intent.get("verb"), "market_buy")
	assert_eq(intent.get("params"), {"listing_id": MarketFixtures.SWORD, "expected_price": 48})
	var bid := MarketIntents.bid(row, 52, "경비병의 검", "코인")
	assert_eq(bid.get("params"), {"listing_id": MarketFixtures.SWORD, "amount": 52})


func test_등록_params_는_방식별로_다르다() -> void:
	var estimate := {"listing_fee": 5}
	var fixed := MarketIntents.post("o1", "검", "fixed", 48, 0, 0, estimate, "코인")
	assert_eq(fixed.get("params"), {"object_id": "o1", "mode": "fixed", "price": 48})
	var bid := MarketIntents.post("o2", "딸기", "auction", 10, 5, 48, estimate, "코인")
	assert_eq(bid.get("params"),
		{"object_id": "o2", "mode": "auction", "quantity": 5, "start_price": 10, "duration_h": 48})


func test_인증_요구가_꺼지면_켜지_않은_계정도_풀림으로_본다() -> void:
	assert_eq(MarketRules.mfa_mode(MarketFixtures.state(false, false, true, null, [], [], false)), MarketRules.MFA_UNLOCKED)
	assert_eq(MarketRules.mfa_mode(MarketFixtures.state(false, true, true, null, [], [], false)), MarketRules.MFA_UNLOCKED)
	assert_eq(MarketRules.mfa_mode(MarketFixtures.state(false, false, true, null, [], [], true)), MarketRules.MFA_UNENROLLED)
	assert_eq(MarketRules.mfa_mode(MarketFixtures.state(false, false)), MarketRules.MFA_UNENROLLED, "필드가 없으면 참")


func test_서버_기간이_JSON_소수여도_정수_기간을_받는다() -> void:
	var config: Dictionary = JSON.parse_string("{\"min_price\": 2, \"durations_h\": [5, 10]}")
	assert_eq(MarketRules.post_problem("auction", 10, 5, config), "", "5.0 과 5 는 같은 기간")
	assert_eq(MarketRules.post_problem("auction", 10, 7, config), "ui.market.sell.err_duration")