extends TestSuite
## 창가에서 구조를 요청하는 요구조자 (2026-12-10 사용자: 창밖으로 사람이 보이지 않고 다른 방향을 보고 손을 흔든다).
## 손 흔들기(wave) 그림은 가장 가까운 바깥 창의 바깥 방향을 보고, 그림 자리는 그 창의 창턱 안쪽이다.

const SCENARIOS := ["res://data/scenarios/sop213_2_apartment_night.json", "res://data/scenarios/sop213_5_15f_winter_high.json",
	"res://data/scenarios/stage1_2_piloti.json"]


func _layer(sim: SimWorld) -> FloorLayer:
	var fl := FloorLayer.new()
	fl.sim = sim
	fl.proj = IsoProjection.new()
	return fl


func test_waving_victim_faces_out_of_window() -> void:
	for path in SCENARIOS:
		var sim := SimWorld.from_scenario(path)
		var fl := _layer(sim)
		var found := 0
		for v in sim.rescue.victims:
			if not v.jumper:
				continue
			found += 1
			var art := SpriteArt.victim_set(v.label())
			assert_true(art != null and art.frames("wave") > 0, path.get_file() + " 손 흔들기 그림이 있다")
			var pose := fl._victim_pose(v, art)
			assert_eq(str(pose[0]), "wave", path.get_file() + " 창가 요구조자는 손을 흔든다")
			var ww := fl._wave_window(v)
			assert_true(not ww.is_empty(), path.get_file() + " 가까운 바깥 창이 있다")
			if ww.is_empty():
				continue
			assert_eq(int(pose[1]), SpriteArt.dir8(ww.n), path.get_file() + " 창밖 방향을 본다")
			var o: Opening = ww.o
			var at: Vector2 = fl._victim_draw_pos(v, "wave")
			assert_true(at.distance_to(o.center()) < 1.0, path.get_file() + " 그림 자리는 창턱 (%.2f칸)" % at.distance_to(o.center()))
			assert_true((o.center() - at).dot(ww.n) > 0.0, path.get_file() + " 창 안쪽에 선다")
		assert_true(found > 0, path.get_file() + " 창가 요구조자가 있다")
		fl.free()

