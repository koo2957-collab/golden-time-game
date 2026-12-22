extends TestSuite
## 연기 속 물줄기 (2026-12-22 사용자: 농연 속 물줄기가 너무 밝아 빛줄기처럼 보인다): 그 방 연기 진하기만큼 연기 색으로 탁해지고 옅어지며,
## 가시거리 너머는 연기 속으로 사라진다. 맑은 곳은 그대로. 수치는 data/ui/water_stream.json murk

const WATER := Color(0.88, 0.95, 1.0, 0.9)
const SMOKE := Color(0.16, 0.16, 0.17)


func test_clear_air_unchanged() -> void:
	var c := WaterStream.murk_color(WATER, 0.0, SMOKE)
	assert_true(c.is_equal_approx(WATER), "연기가 없으면 색·진하기 그대로")
	assert_eq(WaterStream.murk_fade(10.0, INF, 0.0), 1.0, "연기가 없으면 멀어도 옅어지지 않는다")


## 같은 날 고침 (사용자: 너무 흐려 방수하는지 모른다 — 게임이니 잘 보이게): 짙은 연기 속에서는 흰빛 대신 물 파랑으로, 조금만 옅게
func test_dense_smoke_dims_stream() -> void:
	var c := WaterStream.murk_color(WATER, 0.8, SMOKE)
	assert_true(c.a < WATER.a and c.a > WATER.a * 0.85, "짙은 연기 속에서도 잘 보인다 (%.2f)" % c.a)
	assert_true(c.b > c.r + 0.15, "흰빛이 아니라 물 파랑 (r %.2f b %.2f)" % [c.r, c.b])
	assert_true(c.v < WATER.v, "연기 속에서는 조금 어둡다")


func test_far_part_fades_into_smoke() -> void:
	assert_eq(WaterStream.murk_fade(2.5, 0.2, 0.8), 1.0, "관창 앞 3m 는 또렷하다")
	var far := WaterStream.murk_fade(8.0, 0.2, 0.8)
	assert_true(far < 0.8 and far > 0.5, "먼 쪽은 조금 흐려지지만 보인다 (%.2f)" % far)
	assert_true(WaterStream.murk_fade(8.0, 9.0, 0.8) == 1.0, "가시거리가 길면 끝까지 보인다")


func test_params_have_source() -> void:
	var m: Dictionary = WaterStream.cfg().get("murk", {})
	assert_true(m.has("source") and m.has("note") and m.get("value") is Dictionary, "murk 값에 근거·설명")
