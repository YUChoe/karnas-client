extends TestCase

## 대사에 끼어드는 목소리 줄(server-to-client.md "목소리 줄(lines[].voice)", owner item 242).
## 이름·색·대비, 기능 선언, 목소리 줄이 없는 대사와 선택지가 전과 같은지.

const MODAL_SCENE := preload("res://scenes/dialogue/dialogue_modal.tscn")
const THEME := preload("res://resources/theme/theme.tres")
const DIALOGUE_ID := "9c4e1a55-0000-0000-0000-000000000042"
## 금색 강조(제목·초점 테두리)와 기록 화면의 내 줄 색
const GOLD := Color(0.83, 0.66, 0.29)
const JOURNAL_ME := Color(0.62, 0.78, 0.92)
## 대비 하한(WCAG 2 본문 글자)
const MIN_CONTRAST := 4.5
## 두 색이 구분되는 RGB 거리 하한
const MIN_DISTANCE := 0.15

var _translator: TranslatorService = null
var _state: GameStateStore = null
var _modal: DialogueModal = null


func before_each() -> void:
	for node: Node in [_modal, _state, _translator]:
		if node != null:
			node.free()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_state = GameStateStore.new()
	_modal = MODAL_SCENE.instantiate()
	_notify_ready(_modal)
	_modal.bind(_state, _translator, null)


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


static func _voice(kind: String, id: String) -> Dictionary:
	return {"kind": kind, "id": id}


static func _dialogue(lines: Array, choices: Array = []) -> Dictionary:
	return {
		"dialogue_id": DIALOGUE_ID,
		"speaker": {"id": "3914fbe8-0000-0000-0000-000000000001",
			"name": {"en": "Aldric", "ko": "알드릭"}},
		"lines": lines,
		"choices": choices,
		"is_active": true,
		"input": null,
	}


static func _all_voices() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for kind: String in DialogueVoice.COLOURS:
		var ids: Dictionary = DialogueVoice.COLOURS[kind]
		for id: String in ids:
			out.append(_voice(kind, id))
	return out


static func _luminance(colour: Color) -> float:
	var c := colour.srgb_to_linear()
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


static func _contrast(a: Color, b: Color) -> float:
	var la := _luminance(a)
	var lb := _luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


static func _distance(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


func _lines_text() -> String:
	var label: RichTextLabel = _modal.get_node("%DialogueLines")
	return label.get_parsed_text()


func _choice_texts() -> Array[String]:
	var out: Array[String] = []
	var box: VBoxContainer = _modal.get_node("%ChoiceButtons")
	for child: Node in box.get_children():
		if child is Button:
			var button: Button = child
			out.append(button.text)
	return out


# 이름

func test_능력치_여섯과_스킬_셋의_이름() -> void:
	var expected_ko := {
		"strength": "힘", "dexterity": "민첩", "constitution": "체력",
		"intelligence": "지능", "wisdom": "지혜", "charisma": "매력",
		"conversation": "대화", "intuition": "직감", "endurance": "지구력",
	}
	var expected_en := {
		"strength": "Strength", "dexterity": "Dexterity", "constitution": "Constitution",
		"intelligence": "Intelligence", "wisdom": "Wisdom", "charisma": "Charisma",
		"conversation": "Conversation", "intuition": "Intuition", "endurance": "Endurance",
	}
	var voices := _all_voices()
	assert_eq(voices.size(), 9)
	for voice: Dictionary in voices:
		var id := Protocol.as_string(voice.get("id"))
		assert_eq(DialogueVoice.name_of(voice, _translator), expected_ko[id], id)
	_translator.set_locale("en")
	for voice: Dictionary in voices:
		var id := Protocol.as_string(voice.get("id"))
		assert_eq(DialogueVoice.name_of(voice, _translator), expected_en[id], id)


func test_목소리_줄은_이름과_문장이고_NPC_이름과_따옴표가_없다() -> void:
	var line := {"who": DialogueTranscript.WHO_VOICE, "text": {"en": "Heavy.", "ko": "무겁다."},
		"voice": _voice("stat", "strength")}
	assert_eq(DialogueModal.line_text(line, {"en": "Aldric", "ko": "알드릭"}, _translator), "[힘] 무겁다.")
	_translator.set_locale("en")
	assert_eq(DialogueModal.line_text(line, {"en": "Aldric", "ko": "알드릭"}, _translator), "[Strength] Heavy.")


func test_모르는_id_는_이름_없이_문장만() -> void:
	for voice: Dictionary in [_voice("stat", "luck"), _voice("skill", "bare"),
			_voice("stat", "intuition"), _voice("spell", "strength")]:
		assert_eq(DialogueVoice.name_of(voice, _translator), "", str(voice))
		assert_eq(DialogueVoice.colour_of(voice), DialogueVoice.UNKNOWN_COLOUR, str(voice))
		var line := {"who": DialogueTranscript.WHO_VOICE, "text": "Odd.", "voice": voice}
		assert_eq(DialogueModal.line_text(line, {"en": "Aldric"}, _translator), "Odd.", str(voice))


# 색

func test_대비는_바탕에_대해_4_5_이상이다() -> void:
	var box := THEME.get_stylebox("panel", "PanelContainer")
	assert_true(box is StyleBoxFlat)
	if box is StyleBoxFlat:
		var flat: StyleBoxFlat = box
		assert_eq(DialogueVoice.BACKGROUND, flat.bg_color, "대화 창 바탕은 테마 panel_bg")
	var colours: Array[Color] = [DialogueVoice.UNKNOWN_COLOUR]
	for voice: Dictionary in _all_voices():
		colours.append(DialogueVoice.colour_of(voice))
	for colour: Color in colours:
		var ratio := _contrast(colour, DialogueVoice.BACKGROUND)
		assert_true(ratio >= MIN_CONTRAST, "%s 대비 %.2f" % [colour.to_html(false), ratio])


func test_색은_서로와_지금_화면의_색과_다르다() -> void:
	var voices := _all_voices()
	var others: Array[Color] = [THEME.get_color("default_color", "RichTextLabel"),
		THEME.get_color("font_color", "Label"), GOLD, JOURNAL_ME, DialogueVoice.UNKNOWN_COLOUR]
	for i: int in voices.size():
		var a := DialogueVoice.colour_of(voices[i])
		for j: int in range(i + 1, voices.size()):
			var b := DialogueVoice.colour_of(voices[j])
			assert_true(_distance(a, b) >= MIN_DISTANCE, "%s / %s" % [voices[i], voices[j]])
		for other: Color in others:
			assert_true(_distance(a, other) >= MIN_DISTANCE,
				"%s / %s" % [voices[i], other.to_html(false)])


# 기능 선언

func test_서버가_알리면_dialogue_voice_를_선언한다() -> void:
	_state.apply_welcome({"features": ["room_cells", "journal", "dialogue_log", "dialogue_voice"]})
	assert_true(_state.login_features().has("dialogue_voice"))
	var fields := LoginFlow.login_fields("u", "p", _state)
	assert_true(Protocol.as_array(fields.get("features")).has("dialogue_voice"))


func test_알리지_않는_서버에는_선언하지_않는다() -> void:
	_state.apply_welcome({"features": ["room_cells", "journal", "dialogue_log"]})
	assert_false(_state.login_features().has("dialogue_voice"))
	assert_eq(_state.login_features(), ["room_cells"] as Array[String])
	_state.apply_welcome({})
	assert_false(LoginFlow.login_fields("u", "p", _state).has("features"), "옛 서버에는 features 가 없다")


# 기록과 그리기

func test_voice_가_있는_줄만_목소리_줄로_쌓인다() -> void:
	var transcript := DialogueTranscript.new()
	transcript.apply(_dialogue([
		{"key": "npc.x.text.1", "params": {}},
		{"key": "npc.x.voice.dexterity", "params": {}, "voice": _voice("stat", "dexterity")},
		{"key": "npc.x.text.2", "params": {}, "voice": null},
	]))
	assert_eq(transcript.lines.size(), 3, "서버 순서 그대로")
	assert_eq(transcript.lines[0].get("who"), DialogueTranscript.WHO_NPC)
	assert_eq(transcript.lines[1].get("who"), DialogueTranscript.WHO_VOICE)
	assert_eq(transcript.lines[1].get("voice"), _voice("stat", "dexterity"))
	assert_eq(transcript.lines[2].get("who"), DialogueTranscript.WHO_NPC)


func test_목소리_줄이_없으면_대사와_선택지가_전과_같다() -> void:
	_state.apply_dialogue(_dialogue([{"en": "Give it here.", "ko": "줘 봐."}],
		[{"index": 1, "text": {"en": "Here.", "ko": "여기요."}},
		{"index": 4, "text": {"en": "Goodbye.", "ko": "안녕히."}}]))
	assert_eq(_lines_text(), "알드릭: \"줘 봐.\"")
	assert_eq(_choice_texts(), ["1  여기요.", "2  안녕히."] as Array[String])
	_modal.choose(1)
	_state.apply_dialogue(_dialogue([{"en": "No seam.", "ko": "이음매가 없다."}], []))
	assert_eq(_lines_text(), "알드릭: \"줘 봐.\"\n나: \"여기요.\"\n알드릭: \"이음매가 없다.\"")
	var segments := DialogueModal.line_segments(_modal.transcript().lines, _modal.transcript().speaker, _translator)
	assert_eq(segments.size(), 1, "색 없는 한 덩어리")
	assert_eq(segments[0].get("colour"), null)


func test_목소리_줄은_색을_입히고_앞뒤_줄은_그대로다() -> void:
	_state.apply_dialogue(_dialogue([
		{"en": "Give it here.", "ko": "줘 봐."},
		{"en": "Slow hands.", "ko": "느린 손이다.", "voice": _voice("stat", "dexterity")},
		{"en": "No seam.", "ko": "이음매가 없다."},
	], [{"index": 2, "text": {"en": "I see.", "ko": "알겠습니다."}}]))
	assert_eq(_lines_text(), "알드릭: \"줘 봐.\"\n[민첩] 느린 손이다.\n알드릭: \"이음매가 없다.\"")
	assert_eq(_choice_texts(), ["1  알겠습니다."] as Array[String])
	var segments := DialogueModal.line_segments(_modal.transcript().lines, _modal.transcript().speaker, _translator)
	assert_eq(segments.size(), 3)
	assert_eq(segments[0].get("colour"), null)
	assert_eq(segments[1].get("colour"), DialogueVoice.colour_of(_voice("stat", "dexterity")))
	assert_eq(segments[2].get("colour"), null)


func test_서버_문장의_서식_태그는_글자_그대로다() -> void:
	_state.apply_dialogue(_dialogue([
		{"en": "[b]bold[/b]", "ko": "[b]굵게[/b] [color=red]빨강[/color]", "voice": _voice("skill", "intuition")},
		{"en": "[i]x[/i]", "ko": "[i]기울임[/i]"},
	]))
	assert_eq(_lines_text(), "[직감] [b]굵게[/b] [color=red]빨강[/color]\n알드릭: \"[i]기울임[/i]\"")


func test_언어를_바꾸면_다시_그린다() -> void:
	_state.apply_dialogue(_dialogue([
		{"en": "Heavy.", "ko": "무겁다.", "voice": _voice("stat", "strength")},
		{"en": "Odd.", "ko": "이상하다.", "voice": _voice("stat", "luck")},
	]))
	assert_eq(_lines_text(), "[힘] 무겁다.\n이상하다.")
	_translator.set_locale("en")
	assert_eq(_lines_text(), "[Strength] Heavy.\nOdd.")
