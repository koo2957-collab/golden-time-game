class_name Vehicle
extends RefCounted
## 소방 차량 (펌프차·물탱크차). 위치는 차량 중심의 셀 좌표이다.
## 제자리에서 돌지 않는다: 차체 방향(heading) 그대로 전진·후진만 한다.
## 회전반경을 고려한 방향 전환은 교차로가 있는 지도에서 추가한다 (M8).

var id := 0
var type := ""
var short_name := ""
var squad_id := 0
var color := Color.WHITE

var pos := Vector2.ZERO
var prev_pos := Vector2.ZERO
var level := 1
## 차량 앞쪽 방향 (셀 좌표계 단위 벡터)
var heading := Vector2.RIGHT
## 이동 목표 (차체 축 위의 점)
var goal := Vector2.ZERO
var moving := false
var reversing := false
var speed_cells := 10.0
## 후진 속도 (칸/초, data reverse_mps)
var reverse_cells := 3.0
## 남은 경유점 (차로 바꾸기 — 2026-12-10): goal 에 닿으면 다음 점으로. 마지막 점에 닿으면 end_heading 을 본다
var waypoints: Array[Vector2] = []
var end_heading := Vector2.ZERO

## 차체 크기 (셀)
var length_cells := 14.0
var width_cells := 4.8
var height_m := 3.0

var tank_l := 0.0
var tank_capacity := 0.0
var nozzle_lpm := 0.0
## 65mm 관창(외부 방수) 방수량 (기획안 5-4)
var nozzle_65_lpm := 0.0
var transfer_lpm := 0.0
## 중계 송수량 (펌프차 → 펌프차, L/분). 0 이면 중계하지 않는다 (2026-11-30)
var relay_lpm := 0.0
var hose_max_cells := 0.0
## 실린 송풍기 수 (data ppv_fans) / 지금 남은 수 (2026-12-08)
var fans_max := 0
var fans := 0

## 연결된 소화전 / 급수 중인 펌프차 (-1: 없음)
var hydrant := -1
var supply_to := -1
## 지난 틱에 급수로 실제로 보낸·받은 물 (L/분, 화면의 급수 수관 물결 — 2026-12-22)
var supply_out_lpm := 0.0
var hydrant_in_lpm := 0.0
## 이동이 끝나면 연결할 대상
var pending_hydrant := -1
var pending_supply := -1
var tank_empty_logged := false
## 운전원 작업 (기획안 6-1 현장 작업 시간): {kind: hydrant|supply|fdc, label, remain, total, target, people}. 비어 있으면 없음
var work: Dictionary = {}
## 운전원 (기관원) 계급. 차량 명령은 운전원에게 내리는 지시다. 이름은 두지 않는다 (2026-12-11)
var driver_rank := ""
## 환자 이송 등으로 현장을 떠나 있음 (화면·선택에서 빠진다)
var away := false
## 편성의 spawn 이 "auto": 시나리오를 읽을 때 건물에 가장 가까운 빈 도로 자리에 세운다 (ResourceSystem — 2026-11-30 구조공작차)
var auto_spot := false
## 자리를 자동으로 정하는 차량인가 (선착 배치를 고르면 아직 오지 않은 차의 자리를 다시 정한다)
var auto_home := false


func driver_label() -> String:
	return "운전원"


func display_name(squad_name: String) -> String:
	return "%s %s" % [squad_name, type]


## 굴절차 제원 (P9): 작업 높이·수평 거리(m), 전개 시간·바스켓 속도·태우기(초), 방수포 물을 받는 펌프차 거리(m). reach_m 0이면 굴절차 아님
var reach_m := 0.0
var outreach_m := 0.0
var deploy_s := 0.0
var basket_mps := 0.5
var basket_load_s := 30.0
var feed_m := 40.0


func is_aerial() -> bool:
	return reach_m > 0.0


func is_pump() -> bool:
	return nozzle_lpm > 0.0


## 운전원이 급수·송풍기 일을 하는 중인가 (일을 마치고 차로 걸어 돌아오는 '복귀'는 빼고 — 2026-12-10)
func on_job() -> bool:
	return not work.is_empty() and not str(work.get("kind", "")).ends_with("_return")


func is_moving() -> bool:
	return moving


func cell() -> Vector2i:
	return Vector2i(floori(pos.x), floori(pos.y))


## 차체 축 방향으로 distance(셀)만큼 이동을 시작한다. 음수면 후진.
func drive(distance: float) -> void:
	waypoints.clear()
	end_heading = Vector2.ZERO
	goal = pos + heading * distance
	reversing = distance < 0.0
	moving = absf(distance) > 0.001


## 점들을 차례로 앞으로 달린다 (차로 바꾸기 — 2026-12-10). 구간마다 차체가 그 구간 쪽을 보고, 다 오면 p_end_heading 을 본다
func drive_route(points: Array[Vector2], p_end_heading: Vector2) -> void:
	waypoints = points.duplicate()
	end_heading = p_end_heading
	reversing = false
	_next_waypoint()


func _next_waypoint() -> void:
	goal = waypoints.pop_front()
	var d := goal - pos
	if d.length() > 0.001:
		heading = d.normalized()
	moving = true


## 지금 가는 마지막 자리 (경유점이 남았으면 마지막 경유점)
func final_goal() -> Vector2:
	return waypoints[-1] if not waypoints.is_empty() else goal


func step(dt: float) -> void:
	prev_pos = pos
	if not moving:
		return
	var speed := reverse_cells if reversing else speed_cells
	var left := speed * dt
	while true:
		var d := pos.distance_to(goal)
		if d > left:
			pos = pos.move_toward(goal, left)
			return
		pos = goal
		left -= d
		if waypoints.is_empty():
			break
		_next_waypoint()
	moving = false
	reversing = false
	if end_heading != Vector2.ZERO:
		heading = end_heading
		end_heading = Vector2.ZERO


## 차체 바닥의 네 모서리 (셀 좌표). 뒤-왼, 앞-왼, 앞-오, 뒤-오 순서.
func footprint(at: Vector2 = pos) -> PackedVector2Array:
	var f := heading * length_cells * 0.5
	var s := Vector2(-heading.y, heading.x) * width_cells * 0.5
	return PackedVector2Array([at - f - s, at + f - s, at + f + s, at - f + s])


## 차 후면 가운데에서 behind(셀)만큼 뒤, 옆으로 across(셀, 진행 방향의 오른쪽이 +)만큼 비킨 점.
## 펌프차는 후면 셔터 안에 동작 패널·방수구·보수구가 있다 (2026-11-21 사용자·현직 소방관) — 호스는 여기서 나오고 들어간다
func rear_point(behind: float = 0.0, across: float = 0.0, at: Vector2 = pos) -> Vector2:
	return at - heading * (length_cells * 0.5 + behind) + Vector2(-heading.y, heading.x) * across


func contains(p: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(p, footprint())


## 차체 바깥 둘레까지의 거리 (안에 있으면 0)
func distance_to_body(p: Vector2) -> float:
	if contains(p):
		return 0.0
	return p.distance_to(closest_body_point(p))


## p에서 가장 가까운 차체 둘레 위의 점
func closest_body_point(p: Vector2, at: Vector2 = pos) -> Vector2:
	var fp := footprint(at)
	var best := fp[0]
	for k in 4:
		var q := Geometry2D.get_closest_point_to_segment(p, fp[k], fp[(k + 1) % 4])
		if p.distance_squared_to(q) < p.distance_squared_to(best):
			best = q
	return best
