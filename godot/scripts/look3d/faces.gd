class_name Faces
extends Node

## 얼굴 초상(머리·어깨) 그림을 주는 한곳. 화면들은 그림이 어디서 오는지 모르고 여기에만 묻는다.
##
## 외형에서 구운 얼굴(`Look3DBaker.FACE`)을 준다. 화면마다 따로 굽지 않게 게임에 하나만 두고, 메모리에 두는 수와
## 오래된 것을 버리는 규칙은 굽기(`Look3DBaker.LIMIT`)와 파일 캐시(`Look3DBakeCache.LIMIT`)를 따른다.

## 어느 얼굴이 다 구워졌거나 그림이 바뀌었다. 화면은 다시 그리면 된다
signal changed()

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


## 그릴 모습(`LookLayers.figure`)의 얼굴. 아직이면 null 이고 굽기를 건다. 3D 자산이 없으면 늘 null 이다
func texture_of(figure: Dictionary) -> Texture2D:
	var rows := baker.rows_of(Look3DBaker.FACE, Look3DParts.resolve(figure))
	return rows[0] if not rows.is_empty() else null
