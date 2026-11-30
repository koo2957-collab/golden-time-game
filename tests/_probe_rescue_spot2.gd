extends SceneTree
## 구조공작차 자리 디버그 (점검용, 2026-12-01): 15층 아파트 도로에서 구조공작차가 설 수 있는 x

func _initialize() -> void:
	var sim := SimWorld.from_scenario("res://data/scenarios/sop213_3_15f_day_low.json")
	var t: Vehicle = sim.units.vehicles_of_squad(sim.units.squad_by_key("rescue1").id)[0]
	print("배치 기본 ", sim.scenario.get("approach", {}).get("default", 0))
	for y in [30.5, 33.5, 36.5]:
		var ok := []
		for x in range(0, 72):
			if sim.pathfinder.vehicle_fits(t.footprint(Vector2(x + 0.5, y))):
				ok.append(x)
		print("y=", y, " 설 수 있는 x: ", ok)
	quit()
