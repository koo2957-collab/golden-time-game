extends TestSuite
## 차량 들어오는 방향·간격·차로 (2026-12-09 사용자 결정):
## 동쪽에서 서쪽을 보고 들어온다(화면 아래 → 위, 차 뒤가 오른쪽), 물탱크차는 펌프차 뒤 같은 차로(두 차로를 다 막지 않음),
## 차 사이 2m(4칸, 게임 설정값), 대기1단계는 도로가 아닌 동쪽 길 건너 공터 두 줄. 지도는 동쪽으로 100칸(50m).

const SCENARIOS := ["res://data/scenarios/tutorial_basics.json", "res://data/scenarios/sop212_1_commercial_kitchen.json",
	"res://data/scenarios/sop213_1_apartment_3f.json", "res://data/scenarios/sop213_2_apartment_night.json",
	"res://data/scenarios/sop213_3_15f_day_low.json", "res://data/scenarios/sop213_4_15f_night_mid.json",
	"res://data/scenarios/sop213_5_15f_winter_high.json", "res://data/scenarios/sop214_1_day_living.json",
	"res://data/scenarios/sop214_2_night_upstairs.json", "res://data/scenarios/sop214_3_kitchen_lpg.json",
	"res://data/scenarios/sop214_4_alley.json", "res://data/scenarios/sop222_1_highrise_25f.json"]

## 도로 차로 중심 (y칸) — 대기1단계는 여기 서면 안 된다
const ROAD_LANES := [42, 48]


func _rect(v: Vehicle) -> Rect2:
	var fp := v.footprint(v.pos)
	var r := Rect2(fp[0], Vector2.ZERO)
	for p in fp:
		r = r.expand(p)
	return r


func test_every_option_fits_and_faces_west() -> void:
	for path in SCENARIOS:
		var opts: Array = SimWorld.from_scenario(path).scenario.approach.options
		for i in opts.size():
			var sim := SimWorld.from_scenario(path)
			var name := "%s '%s'" % [path.get_file(), opts[i].name]
			assert_true(Placement.apply(sim, i, 0), name + " 적용")
			assert_eq(int(sim.command.placement.moved), opts[i].vehicles.size(), name + " 모든 차량이 섬")
			var vs := sim.units.vehicles_of_squad(Placement.squad_id(sim))
			var pump := vs[0]
			if pump.heading.y == 0.0:
				assert_eq(pump.heading, Vector2.LEFT, name + " 펌프차는 서쪽을 봄 (뒤가 오른쪽)")
			if vs.size() > 1 and pump.heading == Vector2.LEFT:
				var tank := vs[1]
				assert_eq(tank.heading, Vector2.LEFT, name + " 물탱크차도 서쪽")
				assert_eq(tank.pos.y, pump.pos.y, name + " 물탱크차는 펌프차와 같은 차로")
				assert_true(tank.pos.x > pump.pos.x, name + " 물탱크차는 펌프차 뒤(동쪽)")
				var gap := _rect(tank).position.x - _rect(pump).end.x
				assert_true(gap >= 4.0 - 0.01, name + " 차 사이 2m 이상 (%.1f칸)" % gap)


func test_roster_first_due_in_one_lane() -> void:
	var sim := SimWorld.from_scenario(SCENARIOS[0])
	var vs := sim.units.vehicles_of_squad(0)
	assert_eq(vs[0].heading, Vector2.LEFT, "처음 자리도 서쪽을 봄")
	assert_eq(vs[1].pos.y, vs[0].pos.y, "물탱크차는 펌프차와 같은 차로")
	assert_true(_rect(vs[1]).position.x - _rect(vs[0]).end.x >= 4.0 - 0.01, "차 사이 2m 이상")


func test_staging_lot_holds_four_off_road() -> void:
	for path in SCENARIOS:
		var sim := SimWorld.from_scenario(path)
		# 둘레를 넓힌 지도(2026-12-11)는 서쪽으로 늘린 만큼(roster_shift.x) 더 넓다
		var sh := sim.building.roster_shift
		assert_eq(sim.building.width - sh.x, 100, path.get_file() + " 지도 폭 100칸 (+서쪽 넓힘)")
		var res := sim.command.resources
		var four: Array = []
		for i in 4:
			four.append({"type": "펌프차"})
		var plan: Array[Vector2] = res._plan_stops(four)
		assert_eq(plan.size(), 4, path.get_file() + " 대기1단계 공터에 펌프차 4대")
		for p in plan:
			assert_true(not int(p.y) - sh.y in ROAD_LANES, path.get_file() + " 대기 차량은 도로 차로 밖 (y %.1f)" % p.y)
		# 같은 줄 앞뒤 차 사이 2m
		for a in plan:
			for b in plan:
				if a != b and a.y == b.y and b.x > a.x:
					var length := float(sim.units.vehicle_stats["펌프차"].length_m) / sim.units.cell_size_m
					assert_true(b.x - a.x - length >= 4.0 - 0.01, path.get_file() + " 대기 차 사이 2m")
