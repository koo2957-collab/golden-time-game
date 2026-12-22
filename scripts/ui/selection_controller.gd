class_name SelectionController
extends Node2D
## 마우스 선택과 명령. 좌클릭 = 보기·고르기, 우클릭 = 지시 (2026-11-16 사용자 결정 — docs/decisions.md '조작').
## - 좌클릭: 조·차량·지휘관 고르기 / Shift+좌클릭: 추가·해제 / 드래그: 범위 선택 / 더블클릭: 같은 출동대 전체.
##   빈 곳: 외부 보기의 외벽 층 → 그 층 내부 보기, 내부 화면의 바깥 땅 → 외부 보기, 함께 보이는 다른 층 → 그 층. 대원은 움직이지 않는다
##   마우스를 올리면 누를 수 있는 곳(외벽 층·다른 층·바깥 땅)이 노랗게 (고른 것이 없어도)
## - 우클릭 (분대를 고른 채): 누른 곳에 따라
##     층 (외벽 층·내부 화면의 그 층 아무 곳·층 막대) → 지시 창: 임무(분대 종류의 기본 임무가 골라져 있다 — data/commands.json default_mission)
##       + 진입구(가까운 문이 골라져 있다) + 지시. 방 단위 지시는 없다 (2026-11-16 사용자 결정)
##     노란 진입구 → 그 문 앞으로 / 바깥 땅 → 분대 이동 (건물 안 분대는 철수)
##     대상(펌프차·방수구·밸브·창·요구조자·환자) → 그 작업. 계단·문 처리는 대원이 질문 카드로 묻는다 (2026-11-17)
## - 우클릭 (지휘관을 고른 채): 지휘관 이동. 아무것도 안 골랐으면 우클릭은 아무 일도 하지 않는다 (알림만)
## - 우클릭(차량): 이동, 소화전 점령(소화전 우클릭), 급수(물탱크차로 펌프차 우클릭)
## - 관계인 클릭: 진술 창 (witness_clicked)
## - 숫자 1~9: 팀 초상 줄 순서의 조 선택 (P10-1)
## - 대상 지정 명령(begin_mode): 명령 카드를 누른 뒤 목표를 좌클릭. 우클릭·Esc로 취소
## 선택 단위는 조와 차량이며, 내부 화면에서 함께 보이는 층(아래층 바깥 땅 포함)의 대원·차량도 그려진 자리에서 고른다.
## 좌표 변환은 projection(상황판/입체)을 따른다.

## 대상 지정 명령 (명령 카드를 누른 뒤 목표를 좌클릭). 인명검색·화재진압은 여기 없다 — 층 우클릭 지시 창 (2026-11-17)
enum Mode { NONE, EXTERIOR, TREAT, TRANSPORT, WAYPOINT, MONITOR, PPV, VEHICLE_CONNECT, VEHICLE_MOVE, ZONE_SAFE, ZONE_CASUALTY, ZONE_LINE, TRIAGE_POST, OBSERVE, BASKET, POST, FORWARD, FLOOR_MISSION, TARGET, PUT_DOWN, PUT_OBSERVE }
## 송풍기 미리보기 계산 (문·조가 같으면 1초에 한 번만 — 길찾기가 들어 있다)
var _ppv_key := ""
var _ppv_key_ms := 0
var _ppv_plan: Dictionary = {}

## 관계인을 클릭했을 때 (world가 진술 창을 연다)
signal witness_clicked(index: int)
## 화면 알림 요청 (HUD가 띄운다)
signal notice(text: String)
## 명령판 임무(인명검색·화재진압·직하층 확인·재발화 감시)를 누르고 층을 클릭 (2026-11-26): 임무 종류·분대·층
signal floor_mission(kind: String, crew_ids: Array[int], level: int)
## 분대를 고른 채 층을 우클릭 (외벽 층·내부 화면의 그 층 아무 곳·층 막대) → 기본 임무를 바로 (2026-11-26 — 지시 창 대신)
signal floor_order(crew_ids: Array[int], level: int, screen_pos: Vector2)
## 빈 곳 좌클릭으로 보기를 바꾼다 (외벽 층 → 그 층 내부, 바깥 땅 → 외부 보기)
signal guide_view(level: int, exterior: bool)
## 내부 화면에서 함께 보이는 다른 층의 빈 곳을 눌렀다 — 그 층을 지금 층으로, 화면은 제자리 (R17)
signal floor_clicked(level: int)
## 이미 고른 분대의 팀장을 다시 눌렀다 (선착 분대는 고른 지휘관을 다시) → 분대 편성 둥근 버튼 (2026-11-16)
signal squad_menu(squad_id: int, screen_pos: Vector2)
## 숫자키를 두 번 눌러 그 조로 화면을 옮긴다 (2026-12-18 묶음 3)
signal group_jump(crew_id: int)

const DRAG_THRESHOLD_PX := 6.0
## 안전구역을 지정하면 이어서 임시의료소 찍기로 넘어간다 (구조자 둘 곳 카드에서 시작했을 때 — 지휘관 명령 칸을 다시 찾지 않게)
var casualty_after_safe := false
## 마우스를 올린 조 (기획안 9-3: 잡힐 조의 윤곽이 빛나고 이름이 뜬다). 없으면 -1
var hover_crew := -1
## 마우스가 지휘관 위에 있는가 (대원처럼 머리 위에 이름 — 2026-11-27)
var hover_commander := false
var _last_pick := -1
var _last_pick_world := Vector2(-99999, -99999)
var _vp: ViewParams
const MARKER_DURATION_MS := 500.0
const PING_MS := 650.0
## 관계인 강조·표시 높이 (m) — 사람 키쯤 (화면 설정)
const WITNESS_H_M := 1.85
## 이름표 글자(12px, 지도 크기)가 기준선 위로 차지하는 높이 — 그 위로 '질문'·'?'·말풍선을 둔다
const WITNESS_LABEL_PX := 14.0
const PING_TEXT_MS := 1400.0
const PING_FLOOR_MS := 550.0
## 지시 → 클릭 표시에 떠오르는 짧은 글 (EquipmentCommand·CommandOrder·TacticalCommand 의 action)
const PING_TEXT := {
	"door_open": "문 개방", "hydrant": "소화전 점령", "fdc": "송수구 연결", "supply": "급수 연결", "vehicle_move": "차량 이동",
	"hose": "수관 연장", "hose_outlet": "방수구 연결", "rescue": "구조", "rescue_ff": "대원 구조", "ems_treat": "처치", "ems_transport": "이송",
	"gas_off": "가스 차단", "air_mat": "인명구조매트", "ppv": "송풍기 배연", "monitor": "방수포", "basket": "바스켓 구조",
	"triage_post": "분류소 설치", "elevator": "승강기로 이동", "exterior": "경계 방수", "approach": "진입구로", "commander_move": "지휘관 이동",
	"zone": "구역 지정", "withdraw": "철수", "declare": "지휘소 지정", "check_below": "직하층 확인", "floor": "층으로 이동",
}
const PING_MISSION := {"search": "인명검색", "attack": "화재진압", "watch": "재발화 감시"}
const PING_MOVE: Array[String] = ["vehicle_move", "commander_move", "approach", "floor"]
## 입체 화면에서 차체를 클릭했는지 볼 때 함께 확인하는 높이 (m)
const VEHICLE_PICK_HEIGHT_M := 1.0
const HYDRANT_PICK_HEIGHT_M := 0.6
const MODE_HINTS := {
	Mode.EXTERIOR: "경계 — 창·개구부·인접 건물 클릭",
	Mode.TREAT: "처치 — 구조된 환자 클릭",
	Mode.TRANSPORT: "이송 — 처치한 환자 클릭",
	Mode.WAYPOINT: "이동 — 갈 곳 클릭",
	Mode.MONITOR: "방수포 — 바깥 창·문 클릭 · 대원 있는 방 금지 (SOP 207-1.1)",
	Mode.POST: "현장지휘소 — 건물 밖 클릭 · 낙하물 반경(발화층 높이 ½) 밖 (SOP 104-1.3)",
	Mode.FORWARD: "직전대기 — 진입구 가까운 건물 밖 클릭 (SOP 103-2.1.3)",
	Mode.BASKET: "바스켓 구조 — 창가 요구조자 클릭",
	Mode.PPV: "양압배연 — 놓을 문 클릭 · 배출구 창 먼저",
	Mode.ZONE_SAFE: "안전구역 — 끌어서 사각형 (클릭 = 기본 크기)",
	Mode.ZONE_CASUALTY: "임시의료소 — 안전구역 안 클릭",
	Mode.ZONE_LINE: "진입통제선 — 두 끝 차례로 클릭",
	Mode.OBSERVE: "구조자 관찰 — 구조된 사람 클릭",
	Mode.TRIAGE_POST: "분류소 — 안전구역 안 클릭",
	Mode.VEHICLE_CONNECT: "급수 연결 — 소화전·송수구·펌프차 클릭",
	Mode.VEHICLE_MOVE: "자리 옮기기 — 갈 곳 클릭",
	Mode.FLOOR_MISSION: "임무 — 층 클릭",
	Mode.PUT_DOWN: "내려놓기 — 건물 밖 땅 클릭",
	Mode.PUT_OBSERVE: "내려놓고 관찰 — 건물 밖 땅 클릭",
	Mode.TARGET: "대상 지시 — 노란 대상 클릭",
}
## 대상 고르기 안내 끝에 붙는 취소 방법 (모든 모드 같음)
const MODE_CANCEL := "  (Esc·우클릭 취소)"
## 창가 구조대상자 아래 이 거리(칸) 안의 땅을 우클릭하면 인명구조매트
const MAT_PICK_CELLS := 6.0
## 비상용승강기 승강장에서 이 거리(칸) 안의 조만 승강기를 탄다
const ELEVATOR_PICK_CELLS := 3.0
## 놓인 관창 우클릭 판정 거리 (칸, 화면 설정)
const HOSE_PICK_CELLS := 1.5
## 요구조자·쓰러진 대원을 클릭으로 고를 때 허용 반경 (px)
const CASUALTY_PICK_PX := 20.0
## 입체 화면에서 닫힌 문 블록을 클릭했는지 볼 때 함께 확인하는 높이 (m)
const DOOR_PICK_HEIGHT_M := 0.3

var sim: SimWorld
var level := 1
var projection: ViewProjection = PlanProjection.new()
var selected: Array[int] = []
var selected_vehicles: Array[int] = []
var commander_selected := false
var mode := Mode.NONE
## 방수포 모드에서 쓸 펌프차 (R11)
var monitor_vehicle := -1
## 바스켓 구조를 맡길 굴절차 (P9)
var basket_vehicle := -1
## 지휘권 선언을 지휘소 클릭까지 미룬 답 (P4-4). 비어 있으면 지휘소 옮기기
var pending_declare: Dictionary = {}
## 설정되어 있으면 좌클릭을 선택 대신 이 함수로 넘긴다 (셀 좌표 Vector2i). 개발용 발화 모드 등에 쓴다.
var click_override := Callable()
## 설정되어 있으면 빈 곳 클릭 때 화면 위치로 맞은 층을 묻는다 (단면 보기의 아래층, R17). (world_pos) -> level
var level_picker := Callable()
## 외부 보기에서 외벽 아래의 층 (world_pos) -> level (-99 = 없음), 노란 테두리를 그릴 층 (level) -> void (P4-5)
var shell_picker := Callable()
var shell_hover := Callable()
## 함께 보이는 층과 그 화면 위치 () -> [[level, Vector2], ...] (world가 정한다, 지금 층은 Vector2.ZERO가 아닐 수도 있다)
var shown_floors := Callable()
## 빈 곳 좌클릭으로 볼 곳 (world_pos) -> Vector2i(층, 방식): 방식 0 = 같은 화면에서 그 층, 1 = 외부 보기, 2 = 외벽 층 → 그 층 내부. 층 -99 = 없음
var view_picker := Callable()
## 보이지 않는 층의 화면 위치 표시
const NOT_SHOWN := Vector2(INF, INF)

# --- 안내 흐름 (P4-5): 마우스 아래의 고를 수 있는 것 ---
var _g_entry: EntryPoints.Entry = null
var _g_floor := -99
## 마우스 아래의 볼 곳 (view_picker 결과)
var _g_view := Vector2i(-99, 0)
var _g_text := ""
var _defaults: Dictionary = {}
var _g_room := -1
var _g_events := 0


var _pressing := false
var _dragging := false
var _skip_release := false
var _press_screen := Vector2.ZERO
var _press_world := Vector2.ZERO
var _drag_rect := Rect2()
## 구역 지정 중: 안전구역 끌기 시작 칸, 진입통제선 첫 점 (-1 = 아직)
var _zone_from := Vector2(-1, -1)
## 팀 초상 줄 순서 (TeamStrip.crews) — 숫자키 1~9
var team_order: Callable
## 숫자키 두 번 누름 판정: 지난번 고른 조와 그 실제 시각(초)
var _last_group_id := -1
var _last_group_at := -1.0e9
## 고른 분대에게 지시를 내린 뒤라 진입구 안내(노란 문틀)를 감추는 중인가 — 다시 고르면 풀린다 (2026-12-22)
var _entry_guides_off := false
## 노란 진입구 우클릭 허용 거리 (칸)
const ENTRY_PICK_CELLS := 3.0
## 급수가 연결된 차 옮기기: 같은 곳(이 칸 안)을 이 시간(실제 ms) 안에 다시 우클릭하면 옮긴다 — 화면 설정값
const MOVE_CONFIRM_MS := 4000
const MOVE_CONFIRM_CELLS := 2.0
var _move_confirm: Dictionary = {}
var _zone_to := Vector2(-1, -1)
var _marker_world := Vector2.ZERO
var _marker_start_ms := -1.0
## 클릭 표시 (2026-11-27 사용자: 클릭한 곳이 표시가 나지 않아 실행됐는지 알 수 없다 — 스타크래프트·CoH 의 명령 고리):
## 지시가 나간 자리에 조여 드는 고리 + 떠오르는 짧은 글, 안 되는 곳은 빨간 X. {pos, t0, kind: order·move·bad, text, lv}
var _pings: Array[Dictionary] = []
## 무전 표시 (2026-11-27 사용자 결정 — 어느 분대가 무전했는지): 지금 무전 장면을 띄운 조. World가 넣는다 (-1 = 없음)
var radio_crew_fn := Callable()
var _radio_crew := -1
var _radio_until_ms := 0
## 장면을 닫은 뒤에도 표시가 남는 실제 시간 (ms) — 화면 설정값
const RADIO_LINGER_MS := 4000
## 머리 위 무전 칩 (2026-12-10 사용자 결정): 송신하는 동안 조장 머리 위 둥근 알약 {crew, text, color, safety, t0}. 비면 없음
var _chip: Dictionary = {}
const CHIP_H_PX := 24.0
const CHIP_FONT_PX := 14
var _noticed := false
var _in_click := false
## 마우스 아래의 우클릭 대상 (문·창·소화전·송수구·펌프차): {kind: door·window·spot·vehicle, cells/pos/vid, text, off, lv} — 옅은 노란 면 + 테두리
var _g_obj: Dictionary = {}
var _cursor_shape := Input.CURSOR_ARROW


func setup(p_sim: SimWorld) -> void:
	sim = p_sim
	if not notice.is_connected(_on_own_notice):
		notice.connect(_on_own_notice)


## 클릭 처리 중에 알림(안 되는 이유)을 띄웠다 → 클릭 표시는 빨간 X
func _on_own_notice(_text: String) -> void:
	_noticed = true


## 명령판 임무를 눌렀다: 층을 클릭할 때까지 그 임무를 들고 있는다
var mission_kind := ""


func begin_floor_mission(kind: String) -> void:
	mission_kind = kind
	begin_mode(Mode.FLOOR_MISSION)


func begin_mode(p_mode: Mode) -> void:
	mode = p_mode
	var hint: String = MODE_HINTS.get(mode, "")
	EventBus.command_mode_changed.emit(hint + MODE_CANCEL if hint != "" else "")


func cancel_mode() -> void:
	_zone_from = Vector2(-1, -1)
	casualty_after_safe = false
	if mode != Mode.NONE:
		mode = Mode.NONE
		EventBus.command_mode_changed.emit("")


## 선택한 조 중 수관을 가진 조
func crews_with_hose() -> Array[int]:
	var out: Array[int] = []
	for id in selected:
		if sim.water.held_hose(id):
			out.append(id)
	return out


## 고른 조 가운데 요구조자를 업고 있는 조 (여기 내려놓기)
func crews_carrying() -> Array[int]:
	var out: Array[int] = []
	for id in selected:
		var t := sim.rescue.carry_of(id)
		if t != null and t.carrying and t.kind == "victim" and t.lower_until < 0:
			out.append(id)
	return out


## 선택한 조 중 방수 중(또는 방수 위치로 이동 중)인 조
func crews_spraying() -> Array[int]:
	var out: Array[int] = []
	for id in crews_with_hose():
		if sim.water.held_hose(id).flowing:
			out.append(id)
	return out


## 관계인에게 걸어가는 중 (관계인 번호, -1 = 아님), 지시를 낸 틱, 그때 잡힌 길의 끝 — 길이 바뀌면(다른 이동 지시) 그만둔다.
## 지시는 다음 틱에 처리되므로 길 끝은 틱이 지난 뒤에 적는다
var _ask_walk := -1
## 이번 클릭의 표시를 땅 핑 대신 이것으로 (관계인을 눌렀을 때 — 그 사람 둘레에 표시) {pos 발 화면 좌표, h 키 px, text}
var _ping_over := {}
var _ask_walk_tick := -1
var _ask_walk_end := Vector3i(-1, -1, -1)


## 관계인에게 걸어가서 묻는다: 이미 질문 거리 안이면 바로 질문 창
func walk_to_ask(witness: int) -> void:
	var survey := sim.command.survey
	if survey.in_ask_range(witness):
		_ask_walk = -1
		witness_clicked.emit(witness)
		return
	var w = survey.witnesses[witness]
	sim.issue(CommandOrder.make("commander_move", [], 0, Vector3i(floori(w.pos.x), floori(w.pos.y), sim.command.commander.level)))
	_ask_walk = witness
	_ask_walk_tick = sim.clock.tick
	_ask_walk_end = Vector3i(-1, -1, -1)
	notice.emit("%s에게 가서 묻습니다" % w.label())


## 걸어가는 동안: 질문 거리에 들어서면 멈춰 질문 창. 다른 곳으로 가라고 했거나 멈췄는데 닿지 못했으면 그만둔다
func _step_ask_walk() -> void:
	if _ask_walk < 0 or sim == null:
		return
	var survey := sim.command.survey
	var cmdr := sim.command.commander
	if survey.in_ask_range(_ask_walk):
		var w := _ask_walk
		_ask_walk = -1
		cmdr.path.clear()
		witness_clicked.emit(w)
		return
	if sim.clock.tick <= _ask_walk_tick:
		return  # 지시가 아직 처리되지 않았다
	if _ask_walk_end.x < 0:
		if cmdr.path.is_empty():
			notice.emit("%s에게 갈 수 없습니다" % survey.witnesses[_ask_walk].label())
			_ask_walk = -1
			return
		_ask_walk_end = cmdr.path.back()
	if cmdr.path.is_empty() or cmdr.path.back() != _ask_walk_end:
		_ask_walk = -1


func _process(_delta: float) -> void:
	_step_ask_walk()
	var now_ms := Time.get_ticks_msec()
	var rc := int(radio_crew_fn.call()) if radio_crew_fn.is_valid() else -1
	if rc >= 0:
		_radio_crew = rc
		_radio_until_ms = now_ms + RADIO_LINGER_MS
	var radio_on := _radio_crew >= 0 and now_ms < _radio_until_ms
	if not _pings.is_empty() or not _g_obj.is_empty() or mode == Mode.TARGET or radio_on or _ask_walk >= 0 or not _chip.is_empty():
		queue_redraw()
	_update_cursor()
	# 합쳐져 없어진 조는 선택에서 뺀다 (분대 합치기)
	if sim != null and selected.any(func(id: int) -> bool: return not sim.units.crew_active(id)):
		var alive: Array[int] = []
		for id in selected:
			if sim.units.crew_active(id):
				alive.append(id)
		_set_selection(alive, selected_vehicles.duplicate(), commander_selected)
	# 올리면 미리 보임: 잡힐 조의 윤곽과 이름 (기획안 9-3)
	if sim != null:
		var mouse_world := _to_world(get_viewport().get_mouse_position())
		var h := -1
		var hits := crews_under(mouse_world)
		if not hits.is_empty():
			h = hits[0]
		if h != hover_crew:
			hover_crew = h
			queue_redraw()
		elif h >= 0:
			queue_redraw()
		var hc := h < 0 and sim.command.commander != null and _commander_at(mouse_world)
		if hc != hover_commander:
			hover_commander = hc
			queue_redraw()
		_update_guide(mouse_world, h)
		_watch_guide_events()


func _unhandled_input(event: InputEvent) -> void:
	if sim == null:
		return
	if event is InputEventMouseButton:
		_handle_button(event)
	elif event is InputEventMouseMotion and _zone_from.x >= 0:
		_zone_to = projection.to_cell(_to_world(event.position))
		queue_redraw()
	elif event is InputEventMouseMotion and _pressing:
		if (event.position - _press_screen).length() > DRAG_THRESHOLD_PX:
			_dragging = true
		if _dragging:
			_drag_rect = Rect2(_press_world, Vector2.ZERO).expand(_to_world(event.position))
			queue_redraw()
	elif event is InputEventKey and event.pressed and not event.echo:
		_handle_group_key(event)


func _handle_button(event: InputEventMouseButton) -> void:
	var world_pos := _to_world(event.position)
	# 대상 지정 중(명령 카드): 다른 층(직상층·직하층)을 누르면 그 층이 고른 층이 되고, 같은 클릭을 그 층에서 처리한다 —
	# 보이는 층 어디든 한 번에 지시 (2026-11-14). 화면은 제자리라 누른 자리는 그대로다.
	# 평소의 좌클릭(고르기·보기)·우클릭(지시)은 층을 바꾸지 않고 그 층에서 처리한다 (_click_select·_right_click_at, 2026-11-16)
	if event.pressed and level_picker.is_valid() and not click_override.is_valid() and mode != Mode.NONE \
			and (event.is_action_pressed("select") or event.is_action_pressed("command")):
		var picked: int = level_picker.call(world_pos)
		if picked != level:
			floor_clicked.emit(picked)
			world_pos = _to_world(event.position)
	if event.is_action_pressed("select") and click_override.is_valid():
		click_override.call(Vector2i(projection.to_cell(world_pos).floor()))
		get_viewport().set_input_as_handled()
		return
	if mode in [Mode.ZONE_SAFE, Mode.ZONE_LINE] and _zone_click(event, world_pos):
		get_viewport().set_input_as_handled()
		return
	if mode != Mode.NONE and (event.is_action_pressed("select") or event.is_action_pressed("command")):
		# 명령판 임무를 들고 진입구 문을 우클릭: 그 임무로 이 문을 통해 (좌클릭은 _complete_mode 가 같은 일을 한다)
		if mode == Mode.FLOOR_MISSION and event.is_action_pressed("command") and _entry_door_at(world_pos) != null:
			var rmark := _click_begin()
			entry_mission(_entry_door_at(world_pos), mission_kind)
			_click_end(rmark, world_pos, true)
			mission_kind = ""
			cancel_mode()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("select"):
			var mark := _click_begin()
			_complete_mode(world_pos)
			_click_end(mark, world_pos, true)
		cancel_mode()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("select"):
		if event.double_click:
			var crew_id := _crew_at(world_pos)
			if crew_id >= 0:
				var squad := sim.units.squad_of_crew(crew_id)
				var ids: Array[int] = []
				for c in squad.crews:
					ids.append(c.id)
				_set_selection(_merge(ids) if event.shift_pressed else ids, [])
			_skip_release = true
		else:
			_pressing = true
			_press_screen = event.position
			_press_world = world_pos
		get_viewport().set_input_as_handled()
	elif event.is_action_released("select") and (_pressing or _skip_release):
		if _skip_release:
			_skip_release = false
		elif _dragging:
			_box_select(event.shift_pressed)
		else:
			_click_select(world_pos, event.shift_pressed, event.position)
		_pressing = false
		_dragging = false
		queue_redraw()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("command"):
		# 우클릭 = 지시 (2026-11-16)
		var mark := _click_begin()
		_right_click_at(world_pos, event.position)
		_click_end(mark, world_pos, false)
		get_viewport().set_input_as_handled()


# --- 클릭 표시 ---

## 클릭 처리 앞: 지금까지 나간 지시 수·옛 표시 시각을 적어 둔다
func _click_begin() -> Dictionary:
	_noticed = false
	_in_click = true
	_ping_over = {}
	return {"issued": sim.issued.size(), "marker": _marker_start_ms}


## 클릭 처리 뒤: 지시가 나갔으면 그 자리에 고리 + 짧은 글, 안 나갔으면(대상 고르는 중이었거나 알림이 떴으면) 빨간 X
func _click_end(mark: Dictionary, world_pos: Vector2, expect: bool) -> void:
	_in_click = false
	var at := _marker_world if _marker_start_ms != float(mark.marker) else world_pos
	_marker_start_ms = -1.0
	# 관계인을 눌렀다: 땅이 아니라 그 사람 둘레에 표시 (2026-12-09 사용자)
	if not _ping_over.is_empty():
		_pings.append({"pos": _ping_over.pos, "h": _ping_over.h, "label": _ping_over.get("label", _ping_over.h), "t0": Time.get_ticks_msec(), "kind": "ask", "text": _ping_over.text, "lv": -99})
		_ping_over = {}
		queue_redraw()
		return
	if sim.issued.size() > int(mark.issued):
		var cmd: RefCounted = sim.issued[-1].command
		var d := _describe(cmd)
		ping(at, str(d.text), str(d.kind), int(d.lv))
	elif expect or _noticed:
		ping(world_pos, "", "bad")


## 지시 → {text 짧은 글, kind order·move, lv 층 테두리를 번쩍일 층(-99 = 없음)}
func _describe(cmd: RefCounted) -> Dictionary:
	var action := ""
	var text := ""
	var lv := -99
	if cmd is MoveCommand:
		return {"text": "", "kind": "move", "lv": -99}
	if cmd is CommandOrder:
		action = cmd.action
		if action == "floor_mission":
			text = "%s → %s" % [str(PING_MISSION.get(str(cmd.answers.get("kind", "")), "임무")), sim.building.floor_name(cmd.value)]
			lv = cmd.value
		elif action == "floor":
			text = "%s(으)로" % sim.building.floor_name(cmd.value)
			lv = cmd.value
	elif cmd is TacticalCommand or cmd is EquipmentCommand:
		action = cmd.action
	if text == "":
		text = str(PING_TEXT.get(action, ""))
	return {"text": text, "kind": "move" if action in PING_MOVE else "order", "lv": lv}


## 클릭 표시를 더한다 (world = 지도 좌표). kind: order 노랑 · move 흰색 · bad 빨간 X
func ping(world: Vector2, text := "", kind := "order", lv := -99) -> void:
	_pings.append({"pos": world, "t0": Time.get_ticks_msec(), "kind": kind, "text": text, "lv": lv})
	queue_redraw()


## 알림 자리 표시 (2026-11-27 사용자 결정 — 알림이 어디서 나왔는지): 그 자리에 종류 색 고리가 두 번 퍼지고, 짧은 글을 말풍선으로.
## pos = 칸 좌표, lv = 층. 지금 보이지 않는 층이면 그리지 않는다 (칩은 그대로 — 누르면 그 층으로 간다)
## rings = false: 같은 자리에서 이어 말하는 다음 문장 (2026-12-08 무전 말풍선) — 고리는 다시 퍼뜨리지 않는다
## 같은 자리의 앞 말풍선은 늘 바꿔 끼운다 (2026-12-10 사용자: 관계인에게 연달아 물으면 답 말풍선이 겹쳐 쌓였다)
## 관계인 자리면 말풍선 꼬리가 이름표 위를 가리킨다 (사람·이름표를 덮지 않게)
func notice_ping(pos: Vector2, lv: int, color: Color, text: String, seconds: float, rings := true) -> void:
	if projection == null:
		return
	var off := _floor_off(lv)
	if off == NOT_SHOWN:
		return
	var at := projection.to_screen(pos) + off
	_pings.assign(_pings.filter(func(p: Dictionary) -> bool: return not (str(p.kind) == "notice" and (p.pos as Vector2).is_equal_approx(at))))
	var lift := 0.0
	var w := _witness_on_cell(pos, lv)
	if w >= 0:
		lift = float(_witness_screen(w).label) + WITNESS_LABEL_PX
	_pings.append({"pos": at, "t0": Time.get_ticks_msec(), "kind": "notice", "text": text, "lv": -99,
		"color": color, "dur": seconds * 1000.0, "rings": rings, "lift": lift})
	queue_redraw()


## 그 자리(칸 좌표·층)에 선 관계인 번호, 없으면 -1
func _witness_on_cell(pos: Vector2, lv: int) -> int:
	if sim == null or lv != sim.building.levels()[0]:
		return -1
	var ws: Array = sim.command.survey.witnesses
	for i in ws.size():
		if (ws[i].pos as Vector2).distance_to(pos) < 0.6:
			return i
	return -1


func _draw_pings() -> void:
	if _pings.is_empty():
		return
	var z := get_canvas_transform().get_scale().x
	var now := Time.get_ticks_msec()
	var font := PlanStyle.font()
	var accent := SidePanelStyle.get_default().accent
	# 입체 화면에서는 고리를 바닥에 누운 타원으로
	var flat := Vector2(1.0, 0.5) if projection is IsoProjection else Vector2.ONE
	var keep: Array[Dictionary] = []
	for p in _pings:
		var age := float(now - int(p.t0))
		if age > float(p.get("dur", PING_TEXT_MS)):
			continue
		keep.append(p)
		var pos: Vector2 = p.pos
		var t := clampf(age / PING_MS, 0.0, 1.0)
		var kind := str(p.kind)
		if kind == "notice":
			_draw_notice_ping(p, age, z, flat, font)
			continue
		if kind == "ask":
			_draw_ask_ping(p, age, z, flat, font, accent)
			continue
		if kind == "bad":
			if t < 1.0:
				var s := 10.0 / z
				var col := Color(SidePanelStyle.DANGER, 1.0 - t * t)
				draw_line(pos + Vector2(-s, -s), pos + Vector2(s, s), col, 3.0 / z, true)
				draw_line(pos + Vector2(-s, s), pos + Vector2(s, -s), col, 3.0 / z, true)
				draw_arc(pos, 16.0 / z, 0.0, TAU, 24, Color(col, col.a * 0.6), 1.5 / z, true)
			continue
		var col := accent if kind == "order" else Color("e2e8f0")
		if t < 1.0:
			var e := 1.0 - pow(1.0 - t, 3.0)
			var r := lerpf(34.0, 9.0, e) / z
			var a := 1.0 - t * t
			draw_set_transform(pos, 0.0, flat)
			draw_arc(Vector2.ZERO, r, 0.0, TAU, 36, Color(col, a), 2.6 / z, true)
			draw_arc(Vector2.ZERO, r * 1.35, 0.0, TAU, 36, Color(col, a * 0.3), 1.2 / z, true)
			draw_circle(Vector2.ZERO, 4.0 / z, Color(col, a))
			# 네 방향에서 안으로 조여 드는 꺾쇠
			for k in 4:
				var d := Vector2.RIGHT.rotated(k * PI * 0.5 + PI * 0.25)
				var n := Vector2(-d.y, d.x)
				var tip := d * (r + 5.0 / z)
				draw_polyline(PackedVector2Array([tip + d * 7.0 / z + n * 5.0 / z, tip, tip + d * 7.0 / z - n * 5.0 / z]), Color(col, a), 2.2 / z, true)
			draw_set_transform(Vector2.ZERO)
		# 층 임무: 그 층 외벽선을 잠깐 번쩍 (내부 화면에서 보이는 층만)
		var lv := int(p.lv)
		if lv != -99 and age < PING_FLOOR_MS and (not shell_picker.is_valid() or int(shell_picker.call(pos)) == -99):
			var off := _floor_off(lv)
			if off != NOT_SHOWN:
				_draw_floor_box(lv, off, Color(col, 1.0 - age / PING_FLOOR_MS), 5.0 / z)
		# 짧은 글이 위로 떠오르며 사라진다
		var text := str(p.text)
		if text != "":
			var tt := age / PING_TEXT_MS
			var fs := maxi(8, roundi(18.0 / z))
			var w := 300.0 / z
			var tp := pos + Vector2(-w * 0.5, -(30.0 + 22.0 * tt) / z)
			var ta := 1.0 - tt * tt * tt
			draw_string_outline(font, tp, text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, maxi(1, roundi(3.0 / z)), Color(0.02, 0.04, 0.08, ta * 0.9))
			draw_string(font, tp, text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color(col, ta))
	_pings = keep


## 관계인을 눌렀을 때 (2026-12-09 사용자: 땅을 누른 느낌이 아니라 그 사람을 눌렀다는 표시): 발밑 고리가 조여 들고,
## 몸 둘레 네 귀퉁이 꺾쇠가 안으로 들어오며, 머리 위에 '질문'이 떠오른다
func _draw_ask_ping(p: Dictionary, age: float, z: float, flat: Vector2, font: Font, col: Color) -> void:
	var feet: Vector2 = p.pos
	var h := float(p.get("h", 60.0))
	var t := clampf(age / PING_MS, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - t, 3.0)
	var a := 1.0 - t * t
	if t < 1.0:
		draw_set_transform(feet, 0.0, flat)
		draw_arc(Vector2.ZERO, lerpf(40.0, 16.0, e) / z, 0.0, TAU, 36, Color(col, a), 2.6 / z, true)
		draw_set_transform(Vector2.ZERO)
		var half := Vector2(lerpf(34.0, 18.0, e) / z, h * 0.5 + lerpf(14.0, 4.0, e) / z)
		var c := feet - Vector2(0.0, h * 0.5)
		var arm := 9.0 / z
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var q := c + Vector2(half.x * sx, half.y * sy)
				draw_polyline(PackedVector2Array([q - Vector2(0.0, arm * sy), q, q - Vector2(arm * sx, 0.0)]), Color(col, a), 2.4 / z, true)
	var text := str(p.text)
	if text != "":
		var tt := age / PING_TEXT_MS
		var fs := maxi(8, roundi(18.0 / z))
		var w := 300.0 / z
		# 머리 위 이름표보다 위에 (이름표는 지도 크기, 이 글은 화면 크기라 이름표 높이에서 잰다)
		var tp := feet + Vector2(-w * 0.5, -float(p.get("label", h)) - WITNESS_LABEL_PX - (6.0 + 18.0 * tt) / z)
		var ta := 1.0 - tt * tt * tt
		draw_string_outline(font, tp, text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, maxi(1, roundi(3.0 / z)), Color(0.02, 0.04, 0.08, ta * 0.9))
		draw_string(font, tp, text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color(col, ta))


## 지휘관이 묻으러 가는 동안: 그 관계인 발밑에 노란 고리, 머리 위에 '?' (어디로 가는지 늘 보이게)
func _draw_ask_target(z: float, font: Font, col: Color) -> void:
	if _ask_walk < 0 or sim == null or _ask_walk >= sim.command.survey.witnesses.size():
		return
	var at := _witness_screen(_ask_walk)
	var feet: Vector2 = at.pos
	var pulse := 0.7 + 0.3 * sin(Time.get_ticks_msec() / 1000.0 * 4.0)
	var flat := Vector2(1.0, 0.5) if projection is IsoProjection else Vector2.ONE
	draw_set_transform(feet, 0.0, flat)
	draw_arc(Vector2.ZERO, 18.0 / z, 0.0, TAU, 32, Color(col, 0.9 * pulse), 2.2 / z, true)
	draw_set_transform(Vector2.ZERO)
	var fs := maxi(8, roundi(20.0 / z))
	var tp := feet + Vector2(-40.0 / z, -float(at.label) - WITNESS_LABEL_PX - 6.0 / z)
	draw_string_outline(font, tp, "?", HORIZONTAL_ALIGNMENT_CENTER, 80.0 / z, fs, maxi(1, roundi(3.0 / z)), Color(0.02, 0.04, 0.08, 0.9))
	draw_string(font, tp, "?", HORIZONTAL_ALIGNMENT_CENTER, 80.0 / z, fs, Color(col, pulse))


## 알림 자리: 종류 색 고리가 바깥으로 두 번 퍼지고(0.9초 간격), 위에 어두운 말풍선 + 종류 색 테두리 글. 끝 0.6초에 옅어진다
func _draw_notice_ping(p: Dictionary, age: float, z: float, flat: Vector2, font: Font) -> void:
	var pos: Vector2 = p.pos
	var col: Color = p.color
	var dur := float(p.dur)
	var fade := clampf((dur - age) / 600.0, 0.0, 1.0)
	draw_set_transform(pos, 0.0, flat)
	for k in (2 if bool(p.get("rings", true)) else 0):
		var t := (age - k * 900.0) / 900.0
		if t < 0.0 or t > 1.0:
			continue
		draw_arc(Vector2.ZERO, lerpf(10.0, 46.0, t) / z, 0.0, TAU, 36, Color(col, (1.0 - t) * fade), 3.0 / z, true)
	draw_circle(Vector2.ZERO, 5.0 / z, Color(col, 0.9 * fade))
	draw_set_transform(Vector2.ZERO)
	var text := str(p.text)
	if text == "":
		return
	var fs := maxi(8, roundi(15.0 / z))
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pad := Vector2(10.0, 6.0) / z
	var box := Rect2(pos + Vector2(-tw * 0.5, -(58.0 / z) - fs) - pad, Vector2(tw, fs * 1.25) + pad * 2.0)
	var lift := float(p.get("lift", 0.0))
	if lift > 0.0:
		# 꼬리 끝이 이름표 바로 위에 오게 (꼬리 10px)
		box.position.y = pos.y - lift - 10.0 / z - box.size.y
	var tail := PackedVector2Array([Vector2(pos.x - 6.0 / z, box.end.y), Vector2(pos.x + 6.0 / z, box.end.y), Vector2(pos.x, box.end.y + 10.0 / z)])
	draw_colored_polygon(tail, Color(0.04, 0.06, 0.09, 0.92 * fade))
	draw_rect(box, Color(0.04, 0.06, 0.09, 0.92 * fade))
	draw_rect(box, Color(col, fade), false, 1.6 / z)
	draw_string(font, Vector2(box.position.x + pad.x, box.position.y + pad.y + fs * 0.95), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(SidePanelStyle.TEXT, fade))


# --- 마우스 올림: 우클릭 대상 강조·커서 ---

## 마우스 아래의 우클릭 대상 (2026-11-27 사용자: 누를 수 있는 문·창문은 가져다 대면 알 수 있게 — CoH·Door Kickers 의 대상 강조).
## 분대를 골랐으면 닫힌 문·깨지 않은 창·(수관 없는 조면) 펌프차, 차량을 골랐으면 소화전·송수구·급수할 펌프차. 우클릭 처리(_issue_target_click·
## _issue_vehicle_click)와 같은 순서. 면 전체를 진하게 칠하지 않는다 — 창의 불꽃·연기 색을 읽어야 하므로 옅은 면 + 테두리
func _hover_obj(world_pos: Vector2) -> Dictionary:
	var asked := _witness_hover(world_pos)
	if not asked.is_empty():
		return asked
	var drv := _driver_hover(world_pos)
	if not drv.is_empty():
		return drv
	if sim == null or sim.view_only or not mode in [Mode.NONE, Mode.TARGET, Mode.FLOOR_MISSION] or commander_selected or (selected.is_empty() and selected_vehicles.is_empty()):
		return {}
	# 명령판 임무를 들고 있는 동안은 진입구 문만 (그 임무로 이 문을 통해 들어간다)
	if mode == Mode.FLOOR_MISSION:
		var en := _entry_door_at(world_pos)
		if en == null or _outside_crews().size() != selected.size() or get_viewport().gui_get_hovered_control() != null:
			return {}
		return {"kind": "door", "cells": en.opening.cells, "opening": en.opening, "text": _entry_tip(en), "off": Vector2.ZERO, "lv": level}
	if get_viewport().gui_get_hovered_control() != null:
		return {}
	var picked := level
	if level_picker.is_valid() and not click_override.is_valid():
		picked = level_picker.call(world_pos)
	var off := _floor_off(picked)
	if off == NOT_SHOWN:
		picked = level
		off = Vector2.ZERO
	var keep := level
	level = picked
	var out := _hover_obj_at(world_pos - off)
	level = keep
	if not out.is_empty():
		out["off"] = off
		out["lv"] = picked
	return out


## 관계인·주민 위 (2026-12-09 사용자): 지휘관을 골랐거나 아무것도 안 골랐으면 우클릭 = 지휘관이 걸어가 묻기.
## 손 커서·몸 둘레 강조·안내 글로 '누를 수 있다'를 알린다 (땅을 누르는 것과 구분)
func _witness_hover(world_pos: Vector2) -> Dictionary:
	if sim == null or sim.view_only or mode != Mode.NONE or click_override.is_valid():
		return {}
	if not commander_selected and not (selected.is_empty() and selected_vehicles.is_empty()):
		return {}
	if get_viewport().gui_get_hovered_control() != null:
		return {}
	var w := _witness_at(world_pos)
	if w < 0:
		return {}
	return {"kind": "witness", "witness": w, "off": _floor_off(sim.building.levels()[0]),
		"text": "우클릭: 지휘관이 %s에게 가서 묻기" % sim.command.survey.witnesses[w].label()}


## 운전원 위 (2026-12-10 사용자 결정): 대원·지휘관을 고르지 않았으면 노란 외곽선 — 왼쪽 클릭하면 그 차를 고른다
func _driver_hover(world_pos: Vector2) -> Dictionary:
	if sim == null or sim.view_only or mode != Mode.NONE or click_override.is_valid() or commander_selected or not selected.is_empty():
		return {}
	if get_viewport().gui_get_hovered_control() != null:
		return {}
	var vid := _driver_at(world_pos)
	if vid < 0:
		return {}
	return {"kind": "driver", "vid": vid, "off": _floor_off(sim.building.levels()[0]),
		"text": "클릭: %s 고르기 (운전원)" % sim.units.get_vehicle(vid).short_name}


## 마우스가 올라간 운전원의 차량 id (없으면 -1) — 층 그림이 그 사람 몸에 노란 외곽선을 그린다
func hovered_driver() -> int:
	if str(_g_obj.get("kind", "")) != "driver":
		return -1
	return int(_g_obj.vid)


## world_pos 아래, 차 밖에 나와 그려진 운전원의 차량 id (없으면 -1). 운전원은 지상층에 있다
func _driver_at(world_pos: Vector2) -> int:
	var off := _floor_off(sim.building.levels()[0])
	if off == NOT_SHOWN:
		return -1
	world_pos -= off
	var lift := projection.to_screen(Vector2.ZERO, projection.pick_height_m) - projection.to_screen(Vector2.ZERO, 0.0)
	var best := -1
	var best_d := projection.pick_radius_px
	for v in sim.units.vehicles:
		var at: Variant = FloorLayer.driver_spot(v.id)
		if v.away or at == null:
			continue
		var d := ((at as Vector2) + lift).distance_to(world_pos)
		if d < best_d:
			best_d = d
			best = v.id
	return best


## 마우스가 올라간 관계인 번호 (없으면 -1) — 층 그림이 그 사람 몸에 노란 외곽선을 그린다
func hovered_witness() -> int:
	if str(_g_obj.get("kind", "")) != "witness":
		return -1
	return int(_g_obj.witness)


## 관계인의 발 자리(화면)와 키(px)
func _witness_screen(w: int) -> Dictionary:
	var wt = sim.command.survey.witnesses[w]
	var off := _floor_off(sim.building.levels()[0])
	if off == NOT_SHOWN:
		off = Vector2.ZERO
	var feet := projection.to_screen(wt.pos) + off
	return {"pos": feet, "h": feet.y - (projection.to_screen(wt.pos, WITNESS_H_M) + off).y,
		"label": feet.y - (projection.to_screen(wt.pos, FloorLayer.UNIT_LABEL_M) + off).y}


## 지휘관이 관계인에게 가서 묻는다 + 이번 클릭 표시를 그 사람 둘레에
func _ask_target(w: int) -> void:
	var at := _witness_screen(w)
	_ping_over = {"pos": at.pos, "h": at.h, "label": at.label, "text": "질문"}
	walk_to_ask(w)


func _hover_obj_at(world_pos: Vector2) -> Dictionary:
	var cell_f := projection.to_cell(world_pos)
	if not selected.is_empty():
		# 관창 교대·놓인 수관 (건물 안 조도 — 호스를 따라 간다)
		var hose := _hose_target(world_pos)
		if not hose.is_empty():
			return {"kind": "spot", "pos": hose.pos, "text": hose.text}
		# 문·창·펌프차 우클릭은 고른 분대가 모두 건물 밖일 때만 (건물 안 조는 임무·무전으로 — _issue_crew_right_click)
		if _outside_crews().size() != selected.size():
			return {}
		var any := _door_at(world_pos, true)
		if any and any.kind == Opening.Kind.WINDOW:
			if not any.broken and not any.is_open:
				return {"kind": "window", "cells": any.cells, "opening": any, "text": "우클릭: 창 깨서 열기 (배연·진입구)"}
			return {}
		var door := _door_at(world_pos)
		# 진입구 문은 열려 있어도 (우클릭 = 이 문으로 임무 — 안내 글은 _update_guide 가 바꾼다)
		if door and (not door.is_open or _entry_door_at(world_pos) != null):
			return {"kind": "door", "cells": door.cells, "opening": door, "text": "우클릭: 문 개방"}
		var pump := _vehicle_at(world_pos)
		if pump >= 0 and sim.units.get_vehicle(pump).is_pump() and selected.any(func(id: int) -> bool: return sim.water.held_hose(id) == null):
			return {"kind": "vehicle", "vid": pump, "text": "우클릭: 이 펌프차에서 수관 연장"}
		return {}
	var hydrant := sim.water.hydrant_near(cell_f, 1.5)
	if hydrant < 0:
		hydrant = sim.water.hydrant_near(projection.to_cell_at(world_pos, HYDRANT_PICK_HEIGHT_M), 1.5)
	var pumps := selected_vehicles.any(func(v: int) -> bool: return sim.units.get_vehicle(v).is_pump())
	if sim.building.has_standpipe() and pumps and cell_f.distance_to(Vector2(sim.building.fdc) + Vector2(0.5, 0.5)) <= 1.5:
		return {"kind": "spot", "pos": Vector2(sim.building.fdc) + Vector2(0.5, 0.5), "text": "우클릭: 송수구 연결 (연결송수관 가압)"}
	if hydrant >= 0:
		var out := {"kind": "spot", "pos": Vector2(sim.building.hydrants[hydrant]) + Vector2(0.5, 0.5), "text": "우클릭: 소화전 점령"}
		# 차는 그 자리에 두고 수관을 깐다 (2026-12-08) — 몇 본·몇 초인지, 모자라면 빨간 글
		if not selected_vehicles.is_empty():
			var hv := sim.units.get_vehicle(selected_vehicles[0])
			_supply_tip(out, "소화전 점령", hv, sim.water.hydrant_distance(hv, hydrant), true)
		return out
	var tv := _vehicle_at(world_pos)
	if tv >= 0:
		for vid in selected_vehicles:
			var sv := sim.units.get_vehicle(vid)
			if vid != tv and sv.transfer_lpm > 0.0:
				var out := {"kind": "vehicle", "vid": tv, "text": "우클릭: 이 차에 급수"}
				_supply_tip(out, "이 차에 급수", sv, sv.pos.distance_to(sim.units.get_vehicle(tv).pos), false)
				return out
	return {}


## 급수 연결 안내 글: 흡수관 바로 결합 / 수관 n본(약 m) · 약 몇 분 몇 초 / 모자라면 빨간 글 (bad)
func _supply_tip(out: Dictionary, what: String, v: Vehicle, dist_cells: float, hydrant: bool) -> void:
	var plan: Array = sim.water.supply_plan(v, dist_cells, hydrant)
	var n := int(plan[0])
	if n < 0:
		out["text"] = "%s 못 함 — 약 %dm, 수관 %d본 모자람" % [what, int(plan[1]), -n]
		out["bad"] = true
		return
	var s := roundi(sim.water.supply_seconds(v, dist_cells, hydrant))
	var how := "흡수관 바로 결합" if n == 0 else "수관 %d본(약 %dm) 전개" % [n, int(plan[1])]
	out["text"] = "우클릭: %s — %s, 약 %s" % [what, how, ("%d분 %d초" % [floori(s / 60.0), s % 60]) if s >= 60 else "%d초" % s]


## 대상 지시(Mode.TARGET) 중: 지금 층에서 누를 수 있는 것을 모두 옅은 노랑으로 — 닫힌 문·깨지 않은 창·(수관 없는 조면) 펌프차·
## 발견된 요구조자·쓰러진 대원. 마우스를 올린 것은 _draw_hover_obj 가 더 진하게
func _draw_targets(z: float, gold: Color) -> void:
	if mode != Mode.TARGET or sim == null or selected.is_empty():
		return
	var off := _floor_off(level)
	if off == NOT_SHOWN:
		return
	var col := Color(gold, 0.9)
	for o: Opening in sim.fire.openings:
		if o.level != level or o.kind in [Opening.Kind.STAIR, Opening.Kind.PASSAGE]:
			continue
		var is_window := o.kind == Opening.Kind.WINDOW
		if (is_window and (o.broken or o.is_open)) or (not is_window and o.is_open):
			continue
		_draw_opening_frame(o, off, gold, 0.16, 0.9, 1.2 / z)
	if selected.any(func(id: int) -> bool: return sim.water.held_hose(id) == null):
		var goff := _floor_off(sim.building.levels()[0])
		for v in sim.units.vehicles:
			if v.away or not v.is_pump() or goff == NOT_SHOWN:
				continue
			var pts := PackedVector2Array()
			for corner: Vector2 in v.footprint():
				pts.append(projection.to_screen(corner, 0.0) + goff)
				pts.append(projection.to_screen(corner, v.height_m) + goff)
			_draw_hull(pts, Color(gold, 0.1), col, 1.2 / z)
	for v in sim.rescue.victims:
		if v.discovered and v.level == level and v.alive() and v.carried_by < 0:
			draw_arc(projection.to_screen(v.pos, 0.2) + off, 13.0 / z, 0.0, TAU, 20, col, 1.6 / z, true)
	for ff in sim.units.firefighters:
		if ff.incapacitated and ff.level == level:
			draw_arc(projection.to_screen(ff.pos, 0.2) + off, 13.0 / z, 0.0, TAU, 20, col, 1.6 / z, true)


## 문·창 강조: 보이는 벽면에 붙은 얇은 틀 + 옅은 면. 창은 창턱~창 위 높이에 가운데 문살, 문은 바닥~문 위 높이에 손잡이 점
## 문·창 테두리 (2026-12-22 사용자: 문과 모양이 다른 납작한 사각형이고, 안을 칠해 문 여는 대원이 가려진다):
## 문틀 크기 그대로 벽 두께가 있는 입체 상자의 외곽선 (화면에서 육각형). 안쪽은 fill_a 만큼만 — 0이면 선만.
## 벽 두께: 바깥과 닿은 문·창은 한 칸(바깥벽), 실내 문은 1/3 칸 (FloorLayer 실내 벽 두께)
func _draw_opening_frame(o: Opening, off: Vector2, col: Color, fill_a: float, line_a: float, width: float) -> void:
	var ab := FloorLayer.opening_span(sim.building, o)
	var is_window := o.kind == Opening.Kind.WINDOW
	var lo := FloorLayer.WINDOW_SILL_M if is_window else 0.0
	var hi := FloorLayer.WINDOW_TOP_M if is_window else FloorLayer.DOOR_TOP_M
	var along: Vector2 = (ab[1] - ab[0])
	if along.length_squared() < 0.0001:
		return
	var outer := o.room_a == Opening.OUTSIDE or o.room_b == Opening.OUTSIDE
	var half := (0.5 if outer else 1.0 / 6.0)
	var n := along.normalized().orthogonal() * half
	var pts := PackedVector2Array()
	for base: Vector2 in [ab[0] + n, ab[1] + n, ab[1] - n, ab[0] - n]:
		pts.append(projection.to_screen(base, lo) + off)
		pts.append(projection.to_screen(base, hi) + off)
	var hull := Geometry2D.convex_hull(pts)
	if hull.size() < 4:
		return
	if fill_a > 0.005:
		draw_colored_polygon(hull.slice(0, hull.size() - 1), Color(col, fill_a))
	# 그림자 선 + 노란 선 (어두운 바탕·밝은 벽 어디서나 보이게)
	draw_polyline(hull, Color(0.05, 0.05, 0.03, line_a * 0.55), width + 2.0, true)
	draw_polyline(hull, Color(col, line_a), width, true)
	# 앞면 문틀 세로 선 (안쪽 모서리) — 상자로 읽히게
	var front := n if (projection.to_screen(ab[0] + n, 0.0).y > projection.to_screen(ab[0] - n, 0.0).y) else -n
	for base: Vector2 in [ab[0] + front, ab[1] + front]:
		draw_line(projection.to_screen(base, lo) + off, projection.to_screen(base, hi) + off, Color(col, line_a * 0.7), width * 0.8, true)



func _draw_hull(pts: PackedVector2Array, fill: Color, line: Color, width: float) -> void:
	if pts.size() < 3:
		return
	var hull := Geometry2D.convex_hull(pts)
	if hull.size() < 4:
		return
	draw_colored_polygon(hull.slice(0, hull.size() - 1), fill)
	draw_polyline(hull, line, width, true)


func _draw_hover_obj(z: float, font: Font, gold: Color) -> void:
	if _g_obj.is_empty():
		return
	var off: Vector2 = _g_obj.get("off", Vector2.ZERO)
	var pts := PackedVector2Array()
	var fill := 0.35
	var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() / 1000.0 * 4.0)
	# 할 수 없는 대상(수관이 모자람 등)은 빨갛게
	if bool(_g_obj.get("bad", false)):
		gold = SidePanelStyle.DANGER
	match str(_g_obj.kind):
		"door", "window":
			# 문·창은 상자가 아니라 보이는 벽면에 얇은 틀로 (2026-12-08 사용자: 칸 전체 상자라 창이 두껍고 창 같지 않았다)
			if _g_obj.get("opening") is Opening:
				_draw_opening_frame(_g_obj.opening, off, gold, 0.0 if sim.doors.task_of(_g_obj.opening) != null else 0.12 * pulse, 1.0, 2.2 / z)
		"vehicle":
			var v := sim.units.get_vehicle(int(_g_obj.vid))
			fill = 0.18
			for corner: Vector2 in v.footprint():
				pts.append(projection.to_screen(corner, 0.0) + off)
				pts.append(projection.to_screen(corner, v.height_m) + off)
		"witness":
			# 사람 몸 외곽선은 층 그림이 그린다 (2026-12-10 사용자: 노란 원통 대신 캐릭터 외곽 표시 — FloorLayer._draw_witness_hover).
			# 여기서는 발밑에 옅은 고리만
			var wt = sim.command.survey.witnesses[int(_g_obj.witness)]
			var flat := Vector2(1.0, 0.5) if projection is IsoProjection else Vector2.ONE
			draw_set_transform(projection.to_screen(wt.pos, 0.0) + off, 0.0, flat)
			draw_arc(Vector2.ZERO, 16.0 / z, 0.0, TAU, 32, Color(gold, 0.85 * pulse), 2.0 / z, true)
			draw_set_transform(Vector2.ZERO)
		"spot":
			var c: Vector2 = _g_obj.pos
			for k in 12:
				var d := Vector2.RIGHT.rotated(k * TAU / 12.0) * 0.9
				pts.append(projection.to_screen(c + d, 0.0) + off)
				pts.append(projection.to_screen(c + d, 1.0) + off)
	if pts.size() >= 3:
		var hull := Geometry2D.convex_hull(pts)
		if hull.size() >= 4:
			draw_colored_polygon(hull.slice(0, hull.size() - 1), Color(gold, fill * pulse))
			draw_polyline(hull, Color(gold, 0.95), 1.6 / z, true)
	var mouse := _to_world(get_viewport().get_mouse_position())
	var fs := maxi(8, roundi(17.0 / z))
	var tp := mouse + Vector2(18, -14) / z
	# 대상 지시 중에는 좌클릭이 지시다
	var tip := str(_g_obj.text).replace("우클릭", "클릭") if mode == Mode.TARGET else str(_g_obj.text)
	var tw := font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	# 글 뒤에 어두운 판 (벽·불꽃 위에서도 읽히게)
	draw_rect(Rect2(tp + Vector2(-6.0 / z, -fs * 1.05), Vector2(tw + 12.0 / z, fs * 1.45)), Color(0.02, 0.04, 0.08, 0.78))
	draw_string(font, tp, tip, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(gold.lightened(0.35), 1.0))


## 커서 모양 (스타크래프트·CoH): 대상을 고르는 중 = 십자, 누를 수 있는 것 위 = 손, 그 밖 = 화살표
func _update_cursor() -> void:
	var shape := Input.CURSOR_ARROW
	if sim != null and get_viewport().gui_get_hovered_control() == null:
		if mode != Mode.NONE or click_override.is_valid():
			shape = Input.CURSOR_CROSS
		elif hover_crew >= 0 or hover_commander or not _g_obj.is_empty() or _g_entry != null or _g_floor != -99 or _g_view.x != -99 or _g_room >= 0:
			shape = Input.CURSOR_POINTING_HAND
	if shape != _cursor_shape:
		_cursor_shape = shape
		Input.set_default_cursor_shape(shape)


## 숫자키 1~9: 팀 초상 줄 순서의 조를 고른다 (P10-1). 질문 카드가 떠 있으면 1~4는 카드가 먼저 받는다.
## (2026-12-18 묶음 3, 스타크래프트 관례) 같은 숫자를 group_double_tap_s 안에 두 번 누르면 화면이 그 조로 간다(group_jump),
## Shift+숫자는 지금 고른 조에 더한다 (이미 있으면 뺀다)
func _handle_group_key(event: InputEventKey) -> void:
	if event.keycode < KEY_1 or event.keycode > KEY_9 or event.ctrl_pressed or not team_order.is_valid():
		return
	var order: Array = team_order.call()
	var n := event.keycode - KEY_1
	if n < order.size():
		var id := int(order[n])
		if event.shift_pressed:
			var ids: Array[int] = selected.duplicate()
			if id in ids:
				ids.erase(id)
			else:
				ids.append(id)
			_set_selection(ids, [] as Array[int])
		else:
			var now := Time.get_ticks_msec() / 1000.0
			if id == _last_group_id and now - _last_group_at <= _view_params().group_double_tap_s:
				group_jump.emit(id)
			_set_selection([id] as Array[int], [] as Array[int])
			_last_group_id = id
			_last_group_at = now
	get_viewport().set_input_as_handled()


func _click_select(world_pos: Vector2, add: bool, screen_pos := Vector2(-1, -1)) -> void:
	if not add and _commander_at(world_pos):
		# (2026-11-26 사용자 결정: 두 번 클릭하는 편성 둥근 버튼은 없앴다 — 편성은 명령판 Z X C V)
		_set_selection([], [], true)
		return
	var witness := _witness_at(world_pos)
	if not add and witness >= 0:
		# 왼쪽 클릭으로는 묻지 않는다 (2026-12-09 사용자: 우클릭으로) — 어떻게 묻는지만 알린다
		notice.emit("%s — 우클릭하면 지휘관이 가서 묻습니다" % sim.command.survey.witnesses[witness].label())
		return
	var crew_id := _crew_at(world_pos)
	# 운전원을 누르면 그 차 (2026-12-10 사용자 결정 — 차에 가려진 운전원도)
	var vehicle_id := -1 if crew_id >= 0 else _driver_at(world_pos)
	if crew_id < 0 and vehicle_id < 0:
		vehicle_id = _vehicle_at(world_pos)
	if crew_id < 0 and vehicle_id < 0:
		# 빈 곳: 볼 곳(외벽 층·바깥 땅·다른 층)이면 보기만 바꾼다 — 선택은 그대로 (2026-11-16)
		if not add and _view_click(world_pos):
			return
		if not add:
			_set_selection([], [])
		return
	if not add:
		if crew_id >= 0:
			# 고르기만 한다 — 지시는 우클릭이나 명령 카드로 (2026-11-16)
			_set_selection([crew_id], [])
		else:
			_set_selection([], [vehicle_id])
		return
	var crews := selected.duplicate()
	var vehicles := selected_vehicles.duplicate()
	_toggle(crews if crew_id >= 0 else vehicles, crew_id if crew_id >= 0 else vehicle_id)
	_set_selection(crews, vehicles)


## 범위 안의 조를 고른다. 조가 하나도 없으면 범위 안의 차량을, 차량도 없으면 현장지휘관을 고른다
## (지휘관 이동은 대원 이동과 다른 명령이라 조·차량과 섞어 고르지 않는다).
func _box_select(add: bool) -> void:
	var ids: Array[int] = []
	var offs := _floor_offsets()
	for c in sim.units.crews:
		if c.solo:
			continue
		for ff in c.members():
			if offs.has(ff.level) and not ff.aboard and _drag_rect.has_point(projection.to_screen(ff.pos) + (offs[ff.level] as Vector2)):
				ids.append(c.id)
				break
	var vehicles: Array[int] = []
	var ground: int = sim.building.levels()[0]
	if ids.is_empty() and offs.has(ground):
		for v in sim.units.vehicles:
			if not v.away and _drag_rect.has_point(projection.to_screen(v.pos) + (offs[ground] as Vector2)):
				vehicles.append(v.id)
	if ids.is_empty() and vehicles.is_empty() and not add:
		var c := sim.command.commander
		if offs.has(c.level) and _drag_rect.has_point(projection.to_screen(c.pos) + (offs[c.level] as Vector2)):
			_set_selection([], [], true)
			return
	if add:
		_set_selection(_merge(ids), _merge_vehicles(vehicles))
	else:
		_set_selection(ids, vehicles)


## 우클릭 = 지시. 내부 화면에서 함께 보이는 다른 층(아래층 바깥 땅 등)을 누르면 화면은 그대로 두고 그 층에서 처리한다
func _right_click_at(world_pos: Vector2, screen_pos := Vector2(-1, -1)) -> void:
	var picked := level
	if level_picker.is_valid() and not click_override.is_valid():
		picked = level_picker.call(world_pos)
	var off := _floor_off(picked)
	if picked == level or off == NOT_SHOWN:
		_issue_right_click(world_pos, screen_pos)
		return
	var keep := level
	var t0 := _marker_start_ms
	level = picked
	_issue_right_click(world_pos - off, screen_pos)
	level = keep
	if _marker_start_ms != t0:
		_marker_world += off


func _issue_right_click(world_pos: Vector2, screen_pos := Vector2(-1, -1)) -> void:
	var cell_f := projection.to_cell(world_pos)
	var cell := Vector2i(cell_f.floor())
	var marker_cell := Vector2(cell) + Vector2(0.5, 0.5)
	if not selected_vehicles.is_empty() and not commander_selected:
		_issue_vehicle_click(world_pos)
		return
	# 분대를 고른 채 우클릭: 누른 곳에 따라 지시 (2026-11-16). 시킬 일이 없는 곳이면 알림만 (지휘관은 움직이지 않는다)
	if not commander_selected and not selected.is_empty():
		if not _issue_crew_right_click(world_pos, screen_pos):
			notice.emit("시킬 일 없음 — 층·노란 진입구·바깥 땅 우클릭")
		else:
			# 지시를 내렸으면 고를 수 있는 진입구 안내는 감춘다 (2026-12-22 사용자 결정 — 다시 고르면 다시 보인다)
			_entry_guides_off = true
		return
	# 아무것도 안 골랐으면 우클릭은 아무 일도 하지 않는다 — 고른 것만 움직인다 (2026-11-16 사용자 결정: 헷갈리지 않게)
	if not commander_selected:
		# 아무것도 안 골랐어도 관계인 우클릭은 지휘관이 가서 묻는다 (묻는 사람은 지휘관뿐 — 2026-12-09 사용자)
		var asked := _witness_at(world_pos)
		if asked >= 0:
			_ask_target(asked)
			return
		notice.emit("고른 대상 없음 — 지휘관 이동은 지휘관(`) 먼저")
		return
	# 지휘관을 고른 채 관계인 우클릭 = 걸어가서 묻기 (2026-11-26 사용자 결정): 질문 거리 안에 들어서면 멈춰 질문 창을 연다
	var witness := _witness_at(world_pos)
	if witness >= 0:
		_ask_target(witness)
		return
	# 지휘관을 고른 채 땅 우클릭 = 현장지휘관 이동
	_ask_walk = -1
	sim.issue(CommandOrder.make("commander_move", [], 0, Vector3i(cell.x, cell.y, level)))
	_marker_world = projection.to_screen(marker_cell)
	_marker_start_ms = Time.get_ticks_msec()


## 고른 차량에게: 소화전·송수구·펌프차를 누르면 연결, 아니면 그곳으로 이동 (우클릭·명령 카드 급수 연결)
func _issue_vehicle_click(world_pos: Vector2) -> void:
	var cell_f := projection.to_cell(world_pos)
	var cell := Vector2i(cell_f.floor())
	var hydrant := sim.water.hydrant_near(cell_f, 1.5)
	if hydrant < 0:
		# 입체 화면에서 소화전 기둥 윗부분을 누른 경우
		hydrant = sim.water.hydrant_near(projection.to_cell_at(world_pos, HYDRANT_PICK_HEIGHT_M), 1.5)
	var target_vehicle := _vehicle_at(world_pos)
	var on_fdc := sim.building.has_standpipe() and cell_f.distance_to(Vector2(sim.building.fdc) + Vector2(0.5, 0.5)) <= 1.5
	for vid in selected_vehicles:
		var v := sim.units.get_vehicle(vid)
		if on_fdc and v.is_pump():
			sim.issue(EquipmentCommand.make("fdc", [], vid))
		elif hydrant >= 0:
			sim.issue(EquipmentCommand.make("hydrant", [], vid, hydrant))
		elif target_vehicle >= 0 and target_vehicle != vid and _supply_pair(v, sim.units.get_vehicle(target_vehicle)) != "":
			# 다른 차 우클릭 = 급수 연결 — 차는 그 자리에 두고 운전원이 수관을 깐다 (2026-12-22 사용자 결정, 이동은 땅 우클릭).
			# 물은 늘 고른 차 → 누른 차 (2026-12-22 사용자 결정)
			var t := sim.units.get_vehicle(target_vehicle)
			match _supply_pair(v, t):
				"supply":
					sim.issue(EquipmentCommand.make("supply", [], vid, target_vehicle))
				"relay":
					sim.issue(EquipmentCommand.make("relay", [], vid, target_vehicle))
		elif _confirm_move(vid, cell):
			sim.issue(EquipmentCommand.make("vehicle_move", [], vid, -1, Vector3i(cell.x, cell.y, 1)))
	_marker_world = projection.to_screen(Vector2(cell) + Vector2(0.5, 0.5))
	_marker_start_ms = Time.get_ticks_msec()


## 고른 차 v 가 차 t 를 우클릭했을 때의 급수 연결 ("" = 연결할 수 없는 짝 — 그 차 쪽으로 이동):
## 물은 늘 고른 차 v → 누른 차 t (2026-12-22 사용자 결정). supply = v(물탱크차) → t(펌프차·물탱크차), relay = v(펌프차) → t(펌프차·물탱크차)
static func _supply_pair(v: Vehicle, t: Vehicle) -> String:
	if v == null or t == null or not (t.is_pump() or t.tank_capacity > 0.0):
		return ""
	if v.transfer_lpm > 0.0:
		return "supply"
	if v.is_pump() and v.relay_lpm > 0.0 and (t.is_pump() or t.tank_capacity > 0.0):
		return "relay"
	return ""


## 급수가 연결된 차를 옮기려 한다 (2026-12-08 사용자: 차를 옮기면 급수가 끊긴다 — 구분해 판단하게): 첫 우클릭은 무엇이 끊기는지
## 알리기만 하고, 같은 곳을 MOVE_CONFIRM_MS 안에 다시 우클릭하면 옮긴다 (틀린 판단도 수행되지만 결과는 알고 한다).
## 방수 중인 수관이 달린 펌프차는 묻지 않는다 — 시뮬레이션이 움직이지 않게 막고 알린다. 지금 옮겨도 되면 true
func _confirm_move(vid: int, cell: Vector2i) -> bool:
	var cut: PackedStringArray = sim.water.links_broken_by_move(vid)
	if cut.is_empty() or not sim.water.hoses_of_vehicle(vid).is_empty():
		return true
	var now := Time.get_ticks_msec()
	if _move_confirm.get("vid", -1) == vid and now - int(_move_confirm.get("ms", 0)) <= MOVE_CONFIRM_MS \
			and Vector2(cell).distance_to(Vector2(_move_confirm.get("cell", Vector2i(-99, -99)))) <= MOVE_CONFIRM_CELLS:
		_move_confirm = {}
		return true
	_move_confirm = {"vid": vid, "cell": cell, "ms": now}
	var v := sim.units.get_vehicle(vid)
	notice.emit("%s을(를) 옮기면 %s 끊김 — 다시 우클릭 = 옮기기" % [v.display_name(sim.units.squads[v.squad_id].name), ", ".join(cut)])
	return false


## 고른 분대 우클릭 (2026-11-16): 지시했으면 true, 시킬 일이 없는 곳이면 false
##   밖의 분대 → 대상 작업·노란 진입구 → 층(외벽 층·내부 화면의 그 층 아무 곳): 지시 창 (임무 + 진입구)
##   → 바깥 땅(밖의 분대는 이동, 건물 안 분대는 철수 — 가까운 출구로 나와 그 자리로, 2026-12-09).
##   문 앞 목록·계단 클릭은 없앴다 (2026-11-17) — 문 처리·계단은 대원이 질문 카드로 묻는다
func _issue_crew_right_click(world_pos: Vector2, screen_pos := Vector2(-1, -1)) -> bool:
	var cell_f := projection.to_cell(world_pos)
	var cell := Vector2i(cell_f.floor())
	# 아직 차에 탄 분대 (아래 팀 초상으로 고른 경우): 내린 뒤에 지시한다
	if selected.all(func(id: int) -> bool: return sim.units.get_crew(id) != null and sim.units.get_crew(id).leader.aboard):
		notice.emit("아직 차에 타고 있습니다 — 내린 뒤 지시하세요")
		return true
	# 다른 조의 관창수(쏘는 관창) = 관창 교대, 놓인 관창 = 이어받기(불이 꺼졌으면 회수) — 2026-12-11 사용자 결정
	if _issue_hose_click(world_pos):
		return true
	var all_out := _outside_crews().size() == selected.size()
	if all_out and _issue_target_click(world_pos):
		return true
	var band := int(shell_picker.call(world_pos)) if shell_picker.is_valid() else -99
	if band != -99:
		return order_floor(band, screen_pos)
	# 내부 화면: 그 층의 건물 안 어디를 눌러도 그 층 임무 (방 단위 지시는 없다 — 2026-11-16 사용자 결정)
	if sim.command.interior.indoor(level, cell_f):
		return order_floor(level, screen_pos)
	# 바깥 땅 → 분대 이동 (보이는 곳은 직접). 건물 안 조는 철수: 저마다 가까운 출구로 나와 그 자리로 모인다
	# (2026-12-09 사용자 결정 — RTS의 '바깥 땅 우클릭 = 그리로'. F 철수와 같은 철수 무전·기록)
	if level == sim.building.levels()[0] and sim.building.cell(level, cell.x, cell.y) in BuildingData.OUTDOOR:
		var goal := sim.pathfinder.nearest_walkable(level, cell)
		if goal == Pathfinder.NO_CELL:
			return false
		var at := Vector3i(goal.x, goal.y, level)
		var outside := _outside_crews()
		var inside: Array[int] = []
		for id in selected:
			if not id in outside:
				inside.append(id)
		if not inside.is_empty() and not _confirm_withdraw(inside, goal):
			return true
		if not inside.is_empty():
			sim.issue(TacticalCommand.make("withdraw", inside, at))
		if not outside.is_empty():
			sim.issue(MoveCommand.new(outside, at))
		_mark(Vector2(goal) + Vector2(0.5, 0.5))
		return true
	return false


## 누른 곳이 관창 교대·놓인 수관 대상이면 {kind: "relieve"·"take"·"recover", crew(넘겨줄 조)·hose_id, pos(칸), text}. 아니면 {}.
## 시킬 조 = 고른 조 중 깔린 수관을 들고 있지 않은 첫 조
func _hose_target(world_pos: Vector2) -> Dictionary:
	if sim == null or sim.water == null or _hose_free() < 0:
		return {}
	# 마우스 올림마다 부르므로 고르기 돌림(_crew_at)은 쓰지 않는다
	for other in crews_under(world_pos):
		if other in selected:
			continue
		var h := sim.water.held_hose(other)
		if h != null and sim.water.laid(h):
			var oc := sim.units.get_crew(other)
			return {"kind": "relieve", "crew": other, "pos": oc.leader.pos,
				"text": "우클릭: 관창 교대 — %s 넘겨받기 (넘겨준 조는 밖으로)" % sim.units.crew_name(oc)}
	var cell_f := projection.to_cell(world_pos)
	var best: HoseLine = null
	var best_d := HOSE_PICK_CELLS
	for h in sim.water.dropped_hoses():
		var e := h.points[-1]
		var d := cell_f.distance_to(Vector2(e.x, e.y) + Vector2(0.5, 0.5))
		if e.z == level and d <= best_d:
			best_d = d
			best = h
	if best == null:
		return {}
	var end := Vector2(best.points[-1].x, best.points[-1].y) + Vector2(0.5, 0.5)
	if sim.water.fire_burning():
		return {"kind": "take", "hose_id": best.id, "pos": end, "text": "우클릭: 놓인 관창 이어받기 → 이 층 화점 진압"}
	return {"kind": "recover", "hose_id": best.id, "pos": end, "text": "우클릭: 수관 회수 → 거두며 펌프차로"}


## 고른 조 중 깔린 수관을 들고 있지 않은 첫 조 (-1 = 없음)
func _hose_free() -> int:
	for id in selected:
		var h := sim.water.held_hose(id)
		if h == null or not sim.water.laid(h):
			return id
	return -1


## 관창 교대·놓인 수관 우클릭을 처리했으면 true
func _issue_hose_click(world_pos: Vector2) -> bool:
	var t := _hose_target(world_pos)
	if t.is_empty():
		return false
	var ids: Array[int] = [_hose_free()]
	match str(t.kind):
		"relieve":
			sim.issue(TacticalCommand.make("relieve", ids, Vector3i.ZERO, Vector3i(-1, -1, -1), {"from": int(t.crew)}))
		"take":
			sim.issue(TacticalCommand.make("take_hose", ids, Vector3i.ZERO, Vector3i(-1, -1, -1), {"hose_id": int(t.hose_id)}))
		"recover":
			sim.issue(TacticalCommand.make("take_hose", ids, Vector3i.ZERO, Vector3i(-1, -1, -1), {"hose_id": int(t.hose_id), "recover": true}))
	_mark(t.pos)
	return true


## 건물 안 조를 바깥 우클릭으로 철수시키려 한다: 방수 중이거나 요구조자·대원을 옮기는 조가 있으면 첫 우클릭은 알리기만 하고,
## 같은 곳을 MOVE_CONFIRM_MS 안에 다시 우클릭하면 철수한다 (차량 이동 확인과 같은 방식 — 실수로 빼지 않게). 지금 철수해도 되면 true
func _confirm_withdraw(inside: Array[int], cell: Vector2i) -> bool:
	var busy := PackedStringArray()
	for id in inside:
		var c := sim.units.get_crew(id)
		var h := sim.water.held_hose(id)
		if h != null and h.flowing:
			busy.append("%s 방수 중" % sim.units.crew_name(c))
		elif sim.rescue.task_of_crew(id) is RescueSystem.CarryTask:
			busy.append("%s 구조 중" % sim.units.crew_name(c))
	if busy.is_empty():
		return true
	var now := Time.get_ticks_msec()
	if _move_confirm.get("withdraw", false) and now - int(_move_confirm.get("ms", 0)) <= MOVE_CONFIRM_MS \
			and Vector2(cell).distance_to(Vector2(_move_confirm.get("cell", Vector2i(-99, -99)))) <= MOVE_CONFIRM_CELLS:
		_move_confirm = {}
		return true
	_move_confirm = {"withdraw": true, "cell": cell, "ms": now}
	notice.emit("%s — 철수시키려면 같은 곳을 한 번 더 우클릭" % ", ".join(busy))
	return false


## 명령판 임무의 층을 골랐다: 고른 분대 중 건물 안 임무가 있는 분대에게 (차에 탄 분대는 빼고)
func _issue_floor_mission(lv: int) -> void:
	var ids: Array[int] = []
	for id in selected:
		var c := sim.units.get_crew(id)
		if c and not c.leader.aboard and default_kind(id) != "":
			ids.append(id)
	if ids.is_empty():
		notice.emit("임무 줄 분대 없음 (차 안이거나 구급대)")
		return
	floor_mission.emit(mission_kind, ids, lv)
	mission_kind = ""


## 고른 분대에게 그 층의 기본 임무를 바로 준다 (진압대 = 화재진압, 구조대 = 인명검색 — 다른 임무는 명령판에서).
## 층 막대 우클릭도 이리로 온다. 명령판 임무를 들고 있으면 그 임무로. 건물 안 임무가 없는 대원(구급대)만 골랐으면 알림만. 처리했으면 true
func order_floor(lv: int, screen_pos := Vector2(-1, -1)) -> bool:
	# 층 막대·외벽 띠에서 부른 경우(지도 클릭 처리 밖)에도 클릭 표시
	if not _in_click and sim != null:
		var mark := _click_begin()
		var done := order_floor(lv, screen_pos)
		_click_end(mark, _to_world(get_viewport().get_mouse_position()), false)
		return done
	if sim != null and mode == Mode.FLOOR_MISSION and not selected.is_empty():
		_issue_floor_mission(lv)
		cancel_mode()
		return true
	if sim == null or mode != Mode.NONE or commander_selected or selected.is_empty() or sim.view_only:
		return false
	var ids: Array[int] = []
	var riding := 0
	for id in selected:
		var c := sim.units.get_crew(id)
		if c and c.leader.aboard:
			riding += 1
			continue
		if default_kind(id) != "":
			ids.append(id)
	if ids.is_empty():
		notice.emit("아직 차 안 — 내린 뒤 지시 (출동 중이면 '도착 후 임무')" if riding > 0 \
			else "구급대는 건물 안 임무 없음 — 명령 칸으로")
		return true
	floor_order.emit(ids, lv, screen_pos)
	return true


## 초진 보고 뒤 그 층에 보이는 불이 없으면: 처음 잔불정리할 방의 칸 (탄 자리가 있고 아직 잔불정리하지 않은 방 중
## 고른 첫 분대에서 가까운 곳 — 그 뒤는 RekindleSystem이 그 층을 차례로 잇는다). 없으면 (-1, -1, -1).
## 화재진압이 그 층에서 잔불정리로 바뀐다 (기획안 9-1)
func overhaul_target(lv: int) -> Vector3i:
	var from := Vector2(sim.building.footprint(lv).get_center())
	if not selected.is_empty():
		from = sim.units.get_crew(selected[0]).leader.pos
	return sim.floor_overhaul_target(lv, from)


## 그 조의 우클릭 기본 임무 ("attack"·"search", 없으면 "")
func default_kind(crew_id: int) -> String:
	if _defaults.is_empty():
		_defaults = CommandCard.load_default_missions()
	var c := sim.units.get_crew(crew_id)
	if c == null or sim.ems.is_ems_crew(crew_id):
		return ""
	return str(_defaults.get(sim.units.squads[c.squad_id].type, ""))




## 마우스 아래 문이 진입구이면 그 진입구 (지금 층만), 아니면 null
func _entry_door_at(world_pos: Vector2) -> EntryPoints.Entry:
	if sim.entries == null:
		return null
	var door := _door_at(world_pos)
	if door == null:
		return null
	for en: EntryPoints.Entry in sim.entries.list:
		if en.opening == door:
			return en
	return null


## 진입구 문 임무의 층: 신고·상황실이 알려 준 발화층 (보고된 정보만 — 원칙 7). 그 층이 없으면 문이 있는 층
func entry_mission_level(entry: EntryPoints.Entry) -> int:
	var lv := sim.fire_floor_reported()
	return lv if sim.building.has_level(lv) else entry.level


## 고른 분대를 이 진입구로 들여보내 층 임무를 준다 (명령판에서 임무를 골라 두었으면 그 임무, 아니면 분대의 기본 임무).
## 줄 수 있는 분대가 없으면 false
func entry_mission(entry: EntryPoints.Entry, kind := "") -> bool:
	var groups := _entry_groups(kind)
	if groups.is_empty():
		return false
	var lv := entry_mission_level(entry)
	var parts := PackedStringArray()
	for k: String in groups:
		sim.issue(CommandOrder.make("floor_mission", groups[k], lv, Vector3i.ZERO, {"kind": k, "entry": entry.index}))
		var names := PackedStringArray()
		for id: int in groups[k]:
			names.append(sim.units.crew_name(sim.units.get_crew(id)))
		parts.append("%s %s" % [" · ".join(names), PING_MISSION.get(k, k)])
	notice.emit("%s — %s 진입해 %s (문을 열고%s 진입 허가를 묻습니다)" % [", ".join(parts), InteriorOrders._with_ro(entry.name), sim.building.floor_name(lv),
		" — 잠겼으면 파괴 허가부터 —" if entry.opening.locked and not entry.opening.is_open else ""])
	return true


## 문만 연다 (대상 지시 → 바깥 출입문, 2026-12-09): 가서 열고(잠겼으면 파괴 허가를 묻고) 입구에서 대기
func open_door_only(entry: EntryPoints.Entry) -> void:
	sim.issue(CommandOrder.make("approach", selected.duplicate(), entry.index, Vector3i.ZERO, {"open_only": true}))
	_marker_world = projection.to_screen(Vector2(entry.outside.x, entry.outside.y) + Vector2(0.5, 0.5))
	_marker_start_ms = Time.get_ticks_msec()
	notice.emit("%s 문 개방 — 열고 입구에서 대기%s" % [entry.name, " (잠김: 파괴 허가를 묻습니다)" if entry.opening.locked else ""])


## 진입구 임무를 받을 분대를 임무별로 {kind: [조 id]} (차에 탄 조·건물 안 임무가 없는 조는 뺀다)
func _entry_groups(kind := "") -> Dictionary:
	var groups := {}
	for id in selected:
		var c := sim.units.get_crew(id)
		if c == null or c.leader.aboard:
			continue
		var k := kind if kind != "" else default_kind(id)
		if k == "" or default_kind(id) == "":
			continue
		if not groups.has(k):
			groups[k] = [] as Array[int]
		(groups[k] as Array[int]).append(id)
	return groups


## 진입구 문에 마우스를 댔을 때의 안내 글
func _entry_tip(entry: EntryPoints.Entry) -> String:
	var held := mission_kind if mode == Mode.FLOOR_MISSION else ""
	var groups := _entry_groups(held)
	var verb := "우클릭" if held == "" else "클릭"
	if groups.is_empty():
		return "%s: %s — 문 앞에서 진입 허가" % [verb, InteriorOrders._with_ro(entry.name)]
	var kinds := PackedStringArray()
	for k: String in groups:
		kinds.append(str(PING_MISSION.get(k, k)))
	return "%s: %s — %s (%s 진입)" % [verb, " · ".join(kinds), sim.building.floor_name(entry_mission_level(entry)), InteriorOrders._with_ro(entry.name)]


## 밖의 분대 우클릭 대상: 환자·요구조자·노란 진입구·방수구·밸브·매트·창·승강기·문·펌프차 (처리했으면 true)
func _issue_target_click(world_pos: Vector2) -> bool:
	var cell_f := projection.to_cell(world_pos)
	var cell := Vector2i(cell_f.floor())
	var marker_cell := Vector2(cell) + Vector2(0.5, 0.5)
	var pump := _vehicle_at(world_pos)
	var without_hose: Array[int] = []
	for id in selected:
		if sim.water.held_hose(id) == null:
			without_hose.append(id)
	var door := _door_at(world_pos)
	var window: Opening = null
	var any_open := _door_at(world_pos, true)
	if any_open and any_open.kind == Opening.Kind.WINDOW:
		window = any_open
	# 노란 진입구: 그 문을 바로 눌렀거나, 다른 문·창을 누르지 않았고 진입구 가까이 (창·옆 문 우클릭을 가로채지 않는다)
	var entry: EntryPoints.Entry = null
	if sim.entries:
		for en: EntryPoints.Entry in sim.entries.list:
			if door != null and en.opening == door:
				entry = en
		if entry == null and door == null and window == null and pump < 0:
			entry = sim.entries.nearest(cell_f, level, ENTRY_PICK_CELLS)
	var casualty := _casualty_at(world_pos)
	var patient := _patient_at(world_pos)
	if patient >= 0 and sim.ems.is_ems_crew(selected[0]):
		var p := sim.ems.patient_of(patient)
		sim.issue(EquipmentCommand.make("ems_transport" if p.stage == EmsSystem.Stage.TREATED else "ems_treat", selected, -1, patient))
		marker_cell = sim.rescue.victims[patient].pos
	elif casualty.x >= 0:
		sim.issue(EquipmentCommand.make("rescue" if casualty.x == 0 else "rescue_ff", selected, -1, casualty.y))
	elif entry != null:
		# 노란 진입구 (2026-12-08 사용자 결정): 이 문으로 들어가 기본 임무(진압대 화재진압·구조대 인명검색)를 한다 —
		# 문 앞에서 진입 허가를 묻고(SOP 102-4.1), 허가하면 들어가 임무 층으로. 건물 안 임무가 없는 대원(구급대)은 예전처럼 문 앞까지만
		if not entry_mission(entry):
			sim.issue(CommandOrder.make("approach", selected.duplicate(), entry.index))
			var side := sim.entries.side(entry)
			notice.emit("%s로 — 문 앞에서 진입 허가를 묻습니다%s" % [entry.name, " (%s)" % side if side != "" else ""])
		marker_cell = Vector2(entry.outside.x, entry.outside.y) + Vector2(0.5, 0.5)
	elif _outlet_at(cell_f) >= 0 and not without_hose.is_empty():
		# 방수구 우클릭: 수관이 없는 조는 방수구에서 수관 연장 (연결송수관)
		sim.issue(EquipmentCommand.make("hose_outlet", without_hose, -1, _outlet_at(cell_f)))
	elif level == 1 and sim.gas.open and sim.gas.known(sim.command.survey) and sim.gas.valve_near(cell_f):
		# 가스 밸브 우클릭: 첫 조가 가서 차단 (SOP 214-2.2)
		sim.issue(EquipmentCommand.make("gas_off", selected))
		marker_cell = Vector2(sim.gas.valve) + Vector2(0.5, 0.5)
	elif level == 1 and sim.power.live and sim.power.known(sim.command.survey) and sim.power.panel_near(cell_f):
		# 분전반 우클릭: 첫 조가 가서 전원 차단 (SOP 200-3.2.1, 2026-12-08 B4)
		sim.issue(EquipmentCommand.make("power_off", selected))
		marker_cell = Vector2(sim.power.panel) + Vector2(0.5, 0.5)
	elif _mat_spot(cell):
		# 창가 구조대상자 아래 땅 우클릭: 인명구조매트 (SOP 213-2.4.3)
		sim.issue(EquipmentCommand.make("air_mat", selected, -1, -1, Vector3i(cell.x, cell.y, 1)))
	elif window and not window.broken and not window.is_open:
		# 창 우클릭: 깨서 연다 (배연 배기구·진입구 개척)
		sim.issue(EquipmentCommand.make("door_open", selected, -1, -1, Vector3i(window.cells[0].x, window.cells[0].y, level)))
		marker_cell = Vector2(window.cells[0]) + Vector2(0.5, 0.5)
	elif sim.elevator.available() and level != sim.units.get_crew(selected[0]).leader.level \
			and sim.units.get_crew(selected[0]).leader.pos.distance_to(Vector2(sim.elevator.cell) + Vector2(0.5, 0.5)) <= ELEVATOR_PICK_CELLS:
		# 비상용승강기 앞에 있는 조로 다른 층을 우클릭: 승강기로 그 층까지 (SOP 222 — 화재층 2개층 아래까지)
		sim.issue(EquipmentCommand.make("elevator", selected, -1, level))
	elif door and not door.is_open:
		# 닫힌 문 우클릭: 문 개방 (잠긴 문은 파괴)
		sim.issue(EquipmentCommand.make("door_open", selected, -1, -1, Vector3i(door.cells[0].x, door.cells[0].y, level)))
		marker_cell = Vector2(door.cells[0]) + Vector2(0.5, 0.5)
	elif pump >= 0 and sim.units.get_vehicle(pump).is_pump() and not without_hose.is_empty():
		# 펌프차 우클릭: 수관이 없는 조는 이 펌프차에서 수관 연장
		sim.issue(EquipmentCommand.make("hose", without_hose, pump))
		marker_cell = sim.units.get_vehicle(pump).pos
	else:
		return false
	_marker_world = projection.to_screen(marker_cell)
	_marker_start_ms = Time.get_ticks_msec()
	return true


## 안전구역(끌기)·진입통제선(두 번 클릭). 처리했으면 true
func _zone_click(event: InputEventMouseButton, world_pos: Vector2) -> bool:
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		cancel_mode()
		return true
	if event.button_index != MOUSE_BUTTON_LEFT:
		return false
	var cell := projection.to_cell(world_pos)
	if mode == Mode.ZONE_SAFE:
		if event.pressed:
			_zone_from = cell
			_zone_to = cell
		elif _zone_from.x >= 0:
			var a := Vector2i(_zone_from.floor())
			var b := Vector2i(cell.floor())
			var r := Rect2i(Vector2i(mini(a.x, b.x), mini(a.y, b.y)), (a - b).abs() + Vector2i.ONE)
			if r.size.x <= 2 and r.size.y <= 2:
				r = sim.zones.default_safe(a)
			sim.issue(CommandOrder.make("zone", [], 0, Vector3i.ZERO, {"kind": "safe", "rect": [r.position.x, r.position.y, r.size.x, r.size.y]}))
			var chain := casualty_after_safe
			cancel_mode()
			if chain:
				begin_mode(Mode.ZONE_CASUALTY)
				notice.emit("이제 안전구역 안에 임시의료소를 클릭하세요")
		return true
	# 진입통제선: 첫 클릭은 한 끝, 두 번째 클릭으로 지정
	if not event.pressed:
		return true
	if _zone_from.x < 0:
		_zone_from = cell
		_zone_to = cell
		return true
	sim.issue(CommandOrder.make("zone", [], 0, Vector3i.ZERO, {"kind": "line", "a": [_zone_from.x, _zone_from.y], "b": [cell.x, cell.y]}))
	cancel_mode()
	return true


func _complete_mode(world_pos: Vector2) -> void:
	match mode:
		Mode.FLOOR_MISSION:
			# 진입구 문을 눌렀으면 그 문으로 들어가 그 임무 (2026-12-08)
			var en := _entry_door_at(world_pos)
			if en != null and _outside_crews().size() == selected.size():
				entry_mission(en, mission_kind)
				mission_kind = ""
				return
			var lv := int(shell_picker.call(world_pos)) if shell_picker.is_valid() else -99
			if lv == -99 and sim.command.interior.indoor(level, projection.to_cell(world_pos)):
				lv = level
			if lv == -99:
				notice.emit("층을 클릭하세요 — 외벽 띠·내부 화면의 층·층 막대")
				return
			_issue_floor_mission(lv)
		Mode.ZONE_CASUALTY:
			var c := Vector2i(projection.to_cell(world_pos).floor())
			sim.issue(CommandOrder.make("zone", [], 0, Vector3i.ZERO, {"kind": "casualty", "cell": [c.x, c.y]}))
		Mode.OBSERVE:
			var pid := _patient_at(world_pos)
			if pid >= 0 and not selected.is_empty():
				var vp := Vector2i(sim.rescue.victims[pid].pos.floor())
				var near := sim.pathfinder.nearest_walkable(1, vp + Vector2i(1, 0))
				if near != Pathfinder.NO_CELL:
					sim.issue(EquipmentCommand.make("observe", [selected[0]] as Array[int], -1, pid))
		Mode.PUT_DOWN, Mode.PUT_OBSERVE:
			var pc := Vector2i(projection.to_cell(world_pos).floor())
			var carriers := crews_carrying()
			if carriers.is_empty():
				notice.emit("요구조자를 업고 있는 조가 없습니다")
			elif level != 1 or sim.building.cell(1, pc.x, pc.y) not in BuildingData.OUTDOOR:
				notice.emit("건물 밖 땅을 클릭하세요")
				return
			else:
				sim.issue(EquipmentCommand.make("put_down", carriers, -1, 1 if mode == Mode.PUT_OBSERVE else -1, Vector3i(pc.x, pc.y, 1)))
		Mode.TRIAGE_POST:
			var tc := Vector2i(projection.to_cell(world_pos).floor())
			var ems_ids: Array[int] = []
			for id in selected:
				if sim.ems.is_ems_crew(id):
					ems_ids.append(id)
			if not ems_ids.is_empty():
				sim.issue(EquipmentCommand.make("triage_post", ems_ids, -1, -1, Vector3i(tc.x, tc.y, 1)))
		Mode.VEHICLE_CONNECT:
			if not selected_vehicles.is_empty():
				_issue_vehicle_click(world_pos)
		Mode.VEHICLE_MOVE:
			var cell := Vector2i(projection.to_cell(world_pos).floor())
			for vid in selected_vehicles:
				sim.issue(EquipmentCommand.make("vehicle_move", [], vid, -1, Vector3i(cell.x, cell.y, 1)))
		Mode.EXTERIOR:
			if not selected.is_empty():
				var cell := Vector2i(projection.to_cell(world_pos).floor())
				sim.issue(TacticalCommand.make("exterior", selected, Vector3i(cell.x, cell.y, level)))
				_marker_world = projection.to_screen(Vector2(cell) + Vector2(0.5, 0.5))
				_marker_start_ms = Time.get_ticks_msec()
		Mode.WAYPOINT:
			if not selected.is_empty():
				var cell := Vector2i(projection.to_cell(world_pos).floor())
				var target := sim.pathfinder.nearest_walkable(level, cell)
				if target != Pathfinder.NO_CELL:
					sim.issue(MoveCommand.new(selected, Vector3i(target.x, target.y, level)))
					_marker_world = projection.to_screen(Vector2(target) + Vector2(0.5, 0.5))
					_marker_start_ms = Time.get_ticks_msec()
		Mode.TREAT, Mode.TRANSPORT:
			var patient := _patient_at(world_pos)
			if patient >= 0 and not selected.is_empty():
				sim.issue(EquipmentCommand.make("ems_treat" if mode == Mode.TREAT else "ems_transport", selected, -1, patient))
		Mode.MONITOR:
			var win := _door_at(world_pos, true)
			if win and monitor_vehicle >= 0:
				sim.issue(EquipmentCommand.make("monitor", [], monitor_vehicle, -1, Vector3i(win.cells[0].x, win.cells[0].y, win.level)))
		Mode.POST, Mode.FORWARD:
			var pc := Vector2i(projection.to_cell(world_pos).floor())
			if mode == Mode.POST and not pending_declare.is_empty():
				var a := pending_declare.duplicate()
				a["post"] = [pc.x, pc.y]
				pending_declare = {}
				sim.issue(CommandOrder.make("declare", [], 0, Vector3i.ZERO, a))
			else:
				sim.issue(CommandOrder.make("zone", [], 0, Vector3i.ZERO, {"kind": "post" if mode == Mode.POST else "forward", "cell": [pc.x, pc.y]}))
		Mode.BASKET:
			var who := _casualty_at(world_pos)
			if who.x == 0 and basket_vehicle >= 0:
				sim.issue(EquipmentCommand.make("basket", [], basket_vehicle, who.y))
		Mode.TARGET:
			# 대상 지시 (2026-11-27 사용자: 우클릭만이 아니라 명령을 고르고 대상을 좌클릭해도 지시 — 스타크래프트의 명령 → 대상).
			# 우클릭 대상 지시(_issue_target_click)와 같은 일을 한다
			if selected.is_empty():
				return
			# 관창 교대·놓인 수관은 건물 안 조도 (호스를 따라 간다)
			if _issue_hose_click(world_pos):
				return
			if _outside_crews().size() != selected.size():
				notice.emit("건물 안 조는 대상 지시 불가 — 임무(Q·W)·철수로")
				return
			# 바깥 출입문: 문만 연다 (2026-12-09 사용자 — 구조대가 열고 진압대가 들어갈 수도 있다). 우클릭은 '열고 진입'
			var od := _entry_door_at(world_pos)
			if od != null and (not od.opening.is_open or od.opening.locked):
				open_door_only(od)
				return
			if not _issue_target_click(world_pos):
				notice.emit("대상 아님 — 노란 표시 클릭")
		Mode.PPV:
			# 송풍기 (2026-12-08): 바깥 출입문은 운전원이, 안쪽 문은 고른 조가 나른다. 송풍기가 있는 문을 누르면 끈다
			var door := _door_at(world_pos)
			if door == null:
				notice.emit("송풍기는 문을 눌러 놓습니다")
				return
			var dc := Vector3i(door.cells[0].x, door.cells[0].y, door.level)
			if sim.vent.fan_at_opening(door.index) != null:
				sim.issue(EquipmentCommand.make("ppv_stop", [] as Array[int], -1, -1, dc))
				return
			var crew := selected[0] if not selected.is_empty() else -1
			var pl := sim.vent.plan(crew, dc, sim.pathfinder)
			if not pl.ok:
				notice.emit(str(pl.reason))
				return
			sim.issue(EquipmentCommand.make("ppv", ([crew] as Array[int]) if crew >= 0 else ([] as Array[int]), -1, -1, dc))



## 창가 구조대상자(뛰어내릴 수 있는 사람) 아래 바깥 땅인가 → 인명구조매트 (상황 행동)
func _mat_spot(cell: Vector2i) -> bool:
	if level != sim.building.levels()[0] or not sim.building.cell(level, cell.x, cell.y) in BuildingData.OUTDOOR:
		return false
	for v in sim.rescue.victims:
		if v.discovered and v.alive() and v.jumper and Vector2(cell).distance_to(Vector2(v.pos.x, v.pos.y)) <= MAT_PICK_CELLS:
			return true
	return false


## 함께 보이는 층 → 지금 층 기준 화면 위치 차이 (지금 층은 늘 ZERO). 보이지 않는 층은 들어있지 않다
func _floor_offsets() -> Dictionary:
	var out := {level: Vector2.ZERO}
	if not shown_floors.is_valid():
		return out
	var specs: Array = shown_floors.call()
	var base := Vector2.ZERO
	for spec: Array in specs:
		if int(spec[0]) == level:
			base = spec[1]
	for spec: Array in specs:
		if int(spec[0]) != level:
			out[int(spec[0])] = (spec[1] as Vector2) - base
	return out


## 그 층이 지금 층 기준으로 그려진 자리 차이 (보이지 않으면 NOT_SHOWN)
func _floor_off(lv: int) -> Vector2:
	return _floor_offsets().get(lv, NOT_SHOWN)


## 빈 곳 좌클릭: 볼 곳이면 보기를 바꾼다 (외벽 층 → 그 층 내부, 바깥 땅 → 외부 보기, 다른 층 → 그 층). 바꿨으면 true
func _view_click(world_pos: Vector2) -> bool:
	if not view_picker.is_valid():
		return false
	var t: Vector2i = view_picker.call(world_pos)
	if t.x == -99:
		return false
	shell_hover_clear()
	match t.y:
		1:
			guide_view.emit(t.x, true)
		2:
			guide_view.emit(t.x, false)
		_:
			floor_clicked.emit(t.x)
	return true


func shell_hover_clear() -> void:
	_g_floor = -99
	_g_view = Vector2i(-99, 0)
	if shell_hover.is_valid():
		shell_hover.call(-99, "")


## 이벤트의 화면 좌표를 월드 좌표로 바꾼다 (카메라 이동·줌 반영).
func _to_world(screen_pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_pos


## world_pos 아래(현재 층)에 있는 대원의 조 id. 없으면 -1. (기획안 9-3, P4-3)
##   - 대원마다 그림을 덮는 타원 판정 (화면 기준 최소 48×64px, 줌과 상관없이)
##   - 2인 1조는 한 덩어리: 두 사람 사이(캡슐)를 눌러도 팀 선택
##   - 맞은 것이 없으면 화면 30px 안의 가장 가까운 조 (자석 선택)
##   - 겹치면 선택 안 된 조가 우선, 같은 곳을 다시 누르면 다음 조로 넘어간다
##   - 안개(시야 밖) 속 대원은 고를 수 없다 (상황판 팀 카드로)
func _crew_at(world_pos: Vector2) -> int:
	var hits := crews_under(world_pos)
	if hits.is_empty():
		return -1
	if hits.size() > 1 and _last_pick_world.distance_to(world_pos) < 4.0 and _last_pick in hits:
		var next: int = hits[(hits.find(_last_pick) + 1) % hits.size()]
		_last_pick = next
		return next
	for id in hits:
		if not id in selected:
			_last_pick = id
			_last_pick_world = world_pos
			return id
	_last_pick = hits[0]
	_last_pick_world = world_pos
	return hits[0]


## world_pos(화면에 그려진 월드 좌표) 아래에 걸리는 조들 (가까운 순). 자석 판정 포함
func crews_under(world_pos: Vector2) -> Array[int]:
	var xf := get_canvas_transform()
	var mouse := xf * world_pos
	var vp: ViewParams = _view_params()
	var rx := vp.pick_w_px * 0.5
	var ry := vp.pick_h_px * 0.5
	var hits: Array[Dictionary] = []
	var nearest := -1
	var nearest_d := vp.pick_magnet_px
	# 내부 화면: 함께 보이는 층(아래층 바깥 땅의 대원 등)도 그려진 자리에서 고른다 (2026-11-16)
	var offs := _floor_offsets()
	for c in sim.units.crews:
		# 한 명 보내기로 나간 대원은 고를 수 없다 (대원은 조작하지 않는다)
		if c.solo:
			continue
		var pts: Array[Vector2] = []
		for ff in c.members():
			if not offs.has(ff.level) or ff.aboard or not _crew_visible(ff):
				continue
			pts.append(xf * (projection.to_screen(ff.pos, projection.pick_height_m) + (offs[ff.level] as Vector2)))
		if pts.is_empty():
			continue
		var best := INF
		for p in pts:
			# 발밑보다 조금 위를 가운데로 하는 타원 (그림 전체를 덮는다)
			var d := mouse - (p - Vector2(0, ry * 0.4))
			var e := (d.x * d.x) / (rx * rx) + (d.y * d.y) / (ry * ry)
			if e <= 1.0:
				best = minf(best, d.length())
			var dist := p.distance_to(mouse)
			if dist < nearest_d:
				nearest_d = dist
				nearest = c.id
		# 조원 사이(줄지어 선 사람과 사람 사이)를 눌러도 그 조 — 분대 3~4명도 한 덩어리
		if best == INF:
			for k in range(1, pts.size()):
				var near := Geometry2D.get_closest_point_to_segment(mouse, pts[k - 1], pts[k]).distance_to(mouse)
				if near <= rx:
					best = minf(best, near)
		if best < INF:
			hits.append({"id": c.id, "d": best})
	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.d < b.d)
	var out: Array[int] = []
	for h in hits:
		out.append(int(h.id))
	if out.is_empty() and nearest >= 0:
		out.append(nearest)
	return out


## 그 조의 팀장이 world_pos 아래에 있는가 (팀장 그림을 덮는 타원 안이고, 조원 중 팀장이 가장 가깝다)
func officer_under(crew_id: int, world_pos: Vector2) -> bool:
	var c := sim.units.get_crew(crew_id)
	if c == null:
		return false
	var o: Firefighter = c.officer()
	var offs := _floor_offsets()
	if o == null or o.incapacitated or not offs.has(o.level) or o.aboard or not _crew_visible(o):
		return false
	var xf := get_canvas_transform()
	var mouse := xf * world_pos
	var vp: ViewParams = _view_params()
	var rx := vp.pick_w_px * 0.5
	var ry := vp.pick_h_px * 0.5
	var op := xf * (projection.to_screen(o.pos, projection.pick_height_m) + (offs[o.level] as Vector2))
	var d := mouse - (op - Vector2(0, ry * 0.4))
	if (d.x * d.x) / (rx * rx) + (d.y * d.y) / (ry * ry) > 1.0:
		return false
	for ff in c.list:
		if ff != o and offs.has(ff.level) and not ff.aboard \
				and (xf * (projection.to_screen(ff.pos, projection.pick_height_m) + (offs[ff.level] as Vector2))).distance_to(mouse) < op.distance_to(mouse):
			return false
	return true


func _crew_visible(ff: Firefighter) -> bool:
	if sim.perception == null or not sim.perception.enabled:
		return true
	return sim.perception.is_visible(ff.level, floori(ff.pos.x), floori(ff.pos.y))


func _view_params() -> ViewParams:
	if _vp == null:
		_vp = ViewParams.load_default()
	return _vp


## world_pos 아래의 관계인·주민 (index, 없으면 -1). 지상층에만 있다
func _witness_at(world_pos: Vector2) -> int:
	var off := _floor_off(sim.building.levels()[0])
	if off == NOT_SHOWN:
		return -1
	world_pos -= off
	for w in sim.command.survey.witnesses:
		if w.present(sim.clock.tick) and projection.to_screen(w.pos, projection.pick_height_m).distance_to(world_pos) < projection.pick_radius_px:
			return w.index
	return -1


func _commander_at(world_pos: Vector2) -> bool:
	var c := sim.command.commander
	var off := _floor_off(c.level)
	return off != NOT_SHOWN and not c.aboard and (projection.to_screen(c.pos, projection.pick_height_m) + off).distance_to(world_pos) < projection.pick_radius_px


## world_pos 아래(현재 층)의 문 (with_windows면 창도). 입체 화면에서 닫힌 문 블록을 누른 경우도 잡는다. 없으면 null.
func _door_at(world_pos: Vector2, with_windows := false) -> Opening:
	for h in [0.0, DOOR_PICK_HEIGHT_M, 1.0, 1.5]:
		var c := Vector2i(projection.to_cell_at(world_pos, h).floor())
		var cell := Vector3i(c.x, c.y, level)
		var o := sim.doors.target_at(cell) if with_windows else sim.doors.door_at(cell)
		if o:
			return o
	return null


## world_pos 아래의 구조 대상: (0, 요구조자 id) / (1, 대원 id) / 없으면 (-1, -1)
func _casualty_at(world_pos: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := CASUALTY_PICK_PX
	for v in sim.rescue.victims:
		if v.discovered and v.level == level and v.alive() and v.carried_by < 0:
			var d := projection.to_screen(v.pos, 0.2).distance_to(world_pos)
			if d < best_d:
				best_d = d
				best = Vector2i(0, v.id)
	for ff in sim.units.firefighters:
		if ff.incapacitated and ff.level == level:
			var d := projection.to_screen(ff.pos, 0.2).distance_to(world_pos)
			if d < best_d:
				best_d = d
				best = Vector2i(1, ff.id)
	return best


## 지금 층에서 cell 가까이의 연결송수관 방수구 index (없으면 -1)
func _outlet_at(cell: Vector2) -> int:
	var outlets := sim.building.outlets
	for i in outlets.size():
		if outlets[i].z == level and cell.distance_to(Vector2(outlets[i].x, outlets[i].y) + Vector2(0.5, 0.5)) <= 1.5:
			return i
	return -1


## world_pos 아래의 구조된 환자 (요구조자 id, 없으면 -1). 1층 바깥에만 있다
func _patient_at(world_pos: Vector2) -> int:
	if level != sim.building.levels()[0]:
		return -1
	var best := -1
	var best_d := CASUALTY_PICK_PX
	for p in sim.ems.patients:
		var v := sim.rescue.victims[p.victim_id]
		if not sim.ems.on_scene(p) or v.carried_by >= 0:
			continue
		var d := projection.to_screen(v.pos, 0.2).distance_to(world_pos)
		if d < best_d:
			best_d = d
			best = v.id
	return best


## world_pos 아래의 차량 id. 바닥면과 차체 중간 높이 둘 다 확인한다. 없으면 -1.
func _vehicle_at(world_pos: Vector2) -> int:
	var off := _floor_off(sim.building.levels()[0])
	if off == NOT_SHOWN:
		return -1
	world_pos -= off
	var id := sim.water.vehicle_at(projection.to_cell(world_pos))
	if id < 0:
		id = sim.water.vehicle_at(projection.to_cell_at(world_pos, VEHICLE_PICK_HEIGHT_M))
	return id


func _merge(ids: Array[int]) -> Array[int]:
	var out := selected.duplicate()
	for id in ids:
		if not id in out:
			out.append(id)
	return out


func _merge_vehicles(ids: Array[int]) -> Array[int]:
	var out := selected_vehicles.duplicate()
	for id in ids:
		if not id in out:
			out.append(id)
	return out


static func _toggle(ids: Array, id: int) -> void:
	if id in ids:
		ids.erase(id)
	else:
		ids.append(id)


func _set_selection(ids: Array[int], vehicle_ids: Array[int] = [], with_commander := false) -> void:
	_entry_guides_off = false
	if commander_selected != with_commander:
		commander_selected = with_commander
		EventBus.commander_selection_changed.emit(with_commander)
	selected = ids
	selected.sort()
	selected_vehicles = vehicle_ids
	selected_vehicles.sort()
	# 안내 한 줄: 무엇을 우클릭하면 되는지 (좌클릭 = 보기·고르기, 우클릭 = 지시 — 2026-11-16)
	if mode == Mode.NONE and sim != null:
		var hint := ""
		if with_commander:
			hint = "우클릭 — 땅: 이동 · 관계인·주민: 묻기"
		elif not selected.is_empty():
			hint = "우클릭 — 건물: 임무 · 문: 진입 · 땅: 이동" \
				if _outside_crews().size() == selected.size() \
				else "우클릭 — 층: 임무 · 문: 문 행동 · 바깥 땅: 철수"
		EventBus.command_mode_changed.emit(hint)
	EventBus.selection_changed.emit(selected.duplicate())
	EventBus.vehicle_selection_changed.emit(selected_vehicles.duplicate())


func _draw() -> void:
	_draw_hover()
	_draw_guide()
	_draw_ppv_ghost()
	# 구역 지정 미리 보기: 안전구역 사각형·진입통제선
	if _zone_from.x >= 0 and projection:
		if mode == Mode.ZONE_SAFE:
			var a := _zone_from.floor()
			var b := _zone_to.floor()
			var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y))
			var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE
			var pts := PackedVector2Array([projection.to_screen(lo), projection.to_screen(Vector2(hi.x, lo.y)), projection.to_screen(hi), projection.to_screen(Vector2(lo.x, hi.y))])
			draw_colored_polygon(pts, Color(PlanStyle.SAFE_ZONE, 0.18))
			pts.append(pts[0])
			draw_polyline(pts, PlanStyle.SAFE_ZONE, 2.0)
		elif mode == Mode.ZONE_LINE:
			draw_dashed_line(projection.to_screen(_zone_from), projection.to_screen(_zone_to), PlanStyle.CONTROL_LINE, 3.0, 10.0)
	if _dragging:
		draw_rect(_drag_rect, Color(PlanStyle.SELECTION, 0.12))
		draw_rect(_drag_rect, PlanStyle.SELECTION, false, 1.5)
	_draw_pings()
	_draw_ask_target(get_canvas_transform().get_scale().x, PlanStyle.font(), SidePanelStyle.get_default().accent)
	_draw_radio_marker()
	_draw_radio_chip()


## 송풍기 놓을 곳 미리보기 (2026-12-08 사용자 결정): 마우스 아래 문 앞에 반투명 송풍기와 바람 방향.
## 놓을 수 있으면 노랑 + 누가 나르는지, 없으면 빨강 + 까닭, 이미 송풍기가 있는 문은 '눌러 끄기'
func _draw_ppv_ghost() -> void:
	if mode != Mode.PPV or sim == null or projection == null:
		return
	var mouse := _to_world(get_viewport().get_mouse_position())
	var door := _door_at(mouse)
	if door == null:
		return
	var z := get_canvas_transform().get_scale().x
	var font := PlanStyle.font()
	var crew := selected[0] if not selected.is_empty() else -1
	var key := "%d:%d:%d" % [door.index, crew, sim.vent.fans.size()]
	if key != _ppv_key or Time.get_ticks_msec() - _ppv_key_ms > 1000:
		_ppv_key = key
		_ppv_key_ms = Time.get_ticks_msec()
		_ppv_plan = sim.vent.plan(crew, Vector3i(door.cells[0].x, door.cells[0].y, door.level), sim.pathfinder)
	var pl := _ppv_plan
	var ok := bool(pl.get("ok", false))
	var col := PlanStyle.ENTRY_POINT if ok else SidePanelStyle.DANGER
	if pl.get("stop", false):
		col = Color("93c5fd")
	_draw_opening_frame(door, Vector2.ZERO, col, 0.18, 0.9, 2.2 / z)
	var cell_m := sim.building.cell_size_m
	if pl.has("spot") and not pl.get("stop", false):
		var at := Vector2(pl.spot as Vector2i) + Vector2(0.5, 0.5)
		var dir: Vector2 = pl.dir
		if not FloorLayer.draw_fan_sprite(self, projection, at, dir, Color(Color.WHITE.lerp(col, 0.5), 0.55)):
			FloorLayer.draw_fan(self, projection, at, dir, cell_m, 0.0, 0.0, col, 0.5)
		if ok:
			# 바람 방향: 송풍기에서 문을 지나 방 안으로
			var a := projection.to_screen(at + dir * 0.6 / cell_m, 0.5)
			var b := projection.to_screen(at + dir * 3.0 / cell_m, 0.5)
			draw_dashed_line(a, b, Color(col, 0.85), 2.5 / z, 8.0 / z)
			var hd := (b - a).normalized()
			draw_colored_polygon(PackedVector2Array([b + hd * 8.0 / z, b + hd.orthogonal() * 6.0 / z, b - hd.orthogonal() * 6.0 / z]), Color(col, 0.85))
	var tip := str(pl.get("text", "")) if ok else str(pl.get("reason", ""))
	if tip != "":
		draw_string(font, mouse + Vector2(18, -12) / z, tip, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(8, roundi(15.0 / z)), Color(col.lightened(0.3), 0.97))


## 무전 칩을 띄우거나(crew_id ≥ 0) 내린다(-1) — RadioSubtitles.chip 이 부른다 (대원이 송신하는 동안만)
func radio_chip(crew_id: int, text: String, color: Color, safety: bool) -> void:
	_chip = {} if crew_id < 0 else {"crew": crew_id, "text": text, "color": color, "safety": safety, "t0": Time.get_ticks_msec()}
	queue_redraw()


## 지금 떠 있는 무전 칩 글 (없으면 빈 글 — 화면 점검용)
func radio_chip_text() -> String:
	return str(_chip.get("text", ""))


## 머리 위 무전 칩: 둥근 알약 한 줄 — 왼쪽 분대 색 원 안에 무전기, 말하는 동안 오른쪽으로 전파 두 줄이 번지고, 핵심어.
## 안전 무전은 빨간 알약. 화면 크기 고정(줌과 무관), 조장을 따라 움직인다. 보이지 않는 층·화면 밖이면 그리지 않는다 (아래 자막이 맡는다)
func _draw_radio_chip() -> void:
	if _chip.is_empty() or sim == null or projection == null:
		return
	var c := sim.units.get_crew(int(_chip.crew))
	if c == null or not sim.units.crew_active(c.id):
		return
	var ff: Firefighter = c.speaker()
	if ff.aboard:
		return
	var off := _floor_off(ff.level)
	if off == NOT_SHOWN:
		return
	var z := get_canvas_transform().get_scale().x
	var vp := _view_params()
	var head := projection.to_screen(ff.pos, projection.pick_height_m) + off - Vector2(0, vp.pick_h_px * 0.95 / z)
	# 무전 장면 표시(노란 무전기 원·이름)가 같은 조 머리 위에 있으면 그 위로
	if _radio_crew == c.id and Time.get_ticks_msec() < _radio_until_ms:
		head.y -= 46.0 / z
	var age := float(Time.get_ticks_msec() - int(_chip.t0))
	var grow := clampf(age / 140.0, 0.0, 1.0)
	var safety := bool(_chip.safety)
	var col: Color = _chip.color
	var font := PlanStyle.font()
	var text := str(_chip.text)
	var fs := maxi(8, roundi(CHIP_FONT_PX / z))
	var h := CHIP_H_PX / z * lerpf(0.7, 1.0, grow)
	var r := h * 0.5
	var icon_w := h + 8.0 / z
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := icon_w + tw + 12.0 / z
	var box := Rect2(head + Vector2(-w * 0.5, -h - 16.0 / z), Vector2(w, h))
	var bg := Color(0.55, 0.08, 0.08, 0.94) if safety else Color(0.04, 0.06, 0.09, 0.9)
	var edge := SidePanelStyle.DANGER.lightened(0.2) if safety else col.lightened(0.15)
	# 알약: 가운데 네모 + 양 끝 반원
	var mid := Rect2(box.position + Vector2(r, 0), Vector2(maxf(0.0, w - h), h))
	draw_rect(mid, bg)
	draw_circle(box.position + Vector2(r, r), r, bg)
	draw_circle(box.position + Vector2(w - r, r), r, bg)
	draw_line(mid.position, mid.position + Vector2(mid.size.x, 0), edge, 1.5 / z, true)
	draw_line(mid.end, mid.end - Vector2(mid.size.x, 0), edge, 1.5 / z, true)
	draw_arc(box.position + Vector2(r, r), r, PI * 0.5, PI * 1.5, 16, edge, 1.5 / z, true)
	draw_arc(box.position + Vector2(w - r, r), r, -PI * 0.5, PI * 0.5, 16, edge, 1.5 / z, true)
	# 꼬리 (조장을 가리킨다)
	draw_colored_polygon(PackedVector2Array([Vector2(head.x - 5.0 / z, box.end.y), Vector2(head.x + 5.0 / z, box.end.y), Vector2(head.x, box.end.y + 7.0 / z)]), bg)
	# 분대 색 원 + 무전기
	var ic := box.position + Vector2(r, r)
	draw_circle(ic, r - 3.0 / z, col)
	TeamStrip.draw_radio_icon(self, ic + Vector2(0, 1.5 / z), h * 0.3, Color(0.04, 0.06, 0.09, 0.95))
	# 전파: 무전기 오른쪽 위로 호 두 줄이 번갈아 번진다
	var wave := fmod(age / 700.0, 1.0)
	for k in 2:
		var t := fmod(wave + k * 0.5, 1.0)
		draw_arc(ic + Vector2(h * 0.12, -h * 0.1), lerpf(h * 0.3, h * 0.62, t), -PI * 0.42, PI * 0.12, 10, Color(edge, 1.0 - t), 1.6 / z, true)
	var tp := Vector2(box.position.x + icon_w, box.position.y + (h + font.get_ascent(fs) - font.get_descent(fs)) * 0.5)
	draw_string(font, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, grow))


## 무전한 조 표시: 조장 머리 위에 노란 무전기 말풍선이 맥박치듯 + 발밑 분대 색 고리, 화면 밖이면 가장자리 화살표 + 이름.
## 스타크래프트 경보 핑처럼 화면 크기 고정. 장면을 닫은 뒤에도 RADIO_LINGER_MS 동안 옅어지며 남는다
func _draw_radio_marker() -> void:
	if sim == null or _radio_crew < 0 or projection == null:
		return
	var left_ms := _radio_until_ms - Time.get_ticks_msec()
	if left_ms <= 0:
		return
	var c := sim.units.get_crew(_radio_crew)
	if c == null or not sim.units.crew_active(_radio_crew):
		return
	var ff: Firefighter = c.speaker()
	if ff.aboard:
		return
	var fade := clampf(float(left_ms) / 1000.0, 0.0, 1.0)
	var z := get_canvas_transform().get_scale().x
	var vp := _view_params()
	var off := _floor_off(ff.level)
	var shown := off != NOT_SHOWN
	if not shown:
		off = Vector2.ZERO
	var color: Color = sim.units.squads[c.squad_id].color
	var gold := TeamStrip.RADIO_COLOR
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 1.6)
	var feet := projection.to_screen(ff.pos) + off
	var head := projection.to_screen(ff.pos, projection.pick_height_m) + off - Vector2(0, vp.pick_h_px * 0.95 / z)
	var label := sim.units.crew_name(c) + ("" if shown else " · " + sim.building.floor_name(ff.level))
	# 화면 밖이면 가장자리에 화살표
	var xf := get_canvas_transform()
	var screen := xf * head
	var rect := get_viewport_rect().grow(-40.0)
	if not rect.has_point(screen):
		var mid := rect.get_center()
		var d := (screen - mid).normalized()
		var t := INF
		if absf(d.x) > 0.001:
			t = minf(t, (rect.size.x * 0.5) / absf(d.x))
		if absf(d.y) > 0.001:
			t = minf(t, (rect.size.y * 0.5) / absf(d.y))
		var edge := mid + d * t
		draw_set_transform_matrix(xf.affine_inverse())
		var n := Vector2(-d.y, d.x)
		draw_colored_polygon(PackedVector2Array([edge + d * 18.0, edge - d * 6.0 + n * 13.0, edge - d * 6.0 - n * 13.0]), Color(gold, fade))
		draw_circle(edge - d * 30.0, 15.0, Color(0.06, 0.09, 0.14, 0.9 * fade))
		draw_arc(edge - d * 30.0, 15.0, 0.0, TAU, 32, Color(gold, (0.5 + 0.5 * pulse) * fade), 2.0)
		TeamStrip.draw_radio_icon(self, edge - d * 30.0, 8.0, Color(gold, fade))
		var font := PlanStyle.font()
		var tp := edge - d * 30.0 + Vector2(-80.0, 32.0 if d.y < 0.5 else -22.0)
		draw_string_outline(font, tp, label, HORIZONTAL_ALIGNMENT_CENTER, 160.0, 14, 3, Color(0.02, 0.04, 0.08, 0.9 * fade))
		draw_string(font, tp, label, HORIZONTAL_ALIGNMENT_CENTER, 160.0, 14, Color(gold, fade))
		draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	# 발밑 고리 (입체 화면은 눕힌 타원)
	var flat := Vector2(1.0, 0.5) if projection is IsoProjection else Vector2.ONE
	draw_set_transform(feet, 0.0, flat)
	draw_arc(Vector2.ZERO, (20.0 + pulse * 8.0) / z, 0.0, TAU, 36, Color(color.lightened(0.3), (0.9 - pulse * 0.5) * fade), 2.5 / z, true)
	draw_arc(Vector2.ZERO, 14.0 / z, 0.0, TAU, 36, Color(gold, 0.8 * fade), 2.0 / z, true)
	draw_set_transform(Vector2.ZERO)
	# 머리 위 말풍선: 노란 원 + 꼬리 + 무전기, 맥박치듯 커졌다 작아짐
	var r := (13.0 + pulse * 2.0) / z
	var bub := head - Vector2(0, 16.0 / z)
	draw_colored_polygon(PackedVector2Array([bub + Vector2(-5.0 / z, r * 0.7), bub + Vector2(5.0 / z, r * 0.7), bub + Vector2(0, r + 7.0 / z)]), Color(gold, fade))
	draw_circle(bub, r + 2.0 / z, Color(0.06, 0.09, 0.14, 0.85 * fade))
	draw_circle(bub, r, Color(gold, fade))
	TeamStrip.draw_radio_icon(self, bub, 7.0 / z, Color(0, 0, 0, fade))
	var font := PlanStyle.font()
	var fs := maxi(8, roundi(14.0 / z))
	var tp := bub + Vector2(-80.0 / z, -r - 6.0 / z)
	draw_string_outline(font, tp, label, HORIZONTAL_ALIGNMENT_CENTER, 160.0 / z, fs, maxi(1, roundi(3.0 / z)), Color(0.02, 0.04, 0.08, 0.9 * fade))
	draw_string(font, tp, label, HORIZONTAL_ALIGNMENT_CENTER, 160.0 / z, fs, Color(gold, fade))


## 마우스를 올린 조: 두 대원 둘레에 팀 색 윤곽 + 이름. 가려진 대원도 윤곽선으로 비쳐 보인다 (화면 크기 고정)
func _draw_hover() -> void:
	if sim != null and hover_commander and hover_crew < 0:
		# 지휘관: 대원처럼 머리 위에 이름
		var cm := sim.command.commander
		var coff := _floor_off(cm.level)
		if coff != NOT_SHOWN and not cm.aboard:
			var cz := get_canvas_transform().get_scale().x
			var cvp := _view_params()
			var cp := projection.to_screen(cm.pos, projection.pick_height_m) + coff - Vector2(0, cvp.pick_h_px * 0.95 / cz)
			draw_string(PlanStyle.font(), cp + Vector2(-80.0 / cz, 0), "현장지휘관 (%s)" % sim.command.commander_title, HORIZONTAL_ALIGNMENT_CENTER, 160.0 / cz,
				maxi(8, roundi(14.0 / cz)), Color(1, 1, 1, 0.95))
	if hover_crew < 0 or sim == null:
		return
	var c := sim.units.get_crew(hover_crew)
	if c == null:
		return
	var z := get_canvas_transform().get_scale().x
	var vp := _view_params()
	var name_at := Vector2.ZERO
	var offs := _floor_offsets()
	for ff in c.members():
		if not offs.has(ff.level) or ff.aboard:
			continue
		# 몸을 감싸는 타원은 그리지 않는다 (2026-11-26 사용자: 필요 없고 자리도 맞지 않는다 — 계산상 위치에 그려 배치 자리와 어긋났다).
		# 잡힐 조는 이름만 머리 위에
		var p := projection.to_screen(ff.pos, projection.pick_height_m) + (offs[ff.level] as Vector2) - Vector2(0, vp.pick_h_px * 0.4 / z)
		name_at = p - Vector2(0, vp.pick_h_px * 0.55 / z)
	var label := sim.units.crew_name(c)
	draw_string(PlanStyle.font(), name_at + Vector2(-60.0 / z, 0), label, HORIZONTAL_ALIGNMENT_CENTER, 120.0 / z, maxi(8, roundi(14.0 / z)), Color(1, 1, 1, 0.95))


# --- 안내 흐름 (P4-5, 2026-11-11 사용자 결정): 조를 고르면 고를 수 있는 곳이 노랗게 ---

## 안내 흐름을 쓰는가: 조를 골랐고, 다른 지시 모드가 아니며, 보기 전용이 아님
func _guiding() -> bool:
	return sim != null and mode == Mode.NONE and not selected.is_empty() and not commander_selected and not sim.view_only


func _outside_crews() -> Array[int]:
	var out: Array[int] = []
	for id in selected:
		if not sim.command.interior.crew_inside(id):
			out.append(id)
	return out


## 마우스 아래의 누를 수 있는 것 (매 프레임, 가볍게).
## 볼 곳(외벽 층·다른 층·바깥 땅)은 늘 노랗게 (좌클릭). 분대를 고르면 우클릭 대상(진입구·층)도 노랗게.
## 계단은 지도에서 고르지 않는다 — 갈리면 질문 카드(STAIR-01)로 묻는다 (2026-11-17)
func _update_guide(mouse_world: Vector2, crew_under: int) -> void:
	var entry: EntryPoints.Entry = null
	var floor_lv := -99
	var view := Vector2i(-99, 0)
	var room := -1
	var over_map := crew_under < 0 and mode == Mode.NONE
	var cell := projection.to_cell(mouse_world)
	# 우클릭 대상(문·창·소화전·송수구·펌프차): 진입구로 쓰는 문이면 진입구 안내가 맡는다
	var obj := _hover_obj(mouse_world) if crew_under < 0 else {}
	var entry_door := false
	if not obj.is_empty() and str(obj.kind) == "door" and sim.entries and _guiding() and _outside_crews().size() == selected.size():
		for en: EntryPoints.Entry in sim.entries.list:
			if en.opening == obj.get("opening"):
				entry = en
				entry_door = true
		if entry_door:
			# 진입구 문도 문 전체를 노랗게 (2026-12-08 사용자 결정) — 우클릭하면 이 문으로 들어가 그 층 임무
			obj["text"] = _entry_tip(entry)
			if mode == Mode.TARGET and not entry.opening.is_open:
				obj["text"] = "클릭: %s 문 개방 — 열고 입구에서 대기%s" % [entry.name, " (잠김 — 파괴 허가를 묻는다)" if entry.opening.locked else ""]
	if obj.hash() != _g_obj.hash():
		_g_obj = obj
		queue_redraw()
	if over_map and _guiding() and obj.is_empty() and not entry_door and _outside_crews().size() == selected.size() and sim.entries:
		entry = sim.entries.nearest(cell, level, ENTRY_PICK_CELLS)
	if over_map and entry == null and obj.is_empty():
		if shell_picker.is_valid():
			floor_lv = int(shell_picker.call(mouse_world))
		if floor_lv == -99 and view_picker.is_valid():
			view = view_picker.call(mouse_world)
		# 분대를 고른 채 지금 층의 건물 안: 우클릭하면 그 층 임무 지시 (방 단위는 없다)
		if floor_lv == -99 and view.x == -99 and _guiding() and sim.command.interior.indoor(level, cell):
			room = level
	var text := ""
	if floor_lv != -99:
		text = "%s — 클릭: 내부 보기" % sim.building.floor_name(floor_lv)
		if _guiding():
			text += " · 우클릭: %s 임무 지시" % sim.building.floor_name(floor_lv)
	if shell_hover.is_valid() and (floor_lv != _g_floor or text != _g_text):
		shell_hover.call(floor_lv, text)
	if entry != _g_entry or floor_lv != _g_floor or room != _g_room or view != _g_view or text != _g_text:
		_g_entry = entry
		_g_floor = floor_lv
		_g_view = view
		_g_text = text
		_g_room = room
		queue_redraw()
	elif _guiding() or view.x != -99:
		queue_redraw()  # 깜빡임


## 밖의 조가 쓸 진입구: 가고 있는 진입구, 없으면 가장 가까운 진입구
func entry_for(crew_id: int) -> EntryPoints.Entry:
	var ei := int(sim.command.approach.get(crew_id, -1))
	if ei >= 0 and ei < sim.entries.list.size():
		return sim.entries.list[ei]
	var c := sim.units.get_crew(crew_id)
	var best: EntryPoints.Entry = null
	for e in sim.entries.main_entries():
		if best == null or c.leader.pos.distance_to(Vector2(e.outside.x, e.outside.y)) < c.leader.pos.distance_to(Vector2(best.outside.x, best.outside.y)):
			best = e
	return best


func _mark(cell: Vector2) -> void:
	_marker_world = projection.to_screen(cell)
	_marker_start_ms = Time.get_ticks_msec()


## 진입 허가 뒤 층 묻기·계단 묻기: 안내 한 줄만 띄운다. 화면과 선택은 바꾸지 않는다 —
## 지휘관이 보고 싶은 곳을 직접 본다 (2026-11-16 사용자 결정)
func _watch_guide_events() -> void:
	var entries := sim.events.entries
	while _g_events < entries.size():
		var e := entries[_g_events]
		_g_events += 1
		if e.type != "floor_ask" or sim.view_only or mode != Mode.NONE:
			continue
		# 계단 묻기는 질문 카드(STAIR-01)가 맡는다 — 여기서는 층 묻기만 안내한다
		if e.type == "floor_ask":
			EventBus.command_mode_changed.emit("진입 허가 — %s: 분대 고르고 층 우클릭" % e.squad)


## 노랗게: 진입구(밖의 조), 마우스 아래 층
func _draw_guide() -> void:
	if sim == null or projection == null:
		return
	var z := get_canvas_transform().get_scale().x
	var font := PlanStyle.font()
	var t := Time.get_ticks_msec() / 1000.0
	var pulse := 0.6 + 0.4 * sin(t * 5.0)
	var gold := PlanStyle.ENTRY_POINT
	_draw_view_hover(z, font, pulse, gold)
	_draw_targets(z, gold)
	_draw_hover_obj(z, font, gold)
	if not _guiding():
		return
	# 진입구 (밖의 조가 있을 때)
	if not _outside_crews().is_empty() and sim.entries:
		for e in sim.entries.list:
			if e.level != level:
				continue
			var hot := e == _g_entry
			# 진입구 = 문 모양의 노란 틀 (2026-12-08 사용자 결정: 동그라미 대신 문 전체). 마우스를 댄 문은 _draw_hover_obj 가 진하게 칠한다.
			# 문 앞 칸에서 가까이 왔을 때(_g_obj 없이 진입구만 잡힌 경우)도 진하게
			var near_hot := hot and _g_obj.is_empty()
			# 고르는 동안만 (2026-12-22 사용자 결정): 분대를 고르면 진입구마다 얇은 노란 문틀, 마우스를 댄 문은 진하게(아주 옅게 채움),
			# 우클릭으로 지시하면 감춘다(다시 고르면 다시). 대원이 확인·개방·파괴 중인 문은 그리지 않는다 (문 여는 모습이 가려졌다)
			if sim.doors.task_of(e.opening) != null:
				continue
			if not hot and _entry_guides_off:
				continue
			_draw_opening_frame(e.opening, Vector2.ZERO, gold, (0.12 * pulse) if near_hot else 0.0, 0.95 if hot else 0.5 + 0.3 * pulse, (2.2 if hot else 1.4) / z)
			var p := projection.to_screen(Vector2(e.door) + Vector2(0.5, 0.5), FloorLayer.DOOR_TOP_M + 0.4)
			if hot or z >= 0.8:
				draw_string(font, p + Vector2(-110, -6) / z, e.name, HORIZONTAL_ALIGNMENT_CENTER, 220.0 / z, maxi(8, roundi(14.0 / z)), Color.WHITE)
			if near_hot:
				draw_string(font, p + Vector2(-160, -26) / z, _entry_tip(e), HORIZONTAL_ALIGNMENT_CENTER, 320.0 / z, maxi(8, roundi(14.0 / z)), gold.lightened(0.35))
			if hot:
				var side := sim.entries.side(e)
				var waiting := _waiting_at(e)
				var tip := "%s%s%s" % [sim.entries.smoke_text(e), " · " + side if side != "" else "", " · 대기: " + waiting if waiting != "" else ""]
				draw_string(font, p + Vector2(-110, 14) / z, tip, HORIZONTAL_ALIGNMENT_CENTER, 220.0 / z, maxi(8, roundi(13.0 / z)), gold.lightened(0.4))
	# 마우스 아래가 지금 층의 건물 안: 그 층 바닥 테두리 + '우클릭: 임무 지시' (방 단위는 없다)
	if _g_room >= 0 and _g_room == level:
		_draw_floor_box(level, Vector2.ZERO, Color(gold, 0.6 + 0.35 * pulse), 3.0 / z)
		var mouse := _to_world(get_viewport().get_mouse_position())
		draw_string(font, mouse + Vector2(16, -10) / z, "%s — 우클릭: 임무 지시" % sim.building.floor_name(level), HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(8, roundi(15.0 / z)), Color(gold.lightened(0.3), 0.95))


## 볼 곳 (좌클릭): 내부 화면에서 함께 보이는 다른 층 → 그 층 바닥 테두리, 바깥 땅 → 마우스 곁에 '외부 보기'
func _draw_view_hover(z: float, font: Font, pulse: float, gold: Color) -> void:
	if _g_view.x == -99:
		return
	var mouse := _to_world(get_viewport().get_mouse_position())
	var fs := maxi(8, roundi(15.0 / z))
	if _g_view.y == 1:
		draw_string(font, mouse + Vector2(16, -10) / z, "클릭: 외부 보기", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(gold.lightened(0.3), 0.95))
		return
	var off := _floor_off(_g_view.x)
	if off == NOT_SHOWN:
		return
	_draw_floor_box(_g_view.x, off, Color(gold, 0.6 + 0.35 * pulse), 3.0 / z)
	draw_string(font, mouse + Vector2(16, -10) / z, "%s — 클릭: 이 층 보기" % sim.building.floor_name(_g_view.x), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(gold.lightened(0.3), 0.95))


## 층을 가리킬 때의 노란 테두리: 바닥 사각형만이 아니라 그 층 바깥 외벽의 상자(바닥선·천장선·세로 모서리) (2026-11-26 사용자 결정 ④ —
## 바닥선은 벽·가구에 가려 잘 안 보였다). 뒤쪽 세로 모서리(북서)는 건물에 가려지는 쪽이라 그리지 않는다
func _draw_floor_box(lv: int, off: Vector2, col: Color, width: float) -> void:
	var fp := Rect2(sim.building.footprint(lv))
	var corners: Array[Vector2] = [fp.position, Vector2(fp.end.x, fp.position.y), fp.end, Vector2(fp.position.x, fp.end.y)]
	var h := FloorLayer.CEILING_M
	var low := PackedVector2Array()
	var high := PackedVector2Array()
	for c in corners:
		low.append(projection.to_screen(c, 0.05) + off)
		high.append(projection.to_screen(c, h) + off)
	# 얇은 노란 점선 (2026-11-26 사용자: 굵은 실선 대신 얇은 점선이 더 세련됨)
	var thin := width * 0.45
	var dash := width * 2.6
	for i in 4:
		var j := (i + 1) % 4
		draw_dashed_line(low[i], low[j], col, thin, dash)
		draw_dashed_line(high[i], high[j], col, thin, dash)
	for i in [1, 2, 3]:
		draw_dashed_line(low[i], high[i], col, thin, dash)
	# 벽 면을 아주 옅게 채워 층의 부피가 읽히게 (남·동 면)
	for face: Array in [[3, 2], [2, 1]]:
		draw_colored_polygon(PackedVector2Array([low[face[0]], low[face[1]], high[face[1]], high[face[0]]]), Color(col, 0.06))


## 진입구 앞에서 기다리는 조 이름 (없으면 "")
func _waiting_at(e: EntryPoints.Entry) -> String:
	var names := PackedStringArray()
	for id: int in sim.command.approach.keys():
		if int(sim.command.approach[id]) == e.index:
			var c := sim.units.get_crew(id)
			if c and not c.leader.is_moving():
				names.append(sim.units.crew_name(c))
	return ", ".join(names)
