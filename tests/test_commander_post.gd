extends TestSuite
## 선착대장이 도착하면 A면 앞에 선다 (2026-12-11 사용자 결정, SiteSurvey.front_post — SOP 104-1.1 ①·1.3, 거리는 SOP 205-1.3 비율을 게임 설정값 범위로 자름).
## A면 앞 바깥(차도 아님), A면만 확인되는 자리(면 폭 안 — 둘러보기는 그대로 남는다), 개발·시험 시나리오는 예전 spawn 그대로.

const DIR := "res://data/scenarios/"


func _play_scenarios() -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".json") and not f.begins_with("dev_"):
			out.append(DIR + f)
	return out


func test_commander_stands_in_front_of_a_face() -> void:
	for path in _play_scenarios():
		var sim := SimWorld.from_scenario(path, false)
		if sim == null:
			continue
		var b := sim.building
		var res := sim.command.resources
		var p: Vector2 = res._commander_dest if sim.command.commander.aboard else sim.command.commander.pos
		var name := path.get_file()
		var lv := b.levels()[0]
		var t := b.cell(lv, floori(p.x), floori(p.y))
		assert_true(t in BuildingData.OUTDOOR and t != BuildingData.Cell.VOID, name + " 바깥 땅에 선다")
		assert_true(t != BuildingData.Cell.ROAD, name + " 차도 위가 아니다 (SOP 104-1.3 ③)")
		var faces := sim.command.survey.faces_visible_from(p)
		assert_true("A" in faces, name + " A면이 보인다 (%s)" % [faces])
		assert_eq(faces.size(), 1, name + " A면만 — 나머지 면은 둘러보기로 (%s)" % [faces])
		var fp := Rect2(b.footprint(lv))
		var dx := maxf(0.0, maxf(fp.position.x - p.x, p.x - fp.end.x))
		var dy := maxf(0.0, maxf(fp.position.y - p.y, p.y - fp.end.y))
		var dist_m := Vector2(dx, dy).length() * b.cell_size_m
		assert_true(dist_m >= 3.0 - 0.01 and dist_m <= 22.0, name + " 건물과 거리 %.1fm" % dist_m)


func test_dev_scenario_keeps_spawn() -> void:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH, false)
	var p: Vector2 = sim.command.resources._commander_dest if sim.command.commander.aboard else sim.command.commander.pos
	assert_eq(p, Vector2(6.5, 38.5), "개발 시나리오는 stand: spawn — 예전 자리")


## 2026-12-12 사용자 결정: 선착 펌프차에서 내릴 때 현장에 선 차가 기본 화면에서 지휘관을 가리지 않는 자리로 다시 고른다
## (선착 펌프차 인근 — SOP 104-1.1 ①, 가림·거리는 게임 설정값)
func test_commander_not_hidden_by_vehicles_when_alighting() -> void:
	for name in ["sop214_1_day_living", "sop213_1_apartment_3f", "stage3_3_warehouse"]:
		var sim := SimWorld.from_scenario(DIR + name + ".json")
		var res := sim.command.resources
		res.clear_schedule()
		res.arrival_drive = true
		sim.issue(CommandOrder.make("arrive", [], 0, Vector3i.ZERO, {"gap_s": 3.0}))
		var c := sim.command.commander
		var picked := false
		for i in roundi(150.0 / SimClock.TICK_DT):
			sim.step_ticks(1)
			if not c.aboard or res.alighting.any(func(a: Dictionary) -> bool: return int(a.ff) == ResourceSystem.COMMANDER_ID):
				picked = true
				break
		assert_true(picked, name + " 선착대장이 내린다")
		var dest: Vector2 = res._commander_dest
		var survey := sim.command.survey
		assert_true(not survey.hidden_by_vehicle(dest, survey.vehicle_bodies()), name + " 내릴 자리 %s 를 차가 가리지 않는다" % [dest])
		var pump := res.first_pump()
		var at := pump.final_goal() if pump.moving else pump.pos
		assert_true(dest.distance_to(at) * sim.building.cell_size_m <= 14.0 + 0.01, name + " 선착 펌프차 인근")
		assert_true("A" in survey.faces_visible_from(dest), name + " A면이 보인다")


## 가림 판정: 차 바로 앞(보는 사람 쪽)은 보이고, 차 바로 뒤는 가린다
func test_hidden_by_vehicle_geometry() -> void:
	var sim := SimWorld.from_scenario(DIR + "sop214_1_day_living.json", false)
	var survey := sim.command.survey
	var poly := PackedVector2Array([Vector2(40, 40), Vector2(54, 40), Vector2(54, 45), Vector2(40, 45)])
	var bodies: Array[Dictionary] = [{"poly": poly, "h": 3.0}]
	assert_true(survey.hidden_by_vehicle(Vector2(47, 38.5), bodies), "차 뒤 0.75m 는 가린다")
	assert_true(not survey.hidden_by_vehicle(Vector2(47, 47), bodies), "차 앞은 보인다")
	assert_true(not survey.hidden_by_vehicle(Vector2(47, 30), bodies), "차 뒤 5m 는 머리 위로 보인다")
