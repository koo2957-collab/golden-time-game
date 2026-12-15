extends TestSuite
## 면체 착용과 자원대기소 (2026-12-14 사용자 결정, SOP 223-2.8):
##   건물 안이라도 연기가 없고 화재층보다 아래층이면 면체를 벗은 것으로 보아 공기를 쓰지 않는다.
##   지휘관이 화점 직하층을 자원대기소로 정하면 예비 용기를 올리고, 공기가 모자란 대원은 그 층 계단 앞에서 바꾼다

const SCENARIO := "res://data/scenarios/sop213_3_15f_day_low.json"


func _sim() -> SimWorld:
	var sim := SimWorld.from_scenario(SCENARIO, false)
	sim.tactical.set_level("입문")
	return sim


## 그 층 구획 안의 걸을 수 있는 칸 (연기층이 얇은 곳)
func _indoor_cell(sim: SimWorld, level: int) -> Vector2i:
	for y in sim.building.height:
		for x in sim.building.width:
			var c := sim.fire.compartment_at(level, x, y)
			if c and c.layer_depth < 0.05 and sim.building.is_walkable(level, x, y):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _place(ff: Firefighter, level: int, cell: Vector2i) -> void:
	ff.path.clear()
	ff.level = level
	ff.pos = Vector2(cell) + Vector2(0.5, 0.5)
	ff.prev_pos = ff.pos


func _crew_out(sim: SimWorld) -> Crew:
	for c in sim.units.crews:
		if not sim.ems.is_ems_crew(c.id) and not c.leader.aboard:
			return c
	return null


func test_mask_only_on_fire_floor_or_smoke() -> void:
	var sim := _sim()
	var fire_lv: int = sim.conditions.fire_level.call()
	assert_true(fire_lv >= 2, "화재층 %d" % fire_lv)
	var ff: Firefighter = _crew_out(sim).leader
	var low := _indoor_cell(sim, 1)
	assert_true(low.x >= 0, "1층 건물 안 칸")
	_place(ff, 1, low)
	var before := ff.air_l
	sim.conditions.after_move(1.0, sim.clock.tick)
	assert_eq(ff.air_l, before, "연기 없는 아래층에서는 공기를 쓰지 않는다")
	var up := _indoor_cell(sim, fire_lv)
	assert_true(up.x >= 0, "화재층 건물 안 칸")
	_place(ff, fire_lv, up)
	sim.conditions.after_move(1.0, sim.clock.tick)
	assert_true(ff.air_l < before, "화재층에서는 쓴다")
	# 아래층이라도 연기가 차면 쓴다
	_place(ff, 1, low)
	var room := sim.fire.compartment_at(1, low.x, low.y)
	room.layer_depth = 1.0
	before = ff.air_l
	sim.conditions.after_move(1.0, sim.clock.tick)
	assert_true(ff.air_l < before, "연기층이 있으면 쓴다")


func test_staging_swap_uses_cylinder() -> void:
	var sim := _sim()
	var lv := sim.fire_floor_reported() - 1
	assert_true(sim.command.order_staging(lv, sim.clock.tick), "자원대기소 지정 (%d층)" % lv)
	var st := sim.conditions.staging
	assert_eq(st.z, lv, "화점 직하층")
	assert_true(not sim.conditions.staging_usable(), "용기를 올리기 전에는 못 쓴다")
	sim.step_ticks(roundi(sim.conditions.staging_setup_s / SimClock.TICK_DT) + 2)
	assert_true(sim.conditions.staging_usable(), "준비됨")
	assert_eq(sim.events.of_type("staging_ready").size(), 1, "준비 보고")
	var ff: Firefighter = _crew_out(sim).leader
	_place(ff, st.z, Vector2i(st.x, st.y))
	ff.air_l = ff.air_capacity * 0.3
	var n := sim.conditions.staging_cylinders
	for i in roundi(90.0 / SimClock.TICK_DT):
		sim.conditions.after_move(SimClock.TICK_DT, sim.clock.tick)
		if ff.air_l >= ff.air_capacity:
			break
	assert_eq(ff.air_l, ff.air_capacity, "자원대기소에서 교체")
	assert_eq(sim.conditions.staging_cylinders, n - 1, "예비 용기 하나 씀")


## 공기가 모자라 철수하는 (호스 없는) 조는 지상까지 내려가지 않고 자원대기소로 가서 바꾼다
func test_withdraw_goes_to_staging() -> void:
	var sim := _sim()
	var lv := sim.fire_floor_reported() - 1
	sim.command.order_staging(lv, sim.clock.tick)
	sim.step_ticks(roundi(sim.conditions.staging_setup_s / SimClock.TICK_DT) + 2)
	var c := _crew_out(sim)
	var up := _indoor_cell(sim, lv + 1)
	for ff in c.members():
		_place(ff, lv + 1, up)
		ff.air_l = ff.air_capacity * 0.2
	sim.command.safety.withdraw_crew(c, sim.clock.tick)
	assert_eq(sim.command.safety.refilling.get(c.id, Vector3i(-1, -1, -1)), sim.conditions.staging, "자원대기소로 간다")
	var st := sim.conditions.staging
	var ok := false
	for i in roundi(240.0 / SimClock.TICK_DT):
		sim.step_ticks(1)
		if c.members().all(func(f: Firefighter) -> bool: return f.air_ratio() >= 0.95):
			ok = true
			break
	var room := sim.fire.compartment_at(st.z, st.x, st.y)
	assert_true(ok, "모두 바꿈 (조장 %d층 %s, 대기소 %s, 쓸수있음 %s, 공기 %s, on_air %s, 방 %s 연기 %.2f, 움직임 %s, 철수 %s)" % [c.leader.level, c.leader.pos, st,
		sim.conditions.staging_usable(), c.members().map(func(f: Firefighter) -> float: return snappedf(f.air_ratio(), 0.01)),
		c.members().map(func(f: Firefighter) -> String: return "%s%d%s" % [f.on_air, f.level, f.pos]), room.display_name() if room else "없음", room.layer_depth if room else 0.0,
		c.members().map(func(f: Firefighter) -> bool: return f.is_moving()), sim.command.safety.withdrawing.has(c.id)])
	assert_eq(c.leader.level, lv, "자원대기소 층에서")


## 구조대상자를 업은 조는 자원대기소에 들르지 않는다 (들르면 업은 채 거기 멈췄다 — 2026-12-14 아파트 봇)
func test_carrying_crew_skips_staging() -> void:
	var sim := _sim()
	var lv := sim.fire_floor_reported() - 1
	sim.command.order_staging(lv, sim.clock.tick)
	sim.step_ticks(roundi(sim.conditions.staging_setup_s / SimClock.TICK_DT) + 2)
	var c := _crew_out(sim)
	var up := _indoor_cell(sim, lv + 1)
	for ff in c.members():
		_place(ff, lv + 1, up)
	assert_eq(sim.command.safety.staging_spot(c), sim.conditions.staging, "업지 않았으면 자원대기소")
	var t := RescueSystem.CarryTask.new()
	t.crew_id = c.id
	t.carrying = true
	sim.rescue.carries.append(t)
	assert_eq(sim.command.safety.staging_spot(c), Vector3i(-1, -1, -1), "업었으면 그대로 밖으로")


## 층 임무(18층 인명검색 등)가 남은 조도 자원대기소에서 다 바꾼 뒤에 그 층으로 간다
## (2026-12-15 25층 봇: 바꾸기 전에 다시 올라가 17·18층 계단을 오르내리다 공기가 떨어져 쓰러졌다)
func test_floor_goal_waits_for_swap() -> void:
	var sim := _sim()
	var lv := sim.fire_floor_reported() - 1
	sim.command.order_staging(lv, sim.clock.tick)
	sim.step_ticks(roundi(sim.conditions.staging_setup_s / SimClock.TICK_DT) + 2)
	var c := _crew_out(sim)
	var st := sim.conditions.staging
	for ff in c.members():
		_place(ff, lv, Vector2i(st.x, st.y))
		ff.air_l = ff.air_capacity * 0.3
	sim.command.safety.refilling[c.id] = st
	sim.command.floor_goals[c.id] = lv + 1
	sim.command.entry_allowed[c.squad_id] = true
	var left_early := false
	var back := false
	for i in roundi(240.0 / SimClock.TICK_DT):
		sim.step_ticks(1)
		var full := c.members().all(func(f: Firefighter) -> bool: return f.air_ratio() >= 0.95)
		if not full and c.leader.level != lv:
			left_early = true
		if c.leader.level == lv + 1:
			back = true
			break
	assert_true(not left_early, "바꾸기 전에는 올라가지 않는다")
	assert_true(back, "다 바꾼 뒤 그 층으로 올라간다")
