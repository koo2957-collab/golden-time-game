extends TestSuite
## 문 재질별 파괴 시간 (2026-12-08): 잠긴 실내 목재문은 현관 철문보다 빨리, 방화문은 더 오래 (SOP 213-2.3)

const SCENARIO := "res://data/scenarios/dev_squad_house_fire.json"
const FRONT_DOOR := Vector3i(13, 20, 1)


func _required(sim: SimWorld, o: Opening) -> float:
	o.locked = true
	o.is_open = false
	sim.doors.sync_blocking()
	var crew := sim.units.get_crew(0)
	var cell := Vector3i(o.cells[0].x, o.cells[0].y, o.level)
	sim.doors.request(crew.id, cell, true, sim.clock.tick)
	var t := sim.doors.task_of_crew(crew.id)
	var req := t.required if t != null else -1.0
	sim.doors.cancel(crew.id)
	return req


func test_wood_door_faster_than_steel() -> void:
	var sim := SimWorld.from_scenario(SCENARIO, false)
	var front := sim.fire.opening_at(FRONT_DOOR)
	var inner: Opening = null
	for o in sim.fire.openings:
		if o.kind == Opening.Kind.DOOR and o.room_a != Opening.OUTSIDE and o.room_b != Opening.OUTSIDE \
				and sim.building.door_kind(o.cells, false) == "wood":
			inner = o
			break
	assert_true(front != null and inner != null, "현관문과 실내 목재문이 있다")
	assert_eq(sim.building.door_kind(front.cells, true), "steel", "현관은 철문")
	# 실내 문까지 갈 수 있게 현관을 먼저 열어 둔다 (닫힌 현관은 길을 막아 '갈 수 없음'으로 빠진다)
	front.locked = false
	front.is_open = true
	sim.doors.sync_blocking()
	var wood := _required(sim, inner)
	var steel := _required(sim, front)
	assert_true(steel > 0.0 and wood > 0.0, "둘 다 파괴 작업 (철문 %.0f초, 목재문 %.0f초)" % [steel, wood])
	assert_true(wood < steel, "목재문이 더 빨리 열린다 (%.0f < %.0f초)" % [wood, steel])


## 창고 하역장 셔터 (2026-12-08): 잠겼으면 동력절단기로 잘라 들어가 사무실 철문보다 오래
func test_warehouse_shutter_slower_than_steel() -> void:
	var sim := SimWorld.from_scenario("res://data/scenarios/stage3_3_warehouse.json", false)
	var shutter: Opening = null
	var steel: Opening = null
	for o in sim.fire.openings:
		if o.kind != Opening.Kind.DOOR or not (o.room_a == Opening.OUTSIDE or o.room_b == Opening.OUTSIDE):
			continue
		var k := sim.building.door_kind(o.cells, true)
		if k == "shutter" and shutter == null:
			shutter = o
		elif k == "steel" and steel == null:
			steel = o
	assert_true(shutter != null and steel != null, "하역장 셔터와 사무실 철문")
	if shutter == null or steel == null:
		return
	var a := _required(sim, shutter)
	var b := _required(sim, steel)
	assert_true(a > 0.0 and b > 0.0, "둘 다 파괴 작업 (셔터 %.0f초, 철문 %.0f초)" % [a, b])
	assert_true(a > b, "셔터가 더 오래 (%.0f > %.0f초)" % [a, b])
