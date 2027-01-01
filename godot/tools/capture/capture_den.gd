extends "res://tools/capture/capture_quest.gd"

## 의뢰 진행 단계 가운데 정수 흡수, 시체 뒤지기와 던전(재물 바치기, 방 지나가기, 쓰러지면 되찾고 다시, 나가기).
## 쉬는 때와 우두머리 방의 순서(문 안쪽에서 걸어오는 부하부터, 우두머리는 마지막)는 서버 하니스(`scenario_dungeon_run.py`)와 같다.

const STATS: Array[String] = ["strength", "dexterity", "constitution", "intelligence", "wisdom", "charisma"]
const OPPOSITE := {"north": "south", "south": "north", "east": "west", "west": "east"}
const MAX_FALLS := 3
const CORPSE := "object/corpse"

var _opened: Dictionary = {}


func _run(step: Dictionary) -> void:
	match Protocol.as_string(step.get("qa")):
		"status": _status()
		"loot_hunt": await _loot_hunt(step)
		"absorb": await _absorb(Protocol.as_array(step.get("order")))
		"den": await _den(Protocol.as_array(step.get("keep")), Protocol.as_string(step.get("boss")))
		_:
			await super(step)
			return
	_done = true


## 위치·HP·능력치·소지품을 기록에만 남긴다(다시 들어왔을 때 앞과 같은지 견준다)
func _status() -> void:
	var items: Array[String] = []
	for value: Variant in Protocol.as_array(_state.inventory.get("items")):
		var item := Protocol.as_dict(value)
		items.append("%s x%d%s" % [Protocol.as_dict(item.get("name")).get("ko"), Protocol.as_int(item.get("stack_count"), 1),
			"(장착)" if Protocol.as_bool(item.get("is_equipped")) else ""])
	_note("상태 HP %s/%s 기력 %s/%s 능력치 %s 소지품 %s" % [_state.player.get("hp"), _state.player.get("max_hp"),
		_state.player.get("stamina"), _state.player.get("max_stamina"), JSON.stringify(_state.player.get("stats")), ", ".join(items)])


func _objects(check: Callable) -> Array[String]:
	var ids: Array[String] = []
	for value: Variant in _state.entities.values():
		if check.call(Protocol.as_dict(value)) == true and _sight.call("sees", Protocol.as_string(Protocol.as_dict(value).get("id"))) == true:
			ids.append(Protocol.as_string(Protocol.as_dict(value).get("id")))
	return ids


## 시체를 [열기] 로 열어 그 템플릿의 물건을 하나씩 꺼낸다. 템플릿이 비면 모두
func _loot(corpse: String, template: String) -> void:
	_opened[corpse] = true
	if not await _select(corpse):
		_note("시체를 고르지 못했다")
		return
	await _pause(0.3)
	if not await _tap({"text": "열기"}, false) or not await _until(func() -> bool: return _shown("ContainerPanel") != null, 12.0):
		_note("시체가 열리지 않는다")
		return
	await _pause(1.0)
	var skipped: Dictionary = {}
	for _i: int in range(30):
		var panel := _shown("ContainerPanel")
		var id := ""
		for value: Variant in Protocol.as_array(panel.get("_items")) if panel != null else []:
			var item := Protocol.as_dict(value)
			var own := Protocol.as_string(item.get("id"))
			if not skipped.has(own) and (template.is_empty() or Protocol.as_string(item.get("template_id")) == template):
				id = own
				_note("시체에서 꺼내기 %s" % Protocol.as_dict(item.get("name")).get("ko"))
				break
		if id.is_empty():
			break
		skipped[id] = true
		await _tap({"meta": "take:" + id}, false)
		await _pause(0.8)
	await _tap({"node": "ContainerClose"}, false)
	await _pause(0.4)
	if _shown("ContainerPanel") == null and _movie.call("_target", {"text": "닫기"}) is Vector2:
		await _tap({"text": "닫기"}, false)
	await _pause(0.4)


## `name` 을 잡고 시체에서 `item` 을 꺼내 `count` 개 모은다
func _loot_hunt(step: Dictionary) -> void:
	var name := Protocol.as_string(step.get("name"))
	var template := Protocol.as_string(step.get("item"))
	var need := Protocol.as_int(step.get("count"))
	var rooms := Protocol.as_array(step.get("rooms"))
	var start := _deaths
	var turn := 0
	while _count(template) < need:
		if _deaths - start >= MAX_FALLS:
			_fail("%s 에게 %d번 쓰러졌다" % [name, MAX_FALLS])
			return
		if _in_combat():
			await _fight("선공")
			continue
		var corpses := _objects(func(e: Dictionary) -> bool: return e.get("sprite") == CORPSE and not _opened.has(e.get("id")))
		if not corpses.is_empty():
			await _loot(corpses[0], template)
			_note("%s %d/%d" % [step.get("label"), _count(template), need])
		elif _ratio("hp") < 0.7:
			await _rest(0.9, 0.0)
		elif await _look_for(name):
			await _attack(name)
		elif _in_combat():
			continue
		elif turn > 0 and turn % rooms.size() == 0 and _here() == _xy(rooms[0]):
			_note("%s 이 나오기를 기다린다" % name)
			await _until(func() -> bool: return not _entity(name).is_empty() or _in_combat(), 30.0)
			turn += 1
		else:
			await _goto(_xy(rooms[turn % rooms.size()]))
			turn += 1


## 상태 창에서 능력치 옆 [흡수] 를 차례로 누른다. 누를 수 있는 것이 없으면 끝
func _absorb(order: Array) -> void:
	await _tap({"node": "StatusButton"})
	await _pause(1.5)
	var stats := order.duplicate()
	var turn := 0
	while not stats.is_empty() and turn < 40:
		var stat := str(stats[turn % stats.size()])
		var rows := _shown("StatRows")
		var button := rows.get_child(STATS.find(stat) * 4 + 3) as Button
		if button == null or button.disabled:
			stats.erase(stat)
			continue
		await _reveal(button)
		var before := _events.size()
		_rejected = ""
		_note("흡수 %s %s" % [stat, button.text])
		var at := button.get_global_rect().get_center()
		await _tap({"xy": [at.x, at.y]})
		if not await _until(func() -> bool:
			return not _rejected.is_empty() or _events.slice(before).any(func(k: String) -> bool: return k.contains("eol.absorb")), 8.0):
			_note("흡수 응답이 8초 동안 없다")
		await _pause(1.0)
		turn += 1
	await _pause(2.0)
	await _tap({"node": "StatusClose"})


# 던전 ----------------------------------------------------------------------

func _instance() -> Dictionary:
	return Protocol.as_dict(_state.room.get("instance"))


func _den(keep: Array, boss: String) -> void:
	for fall: int in range(MAX_FALLS):
		if not await _offer(keep):
			return
		if await _den_run(boss):
			await _den_leave()
			return
		_note("굴에서 쓰러졌다 %d번째" % (fall + 1))
		await _until(func() -> bool: return _instance().is_empty(), 20.0)
		await _pause(2.0)
		var mine := Protocol.as_string(_state.player.get("id"))
		for corpse: String in _objects(func(e: Dictionary) -> bool: return e.get("corpse_owner_id") == mine):
			await _loot(corpse, "")
		await _rest(0.95, 0.0)
	_fail("굴에서 %d번 쓰러졌다" % MAX_FALLS)


## 돌상의 [재물 바치기] 에서 바칠 수 있는 첫 물건(`keep` 은 마지막에) 하나를 골라 올린다
func _offer(keep: Array) -> bool:
	await _sight.call("light_up")
	var is_altar := func(e: Dictionary) -> bool: return OfferRules.is_altar(e)
	await _sight.call("search", func() -> bool: return not _objects(is_altar).is_empty(), func() -> bool: return true)
	var altars := _objects(is_altar)
	if altars.is_empty() or not await _select(altars[0]):
		_fail("돌상을 고르지 못했다")
		return false
	await _pause(0.5)
	await _tap({"text": "바치기"})
	if not await _until(func() -> bool: return _shown("OfferTitle") != null, 6.0):
		_fail("재물 바치기 창이 열리지 않는다")
		return false
	await _pause(3.0)
	var rows := _shown("KindList")
	var kinds := OfferRules.kinds(Protocol.as_array(_state.inventory.get("items")))
	var best := -1
	for i: int in range(kinds.size()):
		var kept := Protocol.as_string(Protocol.as_dict(kinds[i].get("item")).get("template_id")) in keep
		if best < 0 or (not kept and Protocol.as_string(Protocol.as_dict(kinds[best].get("item")).get("template_id")) in keep):
			best = i
	if best < 0 or rows == null:
		_fail("바칠 물건이 없다")
		return false
	_note("바칠 물건 %s" % Protocol.as_dict(Protocol.as_dict(kinds[best].get("item")).get("name")).get("ko"))
	var row := rows.get_child(best) as Control
	var spin := row.get_child(row.get_child_count() - 1) as Control
	await _reveal(spin)
	var area := spin.get_global_rect()
	await _tap({"xy": [area.end.x - 8.0, area.position.y + area.size.y * 0.25]})
	await _pause(1.0)
	await _tap({"node": "OfferButton"})
	await _pause(2.5)
	_rejected = ""
	await _tap({"node": "ConfirmOffer"})
	if not await _until(func() -> bool: return not _instance().is_empty(), 25.0):
		_fail("굴에 들어가지 못했다 %s" % _rejected)
		return false
	_note("굴에 들어감")
	await _pause(3.0)
	return true


## 우두머리를 쓰러뜨려 클리어하면 참, 쓰러지면 거짓
func _den_run(boss: String) -> bool:
	var fallen := _deaths
	var mark := _events.size()
	var came := ""
	while true:
		var index := Protocol.as_int(_instance().get("index"))
		var total := Protocol.as_int(_instance().get("total"))
		_note("굴 방 %d/%d HP %s/%s" % [index, total, _state.player.get("hp"), _state.player.get("max_hp")])
		await _pause(ROOM_PAUSE)
		var lured := index < total
		var searched := 0
		while true:
			if _events.slice(mark).has("combat.defeat") or _deaths > fallen:
				await _until(func() -> bool: return _deaths > fallen, 20.0)
				return false
			if _in_combat():
				await _fight("선공", "", boss)
				continue
			if _events.slice(mark).has("dungeon.cleared"):
				return true
			await _sight.call("light_up")
			if not lured:
				lured = true
				await _lure(boss)
				continue
			var foe := _foe(boss)
			if foe.is_empty() and searched < 3 and _has_foe():
				searched += 1
				await _sight.call("search", func() -> bool: return not _foe(boss).is_empty(), _has_foe)
				continue
			if foe.is_empty():
				break
			await _attack(foe, "", boss)
		if index >= total:
			if await _until(func() -> bool: return _events.slice(mark).has("dungeon.cleared"), 10.0):
				return true
			_fail("우두머리 방이 비었는데 클리어 알림이 없다")
			return false
		if _ratio("hp") < (0.8 if index == total - 1 else 0.6):
			await _rest(1.0 if index == total - 1 else 0.9, 0.0)
			continue
		var ahead := ""
		for exit: Variant in Protocol.as_array(_state.room.get("exits")):
			if OPPOSITE.has(exit) and str(exit) != came:
				ahead = str(exit)
				break
		var room := Protocol.as_string(_state.room.get("id"))
		await _step(ahead)
		if Protocol.as_string(_state.room.get("id")) != room:
			came = Protocol.as_string(OPPOSITE.get(ahead))
	return false


func _has_foe() -> bool:
	return _state.entities.values().any(func(e: Dictionary) -> bool:
		return e.get("kind") == "monster" and Protocol.as_bool(e.get("is_alive"), true))


## 우두머리 방의 문 안쪽 두 번째 칸에 서서 부하가 걸어오기를 기다린다
func _lure(boss: String) -> void:
	var layout := RoomLayout.parse(_state.room.get("layout"))
	if layout == null or layout.exits.is_empty():
		return
	var door: Vector2i = layout.exits.values()[0]
	var cell := layout.entry * 2 - door
	_note("문 안쪽에서 %s 의 부하를 기다린다" % boss)
	await _tap({"cell": [cell.x, cell.y]}, false)
	await _until(func() -> bool: return _in_combat(), 12.0)


## 보이는 살아 있는 적의 id. `boss` 는 다른 적이 없을 때만
func _foe(boss: String) -> String:
	var any := ""
	for value: Variant in _state.entities.values():
		var entity := Protocol.as_dict(value)
		if entity.get("kind") != "monster" or not Protocol.as_bool(entity.get("is_alive"), true):
			continue
		var id := Protocol.as_string(entity.get("id"))
		if _sight.call("sees", id) != true:
			continue
		if Protocol.as_dict(entity.get("name")).get("ko") != boss:
			return id
		any = id
	return any


func _den_leave() -> void:
	await _pause(6.0)
	for _i: int in range(6):
		if _in_combat():
			await _fight("클리어 뒤 덤빈 적")
		if _instance().is_empty():
			break
		await _tap({"text": "나가기"}, false)
		await _until(func() -> bool: return _instance().is_empty() or _in_combat(), 12.0)
	_note("굴에서 나옴")
	await _pause(2.0)
