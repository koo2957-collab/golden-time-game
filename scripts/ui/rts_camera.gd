class_name RtsCamera
extends Camera2D
## RTS 카메라. 방향키 이동, 휠 버튼 끌기 이동, 마우스 휠로 커서 위치 기준 줌.
## 실제 시간으로 움직이므로 일시정지 중에도 조작할 수 있다.

## 휠로 확대·축소했다 (커서 아래 지점의 world 좌표) — 줌으로 외부↔단면 전환에 쓴다 (R17)
signal zoomed(world_pos: Vector2)
## 사람이 화면을 직접 움직였다 (방향키·휠 단추 끌기·가장자리) — 지휘관 따라가기를 푼다 (2026-12-17)
signal panned

const PAN_SPEED_PX := 900.0
const ZOOM_STEP := 1.15
const ZOOM_MIN := 0.5
const ZOOM_MAX := 3.0
## 지금 허용하는 최소 배율 (층 분리 보기에서는 더 축소할 수 있다)
var zoom_min := ZOOM_MIN
var bounds := Rect2()
## 화면 가장자리 자동 스크롤 (기획안 9-3). 마우스가 가장자리 EDGE_PX 안에 있으면 그쪽으로 흐른다
var edge_scroll := true
## 고정: 이동·확대를 받지 않는다 (출동 단계의 원경, 도착 확대 중)
var locked := false
const EDGE_PX := 20.0
## 가장자리·방향키로 이만큼(실제 초) 이어서 움직여야 '직접 움직였다'로 본다 — 단추를 누르러 가장자리를 스친 것은 빼고
const PAN_HOLD_S := 0.2
var _pan_s := 0.0
var _dragging := false
## 화면 흔들림 (EventBus.screen_shake_requested) — offset 만 흔들어 위치·이동 범위는 그대로
var _shake_px := 0.0
var _shake_s := 0.0
var _shake_t := 0.0


func _ready() -> void:
	# 오토로드를 이름(EventBus)으로 쓰면, 점검 스크립트(-s)가 RtsCamera 상수를 읽을 때 오토로드보다 먼저 컴파일되어 깨진다 (2026-12-08)
	var bus := get_node_or_null("/root/EventBus")
	if bus:
		bus.screen_shake_requested.connect(shake)


## 화면을 strength_px(화면 픽셀)만큼 duration_s 동안 흔든다 (점점 약하게). 화면 흔들림을 끄면 안 흔든다
func shake(strength_px: float, duration_s: float) -> void:
	if not DisplaySettings.screen_shake or duration_s <= 0.0:
		return
	_shake_px = strength_px
	_shake_s = duration_s
	_shake_t = duration_s


func setup(p_bounds: Rect2, start_zoom: float) -> void:
	bounds = p_bounds
	position = bounds.get_center()
	zoom = Vector2(start_zoom, start_zoom)


## 화면 전환 시: 이동 범위를 바꾸고 center 지점을 화면 가운데에 둔다 (줌은 유지).
func retarget(p_bounds: Rect2, center: Vector2) -> void:
	bounds = p_bounds
	position = center
	_clamp()


func _process(delta: float) -> void:
	if _shake_t > 0.0:
		_shake_t -= delta
		var k := maxf(_shake_t, 0.0) / _shake_s
		offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake_px * k / maxf(zoom.x, 0.01)
		if _shake_t <= 0.0:
			offset = Vector2.ZERO
	if locked:
		return
	var dir := Input.get_vector("camera_left", "camera_right", "camera_up", "camera_down")
	if edge_scroll and dir == Vector2.ZERO and DisplayServer.window_is_focused() and Input.mouse_mode == Input.MOUSE_MODE_CONFINED:
		var m := get_viewport().get_mouse_position()
		var s := get_viewport().get_visible_rect().size
		dir = Vector2(-1.0 if m.x < EDGE_PX else (1.0 if m.x > s.x - EDGE_PX else 0.0),
			-1.0 if m.y < EDGE_PX else (1.0 if m.y > s.y - EDGE_PX else 0.0))
	if dir != Vector2.ZERO:
		position += dir * PAN_SPEED_PX * delta / zoom.x
		_clamp()
		_pan_s += delta
		if _pan_s >= PAN_HOLD_S:
			panned.emit()
	else:
		_pan_s = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if locked:
		_dragging = false
		return
	if event is InputEventMouseMotion and _dragging:
		position -= event.relative / zoom.x
		_clamp()
		panned.emit()
		return
	if not event is InputEventMouseButton:
		return
	if event.button_index == MOUSE_BUTTON_MIDDLE:
		_dragging = event.pressed
		return
	if event.is_action_pressed("zoom_in"):
		_zoom_at(event.position, ZOOM_STEP)
	elif event.is_action_pressed("zoom_out"):
		_zoom_at(event.position, 1.0 / ZOOM_STEP)


## screen_pos(커서) 아래의 지점이 줌 후에도 같은 화면 위치에 남도록 확대·축소한다.
func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var offset := screen_pos - get_viewport().get_visible_rect().size / 2.0
	var world_under_cursor := position + offset / zoom.x
	var z := clampf(zoom.x * factor, zoom_min, ZOOM_MAX)
	zoom = Vector2(z, z)
	position = world_under_cursor - offset / z
	_clamp()
	zoomed.emit(world_under_cursor)


func _clamp() -> void:
	if bounds.has_area():
		position = position.clamp(bounds.position, bounds.end)
