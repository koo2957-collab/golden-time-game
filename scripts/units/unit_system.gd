class_name UnitSystem
extends RefCounted
## 현장의 모든 출동대·조·대원을 관리하고 이동 명령을 처리한다.
## 각 객체는 id를 배열 인덱스로 쓴다.

var squads: Array[Squad] = []
var crews: Array[Crew] = []
var firefighters: Array[Firefighter] = []
var vehicles: Array[Vehicle] = []
## 보행 속도 (셀/초)
var walk_speed_cells := 2.4


## vehicle_stats: data/units/vehicles.json (차종 -> 제원)
var vehicle_stats: Dictionary = {}
var cell_size_m := 0.5
## 분대가 줄지어 걸을 때 앞사람과의 간격 (칸, data/units/firefighter.json line_gap_m — SimWorld가 넣는다)
var line_gap_cells := 2
## 꺾는 칸에서 중심을 이만큼(칸) 앞두고 다음 칸으로 튼다 (data/units/firefighter.json corner_cut_m)
var corner_cut_cells := 0.0
## 계단 한 층 오르기·내리기 시간 (보통 걸음 기준 초, data/units/firefighter.json) · 층 번호 (건물 floor_numbers — 없으면 level 그대로)
var stair_up_s := 0.0
var stair_down_s := 0.0
var floor_numbers: Dictionary = {}


static func from_roster(roster: Dictionary, speed_cells: float, p_vehicle_stats: Dictionary = {}, p_cell_size_m := 0.5, p_shift := Vector2i.ZERO) -> UnitSystem:
	var units := UnitSystem.new()
	units.spawn_shift = p_shift
	units.walk_speed_cells = speed_cells
	units.vehicle_stats = p_vehicle_stats
	units.cell_size_m = p_cell_size_m
	for squad_data: Dictionary in roster.get("squads", []):
		units.add_squad(squad_data)
	return units


## 편성 파일(여러 지도가 같이 쓴다)의 spawn 칸을 이 지도에 맞게 옮기는 양 (BuildingData.roster_shift — 둘레를 넓힌 지도, 2026-12-11)
var spawn_shift := Vector2i.ZERO


## 출동대를 추가한다 (편성 형식은 data/units/test_roster.json).
## with_crews가 false면 조는 나중에 add_crew로 내린다 (차량을 타고 도착하는 후착대).
func add_squad(squad_data: Dictionary, with_crews := true) -> Squad:
	var squad := Squad.new()
	squad.id = squads.size()
	squad.key = str(squad_data.get("id", ""))
	squad.name = str(squad_data.get("name", ""))
	squad.type = str(squad_data.get("type", ""))
	squad.color = Color.html(str(squad_data.get("color", "#FFFFFF")))
	squad.arrive_s = float(squad_data.get("arrive_s", 0.0))
	squads.append(squad)
	if with_crews:
		for crew_data: Dictionary in squad_data.get("crews", []):
			var spawn: Array = crew_data.get("spawn", [0, 0])
			add_crew(squad, crew_data, Vector2i(int(spawn[0]), int(spawn[1])) + spawn_shift, int(crew_data.get("level", 1)))
	for v_data: Dictionary in squad_data.get("vehicles", []):
		var type := str(v_data.get("type", ""))
		if not vehicle_stats.has(type):
			push_error("차량 제원에 '%s'가 없습니다." % type)
			continue
		var v := _make_vehicle(vehicles.size(), squad.id, type, vehicle_stats[type], v_data, cell_size_m)
		if not v.auto_spot:
			v.pos += Vector2(spawn_shift)
			v.prev_pos = v.pos
		vehicles.append(v)
	return squad


## 조를 추가한다. 조장은 spawn 셀, 짝은 오른쪽 옆 셀에 선다.
## 출동대 종류별 기본 휴대 장비 (data/units/equipment.json default_items)
var default_items: Dictionary = {}


## 조 id -> 조 (합쳐서 비어 있는 조도 들어 있다 — crews 에는 활동 중인 조만)
var _crew_by_id: Dictionary = {}


func add_crew(squad: Squad, crew_data: Dictionary, spawn: Vector2i, level := 1) -> Crew:
	var crew := Crew.new()
	crew.id = _crew_by_id.size()
	_crew_by_id[crew.id] = crew
	crew.squad_id = squad.id
	crew.number = squad.crews.size() + 1
	crew.thermal_camera = bool(crew_data.get("thermal_camera", false))
	for k in default_items.get(squad.type, []):
		crew.items.append(str(k))
	for k in crew_data.get("items", []):
		if not str(k) in crew.items:
			crew.items.append(str(k))
	var members: Array = crew_data.get("members", [])
	for i in members.size():
		var ff := Firefighter.new()
		ff.id = firefighters.size()
		ff.rank = str(members[i].get("rank", ""))
		ff.role = str(members[i].get("role", ""))
		ff.officer = bool(members[i].get("officer", false))
		ff.squad_id = squad.id
		ff.crew_id = crew.id
		ff.pos = Vector2(spawn.x + i + 0.5, spawn.y + 0.5)
		ff.prev_pos = ff.pos
		ff.level = level
		ff.prev_level = level
		firefighters.append(ff)
		crew.list.append(ff)
	squad.crews.append(crew)
	crews.append(crew)
	name_by_role(squad)
	return crew


## 대원은 이름 대신 임무로 부른다 (2026-12-11 사용자 결정): "관창수", 출동대 안에 같은 임무가 둘 이상이면 "관창보조1"·"관창보조2".
## 괄호 속 자격("구급대장 (1급 응급구조사)")은 뺀다. 조를 더할 때마다 출동대 전체를 다시 번호 매긴다
static func role_label(role: String) -> String:
	var r := role.get_slice("(", 0).strip_edges()
	return r if r != "" else "대원"


static func name_by_role(squad: Squad) -> void:
	var groups: Dictionary = {}
	for c in squad.crews:
		for ff in c.list:
			var k := role_label(ff.role)
			if not groups.has(k):
				groups[k] = []
			(groups[k] as Array).append(ff)
	for k: String in groups:
		var list: Array = groups[k]
		for i in list.size():
			(list[i] as Firefighter).name = k if list.size() == 1 else "%s%d" % [k, i + 1]


func vehicles_of_squad(squad_id: int) -> Array[Vehicle]:
	var out: Array[Vehicle] = []
	for v in vehicles:
		if v.squad_id == squad_id:
			out.append(v)
	return out


func squad_by_key(key: String) -> Squad:
	for s in squads:
		if s.key == key:
			return s
	return null


static func _make_vehicle(id: int, squad_id: int, type: String, stats: Dictionary, v_data: Dictionary, cell_size_m: float) -> Vehicle:
	var v := Vehicle.new()
	v.id = id
	v.squad_id = squad_id
	v.type = type
	v.short_name = str(stats.get("short", type))
	v.color = Color.html(str(stats.get("color", "#888888")))
	var spawn_v: Variant = v_data.get("spawn", [0, 0])
	var spawn: Array = spawn_v if spawn_v is Array else [0, 0]
	# "auto": 자리는 시나리오를 읽은 뒤 ResourceSystem 이 정한다
	v.auto_spot = not spawn_v is Array
	v.auto_home = v.auto_spot
	v.pos = Vector2(int(spawn[0]) + 0.5, int(spawn[1]) + 0.5)
	v.prev_pos = v.pos
	v.goal = v.pos
	var heading: Array = v_data.get("heading", [1, 0])
	v.heading = Vector2(float(heading[0]), float(heading[1])).normalized()
	v.length_cells = float(stats.length_m) / cell_size_m
	v.width_cells = float(stats.width_m) / cell_size_m
	v.height_m = float(stats.height_m)
	v.speed_cells = float(stats.speed_mps) / cell_size_m
	v.reverse_cells = float(stats.reverse_mps) / cell_size_m
	v.tank_capacity = float(stats.tank_l)
	v.tank_l = v.tank_capacity
	v.nozzle_lpm = float(stats.nozzle_lpm)
	v.nozzle_65_lpm = float(stats.get("nozzle_65_lpm", stats.nozzle_lpm))
	v.transfer_lpm = float(stats.transfer_lpm)
	v.relay_lpm = float(stats.get("relay_lpm", 0.0))
	v.hose_max_cells = float(stats.hose_sections) * float(stats.hose_section_m) / cell_size_m
	v.fans_max = int(stats.get("ppv_fans", 0))
	v.fans = v.fans_max
	v.reach_m = float(stats.get("reach_m", 0.0))
	v.outreach_m = float(stats.get("outreach_m", 0.0))
	v.deploy_s = float(stats.get("deploy_s", 0.0))
	v.basket_mps = float(stats.get("basket_mps", 0.5))
	v.basket_load_s = float(stats.get("basket_load_s", 30.0))
	v.feed_m = float(stats.get("feed_m", 40.0))
	var d: Dictionary = v_data.get("driver", {})
	v.driver_rank = str(d.get("rank", ""))
	return v


func get_vehicle(id: int) -> Vehicle:
	return vehicles[id] if id >= 0 and id < vehicles.size() else null


func get_crew(id: int) -> Crew:
	return _crew_by_id.get(id)


## 활동 중인 조인가 (합쳐져 비어 있는 조가 아니다)
func crew_active(id: int) -> bool:
	var c := get_crew(id)
	return c != null and not c.list.is_empty()


# --- 분대 편성 (2026-11-16 결정 — docs/decisions.md '분대': 팀장 둥근 버튼) ---

## 분대(조 하나, 4명)를 2인 1조 둘로 나눈다: 첫째·둘째 조원은 그대로 남고(임무·호스를 이어 간다),
## 셋째·넷째가 새 조가 된다 — 팀장이 있으면 팀장이 선두. 진압 분대 = [관창수 + 보조1] / [팀장 + 보조2].
## → 떨어져 나온 조 (나눌 수 없으면 null)
func split_squad(squad: Squad) -> Crew:
	if squad.crews.size() != 1 or squad.crews[0].list.size() != 4:
		return null
	var a := squad.crews[0]
	var b: Crew = squad.spare
	if b == null:
		b = Crew.new()
		b.id = _crew_by_id.size()
		_crew_by_id[b.id] = b
		b.squad_id = squad.id
		b.number = 2 if a.number == 1 else 1
	if squad.home.is_empty():
		for ff in a.list:
			squad.home.append(ff.id)
	squad.spare = null
	b.merged_into = null
	var moved: Array[Firefighter] = [a.list[2], a.list[3]]
	if moved[1].officer and not moved[0].officer:
		moved.reverse()
	var kept: Array[Firefighter] = [a.list[0], a.list[1]]
	a.list = kept
	b.list = moved
	b.thermal_camera = false
	b.items.clear()
	for k in default_items.get(squad.type, []):
		b.items.append(str(k))
	for ff in moved:
		ff.crew_id = b.id
		ff.path.clear()
	squad.crews.append(b)
	squad.crews.sort_custom(func(x: Crew, y: Crew) -> bool: return x.number < y.number)
	crews.append(b)
	return b


## 나뉜 두 조를 다시 한 분대로: keeper가 남고 다른 조의 조원이 들어온다 (그 조는 비워 둔다).
## home_order면 처음 편성 순서로 되돌린다 (둘 다 쉬는 채로 합칠 때) — 아니면 keeper의 조원 뒤에 붙는다 (임무 중인 조에 합류)
func merge_squad(squad: Squad, keeper: Crew, home_order: bool) -> bool:
	if squad.crews.size() != 2 or not keeper in squad.crews:
		return false
	var joiner := squad.crews[0] if squad.crews[1] == keeper else squad.crews[1]
	var all: Array[Firefighter] = keeper.list.duplicate()
	all.append_array(joiner.list)
	if home_order and not squad.home.is_empty():
		all.sort_custom(func(x: Firefighter, y: Firefighter) -> bool: return squad.home.find(x.id) < squad.home.find(y.id))
	for ff in joiner.list:
		ff.crew_id = keeper.id
	for item in joiner.items:
		if not item in keeper.items:
			keeper.items.append(item)
	keeper.thermal_camera = keeper.thermal_camera or joiner.thermal_camera
	keeper.list = all
	var none: Array[Firefighter] = []
	joiner.list = none
	joiner.merged_into = keeper
	squad.crews.erase(joiner)
	crews.erase(joiner)
	squad.spare = joiner
	return true


## 흩어진 조원을 선두 곁으로 모은다 (합친 직후). 선두는 움직이지 않는다
func gather(c: Crew, pathfinder: Pathfinder) -> void:
	var lead := c.leader
	if lead == null:
		return
	var slots := pathfinder.formation_slots(lead.level, Vector2i(lead.pos.floor()), c.list.size(), 1)
	for k in range(1, c.list.size()):
		var ff: Firefighter = c.list[k]
		if ff.incapacitated or (ff.level == lead.level and ff.pos.distance_to(lead.pos) <= 2.0):
			continue
		var cell: Vector2i = slots[mini(k, slots.size() - 1)] if not slots.is_empty() else Vector2i(lead.pos.floor())
		var path := pathfinder.find_path(ff.cell3(), Vector3i(cell.x, cell.y, lead.level))
		if not path.is_empty():
			ff.set_path(path)


func squad_of_crew(crew_id: int) -> Squad:
	var c := get_crew(crew_id)
	return squads[c.squad_id] if c else null


## 분대가 조 하나로 같이 움직이는가 (나누지 않은 분대 — 한 명 보내기로 나간 1인 조는 세지 않는다)
func whole_squad(c: Crew) -> bool:
	var n := 0
	for x in squads[c.squad_id].crews:
		if not x.solo:
			n += 1
	return n == 1


## 조 이름 — 무전·기록·화면이 모두 이것을 쓴다: 나누지 않은 분대는 "진압2", 나뉜 조는 "진압1 1조",
## 한 명 보내기로 나간 대원은 "진압1 관창수". 합쳐져 비어 있는 조는 합쳐진 조의 이름
func crew_name(c: Crew) -> String:
	if c.list.is_empty() and c.merged_into != null:
		return crew_name(c.merged_into)
	if c.solo or whole_squad(c):
		return ("%s %s" % [squads[c.squad_id].name, crew_short(c)]) if c.solo else squads[c.squad_id].name
	return "%s %s" % [squads[c.squad_id].name, crew_short(c)]


## 출동대 이름 없이: "1조" (나누지 않은 분대는 "분대", 나간 대원은 그 임무 "관창수")
func crew_short(c: Crew) -> String:
	if c.list.is_empty() and c.merged_into != null:
		return crew_short(c.merged_into)
	if c.solo:
		return c.list[0].name
	return "분대" if whole_squad(c) else "%d조" % c.number


## 대원을 부르는 말: "진압1 1조 관창수" (나간 대원은 "진압1 관창수")
func ff_name(ff: Firefighter) -> String:
	var c := get_crew(ff.crew_id)
	if c.solo:
		return crew_name(c)
	return "%s %s" % [crew_name(c), ff.name]


## 그 출동대에서 한 명 보내기로 나가 있는 1인 조 (없으면 null)
func solo_of(squad: Squad) -> Crew:
	for c in squad.crews:
		if c.solo:
			return c
	return null


## 그 출동대의 본대 조들 (나간 1인 조를 뺀 것)
func main_crews(squad: Squad) -> Array[Crew]:
	var out: Array[Crew] = []
	for c in squad.crews:
		if not c.solo:
			out.append(c)
	return out


## 한 명 보내기에서 나갈 사람: 팀장·선두가 아닌 마지막 조원 (진압 = 관창보조2). 없으면 null
func detach_candidate(from: Crew) -> Firefighter:
	for k in range(from.list.size() - 1, 0, -1):
		var ff: Firefighter = from.list[k]
		if not ff.officer and not ff.incapacitated:
			return ff
	return null


## 한 명 보내기: from 조에서 한 명을 떼어 1인 조를 만든다 → 그 1인 조 (보낼 사람이 없으면 null)
func detach_member(squad: Squad, from: Crew) -> Crew:
	var ff := detach_candidate(from)
	if ff == null:
		return null
	var s: Crew = squad.solo_spare
	if s == null:
		s = Crew.new()
		s.id = _crew_by_id.size()
		_crew_by_id[s.id] = s
		s.squad_id = squad.id
		s.solo = true
		s.number = 9
	squad.solo_spare = null
	s.merged_into = null
	s.home_crew = from
	s.home_index = from.list.find(ff)
	var rest: Array[Firefighter] = from.list.duplicate()
	rest.erase(ff)
	from.list = rest
	var one: Array[Firefighter] = [ff]
	s.list = one
	s.items.clear()
	s.thermal_camera = false
	ff.crew_id = s.id
	ff.path.clear()
	squad.crews.append(s)
	crews.append(s)
	return s


## 복귀: 나간 대원이 원래 조의 제자리로 돌아간다. 들고 온 장비는 그 조의 것이 된다
func attach_member(squad: Squad, s: Crew) -> bool:
	if not s.solo or s.list.is_empty() or s.home_crew == null or s.home_crew.list.is_empty():
		return false
	var home: Crew = s.home_crew
	var ff: Firefighter = s.list[0]
	var all: Array[Firefighter] = home.list.duplicate()
	all.insert(clampi(s.home_index, 1, all.size()), ff)
	home.list = all
	ff.crew_id = home.id
	for item in s.items:
		if not item in home.items:
			home.items.append(item)
	var none: Array[Firefighter] = []
	s.list = none
	s.merged_into = home
	squad.crews.erase(s)
	crews.erase(s)
	squad.solo_spare = s
	return true


## 계단으로 from 층에서 to 층까지 가는 시간 (보통 걸음 기준 초) — 실제 층 번호 차이 × 한 층 시간
func stair_seconds(from_level: int, to_level: int) -> float:
	var a := int(floor_numbers.get(from_level, from_level))
	var b := int(floor_numbers.get(to_level, to_level))
	return absi(b - a) * (stair_up_s if b > a else stair_down_s)


func step(dt: float) -> void:
	var stair := stair_seconds if stair_up_s > 0.0 or stair_down_s > 0.0 else Callable()
	# 간격 판단은 모두 움직이기 전에 한꺼번에 (앞사람이 이번 틱에 먼저 움직인 뒤를 보면 판단이 흔들린다)
	var hold := {}
	for ff in firefighters:
		if _holds_for_gap(ff):
			hold[ff] = true
	for ff in firefighters:
		if hold.has(ff):
			ff.prev_pos = ff.pos
			ff.prev_level = ff.level
			continue
		ff.step(dt, walk_speed_cells, corner_cut_cells, stair)
	for v in vehicles:
		v.step(dt)


## 줄지어 걸을 때 앞사람과 간격 두기 (2026-12-22 사용자: 4명이 차에서 내려 걸어가면 3명으로 보인다 — 내린 자리에서 조장 바로 옆에 있던
## 조원이 같은 길을 같은 빠르기로 동시에 출발해 처음 간격(거의 0) 그대로 겹쳐 걸었다): 같은 조 누군가 내가 가는 쪽 앞에서
## 같은 쪽으로 걷고 있고 line_gap_cells × 0.6 보다 가까우면 이번 틱은 기다린다 (앞사람이 멀어지면 다시 걷는다)
func _holds_for_gap(ff: Firefighter) -> bool:
	if ff.path.is_empty() or ff.incapacitated or ff.aboard:
		return false
	var c := get_crew(ff.crew_id)
	if c == null:
		return false
	var go := _heading(ff)
	if go == Vector2.ZERO:
		return false
	var mates: Array[Firefighter] = []
	# 같은 분대 전체 (구조대처럼 한 분대에 2인 1조가 둘이면 두 조가 같은 길로 간다)
	for cc in crews:
		if cc.squad_id == c.squad_id:
			mates.append_array(cc.list)
	for o: Firefighter in mates:
		# 앞사람이 실제로 걸었을 때만 (길은 있어도 문 앞 등에서 서 있으면 기다리지 않는다 — 둘이 서로 멈춰 버렸다)
		if o == ff or o.incapacitated or o.aboard or o.level != ff.level or not o.is_moving() or o.pos.distance_squared_to(o.prev_pos) < 0.000001:
			continue
		var to := o.pos - ff.pos
		if to.length() >= line_gap_cells * 0.6:
			continue
		# 앞에 있거나, 나란히 붙어 걸으면(앞뒤 차이가 거의 없음) 조 안 순서가 뒤인 사람이 기다린다
		var along := to.dot(go)
		if along <= 0.0 and not (absf(along) < 0.25 and o.id < ff.id):
			continue
		# 같은 쪽으로 걷는 앞사람만 (마주 오는 사람끼리 서로 기다려 멈추지 않게)
		if _heading(o).dot(go) > 0.3:
			return true
	return false


## 지금 걸어가는 쪽 (단위 벡터, 길이 없으면 0)
static func _heading(ff: Firefighter) -> Vector2:
	if ff.path.is_empty():
		return Vector2.ZERO
	var wp := ff.path[0]
	var go := Vector2(wp.x + 0.5, wp.y + 0.5) - ff.pos
	return go.normalized() if go.length_squared() > 0.0001 else Vector2.ZERO



## 여러 조를 target 주변으로 이동시킨다. 목표에 가까운 조부터 가까운 도착 지점을 배정한다.
## via: 지나갈 칸 (고른 계단 등). x < 0이면 가장 짧은 길
## outdoor: 건물 밖으로만 (고른 진입구로 둘러 가기)
func order_move(crew_ids: Array[int], target: Vector3i, pathfinder: Pathfinder, via := Vector3i(-1, -1, -1), outdoor := false) -> void:
	var targets: Array[Crew] = []
	for crew_id in crew_ids:
		var c := get_crew(crew_id)
		if c:
			targets.append(c)
	if targets.is_empty():
		return
	var goal2 := Vector2(target.x + 0.5, target.y + 0.5)
	var dist := func(c: Crew) -> float:
		return c.leader.pos.distance_squared_to(goal2) + absi(c.leader.level - target.z) * 10000.0
	targets.sort_custom(func(a: Crew, b: Crew) -> bool:
		var da: float = dist.call(a)
		var db: float = dist.call(b)
		return da < db or (da == db and a.id < b.id))
	# 다른 조가 멈춰 서 있는 칸은 비워 둔다 (같은 칸에 두 분대 대원이 겹쳐 서지 않게, 2026-11-24)
	var occupied := {}
	for c in crews:
		if c in targets:
			continue
		for ff in c.list:
			if not ff.incapacitated and ff.level == target.z and not ff.is_moving():
				occupied[Vector2i(ff.pos.floor())] = true
	var slots := pathfinder.formation_slots(target.z, Vector2i(target.x, target.y), targets.size(), 2, occupied)
	if slots.is_empty():
		return
	for i in targets.size():
		var slot := slots[i % slots.size()]
		_route_crew(targets[i], Vector3i(slot.x, slot.y, target.z), pathfinder, via, outdoor)


## 두 사람만 따로 보낸다 (분대 안의 2인 1조 — 구조대 두 짝 검색): lead는 goal까지, mate는 그 경로를 따라 한 칸 뒤까지.
## 길이 없으면 false
func route_pair(lead: Firefighter, mate: Firefighter, goal: Vector3i, pathfinder: Pathfinder) -> bool:
	var path := pathfinder.find_path(lead.cell3(), goal)
	if path.is_empty():
		return false
	lead.set_path(path)
	if mate == null or path.size() < 2:
		return true
	var trail := pathfinder.find_path(mate.cell3(), path[0])
	if trail.is_empty():
		trail = pathfinder.find_path(mate.cell3(), path[-2])
	else:
		trail.append_array(path.slice(1, path.size() - 1))
	if not trail.is_empty():
		mate.set_path(trail)
	return true


## 조장은 goal까지(via가 있으면 그 칸을 거쳐), 짝은 조장 경로를 따라 한 칸 뒤까지 이동한다.
func _route_crew(c: Crew, goal: Vector3i, pathfinder: Pathfinder, via := Vector3i(-1, -1, -1), outdoor := false) -> void:
	var lead_path := pathfinder.find_path_outdoors(c.leader.cell3(), goal) if outdoor else pathfinder.find_path(c.leader.cell3(), goal)
	if via.x >= 0 and via != c.leader.cell3():
		var first := pathfinder.find_path(c.leader.cell3(), via)
		var second := pathfinder.find_path(via, goal)
		if not first.is_empty() and not second.is_empty():
			first.append_array(second.slice(1))
			lead_path = first
	route_along(c, lead_path, pathfinder, outdoor)


## 조원이 조장 길에 끼어들 칸 번호 (0 = 조장이 선 칸). 길 앞쪽(최대 end) 칸 가운데 조원에게 가장 가까운 칸이
## 조장 칸보다 한 칸 넘게 가까우면 그 칸 (같은 층만)
static func _join_index(ff: Firefighter, lead_path: Array[Vector3i], end: int) -> int:
	var here := ff.pos
	var best := 0
	var start_d := here.distance_to(Vector2(lead_path[0].x + 0.5, lead_path[0].y + 0.5))
	var best_d := start_d
	for j in range(1, end + 1):
		var c := lead_path[j]
		if c.z != ff.level:
			break
		var d := here.distance_to(Vector2(c.x + 0.5, c.y + 0.5))
		if d < best_d:
			best_d = d
			best = j
	return best if best_d + 1.0 < start_d else 0


## 조장을 정해 준 길(lead_path — 조장이 선 칸에서 시작)로 보내고, 조원은 그 길을 따라 줄지어 간다.
## 가장 짧은 길이 아닌 길로 보낼 때 쓴다 (열기를 피해 물러나는 길 — CrewConditionSystem, 2026-11-25)
func route_along(c: Crew, lead_path: Array[Vector3i], pathfinder: Pathfinder, outdoor := false) -> void:
	if lead_path.is_empty():
		return
	c.leader.set_path(lead_path)
	# 뒤따르는 조원: k번째는 선두 경로의 끝에서 k × 간격 칸 앞까지 (줄지어 선다, line_gap_cells). 경로가 그보다 짧으면 제자리
	for k in range(1, c.list.size()):
		var ff: Firefighter = c.list[k]
		var end := lead_path.size() - 1 - k * line_gap_cells
		if end < 0:
			break
		# 줄 끝이 조장이 닿는 층과 다르면 (계단 바로 앞에서 멈춘 길) 그 층의 첫 칸까지 들어온다 — 다른 층 계단에 남지 않게 (2026-12-14)
		while end < lead_path.size() - 1 and lead_path[end].z != lead_path[-1].z:
			end += 1
		# 줄에 끼는 칸: 보통은 조장이 선 칸. 조장이 돌아서 조원 쪽으로 오는 길이면(되돌아 걷기) 조원 곁의 길 칸에서 바로 낀다
		# — 조원이 조장 자리까지 갔다가 돌아 나오는 U턴을 없앤다 (2026-12-08 대원 움직임)
		var join := _join_index(ff, lead_path, end)
		var trail := pathfinder.find_path_outdoors(ff.cell3(), lead_path[join]) if outdoor else pathfinder.find_path(ff.cell3(), lead_path[join])
		if trail.is_empty():
			trail = pathfinder.find_path(ff.cell3(), lead_path[end])
		else:
			trail.append_array(lead_path.slice(join + 1, end + 1))
		if not trail.is_empty():
			ff.set_path(trail)
