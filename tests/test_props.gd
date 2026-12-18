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
	# 현장 지도 땅에 걸치는 것은 현장 지도가 그린다 (외부 화면, 2026-12-13)
	assert_eq(city.prop_count, props.size() - city.site_edge_props.size(), "지도에 걸치는 것 빼고 모두 그렸다")
	assert_true(city._batches.size() <= 8, "그리기는 묶음 몇 번으로 (%d)" % city._batches.size())


## 지도 땅에 잎이 걸치는 가로수 (2026-12-13 사용자: 대기1단계 도로 아래 나무 잎이 도로 쪽으로 잘린다) — 배경은 외부 화면에서 빼고,
## 현장 지도(지상층 겹)가 사람·차와 같은 대각선 순서로 그린다. 내부 화면은 배경이 그대로
func test_city_edge_trees_drawn_by_site() -> void:
	var sim := SimWorld.from_scenario("res://data/scenarios/sop214_1_day_living.json")
	var proj := IsoProjection.new()
	var city := CityMassView.new()
	city.setup(sim.building, proj, 3, sim)
	var all := city.street_props().size()
	assert_true(not city.site_edge_props.is_empty(), "지도에 걸치는 소품이 있다 (%d)" % city.site_edge_props.size())
	assert_true(city.site_edge_props.size() < all / 4, "가장자리 몇 개만 (%d / %d)" % [city.site_edge_props.size(), all])
	assert_eq(city.prop_count, all - city.site_edge_props.size(), "외부 화면: 배경에서 뺀다")
	var sel := SelectionController.new()
	var layer := FloorLayer.new()
	layer.setup(sim, sel, proj)
	layer.exterior = true
	layer.level = sim.building.levels()[0]
	layer.city = city
	var chunks := layer._city_edge_chunks()
	assert_eq(chunks.size(), city.site_edge_props.size(), "현장 지도 조각으로")
	var max_d := sim.building.width + sim.building.height - 2
	for ch: Dictionary in chunks:
		assert_true(int(ch.d) >= 0 and int(ch.d) <= max_d, "그리는 대각선 안 (%d)" % ch.d)
		assert_eq((ch.props.idx as PackedInt32Array).size() >= 6, true, "그림 사각형")
	assert_true(is_same(layer._city_edge_chunks(), chunks), "다시 만들지 않는다")
	city.edge_in_site = false
	city.build_mesh()
	assert_eq(city.prop_count, all, "내부 화면: 배경이 모두 그린다")
	assert_true(layer._city_edge_chunks().is_empty(), "내부 화면: 현장 지도는 안 그린다")
	layer.free()
	sel.free()
	city.free()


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


## 잔디밭 벤치·화단 (2026-12-18 묶음 4): 나무 사이 빈 곳에 놓이고, 잔디 사각형 안, 서로 겹치지 않는다
func test_park_bench_and_planter() -> void:
	var sim := SimWorld.from_scenario("res://data/scenarios/sop213_3_15f_day_low.json")
	var parks := sim.building.surroundings.filter(func(it: Dictionary) -> bool: return it.kind == "park")
	assert_true(not parks.is_empty(), "잔디밭이 있다")
	var names := {}
	for it: Dictionary in parks:
		var r: Rect2 = Rect2(it.rect as Rect2i)
		var extras := PropArt.park_extras(it)
		for e: Dictionary in extras:
			names[e.name] = true
			assert_true(r.grow(0.01).has_point(e.at), "%s 는 잔디 안 %s" % [e.name, e.at])
			for t: Array in it.get("trees", []):
				var tp := Vector2(float(t[0]), float(t[1])) + Vector2(0.5, 0.5)
				assert_true(tp.distance_to(e.at) >= 2.0, "%s 가 나무 %s 와 겹치지 않는다" % [e.name, tp])
	assert_true(names.has("bench"), "벤치가 놓인다")
	assert_true(PropArt.has("bench"), "벤치 그림")
	assert_true(PropArt.has("planter"), "화단 그림")


## 구경꾼 (2026-12-18 묶음 4, 그림만): 통제선 밖 보도에, 구역·서로를 피해, 건물 쪽을 본다. 지도가 같으면 같은 자리
func test_onlookers_outside_control_line() -> void:
	var sim := SimWorld.from_scenario("res://data/scenarios/sop213_3_15f_day_low.json")
	var b := sim.building
	var lv: int = b.levels()[0]
	var fp := b.footprint(lv)
	var crowd := Onlookers.place(b, fp)
	assert_eq(crowd.size(), int(Onlookers.num("count")), "정한 수만큼")
	var lo := Onlookers.num("min_dist_m") / b.cell_size_m
	var zones := b.surroundings.filter(func(it: Dictionary) -> bool: return it.kind == "zone")
	for o: Dictionary in crowd:
		var p: Vector2 = o.pos
		assert_eq(b.cell(lv, floori(p.x), floori(p.y)), BuildingData.Cell.SIDEWALK, "보도에 %s" % p)
		assert_true(Onlookers._rect_dist(Rect2(fp), p) >= lo, "통제선 밖 %s" % p)
		assert_true(Onlookers._road_between(b, lv, p, Rect2(fp)), "길 건너 %s" % p)
		for z: Dictionary in zones:
			assert_true(not Rect2(z.rect as Rect2i).has_point(p), "%s 구역 밖 %s" % [z.name, p])
		assert_eq(int(o.dir), SpriteArt.dir8(Rect2(fp).get_center() - p), "건물 쪽을 본다")
		assert_true(SpriteArt.citizen_set(str(o.kind)) != null, "그림 종류 %s" % o.kind)
		for q: Dictionary in crowd:
			if q != o:
				assert_true(p.distance_to(q.pos) >= Onlookers.num("spacing_m") / b.cell_size_m - 0.01, "서로 겹치지 않는다")
	var again := Onlookers.place(b, fp)
	assert_eq(str(again), str(crowd), "같은 지도면 같은 자리")
