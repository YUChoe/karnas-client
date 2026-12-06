class_name DialogueToolScreen
extends VBoxContainer

## 대화 문서를 편집하고 두 저장소로 내보내는 개발용 화면.
##
## 게임 빌드에 넣지 않는다(export_presets 의 exclude_filter). 자유 문자 입력이
## 많은데 그것은 편집 도구이기 때문이며, 게임 화면의 입력 규칙과는 별개다.

@onready var _documents: OptionButton = %DocumentList
@onready var _new_slug: LineEdit = %NewSlug
@onready var _new_npc_id: LineEdit = %NewNpcId
@onready var _new_name: LineEdit = %NewName
@onready var _branch_list: ItemList = %BranchList
@onready var _branch_name: LineEdit = %BranchName
@onready var _text_box: VBoxContainer = %TextLines
@onready var _choice_box: VBoxContainer = %ChoiceLines
@onready var _notice: Label = %ToolNotice
@onready var _preview: TextEdit = %LuaPreview

# %이름 은 Node 를 돌려주므로 단추도 형을 붙여 둔다. 붙이지 않으면 pressed 접근이
# 안전하지 않은 것으로 잡힌다.
@onready var _create: Button = %CreateButton
@onready var _open: Button = %OpenButton
@onready var _save: Button = %SaveButton
@onready var _export: Button = %ExportButton
@onready var _validate: Button = %ValidateButton
@onready var _add_branch: Button = %AddBranch
@onready var _add_text: Button = %AddText
@onready var _add_choice: Button = %AddChoice

var _document: Dictionary = {}
var _branch: String = ""


func _ready() -> void:
	_refresh_documents()
	_create.pressed.connect(_on_create)
	_open.pressed.connect(_on_open)
	_save.pressed.connect(_on_save)
	_export.pressed.connect(_on_export)
	_validate.pressed.connect(_on_validate)
	_add_branch.pressed.connect(_on_add_branch)
	_add_text.pressed.connect(_on_add_text)
	_add_choice.pressed.connect(_on_add_choice)
	_branch_list.item_selected.connect(_on_branch_selected)


func _refresh_documents() -> void:
	_documents.clear()
	for slug: String in DialogueIO.list_documents():
		_documents.add_item(slug)


func _on_create() -> void:
	var slug := _new_slug.text.strip_edges()
	var npc_id := _new_npc_id.text.strip_edges()
	var name := _new_name.text.strip_edges()
	if slug.is_empty() or npc_id.is_empty():
		_say("슬러그와 NPC ID 가 필요합니다")
		return

	_document = DialogueModel.empty_document(npc_id, slug, name)
	_branch = DialogueModel.ENTRY
	_render()
	_say("새 문서를 만들었습니다: %s" % slug)


func _on_open() -> void:
	if _documents.selected < 0:
		_say("열 문서를 고르십시오")
		return
	var slug := _documents.get_item_text(_documents.selected)
	var loaded := DialogueIO.load_document(slug)
	if loaded.is_empty():
		_say("문서를 읽지 못했습니다: %s" % slug)
		return
	_document = loaded
	_branch = DialogueModel.ENTRY
	_render()
	_say("열었습니다: %s" % slug)


func _on_save() -> void:
	if _document.is_empty():
		_say("문서가 없습니다")
		return
	_collect()
	var error := DialogueIO.save_document(_document)
	if error.is_empty():
		_refresh_documents()
		_say("저장했습니다")
	else:
		_say(error)


## 검사를 통과해야 내보낸다. 오류가 있는 채로 내보내면 두 저장소가 어긋난 상태로
## 커밋되고, 그것을 막는 것이 이 도구의 목적이다.
func _on_export() -> void:
	if _document.is_empty():
		_say("문서가 없습니다")
		return
	_collect()

	var result := DialogueModel.validate(_document)
	var errors: Array = result["errors"]
	if not errors.is_empty():
		_say("오류가 있어 내보내지 않았습니다:\n%s" % "\n".join(_strings(errors)))
		return

	var save_error := DialogueIO.save_document(_document)
	if not save_error.is_empty():
		_say(save_error)
		return

	var export_error := DialogueIO.export_document(_document)
	if export_error.is_empty():
		var npc_id: String = _document.get("npc_id", "")
		_say("내보냈습니다.\nLua: %s\n문장: %s"
			% [DialogueIO.lua_path(npc_id), DialogueIO.translation_path()])
	else:
		_say(export_error)


func _on_validate() -> void:
	if _document.is_empty():
		_say("문서가 없습니다")
		return
	_collect()
	var result := DialogueModel.validate(_document)
	var errors: Array = result["errors"]
	var warnings: Array = result["warnings"]

	var lines: PackedStringArray = PackedStringArray()
	if errors.is_empty():
		lines.append("오류 없음")
	else:
		lines.append("오류 %d건" % errors.size())
		lines.append_array(_strings(errors))
	if not warnings.is_empty():
		lines.append("경고 %d건" % warnings.size())
		lines.append_array(_strings(warnings))
	_say("\n".join(lines))
	_preview.text = DialogueLua.generate(_document)


func _on_add_branch() -> void:
	var name := _branch_name.text.strip_edges()
	if name.is_empty() or _document.is_empty():
		_say("분기 이름이 필요합니다")
		return
	var branches: Dictionary = _document["branches"]
	if branches.has(name):
		_say("이미 있는 분기입니다: %s" % name)
		return

	_collect()
	branches[name] = DialogueModel.empty_branch()
	var order: Array = _document["order"]
	order.append(name)
	_branch = name
	_render()


func _on_add_text() -> void:
	if _document.is_empty():
		return
	_collect()
	var body := _current_branch()
	var texts: Array = body["text"]
	texts.append(DialogueModel.empty_line())
	_render()


func _on_add_choice() -> void:
	if _document.is_empty():
		return
	_collect()
	var body := _current_branch()
	var choices: Array = body["choices"]
	choices.append(DialogueModel.empty_choice())
	_render()


func _on_branch_selected(index: int) -> void:
	_collect()
	_branch = _branch_list.get_item_text(index)
	_render()


func _current_branch() -> Dictionary:
	var branches: Dictionary = _document["branches"]
	if not branches.has(_branch):
		_branch = DialogueModel.ENTRY
	var body: Dictionary = branches[_branch]
	return body


## 화면의 입력값을 문서로 거둔다. 문서를 건드리는 모든 동작 앞에 부른다.
func _collect() -> void:
	if _document.is_empty():
		return
	var body := _current_branch()

	var texts: Array = []
	for row: Node in _text_box.get_children():
		texts.append(DialogueToolRow.read_line(row))
	body["text"] = texts

	var choices: Array = []
	for row: Node in _choice_box.get_children():
		choices.append(DialogueToolRow.read_choice(row))
	body["choices"] = choices


func _render() -> void:
	_branch_list.clear()
	var names := DialogueModel.branch_order(_document)
	for i: int in range(names.size()):
		_branch_list.add_item(names[i])
		if names[i] == _branch:
			_branch_list.select(i)

	var body := _current_branch()
	DialogueToolRow.fill_lines(_text_box, body.get("text", []))
	DialogueToolRow.fill_choices(_choice_box, body.get("choices", []), names)


func _say(message: String) -> void:
	_notice.text = message


func _strings(values: Array) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for value: String in values:
		out.append("  " + value)
	return out
