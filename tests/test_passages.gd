extends TestSuite
## 15층·25층 아파트 새 평면 (2026-12-15): 문짝 없는 통로·승강로 칸, 공용부, 4베이 세대

const APT := "res://data/buildings/apartment_15f.json"
const SCENARIOS: Array[String] = ["sop213_3_15f_day_low", "sop213_4_15f_night_mid", "sop213_5_15f_winter_high", "sop222_1_highrise_25f"]


func _sim(id := SCENARIOS[0]) -> SimWorld:
	var s := SimWorld.from_scenario("res://data/scenarios/%s.json" % id, false)
	s.perception.enabled = false
	return s


func _room(sim: SimWorld, id: String) -> Compartment:
	for c in sim.fire.comps:
		if c.id == id:
			return c
	return null


func test_passage_joins_living_and_hall() -> void:
	var sim := _sim()
	var living := _room(sim, "3F_01_living")
	var hall := _room(sim, "3F_01_hall")
	var found: Opening = null
	for oi in living.openings:
		var o := sim.fire.openings[oi]
		if o.kind == Opening.Kind.PASSAGE:
			found = o
	assert_true(found != null and found.other_side(living.index) == hall.index, "거실·주방 ↔ 안쪽 복도 통로")
	if found == null:
		return
	assert_true(found.is_open and found.top >= living.height - 0.01 and found.cells.size() == 2, "늘 열려 있고 천장까지 트였다 (두 칸)")
	var c := found.cells[0]
	assert_true(sim.fire.opening_at(Vector3i(c.x, c.y, 3)) == null, "통로는 문·창 명령의 대상이 아니다")
	assert_true(sim.doors.door_at(Vector3i(c.x, c.y, 3)) == null and sim.building.is_walkable(3, c.x, c.y), "그냥 걸어서 지난다")


func test_smoke_flows_through_passage() -> void:
	var sim := _sim()
	var hall := _room(sim, "%dF_01_hall" % _fire_level(sim))
	for i in 40:
		sim.step_ticks(50)
		if hall.layer_depth > 0.3:
			break
	assert_true(hall.layer_depth > 0.3, "거실 불의 연기가 통로로 안쪽 복도에 찬다 (%.2fm, %d초)" % [hall.layer_depth, sim.clock.tick / 10])


func _fire_level(sim: SimWorld) -> int:
	return int(sim.scenario.fire.ignitions[0].level)


func test_shaft_is_inside_but_blocked() -> void:
	var b := BuildingData.from_file(APT)
	var n := 0
	for y in b.height:
		for x in b.width:
			if b.cell(5, x, y) == BuildingData.Cell.SHAFT:
				n += 1
				assert_true(not b.is_walkable(5, x, y) and not BuildingData.Cell.SHAFT in BuildingData.OUTDOOR, "승강로는 걷지 못하는 실내")
	assert_true(n >= 36, "승강기 두 대 + 배관 샤프트 (%d칸)" % n)
	assert_eq(b.lift_doors.size(), 6 * 15, "승강기 문 두 벌 × 15층")


func test_common_core() -> void:
	for id: String in [SCENARIOS[0], "sop222_1_highrise_25f"]:
		var sim := _sim(id)
		var b := sim.building
		assert_true(sim.elevator.available(), "비상용승강기 있음")
		for lv in b.levels():
			var lift := b.room_at(lv, sim.elevator.cell.x, sim.elevator.cell.y)
			assert_eq(str(lift.name), "공용복도", "%d층 승강장은 공용복도" % lv)
			var out: Vector3i = b.outlets[b.outlet_on(lv)]
			assert_eq(str(b.room_at(lv, out.x, out.y).name), "공용복도", "%d층 방수구는 공용복도" % lv)
		assert_eq(sim.unit_layout.units.filter(func(u: Dictionary) -> bool: return u.level == 1).size(), 0, "1층에는 세대가 없다")
		# 계단실 방화문: 타지 않는 문, 처음에는 열려 있다
		var o := sim.fire.opening_at(Vector3i(29, 11, 5))
		assert_true(o != null and o.is_open and b.door_kind(o.cells, false) == "fire", "계단실 방화문은 열린 상태로 시작")


func test_scenarios_fit_the_plan() -> void:
	for id in SCENARIOS:
		var sim := _sim(id)
		var lv := _fire_level(sim)
		for ig: Dictionary in sim.scenario.fire.ignitions:
			var i := sim.fire.grid.index(int(ig.level), int(ig.cell[0]), int(ig.cell[1]))
			assert_true(sim.fire.grid.material_name(i) != "", "%s 발화 칸에 가연물" % id)
		for v in sim.rescue.victims:
			assert_true(sim.fire.compartment_at(v.level, floori(v.pos.x), floori(v.pos.y)) != null, "%s %s 은 방 안" % [id, v.name])
		for w: Dictionary in sim.scenario.site.witnesses:
			for rid: String in w.statements.victims.get("rooms", []):
				assert_true(_room(sim, rid) != null, "%s 진술의 방 %s" % [id, rid])
		for rid: String in sim.scenario.site.lights:
			assert_true(_room(sim, rid) != null, "%s 불 켜진 방 %s" % [id, rid])
		# 1층 도로에서 발화 세대 현관 앞까지 걸어간다
		var front: Vector2i = sim.unit_layout.unit_named("%d01호" % lv).front_door
		assert_eq(front, Vector2i(30, 15), "01호 현관은 북쪽 공용복도로")
		var path := sim.pathfinder.find_path(Vector3i(36, 45, 1), Vector3i(front.x, front.y - 1, lv))
		assert_true(not path.is_empty(), "%s 도로 → %d층 현관 앞 길" % [id, lv])
