extends TestSuite
## R11: 주수 확장(펜슬링·3D·엄호·방수포)과 송풍기 양압배연 (기획안 P3·P6, SOP 210-10.4, 203-2.1, 207-1.1, 소방전술 화재1 배연전술)


func _sim() -> SimWorld:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	sim.command.resources.clear_schedule()
	sim.command.entry_order_required = false
	# 현관(잠김)을 열어 수관이 들어갈 수 있게
	for c in [Vector3i(13, 20, 1), Vector3i(14, 20, 1)]:
		var o := sim.fire.opening_at(c)
		if o:
			o.locked = false
			o.is_open = true
	sim.doors.sync_blocking()
	return sim


func _put(sim: SimWorld, crew_id: int, at: Vector2, level := 1) -> Crew:
	var c := sim.units.get_crew(crew_id)
	for i in c.members().size():
		var ff := c.members()[i]
		ff.pos = at + Vector2(i * 0.6, 0)
		ff.prev_pos = ff.pos
		ff.level = level
		ff.prev_level = level
	return c


## 거실 앞에서 지정한 주수 형태로 방수하고 펌프차 물이 얼마나 줄었는지
func _water_used(pattern: HoseLine.Pattern) -> float:
	var sim := _sim()
	_put(sim, 0, Vector2(13.5, 18.5))
	sim.water.lay_hose(0, 0, 0)
	fetch_hose(sim, 0)  # 차 후면에서 호스를 꺼내 이 자리까지 깔아 온 상태
	var before := sim.units.get_vehicle(0).tank_l
	sim.water.start_spray(0, Vector3i(12, 16, 1), pattern, 0)
	_wait_water(sim, 0)  # 수관 준비·방수 개시 시간 (P4-1)
	before = sim.units.get_vehicle(0).tank_l
	sim.step_ticks(100)
	return before - sim.units.get_vehicle(0).tank_l


## 수관 준비가 끝나 물이 나올 때까지 기다린다 (P4-1 현장 작업 시간)
func _wait_water(sim: SimWorld, crew_id: int) -> void:
	sim.step_ticks(1)
	var h := sim.water.hose_of_crew(crew_id)
	for i in 3000:
		if h == null or h.charged:
			return
		sim.step_ticks(1)


## 펄싱은 끊어 쏘므로 물을 적게 쓴다 (2026-11-30: 예전 '펜슬링·3D' = 가스 냉각은 교재대로 펄싱, 펜슬링은 화점 직접 진압)
func test_pulse_uses_less_water() -> void:
	var fog := _water_used(HoseLine.Pattern.FOG)
	var pulse := _water_used(HoseLine.Pattern.PULSE)
	assert_true(fog > 0.0, "분무 물 사용 (%.0fℓ)" % fog)
	assert_true(pulse < fog * 0.5 and pulse > 0.0, "숏 펄싱은 물을 적게 쓴다 (%.0f < %.0f)" % [pulse, fog])
	assert_eq(HoseLine.PATTERN_NAMES[HoseLine.Pattern.PULSE], "펄싱", "이름")


func test_cover_reduces_heat() -> void:
	var sim := _sim()
	sim.step_ticks(600)  # 불이 자라게
	_put(sim, 0, Vector2(13.5, 17.5))
	_put(sim, 1, Vector2(14.5, 18.5))
	sim.step_ticks(1)
	var bare := sim.units.get_crew(1).leader.heat_flux
	sim.water.lay_hose(0, 0, sim.clock.tick)
	fetch_hose(sim, 0)
	sim.water.start_spray(0, Vector3i(12, 16, 1), HoseLine.Pattern.COVER, sim.clock.tick)
	_wait_water(sim, 0)
	_put(sim, 0, Vector2(13.5, 17.5))
	_put(sim, 1, Vector2(14.5, 18.5))
	sim.step_ticks(3)
	assert_true(sim.water.is_covered(1, sim.units.get_crew(1).leader.pos), "옆 조는 엄호 막 안")
	var ff := sim.units.get_crew(1).leader
	var raw := sim.conditions.heat_at(1, Vector2i(ff.pos.floor()), ff.crouched)
	assert_true(raw <= 0.0 or ff.heat_flux < raw * 0.6, "복사열이 줄어든다 (%.2f → %.2f, 전 %.2f)" % [raw, ff.heat_flux, bare])


func test_monitor_window() -> void:
	var sim := _sim()
	sim.step_ticks(300)
	var v := sim.units.get_vehicle(0)
	assert_true(not sim.monitors.start(0, Vector3i(12, 16, 1), sim.clock.tick), "창·문이 아니면 쏘지 않는다")
	var before := v.tank_l
	assert_true(sim.monitors.start(0, Vector3i(10, 20, 1), sim.clock.tick), "거실 남쪽 창으로 방수포")
	var win := sim.fire.opening_at(Vector3i(10, 20, 1))
	assert_true(win.broken, "물줄기로 유리가 깨진다")
	sim.step_ticks(20)
	assert_true(v.tank_l < before, "펌프차 물을 크게 쓴다 (%.0f → %.0f)" % [before, v.tank_l])
	assert_eq(sim.monitors.violations, 0, "진입대원이 없으면 위반 아님")
	# 그 방에 대원이 들어가 있으면 SOP 207-1.1 위반
	_put(sim, 0, Vector2(11.5, 16.5))
	sim.step_ticks(2)
	assert_eq(sim.monitors.violations, 1, "진입대원이 있는 방에 방수포 = 위반")
	assert_eq(sim.events.of_type("monitor_crew_inside").size(), 1, "대원 안전 무전")
	sim.monitors.stop(0, sim.clock.tick)
	assert_eq(sim.monitors.streams.size(), 0, "중지")


## 2026-12-22 사용자: 차량 물이 떨어져도 방수포 물이 계속 나갔다 — 물이 없으면 그림도 멈추고 운전원이 무전
func test_monitor_stops_when_tank_empty() -> void:
	var sim := _sim()
	sim.step_ticks(300)
	var v := sim.units.get_vehicle(0)
	assert_true(sim.monitors.start(0, Vector3i(10, 20, 1), sim.clock.tick), "방수포")
	sim.step_ticks(5)
	var st: MonitorSystem.Stream = sim.monitors.streams[0]
	assert_true(st.delivering and st.fed_tick >= 0, "물이 나간다 (펌프차가 관창과 함께 나눠 준다)")
	v.tank_l = 0.0
	sim.step_ticks(3)
	assert_true(not st.delivering, "탱크가 비면 방수포 물이 끊긴다 (화면도 그리지 않는다)")
	assert_eq(sim.events.of_type("monitor_dry").size(), 1, "운전원이 '방수포 물이 떨어졌습니다' 한 번")


func test_monitor_range() -> void:
	var sim := _sim()
	var v := sim.units.get_vehicle(0)
	v.pos = Vector2(70, 38)
	assert_true(not sim.monitors.start(0, Vector3i(10, 20, 1), 0), "사거리 밖")
	assert_eq(sim.events.of_type("monitor_too_far").size(), 1, "사거리 밖 알림")


func test_ppv_needs_exhaust_and_clears_smoke() -> void:
	var sim := _sim()
	sim.step_ticks(600)
	# 현관은 다시 닫아 배출구가 없게 한다
	for c in [Vector3i(13, 20, 1), Vector3i(14, 20, 1)]:
		var fo := sim.fire.opening_at(c)
		if fo:
			fo.is_open = false
	for op in sim.fire.openings:
		if op.kind == Opening.Kind.WINDOW and op.level == 1:
			op.broken = false
			op.is_open = false
	# 옆문(D면, 잠기지 않음)을 열고 그 앞에 송풍기
	var door := sim.fire.opening_at(Vector3i(31, 12, 1))
	assert_true(door != null and door.room_b == Opening.OUTSIDE, "옆문은 바깥 문")
	door.is_open = true
	door.locked = false
	sim.doors.sync_blocking()
	_put(sim, 2, Vector2(33.5, 12.5))
	assert_true(sim.vent.order(2, Vector3i(31, 12, 1), sim.pathfinder, sim.clock.tick), "송풍기 지시")
	var fan := sim.vent.latest()
	assert_true(fan.outside and fan.crew_id < 0 and fan.carriers.size() == 1, "바깥 문 = 운전원 1명이 바퀴 달린 송풍기를 끌고 간다 (2026-12-09)")
	assert_eq(sim.units.get_vehicle(fan.source).fans, 0, "차에 실린 송풍기를 꺼냄")
	assert_eq(str(sim.units.get_vehicle(fan.carriers[0]).work.get("kind", "")), "fan", "운전원 작업 = 송풍기 운반")
	sim.step_ticks(ceili(fan.total / SimClock.TICK_DT) + 2)
	assert_true(fan.active(), "운반·설치 시간(%.0f초)이 지나면 가동" % fan.total)
	for vid in fan.carriers:
		assert_eq(str(sim.units.get_vehicle(vid).work.get("kind", "")), "fan_return", "운전원은 자기 차로 돌아간다")
	sim.step_ticks(10)
	var no_exhaust := sim.events.of_type("ppv_no_exhaust").size()
	var room := sim.fire.comps[door.room_a]
	# 바람길 구획의 창을 깨 배출구를 만든다
	var vent_win: Opening = null
	for r in sim.vent._connected(fan):
		for oi in sim.fire.comps[r].openings:
			var op: Opening = sim.fire.openings[oi]
			if op.kind == Opening.Kind.WINDOW and op.room_b == Opening.OUTSIDE:
				vent_win = op
	assert_eq(no_exhaust, 1, "배출구가 없으면 알린다")
	assert_true(fan.front <= 0.0, "배출구가 없으면 걷힘 선두가 나아가지 않는다")
	if vent_win:
		vent_win.broken = true
		vent_win.is_open = true
		room.soot = maxf(room.soot, 1.0)
		var before := room.soot
		sim.step_ticks(100)
		assert_true(room.soot < before, "배출구가 있으면 연기가 빠진다 (%.2f → %.2f)" % [before, room.soot])
		assert_true(fan.front > 0.0 and not sim.vent.clear_zones(1).is_empty(), "걷힘 선두가 송풍기에서 나아간다 (화면 걷힘 구역)")
	# 송풍기가 있는 문을 다시 누르면 끈다 (운전원 송풍기는 조 명령과 상관없다)
	sim.issue(MoveCommand.new([2] as Array[int], Vector3i(36, 23, 1)))
	sim.step_ticks(1)
	assert_eq(sim.vent.fans.size(), 1, "조에게 다른 명령 — 운전원이 놓은 송풍기는 그대로")
	sim.issue(EquipmentCommand.make("ppv_stop", [] as Array[int], -1, -1, Vector3i(31, 12, 1)))
	sim.step_ticks(1)
	assert_true(sim.vent.fans.is_empty(), "문을 눌러 끔")
	assert_eq(sim.units.get_vehicle(fan.source).fans, 1, "송풍기는 차로 돌아간다")


## 펌프차가 방수 중이면 펌프차 운전원은 조작반을 떠나지 않는다 → 물탱크차 운전원이 끌고 간다 (2026-12-08 사용자 결정).
## 바깥 송풍기는 늘 운전원 1명 — 바퀴로 끌어 혼자라도 늦지 않다 (2026-12-09 사용자 결정)
func test_ppv_pump_flowing_tanker_alone() -> void:
	var sim := _sim()
	sim.step_ticks(600)
	var door := Vector3i(31, 12, 1)
	var both := sim.vent.plan(-1, door, sim.pathfinder)
	assert_true(both.ok and (both.carriers as Array).size() == 1, "둘 다 손이 비어도 1명이 끌고 간다")
	var h := HoseLine.new()
	h.vehicle_id = 0
	h.charged = true
	sim.water.hoses.append(h)
	var alone := sim.vent.plan(-1, door, sim.pathfinder)
	sim.water.hoses.erase(h)
	assert_true(alone.ok, "물탱크차 운전원이 나른다")
	assert_eq(alone.carriers, [1], "펌프차(방수 중) 운전원은 빠진다")
	assert_true(float(alone.seconds) < float(both.seconds) * 1.5, "혼자라고 2배가 되지 않는다 (%.0f초 → %.0f초)" % [both.seconds, alone.seconds])


## 안쪽 문: 고른 조(2인1조)가 차에 가서 송풍기를 꺼내 문 앞에 놓고 지킨다. 다른 명령을 주면 끄고 차로 돌린다
func test_ppv_inside_door_crew_fetches() -> void:
	var sim := _sim()
	sim.step_ticks(600)
	assert_true(sim.vent.order(0, Vector3i(24, 14, 1), sim.pathfinder, sim.clock.tick), "안쪽 문 송풍기 지시")
	var fan := sim.vent.latest()
	assert_true(not fan.outside and fan.crew_id == 0 and fan.state == "fetch", "조가 차로 가지러 간다")
	assert_eq(sim.crew_busy(0), "송풍기 가지러 가는 중", "조 상태")
	var src := sim.units.get_vehicle(fan.source)
	assert_eq(src.squad_id, sim.units.get_crew(0).squad_id, "자기 분대 차에서")
	for i in 400:
		sim.step_ticks(10)
		if fan.active():
			break
	assert_true(fan.active(), "가져와서 설치·가동 (상태 %s)" % fan.state)
	assert_eq(src.fans, 0, "차의 송풍기를 꺼냈다")
	var at := sim.fire.compartment_at(1, fan.spot.x, fan.spot.y)
	assert_true(at != null and at.index in [4, 5] and fan.room in [4, 5] and fan.room != at.index, "문 한쪽 방에 놓고 반대쪽 방으로 바람")
	sim.issue(MoveCommand.new([0] as Array[int], Vector3i(36, 23, 1)))
	sim.step_ticks(1)
	assert_true(sim.vent.fan_of_crew(0) == null, "다른 명령 → 끈다")
	assert_eq(src.fans, 1, "송풍기는 차로")


## 걷힘은 송풍기 자리에서부터: 가까운 구획부터 선두가 닿는다
func test_ppv_front_clears_near_room_first() -> void:
	var sim := _sim()
	sim.step_ticks(600)
	var door := sim.fire.opening_at(Vector3i(31, 12, 1))
	door.is_open = true
	door.locked = false
	sim.doors.sync_blocking()
	assert_true(sim.vent.order(-1, Vector3i(31, 12, 1), sim.pathfinder, sim.clock.tick), "지시")
	var fan := sim.vent.latest()
	fan.remain = 0.01
	sim.step_ticks(2)
	assert_true(fan.active(), "가동")
	# 배출구: 바람길 구획 중 가장 먼 방의 창
	var rooms := sim.vent._connected(fan)
	var far_room := rooms[0]
	for r in rooms:
		if sim.vent.reach_frac(fan, r) <= 0.0 and Vector2(sim.fire.comps[r].rect.get_center()).distance_to(fan.center()) > Vector2(sim.fire.comps[far_room].rect.get_center()).distance_to(fan.center()):
			far_room = r
	for r in rooms:
		for oi in sim.fire.comps[r].openings:
			var op: Opening = sim.fire.openings[oi]
			if op.kind == Opening.Kind.WINDOW and op.room_b == Opening.OUTSIDE:
				op.broken = true
	sim.step_ticks(50)
	assert_true(fan.exhaust, "배출구 있음")
	assert_true(sim.vent.reach_frac(fan, fan.room) > 0.0, "송풍기 앞 구획은 선두가 닿았다")
	assert_true(far_room != fan.room and sim.vent.reach_frac(fan, far_room) < sim.vent.reach_frac(fan, fan.room), "먼 구획은 늦게")


## 송풍기는 펌프차·물탱크차에 1대씩: 두 대를 다 쓰면 더 놓을 수 없다
func test_ppv_fan_count() -> void:
	var sim := _sim()
	sim.step_ticks(600)
	for d: Vector3i in [Vector3i(31, 12, 1), Vector3i(44, 19, 1)]:
		assert_true(sim.vent.order(-1, d, sim.pathfinder, sim.clock.tick), "송풍기 %s" % d)
		var f := sim.vent.latest()
		for i in 300:
			sim.step_ticks(10)
			if f.active() and sim.units.vehicles.all(func(v: Vehicle) -> bool: return v.work.is_empty()):
				break
		assert_true(f.active(), "가동")
	assert_eq(sim.vent.fans.size(), 2, "두 대 가동")
	var third := sim.vent.plan(-1, Vector3i(12, 3, 1), sim.pathfinder)
	assert_true(not third.ok and str(third.reason).contains("남은 송풍기"), "세 번째는 남은 송풍기가 없다: %s" % third.get("reason", ""))
	var inside := sim.vent.plan(0, Vector3i(24, 14, 1), sim.pathfinder)
	assert_true(not inside.ok, "안쪽 문도 송풍기가 없다")


## 관창 방향 (2026-12-08 사용자 결정): 분무는 앞으로만, 직사는 ±15° 안, 넘으면 조가 몸을 돌린다 (45°/초)
func test_nozzle_facing_limits() -> void:
	var sim := _sim()
	var w := sim.water
	var h := HoseLine.new()
	var from := Vector2(10, 10)
	var at := func(deg: float) -> Vector2: return from + Vector2.from_angle(deg_to_rad(deg)) * 8.0
	var ang := func(p: Vector2) -> float: return rad_to_deg((p - from).angle())
	h.pattern = HoseLine.Pattern.STRAIGHT
	var first: Vector2 = w._face(h, from, at.call(30.0), 0.1)
	assert_true(absf(rad_to_deg(h.facing) - 30.0) < 0.01 and first.distance_to(at.call(30.0)) < 0.01, "처음 쏠 때는 겨눈 쪽을 보고 선다")
	h.facing = 0.0
	var p: Vector2 = w._face(h, from, at.call(10.0), 0.1)
	assert_true(absf(ang.call(p) - 10.0) < 0.01 and not h.turning, "직사 10° — 관창만 돌려 겨눈다")
	p = w._face(h, from, at.call(40.0), 0.1)
	assert_true(h.turning and ang.call(p) <= 15.0 + rad_to_deg(h.facing) + 0.01, "직사 40° — 몸을 돌리기 시작, 물은 허용각 안 (%.1f°)" % ang.call(p))
	h.facing = 0.0
	h.turning = false
	h.pattern = HoseLine.Pattern.FOG
	p = w._face(h, from, at.call(8.0), 0.1)
	assert_true(absf(ang.call(p)) < 0.01 and not h.turning, "분무 8° — 돌지 않고 앞으로만")
	var steps := 0
	while steps < 100:
		p = w._face(h, from, at.call(90.0), 0.1)
		assert_true(absf(ang.call(p) - rad_to_deg(h.facing)) < 0.01, "분무는 도는 중에도 관창 앞으로만")
		steps += 1
		if not h.turning:
			break
	assert_true(steps >= 18 and steps <= 22, "90° 도는 데 약 2초 (%d틱)" % steps)
	assert_true(absf(rad_to_deg(h.facing) - 90.0) < 0.01, "다 돌면 겨눈 쪽")
