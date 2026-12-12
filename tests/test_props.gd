extends TestSuite
## 바깥 소품 그림 (2026-12-12 사용자: Kenney 로 나무·가로등부터) — PropArt 가 구운 그림을 한 장으로 모으고,
## 도시 배경(CityMassView)은 가로수·가로등을 건물과 같은 순서로, 현장 지도(SurroundDraw)는 잔디의 나무·길 건너 가로등을 그림으로.


func test_atlas_has_trees_and_lamp() -> void:
	PropArt.reset()
	assert_true(PropArt.ready(), "소품 그림을 모았다")
	for name: String in ["tree_large", "tree_small", "street_lamp"]:
		assert_true(PropArt.has(name), "%s 그림" % name)
	var data: Dictionary = JsonData.load_file(PropArt.PATH)
	for key: String in data:
		var entry: Variant = data[key]
		if entry is Dictionary and (entry as Dictionary).has("value"):
			assert_true((entry as Dictionary).has("source"), "%s에 source" % key)
	# 흰 칸: 색만 칠하는 삼각형이 쓰는 자리는 흰색
	var img := PropArt.texture().get_image()
	var uv := PropArt.white_uv()
	var px := img.get_pixel(int(uv.x * img.get_width()), int(uv.y * img.get_height()))
	assert_true(px.is_equal_approx(Color.WHITE), "흰 칸 (%s)" % px)


func test_add_makes_one_quad_and_turns_lamp() -> void:
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	assert_true(PropArt.add(pts, uvs, cols, idx, "street_lamp", 0, 0, Vector2(100, 100)), "가로등 하나")
	assert_eq([pts.size(), uvs.size(), cols.size(), idx.size()], [4, 4, 4, 6], "사각형 하나")
	# 기준점(발밑)이 그림 아래쪽 안에 있다
	assert_true(pts[0].y < 100.0 and pts[2].y > 100.0, "발밑이 그림 안")
	var a := uvs[0]
	PropArt.add(pts, uvs, cols, idx, "street_lamp", 0, 1, Vector2(100, 100))
	assert_true(uvs[4] != a, "화면을 돌리면 다른 방향 그림")
	assert_true(not PropArt.add(pts, uvs, cols, idx, "없는 소품", 0, 0, Vector2.ZERO), "없는 이름은 그리지 않는다")


## 도시 배경: 가로수·가로등이 현장 가까운 블록 보도에, 현장 지도 안에는 없고, 가로등 팔은 길 쪽
func test_city_street_props() -> void:
	var sim := SimWorld.from_scenario("res://data/scenarios/sop214_1_day_living.json")
	var city := CityMassView.new()
	city.setup(sim.building, IsoProjection.new(), 3, sim)
	var props := city.street_props()
	var trees := 0
	var lamps := 0
	var site := Rect2(city.plan.map_rect)
	for p: Dictionary in props:
		var at: Vector2 = p.at
		assert_true(not site.has_point(at), "현장 지도 밖 %s" % at)
		if p.prop == "street_lamp":
			lamps += 1
			# 팔 방향(dir)으로 조금 가면 블록 밖(길)이다
			var d: Vector2 = [Vector2(0, -1), Vector2(-1, 0), Vector2(0, 1), Vector2(1, 0)][int(p.dir)]
			var on_pad := false
			for pad: Rect2i in city.plan.pads:
				if Rect2(pad).has_point(at + d * 1.0):
					on_pad = true
			assert_true(not on_pad, "가로등 팔은 길 쪽 %s dir %d" % [at, p.dir])
		else:
			trees += 1
	assert_true(trees > 50 and lamps > 15, "가로수 %d · 가로등 %d" % [trees, lamps])
	assert_eq(city.prop_count, props.size(), "모두 그렸다")
	assert_true(city._batches.size() <= 8, "그리기는 묶음 몇 번으로 (%d)" % city._batches.size())


## 현장 지도: 길 건너 보도 가로등 3개, 외부 화면에서만 그림으로 (내부 화면은 빼고), 잔디 나무는 그림으로
func test_site_lamps_and_trees() -> void:
	var sim := SimWorld.from_scenario("res://data/scenarios/sop213_3_15f_day_low.json")
	var lamps := sim.building.surroundings.filter(func(it: Dictionary) -> bool: return it.kind == "lamp")
	assert_eq(lamps.size(), 3, "가로등 3개")
	for it: Dictionary in lamps:
		var c: Vector2i = (it.rect as Rect2i).position
		assert_eq(sim.building.cell(sim.building.levels()[0], c.x, c.y), BuildingData.Cell.SIDEWALK, "가로등은 보도에 %s" % c)
	var proj := IsoProjection.new()
	var ext := SurroundDraw.chunks(sim.building, proj, true)
	var inside := SurroundDraw.chunks(sim.building, proj, false)
	var lamp_quads := 0
	var tree_quads := 0
	for ch: Dictionary in ext:
		var pm: Dictionary = ch.get("props", {})
		var n := 0 if pm.is_empty() else (pm.idx as PackedInt32Array).size() / 6
		if ch.item.kind == "lamp":
			lamp_quads += n
		elif ch.item.kind == "park":
			tree_quads += n
	assert_eq(lamp_quads, 3, "외부 화면 가로등 그림")
	assert_true(tree_quads >= 3, "잔디 나무 그림 (%d)" % tree_quads)
	var inside_lamps := inside.filter(func(ch: Dictionary) -> bool: return ch.item.kind == "lamp")
	assert_eq(inside_lamps.size(), 0, "내부 화면에서는 가로등을 그리지 않는다")


## 현장 둘레 집은 구운 Kenney 건물 그림으로 (2026-12-12 그림 바꾸기 2단계): 지도 12개의 둘레 집마다 그림이 있고,
## 외부 화면에서 다 높이로 그리는 집은 상자 대신 그림 조각, 길 건너 집(front n)은 북쪽을 보는 그림을 쓴다
func test_site_buildings_use_art() -> void:
	var dir := DirAccess.open("res://data/buildings")
	var houses := 0
	for f: String in dir.get_files():
		if not f.ends_with(".json"):
			continue
		var b := BuildingData.from_file("res://data/buildings/" + f)
		for it: Dictionary in b.surroundings:
			if it.kind != "house":
				continue
			houses += 1
			assert_true(SurroundDraw.building_art(it) != null, "%s %s 그림 (%s)" % [f, it.get("name", ""), it.rect])
	assert_true(houses >= 12, "둘레 집 %d채" % houses)
	var house := BuildingData.from_file("res://data/buildings/house_2f.json")
	var front := house.surroundings.filter(func(it: Dictionary) -> bool: return it.kind == "house" and str(it.get("front", "s")) == "n")
	assert_true(not front.is_empty(), "길 건너 집은 북쪽(길)을 본다")
	var proj := IsoProjection.new()
	var art_chunks := 0
	for ch: Dictionary in SurroundDraw.chunks(house, proj, true):
		if ch.item.kind != "house" or not (ch.props as Dictionary).has("tex"):
			continue
		art_chunks += 1
		assert_true((ch.mesh as SurroundDraw.Tris).idx.is_empty(), "그림 조각은 상자를 그리지 않는다")
		assert_true(not (ch.props.idx as PackedInt32Array).is_empty(), "그림 조각에 삼각형")
	assert_true(art_chunks > 0, "외부 화면 둘레 집은 그림 (%d조각)" % art_chunks)
	# 내부 화면(둘레를 낮게 자른다)에서는 그림 대신 상자
	for ch: Dictionary in SurroundDraw.chunks(house, proj, false):
		assert_true(not (ch.get("props", {}) as Dictionary).has("tex"), "내부 화면은 상자")
