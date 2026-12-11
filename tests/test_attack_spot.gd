extends TestSuite
## 화재진압 방수 자리 (2026-12-10 사용자 결정): 내부 공격은 건물 안 칸에서만 쏘고, 그 자리로 가는 길도 건물 밖으로 나가지 않는다.
## 전에는 안이 뜨거우면 들어온 뒷문으로 다시 나가 앞 거실 창 밖에서 방수했다. 창 밖 방수는 '외부 방수' 명령으로만


func _sim() -> SimWorld:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH, false)
	sim.command.resources.clear_schedule()
	sim.command.entry_order_required = false
	sim.step_ticks(1)
	return sim


## 1층의 바깥으로 난 창 하나와 그 창 안쪽 방 칸 {window, inside}
func _window_room(sim: SimWorld) -> Dictionary:
	var b := sim.building
	var lv := b.levels()[0]
	for o in sim.fire.openings:
		if o.level != lv or o.kind != Opening.Kind.WINDOW or o.room_b != Opening.OUTSIDE:
			continue
		var w: Vector2i = o.cells[0]
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q := w + d * 2
			if b.cell(lv, q.x, q.y) == BuildingData.Cell.FLOOR and b.cell(lv, w.x - d.x, w.y - d.y) in BuildingData.OUTDOOR:
				return {"window": o, "inside": q, "level": lv}
	return {}


func test_hot_room_does_not_pick_window_outside() -> void:
	var sim := _sim()
	var r := _window_room(sim)
	assert_true(not r.is_empty(), "바깥으로 난 창이 있는 방")
	if r.is_empty():
		return
	var o: Opening = r.window
	o.is_open = true
	sim.doors.sync_blocking()
	var lv: int = r.level
	var b := sim.building
	# 건물 안 칸은 모두 뜨거워 못 선다 (바깥만 견딜 만하다)
	sim.water.safe_cell = func(level: int, cell: Vector2i) -> bool: return b.cell(level, cell.x, cell.y) in BuildingData.OUTDOOR
	# 조는 건물 안 (그 방 칸)
	var c := sim.units.crews[0]
	var inside: Vector2i = r.inside
	for ff in c.members():
		ff.level = lv
		ff.pos = Vector2(inside) + Vector2(0.5, 0.5)
		ff.prev_pos = ff.pos
		ff.aboard = false
		ff.path.clear()
	var target := Vector2(inside) + Vector2(0.5, 0.5)
	var spot := sim.water._approach_cell(c, target, lv, HoseLine.Pattern.FOG)
	var outside := spot != Pathfinder.NO_CELL and b.cell(lv, spot.x, spot.y) in BuildingData.OUTDOOR
	assert_true(not outside, "창 밖(바깥 땅)을 방수 자리로 고르지 않는다 (%s)" % spot)
	# 안쪽이 견딜 만하면 건물 안 자리를 고른다
	sim.water.safe_cell = func(_level: int, _cell: Vector2i) -> bool: return true
	var spot2 := sim.water._approach_cell(c, target + Vector2(0.0, 0.0), lv, HoseLine.Pattern.FOG)
	assert_true(spot2 == Pathfinder.NO_CELL or not b.cell(lv, spot2.x, spot2.y) in BuildingData.OUTDOOR, "안쪽 자리 (%s)" % spot2)
