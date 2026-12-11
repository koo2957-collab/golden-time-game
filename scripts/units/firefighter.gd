class_name Firefighter
extends RefCounted
## 대원 한 명. 위치는 셀 단위 좌표(셀 중심 = 정수 + 0.5)이다.

var id := 0
var name := ""
var rank := ""
var role := ""
var squad_id := 0
var crew_id := 0
## 팀장 (분대 지휘관): 분대원 옆에서 통솔하고 무전·질문 카드의 주인이 된다 (2026-11-16 결정, 편성 파일 officer)
var officer := false

var pos := Vector2.ZERO
var level := 1
## 직전 틱의 위치 (화면 보간용)
var prev_pos := Vector2.ZERO
var prev_level := 1
var path: Array[Vector3i] = []
## 계단 오르내리기 (2026-12-10 사용자 결정 — 층을 바꾸는 데 시간이 0이라 1층에서 5층으로 순간이동했다):
## climb_to = 지금 오르내리는 쪽 층 (NO_CLIMB 이면 아님), climb_left_s·climb_total_s = 남은·전체 시간(보통 걸음 기준 초)
const NO_CLIMB := -9999
var climb_to := NO_CLIMB
var climb_from := NO_CLIMB
var climb_left_s := 0.0
var climb_total_s := 0.0
## 이동 속도 배율 (수관을 끌면 느려지는 등)
var speed_factor := 1.0
## 자세 (연기층이 내려오면 낮은 자세: 느려지고 시선이 낮아진다)
var crouched := false
var crouch_factor := 1.0
## 임무에 따른 이동 속도 (건물 안 인명검색: 낮은 자세로 벽을 따라 — CrewConditionSystem, 2026-11-30). 낮은 자세와 겹치면 더 느린 쪽
var task_factor := 1.0
## 지금까지 걸은 거리 (칸, 같은 층 이동만) — 화면이 걷는 그림의 장을 걸은 거리에 맞춘다 (발이 미끄러지지 않게, 2026-11-30)
var walked_cells := 0.0
## 요구조자·쓰러진 대원을 업고 있으면 느려진다
var carry_factor := 1.0

## 공기호흡기 잔량 / 용량 (L)
var air_l := 2040.0
var air_capacity := 2040.0
## 열 스트레스 (0~1, 1이면 행동 불능)
var heat_stress := 0.0
## 지금 받는 복사열 (kW/㎡)
var heat_flux := 0.0
## 행동 불능 (공기 소진·열 스트레스 한계)
var incapacitated := false
## 개성 (data/units/traits.json): 공기 소모·걷는 속도·열 스트레스 배율
var traits: Array[String] = []
var air_factor := 1.0
var trait_speed := 1.0
var heat_factor := 1.0
## 구급차에 타고 현장을 떠나 있음 (화면·선택에서 빠진다)
var aboard := false
var air_alarm_logged := false
## 출구까지 필요 공기(ℓ) — 건물 안에서만 계산 (R9)
var exit_air_l := 0.0
## 성장 단계 (신임·일반·숙련·고참, R12). 빈 문자열이면 성장 기록 없음
var grade := ""
## "퇴각 건의"를 보고했는가 (밖에 나오면 다시 false)
var exit_air_logged := false
## 공기호흡기 교체 진행 시간 (초)
var swap_timer := 0.0


func air_ratio() -> float:
	return air_l / air_capacity if air_capacity > 0.0 else 0.0


## 공기호흡기 충전 압력 (bar, firefighter.json scba_bar) — 화면·무전은 잔량을 퍼센트가 아니라 bar로 말한다 (2026-12-11 사용자 결정)
static var full_bar := 300.0
## 탈출 경보 압력 비율 (scba_alarm_ratio = 55bar / 300bar, 소방전술 화재1 최소 탈출압력)
static var alarm_ratio := 0.183


## 남은 압력 (bar)
func air_bar() -> int:
	return roundi(air_ratio() * full_bar)


## 잔량 비율 → "215bar"
static func bar_text(ratio: float) -> String:
	return "%dbar" % roundi(clampf(ratio, 0.0, 1.0) * full_bar)


## 건물 안에서 공기호흡기로 숨 쉬는 중인가 (CrewConditionSystem 이 매 틱 정한다 — 경보 호루라기는 이때만)
var on_air := false


## 탈출 경보 압력(55bar) 아래인가
func air_alarmed() -> bool:
	return air_ratio() < alarm_ratio


func cell3() -> Vector3i:
	return Vector3i(floori(pos.x), floori(pos.y), level)


func is_moving() -> bool:
	return not path.is_empty()


func set_path(p_path: Array[Vector3i]) -> void:
	path = p_path.duplicate()
	_keep_climb()


## 오르내리는 중에 길을 다시 받았다: 새 길도 지금 칸에서 같은 층으로 오르내리면 이어서 (다른 시스템이 길을 다시 잡아도 처음부터 다시 오르지 않게),
## 아니면 오르기를 그만둔다
func _keep_climb() -> void:
	if not climbing():
		return
	var here := Vector2i(floori(pos.x), floori(pos.y))
	var i := 0
	while i < path.size() and path[i].z == level and Vector2i(path[i].x, path[i].y) == here:
		i += 1
	if i < path.size() and path[i].z == climb_to:
		if i > 0:
			path = path.slice(i)
	else:
		_stop_climb()


func climbing() -> bool:
	return climb_to != NO_CLIMB


## 계단을 오르내린 정도 0~1 (오르내리지 않으면 0)
func climb_progress() -> float:
	if not climbing() or climb_total_s <= 0.0:
		return 0.0
	return clampf(1.0 - climb_left_s / climb_total_s, 0.0, 1.0)


func _stop_climb() -> void:
	climb_to = NO_CLIMB
	climb_from = NO_CLIMB
	climb_left_s = 0.0
	climb_total_s = 0.0


## 한 틱 동안 경로를 따라 이동한다. 경로의 층이 바뀌는 지점(계단)에서는 층을 전환한다.
## corner_cut: 다음 칸이 같은 층이면 칸 중심을 이만큼 앞두고 다음 칸으로 방향을 튼다 (모서리 둥글게, 2026-12-08)
## stair_s(from, to) -> 초: 계단으로 그 층까지 가는 보통 걸음 기준 시간. 없으면 층을 바로 바꾼다 (예전 방식)
func step(dt: float, speed_cells: float, corner_cut := 0.0, stair_s := Callable()) -> void:
	prev_pos = pos
	prev_level = level
	if incapacitated:
		path.clear()
		_stop_climb()
		return
	_keep_climb()
	var budget := speed_cells * speed_factor * trait_speed * minf(crouch_factor, task_factor) * carry_factor * dt
	while budget > 0.0 and not path.is_empty():
		var wp := path[0]
		if wp.z != level:
			if stair_s.is_valid() and speed_cells > 0.0:
				if climb_to != wp.z:
					climb_to = wp.z
					climb_from = level
					climb_total_s = maxf(0.0, float(stair_s.call(level, wp.z)))
					climb_left_s = climb_total_s
				# 남은 걸음(칸)을 보통 걸음 초로 바꿔 계단 시간을 쓴다 — 호스·낮은 자세·운반 배수가 그대로 곱해진다
				var secs := budget / speed_cells
				if secs < climb_left_s:
					climb_left_s -= secs
					# 계단을 걷는 다리 그림이 넘어가게 (걸은 거리로 장을 고른다)
					walked_cells += budget
					budget = 0.0
					break
				walked_cells += climb_left_s * speed_cells
				budget -= climb_left_s * speed_cells
				_stop_climb()
			level = wp.z
			path.pop_front()
			continue
		var target := Vector2(wp.x + 0.5, wp.y + 0.5)
		var d := pos.distance_to(target)
		if corner_cut > 0.0 and d <= corner_cut and path.size() >= 2 and path[1].z == level:
			path.pop_front()
			continue
		if d <= budget:
			pos = target
			budget -= d
			path.pop_front()
		else:
			pos += (target - pos) / d * budget
			budget = 0.0
	if level == prev_level:
		walked_cells += pos.distance_to(prev_pos)
