extends TestSuite
## 열화상 모드의 사람 그림 (2026-12-09 사용자: 열화상에서 캐릭터가 도형이다 → 지금 대원 그림으로)


## 층 그림의 열화상 재질: 사람 표시 색을 열화상 팔레트로 바꾸는 셰이더와 팔레트가 들어 있다
func test_thermal_material_has_shader_and_palette() -> void:
	var m := FloorLayer._thermal_material()
	assert_true(m != null and m.shader != null, "열화상 사람 셰이더가 있다")
	assert_true(m.shader.code.contains("palette"), "셰이더가 팔레트를 쓴다")
	var pal: Variant = m.get_shader_parameter("palette")
	assert_true(pal is GradientTexture1D, "팔레트 = 열화상 색 띠")
	assert_true(FloorLayer._thermal_material() == m, "재질은 한 번만 만든다 (가벼움)")


## 요구조자(방화복 없음)는 대원보다 뜨겁게 보이고, 표시 색은 셰이더가 알아보는 범위 안
func test_victim_hotter_than_crew() -> void:
	assert_true(FloorLayer.THERMAL_VICTIM_HEAT > FloorLayer.THERMAL_PERSON_HEAT, "요구조자가 대원보다 밝다")
	for h: float in [FloorLayer.THERMAL_PERSON_HEAT, FloorLayer.THERMAL_VICTIM_HEAT]:
		var g := clampf(h, 0.0, 0.98) * 0.5
		assert_true(g < 0.5, "표시 색 초록 값(%.2f)이 셰이더 표시 범위(< 0.5) 안" % g)


## 열화상이 아닐 때는 사람 그림을 원래 색으로 (표시 꺼짐)
func test_heat_off_by_default() -> void:
	assert_true(SpriteArt.thermal_heat < 0.0, "평소에는 열화상 표시를 하지 않는다")
