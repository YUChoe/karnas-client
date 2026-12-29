extends RefCounted

## 방 그래프({"x,y": {"north": [x, y]}})에서 가장 짧은 길의 방향 목록을 찾는다. 길이 없으면 빈 목록. `avoid` 방은 지나지 않는다


static func find(graph: Dictionary, start: String, goal: String, avoid: Array) -> Array[String]:
	var back: Dictionary = {start: []}
	var queue: Array[String] = [start]
	while not queue.is_empty():
		var at: String = queue.pop_front()
		if at == goal:
			break
		var exits := Protocol.as_dict(graph.get(at))
		for direction: String in exits:
			var pair := Protocol.as_array(exits[direction])
			var next := "%d,%d" % [Protocol.as_int(pair[0]), Protocol.as_int(pair[1])]
			if back.has(next) or (next in avoid and next != goal):
				continue
			back[next] = [at, direction]
			queue.append(next)
	var steps: Array[String] = []
	var node := goal
	while back.has(node) and node != start:
		var came := Protocol.as_array(back[node])
		steps.push_front(str(came[1]))
		node = str(came[0])
	return steps
