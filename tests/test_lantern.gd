extends TestSuite
## 헤드랜턴 빛 (2026-12-09 사용자: 시야가 좋을 때 빛이 벽을 통과해 아무 데서나 반짝거린다 — 벽을 통과하지 못하고 안정적으로)


func _layer(sim: SimWorld) -> Array:
	var sel := SelectionController.new()
	var layer := FloorLayer.new()
	layer.setup(sim, sel, IsoProjection.new())
	layer.level = sim.building.levels()[0]
	return [layer, sel]


func _free(nodes: Array) -> void:
	for n: Node in nodes:
		n.free()


## 실내 바닥 칸마다 16방향 빛줄기가 지나는 칸은 모두 지나갈 수 있는 칸 (벽·창·닫힌 문을 넘지 않는다)
func test_beam_stops_at_walls() -> void:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	var made := _layer(sim)
	var layer: FloorLayer = made[0]
	var lv: int = sim.building.levels()[0]
	var r := 6.0 / sim.building.cell_size_m
	var checked := 0
	var cut := 0
	var through := 0
	for room: Dictionary in sim.building.rooms(lv):
		var rect: Rect2i = room.rect
		var p := Vector2(rect.get_center()) + Vector2(0.5, 0.5)
		if not sim.pathfinder.passable(lv, floori(p.x), floori(p.y)):
			continue
		for j in 16:
			var d := Vector2.from_angle(TAU * j / 16.0)
			var l := layer._lamp_ray(lv, p, d, r)
			checked += 1
			if l < r - 0.01:
				cut += 1
			var s := 0.0
			while s <= l:
				var q := p + d * s
				if not sim.pathfinder.passable(lv, floori(q.x), floori(q.y)):
					through += 1
					break
				s += 0.1
	assert_true(checked > 20, "방 여러 곳에서 빛을 쏴 봤다 (%d)" % checked)
	assert_true(cut * 3 > checked, "6m 안에 벽이 있으면 빛이 짧아진다 (%d/%d)" % [cut, checked])
	assert_eq(through, 0, "빛이 벽·닫힌 문 칸을 지나지 않는다")
	_free(made)


## 닫힌 문은 빛을 막고 열면 통과한다
func test_closed_door_blocks_light() -> void:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	var made := _layer(sim)
	var layer: FloorLayer = made[0]
	var tried := false
	for o in sim.fire.openings:
		if o.kind != Opening.Kind.DOOR or o.cells.size() != 1:
			continue
		var c: Vector2i = o.cells[0]
		# 문 칸 양옆(가로 또는 세로)이 둘 다 바닥인 문
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			var a := c - d
			var b := c + d
			if not sim.building.is_walkable(o.level, a.x, a.y) or not sim.building.is_walkable(o.level, b.x, b.y):
				continue
			var from := Vector2(a) + Vector2(0.5, 0.5)
			var dir := Vector2(d)
			sim.pathfinder.set_blocked(o.level, c, true)
			var shut := layer._lamp_ray(o.level, from, dir, 4.0)
			sim.pathfinder.set_blocked(o.level, c, false)
			var open := layer._lamp_ray(o.level, from, dir, 4.0)
			assert_true(shut < 1.0, "닫힌 문 앞에서 빛이 멈춘다 (%.2f칸)" % shut)
			assert_true(open > 1.5, "문을 열면 빛이 문 너머로 간다 (%.2f칸)" % open)
			tried = true
			break
		if tried:
			break
	assert_true(tried, "양옆이 바닥인 문을 찾았다")
	_free(made)


## 그림이 45° 바뀌어도 빛은 한 번에 튀지 않고 돌아간다
func test_beam_turns_smoothly() -> void:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	var made := _layer(sim)
	var layer: FloorLayer = made[0]
	var cfg: Dictionary = SpriteArt.config().get("lantern", {})
	var first: Array = layer._lantern_follow(7, 0.0, 6.0, cfg)
	assert_true(absf(float(first[0])) < 0.001, "처음엔 바로 그 방향")
	# 0.1초 전에 0°를 보고 있었다고 두고 90° 쪽으로 바뀐 그림을 따라간다
	layer._lantern_aim[7] = [0.0, 6.0, Time.get_ticks_msec() - 100]
	var next: Array = layer._lantern_follow(7, PI / 2.0, 6.0, cfg)
	var want := deg_to_rad(float(cfg.get("turn_deg_s", 240.0))) * 0.1
	assert_true(float(next[0]) > 0.0 and float(next[0]) < PI / 2.0 - 0.1, "한 번에 90°로 튀지 않는다 (%.2f rad)" % float(next[0]))
	assert_true(absf(float(next[0]) - want) < 0.05, "초당 turn_deg_s 만큼 돈다 (%.2f / %.2f)" % [float(next[0]), want])
	# 길이도 천천히 (짙은 연기로 들어가 짧아질 때)
	layer._lantern_aim[7] = [0.0, 6.0, Time.get_ticks_msec() - 100]
	var shorter: Array = layer._lantern_follow(7, 0.0, 2.0, cfg)
	assert_true(float(shorter[1]) > 2.0 and float(shorter[1]) < 6.0, "길이도 한 번에 바뀌지 않는다 (%.2f m)" % float(shorter[1]))
	_free(made)
