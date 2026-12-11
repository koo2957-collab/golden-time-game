extends TestSuite
## 차량 위 물탱크 칩 (2026-12-11 사용자 결정): 리터 글자, 남은 비율의 색, 쓰는 중(▼)·채우는 중(▲) 방향


func test_text_color_and_trend() -> void:
	assert_eq([TankGauge.liters_text(2800.0), TankGauge.liters_text(940.4), TankGauge.liters_text(-3.0)], ["2,800L", "940L", "0L"], "리터 글자 (천 단위 쉼표)")
	var st := TankGauge.style()
	assert_eq(TankGauge.color_of(0.8), Color(str(st.color_ok)), "절반 넘게 파랑")
	assert_eq(TankGauge.color_of(0.3), Color(str(st.color_mid)), "20~50% 주황")
	assert_eq(TankGauge.color_of(0.1), Color(str(st.color_low)), "20% 아래 빨강")
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH, false)
	var v: Vehicle = sim.units.vehicles[0]
	v.tank_l = 2000.0
	assert_eq(TankGauge.trend(v, 100), 0, "첫 표본은 방향 없음")
	v.tank_l = 1950.0
	assert_eq(TankGauge.trend(v, 105), 0, "1초가 지나기 전에는 그대로")
	v.tank_l = 1900.0
	assert_eq(TankGauge.trend(v, 110), -1, "줄면 ▼")
	v.tank_l = 1990.0
	assert_eq(TankGauge.trend(v, 120), 1, "늘면 ▲")
	assert_eq(TankGauge.trend(v, 130), 0, "그대로면 표시 없음")
