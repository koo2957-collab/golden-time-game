extends TestSuite
## 문 그림 (2026-11-30 사용자: 문이 너무 작고 상자처럼 두껍다 — 실제 문처럼).
## 그림만 실제 폭으로 넓히고(옆 벽은 문 높이 아래만 물림) 시뮬레이션 문 폭은 그대로. 방화문은 피난 방향(계단실 쪽), 바깥 문은 밖으로


func _layer(sim: SimWorld) -> Array:
	var sel := SelectionController.new()
	var layer := FloorLayer.new()
	layer.setup(sim, sel, IsoProjection.new())
	layer.level = sim.building.levels()[0]
	return [layer, sel]


func _door_at(sim: SimWorld, c: Vector2i) -> Opening:
	for o in sim.fire.openings:
		if o.kind == Opening.Kind.DOOR and o.level == sim.building.levels()[0] and c in o.cells:
			return o
	return null


func test_doors_drawn_real_width() -> void:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	var made := _layer(sim)
	var layer: FloorLayer = made[0]
	var cm := sim.building.cell_size_m
	var lay := layer._door_layout()
	var wide := 0
	var narrow := 0
	for o: Opening in lay.geo:
		var g: Dictionary = lay.geo[o]
		var w_m: float = (float(g.a1) - float(g.a0)) * cm
		var want: float = layer.stack.params.door_widths.get(g.kind, 0.9)
		if w_m >= want - 0.01:
			wide += 1
		else:
			narrow += 1
		assert_true(w_m >= o.cells.size() * cm - 0.001, "그림 폭은 도면 칸보다 좁지 않다")
	assert_true(wide > 0 and wide >= narrow * 3, "대부분의 문이 실제 폭으로 그려진다 (넓힘 %d, 옆이 막혀 덜 넓힘 %d)" % [wide, narrow])
	assert_true(not lay.cut.is_empty(), "넓힌 만큼 옆 벽 칸을 그림에서 물린다")
	for c: Vector2i in lay.cut:
		var v: Vector4 = lay.cut[c]
		assert_true(v.x + v.y < 1.0 and v.z + v.w < 1.0, "물림은 한 칸보다 짧다 %s" % c)
		assert_eq(sim.building.cell(layer.level, c.x, c.y), BuildingData.Cell.WALL, "물리는 칸은 벽 %s" % c)
	assert_eq(sim.fire.config.value("min_door_width_m"), 0.8, "시뮬레이션 문 폭은 그대로 (그림만 넓힘)")
	made[1].free()
	layer.free()


func test_swing_direction() -> void:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	var b := sim.building
	# 계단실(28~29열 계단) 아래 벽의 문 (28, 10)을 방화문으로: 북쪽이 계단실 → 북쪽(-1)으로 열린다 (피난 방향)
	var stair_door := _door_at(sim, Vector2i(28, 10))
	assert_true(stair_door != null, "계단실 문이 있다")
	b.fire_doors.append(Vector2i(28, 10))
	var made := _layer(sim)
	var layer: FloorLayer = made[0]
	var lay := layer._door_layout()
	var g: Dictionary = lay.geo[stair_door]
	assert_eq(g.kind, "fire", "방화문")
	assert_eq(g.swing, -1, "방화문은 계단실 쪽으로 열린다")
	# 바깥 문은 바깥으로, 방문은 화면 앞쪽(+1)으로
	for o: Opening in lay.geo:
		var go: Dictionary = lay.geo[o]
		if o == stair_door:
			continue
		if bool(go.outer):
			var c0 := o.cells[0]
			var front := Vector2i(c0.x, c0.y + 1) if go.along_x else Vector2i(c0.x + 1, c0.y)
			var outside_front := not b.in_bounds(front.x, front.y) or b.cell(layer.level, front.x, front.y) in BuildingData.OUTDOOR
			assert_eq(go.swing, 1 if outside_front else -1, "바깥 문은 바깥쪽으로 %s" % c0)
		elif go.kind == "wood":
			assert_eq(go.swing, 1, "방문은 화면 앞쪽으로 (벽 뒤에 숨지 않게)")
	made[1].free()
	layer.free()


func test_unit_entrance_opens_to_common() -> void:
	# 세대 현관문(방화문·철문)은 복도·계단실 쪽으로 (2026-11-30 사용자: 세대 현관문은 복도 쪽으로)
	var sim := SimWorld.from_scenario("res://data/scenarios/sop213_1_apartment_3f.json")
	var made := _layer(sim)
	var layer: FloorLayer = made[0]
	var checked := 0
	for lv in sim.building.levels():
		layer.level = lv
		var lay := layer._door_layout()
		for o: Opening in lay.geo:
			var g: Dictionary = lay.geo[o]
			if g.kind != "fire" or bool(g.outer):
				continue
			var c0 := o.cells[0]
			var hi := Vector2i(c0.x, c0.y + 1) if g.along_x else Vector2i(c0.x + 1, c0.y)
			var lo := Vector2i(c0.x, c0.y - 1) if g.along_x else Vector2i(c0.x - 1, c0.y)
			var common := 1 if layer._common_room_at(hi) else (-1 if layer._common_room_at(lo) else 0)
			if common == 0:
				continue
			assert_eq(g.swing, common, "%d층 세대 현관 방화문 %s 은 공용 공간 쪽으로" % [sim.building.floor_number(lv), c0])
			checked += 1
	assert_true(checked >= 2, "세대 현관 방화문을 확인했다 (%d개)" % checked)
	# 복도와 실 사이의 철문·방화문도 복도 쪽으로 (주택 방1 문을 방화문으로 바꿔 본다)
	var sim2 := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	var made2 := _layer(sim2)
	var l2: FloorLayer = made2[0]
	var found := false
	for o in sim2.fire.openings:
		if o.kind != Opening.Kind.DOOR or o.level != l2.level or o.room_a == Opening.OUTSIDE or o.room_b == Opening.OUTSIDE:
			continue
		var c0 := o.cells[0]
		var along_x := l2._opening_face(c0.x, c0.y) == "S"
		var hi := Vector2i(c0.x, c0.y + 1) if along_x else Vector2i(c0.x + 1, c0.y)
		var lo := Vector2i(c0.x, c0.y - 1) if along_x else Vector2i(c0.x - 1, c0.y)
		if l2._common_room_at(hi) == l2._common_room_at(lo) or l2._stair_room_at(hi) or l2._stair_room_at(lo):
			continue
		sim2.building.fire_doors.append(c0)
		l2._door_layouts.clear()
		var g: Dictionary = l2._door_layout().geo[o]
		assert_eq(g.swing, 1 if l2._common_room_at(hi) else -1, "복도와 실 사이 방화문은 복도 쪽으로 %s" % c0)
		found = true
		break
	assert_true(found, "주택에 복도와 실 사이 문이 있다")
	made[1].free()
	layer.free()
	made2[1].free()
	l2.free()


func test_params_from_json() -> void:
	var p := ViewParams.load_default()
	assert_true(p.door_widths.wood >= 0.8 and p.door_widths.fire >= p.door_widths.wood, "방문·방화문 그림 폭")
	assert_true(p.door_leaf_m < 0.1, "문짝은 얇다 (상자가 아님)")
	assert_true(p.door_open_deg > 45.0 and p.door_open_deg <= 90.0, "열린 문짝 각도")
