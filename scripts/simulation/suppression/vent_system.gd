class_name VentSystem
extends RefCounted
## 송풍기 양압배연 (기획안 P3·R11, 소방전술 화재1 배연전술 — 양압배연). 송풍기는 여러 대 — 차마다 실린 수(data/units/vehicles.json ppv_fans).
##   - 바깥 출입문: 운전원 1명이 차에서 꺼내 바퀴 달린 송풍기를 끌고 문 앞까지 간다 (2026-12-09 사용자 결정 — 12-08의 둘이 들기 대신).
##     펌프차가 방수 중이면 펌프차 운전원은 조작반을 떠나지 않는다 → 다른 차(물탱크차) 운전원
##   - 안쪽 문: 고른 진압대·구조대 조(2인1조)가 차에 가서 송풍기를 꺼내 그 문 앞에 놓고 지킨다 (다른 명령을 주면 끈다)
##   - 배출구(깨진·열린 창, 다른 열린 바깥 문)가 있으면 송풍기 자리에서부터 바람길 구획의 연기가 서서히 걷힌다 —
##     걷힘 선두가 ppv_front_mps 로 나아가고, 선두가 닿은 만큼 그 구획 연기가 줄어든다
##   - 배출구가 없으면 연기가 빠지지 않는다 → "배출구 없음" 보고. 바람길에 타는 구획이 있으면 불이 배출구 쪽으로 커질 수 있다
## 수치는 data/fire/fire_params.json (ppv_*) — 운반·설치 시간·걷힘 빠르기는 게임 설정값 (SOP에 없음)

## 송풍기 한 대
class Fan:
	extends RefCounted
	var uid := 0
	## 놓는 문 (개구부 index)
	var opening := -1
	var level := 1
	## 송풍기를 놓는 칸과 바람 방향 (놓는 칸 → 문)
	var spot := Vector2i.ZERO
	var dir := Vector2.DOWN
	## 바깥 출입문인가 (운전원이 나른다)
	var outside := true
	## 바람이 처음 들어가는 구획
	var room := -1
	## 나르고 지키는 조 (안쪽 문). 바깥 송풍기는 -1
	var crew_id := -1
	## 송풍기를 꺼낸 차
	var source := -1
	## 나르는 운전원의 차 (바깥 문, 0~2대)
	var carriers: Array[int] = []
	## fetch(차로 가는 중) → load(꺼내는 중) → carry(나르는 중) → setup(설치 중) → on(가동)
	var state := "fetch"
	var remain := 0.0
	var total := 0.0
	## 운전원 운반 그림: a = 꺼내는 차 후면, b = 놓는 자리, rears = 운전원마다 자기 차 후면, p = 구간 끝 비율 [꺼냄, 나름, 설치]
	var plan := {}
	var forced := false
	## 걷힘 선두 (칸, 놓는 자리 가운데에서)
	var front := 0.0
	## 지금 바람길 구획과 배출구 유무
	var rooms: Array[int] = []
	var exhaust := false
	var warned_exhaust := false
	var warned_fire := false
	## 제자리에 오지 못한 시간 (길이 막힘 판정)
	var stuck_s := 0.0
	## 구획 → Vector2(가까운 거리, 먼 거리) 칸
	var dist := {}

	func active() -> bool:
		return state == "on"

	func center() -> Vector2:
		return Vector2(spot) + Vector2(0.5, 0.5)


var fire: FireSim
var units: UnitSystem
var events: SimEventLog
## 펌프차가 방수 중인지 (운전원이 조작반을 떠날 수 없다) — sim_world 가 넣는다
var water: WaterSystem
var fans: Array[Fan] = []
var _next_uid := 1
var _pf: Pathfinder
var _tau_s: float
var _cool_factor: float
var _o2_boost: float
var _front_cps: float
var _carry_cps: float
var _unload_s: float
var _setup_s: float
var _alone_k: float

## 예전 한 대 방식과 맞추는 값 (질문 카드·시험): 가장 최근 송풍기
var opening: int:
	get:
		var f := latest()
		return f.opening if f else -1
var active: bool:
	get:
		var f := latest()
		return f != null and f.active()
var forced: bool:
	get:
		return fans.any(func(f: Fan) -> bool: return f.forced)


func _init(p_fire: FireSim, p_units: UnitSystem, config: FireConfig, p_events: SimEventLog) -> void:
	fire = p_fire
	units = p_units
	events = p_events
	_tau_s = config.value("ppv_clear_tau_s")
	_cool_factor = config.value("ppv_cool_per_s")
	_o2_boost = config.value("ppv_fire_o2_boost")
	var cell := fire.building.cell_size_m
	_front_cps = config.value("ppv_front_mps") / cell
	_carry_cps = config.value("ppv_carry_mps") / cell
	_unload_s = config.value("ppv_unload_s")
	_setup_s = config.value("ppv_setup_s")
	_alone_k = config.value("ppv_alone_factor")


func latest() -> Fan:
	return fans[fans.size() - 1] if not fans.is_empty() else null


func get_fan(uid: int) -> Fan:
	for f in fans:
		if f.uid == uid:
			return f
	return null


## 조가 나르거나 지키는 송풍기 (없으면 null)
func fan_of_crew(crew_id: int) -> Fan:
	for f in fans:
		if f.crew_id == crew_id and crew_id >= 0:
			return f
	return null


## 그 문에 놓인(놓이는 중인) 송풍기
func fan_at_opening(oi: int) -> Fan:
	for f in fans:
		if f.opening == oi:
			return f
	return null


## 운전원이 나르는 송풍기 (그 차의 v.work.fan)
func fan_of_vehicle(vid: int) -> Fan:
	for f in fans:
		if vid in f.carriers:
			return f
	return null


## 송풍기를 놓을 수 있는가 — 지시와 화면 미리보기(반투명 송풍기)가 같이 쓴다.
## {ok, reason, outside, spot, dir, room, carriers, source, seconds, text}
func plan(crew_id: int, target: Vector3i, pathfinder: Pathfinder = null) -> Dictionary:
	var o := fire.opening_at(target)
	if o == null or o.kind != Opening.Kind.DOOR:
		return {"ok": false, "reason": "송풍기는 문 앞에 놓습니다"}
	if fan_at_opening(o.index) != null:
		return {"ok": false, "reason": "이 문에는 이미 송풍기가 있습니다 — 누르면 끕니다", "stop": true}
	var geo := _geometry(o, crew_id, pathfinder if pathfinder else _pf)
	if geo.is_empty():
		return {"ok": false, "reason": "송풍기를 놓을 자리가 없습니다"}
	var out := {"ok": true, "outside": o.room_b == Opening.OUTSIDE, "spot": geo.spot, "dir": geo.dir, "room": geo.room, "level": o.level}
	if out.outside:
		var pick := _drivers_for(o.level, Vector2(geo.spot) + Vector2(0.5, 0.5))
		if not str(pick.get("reason", "")).is_empty():
			return {"ok": false, "reason": pick.reason, "spot": geo.spot, "dir": geo.dir, "level": o.level}
		var times := _driver_times(pick.carriers, pick.source, Vector2(geo.spot) + Vector2(0.5, 0.5), o.level, pathfinder if pathfinder else _pf)
		out.carriers = pick.carriers
		out.source = pick.source
		out.seconds = times.total
		var who: Array[String] = []
		for vid: int in pick.carriers:
			who.append(units.get_vehicle(vid).short_name + " 운전원")
		out.text = "%s이 %s에서 꺼내 끌고 감 (약 %d초)" % [" · ".join(who), units.get_vehicle(pick.source).short_name, roundi(times.total)]
		return out
	var c := units.get_crew(crew_id)
	if c == null or c.leader.incapacitated:
		return {"ok": false, "reason": "안쪽 문은 송풍기를 나를 조를 먼저 고르세요", "spot": geo.spot, "dir": geo.dir, "level": o.level}
	var t := units.squads[c.squad_id].type
	if not t in ["진압대", "구조대"]:
		return {"ok": false, "reason": "송풍기는 진압대·구조대 조가 나릅니다", "spot": geo.spot, "dir": geo.dir, "level": o.level}
	var src := _source_for(c)
	if src < 0:
		return {"ok": false, "reason": "남은 송풍기가 없습니다 (펌프차·물탱크차에 1대씩)", "spot": geo.spot, "dir": geo.dir, "level": o.level}
	out.source = src
	out.text = "%s이(가) %s에서 송풍기를 가져와 설치" % [units.crew_name(c), units.get_vehicle(src).short_name]
	return out


## 송풍기 설치 지시 (EquipmentCommand "ppv"): 바깥 문은 운전원이, 안쪽 문은 그 조가 나른다. 놓을 수 없으면 알리고 false
func order(p_crew: int, target: Vector3i, pathfinder: Pathfinder, tick: int) -> bool:
	_pf = pathfinder
	var p := plan(p_crew, target, pathfinder)
	if not p.ok:
		events.add(tick, "ppv_no_door", {"crew": _crew_name(p_crew), "reason": str(p.reason)})
		return false
	var o := fire.opening_at(target)
	var f := Fan.new()
	f.uid = _next_uid
	_next_uid += 1
	f.opening = o.index
	f.level = o.level
	f.spot = p.spot
	f.dir = p.dir
	f.room = p.room
	f.outside = p.outside
	f.source = int(p.source)
	if f.outside:
		f.carriers = p.carriers
		var times := _driver_times(f.carriers, f.source, f.center(), f.level, pathfinder)
		f.state = "carry"
		f.total = times.total
		f.remain = f.total
		f.plan = times
		units.get_vehicle(f.source).fans -= 1
		for i in f.carriers.size():
			var v := units.get_vehicle(f.carriers[i])
			v.work = {"kind": "fan", "label": "송풍기 운반", "remain": f.total, "total": f.total, "fan": f.uid, "slot": i,
				"people": f.carriers.size(), "target": -1}
		fans.append(f)
		var who: Array[String] = []
		for vid in f.carriers:
			who.append(units.get_vehicle(vid).driver_label())
		events.add(tick, "ppv_carry", {"drivers": " · ".join(who), "room": _room_name(f.room), "seconds": roundi(f.total)})
		return true
	cancel(p_crew, tick, false)
	f.crew_id = p_crew
	f.state = "fetch"
	fans.append(f)
	var src := units.get_vehicle(f.source)
	var rear := src.rear_point(1.0)
	units.order_move([p_crew] as Array[int], Vector3i(floori(rear.x), floori(rear.y), src.level), pathfinder)
	events.add(tick, "ppv_fetch", {"crew": _crew_name(p_crew), "vehicle": src.short_name, "room": _room_name(f.room)})
	return true


## 조에게 다른 명령: 그 조의 송풍기를 끈다 (바깥 송풍기는 운전원 것이라 그대로)
func cancel(p_crew: int, tick: int, report := true) -> void:
	var f := fan_of_crew(p_crew)
	if f:
		stop_fan(f.uid, tick, report)


## 송풍기 끄기·치우기: 차에 되돌린다 (그 자리에서 다시 싣는 시간은 따지지 않는다)
func stop_fan(uid: int, tick: int, report := true) -> void:
	var f := get_fan(uid)
	if f == null:
		return
	if report and f.state in ["on", "setup", "carry"] or (report and f.active()):
		events.add(tick, "ppv_stop", {"crew": _owner_name(f), "room": _room_name(f.room)})
	# 차에서 꺼냈으면 되돌린다
	if f.outside or f.state in ["carry", "setup", "on"]:
		var src := units.get_vehicle(f.source)
		if src:
			src.fans += 1
	for vid in f.carriers:
		var v := units.get_vehicle(vid)
		if v and int(v.work.get("fan", -1)) == f.uid:
			v.work = {}
	fans.erase(f)


func step(dt: float, tick: int) -> void:
	for f: Fan in fans.duplicate():
		if f.outside:
			_step_drivers(f, dt, tick)
		else:
			_step_crew(f, dt, tick)
		if f.active() and fans.has(f):
			_blow(f, dt, tick)


## 운전원이 나르는 바깥 송풍기: 시간이 다 되면 가동, 운전원은 자기 차로 돌아간다
func _step_drivers(f: Fan, dt: float, tick: int) -> void:
	if f.state != "carry":
		return
	for vid in f.carriers:
		var v := units.get_vehicle(vid)
		if v == null or int(v.work.get("fan", -1)) != f.uid:
			# 차를 옮겼다 → 운반 중단
			stop_fan(f.uid, tick, true)
			return
	f.remain -= dt
	for vid in f.carriers:
		units.get_vehicle(vid).work.remain = maxf(0.0, f.remain)
	if f.remain > SimClock.EPSILON:
		return
	f.state = "on"
	var b: Vector2 = f.plan.b
	var rears: Array = f.plan.rears
	for i in f.carriers.size():
		var v := units.get_vehicle(f.carriers[i])
		var route := outdoor_route(b + side_of(f, i), rears[i], f.level, _pf)
		var back := maxf(1.0, route_length(route) / _carry_cps)
		v.work = {"kind": "fan_return", "label": "복귀", "remain": back, "total": back, "from": b + side_of(f, i), "route": route, "people": 2, "target": -1}
	events.add(tick, "ppv_start", {"crew": _owner_name(f), "room": _room_name(f.room)})


## 조가 나르는 안쪽 송풍기: 차로 가서 꺼내고 → 문 앞으로 → 설치
func _step_crew(f: Fan, dt: float, tick: int) -> void:
	var c := units.get_crew(f.crew_id)
	if c == null or c.leader.incapacitated:
		stop_fan(f.uid, tick)
		return
	match f.state:
		"fetch":
			var v := units.get_vehicle(f.source)
			if v == null or v.away:
				stop_fan(f.uid, tick)
				return
			if _arrived(c, v.rear_point(1.0), v.level, dt, f):
				if v.fans <= 0:
					events.add(tick, "ppv_no_door", {"crew": _crew_name(f.crew_id), "reason": "%s에 남은 송풍기가 없음" % v.short_name})
					stop_fan(f.uid, tick, false)
					return
				v.fans -= 1
				f.state = "load"
				f.remain = _unload_s
		"load":
			f.remain -= dt
			if f.remain <= SimClock.EPSILON:
				f.state = "carry"
				f.stuck_s = 0.0
				units.order_move([f.crew_id] as Array[int], Vector3i(f.spot.x, f.spot.y, f.level), _pf)
		"carry":
			if _arrived(c, f.center(), f.level, dt, f):
				f.state = "setup"
				f.remain = _setup_s * (_alone_k if c.able_workers() <= 1 else 1.0)
		"setup":
			f.remain -= dt
			if f.remain <= SimClock.EPSILON:
				f.state = "on"
				events.add(tick, "ppv_start", {"crew": _crew_name(f.crew_id), "room": _room_name(f.room)})


## 조가 그 자리에 왔는가. 오래 서 있는데 못 왔으면(길이 막힘) 다시 보낸다
func _arrived(c: Crew, at: Vector2, lv: int, dt: float, f: Fan) -> bool:
	if c.leader.level == lv and c.leader.pos.distance_to(at) <= 1.6 and not c.leader.is_moving():
		return true
	if not c.leader.is_moving():
		f.stuck_s += dt
		if f.stuck_s >= 2.0 and _pf:
			f.stuck_s = 0.0
			units.order_move([f.crew_id] as Array[int], Vector3i(floori(at.x), floori(at.y), lv), _pf)
	return false


## 가동 중인 송풍기: 배출구가 있으면 놓인 자리에서부터 바람길 구획의 연기를 걷어 낸다
func _blow(f: Fan, dt: float, tick: int) -> void:
	var o: Opening = fire.openings[f.opening]
	if not o.is_open:
		f.exhaust = false
		return
	f.rooms = _connected(f)
	f.exhaust = _has_exhaust(f.rooms, f)
	if not f.exhaust:
		if not f.warned_exhaust:
			f.warned_exhaust = true
			events.add(tick, "ppv_no_exhaust", {"crew": _owner_name(f), "crew_id": f.crew_id, "fan": f.uid})
		if f.forced:
			# 빠질 곳 없이 바람만 들어간다: 타는 구획에 산소가 더해져 불이 커진다 (교재 화재1 양압배연 — 배기구 먼저)
			for r: int in f.rooms:
				_push_fire(f, fire.comps[r], dt, tick)
		return
	f.front += _front_cps * dt
	var k := 1.0 - exp(-dt / _tau_s)
	for r: int in f.rooms:
		var reach := reach_frac(f, r)
		if reach <= 0.0:
			continue
		var comp: Compartment = fire.comps[r]
		var kk := k * reach
		comp.soot *= 1.0 - kk
		comp.layer_depth *= 1.0 - kk
		comp.t_upper = maxf(comp.t_lower, comp.t_upper - (comp.t_upper - comp.t_lower) * _cool_factor * reach * dt)
		# 신선한 공기가 들어가 불이 배출구 쪽으로 커진다
		_push_fire(f, comp, dt, tick)


func _push_fire(f: Fan, comp: Compartment, dt: float, tick: int) -> void:
	if comp.q <= 0.0:
		return
	comp.y_o2 = minf(Compartment.O2_AMBIENT_MASS, comp.y_o2 + _o2_boost * dt)
	if not f.warned_fire:
		f.warned_fire = true
		events.add(tick, "ppv_fire_push", {"crew": _owner_name(f), "room": comp.display_name()})


## 걷힘 선두가 그 구획을 얼마나 지났나 (0 = 아직, 1 = 다 지남)
func reach_frac(f: Fan, r: int) -> float:
	if not f.dist.has(r):
		var rect := Rect2(fire.comps[r].rect)
		var o := f.center()
		var far := 0.0
		for q: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
			far = maxf(far, o.distance_to(q))
		f.dist[r] = Vector2(o.clamp(rect.position, rect.end).distance_to(o), far)
	var d: Vector2 = f.dist[r]
	return clampf((f.front - d.x) / maxf(1.0, d.y - d.x), 0.0, 1.0)


## 화면이 연기를 걷어 그릴 곳: 그 층의 가동 중·배출구 있는 송풍기마다 {center, radius(칸), rooms}
func clear_zones(lv: int) -> Array:
	var out: Array = []
	for f in fans:
		if f.level == lv and f.active() and f.exhaust and not f.forced and f.front > 0.0:
			out.append({"center": f.center(), "radius": f.front, "rooms": f.rooms})
	return out


## 송풍기를 들고 걷는 빠르기 (칸/초) — 화면의 운전원 걸음
func carry_cps() -> float:
	return _carry_cps


## 운전원 운반 중 송풍기 자리 (칸 좌표). 운반 중이 아니면 놓인 자리
func carried_pos(f: Fan) -> Vector2:
	if f.outside and f.state == "carry" and not f.plan.is_empty():
		var prog := 1.0 - f.remain / maxf(0.1, f.total)
		var p: Array = f.plan.p
		var a: Vector2 = f.plan.a
		var b: Vector2 = f.plan.b
		if prog < float(p[0]):
			return a
		if prog < float(p[1]):
			var path: PackedVector2Array = f.plan.get("path", PackedVector2Array([a, b]))
			return route_at(path, route_length(path) * (prog - float(p[0])) / maxf(0.001, float(p[1]) - float(p[0])))
		return b
	if not f.outside and f.state == "carry":
		var c := units.get_crew(f.crew_id)
		if c:
			var at := c.leader.pos
			if c.list.size() >= 2:
				at = (c.list[0].pos + c.list[1].pos) * 0.5
			return at
	return f.center()


## 운반 중 송풍기가 끌려가는 방향 (놓였으면 바람 방향)
func carried_dir(f: Fan) -> Vector2:
	if f.outside and f.state == "carry" and not f.plan.is_empty():
		var prog := 1.0 - f.remain / maxf(0.1, f.total)
		var p: Array = f.plan.p
		if prog >= float(p[0]) and prog < float(p[1]):
			var path: PackedVector2Array = f.plan.get("path", PackedVector2Array([f.plan.a, f.plan.b]))
			return route_dir(path, route_length(path) * (prog - float(p[0])) / maxf(0.001, float(p[1]) - float(p[0])))
	return f.dir


## 운전원이 걷는 바깥 길 (칸 좌표 점들, 처음·끝은 from·to 그대로). 건물을 가로지르지 않고 바깥 땅으로 둘러 간다
## (2026-12-09 사용자: 송풍기를 끌고 건물을 통과해 가던 버그). 길찾기가 없거나 못 찾으면 직선
static func outdoor_route(from: Vector2, to: Vector2, lv: int, pf: Pathfinder) -> PackedVector2Array:
	var out := PackedVector2Array([from])
	if pf != null:
		var cells := pf.find_path_outdoors(Vector3i(floori(from.x), floori(from.y), lv), Vector3i(floori(to.x), floori(to.y), lv))
		for i in range(1, cells.size() - 1):
			out.append(Vector2(cells[i].x + 0.5, cells[i].y + 0.5))
	out.append(to)
	return out


static func route_length(r: PackedVector2Array) -> float:
	var total := 0.0
	for i in r.size() - 1:
		total += r[i].distance_to(r[i + 1])
	return total


## 길 위 처음에서 d칸 간 자리
static func route_at(r: PackedVector2Array, d: float) -> Vector2:
	if r.is_empty():
		return Vector2.ZERO
	var left := maxf(0.0, d)
	for i in r.size() - 1:
		var seg := r[i].distance_to(r[i + 1])
		if left <= seg and seg > 0.0:
			return r[i].lerp(r[i + 1], left / seg)
		left -= seg
	return r[r.size() - 1]


## 길 위 d칸 자리에서 가는 방향
static func route_dir(r: PackedVector2Array, d: float) -> Vector2:
	if r.size() < 2:
		return Vector2.DOWN
	var left := maxf(0.0, d)
	for i in r.size() - 1:
		var seg := r[i].distance_to(r[i + 1])
		if seg > 0.0 and (left <= seg or i == r.size() - 2):
			return (r[i + 1] - r[i]) / seg
		left -= seg
	return Vector2.DOWN


## 설치할 때 i번째 운전원이 송풍기 옆에 서는 자리 (칸) — 혼자면 송풍기 뒤
func side_of(f: Fan, i: int) -> Vector2:
	if f.carriers.size() < 2:
		return -f.dir * 0.9
	return f.dir.orthogonal() * (0.9 if i == 0 else -0.9) - f.dir * 0.4


## 송풍기 문에서 같은 층의 열린 문으로 이어진 구획 (안쪽 문 송풍기는 그 문을 넘지 않는다 — 바람이 들어가는 쪽만)
func _connected(f: Fan) -> Array[int]:
	var out: Array[int] = [f.room]
	var i := 0
	while i < out.size():
		var r: int = out[i]
		i += 1
		for oi in fire.comps[r].openings:
			var op: Opening = fire.openings[oi]
			if op.index == f.opening or op.kind != Opening.Kind.DOOR or not op.is_open or op.room_b == Opening.OUTSIDE:
				continue
			var n := op.other_side(r)
			if n != Opening.OUTSIDE and not n in out and fire.comps[n].level == f.level:
				out.append(n)
	return out


## 배출구: 바람길 구획의 깨지거나 열린 창, 또는 송풍기 문이 아닌 열린 바깥 문
func _has_exhaust(rooms: Array[int], f: Fan) -> bool:
	for r in rooms:
		for oi in fire.comps[r].openings:
			var op: Opening = fire.openings[oi]
			if op.index == f.opening or op.room_b != Opening.OUTSIDE:
				continue
			if (op.kind == Opening.Kind.WINDOW and (op.broken or op.is_open)) or (op.kind == Opening.Kind.DOOR and op.is_open):
				return true
	return false


## 바람길 구획에서 배기구로 열 만한 닫힌 바깥 창 (타는 구획의 창을 먼저). 없으면 null. uid < 0 이면 가장 최근 송풍기
func exhaust_window(uid := -1) -> Opening:
	var f := get_fan(uid) if uid >= 0 else latest()
	if f == null:
		return null
	var best: Opening = null
	for r in _connected(f):
		for oi in fire.comps[r].openings:
			var op: Opening = fire.openings[oi]
			if op.kind != Opening.Kind.WINDOW or op.room_b != Opening.OUTSIDE or op.broken or op.is_open:
				continue
			if best == null or fire.comps[r].q > fire.comps[best.room_a].q:
				best = op
	return best


## 놓는 자리·바람 방향·바람이 들어가는 구획. 바깥 문은 문 밖 2칸, 안쪽 문은 조가 오는 쪽 방에서 문 앞
func _geometry(o: Opening, crew_id: int, pathfinder: Pathfinder) -> Dictionary:
	var door := Vector2(o.cells[0]) + Vector2(0.5, 0.5)
	if o.cells.size() >= 2:
		door = (Vector2(o.cells[0]) + Vector2(o.cells[o.cells.size() - 1])) * 0.5 + Vector2(0.5, 0.5)
	if o.room_b == Opening.OUTSIDE:
		var spot := _outside_cell(o)
		var dir := (door - (Vector2(spot) + Vector2(0.5, 0.5)))
		return {"spot": spot, "dir": dir.normalized() if dir.length_squared() > 0.0001 else Vector2.UP, "room": o.room_a}
	# 안쪽 문: 양쪽 방에서 문 앞 칸
	var sides := {}
	var c: Vector2i = o.cells[0]
	for d: Vector2i in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
		var n := c + d
		var comp := fire.compartment_at(o.level, n.x, n.y)
		if comp == null or (comp.index != o.room_a and comp.index != o.room_b) or sides.has(comp.index):
			continue
		var n2 := c + d * 2
		var comp2 := fire.compartment_at(o.level, n2.x, n2.y)
		sides[comp.index] = n2 if comp2 == comp else n
	if not sides.has(o.room_a) or not sides.has(o.room_b):
		return {}
	# 조가 오는 쪽(길이 짧은 쪽)에 놓고 반대쪽 방으로 바람을 넣는다
	var up := o.room_a
	var cr := units.get_crew(crew_id)
	if cr and pathfinder:
		var from := cr.leader.cell3()
		var pa := pathfinder.find_path(from, Vector3i(sides[o.room_a].x, sides[o.room_a].y, o.level))
		var pb := pathfinder.find_path(from, Vector3i(sides[o.room_b].x, sides[o.room_b].y, o.level))
		if pa.is_empty() and not pb.is_empty() or (not pb.is_empty() and pb.size() < pa.size()):
			up = o.room_b
	var at: Vector2i = sides[up]
	var dir2 := door - (Vector2(at) + Vector2(0.5, 0.5))
	return {"spot": at, "dir": dir2.normalized() if dir2.length_squared() > 0.0001 else Vector2.UP, "room": o.other_side(up)}


## 바깥 송풍기를 끌고 갈 운전원 1명 (2026-12-09 사용자: 바퀴 달린 송풍기를 운전원 혼자 끈다): 그 층에 선 펌프차·물탱크차 중
## 손이 빈 운전원 — 자기 차에 송풍기가 실린 사람 먼저, 그다음 가까운 사람. 펌프차가 방수 중이면 그 운전원은 뺀다.
## 송풍기는 그 운전원의 차에서, 없으면 가까운 다른 차에서. {carriers, source} 또는 {reason}
func _drivers_for(lv: int, at: Vector2) -> Dictionary:
	var free: Array[Vehicle] = []
	var pumping := false
	for v in units.vehicles:
		if v.fans_max <= 0 or v.away or v.is_moving() or v.level != lv:
			continue
		if v.is_pump() and _pumping(v):
			pumping = true
			continue
		if not v.work.is_empty():
			continue
		free.append(v)
	if free.is_empty():
		return {"reason": "송풍기를 나를 운전원이 없습니다" + (" — 펌프차 운전원은 방수 중이라 조작반을 떠날 수 없음" if pumping else " — 펌프차·물탱크차 운전원이 다른 작업 중")}
	free.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return a.pos.distance_squared_to(at) < b.pos.distance_squared_to(at))
	var pick := free[0]
	for v in free:
		if v.fans > 0:
			pick = v
			break
	var carriers: Array[int] = [pick.id]
	var source := -1
	for vid in carriers:
		if units.get_vehicle(vid).fans > 0:
			source = vid
			break
	if source < 0:
		var best := INF
		for v in units.vehicles:
			if v.fans > 0 and not v.away and v.level == lv and v.pos.distance_to(at) < best:
				best = v.pos.distance_to(at)
				source = v.id
	if source < 0:
		return {"reason": "남은 송풍기가 없습니다 (펌프차·물탱크차에 1대씩)"}
	return {"carriers": carriers, "source": source}


## 운반 시간: 꺼내기(다른 차에서 꺼내면 그 차까지 걷는 동안) + 끌고 가기 + 설치. 바퀴로 끌어 혼자라도 늦지 않다 (2026-12-09)
## 걷는 길은 바깥으로 둘러 가는 길(outdoor_route) — fetch = 운전원마다 자기 차 → 꺼내는 차, path = 꺼내는 차 → 놓는 자리
func _driver_times(carriers: Array, source: int, b: Vector2, lv: int, pf: Pathfinder) -> Dictionary:
	var src := units.get_vehicle(source)
	var a := src.rear_point(1.0)
	var rears: Array = []
	var fetch: Array = []
	var t1 := _unload_s
	for vid: int in carriers:
		var v := units.get_vehicle(vid)
		var r := v.rear_point(1.0)
		rears.append(r)
		var walk := outdoor_route(r, a, lv, pf)
		fetch.append(walk)
		t1 = maxf(t1, route_length(walk) / _carry_cps)
	var path := outdoor_route(a, b, lv, pf)
	var t2 := route_length(path) / _carry_cps
	var t3 := _setup_s
	var total := t1 + t2 + t3
	return {"a": a, "b": b, "rears": rears, "fetch": fetch, "path": path, "total": total, "p": [t1 / total, (t1 + t2) / total, 1.0]}


## 펌프차가 관창에 물을 보내는 중 (운전원이 조작반을 지킨다 — SOP 206-1.1)
func _pumping(v: Vehicle) -> bool:
	if water == null:
		return false
	for h in water.hoses:
		if h.vehicle_id == v.id and (h.charged or h.flowing):
			return true
	return false


## 안쪽 송풍기를 꺼낼 차: 그 조 분대의 차 → 가까운 펌프차·물탱크차
func _source_for(c: Crew) -> int:
	var best := -1
	var best_d := INF
	for v in units.vehicles:
		if v.fans <= 0 or v.away:
			continue
		var d := v.pos.distance_to(c.leader.pos) + (0.0 if v.squad_id == c.squad_id else 1000.0)
		if d < best_d:
			best_d = d
			best = v.id
	return best


func _outside_cell(o: Opening) -> Vector2i:
	var c: Vector2i = o.cells[0]
	for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
		var n: Vector2i = c + d * 2
		if fire.building.in_bounds(n.x, n.y) and fire.building.cell(o.level, n.x, n.y) in BuildingData.OUTDOOR:
			return n
	return c


func _room_name(r: int) -> String:
	return fire.comps[r].display_name() if r >= 0 and r < fire.comps.size() else "구획"


func _owner_name(f: Fan) -> String:
	if f.crew_id >= 0:
		return _crew_name(f.crew_id)
	var who: Array[String] = []
	for vid in f.carriers:
		var v := units.get_vehicle(vid)
		if v:
			who.append(v.short_name + " 운전원")
	return " · ".join(who) if not who.is_empty() else "송풍기"


func _crew_name(id: int) -> String:
	var c := units.get_crew(id)
	return units.crew_name(c) if c else "송풍기"
