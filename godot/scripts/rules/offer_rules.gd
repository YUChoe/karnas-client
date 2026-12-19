class_name OfferRules
extends RefCounted

## 재물 바치기 화면 규칙(spec.server.instance-dungeon R9.2·R9.3, design 10장). 서버 계약은
## `docs/protocol/client-to-server.md` 의 `offer` 와 entities.md 의 `altar`·`offerable` 이다.
##
## 제단은 엔티티 `altar`(`{dungeon_id}`)가 있는 오브젝트다. 옛 서버는 보내지 않으므로 바치기
## 동사가 생기지 않는다. 소지품은 `offerable` 이 참인 것만 보인다. 필드가 없으면 거짓으로 본다.
##
## 서버는 보낸 행 id 를 "어느 종류(템플릿)" 를 가리키는 데만 쓰고 같은 종류의 받을 수 있는
## 행을 오래된 순으로 덜어 낸다(design 3.1). 그래서 화면도 종류(템플릿)로 묶는다. 강화값이나
## 등급이 달라도 같은 템플릿이면 한 줄이다. 소지품 격자의 묶음(`Items.group`)과 다르다.
##
## 바치기 전에 보정값이나 결과를 보이지 않는다(N4). 보상은 "무작위" 라고만 쓴다.

const VERB := "offer"
## 한 번에 바칠 수 있는 종류 수와 종류당 수량 상한(계약 `offer` 7번 검사)
const MAX_KINDS := 12
const MAX_PER_KIND := 99


## 제단 정보(`{dungeon_id}`). 제단이 아니거나 옛 서버면 빈 dict.
static func altar_of(entity: Dictionary) -> Dictionary:
	return Protocol.as_dict(entity.get("altar"))


static func is_altar(entity: Dictionary) -> bool:
	return not altar_of(entity).is_empty()


## 종류 열쇠. 서버 정규화와 같다: `template_id`, 없으면 `"name:" + 영어 이름 소문자`.
static func kind_key(item: Dictionary) -> String:
	var template_id := Protocol.as_string(item.get("template_id"))
	if not template_id.is_empty():
		return template_id
	var name: Variant = item.get("name")
	var english := Protocol.as_string(name)
	if name is Dictionary:
		english = Protocol.as_string(Protocol.as_dict(name).get("en"))
	return "name:" + english.to_lower()


## 바칠 수 있는 소지품을 종류별로 묶는다. 소지품 순서를 지킨다.
##
## 돌려주는 각 항목은 `{"key", "id"(대표 행 uuid), "item"(대표 행), "count"(보유 수), "max"}` 다.
## `max` 는 보유 수와 `MAX_PER_KIND` 가운데 작은 값이다.
static func kinds(items: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var index_of: Dictionary = {}
	for value: Variant in items:
		var item: Dictionary = Protocol.as_dict(value)
		if not Protocol.as_bool(item.get("offerable")):
			continue
		var id := Protocol.as_string(item.get("id"))
		if id.is_empty():
			continue
		var key := kind_key(item)
		var count := Items.stack_count(item)
		if index_of.has(key):
			var entry: Dictionary = out[Protocol.as_int(index_of[key])]
			entry["count"] = Protocol.as_int(entry.get("count")) + count
			entry["max"] = mini(Protocol.as_int(entry.get("count")), MAX_PER_KIND)
			continue
		index_of[key] = out.size()
		out.append({"key": key, "id": id, "item": item, "count": count,
			"max": mini(count, MAX_PER_KIND)})
	return out


## 고른 수량(종류 열쇠 → 수량)을 지금 목록에 맞춘다. 없어진 종류와 0 이하는 빼고 상한으로 깎는다.
## 종류가 `MAX_KINDS` 를 넘으면 목록 순서로 앞의 것만 남긴다.
static func clamp_chosen(chosen: Dictionary, kind_list: Array[Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for kind: Dictionary in kind_list:
		var key := Protocol.as_string(kind.get("key"))
		var quantity := mini(Protocol.as_int(chosen.get(key)), Protocol.as_int(kind.get("max")))
		if quantity > 0 and out.size() < MAX_KINDS:
			out[key] = quantity
	return out


## 그 종류의 수량을 더 고를 수 있는가. 이미 고른 종류거나 고른 종류가 상한보다 적으면 참이다.
static func can_choose(chosen: Dictionary, key: String) -> bool:
	return Protocol.as_int(chosen.get(key)) > 0 or chosen.size() < MAX_KINDS


## `offer` params. 고른 것이 없으면 빈 dict 다.
static func params_for(chosen: Dictionary, kind_list: Array[Dictionary]) -> Dictionary:
	var items: Array = []
	var fitted := clamp_chosen(chosen, kind_list)
	for kind: Dictionary in kind_list:
		var key := Protocol.as_string(kind.get("key"))
		if fitted.has(key):
			items.append({"id": Protocol.as_string(kind.get("id")),
				"quantity": Protocol.as_int(fitted[key])})
	return {} if items.is_empty() else {"items": items}
