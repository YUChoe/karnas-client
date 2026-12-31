extends TestCase

## 미리 구운 NPC 그림(item 174): 데이터(`npc_looks.json`)·구운 그림·경로 표가 서로 맞는지, 그림 열쇠 → 그림 → 방·전투에서
## NPC 로 그려지는지(플레이어 표시가 붙지 않는지)를 본다. 3D 로 굽는 것은 시험하지 않는다(굽기는 창이 필요하다).

const BRAN := "npc/sergeant_bran"


func before_each() -> void:
	NpcLooks.use_data({})


func after_each() -> void:
	NpcLooks.use_data({})


static func _monster(sprite: String) -> Dictionary:
	return {"id": "n1", "kind": "monster", "disposition": "friendly", "sprite": sprite,
		"sprite_template": "monster/template_no_art"}


func test_데이터가_맞다() -> void:
	assert_eq(NpcLooks.errors(), [] as Array[String])
	assert_true(NpcLooks.keys().size() >= 5, "1단계 5명")


func test_모르는_값과_역할은_잡힌다() -> void:
	NpcLooks.use_data({
		"roles": {"r": {"look": {"body": "body_1"}, "gear": {"hat": "metal"}}},
		"sprites": {"npc/x": {"role": "none", "look": {"hair": "hair_nope"}}, "Bad Key": {"role": "r"}},
	})
	var text := "\n".join(NpcLooks.errors())
	assert_contains(text, "외형 키 hair 가 없다")
	assert_contains(text, "모르는 장비 칸 hat")
	assert_contains(text, "없는 역할 none")
	assert_contains(text, "hair 에 없는 값 hair_nope")
	assert_contains(text, "그림 열쇠 형식: Bad Key")


func test_NPC_외형은_역할_위에_덮어쓴다() -> void:
	var bran := NpcLooks.look_of(BRAN)
	var soldier: Dictionary = Protocol.as_dict(Protocol.as_dict(NpcLooks.data()["roles"])["soldier"])
	var base := Looks.normalize(soldier["look"])
	assert_eq(bran["torso"], base["torso"], "덮지 않은 키는 역할 그대로")
	assert_eq(bran["hair"], "hair_crop", "덮은 키")
	assert_eq(bran.size(), Looks.KEYS.size(), "13키")
	assert_eq(NpcLooks.look_of("npc/general_store_nell")["body"], "body_2")


func test_장비_외형은_NPC_값이_역할_값을_통째로_바꾼다() -> void:
	assert_eq(NpcLooks.gear_of(BRAN), {}, "역할 soldier 는 장비 없음")
	assert_eq(NpcLooks.gear_of("npc/sentry_rolf"), {"head": "metal"})
	assert_eq(NpcLooks.gear_of("npc/knight_lieutenant"), {"chest": "metal"}, "역할의 장비")
	var figure := NpcLooks.figure_of("npc/sentry_rolf")
	assert_true(Protocol.as_dict(figure.get("gear")).has("head"), "투구 색")


func test_구운_그림과_경로_표는_데이터와_같다() -> void:
	var expected: Dictionary = {}
	for key: String in NpcLooks.keys():
		expected[key] = NpcLooks.path_of(key)
	assert_eq(NpcSheetPaths.PATHS, expected, "도구를 다시 돌려 경로 표를 새로 쓴다(docs/npc-art.md)")
	assert_eq(EntitySprites.PATHS, expected)


func test_구운_그림은_짜임대로_모든_칸에_그림이_있다() -> void:
	for key: String in NpcLooks.keys():
		var path := NpcLooks.path_of(key)
		assert_true(ResourceLoader.exists(path), "%s 없음. 도구로 구워야 한다" % path)
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		assert_true(image != null, path)
		if image == null:
			continue
		assert_eq(image.get_size(), NpcSheet.sheet_size(), "%s 크기(굽기 규격이 바뀌면 다시 굽는다)" % path)
		for set_name: String in NpcSheet.SETS:
			for row: int in NpcSheet.row_count(set_name):
				for frame: int in NpcSheet.FRAMES:
					var region := Rect2i(NpcSheet.region_of(set_name, row, frame))
					assert_true(_painted(image, region), "%s %s 줄 %d 장 %d 가 비었다" % [key, set_name, row, frame])


func test_NPC_마다_얼굴_초상이_있다() -> void:
	for key: String in NpcLooks.keys():
		var path := NpcLooks.face_path_of(key)
		assert_true(ResourceLoader.exists(path), "%s 없음. 도구로 구워야 한다" % path)
		var texture := load(path) as Texture2D
		assert_eq(Vector2i(texture.get_size()), Look3DBaker.cell_size(Look3DBaker.FACE), path)


func test_칸은_겹치지_않고_그림_안이다() -> void:
	var size := Rect2(Vector2.ZERO, Vector2(NpcSheet.sheet_size()))
	var seen: Array[Rect2] = []
	for set_name: String in NpcSheet.SETS:
		for row: int in NpcSheet.row_count(set_name):
			for frame: int in NpcSheet.FRAMES:
				var region := NpcSheet.region_of(set_name, row, frame)
				assert_true(size.encloses(region), "%s %d %d" % [set_name, row, frame])
				for other: Rect2 in seen:
					assert_false(other.intersects(region), "%s %d %d" % [set_name, row, frame])
				seen.append(region)
	assert_eq(NpcSheet.row_count(Look3DBaker.ROOM), 4, "방은 대각선 4줄")
	assert_eq(NpcSheet.row_count(Look3DBaker.COMBAT), 2, "전투는 남동·남서")
	assert_eq(NpcSheet.FRAMES, Look3DBaker.columns_of(Look3DBaker.ROOM, "idle").y, "서기 장 수는 플레이어와 같다")


func test_서기_장은_시계로_바뀌고_엔티티마다_어긋난다() -> void:
	assert_eq(NpcSheet.frame_of(0.0, 0.0), 0)
	assert_eq(NpcSheet.frame_of(NpcSheet.SECONDS * 0.6, 0.0), 1)
	assert_eq(NpcSheet.frame_of(NpcSheet.SECONDS, 0.0), 0, "한 바퀴")
	assert_eq(NpcSheet.frame_of(0.0, 0.6), 1, "어긋남")


func test_그림_열쇠가_표에_있으면_구운_그림을_쓴다() -> void:
	var rolf := _monster("npc/sentry_rolf")
	assert_eq(EntitySprites.resolve(rolf), "npc/sentry_rolf")
	assert_true(EntitySprites.is_sheet(rolf))
	# 그림이 없는 이름 있는 NPC 와 무명 몬스터는 지금 도형이다
	assert_false(EntitySprites.is_sheet(_monster("npc/nobody_yet")))
	assert_false(EntitySprites.is_sheet(_monster("monster/template_small_rat")))
	assert_false(EntitySprites.is_sheet({"kind": "player", "sprite": "default/player"}))
	assert_false(EntitySprites.is_sheet({"kind": "object", "sprite": BRAN}), "몬스터만")


func test_그림은_붙잡아_둔다() -> void:
	# 붙잡지 않으면 그리는 쪽이 손을 놓을 때 그림이 풀려 전투 무대에 흰 칸이 그려진다
	var first := EntitySprites.texture_of(BRAN)
	assert_true(first != null)
	assert_true(EntitySprites.texture_of(BRAN) == first, "같은 그림을 다시 준다")


func test_방에서_NPC_는_플레이어_표시가_붙지_않는다() -> void:
	var entity := _monster(BRAN)
	entity["look"] = NpcLooks.look_of(BRAN)
	var actor := RoomActors.build(entity, Vector2i(3, 3), EntityGroups.PEOPLE, 0, null)
	assert_true(Protocol.as_bool(actor["sheet"]), "구운 그림")
	assert_true(Protocol.as_dict(actor["figure"]).is_empty(), "3D 외형 인물이 아니다")
	assert_eq(RoomActors.ring_of(actor), null, "파란 발밑 고리 없음")
	assert_eq(actor["colour"], null, "플레이어 이름표 색 없음")
	assert_eq(RoomActors.height_of(actor), Look3DSprites.HEIGHT, "이름표 높이는 플레이어와 같다")
	var plain := RoomActors.build(_monster("npc/nobody_yet"), Vector2i(3, 3), EntityGroups.PEOPLE, 0, null)
	assert_false(Protocol.as_bool(plain["sheet"]), "그림 없는 NPC 는 도형")
	assert_eq(plain["shape"], EntitySprites.SHAPE_PERSON)


func test_구운_그림은_방_칸_크기로_그려진다() -> void:
	# 키는 플레이어와 같다: 그림 한 칸이 3D 외형 한 칸과 같은 화면 크기(72x96, 키 1.0 = 60px)
	assert_eq(Look3DSprites.SIZE, Vector2(72, 96))
	assert_eq(Vector2(NpcSheet.cell_of(Look3DBaker.ROOM)) / Look3DSprites.SIZE, Vector2(1.5, 1.5), "방은 1.5배로 굽는다")
	assert_eq(Vector2(NpcSheet.cell_of(Look3DBaker.COMBAT)) / Look3DSprites.SIZE, Vector2(2, 2), "전투는 2배")
	assert_eq(PropScales.CHARACTER_PX, 60.0)


const TEMPLATES: Array[String] = [
	"town_guard", "square_guard", "fort_soldier", "light_armored_guard", "mercenary", "heavy_armored_guard",
	"town_merchant", "crypt_keeper", "refugee", "harbor_guide", "fort_worker",
]


func test_무명_템플릿_11종이_모두_그림이_있고_서로_다르다() -> void:
	var seen: Dictionary = {}
	for id: String in TEMPLATES:
		var key := "monster/template_%s" % id
		assert_true(NpcLooks.keys().has(key), "%s 열쇠" % key)
		var entity := {"id": "t", "kind": "monster", "disposition": "neutral", "sprite": key}
		assert_true(EntitySprites.is_sheet(entity), "%s 구운 그림" % key)
		var signature := JSON.stringify([NpcLooks.look_of(key), NpcLooks.gear_of(key)])
		assert_false(seen.has(signature), "%s 가 %s 와 같은 모습" % [key, seen.get(signature)])
		seen[signature] = key
	assert_eq(TEMPLATES.size(), 11)


func test_걷는_그림은_대각선_네_방향_줄이_다_있다() -> void:
	# 몹 칸 걷기(ExitWalks)는 걸음 방향의 줄로 서기 장을 그린다. 방 묶음은 대각선 4줄이다
	var rows: Dictionary = {}
	for facing: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		rows[Look3DSprites.row_index(Look3DBaker.ROOM, Look3DStudio.diagonal_of(facing))] = true
	assert_eq(rows.size(), 4, "네 방향이 서로 다른 줄")


## 칸에 그려진(투명하지 않은) 점이 충분히 있는가
func _painted(image: Image, region: Rect2i) -> bool:
	var count := 0
	for y: int in range(region.position.y, region.end.y, 2):
		for x: int in range(region.position.x, region.end.x, 2):
			if image.get_pixel(x, y).a > 0.5:
				count += 1
	return count > 100