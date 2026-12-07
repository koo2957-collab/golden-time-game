class_name EmergencyCutIn
extends Control
## 긴급탈출 컷인 (2026-12-07 사용자 결정). 긴급탈출이 선언되면 약 2초 동안 먹물 얼룩이 번지며
## 말한 사람 그림과 빨간 "긴급탈출" 글자를 보여 주고 화면을 짧게 흔든다.
##   - 지휘관 지시 (사건 evacuation_ordered): 현장지휘관 그림 + "현장지휘관 — 전 대원 긴급탈출"
##   - 대원 선언 (사건 mayday): 그 출동대 종류 그림 + 누가·어디서 (SOP 109 2 — 누가·무엇을·어디에)
## 게임은 멈추지 않고 마우스는 통과한다 (위급할 때 지시를 막지 않게). 목소리 "긴급탈출×3"은 SoundDirector (SOP 109 1.2).
## 값은 data/art.json emergency_cut_in. 화면 흔들림은 화면·소리 설정에서 끌 수 있다 (DisplaySettings.screen_shake).

var sim: SimWorld
## 보여 준 컷인 기록 (테스트·점검용): 사건 종류
var shown: Array[String] = []
## 지금 보여 준 아래 줄 글자
var subtitle := ""

var _seen := 0
var _box: Control
var _ink: TextureRect
var _portrait: TextureRect
var _title: Label
var _sub: Label
var _flash: ColorRect
var _tween: Tween
var _shake_t := 0.0


func setup(p_sim: SimWorld) -> void:
	sim = p_sim
	_seen = sim.events.entries.size()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_flash = ColorRect.new()
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(0.85, 0.05, 0.05, 0.0)
	add_child(_flash)
	_box = Control.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_ink = TextureRect.new()
	_ink.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ink.stretch_mode = TextureRect.STRETCH_SCALE
	_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_ink)
	_portrait = TextureRect.new()
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_portrait)
	_title = Label.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.02))
	_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_title.add_theme_constant_override("shadow_offset_x", 4)
	_title.add_theme_constant_override("shadow_offset_y", 4)
	_box.add_child(_title)
	_sub = Label.new()
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub.add_theme_color_override("font_color", Color(0.95, 0.93, 0.9))
	_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_sub.add_theme_constant_override("outline_size", 6)
	_box.add_child(_sub)


func _process(delta: float) -> void:
	if sim != null:
		watch()
	if _shake_t > 0.0:
		_shake_t -= delta
		var cfg := _cfg()
		var k := maxf(_shake_t, 0.0) / maxf(0.01, float(cfg.get("shake_s", 0.45)))
		var px := float(cfg.get("shake_px", 10.0)) * 0.6 * k
		_box.position = Vector2(randf_range(-px, px), randf_range(-px, px)) if DisplaySettings.screen_shake else Vector2.ZERO


## 새 사건 중 긴급탈출 선언을 찾아 컷인을 띄운다
func watch() -> void:
	var entries := sim.events.entries
	if _seen > entries.size():
		_seen = entries.size()
	while _seen < entries.size():
		var e: Dictionary = entries[_seen]
		_seen += 1
		if sim.ended():
			continue
		match str(e.get("type", "")):
			"evacuation_ordered":
				play(str(_cfg().get("commander_portrait", "")), "현장지휘관 — 전 대원 긴급탈출", "evacuation_ordered")
			"mayday":
				var d: Dictionary = e
				var who := "%s %s" % [d.get("crew", ""), d.get("who", "")]
				var text := "%s — %s%s" % [who.strip_edges(), d.get("where", ""), " (무전 응답 없음)" if bool(d.get("silent", false)) else ""]
				play(_crew_portrait(int(d.get("crew_id", -1))), text, "mayday")


## 컷인을 보여 준다 (그림 경로가 비거나 없으면 글자만)
func play(portrait_path: String, sub: String, kind: String) -> void:
	shown.append(kind)
	subtitle = sub
	var cfg := _cfg()
	var ink_path := str(cfg.get("ink", ""))
	_ink.texture = load(ink_path) if ink_path != "" and ResourceLoader.exists(ink_path) else null
	_portrait.texture = load(portrait_path) if portrait_path != "" and ResourceLoader.exists(portrait_path) else null
	_title.text = str(cfg.get("title", "긴급탈출"))
	_title.add_theme_color_override("font_color", Color.html(str(cfg.get("title_color", "#e3201b"))))
	_sub.text = sub
	_layout(cfg)
	visible = true
	_box.modulate.a = 1.0
	_box.position = Vector2.ZERO
	if DisplaySettings.screen_shake:
		_shake_t = float(cfg.get("shake_s", 0.45))
		EventBus.screen_shake_requested.emit(float(cfg.get("shake_px", 10.0)), _shake_t)
	if not is_inside_tree():
		return
	if _tween:
		_tween.kill()
	var dur := maxf(0.8, float(cfg.get("duration_s", 1.9)))
	_flash.color.a = float(cfg.get("flash_alpha", 0.32))
	_ink.scale = Vector2(0.15, 0.15)
	_ink.modulate.a = 0.0
	var px := _portrait.position.x
	_portrait.position.x = px - _portrait.size.x * 0.4
	_portrait.modulate.a = 0.0
	_title.scale = Vector2(1.7, 1.7)
	_title.modulate.a = 0.0
	_sub.modulate.a = 0.0
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_flash, "color:a", 0.0, 0.35)
	# 먹물이 툭 번진다
	_tween.tween_property(_ink, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_ink, "modulate:a", 0.94, 0.1)
	# 그림이 옆에서 들어오고 글자가 찍힌다
	_tween.tween_property(_portrait, "position:x", px, 0.28).set_delay(0.06).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_portrait, "modulate:a", 1.0, 0.18).set_delay(0.06)
	_tween.tween_property(_title, "scale", Vector2.ONE, 0.22).set_delay(0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_title, "modulate:a", 1.0, 0.08).set_delay(0.14)
	_tween.tween_property(_sub, "modulate:a", 1.0, 0.2).set_delay(0.3)
	_tween.tween_property(_box, "modulate:a", 0.0, 0.4).set_delay(dur - 0.4)
	_tween.chain().tween_callback(func() -> void: visible = false)


## 먹물 띠·그림·글자 자리 (화면 크기에 맞춰)
func _layout(cfg: Dictionary) -> void:
	var s := size if size.x > 1.0 else Vector2(1600, 900)
	var h := s.y * float(cfg.get("height_frac", 0.44))
	var cy := s.y * float(cfg.get("center_y_frac", 0.44))
	var ink_w := minf(s.x * 0.86, h * 2.6)
	_ink.size = Vector2(ink_w, h * 1.15)
	_ink.position = Vector2((s.x - ink_w) * 0.5, cy - _ink.size.y * 0.5)
	_ink.pivot_offset = _ink.size * 0.5
	var has_portrait := _portrait.texture != null
	var ph := h * 1.05
	var pw := ph * (float(_portrait.texture.get_width()) / maxf(1.0, _portrait.texture.get_height())) if has_portrait else 0.0
	_portrait.size = Vector2(pw, ph)
	_portrait.position = Vector2(_ink.position.x + ink_w * 0.06, cy - ph * 0.5)
	_portrait.visible = has_portrait
	var tx := _portrait.position.x + pw + h * 0.06 if has_portrait else _ink.position.x + ink_w * 0.12
	var fs := roundi(h * 0.3)
	_title.add_theme_font_size_override("font_size", fs)
	_title.add_theme_constant_override("outline_size", maxi(6, fs / 10))
	_title.position = Vector2(tx, cy - fs * 0.85)
	_title.size = Vector2.ZERO
	_title.pivot_offset = Vector2(fs * 2.0, fs * 0.6)
	_sub.add_theme_font_size_override("font_size", maxi(18, roundi(h * 0.075)))
	_sub.position = Vector2(tx + 4.0, cy + fs * 0.45)
	_sub.size = Vector2.ZERO


## 대원 선언: 그 출동대 종류 그림 (data/art.json portraits — 없으면 default)
func _crew_portrait(crew_id: int) -> String:
	var portraits: Dictionary = SpriteArt.config().get("portraits", {})
	var squad: Squad = sim.units.squad_of_crew(crew_id) if crew_id >= 0 else null
	var kind := squad.type if squad else ""
	return str(portraits.get(kind, portraits.get("default", "")))


func _cfg() -> Dictionary:
	var d: Variant = SpriteArt.config().get("emergency_cut_in", {})
	return d if d is Dictionary else {}
