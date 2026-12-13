extends TestSuite
## 바닥 표시 자리 (2026-12-13 사용자 결정): 후착 구급차는 '구급차·환자 자리', 지휘대의 지휘차는 '현장지휘소 자리'에 선다.
## 큰길의 동쪽으로 가는 차로로 와서 꺾어 들어가고(대기 줄을 지나지 않는다), 나갈 때도 큰길로 꺾어 나간다.
## 이양하면 지휘소가 지휘차 옆. 지휘권 선언 지휘소 선택지에 '표시된 현장지휘소 자리'

const APT := "res://data/scenarios/sop213_1_apartment_3f.json"
const HOUSE := "res://data/scenarios/sop214_1_day_living.json"
const ALLEY := "res://data/scenarios/sop214_4_alley.json"
const HR := "res://data/scenarios/sop222_1_highrise_25f.json"


## 조건이 될 때까지 (최대 s초) 돌린다. 카드는 첫 보기로 치운다. 된 시각(초) (안 되면 -1)
func _until(sim: SimWorld, s: float, cond: Callable) -> float:
	var t0 := sim.clock.tick
	for i in roundi(s / SimClock.TICK_DT):
		if bool(cond.call()):
			return (sim.clock.tick - t0) * SimClock.TICK_DT
		sim.step_ticks(1)
		for c in sim.cards.queue.duplicate():
			sim.cards.answer(c.uid, 0, sim.clock.tick)
	return -1.0


func _ambulance(sim: SimWorld) -> Vehicle:
	for v in sim.units.vehicles:
		if v.type == "구급차":
			return v
	return null


## 구급1만 바로 부른다 → 들어와 선 구급차
func _call_ems(sim: SimWorld) -> Vehicle:
	var res := sim.command.resources
	res.clear_schedule()
	res.schedule("ems1", sim.clock.tick)
	_until(sim, 120.0, func() -> bool:
		var a := _ambulance(sim)
		return a != null and not a.moving and res.on_scene(a.squad_id))
	return _ambulance(sim)


func _check_ems_zone(path: String) -> void:
	var sim := SimWorld.from_scenario(path)
	var zone := Rect2(sim.building.zone_rect("ems"))
	assert_true(zone.size.x > 0.0, "%s: 구급 자리 표시" % path.get_file())
	var amb := _call_ems(sim)
	assert_true(amb != null and not amb.moving, "%s: 구급차가 들어와 섰다" % path.get_file())
	if amb == null:
		return
	assert_true(zone.grow(0.5).has_point(amb.pos), "%s: 구급 자리 안 (%s, 자리 %s)" % [path.get_file(), amb.pos, zone])
	assert_eq(amb.heading, Vector2.RIGHT, "동쪽을 보고 선다")
	assert_true(sim.command.resources.zone_parked.has(amb.id), "바닥 자리에 선 차로 기억")
	assert_true(sim.command.resources.is_staged(amb.squad_id), "구급1은 대기1단계 (투입 무전 기다림)")


func test_ambulance_parks_in_ems_zone_apartment() -> void:
	_check_ems_zone(APT)


func test_ambulance_parks_in_ems_zone_house() -> void:
	_check_ems_zone(HOUSE)


func test_ambulance_parks_in_ems_zone_alley() -> void:
	_check_ems_zone(ALLEY)


func test_ambulance_route_avoids_staging_lanes() -> void:
	# 들어오는 길: 서쪽 끝 → 큰길 차로 → 꺾어 자리. 대기 줄(동쪽 옆길 x60 넘어)을 지나지 않는다
	var sim := SimWorld.from_scenario(APT)
	var res := sim.command.resources
	res.clear_schedule()
	res.schedule("ems1", sim.clock.tick)
	var seen := {"max_x": 0.0, "min_y": INF}  # 람다 안에서 바꾸려고 사전
	_until(sim, 120.0, func() -> bool:
		var a := _ambulance(sim)
		if a != null and not a.away:
			seen.max_x = maxf(seen.max_x, a.pos.x)
			seen.min_y = minf(seen.min_y, a.pos.y)
		return a != null and not a.moving and res.on_scene(a.squad_id))
	var max_x: float = seen.max_x
	var min_y: float = seen.min_y
	var lanes := res.staging_rects()
	assert_true(max_x < lanes[0].position.x, "대기 줄(x %.0f~)까지 가지 않는다 (가장 동쪽 %.1f)" % [lanes[0].position.x, max_x])
	assert_true(min_y < 52.0, "큰길(북쪽)을 달려 왔다 (가장 북쪽 y %.1f)" % min_y)


func test_ambulance_leaves_and_returns_by_road() -> void:
	var sim := SimWorld.from_scenario(APT)
	var res := sim.command.resources
	var amb := _call_ems(sim)
	var spot := amb.pos
	res.drive_off(amb, sim.clock.tick)
	assert_true(amb.moving, "앞으로 꺾어 나간다")
	assert_true(not sim.events.of_type("vehicle_leaving").is_empty(), "떠나는 무전")
	var gone := _until(sim, 60.0, func() -> bool: return amb.away)
	assert_true(gone >= 0.0, "지도 밖으로 (%.1f초)" % gone)
	assert_true(amb.pos.x > sim.building.width, "동쪽 끝으로 나갔다")
	assert_true(res.drive_back(amb, spot, Vector2.RIGHT, sim.clock.tick), "돌아온다")
	assert_true(amb.pos.x < 0.0, "서쪽 끝에서 들어온다")
	var back := _until(sim, 60.0, func() -> bool: return not amb.moving)
	assert_true(back >= 0.0 and amb.pos.distance_to(spot) < 0.1, "떠났던 자리에 다시 선다 (%s)" % amb.pos)


func test_second_ambulance_also_fits_or_falls_back() -> void:
	# 구급 자리는 15m — 구급차 둘이 들어간다. 다 차면 대기 줄 (멈추지 않는다)
	var sim := SimWorld.from_scenario(APT)
	var res := sim.command.resources
	var a1 := _call_ems(sim)
	res.schedule("ems2", sim.clock.tick)
	var other := func() -> Vehicle:
		for v in sim.units.vehicles:
			if v.type == "구급차" and v != a1:
				return v
		return null
	_until(sim, 120.0, func() -> bool:
		var v: Vehicle = other.call()
		return v != null and not v.moving and res.on_scene(v.squad_id))
	var a2: Vehicle = other.call()
	assert_true(a2 != null and not a2.moving, "둘째 구급차도 섰다")
	var zone := Rect2(sim.building.zone_rect("ems"))
	assert_true(zone.grow(0.5).has_point(a2.pos), "둘째도 구급 자리 (%s)" % a2.pos)
	assert_true(absf(a1.pos.x - a2.pos.x) >= a1.length_cells, "겹치지 않는다")


func test_command_car_arrives_and_post_moves_beside_it() -> void:
	var sim := SimWorld.from_scenario(HR)
	sim.command.command_tick = 0
	var squads := sim.units.squads.size()
	sim.transfer.arrive_tick = sim.clock.tick + 1
	sim.step_ticks(2)
	var car := sim.command.resources.command_car()
	assert_true(car != null, "지휘대 도착 → 지휘차")
	assert_eq(sim.units.squads.size(), squads + 1, "지휘대 출동대 하나 (조 없음)")
	var sq: Squad = sim.units.squads[-1]
	assert_true(sq.hidden and sq.crews.is_empty(), "숨은 출동대")
	assert_true(not sim.command.resources.on_scene(sq.id), "현장 출동대 목록에 나오지 않는다")
	_until(sim, 90.0, func() -> bool: return not car.moving)
	var zone := Rect2(sim.building.zone_rect("command_post"))
	assert_true(zone.grow(0.5).has_point(car.pos), "현장지휘소 자리에 선다 (%s, 자리 %s)" % [car.pos, zone])
	sim.transfer.transfer({}, sim.clock.tick)
	var post := sim.command.post.post
	assert_true(Vector2(post).distance_to(car.pos) < car.width_cells + 4.0, "이양 뒤 지휘소 = 지휘차 옆 (%s, 차 %s)" % [post, car.pos])
	assert_true(post.y < car.pos.y, "길 쪽(북쪽) 옆")


func test_command_car_art() -> void:
	var map: Dictionary = SpriteArt.config().get("vehicles", {})
	assert_eq(str(map.get("지휘차", "")), "vehicles_command_van", "지휘차 그림")
	assert_true(ResourceLoader.exists("res://art/sprites/vehicles_command_van_0.png"), "그림 묶음")
	assert_true(ResourceSystem.zone_of_type("지휘차") == "command_post" and ResourceSystem.zone_of_type("구급차") == "ems", "차종별 자리")
	assert_eq(ResourceSystem.zone_of_type("펌프차"), "", "다른 차는 대기 줄")
