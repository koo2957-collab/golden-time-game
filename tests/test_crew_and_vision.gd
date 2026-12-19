extends TestSuite
## M4a: 문 개방·파괴, 열기 접근 제한, 시야(정보 안개), 공기호흡기, 자세


func _sim() -> SimWorld:
	return SimWorld.from_scenario(DEV_SCENARIO_PATH, false)


func _place(sim: SimWorld, crew_id: int, at: Vector2, level := 1) -> Crew:
	var c := sim.units.get_crew(crew_id)
	c.leader.pos = at
	c.leader.prev_pos = at
	c.leader.level = level
	c.partner.pos = at + Vector2(1, 0)
	c.partner.prev_pos = c.partner.pos
	c.partner.level = level
	return c


# --- 문 ---

func test_closed_door_blocks_path() -> void:
	var sim := _sim()
	assert_true(sim.pathfinder.find_path(Vector3i(13, 22, 1), Vector3i(13, 18, 1)).is_empty(), "외부 문이 모두 닫혀 있으면 들어갈 수 없음")
	sim.fire.opening_at(Vector3i(31, 12, 1)).is_open = true
	sim.doors.sync_blocking()
	var path := sim.pathfinder.find_path(Vector3i(13, 22, 1), Vector3i(13, 18, 1))
	assert_true(path.size() > 20, "옆문을 열면 옆문으로 돌아서 들어감 (%d칸)" % path.size())


func test_unlocked_door_opens_quickly() -> void:
	var sim := _sim()
	var side := sim.fire.opening_at(Vector3i(31, 12, 1))
	assert_true(not side.is_open and not side.locked, "옆문: 닫힘, 안 잠김")
	_place(sim, 0, Vector2(34.5, 12.5))
	sim.issue(EquipmentCommand.make("door_open", [0] as Array[int], -1, -1, Vector3i(31, 12, 1)))
	sim.step_ticks(80)
	assert_true(side.is_open, "옆문 개방 (약 3초 + 이동)")
	assert_true(not sim.pathfinder.find_path(Vector3i(34, 12, 1), Vector3i(25, 12, 1)).is_empty(), "열린 문으로 진입 가능")


func test_locked_door_needs_two_people_and_time() -> void:
	var sim := _sim()
	var front := sim.fire.opening_at(Vector3i(13, 20, 1))
	assert_true(front.locked, "현관문 잠김")
	# 한 명만 문 앞에 있으면 진행되지 않음
	var c := _place(sim, 0, Vector2(13.5, 21.5))
	c.partner.pos = Vector2(5.5, 24.5)
	c.partner.incapacitated = true
	sim.issue(EquipmentCommand.make("door_open", [0] as Array[int], -1, -1, Vector3i(13, 20, 1)))
	sim.step_ticks(900)
	assert_true(not front.is_open, "1명으로는 파괴 불가")
	assert_true(sim.doors.task_of(front).waiting_people, "인원 부족 표시")
	# 둘이 되면 파괴 (60초)
	c.partner.incapacitated = false
	c.partner.pos = Vector2(14.5, 22.5)
	sim.step_ticks(300)
	assert_true(not front.is_open, "30초로는 아직")
	sim.step_ticks(400)
	assert_true(front.is_open and front.forced and not front.locked, "60초 뒤 파괴되어 열림")
	assert_true(not sim.events.of_type("door_forced").is_empty(), "파괴 사건 기록")
	sim.issue(EquipmentCommand.make("door_close", [0] as Array[int], -1, -1, Vector3i(13, 20, 1)))
	sim.step_ticks(100)
	assert_true(front.is_open, "파괴된 문은 닫을 수 없음")


# --- 열기 ---

func test_heat_blocks_approach_to_fully_developed_room() -> void:
	var sim := _sim()
	sim.fire.opening_at(Vector3i(31, 12, 1)).is_open = true
	sim.doors.sync_blocking()
	sim.step_ticks(8 * 600)
	var hazard := sim.conditions.hazard_kw_m2()
	assert_true(sim.conditions.heat_at(1, Vector2i(14, 16), true) > hazard, "최성기 거실 한가운데는 극한 열기")
	assert_true(sim.conditions.heat_at(1, Vector2i(5, 23), false) < 0.1, "벽 너머 마당에는 화염 복사가 오지 않음")
	_place(sim, 0, Vector2(25.5, 12.5))
	sim.issue(MoveCommand.new([0] as Array[int], Vector3i(14, 16, 1)))
	sim.step_ticks(300)
	var c := sim.units.get_crew(0)
	assert_true(sim.fire.compartment_at(1, c.leader.cell3().x, c.leader.cell3().y) != _living(sim), "거실 안으로 들어가지 못함")
	assert_true(not sim.events.of_type("heat_blocked").is_empty() or not sim.events.of_type("heat_retreat").is_empty(), "열기 접근 제한 사건")


## 열 스트레스가 쌓인 임무 없는 분대는 복사열이 일상 수준 아래인 곳으로 물러나 식힌다 (2026-11-17 —
## 불이 다시 커지는 동안 위험 상한 바로 아래로만 조금씩 물러나다 쓰러졌다)
func test_heat_stressed_idle_crew_backs_off_to_cool_spot() -> void:
	var sim := _sim()
	sim.fire.opening_at(Vector3i(31, 12, 1)).is_open = true
	sim.doors.sync_blocking()
	sim.step_ticks(8 * 600)
	var cond := sim.conditions
	var routine: float = 1.7
	# 따뜻하지만(일상 수준 위) 위험 상한의 0.5 아래이고, 뜨거운 칸을 밟지 않고 식은 곳으로 걸어 나갈 수 있는 칸
	# (2026-12-18 — 같은 방 화염 복사로 불이 빨리 커져, 처음 찾은 칸이 뜨거운 복도 너머에 갇혀 식은 곳에 닿지 못했다)
	var warm := Vector2i(-1, -1)
	var trail: float = (sim.units.get_crew(0).list.size() - 1) * sim.units.line_gap_cells
	for y in sim.building.height:
		for x in sim.building.width:
			if warm.x < 0 and sim.pathfinder.passable(1, x, y):
				var q := cond.heat_at(1, Vector2i(x, y), false)
				if q > routine * 1.5 and q < cond.hazard_kw_m2() * 0.5:
					cond._cool_cell(1, Vector2i(x, y), trail, {})
					if cond._cool_found:
						warm = Vector2i(x, y)
	assert_true(warm.x >= 0, "따뜻한 칸이 있다")
	var c := _place(sim, 0, Vector2(warm) + Vector2(0.5, 0.5))
	c.partner.pos = c.leader.pos
	c.partner.prev_pos = c.partner.pos
	for ff in c.list:
		ff.path.clear()
	c.leader.heat_stress = 0.55
	sim.step_ticks(2)
	assert_eq(sim.events.of_type("heat_stress_retreat").size(), 1, "열 스트레스 — 식힐 곳으로 물러남 보고")
	assert_true(not c.leader.path.is_empty(), "물러나는 중")
	var goal: Vector3i = c.leader.path.back()
	assert_true(cond.heat_at(1, Vector2i(goal.x, goal.y), true) <= routine, "간 곳은 스트레스가 쌓이지 않는 곳 (%.1f kW/㎡)" % cond.heat_at(1, Vector2i(goal.x, goal.y), true))


## 불난 방 안에서 열기에 갇힌 분대는 실제로 걸어서 그 방을 벗어나고, 뒤따르는 짝까지 방 밖에 선다 (2026-11-17 —
## 틱마다 후퇴 명령을 다시 내려 제자리에 선 채, 또는 문턱에서 짝을 방 안에 둔 채 쓰러졌다)
func test_heat_retreat_leaves_the_room() -> void:
	var sim := _sim()
	sim.fire.opening_at(Vector3i(31, 12, 1)).is_open = true
	sim.doors.sync_blocking()
	sim.step_ticks(6 * 600)
	var living := _living(sim)
	var cond := sim.conditions
	var hot := Vector2i(-1, -1)
	for cell in living.cells:
		if hot.x < 0 and sim.pathfinder.passable(1, cell.x, cell.y) and cond.heat_at(1, cell, true) >= cond.hazard_kw_m2():
			hot = cell
	assert_true(hot.x >= 0, "거실에 위험한 칸")
	var c := _place(sim, 0, Vector2(hot) + Vector2(0.5, 0.5))
	for ff in c.list:
		ff.pos = c.leader.pos
		ff.prev_pos = ff.pos
		ff.level = 1
		ff.path.clear()
	sim.step_ticks(roundi(40.0 / SimClock.TICK_DT))
	for ff in c.list:
		assert_true(not ff.incapacitated, "%s 쓰러지지 않음" % ff.name)
		assert_true(sim.fire.compartment_at(1, floori(ff.pos.x), floori(ff.pos.y)) != living, "%s 거실 밖 (%s)" % [ff.name, ff.pos])


func test_crouch_in_smoke_slows_movement() -> void:
	var sim := _sim()
	sim.step_ticks(4 * 600)
	var c := _place(sim, 0, Vector2(25.5, 12.5))  # 연기 찬 복도
	sim.step_ticks(1)
	assert_true(c.leader.crouched, "연기층이 내려온 복도에서는 낮은 자세")
	assert_eq(c.leader.crouch_factor, 0.5, "낮은 자세 속도 절반")


# --- 공기호흡기 ---

func test_scba_consumption_alarm_and_swap() -> void:
	var sim := _sim()
	var c := _place(sim, 0, Vector2(25.5, 6.5))  # 화장실 (건물 안)
	var ff := c.leader
	sim.step_ticks(600)
	# 소모 압축 배율 (data/units/firefighter.json air_time_scale, 2026-12-10 — 8배): 실제 호흡량 40L/분 × 배율
	var scale := float(sim.conditions._air_scale)
	assert_true(absf(ff.air_l - (2040.0 - 40.0 * scale)) < 1.0, "건물 안 가만히: 분당 40L × 압축 %.0f배 (결과 %.0fL)" % [scale, ff.air_l])
	ff.air_l = ff.air_capacity * 0.17
	sim.step_ticks(100)
	assert_true(not sim.events.of_type("air_alarm").is_empty(), "잔량 18% 아래로 경보")
	# 바깥 차량 옆에서 교체 (2026-12-08: 지도 A안으로 차량이 건물에서 6m 떨어져 — 좌표 대신 첫 차량 곁 마당)
	var v0: Vehicle = sim.units.vehicles[0]
	var spot := v0.pos + Vector2(0, -3)
	while v0.distance_to_body(spot) > 1.0 and spot.y < v0.pos.y:
		spot.y += 0.5
	_place(sim, 0, spot)
	sim.step_ticks(650)
	assert_eq(ff.air_l, ff.air_capacity, "차량 옆에서 60초 뒤 용기 교체")
	# 건물 안에서 다 떨어지면 행동 불능
	_place(sim, 0, Vector2(25.5, 6.5))
	ff.air_l = 1.0
	sim.step_ticks(20)
	assert_true(ff.incapacitated, "공기 소진 → 행동 불능")


# --- 시야 ---

func test_info_fog_hides_unvisited_rooms() -> void:
	var sim := _sim()
	sim.step_ticks(30)
	var p := sim.perception
	assert_true(p.is_visible(1, 5, 23), "건물 밖은 보임")
	assert_true(p.is_visible(1, 25, 17), "방1은 창으로 밖에서 들여다보임")
	assert_true(not p.is_seen(1, 25, 12), "창 없는 복도는 아무도 안 가면 모름")
	_place(sim, 2, Vector2(24.5, 12.5))
	sim.step_ticks(3)
	assert_true(p.is_visible(1, 25, 12), "대원이 들어가면 보임")
	_place(sim, 2, Vector2(5.5, 23.5))
	sim.step_ticks(3)
	assert_true(not p.is_visible(1, 25, 12) and p.is_seen(1, 25, 12), "나오면 '본 적 있음'으로 남음")


func test_smoke_limits_sight_and_thermal_camera_sees_through() -> void:
	var sim := _sim()
	sim.fire.opening_at(Vector3i(31, 12, 1)).is_open = true
	sim.doors.sync_blocking()
	sim.step_ticks(5 * 600)
	var p := sim.perception
	# 열화상카메라 조들은 길 건너로 보내 두고 (깨진 창으로 들여다보지 않게),
	# 열화상카메라 없는 조 (진압1 2조)를 짙은 연기 거실 문 앞에 세운다
	_place(sim, 0, Vector2(2.5, 38.5))
	_place(sim, 2, Vector2(6.5, 38.5))
	_place(sim, 1, Vector2(17.5, 12.5))
	sim.step_ticks(3)
	assert_true(not p.is_visible(1, 10, 18) or sim.fire.grid.state[sim.fire.grid.index(1, 10, 18)] == FuelGrid.State.BURNING, "짙은 연기 속 먼 바닥(형체)은 보이지 않음")
	var burning_seen := false
	for i in sim.fire.grid.burning:
		var cc := sim.fire.grid.cell_of(i)
		if cc.z == 1 and sim.fire.compartment_at(1, cc.x, cc.y) == _living(sim) and p.is_visible(1, cc.x, cc.y):
			burning_seen = true
	assert_true(burning_seen, "화염 불빛은 연기 속에서도 일부 보임")
	assert_true(not p.is_thermal_visible(1, 12, 17), "열화상카메라 없는 조는 열화상 정보 없음")
	# 열화상카메라 조 (진압1 1조)
	_place(sim, 0, Vector2(17.5, 13.5))
	sim.step_ticks(3)
	assert_true(p.is_thermal_visible(1, 12, 17), "열화상카메라는 연기 너머를 봄")


func test_walls_block_sight() -> void:
	var sim := _sim()
	_place(sim, 2, Vector2(24.5, 12.5))  # 복도
	sim.step_ticks(3)
	assert_true(sim.perception.is_visible(1, 28, 12), "같은 복도는 보임")
	assert_true(not sim.perception.is_visible(1, 29, 5), "벽 너머 계단실 안쪽은 안 보임")


func _living(sim: SimWorld) -> Compartment:
	return sim.fire.compartment_at(1, 12, 16)
