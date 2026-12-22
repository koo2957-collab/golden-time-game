extends SceneTree
## 들어오는 차가 어느 차로로 오는지 (점검용, 2026-12-22 사용자: 튜토리얼에서 구조차가 차선 없이 아무 방향에서 온다)
##   godot --headless --path . -s res://tests/_probe_lanes.gd -- [시나리오] [지원 단계]
## 차마다: 처음 지도에 나타난 자리·방향, 달리는 동안 진행 방향 오른쪽 차로에 있었던 비율, 설 자리


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var sim := SimWorld.from_scenario(args[0] if not args.is_empty() else "res://data/scenarios/tutorial_basics.json", false)
	sim.command.resources.arrival_drive = true
	sim.command.resources.prepare_arrival()
	sim.command.resources.begin_arrival(0, 3.0)
	if args.size() > 1:
		sim.command.resources.request_support(args[1], 0)
	var seen := {}
	var right := {}
	var total := {}
	var b := sim.building
	var lv: int = b.levels()[0]
	for t in 6000:
		sim.step_ticks(1)
		sim.cards.queue.clear()
		for v in sim.units.vehicles:
			if v.away or not v.is_moving():
				continue
			var name := v.display_name(sim.units.squads[v.squad_id].name)
			if not seen.has(name):
				seen[name] = [v.pos, v.heading, t]
			# 진행 방향 오른쪽 / 왼쪽으로 차도가 몇 칸 남았는가 → 오른쪽 차로면 오른쪽이 더 좁다
			var r := Vector2(-v.heading.y, v.heading.x)
			var to_r := 0.0
			while b.cell(lv, floori(v.pos.x + r.x * to_r), floori(v.pos.y + r.y * to_r)) == BuildingData.Cell.ROAD and to_r < 30.0:
				to_r += 0.5
			var to_l := 0.0
			while b.cell(lv, floori(v.pos.x - r.x * to_l), floori(v.pos.y - r.y * to_l)) == BuildingData.Cell.ROAD and to_l < 30.0:
				to_l += 0.5
			total[name] = int(total.get(name, 0)) + 1
			if to_r <= to_l:
				right[name] = int(right.get(name, 0)) + 1
	for name: String in seen:
		var s: Array = seen[name]
		var v: Vehicle = null
		for o in sim.units.vehicles:
			if o.display_name(sim.units.squads[o.squad_id].name) == name:
				v = o
		print("%s: 처음 %s 방향 %s (%.0f초) · 오른쪽 차로 %d/%d · 선 자리 %s 방향 %s" % [name, s[0], s[1], int(s[2]) / 10.0, int(right.get(name, 0)), int(total.get(name, 0)), v.pos, v.heading])
	quit()
