extends TestCase

## 대화 창의 화자 얼굴: 누구의 얼굴이 나오고, 얼굴이 없는 화자에서는 열이 숨는지 본다.

const NELL := "npc/general_store_nell"

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _modal: DialogueModal = null


func before_each() -> void:
	_state = GameStateStore.new()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_modal = preload("res://scenes/dialogue/dialogue_modal.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(_modal)
	_modal.size = Vector2(1200, 440)
	_modal.bind(_state, _translator, null)
	_state.entities = {
		"nell": {"id": "nell", "kind": "monster", "sprite": NELL, "sprite_template": "monster/template_town_merchant"},
		"guard": {"id": "guard", "kind": "monster", "sprite": "npc/nobody_yet", "sprite_template": "monster/template_town_guard"},
		"rat": {"id": "rat", "kind": "monster", "sprite": "monster/template_small_rat", "faction_id": "animals"},
		"box": {"id": "box", "kind": "object", "sprite": "object/chest"},
	}


func after_each() -> void:
	_modal.free()
	_state.free()
	_translator.free()


func _say(speaker: String, lines: Array = ["..."], choices := 2, dialogue := "d1") -> void:
	var list: Array = []
	for i: int in choices:
		list.append({"index": i + 1, "text": "선택 %d" % i})
	_state.dialogue = {"dialogue_id": dialogue, "is_active": true, "lines": lines, "choices": list,
		"speaker": {"id": speaker, "name": {"en": speaker, "ko": speaker}}}
	_state.dialogue_changed.emit()


func _view() -> FaceView:
	return _modal.get_node("Frame/Margin/Row").get_child(0) as FaceView


func test_화자의_얼굴이_보이고_화자가_바뀌면_얼굴도_바뀐다() -> void:
	_say("nell")
	assert_true(_view().visible)
	assert_eq(_view().face(), {Faces.NPC: NELL})
	_say("guard", ["..."], 2, "d2")
	assert_eq(_view().face(), {Faces.NPC: "monster/template_town_guard"}, "이름의 그림이 없으면 방처럼 템플릿 그림")


func test_짐승_사물_모르는_상대는_얼굴_열을_숨긴다() -> void:
	for id: String in ["rat", "box", "gone", ""]:
		_say("nell")
		_say(id)
		assert_false(_view().visible, "'%s'" % id)
		assert_eq(_view().face(), {}, "앞 화자의 얼굴이 남지 않는다")


func test_목소리_줄이_끼어도_화자의_얼굴이다() -> void:
	_say("nell", [{"key": "x", "params": {}, "voice": {"kind": "stat", "id": "strength"}}])
	assert_eq(_view().face(), {Faces.NPC: NELL})


func test_플레이어는_외형으로_얼굴을_찾는다() -> void:
	var look := Looks.normalize({"body": "body_2"})
	assert_eq(Faces.face_of({"kind": "player", "look": look}), LookLayers.of_entity({"kind": "player", "look": look}))
	assert_false(Faces.face_of({"kind": "player", "look": look}).has(Faces.NPC))


func test_선택지_칸_높이는_얼굴_열이_있어도_같다() -> void:
	var heights: Array[float] = []
	for id: String in ["rat", "nell"]:
		_say(id, ["..."], 30)
		_modal._fit_choices()
		heights.append((_modal.get_node("%ChoiceScroll") as Control).custom_minimum_size.y)
	assert_true(heights[0] > 100.0, str(heights))
	assert_eq(heights[1], heights[0])


func test_횃불을_들고_놓아도_같은_얼굴이다() -> void:
	var entity := {"kind": "player", "look": Looks.normalize({"body": "body_2"})}
	var lit := entity.merged({"light": {"kind": "torch", "radius": 2}})
	assert_true(LookLayers.of_entity(lit).has("held"), "방에서는 횃불을 든다")
	assert_eq(Faces.face_of(lit), Faces.face_of(entity), "같은 얼굴을 다시 굽지 않는다")


## 선택지 수와 얼굴이 어떻든 대사 칸은 온전한 줄만 담는다(아랫줄이 반쯤 걸치지 않는다)
func test_얼굴이_있든_없든_대사_칸_높이는_온전한_줄이다() -> void:
	var frame: Control = _modal.get_node("Frame")
	var row: Control = _modal.get_node("Frame/Margin/Row")
	var box: Control = _modal.get_node("Frame/Margin/Row/Box")
	var lines: Control = _modal.get_node("%DialogueLines")
	for id: String in ["rat", "nell"]:
		for count: int in [0, 3, 15]:
			_say(id, ["..."], count)
			for height: float in [444.0, 451.0, 460.0]:
				_modal.size.y = height
				_modal._fit_choices()
				var rest := (height * (frame.anchor_bottom - frame.anchor_top)
					- frame.get_combined_minimum_size().y + row.get_combined_minimum_size().y
					- box.get_combined_minimum_size().y + lines.get_combined_minimum_size().y)
				# 창 높이의 소수 몫(1px 미만)만 남는다
				assert_true(fmod(rest + 0.01, _modal.row_height()) < 1.0, "%s, 선택지 %d, 높이 %s" % [id, count, height])
