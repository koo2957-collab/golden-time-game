class_name ViewTurn
extends RefCounted
## 외부 화면 돌리기 규칙 (2026-12-11 사용자 결정, data/ui/view_turn.json). 화면을 그리지 않는 순수 계산:
##   turn 0~3 = 셀 좌표를 +90°(x,y → -y,x)씩 돌린 화면 방향 (IsoProjection.turn). 0 = 남·동 면이 보임
##   지휘관이 건물 범위 밖으로 edge_margin_cells 넘게 나간 쪽(남·북·동·서)이 지금 화면에서 안 보이면, 그 쪽이 보이는 가장 가까운 방향으로

const PATH := "res://data/ui/view_turn.json"
const SIDE_NORMAL := {"south": Vector2(0, 1), "east": Vector2(1, 0), "north": Vector2(0, -1), "west": Vector2(-1, 0)}

static var _cfg: Dictionary = {}
## 자동으로 돌리기 (나침반의 '자동' — 처음 값은 data)
static var auto_on := true
static var _auto_read := false


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var d: Variant = JsonData.load_file(PATH)
		_cfg = d if d is Dictionary else {}
	if not _auto_read:
		_auto_read = true
		auto_on = bool(_cfg.get("auto", true))
	return _cfg


static func num(key: String, fallback := 0.0) -> float:
	return float(cfg().get(key, fallback))


## 그 방향(turn)에서 바깥 방향 n 인 면이 보이는가
static func is_front(turn: int, n: Vector2) -> bool:
	var v := IsoProjection._rot(n, turn)
	return v.x + v.y > 0.01


## 지휘관이 건물(rect)의 어느 쪽에 있는가: 범위 밖으로 margin 넘게 나간 쪽 중 가장 많이 나간 쪽. 아니면 ""
static func side_of(rect: Rect2, p: Vector2, margin: float) -> String:
	var out := {"south": p.y - rect.end.y, "north": rect.position.y - p.y, "east": p.x - rect.end.x, "west": rect.position.x - p.x}
	var best := ""
	var far := margin
	for k: String in out:
		if float(out[k]) > far:
			far = float(out[k])
			best = k
	return best


## side 쪽이 보이게 하는 방향: 지금 보이면 그대로, 아니면 한 번(90°) 돌려 보이는 쪽
static func snap(turn: int, side: String) -> int:
	if not SIDE_NORMAL.has(side) or is_front(turn, SIDE_NORMAL[side]):
		return turn
	for step: int in [1, -1]:
		var t := posmod(turn + step, 4)
		if is_front(t, SIDE_NORMAL[side]):
			return t
	return posmod(turn + 2, 4)


## 지금 보이는 면 이름 ("A·B면"). faces = 건물 데이터 {"A": "south", …}
static func visible_faces(faces: Dictionary, turn: int) -> String:
	var names: PackedStringArray = []
	var keys := faces.keys()
	keys.sort()
	for f in keys:
		var side := str(faces[f])
		if SIDE_NORMAL.has(side) and is_front(turn, SIDE_NORMAL[side]):
			names.append(str(f))
	return "%s면" % "·".join(names) if not names.is_empty() else ""


## 북쪽이 화면에서 가리키는 방향 (단위 벡터, 화면 y는 아래가 +)
static func north_screen(turn: int) -> Vector2:
	var v := IsoProjection._rot(Vector2(0, -1), turn)
	return Vector2((v.x - v.y) * IsoProjection.HALF_W, (v.x + v.y) * IsoProjection.HALF_H).normalized()
