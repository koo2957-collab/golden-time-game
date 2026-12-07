class_name PowerSystem
extends RefCounted
## 전기 차단 (SOP 200-3.2.1 선착대장 현장 안전조치 — 전기·가스·위험물 차단, SOP 206-2.7 "Off" 등 전원 차단이
## 확인되지 않은 전기설비에는 주수 금지). 시나리오 site.power: 분전반(차단기) 칸, 전기설비 칸·이름.
##   전원이 살아 있는 채로 물줄기가 전기설비 곁(shock_radius_m)에 닿으면 그 조가 "감전 위험"을 무전으로 알리고 평가에 남는다.
##   조가 분전반에 가서 정해진 시간 작업하거나 관계자 조치(한전·관계인)로 차단된다.
## 감전으로 대원이 쓰러지게 하지는 않는다 (게임 설정 — 경고·평가만, 2026-12-08 B4)

var units: UnitSystem
var pathfinder: Pathfinder
var events: SimEventLog
## 분전반 칸 (-1이면 전기 설비 없음)
var panel := Vector2i(-1, -1)
var panel_text := "분전반"
## 전기설비 칸 (층 포함)과 이름
var facility := Vector3i(-1, -1, 1)
var facility_text := "전기설비"
var live := false
var off_tick := -1
## 차단하러 간 조 id -> 남은 작업 초
var workers: Dictionary = {}
## 통전 중 주수로 감전 위험을 알린 조 id -> 처음 알린 틱
var shocks: Dictionary = {}

var _off_s: float
var _radius_cells: float


func _init(p_units: UnitSystem, p_pathfinder: Pathfinder, params: ParamTable, p_events: SimEventLog, cell_m: float) -> void:
	units = p_units
	pathfinder = p_pathfinder
	events = p_events
	_off_s = params.value("power_off_s")
	_radius_cells = params.value("shock_radius_m") / cell_m


func apply_scenario(data: Dictionary) -> void:
	var p: Dictionary = data.get("site", {}).get("power", {})
	if p.is_empty():
		return
	var v: Array = p.get("panel", [-1, -1])
	panel = Vector2i(int(v[0]), int(v[1]))
	panel_text = str(p.get("text", panel_text))
	var f: Array = p.get("facility", [-1, -1, 1])
	facility = Vector3i(int(f[0]), int(f[1]), int(f[2]) if f.size() > 2 else 1)
	facility_text = str(p.get("facility_text", facility_text))
	live = true


func has_power() -> bool:
	return panel.x >= 0


## 지휘관이 전기 설비를 알고 있는가 (면 정보·진술로 '전기 위험'을 확인함). 분전반 표시·우클릭에 쓴다
func known(survey: SiteSurvey) -> bool:
	if not has_power():
		return false
	for h in survey.known_hazards():
		if h.contains("전기"):
			return true
	return false


func panel_near(cell: Vector2, radius := 1.5) -> bool:
	return has_power() and cell.distance_to(Vector2(panel) + Vector2(0.5, 0.5)) <= radius


func order_off(crew_id: int, tick: int) -> bool:
	if not live or units.get_crew(crew_id) == null:
		return false
	var spot := pathfinder.nearest_walkable(1, panel)
	if spot == Pathfinder.NO_CELL:
		return false
	workers[crew_id] = _off_s
	units.order_move([crew_id] as Array[int], Vector3i(spot.x, spot.y, 1), pathfinder)
	events.add(tick, "power_off_start", {"crew": units.crew_name(units.get_crew(crew_id)), "what": panel_text})
	return true


func cancel(crew_id: int) -> void:
	workers.erase(crew_id)


## 관계자 조치(한전·관계인)로 차단
func cut_by_relay(tick: int) -> void:
	if has_power() and live:
		live = false
		off_tick = tick
		events.add(tick, "power_shutoff", {"crew": "한전·관계인(관계자 조치)", "what": panel_text})


func step(dt: float, tick: int, hoses: Array) -> void:
	if not has_power():
		return
	for id: int in workers.keys():
		var c := units.get_crew(id)
		if c == null or c.leader.incapacitated or c.leader.is_moving() or c.leader.pos.distance_to(Vector2(panel) + Vector2(0.5, 0.5)) > 2.0:
			continue
		workers[id] -= dt
		if workers[id] <= 0.0:
			workers.clear()
			live = false
			off_tick = tick
			events.add(tick, "power_shutoff", {"crew": units.crew_name(c), "what": panel_text})
			break
	if not live or facility.x < 0:
		return
	var at := Vector2(facility.x + 0.5, facility.y + 0.5)
	for h: HoseLine in hoses:
		if not h.spraying or shocks.has(h.crew_id):
			continue
		var c := units.get_crew(h.crew_id)
		if c == null or c.leader.level != facility.z:
			continue
		if h.impact.distance_to(at) <= _radius_cells or h.aim.distance_to(at) <= _radius_cells:
			shocks[h.crew_id] = tick
			events.add(tick, "shock_risk", {"crew": units.crew_name(c), "what": facility_text, "crew_id": h.crew_id})
