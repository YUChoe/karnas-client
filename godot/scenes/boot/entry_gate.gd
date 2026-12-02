class_name EntryGate
extends RefCounted

## 로그인 뒤 게임 화면을 여는 시점.
##
## 로그인 성공 뒤 스냅샷 셋과 이 연결의 콘텐츠 동기화가 모두 끝나야 연다. 둘 중
## 늦게 끝나는 쪽에서 `opened` 를 낸다. 자동 로그인이 내려받기와 겹쳐도 대사 없이
## 게임 화면에 들어가지 않게 한다(content-download R4.4).

signal opened

## 로그인 성공 후 게임 화면을 열기 전에 기다리는 스냅샷
const REQUIRED_SNAPSHOTS: Array[String] = [
	Protocol.ROOM_INFO, Protocol.PLAYER_STATE, Protocol.INVENTORY,
]

var _content: ContentSync = null
## 로그인 후 도착한 스냅샷 종류
var _snapshots: Dictionary = {}
var _open := false


func _init(content: ContentSync) -> void:
	_content = content
	_content.finished.connect(func(_ok: bool) -> void: _check())


## 로그인 화면으로 돌아갔거나 새로 인증했다. 스냅샷을 다시 기다린다.
func reset() -> void:
	_snapshots = {}
	_open = false


func is_open() -> bool:
	return _open


## 스냅샷 하나가 왔다. 필요한 셋이 모이면 콘텐츠를 확인한다.
func on_snapshot(kind: String) -> void:
	if _open or not REQUIRED_SNAPSHOTS.has(kind):
		return
	_snapshots[kind] = true
	print("스냅샷 도착: %s" % kind)
	if not _has_snapshots():
		return
	if not _content.is_done():
		print("콘텐츠 동기화를 기다립니다")
		_content.on_snapshots_ready()
	_check()


func _has_snapshots() -> bool:
	for required: String in REQUIRED_SNAPSHOTS:
		if not _snapshots.has(required):
			return false
	return true


func _check() -> void:
	if _open or not _has_snapshots() or not _content.is_done():
		return
	_open = true
	opened.emit()
