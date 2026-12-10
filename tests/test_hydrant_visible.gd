extends TestSuite
## 소화전이 소방차에 가려지지 않는다 (2026-12-10 사용자: 소화전을 소방차에 가려지지 않는 자리로 — 건물 쪽 보도, 차가 없는 끝).
## 화면은 도로 바깥(x + y가 큰 쪽)에서 건물을 내려다본다. 그래서 차로에 선 차(높이 3m)는 그보다 안쪽 보도의 물체를 덮는다.
## 기본 선착 배치로 차를 세웠을 때, 소화전보다 앞(카메라 쪽)에 선 차의 화면 영역이 소화전 그림·이름 글자와 겹치면 안 된다.
## 길 건너 보도는 쓰지 않는다 — 도로를 가로지르는 급수는 위험하고 실무에서 좀처럼 쓰지 않는다 (사용자).

const SCENARIOS := ["res://data/scenarios/tutorial_basics.json", "res://data/scenarios/sop212_1_commercial_kitchen.json",
	"res://data/scenarios/sop213_1_apartment_3f.json", "res://data/scenarios/sop213_3_15f_day_low.json",
	"res://data/scenarios/sop214_1_day_living.json", "res://data/scenarios/sop214_4_alley.json",
	"res://data/scenarios/sop222_1_highrise_25f.json"]

## 소화전 그림(약 0.5m 폭·0.9m 높이)과 위의 "소화전" 글자(60px)를 덮는 화면 영역 (px, 바닥 가운데 기준)
const HYD_HALF_W := 30.0
const HYD_TOP_M := 1.4


func _vehicle_screen(pj: IsoProjection, v: Vehicle) -> Rect2:
	var fp := v.footprint(v.pos)
	var r := Rect2(pj.to_screen(fp[0], 0.0), Vector2.ZERO)
	for p in fp:
		r = r.expand(pj.to_screen(p, 0.0))
		r = r.expand(pj.to_screen(p, v.height_m))
	return r


func _hydrant_screen(pj: IsoProjection, h: Vector2) -> Rect2:
	var base := pj.to_screen(h, 0.0)
	var top := pj.to_screen(h, HYD_TOP_M)
	return Rect2(Vector2(base.x - HYD_HALF_W, top.y), Vector2(HYD_HALF_W * 2.0, base.y - top.y))


## 기본 배치의 차가 소화전 앞에 서서 덮지 않는다
func test_default_layout_does_not_hide_hydrant() -> void:
	var pj := IsoProjection.new()
	for path in SCENARIOS:
		var sim := SimWorld.from_scenario(path)
		var approach: Dictionary = sim.scenario.approach
		var di := int(approach.get("default", 0))
		assert_true(Placement.apply(sim, di, 0), path.get_file() + " 기본 배치 적용")
		for hc in sim.building.hydrants:
			var h := Vector2(hc) + Vector2(0.5, 0.5)
			var hr := _hydrant_screen(pj, h)
			for v in sim.units.vehicles_of_squad(Placement.squad_id(sim)):
				var front := v.pos.x + v.pos.y > h.x + h.y
				var hides := front and _vehicle_screen(pj, v).intersects(hr)
				assert_true(not hides, "%s: %s 이(가) 소화전 %s 을(를) 가리지 않는다" % [path.get_file(), v.type, str(hc)])


## 소화전은 건물 쪽 보도에 있다 (길 건너 보도로 옮기지 않는다)
func test_hydrant_on_building_side() -> void:
	for path in SCENARIOS:
		var sim := SimWorld.from_scenario(path)
		# 기본 배치가 서는 차로 (골목 안 배치처럼 건물 옆에 서는 선택지는 빼고)
		var opt: Dictionary = sim.scenario.approach.options[int(sim.scenario.approach.get("default", 0))]
		var lanes: Array[float] = []
		for spec: Dictionary in opt.get("vehicles", []):
			lanes.append(float(spec.spawn[1]))
		var near_lane: float = lanes.min()
		for hc in sim.building.hydrants:
			assert_true(float(hc.y) < near_lane, "%s: 소화전 %s 은 차로보다 건물 쪽" % [path.get_file(), str(hc)])
