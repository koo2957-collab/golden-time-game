class_name SiteSurvey
extends RefCounted
## 현장 정보 수집과 현장지휘소 판정.
##   360° 둘러보기 (SOP 101-2.2, 102-2.2): 지휘관이 건물 면 앞에 서야 그 면을 확인한다. 면에 숨은 정보(위험 요소)가 열린다
##   관계인 진술 (101-2.2②, 202-1.2, 2.1): 가까이 가서 질문하면 질문마다 지휘관이 묶였다가 답을 듣는다
##   물증 (202-2.3.1): 확인한 면의 창으로 실내등 불빛, 열린 현관의 신발 수
##   현장지휘소 (104-1.3): 오래 머문 곳을 관찰(보이는 면)·안전(SOP 205-1.3 위험반경)·동선(차도)으로 판정
## 확인한 정보는 log에 시간순으로 쌓인다 (현장 정보 창, 디브리핑).

const QUESTIONS := {
	"victims": "안에 사람이 있습니까?",
	"origin": "불은 어디서 시작됐습니까?",
	"hazards": "가스통 같은 위험물이 있습니까?",
	"doors": "출입문은 잠겨 있습니까?",
}

var building: BuildingData
var fire: FireSim
var units: UnitSystem
var pathfinder: Pathfinder
var resources: ResourceSystem
var commander: Firefighter
var events: SimEventLog

## 확인한 면 key -> 틱
var faces_seen: Dictionary = {}
var witnesses: Array[Witness] = []
## 진술로 구조대상자 가능성이 알려진 방 id -> 관계인 이름
var reported_rooms: Dictionary = {}
## 확인한 정보 [{tick, kind, source, text}]
var log: Array[Dictionary] = []
## 지금 위치의 현장지휘소 판정 {faces, observe, safety, distance_m, route}
var post: Dictionary = {}
## 30초 이상 머문 곳의 판정 기록 (평가용)
var post_log: Array[Dictionary] = []
## 지휘 형태 기록: 고정(머묾)·이동 시간 (초)
var fixed_s := 0.0
## 360° 둘러보기로 건물을 도는 중인가 (화면이 지휘관을 따라간다 — 2026-12-17). 다른 곳으로 보내거나 멈추면 풀린다
var touring := false
var moving_s := 0.0

var _face_view: float
## 선착대장이 도착해 서는 A면 앞 자리 (front_post): 건물과 거리 [최소, 최대] m, 면 가운데에서 B면 모퉁이 쪽으로 비키는 비율
var _post_min_m := 6.0
var _post_max_m := 15.0
var _post_bias := 0.5
## 내릴 때 차에 가리지 않는 자리 (2026-12-12): 보는 사람 쪽 땅 방향(칸), 시선 기울기, 보일 몸 높이, 차체 여유, 펌프차에서 최대 거리 (칸)
var _view_dir := Vector2(1, 1).normalized()
var _view_rise := 1.165
var _body_m := 0.9
var _veh_margin := 0.8
var _near_pump := 28.0
var _min_tan: float
var _ask_range: float
var _ask_s: float
var _clue_range: float
var _post_s: float
var _floor_h: float
var _danger_ratio: float
var _caution_ratio: float
var _rect := Rect2()
var _faces_info: Array = []  # {face, text, hazard}
var _found_hazards: Array[String] = []
var _lights: Array[String] = []  # 실내등이 켜진 방 id
var _lights_found: Dictionary = {}
var _shoes: Array = []  # {door, text}
var _shoes_found: Dictionary = {}
var _ask: Dictionary = {}  # {witness, questions, remain}
var _still := 0.0
var _post_logged := false


func _init(p_fire: FireSim, p_units: UnitSystem, p_pathfinder: Pathfinder, p_resources: ResourceSystem, p_commander: Firefighter, params: ParamTable, p_events: SimEventLog) -> void:
	fire = p_fire
	building = p_fire.building
	units = p_units
	pathfinder = p_pathfinder
	resources = p_resources
	commander = p_commander
	events = p_events
	var cell_m := building.cell_size_m
	_face_view = params.value("face_view_m") / cell_m
	_min_tan = tan(deg_to_rad(params.value("face_min_angle_deg")))
	_ask_range = params.value("ask_range_m") / cell_m
	_ask_s = params.value("ask_s")
	_clue_range = params.value("clue_range_m") / cell_m
	_post_s = params.value("post_stationary_s")
	_floor_h = params.value("floor_height_m")
	_danger_ratio = params.value("danger_ratio")
	_caution_ratio = params.value("caution_ratio")
	_rect = Rect2(building.footprint(building.levels()[0]))
	if params.params.has("post_front_min_m"):
		_post_min_m = params.value("post_front_min_m")
		_post_max_m = params.value("post_front_max_m")
		_post_bias = params.value("post_front_bias")
	if params.params.has("post_view_dir"):
		var d: Array = params.params["post_view_dir"].get("value", [1, 1])
		_view_dir = Vector2(float(d[0]), float(d[1])).normalized()
		_view_rise = params.value("post_view_rise")
		_body_m = params.value("post_body_m")
		_veh_margin = params.value("post_vehicle_margin_m") / cell_m
		_near_pump = params.value("post_near_pump_m") / cell_m


## 시나리오 site: faces(면 정보), lights(실내등), shoes(현관 신발), witnesses(관계인)
func apply_scenario(data: Dictionary) -> void:
	var site: Dictionary = data.get("site", {})
	_faces_info = site.get("faces", [])
	for r in site.get("lights", []):
		_lights.append(str(r))
	_shoes = site.get("shoes", [])
	var list: Array = site.get("witnesses", [])
	for i in list.size():
		witnesses.append(Witness.from_dict(i, list[i]))


# --- 상태 ---

func face_seen(face: String) -> bool:
	return faces_seen.has(face)


## 건물 면 key 목록 (A, B, C, D)
func face_keys() -> Array[String]:
	var out: Array[String] = []
	for key: String in ["A", "B", "C", "D"]:
		if building.faces.has(key):
			out.append(key)
	return out


## p(셀 좌표, 1층 바깥)에서 보이는 면: 면 바깥쪽에서 face_view 안, 바라보는 각도가 face_min_angle 이상
func faces_visible_from(p: Vector2) -> Array[String]:
	var out: Array[String] = []
	var r := _rect
	var lat_x := maxf(0.0, maxf(r.position.x - p.x, p.x - r.end.x))
	var lat_y := maxf(0.0, maxf(r.position.y - p.y, p.y - r.end.y))
	for key in face_keys():
		var perp := 0.0
		var lateral := 0.0
		match building.faces[key]:
			"south":
				perp = p.y - r.end.y
				lateral = lat_x
			"north":
				perp = r.position.y - p.y
				lateral = lat_x
			"west":
				perp = r.position.x - p.x
				lateral = lat_y
			"east":
				perp = p.x - r.end.x
				lateral = lat_y
		if perp > 0.0 and perp >= _min_tan * lateral and Vector2(perp, lateral).length() <= _face_view:
			out.append(key)
	return out


## 확인한 위험 요소 (면 정보 + 믿을 만한 진술). 상황보고 ④ 정답에 쓴다
func known_hazards() -> Array[String]:
	return _found_hazards.duplicate()


## 불빛이 보이는 창 (실내등이 켜진 방의 창 중 확인한 면에 있는 것)
func lit_windows() -> Array[Opening]:
	var out: Array[Opening] = []
	for o in fire.openings:
		if o.kind != Opening.Kind.WINDOW:
			continue
		var room := _inside_room(o)
		if room and room.id in _lights and face_seen(face_of_opening(o)):
			out.append(o)
	return out


## 바깥 창·문이 있는 면 key (바깥으로 통하지 않으면 빈 문자열)
func face_of_opening(o: Opening) -> String:
	if o.room_a != Opening.OUTSIDE and o.room_b != Opening.OUTSIDE:
		return ""
	var r := Rect2(building.footprint(o.level))
	var c: Vector2i = o.cells[0]
	var dir := ""
	if c.y == int(r.end.y) - 1:
		dir = "south"
	elif c.y == int(r.position.y):
		dir = "north"
	elif c.x == int(r.position.x):
		dir = "west"
	elif c.x == int(r.end.x) - 1:
		dir = "east"
	for key: String in building.faces:
		if building.faces[key] == dir:
			return key
	return ""


func witness_at(p: Vector2, tick: int, radius := 0.8) -> int:
	for w in witnesses:
		if w.present(tick) and w.pos.distance_to(p) <= radius:
			return w.index
	return -1


func in_ask_range(witness: int) -> bool:
	return witness >= 0 and witness < witnesses.size() and commander.level == building.levels()[0] \
		and commander.pos.distance_to(witnesses[witness].pos) <= _ask_range


## 질문 하나에 걸리는 시간 (초)
func ask_seconds() -> float:
	return _ask_s


## 질문 중이면 {witness, questions, remain}
func asking() -> Dictionary:
	return _ask


# --- 명령 ---

## 지휘관이 건물 둘레를 한 바퀴 돈다 (가까운 모서리부터 시계 방향, 출발한 모서리로 돌아온다)
func walk_around() -> bool:
	if commander.level != building.levels()[0]:
		return false
	var off := 3.0
	var r := _rect.grow(off)
	var corners: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var start := 0
	for i in corners.size():
		if commander.pos.distance_to(corners[i]) < commander.pos.distance_to(corners[start]):
			start = i
	var path: Array[Vector3i] = []
	var from := commander.cell3()
	for k in corners.size() + 1:
		var c := corners[(start + k) % corners.size()]
		var cell := pathfinder.nearest_walkable(from.z, Vector2i(floori(c.x), floori(c.y)))
		if cell == Pathfinder.NO_CELL:
			continue
		var to := Vector3i(cell.x, cell.y, from.z)
		var seg := pathfinder.find_path(from, to)
		if seg.is_empty() and from != to:
			return false
		path.append_array(seg)
		from = to
	if path.is_empty():
		return false
	_cancel_ask(-1)
	commander.set_path(path)
	touring = true
	return true


## 관계인에게 질문 (questions: QUESTIONS key 배열). 가까이 있어야 한다.
func ask(witness: int, questions: Array, tick: int) -> bool:
	if witness < 0 or witness >= witnesses.size() or not witnesses[witness].present(tick):
		return false
	if not in_ask_range(witness):
		events.add(tick, "ask_too_far", {"witness": witnesses[witness].label()})
		return false
	var qs: Array[String] = []
	for q in questions:
		if QUESTIONS.has(str(q)) and witnesses[witness].statements.has(str(q)):
			qs.append(str(q))
	if qs.is_empty():
		return false
	commander.path.clear()
	_ask = {"witness": witness, "questions": qs, "remain": _ask_s}
	# 바로 답한다 (2026-11-26 사용자: 답을 기다리는 시간이 게임과 맞지 않는다 — ask_s 0)
	if _ask_s <= SimClock.EPSILON:
		while not _ask.is_empty():
			_answer_next(tick)
	return true


# --- 틱 ---

func step(dt: float, tick: int) -> void:
	for w in witnesses:
		if w.arrive_tick > 0 and w.arrive_tick == tick:
			events.add(tick, "witness_arrived", {"witness": w.label()})
	if commander.path.is_empty():
		touring = false
	_step_ask(dt, tick)
	var outdoors := building.cell(commander.level, floori(commander.pos.x), floori(commander.pos.y)) in BuildingData.OUTDOOR
	if outdoors and commander.level == building.levels()[0]:
		for key in faces_visible_from(commander.pos):
			if not faces_seen.has(key):
				_see_face(key, tick)
	if tick % 5 == 0:
		_check_shoes(tick)
	_step_post(dt, tick)


func _see_face(key: String, tick: int) -> void:
	faces_seen[key] = tick
	events.add(tick, "face_seen", {"face": key, "count": faces_seen.size(), "total": face_keys().size()})
	_add_log(tick, "둘러보기", "현장지휘관", "%s면 확인" % key)
	for info: Dictionary in _faces_info:
		if str(info.get("face", "")) == key:
			var text := str(info.get("text", ""))
			events.add(tick, "site_info_found", {"face": key, "text": text})
			_add_log(tick, "위험 요소" if info.has("hazard") else "현장 정보", "%s면" % key, text)
			_add_hazard(str(info.get("hazard", "")))
	# 그 면의 창으로 보이는 실내등
	for o in fire.openings:
		if o.kind != Opening.Kind.WINDOW or face_of_opening(o) != key:
			continue
		var room := _inside_room(o)
		if room and room.id in _lights and not _lights_found.has(room.id):
			_lights_found[room.id] = true
			var text := "실내등 켜짐 — %s %s (%s면 창)" % [building.floor_name(room.level), room.name, key]
			events.add(tick, "clue_found", {"text": text})
			_add_log(tick, "물증", "%s면" % key, text)


func _step_ask(dt: float, tick: int) -> void:
	if _ask.is_empty():
		return
	if not commander.path.is_empty():
		_cancel_ask(tick)
		return
	_ask.remain -= dt
	if _ask.remain > SimClock.EPSILON:
		return
	_answer_next(tick)


## 남은 질문 하나에 답한다 (진술 기록·상황판). 다 답하면 질문을 끝낸다
func _answer_next(tick: int) -> void:
	var w := witnesses[_ask.witness]
	var q: String = _ask.questions.pop_front()
	var st: Dictionary = w.statements[q]
	w.asked[q] = tick
	var text := str(st.get("text", ""))
	events.add(tick, "statement", {"witness": w.label(), "question": QUESTIONS[q], "text": text})
	_add_log(tick, "진술", w.label(), "%s → \"%s\"" % [QUESTIONS[q], text])
	for room_id in st.get("rooms", []):
		reported_rooms[str(room_id)] = w.name
	if bool(st.get("reliable", true)):
		_add_hazard(str(st.get("hazard", "")))
	if _ask.questions.is_empty():
		_ask = {}
	else:
		_ask.remain = _ask_s


func _cancel_ask(tick: int) -> void:
	if _ask.is_empty():
		return
	if tick >= 0:
		events.add(tick, "ask_cancelled", {"witness": witnesses[_ask.witness].label()})
	_ask = {}


func _check_shoes(tick: int) -> void:
	for i in _shoes.size():
		if _shoes_found.has(i):
			continue
		var d: Array = _shoes[i].get("door", [0, 0, 1])
		var o := fire.opening_at(Vector3i(int(d[0]), int(d[1]), int(d[2])))
		if o == null or not o.is_open:
			continue
		var at := Vector2(int(d[0]) + 0.5, int(d[1]) + 0.5)
		var near := commander.level == o.level and commander.pos.distance_to(at) <= _clue_range
		for ff in units.firefighters:
			if ff.level == o.level and not ff.incapacitated and ff.pos.distance_to(at) <= _clue_range:
				near = true
		if near:
			_shoes_found[i] = true
			var text := str(_shoes[i].get("text", ""))
			events.add(tick, "clue_found", {"text": text})
			_add_log(tick, "물증", "현관", text)


## 현장지휘소 판정: 머문 지 post_stationary_s가 지나면 기록한다
func _step_post(dt: float, tick: int) -> void:
	if commander.path.is_empty():
		_still += dt
		fixed_s += dt
	else:
		_still = 0.0
		moving_s += dt
		_post_logged = false
	if tick % 10 == 0:
		post = evaluate_post(commander.pos, commander.level)
	if _still >= _post_s and not _post_logged:
		_post_logged = true
		var entry := post.duplicate()
		entry["tick"] = tick
		post_log.append(entry)
		events.add(tick, "command_post", entry)


## 위치 p의 현장지휘소 판정 (104-1.3 ①관찰 ②안전 ③동선)
func evaluate_post(p: Vector2, level: int) -> Dictionary:
	var cell_m := building.cell_size_m
	var indoor := not building.cell(level, floori(p.x), floori(p.y)) in BuildingData.OUTDOOR
	var faces := faces_visible_from(p) if not indoor and level == building.levels()[0] else ([] as Array[String])
	var observe := "나쁨"
	if faces.size() >= 2:
		observe = "좋음"
	elif faces.size() == 1:
		observe = "보통"
	var dx := maxf(0.0, maxf(_rect.position.x - p.x, p.x - _rect.end.x))
	var dy := maxf(0.0, maxf(_rect.position.y - p.y, p.y - _rect.end.y))
	var dist_m := sqrt(dx * dx + dy * dy) * cell_m
	var height_m := building.levels().size() * _floor_h
	var danger_m := fire_floor_level() * _floor_h * _danger_ratio
	var safety := "안전"
	if indoor or dist_m < danger_m:
		safety = "위험"
	elif dist_m < height_m * _caution_ratio:
		safety = "주의"
	var route := "양호"
	if building.cell(level, floori(p.x), floori(p.y)) == BuildingData.Cell.ROAD:
		route = "방해 (차도 위)"
	for r in resources.staging_rects():
		if r.has_point(p):
			route = "방해 (대기 장소)"
	return {
		"faces": "·".join(PackedStringArray(faces)),
		"observe": observe,
		"safety": safety,
		"distance_m": snappedf(dist_m, 0.1),
		"danger_m": danger_m,
		"caution_m": height_m * _caution_ratio,
		"route": route,
	}


## 선착대장이 도착해 서는 자리 (2026-12-11 사용자 결정 — 가장 눈에 띄는 건물 정면).
## SOP 104-1.1 ① 선착대 소방차량 인근 · 1.3 ① 관찰이 쉬운 곳 ② 낙하물에서 안전한 곳 ③ 차량 이동을 막지 않는 곳:
## A면 바깥으로 건물 높이 × caution_ratio(SOP 205-1.3) 만큼 — [post_front_min_m, post_front_max_m]로 자름(게임 설정값) —
## 면 가운데에서 B면 모퉁이 쪽으로 post_front_bias 만큼 비킨 곳 (면 폭 안 — A면 하나만 확인한 것이 된다, 둘러보기는 그대로 남는다).
## 그 칸이 못 서는 곳(벽·빈 칸)이거나 차도이면 가까운 바깥 칸을 찾는다. 못 찾으면 (-1, -1)
## avoid_vehicles = true (선착 펌프차에서 내릴 때, 2026-12-12 사용자 결정): 현장에 선(설) 차가 기본 화면에서
## 지휘관을 가리는 칸(hidden_by_vehicle)과 선착 펌프차에서 post_near_pump_m 밖인 칸은 뺀다
func front_post(avoid_vehicles := false) -> Vector2:
	var dirs := {"south": Vector2(0, 1), "north": Vector2(0, -1), "east": Vector2(1, 0), "west": Vector2(-1, 0)}
	var fa := str(building.faces.get("A", "south"))
	var fb := str(building.faces.get("B", ""))
	if not dirs.has(fa):
		return Vector2(-1, -1)
	var n: Vector2 = dirs[fa]
	var along := Vector2(absf(n.y), absf(n.x))
	var r := _rect
	var c := r.get_center()
	var half := (r.size.x if along.x > 0.0 else r.size.y) * 0.5
	var side := along
	if dirs.has(fb) and (dirs[fb] as Vector2).dot(along) < 0.0:
		side = -along
	var height_m := building.levels().size() * _floor_h
	var dist := clampf(height_m * _caution_ratio, _post_min_m, _post_max_m) / building.cell_size_m
	var edge := c + n * ((r.size.y if n.y != 0.0 else r.size.x) * 0.5)
	var want := edge + n * dist + side * half * _post_bias
	var level := building.levels()[0]
	var best := Vector2(-1, -1)
	var best_d := INF
	var reach := 12
	var bodies: Array[Dictionary] = []
	if avoid_vehicles:
		bodies = vehicle_bodies()
	var pump: Vehicle = resources.first_pump() if avoid_vehicles and resources != null else null
	var pump_at := Vector2.ZERO
	if pump != null:
		pump_at = pump.final_goal() if pump.moving else pump.pos
	if avoid_vehicles:
		reach = 24
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var x := floori(want.x) + dx
			var y := floori(want.y) + dy
			if not building.in_bounds(x, y) or not building.is_walkable(level, x, y):
				continue
			var t := building.cell(level, x, y)
			if not t in BuildingData.OUTDOOR or t == BuildingData.Cell.ROAD:
				continue
			# 건물 쪽으로 너무 다가가지 않게 (면에서 최소 거리 안쪽 칸은 뺀다)
			var p := Vector2(x + 0.5, y + 0.5)
			if (p - edge).dot(n) < _post_min_m / building.cell_size_m * 0.5:
				continue
			if pump != null and p.distance_to(pump_at) > _near_pump:
				continue
			if not bodies.is_empty() and hidden_by_vehicle(p, bodies):
				continue
			var d := p.distance_squared_to(want)
			if d < best_d:
				best_d = d
				best = p
	return best


## 현장에 있는 차(가는 중이면 설 자리)의 차체 바닥 [{poly: 여유만큼 키운 네 모서리, h: 높이 m}]
func vehicle_bodies() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for v in units.vehicles:
		if v.away:
			continue
		var at := v.final_goal() if v.moving else v.pos
		var hd := v.heading
		if v.moving and v.end_heading != Vector2.ZERO:
			hd = v.end_heading.normalized()
		var f := hd * (v.length_cells * 0.5 + _veh_margin)
		var s := Vector2(-hd.y, hd.x) * (v.width_cells * 0.5 + _veh_margin)
		out.append({"poly": PackedVector2Array([at - f - s, at + f - s, at + f + s, at - f + s]), "h": v.height_m})
	return out


## 기본 화면 방향에서 p에 선 사람의 가슴(post_body_m)이 차에 가리는가: 가슴에서 보는 사람 쪽으로 가는 시선
## (땅 1m마다 post_view_rise m 올라감)이 차 높이보다 낮은 동안 차체 바닥을 지나면 가린다. 몸 폭은 양옆 두 줄을 더 본다
func hidden_by_vehicle(p: Vector2, bodies: Array[Dictionary]) -> bool:
	var cell_m := building.cell_size_m
	var side := Vector2(-_view_dir.y, _view_dir.x) * (0.25 / cell_m)
	for b in bodies:
		var reach_m: float = (float(b.h) - _body_m) / _view_rise
		if reach_m <= 0.0:
			continue
		var poly: PackedVector2Array = b.poly
		var steps := ceili(reach_m / 0.2)
		for o: Vector2 in [Vector2.ZERO, side, -side]:
			for i in steps + 1:
				var q: Vector2 = p + o + _view_dir * (reach_m * float(i) / float(steps) / cell_m)
				if Geometry2D.is_point_in_polygon(q, poly):
					return true
	return false


## 발화층: 불이 난 구획 중 가장 높은 층 (불이 없으면 1층)
func fire_floor_level() -> int:
	var top := building.levels()[0]
	for c in fire.comps:
		if c.stage != Compartment.Stage.NONE:
			top = maxi(top, c.level)
	return top


# --- 도움 ---

func _inside_room(o: Opening) -> Compartment:
	var i := o.room_a if o.room_a != Opening.OUTSIDE else o.room_b
	return fire.comps[i] if i >= 0 and i < fire.comps.size() else null


## 장비(가스측정기 등)로 위험물을 확인함 (R10)
func add_hazard(h: String, tick: int) -> void:
	if h in _found_hazards:
		return
	_add_hazard(h)
	events.add(tick, "site_info_found", {"text": h, "crew": "가스측정기"})


func _add_hazard(h: String) -> void:
	if h != "" and not h in _found_hazards:
		_found_hazards.append(h)
		_found_hazards.sort()


func _add_log(tick: int, kind: String, source: String, text: String) -> void:
	log.append({"tick": tick, "kind": kind, "source": source, "text": text})
