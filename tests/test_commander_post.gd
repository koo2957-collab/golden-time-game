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
