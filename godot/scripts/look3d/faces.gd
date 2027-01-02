class_name Faces
extends Node

## 얼굴 초상(머리·어깨) 그림을 주는 한곳. 화면들은 그림이 어디서 오는지 모르고 여기에만 묻는다.
##
## 얼굴(face)은 셋 중 하나다. 빈 dict 면 보일 얼굴이 없다(짐승·사물·외형을 모르는 상대).
##
## - 그릴 모습(`LookLayers.figure`): 외형에서 실행 중에 구운 얼굴(`Look3DBaker.FACE`)
## - `{NPC: 그림 열쇠}`: 도구가 미리 구운 NPC 얼굴(`NpcLooks.face_path_of`)
## - `{PORTRAIT: id}`: 플레이어가 고른 그린 초상화(`Portraits`)
##
## 화면마다 따로 굽지 않게 게임에 하나만 두고, 메모리에 두는 수와
## 오래된 것을 버리는 규칙은 굽기(`Look3DBaker.LIMIT`)와 파일 캐시(`Look3DBakeCache.LIMIT`)를 따른다.

## 어느 얼굴이 다 구워졌거나 그림이 바뀌었다. 화면은 다시 그리면 된다
signal changed()

const NPC := "npc"
const PORTRAIT := "portrait"

static var _shared: Faces = null

var baker := Look3DBaker.new()


static func shared(tree: SceneTree) -> Faces:
	if not is_instance_valid(_shared):
		_shared = Faces.new()
		_shared.name = "Faces"
		# 화면이 준비되는 중에는 루트에 바로 더할 수 없다
		tree.root.add_child.call_deferred(_shared)
	return _shared


func _init() -> void:
	baker.cache_enabled = Look3DSprites.use_cache
	baker.sheet_ready.connect(func(_key: String) -> void: changed.emit())
	add_child(baker)


## 엔티티(방·전투)의 얼굴. NPC 는 방에서 그려지는 그림과 같은 열쇠를 쓴다.
## 든 횃불은 얼굴에 보이지 않으므로 뺀다. 두면 들고 놓을 때마다 열쇠가 갈려 같은 얼굴을 다시 굽는다
static func face_of(entity: Dictionary) -> Dictionary:
	var portrait := Protocol.as_string(entity.get(PORTRAIT))
	if Portraits.has(portrait):
		return {PORTRAIT: portrait}
	if EntitySprites.is_sheet(entity):
		return {NPC: EntitySprites.resolve(entity)}
	var figure := LookLayers.of_entity(entity)
	figure.erase("held")
	return figure


## 얼굴의 그림. 아직이면 null 이고 굽기를 건다. 3D 자산이 없으면 외형의 얼굴은 늘 null 이다
func texture_of(face: Dictionary) -> Texture2D:
	if face.has(PORTRAIT):
		return Portraits.texture(Protocol.as_string(face[PORTRAIT]))
	if face.has(NPC):
		return load(NpcLooks.face_path_of(Protocol.as_string(face[NPC]))) as Texture2D
	var rows := baker.rows_of(Look3DBaker.FACE, Look3DParts.resolve(face))
	return rows[0] if not rows.is_empty() else null
