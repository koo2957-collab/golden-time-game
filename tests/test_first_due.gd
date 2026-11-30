extends TestSuite
## 1착 구조대 도착 (2026-11-30 사용자: 튜토리얼 구조대원이 차량 없이 처음부터 서 있었다).
## 구조1은 구조공작차를 타고 선착 차량보다 늦게(편성 arrive_s, 시나리오 first_due_delay) 바로 현장에 들어온다 — SOP 103-2.1
## '선착대 = 선착·2착 안전센터, 1착 구조대' (대기1단계 없음). 차는 지도마다 건물에 가까운 빈 도로 자리에 자동으로 선다

const TUTORIAL := "res://data/scenarios/tutorial_basics.json"


func _until(sim: SimWorld, cond: Callable, max_s: float) -> bool:
	for i in roundi(max_s / SimClock.TICK_DT):
		if cond.call():
			return true
		sim.step_ticks(1)
	return cond.call()


func test_rescue_has_truck_on_free_road_spot() -> void:
	for path in [TUTORIAL, "res://data/scenarios/sop213_1_apartment_3f.json", "res://data/scenarios/stage3_3_warehouse.json"]:
		var sim := SimWorld.from_scenario(path)
		var rescue := sim.units.squad_by_key("rescue1")
		var trucks := sim.units.vehicles_of_squad(rescue.id)
		assert_eq(trucks.size(), 1, "%s: 구조1은 구조공작차를 탄다" % path.get_file())
		if trucks.is_empty():
			continue
		var t := trucks[0]
		assert_eq(t.type, "구조공작차", "차종")
		assert_true(t.pos.x > 1.0, "%s: 자리를 정했다 (%s)" % [path.get_file(), t.pos])
		assert_true(sim.pathfinder.vehicle_fits(t.footprint()), "%s: 도로 위" % path.get_file())
		for o in sim.units.vehicles:
			if o != t:
				var a := Rect2(t.footprint()[0], Vector2.ZERO)
				for q in t.footprint():
					a = a.expand(q)
				var b := Rect2(o.footprint()[0], Vector2.ZERO)
				for q in o.footprint():
					b = b.expand(q)
				assert_true(not a.intersects(b), "%s: %s 와 겹치지 않음" % [path.get_file(), o.type])
	var sim2 := SimWorld.from_scenario(TUTORIAL)
	assert_eq(sim2.units.squad_by_key("rescue1").arrive_s, 60.0, "튜토리얼은 선착 1분 뒤 (first_due_delay)")


func test_rescue_arrives_late_on_its_truck() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	sim.command.resources.clear_schedule()
	var res := sim.command.resources
	res.arrival_drive = true
	res.prepare_arrival()
	sim.issue(CommandOrder.make("arrive", [], 0, Vector3i.ZERO, {"gap_s": 5.0}))
	sim.step_ticks(1)
	var rescue := sim.units.squad_by_key("rescue1")
	var crew: Crew = rescue.crews[0]
	var truck := sim.units.vehicles_of_squad(rescue.id)[0]
	assert_true(res.arrival_order(false).all(func(v: Vehicle) -> bool: return v != truck), "도시 화면 출동 행렬에는 없다 (따로 출동)")
	# 선착 차량들이 서고 진압1·선착대장이 내린다 — 구조1은 아직 타고 오는 중
	assert_true(_until(sim, func() -> bool: return not res.arriving_now(), 50.0), "선착 차량이 다 선다 (늦게 오는 차는 기다리지 않는다)")
	assert_true(crew.leader.aboard and truck.away, "구조1은 아직 구조공작차를 타고 오는 중")
	assert_true(not sim.units.get_crew(0).leader.aboard, "진압1은 내렸다")
	# 1분 뒤 구조공작차가 들어와 서면 구조1이 내린다
	assert_true(_until(sim, func() -> bool: return not crew.leader.aboard, 120.0), "구조공작차가 서면 구조1이 내린다")
	assert_true(sim.clock.tick * SimClock.TICK_DT >= 60.0, "선착 1분 뒤 도착 (%.0f초)" % (sim.clock.tick * SimClock.TICK_DT))
	assert_true(not truck.away, "구조공작차가 현장에")
	assert_true(sim.events.of_type("vehicle_arrived").any(func(e: Dictionary) -> bool: return str(e.squad) == "구조1"), "도착 무전")
	assert_true(res.seconds_since_arrival(rescue.id, sim.clock.tick) >= 0.0, "도착 시각 기록 (팀 줄 깜빡임)")
	assert_true(crew.leader.pos.distance_to(truck.pos) < 20.0, "자기 차 옆에서 내렸다")
