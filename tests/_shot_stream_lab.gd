extends SceneTree
## 물줄기 모양 점검판 (점검용, 2026-12-22 — 입자 물): 직사·펜슬·분무·엄호·펄싱·방수포를 맑은 곳·짙은 연기 속에서 나란히 그려 찍는다
## godot --path . -s res://tests/_shot_stream_lab.gd -- 저장폴더


var _canvas: Node2D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	FxArt.load_all()
	root.size = Vector2i(1600, 900)
	var bg := ColorRect.new()
	bg.color = Color(0.32, 0.33, 0.34)
	bg.size = Vector2(1600, 900)
	root.add_child(bg)
	var smoke := ColorRect.new()
	smoke.color = Color(0.13, 0.13, 0.14, 0.9)
	smoke.position = Vector2(800, 0)
	smoke.size = Vector2(800, 900)
	root.add_child(smoke)
	_canvas = Node2D.new()
	_canvas.draw.connect(_paint)
	root.add_child(_canvas)
	for i in 40:
		_canvas.queue_redraw()
		await process_frame
	root.get_texture().get_image().save_png(out + "lab.png")
	quit()


var _us := 0
var _frames := 0


func _paint() -> void:
	var t0 := Time.get_ticks_usec()
	defer_print(t0)
	var ppm: float = IsoProjection.PX_PER_M
	var kinds := ["straight", "pencil", "fog", "cover", "pulse", "monitor"]
	for side in 2:
		var murk := {} if side == 0 else {"op": 0.75, "color": Color(0.31, 0.31, 0.33), "vis_m": 0.3, "burning": true, "hot": true}
		for i in kinds.size():
			var kind: String = kinds[i]
			var a := Vector2(60 + side * 800, 110 + i * 135)
			var len_m := 14.0 if kind == "monitor" else (3.5 if WaterStream.pattern(kind).get("cone", false) else 8.0)
			var b := a + Vector2(len_m * ppm * 0.9, 30)
			var p := WaterStream.pattern(kind)
			var arc := minf(float(p.get("arc_per_m2", 0.0)) * len_m * len_m, float(p.get("arc_max_m", 0.0)))
			var pts := PackedVector2Array()
			for k in 17:
				var f := k / 16.0
				pts.append(a.lerp(b, f) + Vector2(0, -arc * ppm * 0.8 * 4.0 * f * (1.0 - f)))
			var spread := 0.0 if not p.get("cone", false) else len_m * ppm * 0.35
			WaterStream.draw(_canvas, pts, kind, ppm, spread, i + 1, Color(0.88, 0.95, 1.0, 0.95), false,
				FxArt.water_splash if not p.get("cone", false) else FxArt.water_fog_splash, FxArt.water_fog, murk)
			_canvas.draw_string(ThemeDB.fallback_font, a + Vector2(0, -40), kind, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)


## 그리는 시간 (12줄기 — 맑은 곳 6 + 연기 속 6): 마지막에 한 줄기 평균을 찍는다
func defer_print(t0: int) -> void:
	(func() -> void:
		_us += Time.get_ticks_usec() - t0
		_frames += 1
		if _frames == 40:
			print("STREAM_DRAW_MS_PER_FRAME_12 %.2f" % (_us / 40.0 / 1000.0))).call_deferred()
