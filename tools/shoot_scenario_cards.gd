extends SceneTree
## 훈련 고르기 카드의 외관 사진 찍기 (2026-12-11 첫 화면): 시나리오 하나를 열어 출동을 건너뛰고
## 외부 화면에서 건물 전체가 들어오게 맞춰 찍은 뒤 480×300 JPG로 art/ui/scenarios/<id>.jpg 에 저장한다.
## 사용: godot --path . -s res://tools/shoot_scenario_cards.gd -- <시나리오 id>
## (건물이나 외관 그림을 바꾸면 다시 찍는다. 전부: tools/shoot_scenario_cards.sh)

const OUT_W := 480
const OUT_H := 300
## 건물이 화면에서 차지할 몫 (화면 설정값)
const FILL := 0.72


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("시나리오 id 를 주세요")
		quit(1)
		return
	var id: String = args[0]
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/%s.json" % id
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	await _frames(10)
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.camera.edge_scroll = false
	var sim: SimWorld = world.sim
	sim.decision_pause = false
	world.hud.card_ui.pauses = Callable()
	var d = world.hud.command_ui.dispatch
	d.answer_rest()
	d.skip()
	for i in 900:
		if not d.active and not world.camera.locked:
			break
		await process_frame
	if d.active or world.camera.locked:
		print("출동 화면이 끝나지 않음 — active ", d.active, " locked ", world.camera.locked)
	sim.clock.paused = true
	var b := sim.building
	var first: int = b.levels()[0]
	world.set_view_level(first, true)
	await _frames(5)
	world.hud.visible = false
	# 건물 바닥(바깥 칸이 아닌 칸)의 범위와 지상 층수로 화면 범위를 잡는다
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for x in b.width:
		for y in b.height:
			if not b.cell(first, x, y) in BuildingData.OUTDOOR:
				lo = lo.min(Vector2(x, y))
				hi = hi.max(Vector2(x + 1, y + 1))
	var above := 0
	for lv: int in b.levels():
		if b.floor_number(lv) >= 1:
			above += 1
	# FloorLayer 를 바로 적으면 오토로드보다 먼저 컴파일되어 깨진다 — 실행 중에 읽는다
	var floor_m: float = load("res://scripts/ui/building/floor_layer.gd").FLOOR_M
	var top_m := maxf(1, above) * floor_m
	var proj = world.projection()
	var r := Rect2(proj.to_screen(lo), Vector2.ZERO)
	for c: Vector2 in [lo, Vector2(hi.x, lo.y), Vector2(lo.x, hi.y), hi]:
		r = r.expand(proj.to_screen(c))
		r = r.expand(proj.to_screen(c, top_m))
	var vp: Vector2 = root.get_visible_rect().size
	var aspect := float(OUT_W) / OUT_H
	# 찍을 칸은 화면 가운데 16:10 — 그 칸에 건물이 FILL 만큼 차게
	var box := Vector2(minf(vp.x, vp.y * aspect), minf(vp.y, vp.x / aspect))
	var z := minf(box.x * FILL / maxf(r.size.x, 1.0), box.y * FILL / maxf(r.size.y, 1.0))
	world.camera.zoom_min = 0.01
	world.camera.zoom = Vector2(z, z)
	world.camera.position = r.get_center()
	await _frames(12)
	var img: Image = root.get_texture().get_image()
	# 찍힌 그림은 창의 실제 픽셀 크기 — 화면 단위와의 배율로 자른다
	var k := Vector2(img.get_size()) / vp
	var crop := Rect2i(Vector2i((vp - box) * 0.5 * k), Vector2i(box * k))
	img = img.get_region(crop)
	img.resize(OUT_W, OUT_H, Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute("res://art/ui/scenarios")
	var path := "res://art/ui/scenarios/%s.jpg" % id
	img.save_jpg(path, 0.85)
	print("외관 사진 ", path, " 확대 ", snappedf(z, 0.01))
	quit()
