extends TestSuite
## 연기 그림 (2026-11-30 사용자: 연기가 벽면에만 뭉게뭉게 — 천장 가운데에도, 외관 위 연기 기둥이 둥근 원판으로 겹쳐 보였다)


func test_ceiling_billow_params() -> void:
	var p := ViewParams.load_default()
	assert_eq(p.smoke_style, "billow", "뭉게구름 연기 방식")
	assert_true(p.smoke_billow_top_m >= 0.5 and p.smoke_billow_top_m <= 3.0, "천장 가운데 덩어리 간격")
	assert_true(p.smoke_billow_top_alpha > 0.0 and p.smoke_billow_top_alpha < 1.0, "천장 가운데 덩어리는 가장자리보다 옅게 (더 가리지 않게)")
	assert_true(p.smoke_max_puffs > 0, "방 하나 덩어리 수 상한 그대로")


func test_plume_params() -> void:
	var f := FileAccess.open("res://data/ui/city.json", FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	for k in ["plume_alpha", "plume_near_zoom", "plume_near_alpha"]:
		assert_true(d.has(k) and d[k].has("source"), "도시 연기 기둥 %s (source 포함)" % k)
	assert_true(float(d.plume_near_alpha.value) < 1.0, "가까이 보면 연기 기둥을 옅게 (외관·옥상을 가리지 않게)")
