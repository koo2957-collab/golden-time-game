extends SceneTree
## 첫 화면 캡처 (점검용, 테스트 목록에 넣지 않음): godot --path . -s res://tests/_shot_title.gd -- 저장폴더
## 2026-12-11: 제목 화면 · 훈련 고르기(주택 탭) · 세부 설정 펼침


func _initialize() -> void:
	_run.call_deferred()


func _snap(out: String, name: String) -> void:
	for i in 8:
		await process_frame
	root.get_texture().get_image().save_png(out + name + ".png")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var gm = root.get_node_or_null("GameManager")
	gm.skip_menu = false
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	await _snap(out, "title")
	var menu = root.get_node("Main").get_children().filter(func(c: Node) -> bool: return c.has_method("open_picker"))[0]
	menu.open_picker()
	menu.picker.select_id("sop214_1_day_living")
	await _snap(out, "picker")
	menu.picker.select_id("sop213_3_15f_day_low")
	menu.picker.set_more_open(true)
	await _snap(out, "picker_more")
	menu.open_settings()
	await _snap(out, "settings")
	quit()
