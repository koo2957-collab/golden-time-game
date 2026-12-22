extends TestSuite
## 쓰러진 대원 찾기 (2026-12-22 사용자 결정): 쓰러진 대원은 처음에는 위치를 모른다 — 다른 대원이 보거나, 인명구조경보기 소리
## (hazard_params pass_alarm_m, 같은 층)가 들리거나, 짝이 곁에 있으면 찾는다. 모르는 대원에게 구조를 보내면 마지막 무전 위치(쓰러진 방)
## → 그 조가 검색한 방(최근부터) → 그 조 호스 길 순서로 찾아가고, 찾으면 업으러 간다.


func _sim() -> SimWorld:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH, false)
	open_all_doors(sim)
	return sim


func _place(sim: SimWorld, crew_id: int, at: Vector2, level := 1) -> Crew:
	var c := sim.units.get_crew(crew_id)
	for k in c.list.size():
		var ff: Firefighter = c.list[k]
		ff.pos = at + Vector2(k, 0)
		ff.prev_pos = ff.pos
		ff.level = level
		ff.aboard = false
		ff.path.clear()
	return c


## 모든 대원을 지도 구석(바깥)으로 — 쓰러진 대원 곁에 아무도 없게
func _clear(sim: SimWorld) -> void:
	for c in sim.units.crews:
		_place(sim, c.id, Vector2(2.5 + c.id * 4, sim.building.height - 2.5))


func test_downed_unknown_until_heard_or_seen() -> void:
	var sim := _sim()
	_clear(sim)
	var c := _place(sim, 1, Vector2(24.5, 12.5))
	var down := c.leader
	# 같은 조 조원은 멀리 (곁에 있으면 바로 안다)
	for k in range(1, c.list.size()):
		var m: Firefighter = c.list[k]
		m.pos = Vector2(2.5 + k, 30.5)
		m.prev_pos = m.pos
	down.incapacitated = true
	sim.step_ticks(5)
	assert_true(sim.rescue.ff_down.has(down.id), "쓰러진 순간 마지막 위치를 적는다")
	assert_true(not sim.rescue.ff_located(down.id), "아무도 곁에 없으면 위치를 모른다")
	var room := sim.fire.compartment_at(1, 24, 12)
	assert_eq(int(sim.rescue.ff_down[down.id].room), room.index if room else -1, "마지막 무전 위치 = 쓰러진 방")
	# 다른 조가 인명구조경보기 소리 거리 안으로
	var cell_m := sim.building.cell_size_m
	var pass_cells: float = sim.rescue._pass_cells
	_place(sim, 3, down.pos + Vector2(minf(pass_cells - 1.0, 6.0), 0))
	sim.step_ticks(3)
	assert_true(sim.rescue.ff_located(down.id), "인명구조경보기 소리 거리 안이면 찾는다")
	assert_true(not sim.events.of_type("ff_located").is_empty(), "찾았다는 기록")


func test_search_route_order() -> void:
	var sim := _sim()
	_clear(sim)
	var c := _place(sim, 1, Vector2(24.5, 12.5))
	var down := c.leader
	# 이 조가 검색한 방 두 개 (나중 것이 먼저)
	var rooms: Array[Compartment] = []
	for comp in sim.fire.comps:
		if comp.level == 1 and comp.index != sim.fire.compartment_at(1, 24, 12).index and rooms.size() < 2:
			rooms.append(comp)
	sim.rescue.mark_searched(rooms[0], c, 10)
	sim.rescue.mark_searched(rooms[1], c, 20)
	for k in range(1, c.list.size()):
		var m: Firefighter = c.list[k]
		m.pos = Vector2(2.5 + k, 30.5)
		m.prev_pos = m.pos
	down.incapacitated = true
	sim.step_ticks(2)
	var route := sim.rescue.ff_search_route(down.id)
	assert_true(route.size() >= 3, "찾아갈 곳: 마지막 위치 + 검색한 방 둘 (%d곳)" % route.size())
	if route.size() < 3:
		return
	var at_room := func(p: Vector3i) -> int:
		var cc := sim.fire.compartment_at(p.z, p.x, p.y)
		return cc.index if cc else -1
	assert_eq(at_room.call(route[0]), sim.fire.compartment_at(1, 24, 12).index, "첫째 = 마지막 무전 위치(쓰러진 방)")
	assert_eq(at_room.call(route[1]), rooms[1].index, "둘째 = 가장 최근에 검색한 방")
	assert_eq(at_room.call(route[2]), rooms[0].index, "셋째 = 그 전에 검색한 방")


func test_rescue_unknown_goes_to_last_room_then_carries() -> void:
	var sim := _sim()
	_clear(sim)
	var c := _place(sim, 1, Vector2(24.5, 12.5))
	var down := c.leader
	for k in range(1, c.list.size()):
		var m: Firefighter = c.list[k]
		m.pos = Vector2(2.5 + k, 30.5)
		m.prev_pos = m.pos
	down.incapacitated = true
	sim.step_ticks(2)
	assert_true(not sim.rescue.ff_located(down.id), "아직 모른다")
	# 멀리 있는 조에게 구조 지시 → 마지막 무전 위치부터 찾아간다
	var rit := _place(sim, 3, Vector2(2.5, 20.5))
	sim.issue(EquipmentCommand.make("rescue_ff", [rit.id] as Array[int], -1, down.id))
	sim.step_ticks(2)
	assert_true(not sim.events.of_type("ff_seek").is_empty(), "찾으러 간다는 기록 (마지막 무전 위치부터)")
	for i in 3000:
		sim.step_ticks(1)
		if not sim.events.of_type("ff_rescued").is_empty():
			break
	assert_true(sim.rescue.ff_located(down.id), "가는 길에 찾는다")
	assert_true(not sim.events.of_type("ff_rescued").is_empty(), "찾은 뒤 업어 구출한다")
