extends TestSuite
## 전진지휘 (SOP 101-3.1.2·3.2·3.3, 2026-12-08 B2): 지휘관이 건물 안(위험지역)에 들어가면 전진지휘.
## 이동지휘와 같은 대가(상황판 갱신 지연·일상 보고 놓침)를 지휘소가 없어도 받는다.
## 큰 재난(5층 이상·지하·3단계 이상 스테이지)이거나 이양받은 뒤면 디브리핑(지휘소 평가)에 지적한다


func _indoor_cell(sim: SimWorld) -> Vector2:
	var b := sim.building
	var lv: int = b.levels()[0]
	for y in b.height:
		for x in b.width:
			var p := Vector2(x, y) + Vector2(0.5, 0.5)
			if sim.command.interior.indoor(lv, p) and sim.pathfinder.nearest_walkable(lv, Vector2i(x, y)) == Vector2i(x, y):
				return p
	return Vector2(-1, -1)


func _go_inside(sim: SimWorld) -> void:
	var c := sim.command.commander
	c.aboard = false
	c.path.clear()
	c.level = sim.building.levels()[0]
	c.pos = _indoor_cell(sim)
	sim.step_ticks(2)


func test_small_fire_forward_is_fine() -> void:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	var post := sim.command.post
	assert_true(not post.large, "주택 화재는 큰 재난이 아님")
	_go_inside(sim)
	assert_eq(post.mode, CommandPost.Mode.FORWARD, "건물 안 = 전진지휘")
	assert_true(post.penalized(), "지휘소가 없어도 상황판 갱신 지연·보고 놓침")
	var ev := sim.events.of_type("command_mode")
	assert_true(not ev.is_empty() and str(ev[-1].mode) == "전진지휘" and str(ev[-1].why) == "", "지적 없이 기록")
	# 밖으로 나오면 끝
	var c := sim.command.commander
	c.pos = Vector2(1.5, float(sim.building.height) - 1.5)
	sim.step_ticks(2)
	assert_true(post.mode != CommandPost.Mode.FORWARD, "나오면 전진지휘 끝")
	assert_true(int(post.forward_log[0].end) >= 0, "끝난 시각")


func test_large_fire_forward_is_flagged() -> void:
	var sim := SimWorld.from_scenario("res://data/scenarios/sop213_3_15f_day_low.json")
	var post := sim.command.post
	assert_true(post.large, "15층 아파트는 큰 재난")
	_go_inside(sim)
	assert_eq(post.mode, CommandPost.Mode.FORWARD, "전진지휘")
	assert_true(str(post.forward_log[0].why).contains("101-3.2"), "처음부터 고정지휘 지적 (%s)" % post.forward_log[0].why)
	var ev := Evaluator.new()
	ev.sim = sim
	var out: Dictionary = ev._check_command_post()
	assert_true(str(out.get("detail", "")).contains("전진지휘"), "지휘소 평가에 지적 (%s)" % out.get("detail", ""))
	assert_true(float(out.get("score", 1.0)) < 0.5, "점수 낮음")
