extends TestCase

## 번역 치환 검증. 서버 없이 돌아간다.

var _translator: TranslatorService = null


func before_each() -> void:
	_translator = TranslatorService.new()
	_translator.load_translations()


func test_리소스를_읽는다() -> void:
	assert_true(_translator.key_count() > 400,
		"키 %d개" % _translator.key_count())


func test_기본_locale_은_en() -> void:
	assert_eq(_translator.get_locale(), "en")


func test_키를_문장으로_바꾼다() -> void:
	assert_eq(_translator.t("ui.login.title"), "Sign in")


func test_locale_을_바꾸면_문장이_바뀐다() -> void:
	assert_true(_translator.set_locale("ko"))
	assert_eq(_translator.t("ui.login.title"), "로그인")


func test_같은_locale_로_바꾸면_거짓을_돌려준다() -> void:
	assert_false(_translator.set_locale("en"))


func test_지원하지_않는_locale_은_거부한다() -> void:
	assert_false(_translator.set_locale("fr"))
	assert_eq(_translator.get_locale(), "en")


func test_params_를_치환한다() -> void:
	var text := _translator.t("ui.connection.reconnecting",
		{"seconds": 4, "attempt": 3})
	assert_eq(text, "Reconnecting in 4s (attempt 3)")


func test_언어별_dict_params_는_현재_locale_을_고른다() -> void:
	_translator.set_locale("ko")
	var params: Dictionary = {
		"target": {"en": "Ash Raider", "ko": "재의 약탈자"},
		"damage": 12,
	}
	var text := _translator.t("combat.hit", params)
	assert_contains(text, "재의 약탈자")
	assert_contains(text, "12")


func test_언어별_dict_params_는_영어에서_영어를_고른다() -> void:
	var params: Dictionary = {
		"target": {"en": "Ash Raider", "ko": "재의 약탈자"},
		"damage": 12,
	}
	assert_contains(_translator.t("combat.hit", params), "Ash Raider")


func test_빗나감_줄은_공격자를_밝힌다() -> void:
	var params: Dictionary = {"actor": {"en": "Small Rat", "ko": "작은 쥐"}}
	assert_eq(_translator.t("combat.miss", params), "❌ Small Rat's attack missed!")
	assert_eq(_translator.t("combat.miss.self", params), "❌ Your attack missed!")
	_translator.set_locale("ko")
	assert_eq(_translator.t("combat.miss", params), "❌ 작은 쥐의 공격이 빗나갔습니다!")
	assert_eq(_translator.t("combat.miss.self", params), "❌ 당신의 공격이 빗나갔습니다!")


func test_굴림_줄은_d20_눈_보너스_피해_주사위를_나눠_보인다() -> void:
	# JSON 이 숫자를 float 으로 읽어도 정수로 찍는다(전투 리뷰 B7)
	var params: Dictionary = {"roll": 9.0, "natural": 12.0, "bonus": -3.0, "ac": 5.0, "dice": "1d4"}
	assert_eq(_translator.t("combat.roll_info", params), "🎲 Attack roll 9 (d20 12, bonus -3) vs AC 5")
	assert_eq(
		_translator.t("combat.roll_info_dice", params),
		"🎲 Attack roll 9 (d20 12, bonus -3) vs AC 5 · damage dice 1d4"
	)
	_translator.set_locale("ko")
	assert_eq(
		_translator.t("combat.roll_info_dice", params),
		"🎲 공격 굴림 9 (d20 12, 보너스 -3) vs AC 5 · 피해 주사위 1d4"
	)
	assert_eq(_translator.t("combat.fumble"), "🎲 자연 1, 대실패입니다!")


func test_키가_없으면_키를_돌려준다() -> void:
	assert_eq(_translator.t("no.such.key"), "no.such.key")


func test_현재_locale_번역이_없으면_en_으로_떨어진다() -> void:
	_translator.set_locale("ko")
	# 한국어 값이 없는 키를 직접 넣어 폴백만 확인한다
	_translator._messages["fixture.en_only"] = {"en": "English only"}
	assert_eq(_translator.t("fixture.en_only"), "English only")


func test_pick_은_현재_locale_값을_고른다() -> void:
	var name: Dictionary = {"en": "Town Merchant", "ko": "마을 상인"}
	assert_eq(_translator.pick(name), "Town Merchant")
	_translator.set_locale("ko")
	assert_eq(_translator.pick(name), "마을 상인")


func test_pick_은_현재_locale_이_없으면_en_을_고른다() -> void:
	_translator.set_locale("ko")
	assert_eq(_translator.pick({"en": "Only English"}), "Only English")


func test_pick_은_스칼라를_그대로_돌려준다() -> void:
	assert_eq(_translator.pick("plain"), "plain")
	assert_eq(_translator.pick(42), "42")
	assert_eq(_translator.pick(null), "")


func test_render_는_서버_메시지를_문장으로_바꾼다() -> void:
	var message: Dictionary = {
		"key": "ui.connection.reconnecting",
		"params": {"seconds": 1, "attempt": 1},
	}
	assert_eq(_translator.render(message), "Reconnecting in 1s (attempt 1)")


func test_render_는_키가_없으면_빈_문자열을_돌려준다() -> void:
	assert_eq(_translator.render({}), "")


func test_한국어_글에_을를_옛_표기가_없다() -> void:
	# 조사는 `{name|을}` 표기로 고른다
	var old := RegEx.create_from_string(r"[가-힣]\([가-힣]\)|\(으\)로")
	for key: String in _translator._messages:
		var text := Protocol.as_string(Protocol.as_dict(_translator._messages[key]).get("ko"))
		var found := old.search(text)
		var known := found != null and (["을(를)", "를(을)", "이(가)", "가(이)", "은(는)", "는(은)", "과(와)", "와(과)", "(으)로"] as Array[String]).has(found.get_string())
		assert_false(known, "%s: %s" % [key, text])


func test_조사가_값에_맞고_값이_비면_조사와_빈칸이_남지_않는다() -> void:
	_translator.set_locale("ko")
	assert_eq(_translator.t("obj.get.not_found", {"name": "곤봉"}), "곤봉을 찾을 수 없습니다.")
	assert_eq(_translator.t("obj.get.not_found", {"name": ""}), "찾을 수 없습니다.")
	assert_eq(_translator.t("obj.drop.not_in_inv", {"name": "사과"}), "인벤토리에 사과가 없습니다.")
	assert_eq(_translator.t("obj.drop.not_in_inv", {"name": ""}), "인벤토리에 없습니다.")
	assert_eq(_translator.t("account.name_changed", {"old_name": "하얀서리", "new_name": "이슬"}),
		"표시 이름이 하얀서리에서 이슬로 변경되었습니다.")


func test_서버_리소스_키도_읽힌다() -> void:
	assert_ne(_translator.t("auth.login_failed"), "auth.login_failed")


func test_text_of_는_키_페이로드를_문장으로_바꾼다() -> void:
	assert_eq(_translator.text_of({
		"key": "ui.connection.reconnecting",
		"params": {"seconds": 2, "attempt": 1},
	}), "Reconnecting in 2s (attempt 1)")


func test_text_of_는_언어별_dict_를_고른다() -> void:
	# 대화 대사가 아직 이 형태로 온다
	_translator.set_locale("ko")
	assert_eq(_translator.text_of({"en": "Hello", "ko": "안녕"}), "안녕")


func test_text_of_는_문자열을_그대로_돌려준다() -> void:
	assert_eq(_translator.text_of("plain"), "plain")


func _fixture(template: String, params: Dictionary) -> String:
	_translator._messages["fixture.number"] = {"en": template}
	return _translator.t("fixture.number", params)


func test_JSON_숫자는_정수로_보인다() -> void:
	# JSON 파서는 3 을 3.0 으로 읽는다
	var params: Dictionary = JSON.parse_string('{"round": 3, "damage": 12}')
	assert_eq(_translator.t("combat.round", params), "⚔️ Turn 3")
	assert_contains(_translator.t("combat.hit", params), "12 damage")


func test_정수_반올림은_절반에서_0_의_반대쪽이다() -> void:
	assert_eq(_fixture("{v}", {"v": 2.5}), "3")
	assert_eq(_fixture("{v}", {"v": 2.4}), "2")
	assert_eq(_fixture("{v}", {"v": -2.5}), "-3")
	assert_eq(_fixture("{v}", {"v": -0.4}), "0")
	assert_eq(_fixture("{v}", {"v": 7}), "7")


func test_소수_형식은_자리_수를_고정한다() -> void:
	assert_eq(_fixture("{v:.1f}", {"v": 3}), "3.0")
	assert_eq(_fixture("{v:.1f}", {"v": 2.46}), "2.5")
	assert_eq(_fixture("{v:.2f}", {"v": 0.3}), "0.30")
	assert_eq(_fixture("{v:.0f}", {"v": 2.5}), "3")
	assert_eq(_fixture("{v:.1f}", {"v": 0.25}), "0.3")
	assert_eq(_fixture("{v:.1f}", {"v": -0.04}), "0.0")


func test_숫자가_아니면_형식을_무시한다() -> void:
	assert_eq(_fixture("{v:.1f}kg", {"v": "0.5"}), "0.5kg")
	assert_eq(_fixture("{v}", {"v": true}), "true")


func test_params_에_없는_자리는_남는다() -> void:
	assert_eq(_fixture("{a} {b:.1f}", {"a": 1}), "1 {b:.1f}")


func test_치환된_값의_자리표시자는_다시_바꾸지_않는다() -> void:
	assert_eq(_fixture("{a} {b}", {"a": "{b}", "b": 2}), "{b} 2")


func test_도주_거절의_필요_기력은_소수_한_자리다() -> void:
	assert_eq(_translator.t("combat.flee_no_stamina", {"required": 3.0}),
		"Not enough stamina to flee (need 3.0).")


func test_pick_은_숫자를_정수로_보인다() -> void:
	assert_eq(_translator.pick(3.0), "3")


func test_번역_자리표시자는_문법을_따르고_locale_끼리_같다() -> void:
	var any := RegEx.create_from_string(r"\{([^{}]*)\}")
	var valid := RegEx.create_from_string("^" + TranslatorService.PLACEHOLDER_PATTERN + "$")
	for key: String in _translator._messages:
		var by_locale: Dictionary = _translator._messages[key]
		var expected: Variant = null
		for locale: String in by_locale:
			var found: Array[String] = []
			for match: RegExMatch in any.search_all(str(by_locale[locale])):
				var slot := match.get_string()
				assert_true(valid.search(slot) != null,
					"지원하지 않는 자리표시자 %s: %s/%s" % [slot, key, locale])
				# 조사 표기(`{name|을}`)는 한국어에만 있다. 이름만 견준다
				found.append(slot.get_slice("|", 0).trim_suffix("}") + "}")
			found.sort()
			if expected == null:
				expected = found
			assert_eq(found, expected, "locale 별 자리표시자가 다름: %s" % key)


func test_묶음을_실행_파일_번역_위에_합친다() -> void:
	var before := _translator.key_count()
	var added := _translator.apply_bundle("dialogue", {
		"npc.sample_npc.greet.text.1": {"en": "Hello, {player_name}.", "ko": "안녕, {player_name}."},
	})
	assert_eq(added, 1)
	assert_eq(_translator.key_count(), before + 1)
	assert_true(_translator.has_bundle("dialogue"))
	assert_eq(_translator.t("npc.sample_npc.greet.text.1", {"player_name": "Ann"}), "Hello, Ann.")


func test_겹치는_키는_서버_묶음_값이_이긴다() -> void:
	var added := _translator.apply_bundle("dialogue", {
		"ui.login.title": {"en": "From server", "ko": "서버 문장"},
		"npc.sample_npc.x.text.1": {"en": "x", "ko": "엑스"},
	})
	assert_eq(added, 2)
	assert_eq(_translator.t("ui.login.title"), "From server")
	_translator.clear_bundle("dialogue")
	assert_eq(_translator.t("ui.login.title"), "Sign in", "묶음을 지우면 실행 파일 값으로 돌아간다")
	assert_eq(_translator.t("npc.sample_npc.x.text.1"), "(This line could not be loaded.)")


func test_묶음을_교체해도_가린_실행_파일_값을_잃지_않는다() -> void:
	_translator.apply_bundle("dialogue", {"ui.login.title": {"en": "First", "ko": "첫째"}})
	_translator.apply_bundle("dialogue", {"ui.login.title": {"en": "Second", "ko": "둘째"}})
	assert_eq(_translator.t("ui.login.title"), "Second")
	_translator.apply_bundle("dialogue", {})
	assert_eq(_translator.t("ui.login.title"), "Sign in")


func test_이름_없는_플레이어_이름은_번역_메시지로_보인다() -> void:
	var nameless: Dictionary = {"key": "player.nameless", "params": {"n": 3}}
	assert_eq(_translator.pick(nameless), "Nameless Knight 3")
	assert_eq(_translator.text_of(nameless), "Nameless Knight 3")
	_translator.set_locale("ko")
	assert_eq(_translator.pick(nameless), "이름 없는 기사단원 3")
	assert_eq(_translator.t("death.other", {"name": nameless}),
		_translator.t("death.other", {"name": "이름 없는 기사단원 3"}), "params 안에서도 문장으로 바뀐다")


func test_교체하면_이전_묶음_키를_지운다() -> void:
	_translator.apply_bundle("dialogue", {"npc.sample_npc.old.text.1": {"en": "old", "ko": "옛"}})
	_translator.apply_bundle("dialogue", {"npc.sample_npc.new.text.1": {"en": "new", "ko": "새"}})
	assert_eq(_translator.t("npc.sample_npc.new.text.1"), "new")
	# 묶음이 있는 동안 묶음에 없는 키는 키 문자열 그대로다
	assert_eq(_translator.t("npc.sample_npc.old.text.1"), "npc.sample_npc.old.text.1")


func test_대사_묶음이_없으면_대사_키에_대체_문장을_보인다() -> void:
	assert_eq(_translator.t("npc.sample_npc.greet.text.1"), "(This line could not be loaded.)")
	assert_true(_translator.set_locale("ko"))
	assert_eq(_translator.t("npc.sample_npc.greet.text.1"), "(대사를 불러오지 못했습니다.)")
	# 시스템 문구와 퀘스트 키는 대체 문장 대상이 아니다
	assert_eq(_translator.t("npc.talk.no_such"), "npc.talk.no_such")
	assert_eq(_translator.t("quest.no_such.title"), "quest.no_such.title")


func test_막힌_방향_안내의_방향_이름을_번역한다() -> void:
	var message := {"key": "movement.no_exit", "params": {"direction": "north"}}
	assert_eq(_translator.render(message), "❌ You cannot go north.")
	assert_true(_translator.set_locale("ko"))
	assert_eq(_translator.render(message), "❌ 북쪽으로는 갈 수 없습니다.")
	assert_eq(_translator.t("movement.no_exit", {"direction": "West"}), "❌ 서쪽으로는 갈 수 없습니다.")


func test_네_방향_이름이_모두_있다() -> void:
	assert_true(_translator.set_locale("ko"))
	var expected := {"north": "북쪽", "south": "남쪽", "east": "동쪽", "west": "서쪽"}
	for direction: String in expected:
		assert_eq(_translator.t("movement.no_exit", {"direction": direction}),
			"❌ %s으로는 갈 수 없습니다." % str(expected[direction]))
	assert_eq(_translator.t("movement.success", {"direction": "east"}), "✅ 🚶 동쪽으로 이동했습니다.")
	assert_true(_translator.set_locale("en"))
	assert_eq(_translator.t("movement.success", {"direction": "east"}), "✅ 🚶 You moved east.")


func test_모르는_방향_값은_받은_그대로_보인다() -> void:
	assert_eq(_translator.t("movement.no_exit", {"direction": "up"}), "❌ You cannot go up.")
	assert_true(_translator.set_locale("ko"))
	assert_eq(_translator.t("movement.no_exit", {"direction": "up"}), "❌ up로는 갈 수 없습니다.")
	assert_eq(_translator.t("movement.no_exit", {"direction": 3}), "❌ 3으로는 갈 수 없습니다.")
	# 잘못된 방향 안내는 입력을 그대로 보인다
	assert_true(_translator.t("go.invalid_direction", {"direction": "north"}).begins_with("north는"))


## stamina 를 한국어로는 "기력" 한 가지로 부른다
func test_기력을_다른_이름으로_부르지_않는다() -> void:
	for file: String in DirAccess.get_files_at("res://resources/translations"):
		if file.ends_with(".json"):
			var text := FileAccess.get_file_as_string("res://resources/translations/" + file)
			assert_false(text.contains("스태미나"), file)
	_translator.set_locale("ko")
	assert_contains(_translator.t("combat.flee_no_stamina", {"required": 1.0}), "기력이 부족해")
