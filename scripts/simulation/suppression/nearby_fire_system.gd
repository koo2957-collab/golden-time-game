class_name NearbyFireSystem
extends RefCounted
## 가까운 불 스스로 대응 (잔불 1번, 2026-12-10 사용자 결정 — docs/decisions.md '잔불정리·재발화 감시' ①):
##   물 찬 호스를 든 조가 임무 없이 쉬거나(대기·임무 끝) 잔불정리·재발화 감시 중이고 멈춰 서 있을 때,
##   같은 층 self_spray_m(게임 설정값 3m) 안에 물줄기가 막힘없이 닿는 타는 칸이 있으면 스스로 분무 방수하고 무전 한 번(self_spray).
##   그 둘레 불이 꺼지면 방수를 멈추고(self_spray_done, 기록만), 잔불정리 중이었으면 서 있던 자리로 돌아가 하던 일을 잇는다.
##   지휘관이 다른 지시를 내리면(겨눈 곳이 바뀜·임무·철수) 스스로 방수는 바로 풀린다.
## 시뮬레이션 코드: 화면을 참조하지 않는다.

var water: WaterSystem
var fire: FireSim
var units: UnitSystem
var events: SimEventLog
var rekindle: RekindleSystem
var tactical: TacticalSystem
var rescue: RescueSystem
var doors: DoorSystem
## 철수 중인 조인가 (crew_id -> bool) — 지휘 쪽(SafetySystem) 상태라 Callable 로 받는다
var withdrawing := Callable()

## 스스로 방수 중인 조 {crew_id: {"target": Vector3i, "home": Vector3i(서 있던 칸), "overhaul": bool}}
var active: Dictionary = {}
## 다시 살피기 전까지 쉬는 틱 {crew_id: tick} — 끈 직후 같은 불씨로 곧바로 다시 여닫지 않게
var _quiet_until: Dictionary = {}
var _reach_cells := 0.0
var _every_ticks := 10
var _cooldown_ticks := 50


func _init(p_water: WaterSystem, p_fire: FireSim, p_units: UnitSystem, config: FireConfig, p_events: SimEventLog) -> void:
	water = p_water
	fire = p_fire
	units = p_units
	events = p_events
	var cell_m := fire.building.cell_size_m
	_reach_cells = config.value("self_spray_m") / cell_m
	_every_ticks = maxi(1, roundi(config.value("self_spray_check_s") / SimClock.TICK_DT))
	_cooldown_ticks = roundi(config.value("self_spray_cooldown_s") / SimClock.TICK_DT)


func step(tick: int) -> void:
	for id: int in active.keys():
		_keep(id, tick)
	if tick % _every_ticks != 0:
		return
	for c in units.crews:
		if active.has(c.id) or tick < int(_quiet_until.get(c.id, 0)) or not _free(c):
			continue
		var cell := _nearest_fire(c)
		if cell.x < 0:
			continue
		if not water.start_spray(c.id, cell, HoseLine.Pattern.FOG, tick):
			continue
		var overhaul := rekindle.task_of_crew(c.id) != null
		water.held_hose(c.id).next_advance_tick = tick + _every_ticks
		active[c.id] = {"target": cell, "home": c.leader.cell3(), "overhaul": overhaul}
		var room := fire.compartment_at(cell.z, cell.x, cell.y)
		events.add(tick, "self_spray", {"crew": units.crew_name(c), "crew_id": c.id, "room": room.display_name() if room else "",
			"room_cell": [cell.x, cell.y, cell.z]})


## 스스로 방수 중인 조: 지휘관이 다른 지시를 내렸으면 풀고, 겨눈 둘레 불이 꺼졌으면 다음 가까운 불로 옮기거나 멈춘다
func _keep(id: int, tick: int) -> void:
	var st: Dictionary = active[id]
	var c := units.get_crew(id)
	var h := water.held_hose(id)
	if c == null or h == null or not h.flowing or h.target != (st.target as Vector3i) or not _no_orders(c):
		active.erase(id)
		return
	# 그 자리에서 쏜다: 방 안 남은 불을 찾아 밀고 들어가는 전진(WaterSystem._advance)은 하지 않는다 — 진압 임무가 아니다
	h.next_advance_tick = tick + _every_ticks
	if water.flames_at(st.target, false):
		return
	# 그 둘레는 꺼졌다: 아직 가까이 타는 곳이 있으면 그리로
	var next := _nearest_fire(c)
	if next.x >= 0 and water.start_spray(id, next, HoseLine.Pattern.FOG, tick):
		st.target = next
		h.next_advance_tick = tick + _every_ticks
		return
	water.stop_spray(id, tick)
	active.erase(id)
	_quiet_until[id] = tick + _cooldown_ticks
	events.add(tick, "self_spray_done", {"crew": units.crew_name(c), "crew_id": id})
	# 잔불정리 중이었으면 서 있던 자리로 돌아가 잇는다 (잔불정리 시간은 그 방에 멈춰 서 있을 때만 흐른다)
	var home: Vector3i = st.home
	if bool(st.overhaul) and rekindle.task_of_crew(id) != null and c.leader.cell3() != home:
		units.order_move([id] as Array[int], home, water.pathfinder)


## 스스로 방수를 시작할 수 있는 조: 물 찬 호스를 들고, 멈춰 서 있고, 지휘관이 맡긴 다른 일(임무·검색·구조·문·철수)이 없다.
## 잔불정리·재발화 감시는 막지 않는다
func _free(c: Crew) -> bool:
	var lead := c.leader
	if lead.incapacitated or lead.aboard or lead.is_moving():
		return false
	var h := water.held_hose(c.id)
	if h == null or not h.charged or h.flowing or h.exterior or h.standby or h.approaching:
		return false
	return _no_orders(c)


func _no_orders(c: Crew) -> bool:
	if tactical.task_of_crew(c.id) != null or rescue.task_of_crew(c.id) != null or doors.task_of_crew(c.id) != null:
		return false
	return not (withdrawing.is_valid() and bool(withdrawing.call(c.id)))


## 조장 둘레 self_spray_m 안에서 분무가 막힘없이 닿는 가장 가까운 타는 칸 (같은 층). 없으면 x = -1
func _nearest_fire(c: Crew) -> Vector3i:
	var grid := fire.grid
	var lv := c.leader.level
	var from := c.leader.pos
	var best := Vector3i(-1, -1, -1)
	var best_d := INF
	for i in grid.cells_in_radius(lv, from, _reach_cells):
		if grid.state[i] != FuelGrid.State.BURNING:
			continue
		var p := grid.cell_of(i)
		var at := Vector2(p.x + 0.5, p.y + 0.5)
		var d := from.distance_to(at)
		if d > _reach_cells or d >= best_d:
			continue
		if not water.reaches(from, lv, at, HoseLine.Pattern.FOG):
			continue
		best_d = d
		best = p
	return best
