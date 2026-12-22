extends TestSuite
## 차끼리 급수 연결·소화전 수관 수 (2026-12-22 사용자: "펌프차와 탱크차에서 급수 연결을 하면 차량 이동을 따로 고르지 않으면 운전원이 호스를
## 전개해 차량 간 급수 연결, 후착 펌프차도 앞의 펌프차나 탱크차에 급수 연결, 소화전 하나에 연결할 수 있는 수관은 2개").
## 우클릭: 물은 늘 고른 차 → 누른 차 (2026-12-22 사용자 결정). 차는 그 자리에 두고 운전원이 수관을 깐다.


func _sim() -> SimWorld:
	return SimWorld.from_scenario(DEV_SCENARIO_PATH, false)


## 시나리오 차 가운데 펌프차 둘·물탱크차 하나 (없으면 펌프차를 하나 더 만든다)
func _cars(sim: SimWorld) -> Array[Vehicle]:
	var pumps: Array[Vehicle] = []
	var tanker: Vehicle = null
	for v in sim.units.vehicles:
		if v.is_pump() and v.relay_lpm > 0.0:
			pumps.append(v)
		elif v.transfer_lpm > 0.0 and tanker == null:
			tanker = v
	return [pumps[0], pumps[1] if pumps.size() > 1 else null, tanker]


func test_right_click_pairs() -> void:
	var sim := _sim()
	var c := _cars(sim)
	var pump: Vehicle = c[0]
	var tanker: Vehicle = c[2]
	assert_true(pump != null and tanker != null, "펌프차·물탱크차")
	if pump == null or tanker == null:
		return
	assert_eq(SelectionController._supply_pair(tanker, pump), "supply", "물탱크차 고르고 펌프차 = 물탱크차 → 펌프차")
	assert_eq(SelectionController._supply_pair(pump, tanker), "relay", "펌프차 고르고 물탱크차 = 펌프차 → 물탱크차 (고른 차 → 누른 차)")
	var other := Vehicle.new()
	other.nozzle_lpm = pump.nozzle_lpm
	other.relay_lpm = pump.relay_lpm
	other.tank_capacity = pump.tank_capacity
	assert_eq(SelectionController._supply_pair(pump, other), "relay", "펌프차 고르고 다른 펌프차 = 중계 송수 (이동 아님)")


func test_pump_relays_to_tanker_without_moving() -> void:
	var sim := _sim()
	var c := _cars(sim)
	var pump: Vehicle = c[0]
	var tanker: Vehicle = c[2]
	if pump == null or tanker == null:
		assert_true(false, "차")
		return
	tanker.away = false
	pump.away = false
	var before := pump.pos
	assert_true(sim.water.connect_relay(pump.id, tanker.id, 0) or pump.pos.distance_to(tanker.pos) > pump.hose_max_cells, "펌프차 → 물탱크차 급수 연결 시작")
	assert_true(not pump.work.is_empty() and str(pump.work.kind) == "supply", "운전원이 수관을 까는 작업")
	assert_true(pump.pos.distance_to(before) < 0.001 and not pump.is_moving(), "차는 그 자리에")
	for i in 3000:
		sim.step_ticks(1)
		if pump.work.is_empty():
			break
	assert_eq(pump.supply_to, tanker.id, "다 깔면 물탱크차로 물을 보낸다")


func test_hydrant_two_lines_max() -> void:
	var sim := _sim()
	var w := sim.water
	assert_eq(int(sim.fire.config.value("hydrant_max_lines")), 2, "수치는 data/fire/fire_params.json")
	var cars: Array[Vehicle] = []
	for v in sim.units.vehicles:
		if v.is_pump() or v.transfer_lpm > 0.0:
			cars.append(v)
	while cars.size() < 3:
		var extra := Vehicle.new()
		extra.id = sim.units.vehicles.size()
		extra.nozzle_lpm = cars[0].nozzle_lpm
		extra.pos = cars[0].pos
		extra.squad_id = cars[0].squad_id
		sim.units.vehicles.append(extra)
		cars.append(extra)
	cars[0].hydrant = 0
	cars[1].hydrant = 0
	assert_true(w.hydrant_full(0), "두 대가 붙으면 찼다")
	assert_true(not w.hydrant_full(0, cars[0].id), "자기 자신은 빼고 센다")
	assert_true(not w.connect_hydrant(cars[2].id, 0, 0), "세 번째 차는 붙지 못한다")
	assert_true(cars[2].work.is_empty() and cars[2].hydrant != 0, "작업도 시작하지 않는다")
	assert_true(not sim.events.of_type("hydrant_full").is_empty(), "운전원이 '소화전 점령 못 함'을 알린다")
	# 붙이는 중인 차도 센다
	cars[1].hydrant = -1
	w._start_work(cars[1], "hydrant", 0, 5.0, 0)
	assert_true(w.hydrant_full(0), "붙이는 중인 차도 한 자리")
