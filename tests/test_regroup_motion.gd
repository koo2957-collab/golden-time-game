extends TestSuite
## 방향을 바꿀 때 자연스럽게 (2026-12-20 사용자): ① 방수 중 방향을 바꾸면 뒤 사람이 호스와 떨어져 미끄러졌다 → 일어서서
## 새 방향이 이어지면 걸어가 방수 자세를 다시 잡고, 그동안 호스는 관창수 손까지. ② 들것을 옮길 때 앞 대원이 칸마다 조장 둘레를
## 뛰고 멈춰도 제자리걸음을 했다 → 지나온 길의 방향 + 여유각, 자리는 돌아가며, 멈추면 서 있다. 화면 없이 계산만 본다

const SCENARIO := "res://data/scenarios/dev_squad_house_fire.json"


func _layer(sim: SimWorld) -> Array:
	var sel := SelectionController.new()
	var layer := FloorLayer.new()
	layer.setup(sim, sel, IsoProjection.new())
	layer.level = 1
	layer.smooth = true
	return [layer, sel]


func _free(nodes: Array) -> void:
	for n: Node in nodes:
		n.free()


## 사방이 트인 빈 터 (가운데 칸). 없으면 (-1, -1)
func _open_ground(b: BuildingData) -> Vector2i:
	for y in range(10, b.height - 10):
		for x in range(10, b.width - 10):
			var free := true
			for yy in range(y - 6, y + 7):
				for xx in range(x - 6, x + 7):
					free = free and b.is_walkable(1, xx, yy) and b.cell(1, xx, yy) in BuildingData.OUTDOOR
					if not free:
						break
				if not free:
					break
			if free:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _spray(layer: FloorLayer, crew: Crew, art: SpriteArt.SpriteSet, ms: int) -> Dictionary:
	layer.ui_ms_override = ms
	layer._spray_cache.clear()
	return layer._spray_layout(crew, art, 0.0)


func test_spray_turn_helpers_walk_then_kneel_again() -> void:
	var sim := SimWorld.from_scenario(SCENARIO, false)
	var crew := sim.units.get_crew(0)
	var nodes := _layer(sim)
	var layer: FloorLayer = nodes[0]
	var art := SpriteArt.get_set(str(SpriteArt.config().get("crew", "")))
	var ws := crew.workers()
	var at := _open_ground(sim.building)
	assert_true(art != null and ws.size() >= 2 and at.x >= 0, "그림 · 조원 · 빈 터")
	if art == null or ws.size() < 2 or at.x < 0:
		_free(nodes)
		return
	var hose := HoseLine.new()
	hose.id = 910
	hose.vehicle_id = sim.units.vehicles[0].id
	hose.crew_id = crew.id
	hose.flowing = true
	hose.spraying = true
	hose.charged = true
	hose.water_head = 9999.0
	for x in range(at.x - 6, at.x + 1):
		hose.points.append(Vector3i(x, at.y, 1))
	var lead_at := Vector2(at) + Vector2(0.5, 0.5)
	hose.aim = lead_at + Vector2(6.0, 0.0)
	sim.water.hoses.append(hose)
	for ff in crew.members():
		ff.aboard = false
		ff.level = 1
		ff.prev_level = 1
		ff.crouched = false
		ff.pos = lead_at
		ff.prev_pos = lead_at
		ff.path.clear()
	var helper := ws[1]
	var first := _spray(layer, crew, art, 10000)
	var settled_anim := str(first.anims.get(helper.id, ""))
	assert_true(settled_anim.begins_with("spray_"), "처음은 방수 자세 (%s)" % settled_anim)
	# 남쪽으로 돌려 겨눈다: 관창수는 바로 돌고, 2번은 일어서서 기다린다 — 호스는 관창수 손까지
	hose.aim = lead_at + Vector2(0.0, 6.0)
	var turn := _spray(layer, crew, art, 10100)
	assert_eq(int(turn.k), 2, "관창수는 바로 남쪽")
	assert_true(str(turn.anims.get(crew.leader.id, "")).begins_with("spray_"), "관창수는 계속 방수")
	assert_eq(str(turn.anims.get(helper.id, "")), "idle", "2번은 방수 자세를 풀고 선다")
	assert_true(turn.has("ground_tail") and (turn.ground_tail as Vector2).distance_to(lead_at) < 1.0 / sim.units.cell_size_m,
		"호스는 관창수 손까지 (%s)" % str(turn.get("ground_tail")))
	assert_true(float(turn.get("tail_h", 0.0)) > 0.5, "관창 결합구 높이까지 올라간다")
	# 새 방향이 이어지면 걸어서 새 자리로
	var hold_ms := int(float(HoseDraw.style().get("spray_regroup_hold_s", 1.0)) * 1000.0)
	var ms := 10100
	var walked := false
	var back_in_line := false
	for i in 40:
		ms += 200
		var lay := _spray(layer, crew, art, ms)
		var anim := str(lay.anims.get(helper.id, ""))
		if anim == "walk":
			walked = true
			assert_true(bool(lay.get("walk", {}).get(helper.id, false)), "걷는 그림이면 다리가 움직인다")
			assert_true(ms - 10100 >= hold_ms - 200, "새 방향이 이어지기 전에는 걷지 않는다 (%dms)" % (ms - 10100))
		if anim.begins_with("spray_"):
			back_in_line = true
			assert_eq(int(lay.ks.get(helper.id, -1)), 2, "다시 방수 자세는 관창수와 같은 쪽")
			assert_true(not lay.has("walk") or not bool(lay.walk.get(helper.id, false)), "자리 잡으면 서 있다")
			break
	assert_true(walked, "새 자리로 걸어간다")
	assert_true(back_in_line, "도착하면 방수 자세를 다시 잡는다")
	_free(nodes)


## 겨눈 쪽이 잠깐 바뀌었다 돌아오면 뒤 사람은 옮기지 않는다 (물줄기가 경계에서 흔들려도 줄이 오가지 않게)
func test_spray_brief_turn_does_not_move_helpers() -> void:
	var sim := SimWorld.from_scenario(SCENARIO, false)
	var crew := sim.units.get_crew(0)
	var nodes := _layer(sim)
	var layer: FloorLayer = nodes[0]
	var art := SpriteArt.get_set(str(SpriteArt.config().get("crew", "")))
	var ws := crew.workers()
	var at := _open_ground(sim.building)
	if art == null or ws.size() < 2 or at.x < 0:
		assert_true(false, "그림 · 조원 · 빈 터")
		_free(nodes)
		return
	var hose := HoseLine.new()
	hose.id = 911
	hose.vehicle_id = sim.units.vehicles[0].id
	hose.crew_id = crew.id
	hose.flowing = true
	hose.spraying = true
	hose.charged = true
	hose.water_head = 9999.0
	for x in range(at.x - 6, at.x + 1):
		hose.points.append(Vector3i(x, at.y, 1))
	var lead_at := Vector2(at) + Vector2(0.5, 0.5)
	hose.aim = lead_at + Vector2(6.0, 0.0)
	sim.water.hoses.append(hose)
	for ff in crew.members():
		ff.aboard = false
		ff.level = 1
		ff.prev_level = 1
		ff.crouched = false
		ff.pos = lead_at
		ff.prev_pos = lead_at
		ff.path.clear()
	var helper := ws[1]
	var first := _spray(layer, crew, art, 20000)
	var spot0: Vector2 = first.spots[helper.id]
	hose.aim = lead_at + Vector2(0.0, 6.0)
	_spray(layer, crew, art, 20200)
	_spray(layer, crew, art, 20400)
	hose.aim = lead_at + Vector2(6.0, 0.0)
	var again := _spray(layer, crew, art, 20600)
	assert_true(str(again.anims.get(helper.id, "")).begins_with("spray_"), "돌아오면 바로 방수 자세 (%s)" % str(again.anims.get(helper.id, "")))
	assert_true((again.spots[helper.id] as Vector2).distance_to(spot0) < 0.05, "자리는 그대로")
	_free(nodes)


## 들것 이송 중인 구급대 [sim, 층 그림 노드들, 조, 그림 묶음] — 바깥 빈 터에서 주 들것
func _cot_scene() -> Array:
	var sim := SimWorld.from_scenario(SCENARIO, false)
	var nodes := _layer(sim)
	var crew: Crew = null
	for c in sim.units.crews:
		if crew == null and c.partner != null and c.leader != null:
			crew = c
	var sq: Squad = sim.units.squads[crew.squad_id]
	sq.type = "구급대"
	var vic: Victim = sim.rescue.victims[0]
	vic.state = Victim.State.RESCUED
	vic.level = 1
	vic.carried_by = crew.id
	var pt := EmsSystem.Patient.new()
	pt.victim_id = vic.id
	pt.crew_id = crew.id
	pt.stage = EmsSystem.Stage.CARRYING
	sim.ems.patients.append(pt)
	for ff in crew.members():
		ff.aboard = false
		ff.level = 1
		ff.prev_level = 1
		ff.path.clear()
	return [sim, nodes, crew, SpriteArt.crew_set("구급대")]


func _put(ff: Firefighter, from: Vector2, to: Vector2) -> void:
	ff.prev_pos = from
	ff.pos = to


## 대각선 계단 모양 길(칸마다 동·남 번갈아)을 밀고 가도 들것 방향이 칸마다 바뀌지 않고, 앞 대원은 한 번에 크게 뛰지 않는다
func test_cot_direction_steady_and_mate_does_not_jump() -> void:
	var s := _cot_scene()
	var sim: SimWorld = s[0]
	var layer: FloorLayer = (s[1] as Array)[0]
	var crew: Crew = s[2]
	var art: SpriteArt.SpriteSet = s[3]
	var at := _open_ground(sim.building)
	if at.x < 0 or art == null or art.frames("cot_a") <= 0:
		assert_true(false, "빈 터 · 들것 그림")
		_free(s[1])
		return
	var p := Vector2(at) + Vector2(-5.5, -5.5)
	var ks: Array[int] = []
	var last_mate: Variant = null
	var biggest := 0.0
	var ms := 30000
	for i in 18:
		var step := Vector2(0.5, 0.0) if i % 2 == 0 else Vector2(0.0, 0.5)
		# 칸 사이를 여러 번 나눠 걷는다 (한 틱 걸음)
		for sub in 4:
			var from := p
			p += step / 4.0
			_put(crew.leader, from, p)
			ms += 33
			layer.ui_ms_override = ms
			var el := layer._ems_carry_layout(crew, art, 0.0)
			assert_true(not el.is_empty(), "들것 이송 배치")
			if el.is_empty():
				_free(s[1])
				return
			if i >= 6:
				ks.append(int(el.k))
			var m: Vector2 = el.spots.get(crew.partner.id, Vector2.ZERO)
			if last_mate != null:
				biggest = maxf(biggest, (m - p).distance_to((last_mate as Vector2)))
			last_mate = m - p
	var changes := 0
	for i in range(1, ks.size()):
		if ks[i] != ks[i - 1]:
			changes += 1
	assert_true(changes <= 1, "대각선 길에서 방향이 칸마다 바뀌지 않는다 (%d번)" % changes)
	assert_true(biggest * sim.units.cell_size_m < 0.35, "앞 대원이 조장 둘레를 한 번에 크게 뛰지 않는다 (%.2fm)" % (biggest * sim.units.cell_size_m))
	_free(s[1])


## 방향이 직각으로 바뀌어도 앞 대원 자리는 돌아가며 옮긴다 (그림 방향은 바로)
func test_cot_mate_swings_around_on_turn() -> void:
	var s := _cot_scene()
	var sim: SimWorld = s[0]
	var layer: FloorLayer = (s[1] as Array)[0]
	var crew: Crew = s[2]
	var art: SpriteArt.SpriteSet = s[3]
	var at := _open_ground(sim.building)
	if at.x < 0 or art == null or art.frames("cot_a") <= 0:
		assert_true(false, "빈 터 · 들것 그림")
		_free(s[1])
		return
	var p := Vector2(at) + Vector2(-5.5, 0.5)
	var ms := 40000
	# 동쪽으로 걷다가
	for i in 12:
		var from := p
		p += Vector2(0.25, 0.0)
		_put(crew.leader, from, p)
		ms += 33
		layer.ui_ms_override = ms
		layer._ems_carry_layout(crew, art, 0.0)
	# 남쪽으로 꺾는다
	var offs: Array[Vector2] = []
	var k_last := -1
	for i in 16:
		var from := p
		p += Vector2(0.0, 0.25)
		_put(crew.leader, from, p)
		ms += 33
		layer.ui_ms_override = ms
		var el := layer._ems_carry_layout(crew, art, 0.0)
		offs.append((el.spots[crew.partner.id] as Vector2) - p)
		k_last = int(el.k)
	assert_eq(k_last, 2, "결국 남쪽을 본다")
	var biggest := 0.0
	for i in range(1, offs.size()):
		biggest = maxf(biggest, offs[i].distance_to(offs[i - 1]))
	assert_true(biggest * sim.units.cell_size_m < 0.35, "꺾을 때도 앞 대원은 조금씩 돈다 (%.2fm)" % (biggest * sim.units.cell_size_m))
	_free(s[1])


## 멈춰 있으면 둘 다 첫 장으로 서 있고(제자리걸음 없음), 걸을 때 앞 대원의 발은 조장 걸음에 맞춘다
func test_cot_stopped_stands_still() -> void:
	var s := _cot_scene()
	var sim: SimWorld = s[0]
	var layer: FloorLayer = (s[1] as Array)[0]
	var crew: Crew = s[2]
	var art: SpriteArt.SpriteSet = s[3]
	var at := _open_ground(sim.building)
	if at.x < 0 or art == null or art.frames("cot_a") <= 0:
		assert_true(false, "빈 터 · 들것 그림")
		_free(s[1])
		return
	var p := Vector2(at) + Vector2(0.5, 0.5)
	_put(crew.leader, p, p)
	_put(crew.partner, p, p)
	layer.ui_ms_override = 50000
	var lead_pose := layer._unit_pose(crew.leader, crew, art)
	var mate_pose := layer._unit_pose(crew.partner, crew, art)
	assert_eq(str(lead_pose[0]), "cot_a", "조장은 들것 미는 그림")
	assert_eq(str(mate_pose[0]), "cot_b", "앞 대원은 들것 잡은 그림")
	assert_eq(int(lead_pose[2]), 0, "멈추면 조장은 첫 장")
	assert_eq(int(mate_pose[2]), 0, "멈추면 앞 대원도 첫 장")
	# 조장이 걸으면 (앞 대원의 시뮬레이션 자리는 그대로여도) 앞 대원도 같은 장
	_put(crew.leader, p, p + Vector2(0.2, 0.0))
	crew.leader.walked_cells = 3.3
	var lw := layer._unit_pose(crew.leader, crew, art)
	var mw := layer._unit_pose(crew.partner, crew, art)
	assert_eq(int(mw[2]), int(lw[2]), "걸을 때 두 사람 발 박자가 같다 (%d / %d)" % [int(lw[2]), int(mw[2])])
	_free(s[1])
