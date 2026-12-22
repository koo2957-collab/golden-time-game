class_name RescueSystem
extends RefCounted
## 요구조자, 인명검색, 구조(운반).
## - 배치: 시나리오가 정한 방 안의 인명검색 중점지역(침대 옆·창가·출입구·구석) 중 시드로 정한다 (SOP 202-4)
## - 생존: 호흡 높이의 연기(독성)·열 노출량(FED)이 쌓여 1이면 의식 잃음, fed_death면 사망
##   쓰러져 있으면 바닥 가까이(연기층 아래)라 덜 노출되지만, 연기층이 바닥까지 내려오면 급격히 나빠진다
## - 발견: 대원 시야(눈)·열화상카메라·소리(의식 있을 때, 벽 너머 포함)
## - 인명검색: 방의 벽을 따라 지점을 돌며 살핀다. 끝나면 검색 완료 표시 (SOP 202-4.5, 212-2.1)
## - 구조: 2인이 업고 가장 가까운 바깥(지상)으로 나간다 (SOP 203-1.3). 수관을 든 조는 구조할 수 없다

## 요구조자를 업으러 다가갈 때 거리 (셀)
const PICKUP_RANGE := 1.6
## 검색 지점 간격 (셀)
const SEARCH_SPACING := 3
## 나갈 길이 없을 때 다시 찾는 간격 (틱)
const EXIT_RETRY_TICKS := 30

class SearchTask:
	var crew_id := 0
	var room := 0
	var waypoints: Array[Vector2i] = []
	var next := 0
	var level := 1
	## 닿지 못한 지점으로 다시 길을 찾을 틱
	var retry_tick := 0
	## 두 짝 검색 (2026-11-16 결정: 구조대는 분대로 임무를 받고 검색은 2인 1조 두 짝으로):
	## 선두가 방에 들어서면 남은 지점을 둘로 나눠, 첫째 짝(조원 첫째·둘째)은 waypoints를,
	## 둘째 짝(셋째·넷째)은 waypoints2를 반대 방향으로 돈다. 나눴는가 / 둘째 짝의 지점·진행
	var split := false
	var waypoints2: Array[Vector2i] = []
	var next2 := 0
	var retry2 := 0
	var tries2 := 0
	## 길이 없어 건너뛴 검색 지점 수 (둘레 일부를 보지 못했다)
	var missed := 0


class CarryTask:
	var crew_id := 0
	## "victim" 또는 "ff"(쓰러진 대원)
	var kind := "victim"
	var target_id := 0
	var carrying := false
	## 출구로 자동 이동 중인지 (지휘관이 다른 곳으로 보내면 false)
	var auto_exit := true
	var next_exit_try := 0
	## 밖으로 나온 뒤 옮겨 갈 곳 (P10-2 ⓒ, -1 = 아직)
	var dest := Vector2i(-1, -1)
	## 집결지가 없어 입구에서 다시 물을 틱
	var next_ask := 0
	## 분류소·집결지에 닿아 내려놓는 중이면 끝나는 틱 (-1 = 아님, 2026-11-26) · 내려놓는 곳 이름
	var lower_until := -1
	var lower_where := ""
	## 내려놓기를 시작한 틱 (화면이 숙이는 자세를 잠깐만 보이게, 2026-12-19)
	var lower_start := -1
	## 지휘관이 고른 내려놓을 곳 (2026-12-07 사용자: 안전구역이 없으면 계속 업고 있다 — '여기 내려놓기', -1 = 없음)
	var put_cell := Vector2i(-1, -1)
	## 넘겨받으러 오는 구급대 조 (EmsSystem이 정한다, -1 = 없음)
	var ems_crew := -1
	## 쓰러진 대원의 자리를 아직 모를 때 찾아갈 곳들 (마지막 무전 위치 → 그 조가 검색한 방(최근부터) → 그 조의 호스 길, 2026-12-22)
	var seek: Array[Vector3i] = []
	## 찾아갈 곳을 받아 찾는 중인가 (목록이 없으면 곧장 실제 자리로)
	var seeking := false
	## 내려놓은 뒤 그 자리에서 구조자 관찰 (2026-12-19 '내려놓고 관찰')
	var then_observe := false


var fire: FireSim
## 내려놓고 관찰을 시작할 조 {조 id: 요구조자 id} — EmsSystem이 다음 틱에 가져가 관찰을 맡긴다
var observe_next: Dictionary = {}
var units: UnitSystem
var pathfinder: Pathfinder
var perception: Perception
var events: SimEventLog
var victims: Array[Victim] = []
## 그 칸에 걸어 들어가도 되는가 (level, cell) -> bool. SimWorld가 CrewConditionSystem.safe_to_enter로 잇는다 —
## 따로 도는 둘째 짝이 뜨거운 칸으로 들어가지 않게
var safe_at: Callable
var searches: Array[SearchTask] = []
var carries: Array[CarryTask] = []
## 수관을 든 조는 구조할 수 없다 (WaterSystem으로 확인)
var water: WaterSystem
## 구조자 운반 (P10-2 ⓒ): 밖으로 나온 뒤 임시의료소·분류소로 옮겨 인계한다. 꺼져 있으면 예전처럼 출구 밖에 내려놓는다
var dropoff_enabled := false
var zones: ZoneSystem
## 집결지가 없을 때 (질문 카드 답): "" 묻기 / "wait" 집결지 지정을 기다림 / "ambulance" 구급차 옆 / "entrance" 입구에 두고 복귀
var dropoff_policy := ""
## 카드에서 '집결지 지정'을 골랐다 → 화면이 구역 지정 모드를 열고 끈다
var zone_prompt := false
var _ask_repeat_ticks := 300
var _entrance_ratio := 0.3
var _entrance_weight := 4.0
var _handover_cells := 3.0
var _lower_ticks := 60

var _cell_m: float
var _co_per_soot: float
var _fed_div: float
var _heat_a: float
## CO 농도별 사망 시간 표 [[ppm, 분]…] (교재 화재2 표 4-11)
var _co_table: Array = []
var _heat_b: float
var _heat_min: float
var _fed_unconscious: float
var _fed_death: float
var _lying_h: float
var _carried_h: float
var _lower_ratio: float
var _voice_cells: float
var _carry_factor: float
## 요구조자 발견 (2026-11-30 사용자: 검색하다 가까이에서 발견해야 한다) — 육안 거리 · 숨은 사람을 더듬어 찾는 거리 (칸) · 숨는 아이 나이
var _sight_cells := 1000.0
var _touch_cells := 3.0
var _child_hide_age := 12
## 벽 너머로 소리를 들은 방 {구획 id: 들은 조 이름} — 위치는 모르고 '그 방 쪽'만 (상황판·화면 표시)
var heard_rooms: Dictionary = {}
## 방을 검색한 출동대 {구획 index: {분대 id: 틱}} — 교차탐색(SOP 202-5.2: 위험지역은 선착대와 후착대가 교차 탐색) 판단용 (2026-12-19)
var room_searchers: Dictionary = {}
## 쓰러진 대원 찾기 (2026-12-22 사용자 결정 — 전에는 쓰러진 대원의 실제 자리가 처음부터 다 보였다):
## ff_found {대원 id: 찾은 틱} — 다른 대원이 보거나(시야), 인명구조경보기 소리(pass_alarm_m, 같은 층)가 들리거나, 짝이 곁에 있으면.
## ff_down {대원 id: {room 쓰러진 방 index(-1), level, at 마지막 위치 칸, tick}} — 쓰러진 순간 적는다 (마지막 무전 위치)
var ff_found: Dictionary = {}
var ff_down: Dictionary = {}
var _pass_cells := 16.0
## 길이 막혀 둘레를 다 돌지 못한 방 {구획 index: 틱} — 검색 완료로 치지 않고 나중에 다시 간다 (2026-12-19,
## 소방전술2 구조 5편 1장 2절 ⑦ '검색하지 못하는 장소가 있으면 즉시 보고'). partial_retries 번까지 다시 가고, 그래도 막히면 '일부 미검색'으로 마친다
var partial_rooms: Dictionary = {}
var _partial_tries: Dictionary = {}
var partial_retries := 1
## 조의 마지막 방 검색 결과 {조 id: "done" | "partial"} — 방 하나 검색 보고 문구용
var last_result: Dictionary = {}


func _init(p_fire: FireSim, p_units: UnitSystem, p_pathfinder: Pathfinder, p_perception: Perception, params: ParamTable, p_events: SimEventLog) -> void:
	fire = p_fire
	units = p_units
	pathfinder = p_pathfinder
	perception = p_perception
	events = p_events
	_cell_m = fire.building.cell_size_m
	_co_per_soot = params.value("co_per_soot")
	_fed_div = params.value("fed_co_divisor")
	_co_table = params.params.get("co_death_table", {}).get("value", [])
	_heat_a = params.value("heat_incap_a")
	_heat_b = params.value("heat_incap_b")
	_heat_min = params.value("heat_exposure_min_c")
	_fed_unconscious = params.value("fed_unconscious")
	_fed_death = params.value("fed_death")
	_lying_h = params.value("lying_breath_height_m")
	_carried_h = params.value("carried_breath_height_m")
	_lower_ratio = params.value("lower_layer_exposure_ratio")
	_voice_cells = params.value("voice_range_m") / _cell_m
	if params.params.has("pass_alarm_m"):
		_pass_cells = params.value("pass_alarm_m") / _cell_m
	if params.params.has("victim_sight_m"):
		_sight_cells = params.value("victim_sight_m") / _cell_m
		_touch_cells = params.value("victim_touch_m") / _cell_m
		_child_hide_age = roundi(params.value("child_hide_age"))
	_carry_factor = params.value("carry_speed_factor")
	_entrance_ratio = params.value("entrance_smoke_ratio")
	_entrance_weight = params.value("entrance_path_weight")
	_handover_cells = params.value("handover_range_m") / _cell_m
	_lower_ticks = roundi(params.value("dropoff_lower_s") / SimClock.TICK_DT)
	_ask_repeat_ticks = roundi(params.value("dropoff_ask_repeat_s") / SimClock.TICK_DT)


# --- 배치 ---

## 시나리오의 victims 목록으로 요구조자를 배치한다
func add_victims(list: Array, rng: RandomNumberGenerator) -> void:
	for data: Dictionary in list:
		var v := Victim.new()
		v.id = victims.size()
		v.name = str(data.get("name", "요구조자"))
		v.age = int(data.get("age", 0))
		v.mobility = str(data.get("mobility", ""))
		v.level = int(data.get("level", 1))
		v.jumper = bool(data.get("window", false))
		v.phone = bool(data.get("phone", true))
		v.self_evac = bool(data.get("self_evac", false))
		v.alert_s = float(data.get("alert_s", -1.0))
		if data.has("cell"):
			var c: Array = data.cell
			v.pos = Vector2(int(c[0]) + 0.5, int(c[1]) + 0.5)
		else:
			# rooms: 후보 방 중 시드로 하나를 고른다 (시나리오 변형)
			var room := str(data.get("room", ""))
			var candidates: Array = data.get("rooms", [])
			if not candidates.is_empty():
				room = str(candidates[rng.randi() % candidates.size()])
			var cell := _pick_spot(v.level, room, rng)
			v.pos = Vector2(cell) + Vector2(0.5, 0.5)
		# 숨은 사람 (2026-11-30): 시나리오가 정하면 그대로, 아니면 아이(child_hide_age 이하)가 숨는 가구(침대·장롱 등) 곁에 있으면 숨어 있다
		var place := _hide_place(v.level, Vector2i(v.pos.floor()))
		v.hidden = bool(data.get("hidden", v.age > 0 and v.age <= _child_hide_age and place != ""))
		v.hide_place = str(data.get("hide_place", place if place != "" else "가구 뒤"))
		victims.append(v)


## 그 칸이 숨는 가구(집기의 hide 가중치 — 침대 기본) 안이나 바로 옆이면 그 가구 이름 ("침대 옆"), 아니면 ""
func _hide_place(level: int, cell: Vector2i) -> String:
	for item in fire.building.furniture(level):
		var hide := float(item.get("hide", 1.0 if item.name == "침대" else 0.0))
		if hide <= 0.0:
			continue
		var r: Rect2i = item.rect
		if r.grow(1).has_point(cell):
			return "%s %s" % [item.name, "밑" if r.has_point(cell) else "옆"]
	return ""


## 방 안 인명검색 중점지역에 가중치를 두어 위치를 고른다 (SOP 202-4)
func _pick_spot(level: int, room_id: String, rng: RandomNumberGenerator) -> Vector2i:
	var b := fire.building
	var room: Compartment = null
	for c in fire.comps:
		if c.level == level and c.id == room_id:
			room = c
	if room == null:
		push_error("요구조자 방 '%s'를 찾을 수 없습니다." % room_id)
		return Vector2i.ZERO
	# 숨는 곳: 침대(기본) + 집기 세트의 hide 가중치 (장롱·이불·창가 등, SOP 202 4.1~4.2, P2-2)
	var beds := {}
	for item in b.furniture(level):
		var hide := float(item.get("hide", 1.0 if item.name == "침대" else 0.0))
		if hide <= 0.0:
			continue
		var r: Rect2i = item.rect
		for y in range(r.position.y - 1, r.end.y + 1):
			for x in range(r.position.x - 1, r.end.x + 1):
				beds[Vector2i(x, y)] = maxf(float(beds.get(Vector2i(x, y), 0.0)), 1.0 + 2.0 * hide)
	var cells: Array[Vector2i] = []
	var weights: Array[float] = []
	var total := 0.0
	for cell in room.cells:
		if b.cell(level, cell.x, cell.y) != BuildingData.Cell.FLOOR:
			continue
		var w := 0.5
		if beds.has(cell):
			w = float(beds[cell])
		var walls := 0
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var t := b.cell(level, cell.x + d.x, cell.y + d.y)
			if t == BuildingData.Cell.WINDOW or t == BuildingData.Cell.DOOR:
				w = maxf(w, 2.0)
			if t == BuildingData.Cell.WALL or t == BuildingData.Cell.WINDOW:
				walls += 1
		if walls >= 2:
			w = maxf(w, 2.0)
		cells.append(cell)
		weights.append(w)
		total += w
	var pick := rng.randf() * total
	for k in cells.size():
		pick -= weights[k]
		if pick <= 0.0:
			return cells[k]
	return cells[-1]


# --- 조회 ---


func task_of_crew(crew_id: int) -> RefCounted:
	for t in searches:
		if t.crew_id == crew_id:
			return t
	for t in carries:
		if t.crew_id == crew_id:
			return t
	return null


# --- 명령 ---

## 인명검색: 클릭한 셀이 속한 방을 벽을 따라 훑는다
func order_search(crew_id: int, cell: Vector3i, tick: int) -> bool:
	var c := units.get_crew(crew_id)
	var room := fire.compartment_at(cell.z, cell.x, cell.y)
	if c == null or room == null or _busy_carrying(crew_id):
		return false
	cancel(crew_id)
	last_result.erase(crew_id)
	var t := SearchTask.new()
	t.crew_id = crew_id
	t.room = room.index
	t.level = room.level
	t.waypoints = _search_route(room, c.leader.pos)
	searches.append(t)
	_go(c, t.waypoints[0], t.level)
	events.add(tick, "search_start", {"crew": _crew_name(c), "room": room.display_name()})
	return true


## 구조: 요구조자(kind = "victim") 또는 쓰러진 대원(kind = "ff")을 업으러 간다
func order_rescue(crew_id: int, kind: String, target_id: int, tick: int) -> bool:
	var c := units.get_crew(crew_id)
	if c == null or _busy_carrying(crew_id):
		return false
	# 2인이 업어야 하므로 선두와 또 한 명이 움직일 수 있어야 한다 (2인 조는 둘 다, 분대는 일하는 조원 둘 이상)
	if c.leader.incapacitated or c.able_workers() < 2:
		return false
	if water and water.held_hose(crew_id) != null:
		events.add(tick, "rescue_hose_crew", {"crew": _crew_name(c)})
		return false
	var target_pos: Vector2
	var target_level: int
	if kind == "victim":
		var v := victims[target_id]
		if not v.discovered or not v.alive() or v.carried_by >= 0:
			return false
		target_pos = v.pos
		target_level = v.level
	else:
		var ff := units.firefighters[target_id]
		if not ff.incapacitated or _carried_ff(target_id):
			return false
		target_pos = ff.pos
		target_level = ff.level
	cancel(crew_id)
	var t := CarryTask.new()
	t.crew_id = crew_id
	t.kind = kind
	t.target_id = target_id
	carries.append(t)
	# 쓰러진 대원의 자리를 아직 모르면 마지막 무전 위치부터 찾아간다 (RIT 검색 순서, 2026-12-22 사용자 결정)
	if kind == "ff" and not ff_located(target_id):
		t.seek = ff_search_route(target_id)
		t.seeking = not t.seek.is_empty()
		if t.seeking:
			events.add(tick, "ff_seek", {"crew": _crew_name(c), "who": units.firefighters[target_id].name, "spots": t.seek.size()})
			var first: Vector3i = t.seek[0]
			_go(c, Vector2i(first.x, first.y), first.z)
			return true
	_go(c, Vector2i(target_pos.floor()), target_level)
	return true


## 여기 내려놓기 (2026-12-07 사용자 결정): 업고 있는 조가 지휘관이 고른 건물 밖 칸으로 가서 내려놓는다.
## 건물 안이면 먼저 출구로 나간다. 분류소·집결지보다 앞선다 (게임 설정값 — SOP 2025에 세부 절차 없음)
func order_put_down(crew_id: int, cell: Vector3i, tick: int, observe := false) -> bool:
	var t := carry_of(crew_id)
	if t == null or not t.carrying or t.kind != "victim" or t.lower_until >= 0:
		return false
	var c := units.get_crew(crew_id)
	if cell.z != 1 or not _is_outdoor(1, Vector2i(cell.x, cell.y)):
		events.add(tick, "put_down_rejected", {"crew": _crew_name(c), "reason": "건물 밖 땅을 고르세요"})
		return false
	var spot := pathfinder.nearest_walkable(1, Vector2i(cell.x, cell.y))
	if spot == Pathfinder.NO_CELL or not _is_outdoor(1, spot):
		events.add(tick, "put_down_rejected", {"crew": _crew_name(c), "reason": "갈 수 없는 곳입니다"})
		return false
	t.put_cell = spot
	t.then_observe = observe
	t.dest = Vector2i(-1, -1)
	t.auto_exit = true
	t.ems_crew = -1
	if _is_outdoor(c.leader.level, Vector2i(c.leader.pos.floor())):
		t.dest = spot
		units.order_move([c.id] as Array[int], Vector3i(spot.x, spot.y, 1), pathfinder)
	else:
		_go_exit(t, c, tick)
	events.add(tick, "put_down_order", {"crew": _crew_name(c), "who": victims[t.target_id].label()})
	return true


## 임시의료소로 (2026-12-19 명령판): 지휘관이 골랐던 내려놓을 곳을 지우고 원래 흐름대로 — 밖으로 나와 분류소·임시의료소로,
## 둘 다 없으면 밖에서 구급대가 넘겨받으러 온다 (인계 장소를 쓰지 않는 훈련이면 밖으로 나와 인계)
func order_to_medical(crew_id: int, tick: int) -> bool:
	var t := carry_of(crew_id)
	if t == null or not t.carrying or t.kind != "victim" or t.lower_until >= 0:
		return false
	var c := units.get_crew(crew_id)
	t.put_cell = Vector2i(-1, -1)
	t.then_observe = false
	t.dest = Vector2i(-1, -1)
	t.auto_exit = true
	t.next_ask = 0
	if not _is_outdoor(c.leader.level, Vector2i(c.leader.pos.floor())):
		_go_exit(t, c, tick)
	else:
		for ff in c.members():
			ff.path.clear()
	events.add(tick, "to_medical_order", {"crew": _crew_name(c), "who": victims[t.target_id].label()})
	return true


## 그 조가 맡은 운반 (없으면 null)
func carry_of(crew_id: int) -> CarryTask:
	for t in carries:
		if t.crew_id == crew_id:
			return t
	return null


## 업은 채 건물 밖에서 갈 곳 없이 서 있는 운반 (EmsSystem이 구급대를 보내 넘겨받는다)
func stranded_carries() -> Array[CarryTask]:
	var out: Array[CarryTask] = []
	for t in carries:
		if t.kind != "victim" or not t.carrying or t.lower_until >= 0 or t.put_cell.x >= 0:
			continue
		var c := units.get_crew(t.crew_id)
		if c.leader.level != 1 or not _is_outdoor(1, Vector2i(c.leader.pos.floor())):
			continue
		if not dropoff_enabled or dropoff_policy == "entrance" or not dropoff_target().is_empty():
			continue
		out.append(t)
	return out


## 다른 명령을 받으면 검색과 '업으러 가는 중'은 취소한다. 이미 업고 있으면 계속 업고 간다 (자동 출구 이동만 끔).
func cancel(crew_id: int) -> void:
	for t in searches.duplicate():
		if t.crew_id == crew_id:
			# 따로 돌던 둘째 짝은 멈춘다 (다음 지시 때 선두 뒤로 다시 줄 선다)
			if t.split:
				var c := units.get_crew(crew_id)
				for k in range(2, c.list.size()):
					c.list[k].path.clear()
			searches.erase(t)
	for t in carries.duplicate():
		if t.crew_id == crew_id:
			if t.carrying:
				t.auto_exit = false
			else:
				carries.erase(t)


# --- 매 틱 ---

## 이동 후: 업은 사람 따라오기, 업기, 출구 도착(구조 완료), 검색 진행
func step_after_move(_dt: float, tick: int) -> void:
	for t in carries.duplicate():
		_step_carry(t, tick)
	for t in searches.duplicate():
		_step_search(t, tick)


## 화재 계산 후: 노출량, 발견
func step_after_fire(dt: float, tick: int) -> void:
	_check_downed(tick)
	for v in victims:
		if v.alive():
			_expose(v, dt, tick)
		elif v.left_at_entrance and v.state == Victim.State.RESCUED:
			_expose_entrance(v, dt, tick)
		if not v.discovered and v.state != Victim.State.RESCUED:
			_check_discovery(v, tick)


## 쓰러진 대원: 처음 쓰러진 순간 마지막 위치를 적고, 아직 못 찾았으면 찾았는지 본다 (SOP 109 긴급탈출 — 고립 대원은 찾아야 구출한다)
func _check_downed(tick: int) -> void:
	for ff in units.firefighters:
		if not ff.incapacitated:
			if ff_down.has(ff.id):
				ff_down.erase(ff.id)
				ff_found.erase(ff.id)
			continue
		if not ff_down.has(ff.id):
			var room := fire.compartment_at(ff.level, floori(ff.pos.x), floori(ff.pos.y))
			ff_down[ff.id] = {"room": room.index if room else -1, "level": ff.level, "at": Vector2i(ff.pos.floor()), "tick": tick}
		if ff_found.has(ff.id) or _carried_ff(ff.id):
			continue
		var how := _locate_ff(ff)
		if how != "":
			ff_found[ff.id] = tick
			var room2 := fire.compartment_at(ff.level, floori(ff.pos.x), floori(ff.pos.y))
			events.add(tick, "ff_located", {"who": ff.name, "how": how, "room": room2.display_name() if room2 else fire.building.floor_name(ff.level),
				"seconds": roundi((tick - int(ff_down[ff.id].tick)) * SimClock.TICK_DT)})


## 쓰러진 대원을 지금 찾는가 — 어떻게 ("" = 아직): 짝이 곁에 있음 · 육안·열화상 · 인명구조경보기 소리
func _locate_ff(ff: Firefighter) -> String:
	var cx := floori(ff.pos.x)
	var cy := floori(ff.pos.y)
	var seen := perception.is_crew_visible(ff.level, cx, cy) or perception.is_thermal_visible(ff.level, cx, cy)
	for o in units.firefighters:
		if o == ff or o.incapacitated or o.aboard or o.level != ff.level:
			continue
		var d := o.pos.distance_to(ff.pos)
		if o.crew_id == ff.crew_id and d <= _touch_cells * 2.0:
			return "짝이 곁에"
		if seen and d <= _sight_cells:
			return "육안"
		if d <= _pass_cells:
			return "인명구조경보기 소리"
	return ""


func ff_located(ff_id: int) -> bool:
	return ff_found.has(ff_id) or _carried_ff(ff_id)


## 쓰러진 대원을 찾아갈 곳들: 마지막 무전 위치(쓰러진 방 가운데) → 그 조가 검색한 방(최근부터) → 그 조 호스 길(관창 쪽부터, 6칸마다)
func ff_search_route(ff_id: int) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	if not ff_down.has(ff_id):
		return out
	var info: Dictionary = ff_down[ff_id]
	var ff := units.firefighters[ff_id]
	var c := units.get_crew(ff.crew_id)
	var add := func(cell: Vector2i, lv: int) -> void:
		var p := Vector3i(cell.x, cell.y, lv)
		if not p in out and fire.building.is_walkable(lv, cell.x, cell.y):
			out.append(p)
	if int(info.room) >= 0:
		var room: Compartment = fire.comps[int(info.room)]
		add.call(_room_spot(room), room.level)
	else:
		add.call(info.at, int(info.level))
	if c != null:
		var rooms: Array = []
		for ri: int in room_searchers:
			var by: Dictionary = room_searchers[ri]
			if by.has(c.squad_id):
				rooms.append([int(by[c.squad_id]), ri])
		rooms.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		for r2: Array in rooms:
			var room2: Compartment = fire.comps[int(r2[1])]
			add.call(_room_spot(room2), room2.level)
		if water:
			var h := water.hose_of_crew(c.id)
			if h != null:
				var k := h.points.size() - 1
				while k >= 0:
					var hp: Vector3i = h.points[k]
					add.call(Vector2i(hp.x, hp.y), hp.z)
					k -= 6
	return out


## 방 가운데에서 가장 가까운 걸을 수 있는 칸
func _room_spot(room: Compartment) -> Vector2i:
	var center: Vector2i = room.rect.get_center()
	var best := center
	var best_d := INF
	for y in range(room.rect.position.y, room.rect.end.y):
		for x in range(room.rect.position.x, room.rect.end.x):
			if fire.building.is_walkable(room.level, x, y):
				var d := Vector2(x, y).distance_squared_to(Vector2(center))
				if d < best_d:
					best_d = d
					best = Vector2i(x, y)
	return best


## 요구조자가 있는 방에 플래시오버가 나면 생존할 수 없다 (교재 제2장 제5절)
func on_flashover(room: Compartment, tick: int) -> void:
	for v in victims:
		if v.alive() and v.carried_by < 0 and v.level == room.level and fire.compartment_at(v.level, floori(v.pos.x), floori(v.pos.y)) == room:
			_set_state(v, Victim.State.DEAD, tick, "플래시오버")


func _step_carry(t: CarryTask, tick: int) -> void:
	var c := units.get_crew(t.crew_id)
	if c.leader.incapacitated or (c.list.size() > 1 and c.able_workers() < 2):
		_drop(t)
		return
	if not t.carrying and t.kind == "ff" and t.seeking and not ff_located(t.target_id):
		# 아직 못 찾았다: 찾아갈 곳을 차례로 (닿으면 다음)
		if t.seek.is_empty():
			events.add(tick, "ff_not_found", {"crew": _crew_name(c), "who": units.firefighters[t.target_id].name})
			carries.erase(t)
			return
		var sp: Vector3i = t.seek[0]
		if c.leader.level == sp.z and c.leader.pos.distance_to(Vector2(sp.x + 0.5, sp.y + 0.5)) <= 1.5 and not c.leader.is_moving():
			t.seek.pop_front()
			if not t.seek.is_empty():
				var nx: Vector3i = t.seek[0]
				_go(c, Vector2i(nx.x, nx.y), nx.z)
		elif not c.leader.is_moving():
			_go(c, Vector2i(sp.x, sp.y), sp.z)
		return
	if not t.carrying:
		var target := _target_pos(t)
		if c.leader.level == int(target.z) and c.leader.pos.distance_to(Vector2(target.x, target.y)) <= PICKUP_RANGE and not c.leader.is_moving():
			t.carrying = true
			for ff in c.members():
				ff.carry_factor = _carry_factor
			if t.kind == "victim":
				victims[t.target_id].carried_by = t.crew_id
			events.add(tick, "rescue_pickup", {"crew": _crew_name(c), "who": _target_name(t)})
			_go_exit(t, c, tick)
		elif not c.leader.is_moving():
			# 길이 막혔거나 도착이 어긋나면 다시 다가간다
			_go(c, Vector2i(Vector2(target.x, target.y).floor()), int(target.z))
		return
	# 분류소·집결지에서 내려놓는 중 (2026-11-26 사용자: 데려다 놓고 내리는 행동이 없다): 그 자리에 멈춰 낮은 자세로
	# 바닥에 눕힌 뒤 dropoff_lower_s 가 지나면 인계를 마치고 떠난다
	if t.lower_until >= 0:
		if tick >= t.lower_until:
			_complete(t, c, tick, t.lower_where)
		return
	# 업고 가는 중: 업힌 사람이 조장을 따라온다
	if t.kind == "victim":
		var v := victims[t.target_id]
		v.pos = c.leader.pos
		v.level = c.leader.level
	else:
		var ff := units.firefighters[t.target_id]
		ff.pos = c.leader.pos + Vector2(0.3, 0.3)
		ff.prev_pos = ff.pos
		ff.level = c.leader.level
	if _is_outdoor(c.leader.level, Vector2i(c.leader.pos.floor())):
		if t.kind == "victim" and (dropoff_enabled or t.put_cell.x >= 0):
			_step_outdoor(t, c, tick)
		else:
			_complete(t, c, tick)
	elif t.auto_exit and not c.leader.is_moving() and tick >= t.next_exit_try:
		_go_exit(t, c, tick)


## 밖으로 나온 구조자 (P10-2 ⓒ): 지휘관이 고른 곳 > 분류소·임시의료소(·구급차 옆)로 옮겨 인계한다.
## 갈 곳이 없으면 입구에서 멈추고 무전으로 묻는다 (질문 카드 rescue_no_point). 답한 뒤에도 갈 곳이 없으면
## (집결지 지정 대기·구급차 없음) 구급대가 와서 넘겨받고, 구급대도 없으면 dropoff_ask_repeat_s 마다 알린다 (2026-12-07)
func _step_outdoor(t: CarryTask, c: Crew, tick: int) -> void:
	var dest := {"cell": t.put_cell, "kind": "지정한 곳"} if t.put_cell.x >= 0 else dropoff_target()
	if dest.is_empty():
		if dropoff_policy == "entrance":
			_complete(t, c, tick, "입구")
			return
		# 구급대가 넘겨받으러 오는 중: 그 자리에서 기다리다 곁에 오면 내려놓고 넘긴다
		if t.ems_crew >= 0:
			var e := units.get_crew(t.ems_crew)
			if e == null or e.leader.incapacitated or e.leader.aboard or e.leader.level != 1:
				t.ems_crew = -1
			elif e.leader.pos.distance_to(c.leader.pos) <= _handover_cells + 1.0 and not c.leader.is_moving():
				_start_lower(t, c, e.leader.pos, "구급대(%s)" % _crew_name(e), tick)
				return
			elif not e.leader.is_moving():
				t.ems_crew = -1
		if c.leader.is_moving() or t.ems_crew >= 0 or tick < t.next_ask:
			return
		t.next_ask = tick + _ask_repeat_ticks
		var v := victims[t.target_id]
		if dropoff_policy == "":
			events.add(tick, "rescue_no_point", {"crew": _crew_name(c), "crew_id": c.id, "who": v.label(), "victim_id": v.id,
				"ambulance": _ambulance() != null})
		else:
			events.add(tick, "rescue_need_point", {"crew": _crew_name(c), "crew_id": c.id, "who": v.label(), "victim_id": v.id})
		return
	var cell: Vector2i = dest.cell
	if c.leader.level == 1 and c.leader.pos.distance_to(Vector2(cell) + Vector2(0.5, 0.5)) <= _handover_cells:
		_start_lower(t, c, Vector2(cell) + Vector2(0.5, 0.5), str(dest.kind), tick)
	elif t.dest != cell or not c.leader.is_moving():
		t.dest = cell
		units.order_move([c.id] as Array[int], Vector3i(cell.x, cell.y, 1), pathfinder)


## 내려놓기 시작: 멈추고, 요구조자를 조장 앞(toward 쪽) 바닥에 눕힌다 (그동안은 들고 있지 않다)
func _start_lower(t: CarryTask, c: Crew, toward: Vector2, where: String, tick: int) -> void:
	for ff in c.members():
		ff.path.clear()
	var v := victims[t.target_id]
	v.carried_by = -1
	v.pos = c.leader.pos + (toward - c.leader.pos).limit_length(0.8)
	t.lower_until = tick + _lower_ticks
	t.lower_start = tick
	t.lower_where = where
	events.add(tick, "victim_lowering", {"crew": _crew_name(c), "who": v.label(), "where": where})


## 구조자를 옮겨 갈 곳 {cell, kind} (없으면 빈 사전): 분류소 > 임시의료소 > (카드 답) 구급차 옆
func dropoff_target() -> Dictionary:
	if zones and zones.destination().x >= 0:
		return {"cell": zones.destination(), "kind": zones.post_name()}
	if dropoff_policy == "ambulance":
		var amb := _ambulance()
		if amb:
			var near := pathfinder.nearest_walkable(1, Vector2i(amb.closest_body_point(amb.pos + Vector2(0, 3)).floor()) + Vector2i(0, 1))
			if near != Pathfinder.NO_CELL:
				return {"cell": near, "kind": "구급차 옆"}
	return {}


## 질문 카드 답 (CardSystem effect dropoff_wait·dropoff_ambulance·dropoff_entrance)
func set_dropoff_policy(policy: String, tick: int) -> void:
	dropoff_policy = policy
	if policy == "wait":
		zone_prompt = true
	events.add(tick, "dropoff_policy", {"policy": {"wait": "임시의료소 지정 대기", "ambulance": "구급차 옆", "entrance": "입구에 두고 복귀"}.get(policy, policy)})


func _ambulance() -> Vehicle:
	for v in units.vehicles:
		if v.type == "구급차" and not v.away:
			return v
	return null


func _complete(t: CarryTask, c: Crew, tick: int, where := "") -> void:
	for ff in c.members():
		ff.carry_factor = 1.0
	carries.erase(t)
	if t.kind == "victim":
		var v := victims[t.target_id]
		v.carried_by = -1
		v.dropoff = where
		v.rescued_by = c.id
		if where == "입구":
			# 입구에 두고 오면 진입 동선을 막는다 (돌아가야 한다)
			v.left_at_entrance = true
			pathfinder.set_weight(1, Vector2i(v.pos.floor()), _entrance_weight)
		if where != "" and v.alive():
			events.add(tick, "victim_handover", {"who": v.label(), "where": where, "by": _crew_name(c)})
		if v.alive():
			v.state_at_rescue = v.state
			v.state = Victim.State.RESCUED
			v.rescued_tick = tick
			# final: 옮기기를 마쳤다 — 층 임무가 이어지지 않고 할 일이 없으면 CardSystem이 다음 지시를 묻는다 (2026-11-17)
			events.add(tick, "victim_rescued", {"who": v.label(), "state": Victim.STATE_NAMES[v.state_at_rescue], "by": _crew_name(c), "crew_id": c.id, "final": true})
			if t.then_observe:
				observe_next[c.id] = v.id
		else:
			events.add(tick, "victim_recovered", {"who": v.label(), "crew_id": c.id, "final": true})
	else:
		events.add(tick, "ff_rescued", {"who": _target_name(t)})


func _drop(t: CarryTask) -> void:
	var c := units.get_crew(t.crew_id)
	for ff in c.members():
		ff.carry_factor = 1.0
	if t.kind == "victim":
		victims[t.target_id].carried_by = -1
	carries.erase(t)


## 가장 가까운 바깥 출구(열린 외부 문 밖 칸)로 간다
func _go_exit(t: CarryTask, c: Crew, tick: int) -> void:
	var exits := _exit_cells()
	var best: Array[Vector3i] = []
	for e in exits:
		var path := pathfinder.find_path(c.leader.cell3(), e)
		if not path.is_empty() and (best.is_empty() or path.size() < best.size()):
			best = path
	if best.is_empty():
		t.next_exit_try = tick + EXIT_RETRY_TICKS
		if tick % 300 == 0 or t.next_exit_try == tick + EXIT_RETRY_TICKS:
			events.add(tick, "exit_blocked", {"crew": _crew_name(c)})
		return
	var goal := best[-1]
	units.order_move([c.id] as Array[int], goal, pathfinder)


## 열린 외부 문 바로 바깥 칸들 (구조 이송·철수 목적지)
func exit_cells() -> Array[Vector3i]:
	return _exit_cells()


func _exit_cells() -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var b := fire.building
	for o in fire.openings:
		if o.kind != Opening.Kind.DOOR or o.room_b != Opening.OUTSIDE or not o.is_open:
			continue
		for cell in o.cells:
			for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
				var n := cell + d
				if b.cell(o.level, n.x, n.y) in BuildingData.OUTDOOR and pathfinder.passable(o.level, n.x, n.y):
					out.append(Vector3i(n.x, n.y, o.level))
	return out


func _step_search(t: SearchTask, tick: int) -> void:
	var c := units.get_crew(t.crew_id)
	if c.leader.incapacitated:
		searches.erase(t)
		return
	_step_second_pair(t, c, tick)
	if t.next < t.waypoints.size():
		if c.leader.is_moving():
			return
		# 멈췄는데 아직 그 지점에 닿지 못했다 (입구에서 진입 허가를 기다리는 중 등):
		# 1초마다 다시 길을 찾고, 길이 아예 없으면 그 지점은 건너뛴다 (예전에는 멈추기만 하면 다음 지점으로 넘어가 밖에서 검색이 끝났다)
		if not _at_waypoint(c, t.waypoints[t.next], t.level):
			if tick < t.retry_tick:
				return
			t.retry_tick = tick + roundi(1.0 / SimClock.TICK_DT)
			_go_first(t, c, t.waypoints[t.next])
			if c.leader.is_moving():
				return
			t.missed += 1
		t.next += 1
		# 선두가 방의 첫 지점에 닿았다 → 4명 분대면 남은 지점을 두 짝이 나눈다
		if t.next == 1:
			_split_search(t, c)
		if t.next < t.waypoints.size():
			_go_first(t, c, t.waypoints[t.next])
			return
	# 첫째 짝은 다 돌았다 — 둘째 짝이 남았으면 기다린다
	if t.next2 < t.waypoints2.size():
		return
	var room := fire.comps[t.room]
	searches.erase(t)
	# 둘레 일부를 길이 막혀 보지 못했다: 완료로 치지 않고 알린 뒤 나중에 다시 (정한 횟수까지)
	if t.missed > 0 and int(_partial_tries.get(t.room, 0)) < partial_retries:
		_partial_tries[t.room] = int(_partial_tries.get(t.room, 0)) + 1
		partial_rooms[t.room] = tick
		last_result[t.crew_id] = "partial"
		events.add(tick, "search_partial", {"crew": _crew_name(c), "crew_id": c.id, "room": room.display_name(), "missed": t.missed,
			"text": "%s 일부(%d곳) 길이 막혀 미검색 — 다른 실 먼저, 나중에 다시" % [room.display_name(), t.missed]})
		return
	mark_searched(room, c, tick, t.missed > 0)


## 방 검색 완료: 검색 틱·검색한 출동대를 적고 보고한다. cross = 다른 출동대가 먼저 본 방을 다시 봤다 (교차탐색), partial = 일부 미검색인 채 마침
func mark_searched(room: Compartment, c: Crew, tick: int, partial := false) -> void:
	var by: Dictionary = room_searchers.get(room.index, {})
	var cross := false
	for sid: int in by:
		if sid != c.squad_id:
			cross = true
	by[c.squad_id] = tick
	room_searchers[room.index] = by
	room.searched_tick = tick
	partial_rooms.erase(room.index)
	last_result[c.id] = "partial" if partial else "done"
	events.add(tick, "search_done", {"crew": _crew_name(c), "crew_id": c.id, "room": room.display_name(), "cross": cross, "partial": partial})


## 남은 검색 지점을 두 짝이 나눈다: 둘레 지점의 앞 절반 + 마지막(방 가운데)은 첫째 짝이 그대로,
## 뒤 절반은 둘째 짝이 거꾸로(반대 방향으로 벽을 따라) 돈다. 4명 분대이고 남은 지점이 3개 이상일 때만
func _split_search(t: SearchTask, c: Crew) -> void:
	var pair: Array[Firefighter] = c.second_pair()
	var rest: Array[Vector2i] = t.waypoints.slice(t.next)
	if t.split or pair.is_empty() or rest.size() < 3:
		return
	var last: Vector2i = rest[-1]
	var around: Array[Vector2i] = rest.slice(0, rest.size() - 1)
	@warning_ignore("integer_division")
	var half := (around.size() + 1) / 2
	var mine: Array[Vector2i] = t.waypoints.slice(0, t.next)
	mine.append_array(around.slice(0, half))
	mine.append(last)
	var theirs: Array[Vector2i] = around.slice(half)
	theirs.reverse()
	t.waypoints = mine
	t.waypoints2 = theirs
	t.next2 = 0
	t.tries2 = 0
	t.split = true
	if not theirs.is_empty():
		_go_pair(pair, theirs[0], t.level)


## 둘째 짝의 진행. 길이 막히거나(열·문) 한 사람이 쓰러지면 남은 지점을 첫째 짝에게 넘기고 다시 뒤따른다
func _step_second_pair(t: SearchTask, c: Crew, tick: int) -> void:
	if t.next2 >= t.waypoints2.size():
		return
	var pair: Array[Firefighter] = c.second_pair()
	if pair.is_empty():
		_merge_search(t)
		return
	var lead: Firefighter = pair[0]
	if lead.is_moving():
		# 다음 칸이 뜨거우면 멈춘다 (선두는 CrewConditionSystem이 막는다)
		var wp: Vector3i = lead.path[0]
		if safe_at.is_valid() and wp.z == lead.level and not safe_at.call(wp.z, Vector2i(wp.x, wp.y)):
			for ff in pair:
				ff.path.clear()
		else:
			return
	var cell := t.waypoints2[t.next2]
	if not (lead.level == t.level and lead.pos.distance_to(Vector2(cell) + Vector2(0.5, 0.5)) <= 2.0):
		if tick < t.retry2:
			return
		t.retry2 = tick + roundi(1.0 / SimClock.TICK_DT)
		t.tries2 += 1
		if t.tries2 > 3 or not _go_pair(pair, cell, t.level):
			_merge_search(t)
		return
	t.tries2 = 0
	t.next2 += 1
	if t.next2 < t.waypoints2.size():
		_go_pair(pair, t.waypoints2[t.next2], t.level)


## 둘째 짝이 못 돈 지점을 첫째 짝의 목록 끝(방 가운데 앞)에 넣는다
func _merge_search(t: SearchTask) -> void:
	var left: Array[Vector2i] = t.waypoints2.slice(t.next2)
	t.waypoints2.clear()
	t.next2 = 0
	if left.is_empty():
		return
	var at := maxi(t.next, t.waypoints.size() - 1)
	for k in left.size():
		t.waypoints.insert(mini(at + k, t.waypoints.size()), left[k])


## 첫째 짝 이동: 나눈 뒤에는 두 사람만, 그 전에는 조 전체가 뒤따른다
func _go_first(t: SearchTask, c: Crew, cell: Vector2i) -> void:
	if t.split and t.next2 < t.waypoints2.size():
		_go_pair([c.leader, c.partner] as Array[Firefighter], cell, t.level)
	else:
		_go(c, cell, t.level)


func _go_pair(pair: Array[Firefighter], cell: Vector2i, level: int) -> bool:
	var slots := pathfinder.formation_slots(level, cell, 1)
	if slots.is_empty():
		return false
	return units.route_pair(pair[0], pair[1] if pair.size() > 1 else null, Vector3i(slots[0].x, slots[0].y, level), pathfinder)


## 방 둘레(벽에 붙은 칸)를 조장에게서 가까운 곳부터 한 바퀴, SEARCH_SPACING 간격으로 돈다. 마지막에 방 가운데.
func _search_route(room: Compartment, from: Vector2) -> Array[Vector2i]:
	var b := fire.building
	var center := Vector2.ZERO
	for cell in room.cells:
		center += Vector2(cell) + Vector2(0.5, 0.5)
	center /= room.cells.size()
	var edge: Array[Vector2i] = []
	for cell in room.cells:
		if not pathfinder.passable(room.level, cell.x, cell.y):
			continue
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			if fire.compartment_at(room.level, cell.x + d.x, cell.y + d.y) != room:
				edge.append(cell)
				break
	edge.sort_custom(func(a: Vector2i, c: Vector2i) -> bool:
		return (Vector2(a) + Vector2(0.5, 0.5) - center).angle() < (Vector2(c) + Vector2(0.5, 0.5) - center).angle())
	# 조장에게서 가장 가까운 칸부터 시작
	var start := 0
	for k in edge.size():
		if from.distance_squared_to(Vector2(edge[k])) < from.distance_squared_to(Vector2(edge[start])):
			start = k
	var route: Array[Vector2i] = []
	for k in range(0, edge.size(), SEARCH_SPACING):
		route.append(edge[(start + k) % edge.size()])
	var mid := Vector2i(center.floor())
	if pathfinder.passable(room.level, mid.x, mid.y):
		route.append(mid)
	if route.is_empty():
		route.append(room.cells[0])
	return route


## 조장이 검색 지점 가까이(같은 층 2칸 안)에 있는가
func _at_waypoint(c: Crew, cell: Vector2i, level: int) -> bool:
	return c.leader.level == level and c.leader.pos.distance_to(Vector2(cell) + Vector2(0.5, 0.5)) <= 2.0


func _go(c: Crew, cell: Vector2i, level: int) -> void:
	units.order_move([c.id] as Array[int], Vector3i(cell.x, cell.y, level), pathfinder)


# --- 노출·발견 ---

func _expose(v: Victim, dt: float, tick: int) -> void:
	var cell := Vector2i(v.pos.floor())
	var c := fire.compartment_at(v.level, cell.x, cell.y)
	if c == null:
		return
	var breath := _carried_h if v.carried_by >= 0 else _lying_h
	var in_layer := breath >= c.height - c.layer_depth
	var conc := c.soot / maxf(c.layer_volume(), 0.05 * c.volume)
	if not in_layer:
		conc *= _lower_ratio
	var co_ppm := conc * _co_per_soot / 1.145 * 1e6
	if co_ppm > 1.0:
		# 노출시간 / 그 농도의 사망시간을 더한다 (교재 표, 기획안 5-5). fed_death에 이르면 사망
		v.fed_toxic += _fed_death * dt / 60.0 / co_death_minutes(co_ppm, _co_table) * c.toxicity
	var temp := c.t_upper if in_layer else c.t_lower
	if temp > _heat_min:
		v.fed_heat += dt / 60.0 / exp(_heat_a - _heat_b * temp)
	if v.fed() >= _fed_death:
		_set_state(v, Victim.State.DEAD, tick, "연기·열 노출")
	elif v.fed() >= _fed_unconscious and v.state == Victim.State.CONSCIOUS:
		_set_state(v, Victim.State.UNCONSCIOUS, tick, "연기·열 노출")


## 입구에 두고 온 구조자: 열린 현관문으로 나오는 연기를 마신다 (안쪽 방 연기 × entrance_smoke_ratio, 게임 설정값)
func _expose_entrance(v: Victim, dt: float, tick: int) -> void:
	var cell := Vector2i(v.pos.floor())
	var room: Compartment = null
	for o in fire.openings:
		if o.kind != Opening.Kind.DOOR or o.room_b != Opening.OUTSIDE or not o.is_open or o.level != v.level:
			continue
		for oc in o.cells:
			if oc.distance_to(cell) <= 2.0:
				room = fire.comps[o.room_a]
	if room == null:
		return
	var conc := room.soot / maxf(room.layer_volume(), 0.05 * room.volume) * _entrance_ratio
	var co_ppm := conc * _co_per_soot / 1.145 * 1e6
	if co_ppm <= 1.0:
		return
	v.fed_toxic += _fed_death * dt / 60.0 / co_death_minutes(co_ppm, _co_table) * room.toxicity
	if v.fed() >= _fed_death:
		v.state = Victim.State.DEAD
		events.add(tick, "victim_state", {"who": v.label(), "state": Victim.STATE_NAMES[Victim.State.DEAD], "reason": "입구에서 연기 흡입"})
	elif v.fed() >= _fed_unconscious and v.state_at_rescue == Victim.State.CONSCIOUS:
		v.state_at_rescue = Victim.State.UNCONSCIOUS
		events.add(tick, "victim_state", {"who": v.label(), "state": Victim.STATE_NAMES[Victim.State.UNCONSCIOUS], "reason": "입구에서 연기 흡입"})


## 사망 판정 노출량 (분류 카드의 '지연' 판단에 쓴다)
func fed_death() -> float:
	return _fed_death


func _set_state(v: Victim, state: Victim.State, tick: int, reason: String) -> void:
	v.state = state
	# 발견 전에 일어난 일은 지휘관이 모른다: 발견된 요구조자만 알림
	if v.discovered:
		events.add(tick, "victim_state", {"who": v.label(), "state": Victim.STATE_NAMES[state], "reason": reason})


## 발견 (2026-11-30 사용자: 검색하다가 대원 앞 몇 m 시야가 확보될 때만 — 문 앞에서 방 전체를 훑어 찾거나 벽 너머로 위치까지 알면 안 된다):
##   · 육안·열화상: 대원 눈(연기 시야)에 보이고 victim_sight_m 안 (바닥에 쓰러지거나 앉은 사람은 멀리서 보이지 않는다)
##   · 숨은 사람(침대 밑·장롱 등 — 아이): 검색하며 victim_touch_m 안까지 와야 (더듬어) 찾는다
##   · 창가 목격: 의식 있는 사람이 창가에서 구조를 요청하면 밖에서 보인다 (SOP 202-2.2)
##   · 소리: 같은 방에서 voice_range_m 안이면 소리를 따라가 찾는다. 벽 너머면 '그 방 쪽에서 소리'만 (heard_rooms — 위치는 모른다)
func _check_discovery(v: Victim, tick: int) -> void:
	var how := ""
	var cx := floori(v.pos.x)
	var cy := floori(v.pos.y)
	var room := fire.compartment_at(v.level, cx, cy)
	var near := INF
	var near_same_room := INF
	var near_ff: Firefighter = null
	for ff in units.firefighters:
		if ff.incapacitated or ff.aboard or ff.level != v.level:
			continue
		var d := ff.pos.distance_to(v.pos)
		if d < near:
			near = d
			near_ff = ff
		if room != null and fire.compartment_at(ff.level, floori(ff.pos.x), floori(ff.pos.y)) == room:
			near_same_room = minf(near_same_room, d)
	if v.hidden:
		if near <= _touch_cells and (perception.is_crew_visible(v.level, cx, cy) or perception.is_thermal_visible(v.level, cx, cy)):
			how = "검색 — %s" % v.hide_place
	elif perception.is_crew_visible(v.level, cx, cy) and near <= _sight_cells:
		how = "육안"
	elif perception.is_thermal_visible(v.level, cx, cy) and near <= _sight_cells:
		how = "열화상"
	elif v.state == Victim.State.CONSCIOUS and _at_window(v) and perception.is_visible(v.level, cx, cy):
		how = "창가 목격"  # 창가에서 구조를 요청하는 사람은 밖에서 보인다 (SOP 202-2.2)
	# 숨은 사람(아이)은 겁을 먹고 대답하지 않는 경우가 많다 — 소리로 찾지 못하고 곁에서 더듬어야 찾는다
	if how == "" and not v.hidden and v.state == Victim.State.CONSCIOUS and near <= _voice_cells:
		if near_same_room <= _voice_cells:
			how = "소리"
		elif room != null and not heard_rooms.has(room.id):
			# 벽 너머로 들린다: 그 방 쪽에 사람이 있다는 것만 (위치·모습은 찾아야 안다)
			heard_rooms[room.id] = units.crew_name(units.get_crew(near_ff.crew_id))
			events.add(tick, "victim_heard", {"crew": heard_rooms[room.id], "room": room.display_name()})
	if how == "":
		return
	v.discovered = true
	v.discovered_tick = tick
	events.add(tick, "victim_found", {
		"who": v.label(), "how": how, "state": Victim.STATE_NAMES[v.state],
		"room": room.display_name() if room else "",
	})


# --- 도우미 ---

func _at_window(v: Victim) -> bool:
	var c := Vector2i(v.pos.floor())
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if fire.building.cell(v.level, c.x + dx, c.y + dy) == BuildingData.Cell.WINDOW:
				return true
	return false


func _target_pos(t: CarryTask) -> Vector3:
	if t.kind == "victim":
		var v := victims[t.target_id]
		return Vector3(v.pos.x, v.pos.y, v.level)
	var ff := units.firefighters[t.target_id]
	return Vector3(ff.pos.x, ff.pos.y, ff.level)


func _target_name(t: CarryTask) -> String:
	if t.kind == "victim":
		return victims[t.target_id].label()
	var ff := units.firefighters[t.target_id]
	return "%s %s" % [units.squads[ff.squad_id].name, ff.name]


func _carried_ff(ff_id: int) -> bool:
	for t in carries:
		if t.kind == "ff" and t.target_id == ff_id and t.carrying:
			return true
	return false


func _busy_carrying(crew_id: int) -> bool:
	for t in carries:
		if t.crew_id == crew_id and t.carrying:
			return true
	return false


func _is_outdoor(level: int, cell: Vector2i) -> bool:
	return fire.building.cell(level, cell.x, cell.y) in BuildingData.OUTDOOR


func _crew_name(c: Crew) -> String:
	return units.crew_name(c)


## CO 농도(ppm)에서 사망까지 걸리는 시간(분). 표 사이는 로그-로그 보간, 양 끝 밖은 끝 구간 기울기로 늘린다
static func co_death_minutes(ppm: float, table: Array) -> float:
	if table.size() < 2:
		return 120.0
	var p := maxf(ppm, 1.0)
	var i := 0
	if p > float(table[-1][0]):
		i = table.size() - 2
	else:
		while i < table.size() - 2 and p > float(table[i + 1][0]):
			i += 1
	var x0 := log(float(table[i][0]))
	var x1 := log(float(table[i + 1][0]))
	var y0 := log(float(table[i][1]))
	var y1 := log(float(table[i + 1][1]))
	var y := y0 + (y1 - y0) * (log(p) - x0) / (x1 - x0)
	return clampf(exp(y), 0.5, 100000.0)


## 비교용: R9 전 공학식(ISO 13571 Purser)의 분당 독성 노출량
static func purser_rate(ppm: float, divisor: float) -> float:
	return pow(ppm, 1.036) / divisor
