extends TestCase

## 외형 굽기 묶음(`Look3DBaker`), 장 고르기(`Look3DSprites`), 굽기 캐시(`Look3DBakeCache`).

const MANIFEST := {
	"format": 1, "rev": "test-bake", "rig": "rig.glb",
	"anims": {"idle": "Idle_Loop", "walk": "Walk_Loop"},
	"parts": {"body_1": {"body_1": []}},
}


func before_each() -> void:
	Look3DAssets.use_manifest(MANIFEST.duplicate(true))


func test_묶음의_역할_칸() -> void:
	assert_eq(Look3DBaker.columns_of(Look3DBaker.ROOM, "walk"), Vector2i(0, 6))
	assert_eq(Look3DBaker.columns_of(Look3DBaker.ROOM, "idle"), Vector2i(6, 2))
	assert_eq(Look3DBaker.columns_of(Look3DBaker.ROOM, "rest"), Vector2i(8, 1))
	assert_eq(Look3DBaker.columns_of(Look3DBaker.ROOM, "attack"), Vector2i(-1, 0), "방은 전투 동작을 굽지 않는다")
	assert_eq(Look3DBaker.column_count(Look3DBaker.ROOM), 9)
	assert_eq(Look3DBaker.columns_of(Look3DBaker.COMBAT, "death"), Vector2i(9, 2), "쓰러짐은 양옆 빈 칸")
	assert_eq(Look3DBaker.pad_of(Look3DBaker.COMBAT, "death"), 1)
	assert_eq(Look3DBaker.pad_of(Look3DBaker.COMBAT, "attack"), 0)
	assert_eq(Look3DBaker.column_count(Look3DBaker.COMBAT), 14)


func test_굽는_순간() -> void:
	assert_eq(Look3DBaker.sample_t("walk", 3, 6), 0.5)
	assert_eq(Look3DBaker.sample_t("attack", 0, 4), 0.125)
	assert_eq(Look3DBaker.sample_t("death", 1, 2), 1.0, "쓰러짐 마지막 장은 끝 자세")


func test_반복_장면은_시계로_돈다() -> void:
	var walk: float = Look3DSprites.SECONDS["walk"]
	assert_eq(Look3DSprites.column_of(Look3DBaker.ROOM, "walk", 0.0, 0.0), 0)
	assert_eq(Look3DSprites.column_of(Look3DBaker.ROOM, "walk", 0.0, walk * 0.5), 3)
	assert_eq(Look3DSprites.column_of(Look3DBaker.ROOM, "walk", 0.0, walk * 1.0), 0)
	assert_eq(Look3DSprites.column_of(Look3DBaker.ROOM, "idle", 0.0, 0.0), 6)


func test_일회_동작은_마지막_장에_멈춘다() -> void:
	var attack: float = Look3DSprites.SECONDS["attack"]
	assert_eq(Look3DSprites.column_of(Look3DBaker.COMBAT, "attack", 0.0, 9.0), 2)
	assert_eq(Look3DSprites.column_of(Look3DBaker.COMBAT, "attack", attack * 0.99, 9.0), 5)
	assert_eq(Look3DSprites.column_of(Look3DBaker.COMBAT, "attack", attack * 5.0, 9.0), 5)
	assert_eq(Look3DSprites.column_of(Look3DBaker.COMBAT, "death", 0.0, 0.0), 9)
	assert_eq(Look3DSprites.column_of(Look3DBaker.COMBAT, "death", 10.0, 0.0), 12, "쓰러짐 둘째 장은 세 칸 뒤")


func test_묶음에_없는_역할은_서기로() -> void:
	assert_eq(Look3DSprites.column_of(Look3DBaker.ROOM, "hit", 0.0, 0.0), 6)


func test_전투는_앞을_보이는_두_방향만() -> void:
	assert_eq(Look3DSprites.row_index(Look3DBaker.COMBAT, Look3DStudio.SOUTH_EAST), 0)
	assert_eq(Look3DSprites.row_index(Look3DBaker.COMBAT, Look3DStudio.SOUTH_WEST), 1)
	assert_eq(Look3DSprites.row_index(Look3DBaker.COMBAT, Look3DStudio.NORTH_WEST), 1)
	assert_eq(Look3DSprites.row_index(Look3DBaker.COMBAT, Look3DStudio.NORTH_EAST), 0)
	assert_eq(Look3DSprites.row_index(Look3DBaker.ROOM, Look3DStudio.NORTH_WEST), 2)


func test_걸음_방향은_가까운_대각선() -> void:
	assert_eq(Look3DStudio.diagonal_of(Vector2(1, 0.5)), Look3DStudio.SOUTH_EAST)
	assert_eq(Look3DStudio.diagonal_of(Vector2(-1, 0.5)), Look3DStudio.SOUTH_WEST)
	assert_eq(Look3DStudio.diagonal_of(Vector2(-1, -0.5)), Look3DStudio.NORTH_WEST)
	assert_eq(Look3DStudio.diagonal_of(Vector2(1, -0.5)), Look3DStudio.NORTH_EAST)
	assert_eq(Look3DStudio.diagonal_of(Vector2.ZERO), Look3DStudio.SOUTH_WEST, "방향이 없으면 기본(남서)")


func test_캐시는_줄_그림을_그대로_돌려준다() -> void:
	var key := "test#cache-roundtrip"
	var a := Image.create(4, 2, false, Image.FORMAT_RGBA8)
	a.fill(Color(1, 0, 0, 1))
	var b := Image.create(4, 2, false, Image.FORMAT_RGBA8)
	b.set_pixel(1, 1, Color(0, 1, 0, 0.5))
	assert_true(Look3DBakeCache.save_rows(key, [a, b]))
	var rows := Look3DBakeCache.load_rows(key, 2)
	assert_eq(rows.size(), 2)
	assert_eq(rows[0].get_pixel(3, 1), Color(1, 0, 0, 1))
	assert_eq(rows[1].get_data(), b.get_data())
	assert_eq(Look3DBakeCache.load_rows(key, 4).size(), 0, "줄 수가 다르면 쓰지 않는다")
	DirAccess.remove_absolute(Look3DBakeCache.path_of(key))


func test_자산_판이_바뀌면_캐시_폴더가_바뀐다() -> void:
	var before := Look3DBakeCache.folder()
	var changed := MANIFEST.duplicate(true)
	changed["rev"] = "test-bake-2"
	Look3DAssets.use_manifest(changed)
	assert_ne(Look3DBakeCache.folder(), before)


func test_방_묶음은_1_5배_전투_묶음은_2배로_굽는다() -> void:
	assert_eq(Look3DBaker.cell_size(Look3DBaker.ROOM), Vector2i(108, 144))
	assert_eq(Look3DBaker.cell_size(Look3DBaker.COMBAT), Look3DStudio.CELL)


func test_다른_화면이_구워_둔_묶음을_빌리고_버리면_없어진다() -> void:
	# item 271. 전투 묶음을 굽는 동안 방 묶음으로 서 있는다. 굽기를 걸지는 않는다
	var spec := {"key": "borrow"}
	var room := Look3DBaker.new()
	room.rows_of(Look3DBaker.ROOM, spec)
	assert_eq(Look3DBaker.baked_rows(Look3DBaker.ROOM, spec).size(), 0, "굽기 전")
	var key := Look3DBaker.key_of(Look3DBaker.ROOM, spec)
	var rows: Array[Texture2D] = [IconSheet.blank()]
	room._finish(key, rows)
	assert_eq(Look3DBaker.baked_rows(Look3DBaker.ROOM, spec), rows)
	assert_eq(Look3DBaker.baked_rows(Look3DBaker.COMBAT, spec).size(), 0)
	room._drop(key)
	assert_eq(Look3DBaker.baked_rows(Look3DBaker.ROOM, spec).size(), 0, "버린 뒤")
	room.free()
