extends TestSuite
## 연기 속 물줄기 (2026-12-22 사용자: 농연 속 물줄기가 너무 밝아 빛줄기처럼 보인다): 그 방 연기 진하기만큼 연기 색으로 탁해지고 옅어지며,
## 가시거리 너머는 연기 속으로 사라진다. 맑은 곳은 그대로. 수치는 data/ui/water_stream.json murk

const WATER := Color(0.88, 0.95, 1.0, 0.9)
const SMOKE := Color(0.16, 0.16, 0.17)


func test_clear_air_unchanged() -> void:
	var c := WaterStream.murk_color(WATER, 0.0, SMOKE)
	assert_true(c.is_equal_approx(WATER), "연기가 없으면 색·진하기 그대로")
	assert_eq(WaterStream.murk_fade(10.0, INF, 0.0), 1.0, "연기가 없으면 멀어도 옅어지지 않는다")


func test_dense_smoke_dims_stream() -> void:
	var c := WaterStream.murk_color(WATER, 0.8, SMOKE)
	assert_true(c.a < WATER.a * 0.75, "짙은 연기 속에서는 옅게 (%.2f)" % c.a)
	assert_true(c.v < WATER.v - 0.2, "연기 색 쪽으로 어두워진다 (%.2f → %.2f)" % [WATER.v, c.v])
	var light := WaterStream.murk_color(WATER, 0.3, SMOKE)
	assert_true(light.a > c.a and light.v > c.v, "옅은 연기는 덜 묻힌다")


func test_far_part_fades_into_smoke() -> void:
	var near := WaterStream.murk_fade(0.5, 0.2, 0.8)
	var far := WaterStream.murk_fade(6.0, 0.2, 0.8)
	assert_eq(near, 1.0, "관창 가까이(가시거리 최소값 안)는 또렷하다")
	assert_true(far < 0.5, "가시거리 너머는 연기 속으로 (%.2f)" % far)
	assert_true(WaterStream.murk_fade(6.0, 8.0, 0.8) == 1.0, "가시거리가 길면 끝까지 보인다")


func test_params_have_source() -> void:
	var m: Dictionary = WaterStream.cfg().get("murk", {})
	assert_true(m.has("source") and m.has("note") and m.get("value") is Dictionary, "murk 값에 근거·설명")
