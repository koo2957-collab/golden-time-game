class_name ResourceSystem
extends RefCounted
## 자원의 동원과 관리 (SOP 103).
##   후착대 도착: 시나리오 도착표(arrivals) 시각에 차량이 지도 동쪽 끝에서 들어와 대기1단계 장소에 선다
##   대기1단계 (103-2.1.1): 차량이 서면 조가 내려 기다리고, 출동대명·인원·위치를 보고한다 (squad_staged 사건)
##   투입 (2.1.2): 대기 중인 출동대는 투입 명령을 받아야 움직인다 (무전은 CommandSystem이 보낸다)
##   지원 요청 (1.2): 추가 출동대 요청·대응 1단계 발령 후 시나리오에 정한 시간 뒤 지원 출동대가 도착한다
## 선착대(시나리오 편성 roster)는 처음부터 투입된 상태이다.
## 하차 (2026-11-15 사용자 결정): 차가 서면 대원은 각자 문(운전석·조수석·뒷자리 양쪽 — data/units/dismount.json)으로 내려
##   모이는 자리까지 걸어간다. 내리기 전까지는 탄 채(aboard)로 문 앞 자리에 있다

enum State { EN_ROUTE, STAGED, COMMITTED }

var units: UnitSystem
var pathfinder: Pathfinder
var conditions: CrewConditionSystem
var building: BuildingData
var events: SimEventLog

## 대기1단계 장소 이름 (무전·화면 표시)
var staging_name := "대기1단계 장소"
## 2착 안전센터 편성 key (시나리오 arrivals 의 second_due — 대기1단계 없이 도착하면 바로 현장 활동, SOP 103-2.1)
var _second_due: Dictionary = {}
## 물·소화전 (SimWorld 가 넣는다): 후착 펌프차 운전원이 도착 즉시 소화전을 점령한다 (SOP 200-3.1.2.2)
var water: WaterSystem
## 현장지휘관이 지휘권을 선언했는가 (CommandSystem.declared — SimWorld 가 잇는다). 비어 있으면 선언한 것으로 본다
var declared_fn: Callable
## 요청한 지원 수준 (보기 글자). 요청 전이면 빈 문자열
var support_level := ""
var support_tick := -1

var _state: Dictionary = {}  # squad id -> State
## 후착대가 현장에 도착해 조가 내린 틱 (squad id -> tick) — 팀 초상 줄의 도착 깜빡임·대기 시간 (2026-11-30)
var arrived_at: Dictionary = {}
var _roster: Dictionary = {}  # squad key -> 편성 데이터
var _support: Dictionary = {}  # 지원 수준 -> {squads, delay_s}
var _lanes: Array[Dictionary] = []  # {y, x_min}
## 대기2단계 = 자원대기소 (SOP 103-2.2·103-3, 2026-12-08 B1): 시나리오 staging2 {name} — 현장 인근 넓은 곳(지도 밖).
## 지정하면 이후 도착하는 출동대는 자원대기소에서 기다리고(reserve), 대기1단계에 기다리는 출동대가 staging_long_squads 아래로
## 줄면 한 대씩 대기1단계로 온다 (도로 혼잡을 막는다). 자원대기소장은 그때 대기 중인 출동대 가운데 먼저 도착한 출동대장 (103-3 미임명 시)
var staging2: Dictionary = {}
## 자원대기소에서 기다리는 출동대 (도착표 항목 {tick, key, reason})
var reserve: Array[Dictionary] = []
var staging2_tick := -1
var staging2_lead := ""
## 대기1단계가 길어졌다고 묻는 기준 (게임 설정값 — SimWorld 가 phase_params 로 넣는다)
var staging_long_squads := 3
var staging_long_ticks := 1200
var _long_asked := false
var _gap := 1.0
var _schedule: Array[Dictionary] = []  # {tick, key, reason} (시각 순)
var _queue: Array[Dictionary] = []  # 도착 시각이 지났지만 대기 장소에 자리가 없어 기다리는 출동대
var _called: Dictionary = {}  # squad key -> true (도착표에 올랐거나 이미 도착)
## 처음 현장에 오는 출동대 차량이 지도 가장자리에서 한 대씩 들어오는가 (실제 플레이, P4-1)
var arrival_drive := false
## 들어오는 차량 [{vehicle, target, start, start_tick, started, arrived}] (선착 펌프차가 먼저, 5초 간격)
var arriving: Array[Dictionary] = []
## 현장을 떠났다 돌아오는 차 (2026-12-10 구급차 병원 이송): {vehicle, kind "out"(나감)·"in"(들어옴), target(들어와 설 자리)}.
## 처음 도착(arriving)과 따로 둔다 — 도시 화면·출동 소리가 arriving 을 출동 행렬로 본다
var trips: Array[Dictionary] = []
## 바닥 표시 자리에 선 차 {차 id: 들어온 큰길 차로 y} (2026-12-13 — 구급차·지휘차. 나갈 때 그 차로로 꺾어 나간다)
var zone_parked: Dictionary = {}
## 차량을 타고 오는 조 {조 id: 내릴 자리 Vector2}
var _riders: Dictionary = {}
var _arrive_gap_ticks := 50
## 내리는 중인 대원 [{ff 대원 id (선착대장은 COMMANDER_ID), tick 내리는 틱, dest 모이는 자리 Vector2, around 차를 돌아갈 때 거쳐 갈 칸 Array[Vector2i]}]
var alighting: Array[Dictionary] = []
## 선착대장 (CommandSystem이 넣는다). 현장에 먼저 와 있지 않고 선착 펌프차를 타고 와서
## 조수석 문으로 내려 지휘 자리까지 걸어간다 (2026-11-16 사용자 결정 — 팀장 자리가 조수석)
var commander: Firefighter
const COMMANDER_ID := -1
var _commander_dest := Vector2.ZERO
## 선착대장이 내릴 때 설 자리를 다시 고르는 함수 (() -> Vector2, (-1,-1) = 그대로). CommandSystem 이 넣는다 —
## 차가 다 자리를 잡은 뒤라 지휘관을 가리는 차를 피한다 (2026-12-12 사용자 결정, SiteSurvey.front_post)
var commander_post_fn: Callable

const DISMOUNT_PATH := "res://data/units/dismount.json"
static var _dismount_cfg: Dictionary = {}


## 하차 설정 (data/units/dismount.json) — 한 번 읽어 둔다
static func dismount_config() -> Dictionary:
	if _dismount_cfg.is_empty():
		var data: Variant = JsonData.load_file(DISMOUNT_PATH)
		if data is Dictionary:
			_dismount_cfg = data
	return _dismount_cfg


static func _dismount_num(key: String, fallback: float) -> float:
	var entry: Variant = dismount_config().get(key)
	return float(entry["value"]) if entry is Dictionary and (entry as Dictionary).has("value") else fallback


## 그 차종의 문 목록 [{seat, along, side}] (앉히는 순서)
static func door_specs(type: String) -> Array:
	var doors: Dictionary = dismount_config().get("doors", {})
	return doors.get(type, doors.get("default", []))


## 타고 온 사람이 내리는 문 (운전석은 운전원 자리라 뺀다 — 운전원 1 + 팀장 1 + 분대원 3, 2026-11-16).
## 첫째(조수석)는 팀장 자리
static func rider_doors(type: String) -> Array:
	return door_specs(type).filter(func(d: Dictionary) -> bool: return not bool(d.get("driver", false)))


## 문 앞에 내려서는 자리 (칸 좌표). 운전석 쪽 = 차 앞을 볼 때 왼쪽
static func door_point(v: Vehicle, spec: Dictionary) -> Vector2:
	var clear := _dismount_num("door_clear_cells", 0.6)
	var along := float(spec.get("along", 0.0)) * v.length_cells
	var side := float(spec.get("side", 1.0))
	var p := v.pos + v.heading * along
	if side != 0.0:
		return p + Vector2(-v.heading.y, v.heading.x) * signf(side) * (v.width_cells * 0.5 + clear)
	# 뒷문(또는 앞): 차 끝에서 조금 더
	return p + v.heading * (-1.0 if along < 0.0 else 1.0) * clear


func _init(p_units: UnitSystem, p_pathfinder: Pathfinder, p_conditions: CrewConditionSystem, p_building: BuildingData, p_events: SimEventLog) -> void:
	units = p_units
	pathfinder = p_pathfinder
	conditions = p_conditions
	building = p_building
	events = p_events
	for s in units.squads:
		_state[s.id] = State.COMMITTED
		_called[s.key] = true


## 시나리오의 reinforcements(편성 파일), arrivals(도착표), support(지원 요청), staging(대기 장소)을 읽는다.
func apply_scenario(data: Dictionary) -> void:
	var path := str(data.get("reinforcements", ""))
	if path != "":
		var roster: Variant = JsonData.load_file(path)
		if roster is Dictionary:
			for s: Dictionary in roster.get("squads", []):
				_roster[str(s.get("id", ""))] = s
	var staging: Dictionary = data.get("staging", {})
	staging_name = str(staging.get("name", staging_name))
	_gap = float(staging.get("gap_cells", _gap))
	for lane: Dictionary in staging.get("lanes", []):
		_lanes.append({"y": int(lane.get("y", 0)), "x_min": float(lane.get("x_min", 0))})
	staging2 = data.get("staging2", {})
	for level: String in data.get("support", {}):
		var entry: Variant = data.support[level]
		if entry is Dictionary:
			_support[level] = entry
	# 늦게 오는 선착대 (1착 구조대 — 2026-11-30): 시나리오가 편성의 arrive_s 를 바꿀 수 있다 {편성 id: 초}
	var late: Dictionary = data.get("first_due_delay", {})
	for s in units.squads:
		if late.has(s.key):
			s.arrive_s = float(late[s.key])
	_place_auto_vehicles(data)
	for a: Dictionary in data.get("arrivals", []):
		_add_schedule(str(a.get("squad", "")), roundi(float(a.get("time_s", 0)) / SimClock.TICK_DT), "후착")
		# 2착 안전센터 (SOP 103-2.1: 선착대 = 선착·2착 안전센터 + 1착 구조대 — 대기1단계에 들지 않는다)
		if bool(a.get("second_due", false)):
			_second_due[str(a.get("squad", ""))] = true


## 편성 spawn 이 "auto" 인 차량(1착 구조대의 구조공작차 등)을 건물에 가장 가까운 빈 도로 자리에 세운다 (2026-11-30).
## 다른 차량이 선 차로(y)에서 고르고, 다른 차량과 겹치지 않게 한다 — 시나리오마다 지도가 달라 고정 좌표를 쓰지 않는다.
## reserve = 선착 배치 선택지 자리를 비워 둘까 (출동 중에 아직 고르기 전). 자리 우선순위:
##   ① 모든 배치 선택지 자리·대기 장소를 피해서 ② 기본 배치 자리·대기 장소만 피해서 ③ 기본 배치 자리만 피해서 (대기 장소 맨 앞 — 후착대는 그 뒤로)
func _place_auto_vehicles(data: Dictionary, reserve := true) -> void:
	var auto: Array[Vehicle] = []
	for v in units.vehicles:
		if v.auto_spot:
			auto.append(v)
	if auto.is_empty():
		return
	var fp := building.footprint(building.levels()[0])
	var cx := float(fp.get_center().x)
	# 후보 차로: 다른 차량·선착 배치 선택지·대기 장소가 쓰는 차로 (모두 차가 다니는 길)
	var rows: Array[float] = []
	for v in units.vehicles:
		if not v.auto_spot and v.pos.y > 1.0 and not v.pos.y in rows:
			rows.append(v.pos.y)
	var approach: Dictionary = data.get("approach", {})
	for opt: Dictionary in approach.get("options", []):
		for spec: Dictionary in opt.get("vehicles", []):
			var py := int(spec.get("spawn", [0, 0])[1]) + 0.5
			if not py in rows:
				rows.append(py)
	for lane in _lanes:
		if not float(lane.y) + 0.5 in rows:
			rows.append(float(lane.y) + 0.5)
	var all_opts: Array[Rect2] = []
	var default_opt: Array[Rect2] = []
	if reserve:
		var first := units.vehicles_of_squad(0)
		var options: Array = approach.get("options", [])
		for oi in options.size():
			var specs: Array = options[oi].get("vehicles", [])
			for i in specs.size():
				var p: Array = specs[i].get("spawn", [0, 0])
				var length := first[i].length_cells if i < first.size() else 16.0
				var width := first[i].width_cells if i < first.size() else 5.0
				var r := Rect2(int(p[0]) + 0.5 - length * 0.5, int(p[1]) + 0.5 - width * 0.5, length, width).grow(_gap)
				all_opts.append(r)
				if oi == int(approach.get("default", 0)):
					default_opt.append(r)
	var staging := staging_rects()
	for v in auto:
		# 선착 배치를 고르면 replace_late_vehicles 가 다시 세우므로, 배치 선택지 자리는 비울 수 있을 때만 비운다
		var best := _auto_spot(v, rows, all_opts + staging, cx, auto)
		if best.x < 0.0:
			best = _auto_spot(v, rows, staging, cx, auto)
		if best.x < 0.0:
			best = _auto_spot(v, rows, default_opt, cx, auto)
		if best.x >= 0.0:
			v.pos = best
			v.prev_pos = best
			v.goal = best
		v.auto_spot = false


## 선착 배치를 고른 뒤: 아직 오지 않은 늦은 선착대(1착 구조대)의 자동 자리 차량을 그 배치에 맞춰 다시 세운다 (Placement)
func replace_late_vehicles(data: Dictionary) -> void:
	var any := false
	for v in units.vehicles:
		if v.auto_home and units.squads[v.squad_id].arrive_s > 0.0 and not _late_arrived(v):
			v.auto_spot = true
			v.pos = Vector2(-1000.0 - v.id * 100.0, -1000.0)
			any = true
	if any:
		_place_auto_vehicles(data, false)


## 그 늦은 차가 이미 현장에 들어왔는가
func _late_arrived(v: Vehicle) -> bool:
	for a in arriving:
		if int(a.vehicle) == v.id and bool(a.started):
			return true
	return false


## 차로(rows)에서 건물 가운데(cx)에 가장 가까운, 다른 차량·keep 자리와 겹치지 않는 자리. 없으면 (-1, -1)
func _auto_spot(v: Vehicle, rows: Array[float], keep: Array[Rect2], cx: float, auto: Array[Vehicle]) -> Vector2:
	var best := Vector2(-1, -1)
	var best_d := INF
	for y in rows:
		for x in building.width:
			var at := Vector2(x + 0.5, y)
			var d := absf(at.x - cx)
			if d >= best_d:
				continue
			var fpv := v.footprint(at)
			if not pathfinder.vehicle_fits(fpv):
				continue
			var r := Rect2(fpv[0], Vector2.ZERO)
			for q in fpv:
				r = r.expand(q)
			var clash := false
			for k in keep:
				clash = clash or r.intersects(k)
			for o in units.vehicles:
				if o == v or (o.auto_spot and auto.find(o) > auto.find(v)):
					continue
				var ofp := o.footprint()
				var orr := Rect2(ofp[0], Vector2.ZERO)
				for q in ofp:
					orr = orr.expand(q)
				clash = clash or r.intersects(orr.grow(_gap))
			if not clash:
				best = at
				best_d = d
	return best


## 도착 예정을 모두 지운다 (지휘 절차와 상관없는 테스트용)
## 시나리오 후착대 도착을 factor배 늦춘다 (악조건 난이도)
func delay_arrivals(factor: float) -> void:
	for s in _schedule:
		if str(s.get("reason", "")) == "후착":
			s.tick = roundi(int(s.tick) * factor)
	_schedule.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.tick) < int(b.tick))


func clear_schedule() -> void:
	_second_due.clear()
	for list: Array[Dictionary] in [_schedule, _queue]:
		for entry in list:
			_called.erase(entry.key)
	_schedule.clear()
	_queue.clear()


## 출동대 도착을 예약한다 (편성 key, 도착 틱). 이미 부른 출동대면 false
func schedule(key: String, tick: int, reason := "후착", second_due := false) -> bool:
	if second_due:
		_second_due[key] = true
	return _add_schedule(key, tick, reason)


func state_of(squad_id: int) -> State:
	return _state.get(squad_id, State.COMMITTED)


func is_en_route(squad_id: int) -> bool:
	return state_of(squad_id) == State.EN_ROUTE


func is_staged(squad_id: int) -> bool:
	return state_of(squad_id) == State.STAGED


## 도착한 뒤 지난 현장 시간(초). 후착대가 아니면(선착대·아직 안 옴) -1
func seconds_since_arrival(squad_id: int, tick: int) -> float:
	if not arrived_at.has(squad_id):
		return -1.0
	return (tick - int(arrived_at[squad_id])) * SimClock.TICK_DT


## 현장에 도착한 출동대인지 (대기 중 포함)
func on_scene(squad_id: int) -> bool:
	if squad_id >= 0 and squad_id < units.squads.size() and units.squads[squad_id].hidden:
		return false
	return state_of(squad_id) != State.EN_ROUTE


## 차가 실제로 현장에 섰는가 (최초 상황보고 ① 도착 출동대 — 2026-12-17 사용자 결정: 아직 오는 중인 구조1은 빼고 보고한다).
## 편성은 처음부터 있지만 차가 아직 들어오지 않은 선착대를 가른다. 차가 들어오는 연출이 없으면(테스트·봇) on_scene 과 같다
func truck_in(squad_id: int) -> bool:
	if not on_scene(squad_id):
		return false
	if not arrival_drive:
		return true
	if arriving.is_empty():
		return false
	for a in arriving:
		if not a.arrived and units.get_vehicle(int(a.vehicle)) == units.vehicles_of_squad(squad_id).front():
			return false
	return true


## 대기1단계 장소 (차로마다 셀 좌표 사각형, 화면 표시용)
func staging_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for lane in _lanes:
		out.append(Rect2(lane.x_min, lane.y + 0.5 - 2.5, building.width - lane.x_min, 5.0))
	return out


func support_options() -> Array[String]:
	var out: Array[String] = []
	out.assign(_support.keys())
	return out


## 도착 예정 (아직 지도에 나타나지 않은 출동대): [{name, eta_s, reason}]
func upcoming(tick: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pending: Array[Dictionary] = _queue.duplicate()
	pending.append_array(_schedule)
	for r in reserve:
		var rd: Dictionary = _roster.get(r.key, {})
		out.append({"name": str(rd.get("name", r.key)), "eta_s": 0.0, "reason": "%s 대기" % str(staging2.get("name", "자원대기소"))})
	for s in pending:
		var data: Dictionary = _roster.get(s.key, {})
		out.append({"name": str(data.get("name", s.key)), "eta_s": maxf(0.0, (s.tick - tick) * SimClock.TICK_DT), "reason": s.reason})
	return out


## 지원 요청. 아직 부르지 않은 출동대만 출동시킨다. 출동시킨 출동대 이름 목록을 돌려준다.
func request_support(level: String, tick: int) -> PackedStringArray:
	var names: PackedStringArray = []
	if not _support.has(level):
		return names
	support_level = level
	if support_tick < 0:
		support_tick = tick
	var entry: Dictionary = _support[level]
	var due := tick + roundi(float(entry.get("delay_s", 0)) / SimClock.TICK_DT)
	for key in entry.get("squads", []):
		if _add_schedule(str(key), due, "지원"):
			names.append(str(_roster[str(key)].get("name", key)))
	events.add(tick, "support_requested", {"level": level})
	if not names.is_empty():
		events.add(tick, "squad_dispatched", {"reason": "지원", "squads": "·".join(names), "eta_s": (due - tick) * SimClock.TICK_DT})
	return names


## 대기 해제 (투입 무전이 전달된 뒤 CommandSystem이 부른다)
func commit(squad_id: int, tick: int) -> void:
	if state_of(squad_id) != State.STAGED:
		return
	_state[squad_id] = State.COMMITTED
	events.add(tick, "squad_committed", {"squad": units.squads[squad_id].name})


## 이동 뒤: 도착 시각이 된 출동대를 들여보내고, 대기 장소에 선 출동대의 조를 내린다.
## 선착대 도착 (출동 지령 창을 닫을 때, CommandOrder "arrive"): 이미 편성된 출동대 차량을 지도 가장자리에서
## 한 대씩 들여보낸다 — 펌프차 먼저, 그다음 편성 순서대로 gap_s 간격. 조는 차를 타고 와서 차가 서면 내린다 (기획안 6-1)
## 출동 중(도착 전)에는 처음 차량·조가 현장에 보이지 않는다 (실제 플레이, apply_realism에서)
func prepare_arrival() -> void:
	if not arrival_drive:
		return
	for v in units.vehicles:
		v.away = true
	for c in units.crews:
		if not on_scene(c.squad_id):
			continue
		_riders[c.id] = c.leader.pos
		for ff in c.members():
			ff.aboard = true
			ff.path.clear()
	_board_commander()


## 선착대장을 선착 펌프차에 태운다 (차가 설 때까지 화면에 없고, 서면 조수석 문으로 내린다)
func _board_commander() -> void:
	if commander == null or commander.aboard or first_pump() == null:
		return
	commander.aboard = true
	commander.path.clear()
	_commander_dest = commander.pos


## 선착 펌프차 (없으면 첫 차량, 차량이 없으면 null)
func first_pump() -> Vehicle:
	for v in units.vehicles:
		if v.is_pump() and v.squad_id == 0:
			return v
	return units.vehicles[0] if not units.vehicles.is_empty() else null


func begin_arrival(tick: int, gap_s: float) -> void:
	if not arrival_drive or not arriving.is_empty():
		return
	_arrive_gap_ticks = roundi(gap_s / SimClock.TICK_DT)
	var order := arrival_order()
	for i in order.size():
		var v := order[i]
		var target := v.pos
		# 차가 향한 쪽 뒤로 지도 밖까지 물린 자리에서 출발한다. start = 진행 방향 오른쪽 차로의 출발 자리(도시 화면의 뒤차가
		# 이어받는 자리와 같다 — CityMassView.entry_of), edge = 차로를 옮기기 전 자리 (오른쪽 차로가 막혔을 때 곧장 들어오는 길)
		var edge := _edge_start(target, v.heading, v.length_cells)
		var start := entry_start(v, target, v.heading)
		# 늦게 오는 선착대(1착 구조대)는 arrive_s 뒤에 따로 들어온다 (2026-11-30)
		var late: float = units.squads[v.squad_id].arrive_s
		var start_tick := tick + roundi(late / SimClock.TICK_DT) if late > 0.0 else tick + i * _arrive_gap_ticks
		arriving.append({"vehicle": v.id, "target": target, "start": start, "edge": edge, "start_tick": start_tick,
			"started": false, "arrived": false, "late": late > 0.0})
		v.away = true
		v.pos = start
		v.prev_pos = start
	for c in units.crews:
		if not on_scene(c.squad_id) or _riders.has(c.id):
			continue
		_riders[c.id] = c.leader.pos
		for ff in c.members():
			ff.aboard = true
			ff.path.clear()
	_board_commander()


## 처음 차량이 들어오는 순서: 선착 펌프차 먼저, 그다음 편성 순서대로 (도시 화면의 출동 행렬도 이 순서).
## with_late 가 false 면 늦게 오는 선착대(1착 구조대 — 다른 곳에서 따로 출동)의 차량은 뺀다
func arrival_order(with_late := true) -> Array[Vehicle]:
	var order: Array[Vehicle] = []
	for v in units.vehicles:
		if v.is_pump() and v.squad_id == 0:
			order.append(v)
	for v in units.vehicles:
		if not v in order:
			order.append(v)
	if with_late:
		return order
	var out: Array[Vehicle] = []
	for v in order:
		if units.squads[v.squad_id].arrive_s <= 0.0:
			out.append(v)
	return out


## 차가 target에 heading 방향으로 설 때 지도 밖에서 출발하는 자리 (화면이 출동 행렬을 이 자리에 이어 붙인다).
## 진행 방향 오른쪽 차로로 들어오는 차는 그 차로 위 (2026-12-10)
func entry_start(v: Vehicle, target: Vector2, heading: Vector2) -> Vector2:
	var shift := _lane_shift(target, heading, v.width_cells)
	return _edge_start(target, heading, v.length_cells) + Vector2(-heading.y, heading.x) * shift


# --- 차선 (2026-12-10 사용자 결정: 역주행하지 않는다) ---
# 현장으로 들어오는 차는 진행 방향 오른쪽 차로를 달리고, 설 자리 바로 앞에서만 차로를 건너 선다.
# 현장 안에서 자리를 옮길 때는 차로를 가리지 않는다 (좁은 현장 — 우리나라 도로교통법의 우측 통행을 들어올 때만).

## 설 자리 target 을 지나는 차도 단면을 보고, 진행 방향 오른쪽 차로 가운데로 옮길 거리 (칸, 오른쪽 +).
## target 이 차도가 아니거나, 차도가 두 차로 폭이 안 되거나, 이미 오른쪽 차로면 0
func _lane_shift(target: Vector2, heading: Vector2, width: float) -> float:
	var right := Vector2(-heading.y, heading.x)
	var lv := building.levels()[0]
	if not _road_at(lv, target):
		return 0.0
	var lo := 0.0
	while _road_at(lv, target + right * (lo - 0.5)):
		lo -= 0.5
	var hi := 0.0
	while _road_at(lv, target + right * (hi + 0.5)):
		hi += 0.5
	var w := hi - lo + 0.5
	var center := (lo + hi) * 0.5
	if w < width * 2.0 or center <= 0.25:
		return 0.0
	return center + w * 0.25


func _road_at(lv: int, p: Vector2) -> bool:
	return building.cell(lv, floori(p.x), floori(p.y)) == BuildingData.Cell.ROAD


## 오른쪽 차로로 들어와 설 자리 앞에서 건너는 길 {start, points} (못 그렇게 오면 빈 것 — 예전처럼 곧장).
## start = 지도 밖 출발 자리(오른쪽 차로), points = [차로를 건너기 시작하는 점, target]
func _lane_route(v: Vehicle, start: Vector2, target: Vector2) -> Dictionary:
	var shift := _lane_shift(target, v.heading, v.width_cells)
	if shift <= 0.01:
		return {}
	var right := Vector2(-v.heading.y, v.heading.x)
	var along := maxf(v.length_cells, shift / tan(deg_to_rad(_dismount_num("lane_change_deg", 35.0))))
	var lane_start := start + right * shift
	var turn := target - v.heading * along + right * shift
	if (turn - lane_start).dot(v.heading) <= 0.0:
		return {}
	# 오른쪽 차로가 트였고, 건너는 길에 다른 차가 없어야 한다
	if _reach(v, lane_start, turn) < (turn - lane_start).dot(v.heading) - 0.01:
		return {}
	for i in range(1, 5):
		if _blocked(v, turn.lerp(target, i / 4.0)):
			return {}
	return {"start": lane_start, "points": [turn, target] as Array[Vector2]}


func _step_arrival(tick: int) -> void:
	_step_arrivals(tick)
	_dismount_rest()
	_step_alighting(tick)


func _step_arrivals(tick: int) -> void:
	for a in arriving:
		if a.arrived:
			continue
		var v := units.get_vehicle(int(a.vehicle))
		if not a.started:
			if tick < int(a.start_tick):
				continue
			a.started = true
			v.away = false
			var target: Vector2 = a.target
			# 진행 방향 오른쪽 차로로 와서 설 자리 앞에서 건넌다 (2026-12-10) — 그 길이 트였으면 먼저
			var edge: Vector2 = a.get("edge", v.pos)
			var lane := _lane_route(v, edge, target)
			if not lane.is_empty():
				v.pos = lane.start
				v.prev_pos = lane.start
				v.drive_route(lane.points, v.heading)
				continue
			# 오른쪽 차로가 막혔다 (2026-12-22 사용자: 차량은 차선을 지켜 움직인다 — 전에는 길 반대쪽 끝에서 마주 보고 들어와 역주행했다):
			# 역주행하지 않고 지도 밖 차로에서 기다렸다가 다시 본다. lane_wait_max_s 가 지나도 막혀 있으면 차로를 옮기기 전 자리에서 곧장
			# (같은 방향 — 먼저 선 차 뒤까지만 오고 운전원이 막혔다고 알린다)
			var two_lanes := _lane_shift(target, v.heading, v.width_cells) > 0.01
			var waited := (tick - int(a.get("wait_from", tick))) * SimClock.TICK_DT
			if two_lanes and waited < _dismount_num("lane_wait_max_s", 60.0):
				if not a.has("wait_from"):
					a["wait_from"] = tick
				a.started = false
				a.start_tick = tick + roundi(1.0 / SimClock.TICK_DT)
				v.away = true
				continue
			v.pos = edge
			v.prev_pos = edge
			var reach := _reach(v, v.pos, target)
			v.drive(reach)
			if reach < (target - v.pos).dot(v.heading) - 0.5:
				events.add(tick, "vehicle_blocked", {"vehicle": v.display_name(units.squads[v.squad_id].name), "driver": v.driver_label()})
			continue
		if not v.moving:
			a.arrived = true
			events.add(tick, "vehicle_arrived", {"vehicle": v.display_name(units.squads[v.squad_id].name), "driver": v.driver_label(),
				"squad": units.squads[v.squad_id].name, "squad_type": units.squads[v.squad_id].type, "vehicle_type": v.type})
			# 늦게 온 선착대 (1착 구조대): 도착 시각을 적어 아래 팀 줄이 깜빡인다 (후착대와 같은 표시)
			if bool(a.get("late", false)):
				arrived_at[v.squad_id] = tick
			# 그 출동대의 첫 차가 서면 조가 내린다 — 각자 문으로 내려 모이는 자리까지 걸어간다
			var with_commander := commander != null and commander.aboard and v == first_pump()
			if units.vehicles_of_squad(v.squad_id)[0] == v or with_commander:
				var riding: Array[Crew] = []
				var spots: Dictionary = {}
				if units.vehicles_of_squad(v.squad_id)[0] == v:
					for c in units.squads[v.squad_id].crews:
						if not _riders.has(c.id):
							continue
						riding.append(c)
						spots[c.id] = _riders[c.id]
						_riders.erase(c.id)
				_start_dismount(v, riding, spots, tick, with_commander)


## 차 v에 탄 사람들을 내린다: 사람마다 문을 정해 문 앞에 탄 채로 두고, 내릴 틱을 잡는다.
## 문은 rider_doors 순서 — 조수석(첫째)은 팀장 자리: 선착 펌프차는 선착대장, 후착 분대는 팀장. 그다음 조원 차례로.
## 문보다 사람이 많으면 같은 문으로 door_gap_s 뒤에 다음 사람이 내린다.
## spots = {조 id: 선두가 모이는 자리} (나머지는 그 오른쪽 칸에 차례로)
func _start_dismount(v: Vehicle, crews: Array[Crew], spots: Dictionary, tick: int, with_commander := false) -> void:
	var specs := rider_doors(v.type)
	var n := specs.size()
	var delay := roundi(_dismount_num("door_delay_s", 0.6) / SimClock.TICK_DT)
	var gap := roundi(_dismount_num("door_gap_s", 1.2) / SimClock.TICK_DT)
	# 타고 온 사람 [{ff, id, dest}]
	var riders: Array[Dictionary] = []
	if with_commander:
		if commander_post_fn.is_valid():
			var p: Vector2 = commander_post_fn.call()
			if p.x >= 0.0:
				_commander_dest = p
		riders.append({"ff": commander, "id": COMMANDER_ID, "dest": _commander_dest})
	for c in crews:
		var members := c.members()
		var spot: Vector2 = spots[c.id]
		var seats: Array[int] = []
		for i in members.size():
			if members[i].officer:
				seats.push_front(i)
			else:
				seats.append(i)
		for i in seats:
			riders.append({"ff": members[i], "id": members[i].id, "dest": spot + Vector2(i, 0)})
	var taken: Dictionary = {}  # 차례(wave) -> 이미 잡은 칸들
	var last: Array[Dictionary] = []
	for k in riders.size():
		var ff: Firefighter = riders[k].ff
		var dest: Vector2 = riders[k].dest
		# 문 수까지는 한 사람에 한 문. 그보다 많으면 뒷자리 문(둘째부터)으로 다음 차례에 — 조수석은 팀장 한 사람만 쓴다
		var pick := k
		var wave := 0
		if n > 0 and k >= n:
			var rear := maxi(1, n - 1)
			pick = (1 + (k - n) % rear) if n > 1 else 0
			@warning_ignore("integer_division")
			wave = 1 + (k - n) / rear
		if not taken.has(wave):
			taken[wave] = []
		var around: Array[Vector2i] = []
		var cell := Pathfinder.NO_CELL
		if n > 0:
			var spec: Dictionary = specs[pick]
			var want := door_point(v, spec)
			cell = _door_cell(ff.level, Vector2i(floori(want.x), floori(want.y)), taken[wave])
			if cell != Pathfinder.NO_CELL:
				around = _around(v, ff.level, Vector2(cell) + Vector2(0.5, 0.5), dest)
		ff.aboard = true
		ff.path.clear()
		if cell != Pathfinder.NO_CELL:
			(taken[wave] as Array).append(cell)
			ff.pos = Vector2(cell) + Vector2(0.5, 0.5)
		else:
			# 문 앞에 설 자리가 없으면 예전처럼 모이는 자리에 바로
			ff.pos = dest
		ff.prev_pos = ff.pos
		var entry := {"ff": int(riders[k].id), "tick": tick + delay + wave * gap, "dest": dest, "around": around}
		# 선착대장은 목록 끝에 (대원 id가 아니라서 — 목록 앞은 늘 대원)
		if int(riders[k].id) == COMMANDER_ID:
			last.append(entry)
		else:
			alighting.append(entry)
	alighting.append_array(last)


## 문 앞에 설 수 있는 가장 가까운 칸 (걸을 수 있고, 차체 밖이고, 같은 차례의 다른 사람이 잡지 않은 칸). 없으면 NO_CELL
func _door_cell(level: int, want: Vector2i, taken: Array) -> Vector2i:
	var reach := int(_dismount_num("door_search_cells", 3))
	for r in reach + 1:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c := want + Vector2i(dx, dy)
				if not c in taken and _standable(level, c):
					return c
	return Pathfinder.NO_CELL


## 문에서 내린 자리(from)에서 모이는 자리(dest)로 곧장 가면 차체를 지나게 될 때, 차를 뚫지 않게 가까운 끝(앞·뒤)을 돌아가는 칸 둘.
## 곧장 가도 되거나 돌아갈 자리가 막혀 있으면 빈 목록 (길찾기는 차량을 장애물로 보지 않는다)
func _around(v: Vehicle, level: int, from: Vector2, dest: Vector2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var fp := v.footprint()
	var crosses := v.contains(dest)
	for e in 4:
		if Geometry2D.segment_intersects_segment(from, dest, fp[e], fp[(e + 1) % 4]) != null:
			crosses = true
	if not crosses:
		return out
	var side_unit := Vector2(-v.heading.y, v.heading.x)
	var clear := _dismount_num("door_clear_cells", 0.6) + 0.5
	var reach := v.width_cells * 0.5 + clear
	var from_side := signf((from - v.pos).dot(side_unit))
	var dest_side := signf((dest - v.pos).dot(side_unit))
	if dest_side == 0.0:
		dest_side = -from_side
	var best: Array[Vector2i] = []
	var best_len := INF
	for end: float in [1.0, -1.0]:
		var tip := v.pos + v.heading * end * (v.length_cells * 0.5 + clear)
		var p1 := tip + side_unit * from_side * reach
		var p2 := tip + side_unit * dest_side * reach
		var c1 := Vector2i(floori(p1.x), floori(p1.y))
		var c2 := Vector2i(floori(p2.x), floori(p2.y))
		if not _standable(level, c1) or not _standable(level, c2):
			continue
		var length := from.distance_to(p1) + p1.distance_to(p2) + p2.distance_to(dest)
		if length < best_len:
			best_len = length
			best = [c1, c2]
	return best


## 내릴 틱이 된 대원을 내린다: 문 앞에 나타나 모이는 자리까지 걸어간다 (그사이 임무를 받았으면 그 길을 간다)
func _step_alighting(tick: int) -> void:
	var i := 0
	while i < alighting.size():
		var a := alighting[i]
		if tick < int(a.tick):
			i += 1
			continue
		alighting.remove_at(i)
		var ff: Firefighter = commander if int(a.ff) == COMMANDER_ID else units.firefighters[int(a.ff)]
		ff.aboard = false
		if ff.incapacitated or ff.is_moving():
			continue
		var dest: Vector2 = a.dest
		var goal := Vector3i(floori(dest.x), floori(dest.y), ff.level)
		if goal == ff.cell3():
			continue
		var path: Array[Vector3i] = []
		var at := ff.cell3()
		var ok := true
		var stops: Array[Vector3i] = []
		for c: Vector2i in a.around:
			stops.append(Vector3i(c.x, c.y, ff.level))
		stops.append(goal)
		for stop in stops:
			var leg := pathfinder.find_path(at, stop)
			if leg.is_empty():
				ok = false
				break
			path.append_array(leg if path.is_empty() else leg.slice(1))
			at = stop
		if ok and not path.is_empty():
			ff.set_path(path)
		else:
			# 길이 없으면 예전처럼 그 자리에 바로
			ff.pos = dest
			ff.prev_pos = dest


func _dismount_rest() -> void:
	# 차가 다 섰는데 아직 탄 조(자기 차가 없는 출동대)는 내린다
	if not _riders.is_empty() and not arriving.is_empty() and not vehicles_arriving():
		for id: int in _riders.keys():
			var c := units.get_crew(id)
			if _late_pending(c.squad_id):
				continue  # 자기 차(늦게 오는 구조공작차)를 타고 온다
			var spot: Vector2 = _riders[id]
			for i in c.members().size():
				c.members()[i].aboard = false
				c.members()[i].pos = spot + Vector2(i, 0)
				c.members()[i].prev_pos = c.members()[i].pos
			_riders.erase(id)
	# 차가 다 섰는데 선착대장이 아직 타고 있으면(내릴 차가 없었다) 지휘 자리에 내린다
	if commander != null and commander.aboard and not arriving.is_empty() and not vehicles_arriving() \
			and not alighting.any(func(a: Dictionary) -> bool: return int(a.ff) == COMMANDER_ID):
		commander.aboard = false
		commander.pos = _commander_dest
		commander.prev_pos = _commander_dest


## from에서 차 방향으로 target까지 막히지 않고 갈 수 있는 거리
func _reach(v: Vehicle, from: Vector2, target: Vector2) -> float:
	var dist := (target - from).dot(v.heading)
	var reach := 0.0
	var s := 0.0
	while s + 0.5 <= dist:
		s += 0.5
		if _blocked(v, from + v.heading * s):
			return reach
		reach = s
	return dist if not _blocked(v, target) else reach


## 차를 길을 따라 지도 밖으로 내보낸다 (구급차 병원 이송 — EmsSystem.leave_scene): 앞이 트였으면 앞으로, 막혔으면 뒤로 빠진다.
## 지도 밖에 닿으면 away. 양쪽 다 막혔으면 그 자리에서 바로 away (예전처럼)
func drive_off(v: Vehicle, tick: int) -> void:
	# 바닥 표시 자리에 선 차: 앞으로 비스듬히 큰길 차로로 나가 동쪽 끝으로 (2026-12-13)
	if zone_parked.has(v.id):
		var out := _zone_exit(v, float(zone_parked[v.id]))
		if not out.is_empty():
			zone_parked.erase(v.id)
			v.drive_route(out, Vector2.RIGHT)
			trips.append({"vehicle": v.id, "kind": "out"})
			events.add(tick, "vehicle_leaving", {"vehicle": v.display_name(units.squads[v.squad_id].name), "driver": v.driver_label()})
			return
	var fwd := _out_distance(v.pos, v.heading, v.length_cells)
	var back := _out_distance(v.pos, -v.heading, v.length_cells)
	if _reach(v, v.pos, v.pos + v.heading * fwd) >= fwd - 0.01:
		v.drive(fwd)
	elif _reach_dir(v, -v.heading, back) >= back - 0.01:
		v.drive(-back)
	else:
		v.away = true
		v.moving = false
		return
	trips.append({"vehicle": v.id, "kind": "out"})
	events.add(tick, "vehicle_leaving", {"vehicle": v.display_name(units.squads[v.squad_id].name), "driver": v.driver_label()})


## 떠났던 차를 길 끝에서 들여보내 spot 에 heading 방향으로 세운다 (EmsSystem.return_scene). 서면 탄 대원이 문으로 내린다.
## 들어올 자리가 막혀 못 들어오면 false (부르는 쪽이 그 자리에 둔다)
func drive_back(v: Vehicle, spot: Vector2, heading: Vector2, tick: int) -> bool:
	# 바닥 표시 자리로 돌아오는 차: 들어올 때처럼 큰길에서 꺾어 들어간다
	var zid := zone_of_type(v.type)
	if zid != "" and Rect2(building.zone_rect(zid)).has_point(spot) and _drive_into_zone(v, spot):
		v.away = false
		trips.append({"vehicle": v.id, "kind": "in"})
		return true
	v.heading = heading
	var start := _edge_start(spot, heading, v.length_cells)
	# 돌아오는 차도 오른쪽 차로로 와서 설 자리 앞에서 건넌다 (2026-12-10) — 그 길이 트였으면 먼저
	var lane := _lane_route(v, start, spot)
	if not lane.is_empty():
		v.away = false
		v.pos = lane.start
		v.prev_pos = lane.start
		v.drive_route(lane.points, v.heading)
		trips.append({"vehicle": v.id, "kind": "in"})
		return true
	# 막혔으면 반대쪽 끝에서 역주행해 들어오지 않는다 (2026-12-22) — 부르는 쪽이 그 자리에 둔다
	if _reach(v, start, spot) < (spot - start).dot(heading) - 0.5:
		return false
	v.pos = start
	v.prev_pos = start
	v.away = false
	v.drive((spot - start).dot(v.heading))
	trips.append({"vehicle": v.id, "kind": "in"})
	return true


func _step_trips(tick: int) -> void:
	for t in trips.duplicate():
		var v := units.get_vehicle(int(t.vehicle))
		if v == null or v.moving:
			continue
		trips.erase(t)
		if str(t.kind) == "out":
			v.away = true
			continue
		# 들어와 섰다: 탄 대원이 문으로 내려 차 뒤에 모인다
		var riding: Array[Crew] = []
		var spots: Dictionary = {}
		for c in units.squads[v.squad_id].crews:
			if c.leader.aboard:
				riding.append(c)
				spots[c.id] = v.rear_point(2.0 + riding.size())
		if not riding.is_empty():
			_start_dismount(v, riding, spots, tick)
		events.add(tick, "vehicle_back", {"vehicle": v.display_name(units.squads[v.squad_id].name), "driver": v.driver_label()})


## 떠나는 중·돌아오는 중인 차인가
func on_trip(vehicle_id: int) -> bool:
	return trips.any(func(t: Dictionary) -> bool: return int(t.vehicle) == vehicle_id)


## from 에서 dir 쪽으로 지도 밖에 차체가 다 나갈 때까지의 거리 (칸)
func _out_distance(from: Vector2, dir: Vector2, length: float) -> float:
	var bounds := Rect2(0, 0, building.width, building.height)
	var d := 0.0
	while bounds.has_point(from + dir * d):
		d += 1.0
	return d + length * 0.5 + 1.0


## _reach 의 방향을 바꾼 것 (뒤로 빠질 때)
func _reach_dir(v: Vehicle, dir: Vector2, dist: float) -> float:
	var keep := v.heading
	v.heading = dir
	var r := _reach(v, v.pos, v.pos + dir * dist)
	v.heading = keep
	return r


## target에서 dir 반대쪽으로 지도 밖까지 물린 출발 자리
func _edge_start(target: Vector2, dir: Vector2, length: float) -> Vector2:
	var bounds := Rect2(0, 0, building.width, building.height)
	var back := 0.0
	while bounds.has_point(target - dir * back):
		back += 1.0
	return target - dir * (back + length * 0.5 + 1.0)


## 이 자리에 다른 (이미 들어온) 차량과 겹치는가
func _blocked(v: Vehicle, center: Vector2) -> bool:
	var fp := v.footprint(center)
	var r := Rect2(fp[0], Vector2.ZERO)
	for p in fp:
		r = r.expand(p)
	for o in units.vehicles:
		if o == v or o.away:
			continue
		var ofp := o.footprint(o.final_goal() if o.moving else o.pos)
		var orr := Rect2(ofp[0], Vector2.ZERO)
		for p in ofp:
			orr = orr.expand(p)
		if r.grow(-0.05).intersects(orr):
			return true
	return false


## 들어오는 중인가 (차량이 아직 서지 않았거나, 선 차에서 대원이 내리는 중)
func arriving_now() -> bool:
	return vehicles_arriving() or not alighting.is_empty()


## 처음 차량 가운데 아직 서지 않은 것이 있는가
func vehicles_arriving() -> bool:
	# 늦게 오는 선착대 차량은 출발하기 전까지 세지 않는다 (그동안 다른 조·선착대장은 내리고 현장 활동이 시작된다)
	return arriving.any(func(a: Dictionary) -> bool: return not a.arrived and not (bool(a.get("late", false)) and not a.started))


## 그 출동대의 늦게 오는 차가 아직 서지 않았는가 (타고 오는 조를 먼저 내리지 않는다)
func _late_pending(squad_id: int) -> bool:
	for a in arriving:
		if bool(a.get("late", false)) and not a.arrived and units.get_vehicle(int(a.vehicle)).squad_id == squad_id:
			return true
	return false


func step(tick: int) -> void:
	_step_arrival(tick)
	_step_trips(tick)
	while not _schedule.is_empty() and _schedule[0].tick <= tick:
		var due: Dictionary = _schedule.pop_front()
		if staging2_tick >= 0:
			# 자원대기소 지정 뒤 도착: 자원대기소에서 기다린다 (SOP 103-2.2)
			reserve.append(due)
			events.add(tick, "squad_to_staging2", {"squad": str(_roster.get(due.key, {}).get("name", due.key)), "place": str(staging2.get("name", "자원대기소"))})
		else:
			_queue.append(due)
	# 자원대기소장이 대기1단계에 자리가 나면 한 대씩 앞으로 보낸다
	if not reserve.is_empty() and _queue.is_empty() and staged_squads().size() < staging_long_squads:
		var go: Dictionary = reserve.pop_front()
		go["reason"] = "자원대기소에서"
		_queue.append(go)
		events.add(tick, "staging2_release", {"squad": str(_roster.get(go.key, {}).get("name", go.key)), "place": str(staging2.get("name", "자원대기소"))})
	while not _queue.is_empty():
		if not _try_enter(_queue[0], tick):
			break
		_queue.pop_front()
	for squad in units.squads:
		if state_of(squad.id) == State.EN_ROUTE and _all_stopped(squad.id):
			_dismount(squad, tick)
	_check_staging_long(tick)


## 대기1단계가 길어졌는가: 대기 중인 출동대가 staging_long_squads 이상이고 가장 먼저 온 출동대가 staging_long_ticks 넘게
## 기다렸으면 한 번 알린다 → 자원대기소 지정 카드 (SOP 103-2.2 "대기1단계가 장기화될 경우")
func _check_staging_long(tick: int) -> void:
	if _long_asked or staging2.is_empty() or staging2_tick >= 0:
		return
	var waiting := staged_squads()
	if waiting.size() < staging_long_squads:
		return
	var first := tick
	for id in waiting:
		first = mini(first, int(arrived_at.get(id, tick)))
	if tick - first < staging_long_ticks:
		return
	_long_asked = true
	events.add(tick, "staging_long", {"count": waiting.size(), "place": staging_name, "crew": "상황실"})


## 대기 중(대기1단계)인 출동대 id (도착 순서)
func staged_squads() -> Array[int]:
	var out: Array[int] = []
	for squad in units.squads:
		if state_of(squad.id) == State.STAGED:
			out.append(squad.id)
	out.sort_custom(func(a: int, b: int) -> bool: return int(arrived_at.get(a, 0)) < int(arrived_at.get(b, 0)))
	return out


## 자원대기소 지정 (대기2단계): 이후 도착하는 출동대는 staging2 차로에 선다. 지정했으면 true
func set_staging2(tick: int) -> bool:
	if staging2.is_empty() or staging2_tick >= 0:
		return false
	staging2_tick = tick
	# 자리가 없어 길에서 기다리던 출동대도 자원대기소로
	for q in _queue:
		reserve.append(q)
		events.add(tick, "squad_to_staging2", {"squad": str(_roster.get(q.key, {}).get("name", q.key)), "place": str(staging2.get("name", "자원대기소"))})
	_queue.clear()
	var waiting := staged_squads()
	staging2_lead = units.squads[waiting[0]].name if not waiting.is_empty() else "다음 도착 출동대"
	events.add(tick, "staging2_set", {"place": str(staging2.get("name", "자원대기소")), "lead": staging2_lead, "crew": "현장지휘관"})
	return true


# --- 바닥 표시 자리 (2026-12-13 사용자 결정: 구급차는 구급차·환자 자리, 지휘차는 현장지휘소 자리) ---
# 자리는 큰길 건너 띠에 있다. 차는 지도 서쪽 끝에서 큰길의 동쪽으로 가는 차로(우측 통행 — 길 건너 쪽 차로)로 달려와
# 설 자리 앞에서 오른쪽으로 비스듬히 꺾어 들어가 동쪽을 보고 선다. 나갈 때는 앞으로 꺾어 그 차로로 동쪽 끝까지.
# 동쪽 옆길의 대기 줄을 지나지 않는다. 자리가 없거나 길이 막히면 예전처럼 대기 줄.

## 차종이 서는 바닥 표시 자리 id (dismount.json zone_parking). 없으면 ""
static func zone_of_type(type: String) -> String:
	var zp: Dictionary = dismount_config().get("zone_parking", {})
	return str((zp.get("types", {}) as Dictionary).get(type, ""))


## 이 차종이 바닥 표시 자리에 설 곳 (차 가운데, 동쪽을 본다). 동쪽 끝부터 채운다. 없거나 들어갈 길이 막혔으면 (-1, -1)
## taken = 이번에 이미 잡은 자리 (같은 출동대의 다른 차)
func _zone_spot_for(type: String, taken: Array) -> Vector2:
	var zid := zone_of_type(type)
	var stats: Dictionary = units.vehicle_stats.get(type, {})
	if zid == "" or stats.is_empty():
		return Vector2(-1, -1)
	var zone := Rect2(building.zone_rect(zid))
	if zone.size.x <= 0.0:
		return Vector2(-1, -1)
	var probe := Vehicle.new()
	probe.id = -100
	probe.heading = Vector2.RIGHT
	probe.length_cells = float(stats.length_m) / units.cell_size_m
	probe.width_cells = float(stats.width_m) / units.cell_size_m
	var y := zone.get_center().y
	var x := zone.end.x - 0.5 - probe.length_cells * 0.5
	while x - probe.length_cells * 0.5 >= zone.position.x:
		var at := Vector2(x, y)
		x -= 1.0
		if not _zone_ground_ok(probe, at) or _blocked(probe, at):
			continue
		var clash := false
		for t: Vector2 in taken:
			clash = clash or t.distance_to(at) < probe.length_cells + _gap
		if clash:
			continue
		if _zone_route(probe, at).is_empty():
			continue
		return at
	return Vector2(-1, -1)


## 차체가 밟는 칸이 모두 바깥 땅(보도·도로·마당)인가 — 바닥 표시 자리는 보도 포장이라 vehicle_fits(차도만)를 쓰지 않는다
func _zone_ground_ok(v: Vehicle, at: Vector2) -> bool:
	var lv := building.levels()[0]
	for p in v.footprint(at):
		var c := building.cell(lv, floori(p.x), floori(p.y))
		if not c in [BuildingData.Cell.ROAD, BuildingData.Cell.SIDEWALK, BuildingData.Cell.GROUND]:
			return false
	return true


## 자리 target 북쪽 큰길의 동쪽으로 가는 차로 가운데 y. 큰길이 없으면 -1
func _zone_lane_y(target: Vector2) -> float:
	var lv := building.levels()[0]
	var x := floori(target.x)
	var y := floori(target.y)
	var bottom := -1
	for k in 24:
		if building.cell(lv, x, y - k) == BuildingData.Cell.ROAD:
			bottom = y - k
			break
	if bottom < 0:
		return -1.0
	var top := bottom
	while top > 0 and building.cell(lv, x, top - 1) == BuildingData.Cell.ROAD:
		top -= 1
	var w := float(bottom - top + 1)
	return float(bottom + 1) - w * 0.25


## 서쪽 끝에서 큰길 차로로 와서 target 앞에서 꺾어 들어가는 길 {start, points}. 막혔으면 빈 것
func _zone_route(v: Vehicle, target: Vector2) -> Dictionary:
	var lane_y := _zone_lane_y(target)
	if lane_y < 0.0:
		return {}
	var keep := v.heading
	v.heading = Vector2.RIGHT
	var along := maxf(v.length_cells, (target.y - lane_y) / tan(deg_to_rad(_dismount_num("lane_change_deg", 35.0))))
	var turn := Vector2(target.x - along, lane_y)
	var start := Vector2(-v.length_cells * 0.5 - 1.0, lane_y)
	var ok := turn.x > start.x and _reach(v, start, turn) >= turn.x - start.x - 0.01
	if ok:
		var dir := (target - turn).normalized()
		v.heading = dir
		for i in range(1, 5):
			ok = ok and not _blocked(v, turn.lerp(target, i / 4.0))
	v.heading = keep
	if not ok:
		return {}
	return {"start": start, "points": [turn, target] as Array[Vector2], "lane_y": lane_y}


## 차 v 를 서쪽 끝에서 바닥 표시 자리 spot 으로 들여보낸다. 길이 막혔으면 false
func _drive_into_zone(v: Vehicle, spot: Vector2) -> bool:
	var route := _zone_route(v, spot)
	if route.is_empty():
		return false
	v.heading = Vector2.RIGHT
	v.pos = route.start
	v.prev_pos = route.start
	v.drive_route(route.points, Vector2.RIGHT)
	zone_parked[v.id] = float(route.lane_y)
	return true


## 바닥 표시 자리에서 나가는 길: 앞으로 비스듬히 큰길 차로로, 그 차로로 동쪽 끝까지. 막혔으면 빈 것
func _zone_exit(v: Vehicle, lane_y: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var along := maxf(v.length_cells, (v.pos.y - lane_y) / tan(deg_to_rad(_dismount_num("lane_change_deg", 35.0))))
	var turn := Vector2(v.pos.x + along, lane_y)
	var end := Vector2(building.width + v.length_cells * 0.5 + 1.0, lane_y)
	var keep := v.heading
	v.heading = (turn - v.pos).normalized()
	var ok := true
	for i in range(1, 5):
		ok = ok and not _blocked(v, v.pos.lerp(turn, i / 4.0))
	v.heading = Vector2.RIGHT
	ok = ok and _reach(v, turn, end) >= end.x - turn.x - 0.01
	v.heading = keep
	if ok:
		out.append(turn)
		out.append(end)
	return out


## 지휘대 도착 (CommandTransfer): 지휘차가 현장지휘소 자리로 들어온다. 조는 없다 (지휘대장은 플레이어가 이양받는다).
## 자리·길이 없으면 대기 줄 맨 끝에. 들어온 차 (없으면 null)
func enter_command_car(name: String, rank: String) -> Vehicle:
	var data := {"id": "command_unit", "name": name, "type": "지휘대", "color": "#e8531c",
		"vehicles": [{"type": "지휘차", "driver": {"rank": rank}}]}
	if not units.vehicle_stats.has("지휘차"):
		return null
	var squad := units.add_squad(data, false)
	squad.arrival = "후착"
	squad.hidden = true
	_state[squad.id] = State.COMMITTED
	var v: Vehicle = units.vehicles_of_squad(squad.id)[0]
	var spot := _zone_spot_for(v.type, [])
	if spot.x >= 0.0 and _drive_into_zone(v, spot):
		return v
	var plan := _plan_stops(data.vehicles)
	if plan.is_empty():
		v.away = true
		return v
	v.heading = Vector2.LEFT
	v.pos = Vector2(building.width + v.length_cells * 0.5, plan[0].y)
	v.prev_pos = v.pos
	v.drive(v.pos.x - plan[0].x)
	return v


## 현장에 온 지휘차 (없으면 null)
func command_car() -> Vehicle:
	for v in units.vehicles:
		if v.type == "지휘차" and not v.away:
			return v
	return null


# --- 내부 ---

func _add_schedule(key: String, tick: int, reason: String) -> bool:
	if key == "" or _called.has(key):
		return false
	if not _roster.has(key):
		push_error("후착대 편성에 '%s'가 없습니다." % key)
		return false
	_called[key] = true
	var entry := {"tick": tick, "key": key, "reason": reason}
	var i := 0
	while i < _schedule.size() and _schedule[i].tick <= tick:
		i += 1
	_schedule.insert(i, entry)
	return true


## 출동대의 모든 차량이 대기 장소에 설 자리가 있으면 들여보낸다.
func _try_enter(entry: Dictionary, tick: int) -> bool:
	var data: Dictionary = _roster[entry.key]
	# 구급차·지휘차는 바닥 표시 자리부터 (2026-12-13). 자리가 없거나 길이 막히면 대기 줄
	var all_v: Array = data.get("vehicles", [])
	var zone_spots: Dictionary = {}  # 차 순번 -> 설 자리
	var lane_v: Array = []
	for i in all_v.size():
		var spot := _zone_spot_for(str(all_v[i].get("type", "")), zone_spots.values())
		if spot.x >= 0.0:
			zone_spots[i] = spot
		else:
			lane_v.append(all_v[i])
	var plan := _plan_stops(lane_v)
	if plan.size() < lane_v.size():
		if not entry.get("full_logged", false):
			entry["full_logged"] = true
			events.add(tick, "staging_full", {"squad": str(data.get("name", ""))})
		return false
	var squad := units.add_squad(data, false)
	squad.arrival = "후착"
	_state[squad.id] = State.EN_ROUTE
	var vehicles := units.vehicles_of_squad(squad.id)
	# 같은 차로에 이미 들어오는 차량이 있으면 그 뒤에서 출발한다
	var lane_tail: Dictionary = {}
	var k := 0
	for i in vehicles.size():
		var v := vehicles[i]
		if zone_spots.has(i) and _drive_into_zone(v, zone_spots[i]):
			continue
		if k >= plan.size():
			# 바닥 자리 길이 그새 막혔고 대기 줄 자리도 없다 — 지도 밖에서 기다린다 (드묾)
			v.away = true
			continue
		var stop: Vector2 = plan[k]
		k += 1
		if not lane_tail.has(stop.y):
			var tail := 0.0
			for r in _lane_obstacles(stop.y, v.width_cells, false):
				tail = maxf(tail, r.end.x)
			lane_tail[stop.y] = tail
		var start_x := maxf(building.width + v.length_cells * 0.5, lane_tail[stop.y] + v.length_cells * 0.5 + _gap)
		lane_tail[stop.y] = start_x + v.length_cells * 0.5
		v.heading = Vector2.LEFT
		v.pos = Vector2(start_x, stop.y)
		v.prev_pos = v.pos
		v.drive(start_x - stop.x)
	events.add(tick, "squad_arriving", {"squad": squad.name, "reason": entry.reason})
	return true


## 차량마다 설 자리 (차체 중심). 앞에서부터 차례로 채운다. 자리가 없는 차량부터는 빠진다.
func _plan_stops(vehicle_list: Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var taken: Array[Rect2] = []  # 이번 계획에서 이미 잡은 자리
	for v_data: Dictionary in vehicle_list:
		var stats: Dictionary = units.vehicle_stats.get(str(v_data.get("type", "")), {})
		if stats.is_empty():
			continue
		var length := float(stats.length_m) / units.cell_size_m
		var width := float(stats.width_m) / units.cell_size_m
		var found := false
		for lane in _lanes:
			var y: float = lane.y + 0.5
			var front: float = lane.x_min
			var blocks := _lane_obstacles(y, width)
			for t in taken:
				if absf(t.get_center().y - y) < 0.01:
					blocks.append(t)
			for r in blocks:
				if r.end.x + _gap > front:
					front = r.end.x + _gap
			if front + length > building.width:
				continue
			var center := Vector2(front + length * 0.5, y)
			var probe := Vehicle.new()
			probe.heading = Vector2.LEFT
			probe.length_cells = length
			probe.width_cells = width
			if not pathfinder.vehicle_fits(probe.footprint(center)):
				continue
			out.append(center)
			taken.append(Rect2(front, y - width * 0.5, length, width))
			found = true
			break
		if not found:
			break
	return out


## 차로 띠(y ± 폭/2)에 걸친 차량의 범위. at_goal이면 움직이는 차량은 멈출 자리로 본다
## (설 자리 계산용. 지금 자리는 곧 비므로 빼고, 출발 위치는 at_goal = false로 따로 구한다)
func _lane_obstacles(y: float, width: float, at_goal := true) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for v in units.vehicles:
		var fp := v.footprint(v.goal if v.moving and at_goal else v.pos)
		var r := Rect2(fp[0], Vector2.ZERO)
		for p in fp:
			r = r.expand(p)
		if r.position.y < y + width * 0.5 and r.end.y > y - width * 0.5:
			out.append(r)
	return out


func _all_stopped(squad_id: int) -> bool:
	for v in units.vehicles_of_squad(squad_id):
		if v.moving:
			return false
	return true


## 첫 차량 옆(보도 쪽)에 조를 내린다.
func _dismount(squad: Squad, tick: int) -> void:
	var data: Dictionary = _roster.get(squad.key, {})
	var vehicles := units.vehicles_of_squad(squad.id)
	var people := 0
	var level := building.levels()[0]
	var crews: Array = data.get("crews", [])
	var made: Array[Crew] = []
	var spots: Dictionary = {}
	for i in crews.size():
		var spawn := Vector2i(roundi(vehicles[0].pos.x) - 3 + i * 3, 0) if not vehicles.is_empty() else Vector2i.ZERO
		if not vehicles.is_empty():
			spawn.y = floori(vehicles[0].pos.y - vehicles[0].width_cells * 0.5) - 1
			# 바닥 표시 자리에 선 차(동쪽을 봄)는 조수석 쪽(남쪽 — 화면 앞쪽)에 모인다 (2026-12-13)
			if zone_parked.has(vehicles[0].id):
				spawn.y = floori(vehicles[0].pos.y + vehicles[0].width_cells * 0.5) + 1
		spawn = _free_cell(level, spawn)
		var crew := units.add_crew(squad, crews[i], spawn, level)
		for ff in crew.members():
			conditions.init_member(ff)
			people += 1
		made.append(crew)
		spots[crew.id] = crew.leader.pos
	# 각자 문으로 내려 차 옆(보도 쪽) 모이는 자리까지 걸어간다
	if not vehicles.is_empty():
		_start_dismount(vehicles[0], made, spots, tick)
	# 2착 안전센터는 대기1단계를 거치지 않는다 (SOP 103-2.1) — 도착 보고만 하고 바로 현장 활동 (투입 무전 없이 명령을 받는다)
	var direct: bool = _second_due.has(squad.key)
	_state[squad.id] = State.COMMITTED if direct else State.STAGED
	arrived_at[squad.id] = tick
	var kinds: PackedStringArray = []
	for v in vehicles:
		kinds.append(v.type)
	events.add(tick, "squad_staged", {
		"squad": squad.name,
		"squad_type": squad.type,
		"people": people,
		"vehicles": "·".join(kinds) if not kinds.is_empty() else "차량 없음",
		"place": staging_name,
		"direct": direct,
		# SOP 용어 '대기1단계' — 현장지휘관이 지휘권을 선언한 뒤의 대기다. 선언 전에 도착하면 선언을 재촉한다 (2025 차이 A10)
		"undeclared": declared_fn.is_valid() and not bool(declared_fn.call()),
	})
	_driver_takes_hydrant(squad, tick)


## 후착대 운전원은 도착 즉시 소화전을 점령한다 (SOP 200-3.1.2.2, 103-2.1.4): 그 출동대의 펌프차가 가장 가까운 쓸 수 있는 소화전으로.
## 지휘관이 그 차에 다른 지시를 내리면 그 지시를 따른다 (평소의 차량 명령)
func _driver_takes_hydrant(squad: Squad, tick: int) -> void:
	if water == null or building.hydrants.is_empty():
		return
	for v in units.vehicles_of_squad(squad.id):
		if not v.is_pump() or v.away or v.hydrant >= 0:
			continue
		var best := -1
		var best_d := INF
		for i in building.hydrants.size():
			# 수관이 다 찬 소화전은 건너뛴다 (2026-12-22 — 소화전 하나에 2개)
			if i in water.hydrants_out or water.hydrant_full(i, v.id):
				continue
			var d := v.pos.distance_to(Vector2(building.hydrants[i]))
			if d < best_d:
				best_d = d
				best = i
		if best < 0:
			return
		events.add(tick, "driver_hydrant", {"vehicle": v.display_name(squad.name), "driver": v.driver_label()})
		water.connect_hydrant(v.id, best, tick)
		# 이어서 선착대에 급수 (중계 송수, 2026-11-30): 소화전 점령이 끝나면 선착 펌프차까지 수관을 깐다
		var first := first_pump()
		if first and first != v and first.is_pump() and v.relay_lpm > 0.0:
			water.relay_after_hydrant[v.id] = first.id
		return


## 조장·짝이 설 수 있는 가까운 칸 (걸을 수 있고 차체 밖)
func _free_cell(level: int, want: Vector2i) -> Vector2i:
	for r in 6:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c := want + Vector2i(dx, dy)
				if _standable(level, c) and _standable(level, c + Vector2i.RIGHT):
					return c
	return want


func _standable(level: int, c: Vector2i) -> bool:
	if not pathfinder.passable(level, c.x, c.y):
		return false
	var p := Vector2(c) + Vector2(0.5, 0.5)
	for v in units.vehicles:
		if v.contains(p):
			return false
	return true
