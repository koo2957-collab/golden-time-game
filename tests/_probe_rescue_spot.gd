extends SceneTree
## 구조공작차 자리 찾기 (점검용, 2026-11-30): squad_roster 를 쓰는 시나리오마다 구조공작차가 설 수 있는 x (y = 30·36 차로)

func _initialize() -> void:
	var names := []
	for f in DirAccess.get_files_at("res://data/scenarios"):
		if f.ends_with(".json"):
			var d: Variant = JsonData.load_file("res://data/scenarios/" + f)
			if d is Dictionary and str(d.get("roster", "")).ends_with("squad_roster.json"):
				names.append(f)
	var common := {}
	for f in names:
		var sim := SimWorld.from_scenario("res://data/scenarios/" + f, false)
		var stats: Dictionary = sim.units.vehicle_stats.get("구조공작차", {})
		var probe := Vehicle.new()
		probe.length_cells = float(stats.length_m) / sim.units.cell_size_m
		probe.width_cells = float(stats.width_m) / sim.units.cell_size_m
		var ok_list := []
		for y in [30, 36]:
			probe.heading = Vector2(1, 0)
			for x in range(20, sim.building.width - 2):
				var at := Vector2(x + 0.5, y + 0.5)
				probe.pos = at
				if not sim.pathfinder.vehicle_fits(probe.footprint(at)):
					continue
				var clash := false
				for v in sim.units.vehicles:
					if Geometry2D.intersect_polygons(PackedVector2Array(v.footprint()), PackedVector2Array(probe.footprint(at))).size() > 0:
						clash = true
				# 선착 배치 선택지 자리와도 겹치지 않게
				for opt: Dictionary in sim.scenario.get("approach", {}).get("options", []):
					for vs: Dictionary in opt.get("vehicles", []):
						var p: Array = vs.get("spawn", [0, 0])
						if absf(float(p[0]) + 0.5 - at.x) < probe.length_cells + 10 and absi(int(p[1]) - y) < 3:
							clash = true
				if not clash:
					ok_list.append(Vector2i(x, y))
		var keyset := {}
		for c in ok_list:
			keyset[c] = true
		if common.is_empty() and f == names[0]:
			common = keyset
		else:
			for k in common.keys():
				if not keyset.has(k):
					common.erase(k)
		print("%s 폭 %d · 가능 %d곳" % [f, sim.building.width, ok_list.size()])
	var keys := common.keys()
	keys.sort()
	print("모든 시나리오 공통: ", keys.slice(0, 30))
	quit()
