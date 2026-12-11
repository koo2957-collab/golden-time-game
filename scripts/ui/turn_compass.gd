class_name TurnCompass
extends VBoxContainer
## 외부 화면 돌리기 나침반 (2026-12-11, 층 막대 아래): [↺] 나침반(빨간 바늘 = 북) [↻], 보이는 면("A·B면"), 자동 돌리기.
## 키: , = 왼쪽으로 · . = 오른쪽으로. 외부 화면에서만 보인다

signal turn_requested(step: int)

var turn := 0
var faces_text := ""
var _dial: Control
var _faces: Label
var _auto: CheckBox


func _init() -> void:
	ViewTurn.cfg()
	add_theme_constant_override("separation", 2)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	row.add_child(_turn_button("↺", -1, "화면 왼쪽으로 돌리기 ( , 키)"))
	_dial = Control.new()
	var d := ViewTurn.num("dial_px", 46.0)
	_dial.custom_minimum_size = Vector2(d, d)
	_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dial.draw.connect(_draw_dial)
	row.add_child(_dial)
	row.add_child(_turn_button("↻", 1, "화면 오른쪽으로 돌리기 ( . 키)"))
	_faces = Label.new()
	_faces.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_faces.add_theme_font_size_override("font_size", int(ViewTurn.num("font", 13)))
	_faces.add_theme_color_override("font_color", _col("text"))
	_faces.tooltip_text = "지금 화면에 보이는 건물 면"
	_faces.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_faces)
	_auto = CheckBox.new()
	_auto.text = "자동 돌리기"
	_auto.focus_mode = Control.FOCUS_NONE
	_auto.button_pressed = ViewTurn.auto_on
	_auto.add_theme_font_size_override("font_size", int(ViewTurn.num("font", 13)) - 1)
	_auto.tooltip_text = "지휘관이 건물 모퉁이를 돌아 안 보이던 면 쪽으로 가면 그 면이 보이게 화면을 돌립니다"
	_auto.toggled.connect(func(on: bool) -> void: ViewTurn.auto_on = on)
	add_child(_auto)


func set_state(p_turn: int, p_faces: String) -> void:
	turn = p_turn
	faces_text = p_faces
	_faces.text = "보이는 면 %s" % p_faces if p_faces != "" else ""
	_dial.queue_redraw()


func _turn_button(text: String, step: int, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(34, 34)
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(func() -> void: turn_requested.emit(step))
	return b


static func _col(key: String) -> Color:
	return Color(str(ViewTurn.cfg().get("colors", {}).get(key, "#ffffff")))


func _draw_dial() -> void:
	var c := _dial.size * 0.5
	var r := minf(c.x, c.y) - 2.0
	_dial.draw_circle(c, r, _col("bg"))
	_dial.draw_arc(c, r, 0.0, TAU, 32, _col("ring"), 1.5, true)
	var n := ViewTurn.north_screen(turn)
	var side := Vector2(-n.y, n.x) * r * 0.22
	_dial.draw_colored_polygon(PackedVector2Array([c + n * r * 0.8, c + side, c - side]), _col("north"))
	_dial.draw_colored_polygon(PackedVector2Array([c - n * r * 0.8, c - side, c + side]), _col("dim"))
	var font := get_theme_default_font()
	var at := c + n * (r * 0.8 + 0.0) + Vector2(-5, 5)
	_dial.draw_string_outline(font, at, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color.BLACK)
	_dial.draw_string(font, at, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
