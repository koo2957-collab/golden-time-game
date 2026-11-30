extends TestSuite
## 외장재 그림 (2026-11-30 사용자 결정): 건물 structure 글자로 재질을 정하고(facade_style.material 이 먼저), 재질마다 색·무늬.
## 벽돌은 붉은 벽돌(사용자)


func test_material_from_structure() -> void:
	var want := {
		"house_2f": "brick", "market_2f": "brick", "apartment_5f": "concrete", "commercial_3f": "concrete",
		"piloti_4f": "dryvit", "warehouse_panel": "panel", "supertall_52f": "curtain",
	}
	for id: String in want:
		var b := BuildingData.from_file("res://data/buildings/%s.json" % id)
		assert_eq(FacadeSkin.material_of(b), want[id], "%s (%s) 외장재" % [id, b.structure])


func test_override_and_colors() -> void:
	var b := BuildingData.from_file("res://data/buildings/house_2f.json")
	b.facade_style["material"] = "panel"
	assert_eq(FacadeSkin.material_of(b), "panel", "건물 JSON facade_style.material 이 먼저")
	b.facade_style.erase("material")
	var f := FacadeSkin.for_building(b)
	var wall: Color = f.wall
	assert_true(wall.r > wall.g + 0.15 and wall.r > wall.b + 0.15, "벽돌은 붉은 벽돌 색 (%s)" % wall.to_html(false))
	assert_eq(f.pattern, "brick", "벽돌 무늬")
	var roof: Color = f.roof
	assert_true(roof.g > roof.r and roof.g > roof.b, "옥상은 녹색 방수 바닥")


func test_every_material_complete() -> void:
	var mats: Dictionary = FacadeSkin.data().materials
	for k: String in ["brick", "concrete", "dryvit", "panel", "curtain"]:
		assert_true(mats.has(k), "재질 %s" % k)
		for field in ["label", "wall", "band", "roof", "pattern", "line"]:
			assert_true(mats[k].has(field), "%s.%s" % [k, field])
	# 모든 건물이 알려진 재질로 정해진다
	for path in DirAccess.get_files_at("res://data/buildings"):
		if not path.ends_with(".json"):
			continue
		var b := BuildingData.from_file("res://data/buildings/" + path)
		assert_true(mats.has(FacadeSkin.material_of(b)), "%s 재질이 표에 있다" % path)
