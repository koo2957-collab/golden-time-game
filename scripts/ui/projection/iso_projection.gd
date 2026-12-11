class_name IsoProjection
extends ViewProjection
## 입체 화면 (45° 돌려 약 50° 내려다보는 정사영). 셀의 +x는 화면 오른쪽 아래, +y는 왼쪽 아래로 간다.
## 바닥 비율(HALF_H/HALF_W = sin 50°)과 높이 비율(PX_PER_M = 1m 바닥 길이 × cos 50°)을 같은 카메라로 맞춰
## 사람·차량·벽이 실제 비율로 보인다 (참고 화면: 약 50° 부감의 3/4 시점).
## 화면 아래쪽(돌린 좌표의 x + y가 큰 쪽)이 보는 사람에게 가깝다.
## 외부 화면 돌리기 (2026-12-11 사용자 결정): turn 0~3 = 90°씩. 칸 좌표를 pivot(건물 가운데) 둘레로 돌린 뒤 같은 정사영으로 그린다.
##   turn 0 = 남·동 면이 보임(기본), 1 = 동·북, 2 = 북·서, 3 = 서·남. 내부 화면은 늘 0

## 셀 마름모의 가로·세로 절반 (px)
const HALF_W := 28.0
const HALF_H := 21.0
## 높이 1m의 화면 길이 (px)
const PX_PER_M := 51.0

## 화면 방향 (0~3) — 셀 좌표를 +90°(x,y → -y,x)씩 돌린다
var turn := 0
## 돌리는 중심 (칸, 정수 — 칸이 칸에 맞게 돌아간다)
var pivot := Vector2.ZERO


func _init() -> void:
	pick_height_m = 0.9
	pick_radius_px = 18.0


## 셀 좌표 → 화면 방향으로 돌린 셀 좌표
func view_cell(p: Vector2) -> Vector2:
	if turn == 0:
		return p
	return pivot + view_vec(p - pivot)


## 돌린 셀 좌표 → 원래 셀 좌표
func world_cell(q: Vector2) -> Vector2:
	if turn == 0:
		return q
	return pivot + _rot(q - pivot, 4 - turn)


## 방향(벡터)만 돌린다
func view_vec(v: Vector2) -> Vector2:
	return _rot(v, turn)


static func _rot(v: Vector2, k: int) -> Vector2:
	match posmod(k, 4):
		1: return Vector2(-v.y, v.x)
		2: return -v
		3: return Vector2(v.y, -v.x)
	return v


## 그리는 깊이 (클수록 보는 사람에게 가깝다)
func depth(p: Vector2) -> float:
	var q := view_cell(p)
	return q.x + q.y


## 바깥쪽 방향이 n 인 면이 보는 쪽(앞)인가
func front(n: Vector2) -> bool:
	var v := view_vec(n)
	return v.x + v.y > 0.01


func to_screen(cell_pos: Vector2, height_m := 0.0) -> Vector2:
	var p := view_cell(cell_pos)
	return Vector2((p.x - p.y) * HALF_W, (p.x + p.y) * HALF_H - height_m * PX_PER_M)


func to_cell_at(world_pos: Vector2, height_m: float) -> Vector2:
	return to_cell(world_pos + Vector2(0, height_m * PX_PER_M))


func to_cell(world_pos: Vector2) -> Vector2:
	var a := world_pos.x / HALF_W
	var b := world_pos.y / HALF_H
	return world_cell(Vector2((a + b) * 0.5, (b - a) * 0.5))
