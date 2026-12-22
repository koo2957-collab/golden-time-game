class_name Hud
extends Control
## 화면 정보: 게임 시계·배속·모드, 층 탭, 선택 정보, 명령 패널, 조작 안내,
## 열화상 범례, 개발용 화재 정보 패널. 지휘 화면(무전·상황보고·전략)은 command_ui.gd, 디브리핑은 debrief_ui.gd.

## 명령 카드 칸을 눌렀을 때 (Q W E R A S — 단축키와 같은 처리, P10-2)
signal card_key_pressed(key: String)
## 배속 단추 (1·2·4배) / 정지 단추 — World가 받아 현장 시계를 바꾼다 (2026-11-15)
signal speed_pressed(step: float)
signal pause_pressed
## 층 간격 넓히기(+1)·좁히기(-1) — 내부 화면 ↔ 외부 화면은 층 막대 모형으로 (층 = 내부, 땅판 = 외부 — 2026-12-11 '내부 보기' 단추 없앰)
## 내부 화면 층 수 단추: 한 화면에 맞춰 넣을 층 수 (1·2·3)
signal span_selected(span: int)
signal split_gap_step(dir: int)
## 지휘관 명령 칸의 단추를 눌렀을 때 (명령 id — data/commands.json commander_board·commander_tools)
signal board_pressed(id: String)

const DEBUG_REFRESH_S := 0.25
const SELECTION_REFRESH_S := 0.25
## 화면 위쪽에 알림으로 띄우는 사건. 대원이 무전으로 보고하는 사건(CommandSystem.REPORT_PRIORITY)은
## 무전 송신이 끝났을 때 무전 기록에 나온다. 무전은 알림 칩에 넣지 않는다 — 아래 가운데 무전 자막·머리 위 말풍선·긴급 띠가 맡는다 (2026-11-27)
const NOTICE_TYPES: Array[String] = [
	"hydrant_connected", "hydrant_disconnected", "supply_connected", "hose_laid", "hose_too_short",
	"hose_limit", "relay_too_far", "hydrant_full", "hydrant_too_far", "supply_too_far", "vehicle_moved_cut", "tank_empty", "vehicle_locked", "vehicle_blocked", "spray_unreachable",
	"door_opened", "door_closed", "door_forced", "door_cannot_close", "door_unreachable",
	"heat_blocked", "heat_retreat", "heat_stress_retreat", "heat_stress_high", "air_alarm", "scba_swapped",
	"victim_found", "victim_state", "victim_rescued", "victim_recovered", "ff_rescued", "rescue_pickup",
	"rescue_hose_crew", "exit_blocked", "search_done", "rollover_sign", "backdraft_sign", "backdraft", "flameover_sign", "flameover",
	"fgi_warning", "window_vented", "entry_wait", "entry_rejected", "entry_denied", "zone_set", "zone_rejected", "zone_warning", "triage_post_set", "victim_handover", "rescue_no_point", "rescue_need_point", "put_down_rejected", "ems_takeover", "triage_tagged", "withdraw", "auto_slow",
	"squad_dispatched", "staging_full", "order_en_route", "span_warning", "division_set", "division_cleared",
	"face_seen", "site_info_found", "clue_found", "witness_arrived", "statement", "ask_too_far", "ask_cancelled",
	"command_post", "report_updated", "overhaul_start",
	"emergency_cleared", "evacuation_ordered", "par_done", "par_no_response", "role_assigned", "role_reserved", "rit_deployed", "rit_more_needed", "rit_more_assigned", "squad_split", "squad_merged", "regroup_rejected", "solo_sent", "solo_done", "solo_back", "solo_rejected", "solo_order_rejected", "work_helped",
	"entry_factors", "order_unseen", "exit_air_low", "indoor_hydrant_empty", "command_unit_arrived", "chief_declared", "command_transferred", "lifeline_laid", "crew_disoriented", "crew_reoriented", "victim_refuge", "elevator_ride", "elevator_arrived", "elevator_far", "elevator_too_high", "monitor_start", "monitor_no_target", "monitor_too_far", "monitor_crew_inside", "ppv_start", "ppv_no_door", "ppv_carry", "ppv_fetch", "ppv_no_exhaust", "ppv_fire_push", "ppv_exhaust_order", "ppv_exhaust_none", "command_post_set", "post_danger", "forward_set", "command_mode", "zone_install_go", "zone_no_crew", "aerial_deploying", "aerial_deployed", "aerial_stowed", "aerial_debris", "aerial_out_of_reach", "aerial_no_target", "aerial_no_window", "aerial_busy", "aerial_rescue_start", "aerial_no_feed", "fire_not_found", "evac_priority", "evac_zone", "foam_start", "foam_done", "foam_victim", "rehab_rest", "rehab_checked", "staging2_set", "ems_crowded", "rit_misused", "tanker_idle", "hose_to_outlet", "plan_acquired", "panel_fire_floor", "plan_diff_found",
]
const DEBUG_EVENT_LINES := 8
const DEBUG_COLUMNS: Array[String] = ["구획", "단계", "상부℃", "하부℃", "연기층m", "O2%", "가스%", "열방출kW", "시야m", "FO℃"]

@onready var floor_tabs: VBoxContainer = $FloorTabs
@onready var selection_label: Label = $SelectionPanel/SelectionLabel

var sim: SimWorld
var mode_text := ""
var floor_bar: FloorBarView
var _floor_bar_fit_h := 0.0
## 층 막대 상자의 원래 x (옆 패널 창이 닫히면 돌아간다)
var _floor_tabs_x0 := -1.0
var _legend: Control
var _victim_panel: PanelContainer
var _debug_panel: PanelContainer
var _debug_cells: Array[Label] = []
var _debug_events: Label
var _debug_timer := 0.0
var _crew_ids: Array[int] = []
var _vehicle_ids: Array[int] = []
var _selection_timer := 0.0
var _victim_label: Label
## 명령 카드 (기획안 9-1, P10-2): 칸 Q W E R / A S. 분대는 경계·배연·대기·철수 — 임무는 층 우클릭 지시 창 (2026-11-17).
## 조·차량을 골랐을 때만 오른쪽 정보 창에 보인다 — 지휘관 명령은 아래 바의 네 묶음(board_groups)에 있다
var card: CommandCard
var _command_panel: VBoxContainer
var _card_title: Label
var _card_buttons: Array[CmdButton] = []
var _card_back: Button
## 위쪽 알림 칩 (2026-11-27 — 예전 노란 글자 _notice_label 대신 종류 아이콘·색·누르면 이동)
var notice_feed: NoticeFeed
var _events_seen := 0
var _commander_selected := false
var command_ui: CommandUi
var debrief: DebriefUi
var hint_ui: HintUi
## 화면 위 활동 단계 표시줄 (①~⑧, 지금 단계 강조)
## 위 가운데 상단 바: 시간 · 전략 · 지금 단계 · 바람 · 배속 (2026-11-30 — 예전 시계 글·상황 줄·단계 줄·배속 단추를 하나로)
var top_bar: TopBar
## 튜토리얼 시나리오에서만 만든다
var tutorial_ui: TutorialUi
## 아래 바 '조작(?)' 단추 — 튜토리얼 중에는 지금 단계 카드를 다시 띄운다
var help_button: CmdButton
## 오른쪽 위 '지휘 순서' 목록 (2026-12-22 사용자 결정): 지휘관을 고르거나 아무것도 고르지 않았을 때 — 4×3 지휘관 판 대신
var flow_panel: CommanderFlowPanel
## 목록만 있을 때 오른쪽 위 창 너비 (px)
const FLOW_ONLY_W := 300.0
var _side_sep: HSeparator
## 질문 카드 (화면 위쪽 가운데) — 전술상황판보다 뒤에 더해 위에 뜬다
var card_ui: CardUi
## 오른쪽 무전 기록 패널, 팀 초상 줄, 전술상황판 (기획안 9-2·9-2-1, P10-1)
var radio_log: RadioLogPanel
var team_strip: TeamStrip
var board: TacticalBoard
var _board_button: Button
## 화면 모드·조작 안내 한 줄 (왼쪽 위)
var _mode_label: Label


func setup(p_sim: SimWorld, on_floor_selected: Callable) -> void:
	sim = p_sim
	# 다시 하기로 중간부터 시작하면 그 전 사건은 알림으로 띄우지 않는다
	_events_seen = sim.events.entries.size()
	# 층 막대: 반투명 건물 입면 (R16)
	floor_bar = FloorBarView.new()
	floor_bar.setup(sim)
	floor_bar.tooltip_text = " "  # _get_tooltip이 칸마다 문구를 돌려준다
	floor_bar.floor_pressed.connect(on_floor_selected)
	floor_tabs.add_child(floor_bar)
	_build_split_controls()
	_build_top_bar()
	_mode_label = Label.new()
	_mode_label.position = Vector2(16, 12)
	_mode_label.custom_minimum_size = Vector2(560, 0)
	_mode_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mode_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mode_label.add_theme_font_size_override("font_size", 14)
	_mode_label.add_theme_color_override("font_color", Color("cbd5e1"))
	_mode_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_mode_label.add_theme_constant_override("outline_size", 4)
	add_child(_mode_label)
	_build_subtitles()
	_build_emergency()
	_build_legend()
	_build_debug_panel()
	card = CommandCard.new()
	_build_command_panel()
	notice_feed = NoticeFeed.new()
	add_child(notice_feed)
	notice_feed.setup(sim)
	_build_victim_panel()
	# 전술상황판은 지휘 창(command_ui)보다 아래에 깐다 — 상황판을 연 채로 지휘 창·질문 카드가 위에 뜬다
	board = TacticalBoard.new()
	add_child(board)
	command_ui = CommandUi.new()
	add_child(command_ui)
	command_ui.setup(sim)
	_build_console()
	board.setup(sim, command_ui)
	# 예전 오른쪽 상황판(무전+요약)은 숨기고 무전 기록 전용 패널로
	command_ui._radio_panel.visible = false
	radio_log = RadioLogPanel.new()
	add_child(radio_log)
	radio_log.setup(sim)
	command_ui.right_panel = radio_log
	team_strip = TeamStrip.new()
	add_child(team_strip)
	team_strip.setup(sim)
	radio_log._fold.visible = false
	_radio_urgent_seen = radio_log.urgent_total
	# 그리는 순서: 지도 위 패널들 < 전술상황판 < 지휘 창 < (나중에 더하는) 힌트·디브리핑·질문 카드
	move_child(board, get_child_count() - 1)
	move_child(command_ui, get_child_count() - 1)
	hint_ui = HintUi.new()
	add_child(hint_ui)
	debrief = DebriefUi.new()
	debrief.visible = false
	add_child(debrief)
	EventBus.selection_changed.connect(_on_selection_changed)
	EventBus.commander_selection_changed.connect(_on_commander_selection_changed)
	EventBus.vehicle_selection_changed.connect(_on_vehicle_selection_changed)
	EventBus.view_floor_changed.connect(_on_view_floor_changed)
	_on_selection_changed([])


func set_thermal_visible(on: bool) -> void:
	_legend.visible = on


func is_debug_visible() -> bool:
	return _debug_panel.visible


func set_debug_visible(on: bool) -> void:
	_debug_panel.visible = on
	if radio_log:
		radio_log.visible = not on
	_debug_timer = 0.0


func _process(delta: float) -> void:
	if sim == null:
		return
	# 시계(신고 후 경과, 기획안 4-4)·전략·단계·바람·배속(5-8)은 상단 바(TopBar)가 스스로 그린다 (2026-11-30)
	# 화면 모드·조작 안내는 왼쪽 위에 작게
	_mode_label.text = mode_text
	if notice_feed:
		# 알림은 상단 바의 왼쪽 끝에 맞춰 왼쪽 맞춤으로 쌓는다 (2026-11-30 사용자 — 화면 가운데 상단 바와 같은 줄)
		notice_feed.reset_size()
		var below := 56.0 if _emergency_button and _emergency_button.visible else 4.0
		if _urgent and _urgent.visible:
			below += _urgent.size.y + 6.0
		notice_feed.position = Vector2(roundf(_notice_left(notice_feed.size.x)), top_reserved_px() + below)
	_refresh_floor_bar(delta)
	_layout_console()
	_refresh_subtitles()
	_refresh_emergency()
	_update_notices(delta)
	_selection_timer -= delta
	if _selection_timer <= 0.0:
		_selection_timer = SELECTION_REFRESH_S
		_refresh_selection()
		_refresh_victims()
	if _debug_panel.visible:
		_debug_timer -= delta
		if _debug_timer <= 0.0:
			_debug_timer = DEBUG_REFRESH_S
			_refresh_debug()


func _on_view_floor_changed(level: int) -> void:
	var changed := floor_bar.current != level
	floor_bar.current = level
	floor_bar.queue_redraw()
	if changed and _interior_view:
		_show_floor_toast(level)


## 층을 바꾸면 화면 가운데에 층 이름을 크게 (2026-12-08 사용자: 모양이 같은 층은 몇 층인지 바로 알 수 없었다)
var _floor_toast: Label
var _floor_toast_tw: Tween
var _toast_s := -1.0
## 지금 내부 화면인가 (set_view_state)
var _interior_view := false


func _show_floor_toast(level: int) -> void:
	if _toast_s < 0.0:
		_toast_s = ViewParams.load_default().floor_toast_s
	var secs := _toast_s
	if secs <= 0.0:
		return
	if _floor_toast == null:
		_floor_toast = Label.new()
		_floor_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_floor_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_floor_toast.add_theme_font_size_override("font_size", 64)
		_floor_toast.add_theme_color_override("font_color", Color("fde68a"))
		_floor_toast.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		_floor_toast.add_theme_constant_override("outline_size", 10)
		add_child(_floor_toast)
	_floor_toast.text = sim.building.floor_name(level)
	_floor_toast.reset_size()
	var cx := command_ui.map_center_x() if command_ui else size.x * 0.5
	_floor_toast.position = Vector2(cx - _floor_toast.size.x * 0.5, size.y * 0.36 - _floor_toast.size.y * 0.5)
	_floor_toast.modulate.a = 1.0
	_floor_toast.visible = true
	if _floor_toast_tw:
		_floor_toast_tw.kill()
	_floor_toast_tw = create_tween()
	_floor_toast_tw.tween_interval(maxf(0.0, secs - 0.4))
	_floor_toast_tw.tween_property(_floor_toast, "modulate:a", 0.0, minf(0.4, secs))
	_floor_toast_tw.tween_callback(func() -> void: _floor_toast.visible = false)


func _on_selection_changed(crew_ids: Array[int]) -> void:
	_crew_ids = crew_ids
	_refresh_selection()


func _on_commander_selection_changed(selected: bool) -> void:
	_commander_selected = selected
	_refresh_selection()


func _on_vehicle_selection_changed(vehicle_ids: Array[int]) -> void:
	_vehicle_ids = vehicle_ids
	_refresh_selection()


func _refresh_victims() -> void:
	var lines: PackedStringArray = []
	for v in sim.rescue.victims:
		if not v.discovered:
			continue
		var room := sim.fire.compartment_at(v.level, floori(v.pos.x), floori(v.pos.y))
		var where := room.display_name() if room else ("바깥" if v.carried_by < 0 else "이송 중")
		if v.carried_by >= 0:
			where = "이송 중"
		var t := int(v.discovered_tick * SimClock.TICK_DT)
		var extra := ""
		var p := sim.ems.patient_of(v.id)
		if p and sim.ems.on_scene(p):
			where = v.dropoff if v.dropoff != "" else "바깥"
			extra = " · 분류 %s" % sim.ems.tag_name(p)
		lines.append("%s · %s · %s · 발견 %02d:%02d%s" % [v.label(), where, v.state_name(), floori(t / 60.0), t % 60, extra])
		# 구조·구급 흐름: 지금 단계 ▸ 다음에 할 일 (2026-12-07)
		var fl := sim.ems.flow(v)
		if str(fl.step) != "" and int(fl.index) >= 0:
			lines.append("   [%s] %s" % [fl.step, fl.next] if str(fl.next) != "" else "   [%s]" % fl.step)
	_victim_label.text = "요구조자 현황
" + "
".join(lines) if not lines.is_empty() else ""
	_victim_label.get_parent().visible = not lines.is_empty()


func _build_victim_panel() -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -436
	panel.offset_right = -16
	panel.offset_top = 150
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_victim_panel = panel
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_victim_label = Label.new()
	_victim_label.add_theme_font_size_override("font_size", 16)
	_victim_label.add_theme_color_override("font_color", Color("ffe082"))
	panel.add_child(_victim_label)
	add_child(panel)
	panel.visible = false


func _refresh_selection() -> void:
	# 오른쪽 정보 창은 무언가를 골랐을 때만 (2026-11-27: 글 대신 아이콘·막대 — SelectionModel·SelectionInfo)
	if side_panel:
		if _side_model == null:
			_side_model = SelectionModel.new(sim)
		var any := not _crew_ids.is_empty() or not _vehicle_ids.is_empty() or _commander_selected
		var m := _side_model.build(_crew_ids, _vehicle_ids, _commander_selected, _portrait_texture(_selected_kind()) if any else null)
		# 지휘 순서 목록: 지휘관을 골랐거나 아무것도 고르지 않았을 때 (기획안 — 선택을 풀면 지휘관 명령, 2026-12-22 사용자 결정)
		var flow_on := flow_panel != null and (not any or (_commander_selected and _crew_ids.is_empty() and _vehicle_ids.is_empty()))
		side_panel.visible = not m.is_empty() or flow_on
		side_info.visible = not m.is_empty()
		_side_sep.visible = not m.is_empty()
		if not m.is_empty():
			side_info.set_model(m)
		if flow_panel:
			flow_panel.visible = flow_on
		# 목록만 있을 때는 좁게
		side_panel.custom_minimum_size.x = SidePanelStyle.get_default().panel_w if not m.is_empty() else FLOW_ONLY_W
		side_panel.reset_size()
	# 선택 대상에 따라 명령 카드 세트가 바뀐다. 아무것도 안 고르면 카드는 숨는다. 지휘관 세트는 글쇠로만 쓰고 칸은 지휘 순서 목록이 대신한다
	card.set_target(card_set())
	_command_panel.visible = card.set_name != "" and not (flow_panel != null and flow_panel.visible)
	_refresh_card()
	_refresh_board()


## 고른 것 → 명령 카드 세트: 조(구급대면 ems) > 차량 > 없음("")
func card_set() -> String:
	if _commander_selected and _crew_ids.is_empty() and _vehicle_ids.is_empty():
		return "commander"
	if not _crew_ids.is_empty():
		# 업고 있거나 관찰 중이면 그와 관련된 명령만 (2026-12-19 사용자 결정)
		if _crew_ids.all(func(id: int) -> bool:
				var t := sim.rescue.carry_of(id)
				return t != null and t.kind == "victim" and t.carrying):
			return "carry"
		if _crew_ids.all(func(id: int) -> bool: return sim.ems.observing(id) >= 0):
			return "care"
		var squad := sim.units.squad_of_crew(_crew_ids[0])
		return "ems" if squad and squad.type == "구급대" else "team"
	if not _vehicle_ids.is_empty():
		return "vehicle"
	return ""


## 명령 카드 칸을 지금 상태로 다시 쓴다 (아이콘·이름·쓸 수 있는지·안 되는 이유·수행 중/대상 고르는 중)
func _refresh_card() -> void:
	if _card_title == null:
		return
	_card_title.text = card.title()
	var slots := card.slots()
	for i in _card_buttons.size():
		var b := _card_buttons[i]
		var it: Dictionary = slots[i]
		# 빈 칸은 그리지 않고, 줄 전체가 비면 그 줄을 접는다 (차량·구급 명령은 칸이 적다)
		var row := i / 4
		var row_empty := true
		for k in range(row * 4, row * 4 + 4):
			if not slots[k].is_empty():
				row_empty = false
		b.visible = not row_empty
		b.self_modulate.a = 0.0 if it.is_empty() else 1.0
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE if it.is_empty() else Control.MOUSE_FILTER_STOP
		if it.is_empty():
			b.set_item("", "", "", false, false)
			b.tooltip_text = ""
			b.disabled = true
			b.state = CmdButton.STATE_NONE
			continue
		b.set_item(str(it.id), str(it.label), CommandCard.KEYS[i], it.get("danger", false), it.get("act", true) == false)
		b.disabled = not card.is_enabled(it)
		var tip := "%s  [%s]" % [str(it.label), CommandCard.KEYS[i]]
		if str(it.get("hint", "")) != "":
			tip += "\n" + str(it.hint)
		if b.disabled:
			var why := card.reason(it)
			tip += "\n\n지금은 쓸 수 없음" + (": " + why if why != "" else "")
		b.tooltip_text = tip
		b.state = card.state(it)
	_card_back.visible = card.parent != ""


func show_notice(text: String) -> void:
	notice_feed.push(text, "info")


func _update_notices(delta: float) -> void:
	var entries := sim.events.entries
	while _events_seen < entries.size():
		var e := entries[_events_seen]
		_events_seen += 1
		if e.type in NOTICE_TYPES and notice_feed.shows(e.type) and not CommandSystem.REPORT_PRIORITY.has(e.type) and sim.command.observable(e):
			notice_feed.push_event(e)
	notice_feed.step(delta)


## 떠 있는 알림 글 (화면 점검용)
func notice_text() -> String:
	return notice_feed.feed_text()


func _build_command_panel() -> void:
	_command_panel = VBoxContainer.new()
	_command_panel.alignment = BoxContainer.ALIGNMENT_END
	var head := HBoxContainer.new()
	_card_title = Label.new()
	_card_title.add_theme_color_override("font_color", SidePanelStyle.DIM)
	_card_title.add_theme_font_size_override("font_size", 12)
	_card_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_card_title)
	_card_back = Button.new()
	_card_back.text = "◀ 뒤로 (Esc)"
	_card_back.flat = true
	_card_back.add_theme_font_size_override("font_size", 12)
	_card_back.focus_mode = Control.FOCUS_NONE
	_card_back.pressed.connect(func() -> void: card_key_pressed.emit("BACK"))
	head.add_child(_card_back)
	_command_panel.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	_command_panel.add_child(grid)
	for i in CommandCard.KEYS.size():
		var b := CmdButton.new()
		var key := CommandCard.KEYS[i]
		b.pressed.connect(func() -> void: card_key_pressed.emit(key))
		grid.add_child(b)
		_card_buttons.append(b)
	add_child(_command_panel)
	card.changed.connect(_refresh_card)


func _build_legend() -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -316
	panel.offset_right = -16
	panel.offset_top = 64
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "열화상"
	box.add_child(title)
	var bar := TextureRect.new()
	var tex := GradientTexture1D.new()
	tex.gradient = FireView.thermal_gradient()
	bar.texture = tex
	bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bar.stretch_mode = TextureRect.STRETCH_SCALE
	bar.custom_minimum_size = Vector2(280, 14)
	box.add_child(bar)
	var scale_row := HBoxContainer.new()
	var lo := Label.new()
	lo.text = "%d℃" % int(sim.fire.config.value("ambient_temp_c"))
	lo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hi := Label.new()
	hi.text = "%d℃ 이상" % int(FireView.THERMAL_MAX_C)
	scale_row.add_child(lo)
	scale_row.add_child(hi)
	box.add_child(scale_row)
	add_child(panel)
	panel.visible = false
	_legend = panel


func _build_debug_panel() -> void:
	_debug_panel = PanelContainer.new()
	_debug_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_debug_panel.position = Vector2(16, 64)
	var box := VBoxContainer.new()
	_debug_panel.add_child(box)
	var title := Label.new()
	title.text = "화재 정보 (개발용, F9)"
	box.add_child(title)
	var grid := GridContainer.new()
	grid.columns = DEBUG_COLUMNS.size()
	grid.add_theme_constant_override("h_separation", 14)
	box.add_child(grid)
	for col in DEBUG_COLUMNS:
		grid.add_child(_debug_label(col, Color("8fa1b3")))
	for c in sim.fire.comps:
		for col in DEBUG_COLUMNS:
			var label := _debug_label("", Color.WHITE)
			grid.add_child(label)
			_debug_cells.append(label)
	_debug_events = _debug_label("", Color("cbd5e1"))
	box.add_child(_debug_events)
	add_child(_debug_panel)
	_debug_panel.visible = false


func _debug_label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", color)
	return label


func _refresh_debug() -> void:
	var fire := sim.fire
	var n := DEBUG_COLUMNS.size()
	for ci in fire.comps.size():
		var c := fire.comps[ci]
		var values := [
			c.display_name(),
			c.stage_name(),
			"%.0f" % c.t_upper,
			"%.0f" % c.t_lower,
			"%.1f" % c.layer_depth,
			"%.1f" % c.o2_percent(),
			"%.1f" % c.gas_percent(),
			"%.0f" % c.q,
			"%.1f" % fire.visibility_m(c),
			"%.0f" % c.flashover_temp,
		]
		for k in n:
			var label := _debug_cells[ci * n + k]
			label.text = values[k]
			label.add_theme_color_override("font_color", Color("fca5a5") if c.flashed else Color.WHITE)
	var lines: PackedStringArray = []
	var entries := sim.events.entries
	for k in range(maxi(0, entries.size() - DEBUG_EVENT_LINES), entries.size()):
		lines.append(SimEventLog.describe(entries[k]))
	_debug_events.text = "\n".join(lines)


# --- R6a: 상황 배지·층 막대·무전 자막·긴급탈출 ---

var _floor_timer := 0.0


## 층 막대: 층마다 보이는 불·연기와 대원 수 (기획안 9-2). 맨 아래 층은 바깥 포함
func _refresh_floor_bar(delta: float) -> void:
	_floor_timer -= delta
	if _floor_timer > 0.0:
		return
	_floor_timer = 0.5
	var fire := {}
	var smoke := {}
	var grid := sim.fire.grid
	for i in grid.burning:
		if not sim.perception.enabled or sim.perception.seen_burning[i] == 1:
			fire[grid.cell_of(i).z] = true
	for c in sim.fire.comps:
		if c.layer_depth > 0.6 and (not sim.perception.enabled or sim.perception.room_visible(c)):
			smoke[c.level] = true
	var crews := {}
	for ff in sim.units.firefighters:
		if not ff.aboard:
			crews[ff.level] = int(crews.get(ff.level, 0)) + 1
	floor_bar.fire = fire
	floor_bar.smoke = smoke
	floor_bar.crews = crews
	floor_bar.queue_redraw()


## 무전 자막 줄 (2026-11-27 사용자 결정 — 무전은 여기 한 곳에, 말한 쪽 배지·이름): 화면 아래 가운데, 팀 초상화 줄 위 (2026-12-08, 기획안 9-2, SOP 107)
var radio_subtitles: RadioSubtitles
## 긴급 무전 띠 (대원 안전): 위 가운데 빨간 띠 + 위치 보기
var _urgent: PanelContainer
var _urgent_text: Label
var _urgent_badge: Control
var _urgent_left := 0.0
var _urgent_at := {}
const URGENT_SECONDS := 8.0


func _build_subtitles() -> void:
	radio_subtitles = RadioSubtitles.new()
	add_child(radio_subtitles)
	radio_subtitles.setup(sim)
	radio_subtitles.urgent.connect(_show_urgent)
	_urgent = PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.24, 0.04, 0.05, 0.94)
	st.border_color = RadioSubtitles.SAFETY_COLOR
	st.set_border_width_all(2)
	st.set_corner_radius_all(8)
	st.content_margin_left = 14
	st.content_margin_right = 16
	st.content_margin_top = 7
	st.content_margin_bottom = 7
	_urgent.add_theme_stylebox_override("panel", st)
	_urgent.mouse_filter = Control.MOUSE_FILTER_STOP
	_urgent.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_urgent.tooltip_text = "누르면 그 분대로"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_urgent.add_child(row)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(18, 26)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(func() -> void: TeamStrip.draw_radio_icon(icon, icon.size * 0.5 + Vector2(0, 2), 9.0, RadioSubtitles.SAFETY_COLOR))
	row.add_child(icon)
	var tag := Label.new()
	tag.text = "긴급 무전"
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_theme_font_size_override("font_size", 18)
	tag.add_theme_color_override("font_color", RadioSubtitles.SAFETY_COLOR)
	row.add_child(tag)
	_urgent_badge = Control.new()
	_urgent_badge.custom_minimum_size = Vector2(30, 30)
	_urgent_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_urgent_badge)
	_urgent_text = Label.new()
	_urgent_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_urgent_text.add_theme_font_size_override("font_size", 18)
	_urgent_text.add_theme_color_override("font_color", Color.WHITE)
	row.add_child(_urgent_text)
	var go := Label.new()
	go.text = "◎ 위치 보기"
	go.mouse_filter = Control.MOUSE_FILTER_IGNORE
	go.add_theme_font_size_override("font_size", 15)
	go.add_theme_color_override("font_color", Color("fecaca"))
	row.add_child(go)
	_urgent.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if not _urgent_at.is_empty():
				notice_feed.jump.emit(_urgent_at.pos, int(_urgent_at.lv))
			_urgent_left = 0.0
			_urgent.visible = false
			_urgent.accept_event())
	_urgent.visible = false
	add_child(_urgent)


## 대원 안전 무전: 위 가운데 빨간 띠 (URGENT_SECONDS 동안, 누르면 그 분대로)
func _show_urgent(speaker: String, body: String, color: Color, label: String, pos: Vector2, lv: int) -> void:
	_urgent_text.text = "%s — %s" % [speaker, body]
	_urgent_at = {} if pos.x < 0.0 else {"pos": pos, "lv": lv}
	for c in _urgent_badge.get_signal_connection_list("draw"):
		_urgent_badge.draw.disconnect(c.callable)
	_urgent_badge.draw.connect(func() -> void: RadioSubtitles.draw_badge(_urgent_badge, _urgent_badge.size * 0.5, 15.0, color, label))
	_urgent_badge.queue_redraw()
	_urgent_left = URGENT_SECONDS
	_urgent.visible = true
	_urgent.modulate.a = 1.0


## 떠 있는 긴급 띠 글 (화면 점검용, 없으면 "")
func urgent_text() -> String:
	return _urgent_text.text if _urgent.visible else ""


## 위쪽 알림(칩·긴급 무전 띠)의 왼쪽 끝 x: 화면 정가운데 상단 바의 왼쪽 끝에 맞춘다 (2026-11-30 사용자 — 상단 바와 같은 줄).
## w = 그 알림의 폭. 오른쪽 정보 창·무전 기록 자리에 닿으면 닿지 않을 만큼만 왼쪽으로, 왼쪽 옆 패널이 열려 있으면 그 오른쪽으로
func _notice_left(w: float) -> float:
	var x: float = top_bar.position.x if top_bar else size.x * 0.5 - w * 0.5
	x = minf(x, _notice_right() - w)
	# 왼쪽 옆 패널 창과 튜토리얼 안내판(창 옆으로 비켜 있으면 상단 바 아래까지 온다, 2026-12-07)은 피한다
	var left := maxf(command_ui.side_panel_right(), 0.0)
	return maxf(x, left + 8.0)


## 알림이 넘지 않을 오른쪽 끝 x (오른쪽 정보 창·무전 기록 자리 앞)
func _notice_right() -> float:
	return command_ui.map_center_x() * 2.0 - 8.0


func _refresh_subtitles() -> void:
	radio_subtitles.refresh()
	var bottom := console.position.y if console else size.y - 120.0
	radio_subtitles.reset_size()
	# 아래 왼쪽, 명령 막대 바로 위 (2026-12-22 사용자 결정 — 아래 가운데에 두니 위 가운데 알림과 위아래로 겹쳐 헷갈리고 현장을 가렸다.
	# 왼쪽은 층 막대·요구조자 현황이 있는 정보 쪽, 오른쪽은 명령 칸·무전 분대 자리). 줄 앞에는 아래 팀 초상과 같은 작은 카드
	radio_subtitles.position = Vector2(16.0, bottom - 8.0 - radio_subtitles.size.y)
	if _urgent.visible:
		_urgent_left -= get_process_delta_time()
		_urgent.modulate.a = clampf(_urgent_left, 0.0, 1.0)
		if _urgent_left <= 0.0:
			_urgent.visible = false
		# 왼쪽 끝을 상단 바·알림의 왼쪽 끝에 맞춘다 (2026-11-30). 글이 길어 오른쪽 창에 닿으면 두 줄로 접는다
		var left_x: float = top_bar.position.x if top_bar else 8.0
		var avail := _notice_right() - left_x
		var extra := _urgent.get_combined_minimum_size().x - _urgent_text.get_combined_minimum_size().x
		var one_line := _urgent_text.get_theme_font("font").get_string_size(_urgent_text.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			_urgent_text.get_theme_font_size("font_size")).x
		if one_line + extra > avail:
			_urgent_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_urgent_text.custom_minimum_size.x = maxf(200.0, avail - extra)
		else:
			_urgent_text.autowrap_mode = TextServer.AUTOWRAP_OFF
			_urgent_text.custom_minimum_size.x = 0.0
		_urgent.reset_size()
		_urgent.position = Vector2(roundf(_notice_left(_urgent.size.x)), top_reserved_px() + 4.0)


var _emergency_button: Button
var _vignette: Control
## 긴급탈출 컷인 (먹물 + 말한 사람 그림 + 빨간 글자 + 흔들림, 2026-12-07)
var cut_in: EmergencyCutIn


## 긴급탈출 상황: 화면 위쪽 큰 빨간 버튼(누르면 긴급탈출 지시 — 전원 철수), 화면 가장자리 붉은 비네트 (기획안 9-3)
func _build_emergency() -> void:
	_vignette = Control.new()
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.draw.connect(_draw_vignette)
	add_child(_vignette)
	_emergency_button = Button.new()
	_emergency_button.text = "⚠ 긴급탈출 — 눌러서 전원 긴급탈출 (RIT 투입은 무전 답으로)"
	_emergency_button.focus_mode = Control.FOCUS_NONE
	_emergency_button.custom_minimum_size = Vector2(620, 48)
	_emergency_button.add_theme_font_size_override("font_size", 18)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.75, 0.08, 0.08, 0.92)
	st.set_corner_radius_all(8)
	_emergency_button.add_theme_stylebox_override("normal", st)
	_emergency_button.pressed.connect(func() -> void: command_ui.order_issued.emit(CommandOrder.make("evacuate")))
	_emergency_button.visible = false
	add_child(_emergency_button)
	cut_in = EmergencyCutIn.new()
	cut_in.z_index = 50  # 다른 창보다 위에 (마우스는 통과)
	add_child(cut_in)
	cut_in.setup(sim)


func _refresh_emergency() -> void:
	var on := sim.command.safety.emergency() and not sim.ended()
	_emergency_button.visible = on
	_emergency_button.position = Vector2((size.x - _emergency_button.size.x) * 0.5, top_reserved_px() + 2.0)
	_vignette.queue_redraw()


## 위기 비네트: 긴급탈출이거나 최근 30초 안에 특수현상 징후가 있으면 화면 가장자리를 붉게
func _draw_vignette() -> void:
	var hot := sim.command.safety.emergency()
	if not hot:
		for t in ["rollover_sign", "backdraft_sign", "fgi_warning", "flameover_sign", "flameover", "collapse_sign", "jump_risk"]:
			var list := sim.events.of_type(t)
			if not list.is_empty() and (sim.clock.tick - int(list[-1].tick)) * SimClock.TICK_DT < 30.0:
				hot = true
	if not hot or sim.ended():
		return
	var pulse := 0.25 + 0.15 * sin(Time.get_ticks_msec() / 250.0)
	var r := Rect2(Vector2.ZERO, _vignette.size)
	for k in 6:
		var w := 6.0 * (k + 1)
		var c := Color(0.9, 0.1, 0.1, pulse * (1.0 - k / 6.0))
		_vignette.draw_rect(r.grow(-w + 6.0), c, false, 6.0)


# --- 아래 바 · 오른쪽 정보 창 (2026-11-14 결정, 프로스트펑크식) ---
# 아래 바: 지휘관 초상 + 지휘관 명령 네 묶음(누르면 세부 명령이 위에 펼쳐진다) + 전술상황판 + 확인 단추 + 팀 초상 줄 + 무전 기록 단추.
# 오른쪽: 조·차량·지휘관을 골랐을 때만 정보 창(그림 + 상태 + 명령 카드), 무전 단추를 켜면 그 아래에 무전 기록.
# 미니맵은 없앴다 — 층 이동은 층 막대, 보고된 평면도는 전술상황판.

## 지휘관 초상 단추를 눌렀을 때 (World가 지휘관을 고른다)
signal commander_pressed


# --- 배속 단추 (2026-11-15 사용자 결정: 기본 1배 + 정지·1·2·4배 — 프로스트펑크 방식) ---

## 위 가운데 시계 오른쪽: [정지] [1×] [2×] [4×]
var _speed_steps: Array = [1, 2, 4]


## 상단 바 (시간 · 전략 · 지금 단계 · 바람 · 배속). 전략을 누르면 지휘권 선언·전략 변경 창 (예전 시계 판 클릭과 같다)
func _build_top_bar() -> void:
	var entry: Variant = sim._phase_params.params.get("speed_steps")
	if entry is Dictionary and (entry as Dictionary).get("value") is Array:
		_speed_steps = entry["value"]
	top_bar = TopBar.new()
	add_child(top_bar)
	top_bar.setup(sim, _speed_steps)
	top_bar.strategy_pressed.connect(func() -> void: command_ui.open_command_dialog())
	top_bar.pause_pressed.connect(func() -> void: pause_pressed.emit())
	top_bar.speed_pressed.connect(func(step: float) -> void: speed_pressed.emit(step))


const BAR_H := 80.0
const BAR_BUTTON := Vector2(72, 64)
var console: PanelContainer
## 없앤 미니맵 자리 — 늘 null (World가 본다)
var minimap: MinimapView
var commander_button: Button
var _commander_ring: Control
var radio_button: CmdButton
## 무전 기록을 펴 두었는가 (기본은 접힘 — 무전은 자막과 무전 장면으로 본다)
var radio_open := false
var _radio_urgent_seen := 0
var side_panel: PanelContainer
## 오른쪽 창 위쪽 (초상·칩·막대·대원 줄 — 2026-11-27)
var side_info: SelectionInfo
var _side_model: SelectionModel


func _build_console() -> void:
	console = PanelContainer.new()
	# 오른쪽 정보 창과 같은 판 (2026-11-27 사용자: 지휘관 명령칸을 대원 명령칸과 같은 디자인으로)
	var style := StyleBoxFlat.new()
	style.bg_color = SidePanelStyle.BG
	style.border_color = SidePanelStyle.LINE
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(8)
	console.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	console.add_child(row)
	# 지휘관 초상
	commander_button = Button.new()
	commander_button.focus_mode = Control.FOCUS_NONE
	commander_button.custom_minimum_size = Vector2(64, 64)
	commander_button.tooltip_text = "현장지휘관 고르기 (`) · 땅 우클릭 = 이동"
	commander_button.pressed.connect(func() -> void: commander_pressed.emit())
	var face := TextureRect.new()
	face.texture = _portrait_texture("지휘")
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	commander_button.add_child(face)
	# 초상 테두리: 오른쪽 창 초상과 같은 노란 선 (지휘관을 고르면 진하게)
	var ring := Control.new()
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.draw.connect(func() -> void:
		ring.draw_rect(Rect2(Vector2(1, 1), ring.size - Vector2(2, 2)), Color(SidePanelStyle.get_default().accent, 1.0 if _commander_selected else 0.5), false,
			2.5 if _commander_selected else 1.5))
	commander_button.add_child(ring)
	_commander_ring = ring
	row.add_child(commander_button)
	row.add_child(_bar_sep())
	# 지휘관 명령 네 묶음
	_build_board(row)
	# 전술상황판
	row.add_child(_bar_sep())
	# 명령이 아닌 확인 단추와 조작 도움말 (같은 아이콘 칸)
	for it in CommandCard.load_tools():
		var t := _make_board_button(it)
		t.custom_minimum_size = BAR_BUTTON
		row.add_child(t)
	var help := _bar_button("help", "조작", $HelpLabel.text)
	# 튜토리얼 중에는 지금 단계 설명을 다시 띄운다 (2026-12-22 사용자 결정 — 왼쪽 위 안내판을 없앴다)
	help.pressed.connect(func() -> void:
		if tutorial_ui and tutorial_ui.active():
			tutorial_ui.reopen())
	help_button = help
	row.add_child(help)
	# 가운데는 비워 둔다 (팀 초상 줄이 그 위에 놓인다)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)
	# 전술상황판 · 무전 기록 단추
	_board_button = _bar_button("board", "상황판", "전술상황판 (Tab·M) — 보고된 것만")
	_board_button.pressed.connect(board.toggle)
	row.add_child(_board_button)
	radio_button = _bar_button("radio", "무전", "무전 기록 펴기·접기\n숫자 = 접은 동안 온 긴급 무전")
	radio_button.toggle_mode = true
	radio_button.toggled.connect(set_radio_open)
	row.add_child(radio_button)
	$HelpLabel.visible = false
	add_child(console)
	move_child(console, 0)
	_build_side_panel()


## 아래 바의 칸: 오른쪽 명령 칸과 같은 아이콘 칸 (CmdButton — 선 아이콘 + 아래 이름)
func _bar_button(kind: String, label: String, tip: String) -> CmdButton:
	var b := CmdButton.new()
	b.custom_minimum_size = BAR_BUTTON
	b.icon_px = 24.0
	b.set_item(kind, label, "", false, false)
	b.tooltip_text = tip
	return b


## 아래 바의 묶음 사이 가는 세로선
func _bar_sep() -> Control:
	var s := ColorRect.new()
	s.color = SidePanelStyle.LINE
	s.custom_minimum_size = Vector2(1, 0)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s


## 출동대 종류별 그림 (data/art.json portraits — 무전 장면과 같은 그림)
func _portrait_texture(kind: String) -> Texture2D:
	var portraits: Dictionary = SpriteArt.config().get("portraits", {})
	var path := str(portraits.get(kind, portraits.get("default", "")))
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


## 오른쪽 정보 창: 고른 조·차량·지휘관의 그림 + 상태 글 + 명령 카드(Q W E R / A S). 아무것도 안 고르면 숨는다
func _build_side_panel() -> void:
	side_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = SidePanelStyle.BG
	style.border_color = SidePanelStyle.LINE
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	side_panel.add_theme_stylebox_override("panel", style)
	side_panel.custom_minimum_size = Vector2(SidePanelStyle.get_default().panel_w, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	side_panel.add_child(box)
	side_info = SelectionInfo.new()
	box.add_child(side_info)
	var sep := HSeparator.new()
	sep.add_theme_color_override("separator", SidePanelStyle.LINE)
	box.add_child(sep)
	_side_sep = sep
	$SelectionPanel.visible = false
	# 고른 조·차량의 명령 카드
	_command_panel.get_parent().remove_child(_command_panel)
	_command_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_command_panel.visible = false
	box.add_child(_command_panel)
	flow_panel = CommanderFlowPanel.new()
	flow_panel.setup(sim)
	flow_panel.locked_fn = _locked
	flow_panel.pressed.connect(func(id: String) -> void: board_pressed.emit(id))
	flow_panel.visible = false
	box.add_child(flow_panel)
	side_panel.visible = false
	add_child(side_panel)
	move_child(side_panel, 1)


## 고른 것의 그림 종류: 지휘관 > 조(출동대 종류) > 차량
func _selected_kind() -> String:
	if _commander_selected:
		return "지휘"
	if not _crew_ids.is_empty():
		var squad := sim.units.squad_of_crew(_crew_ids[0])
		return squad.type if squad else "default"
	return "차량 운전원"


## 무전 기록 펴기·접기 (아래 바 무전 단추)
func set_radio_open(on: bool) -> void:
	radio_open = on
	if radio_button:
		radio_button.set_pressed_no_signal(on)
	if radio_log:
		_radio_urgent_seen = radio_log.urgent_total


## 화면 위쪽에서 시계·단계 표시줄이 차지하는 높이 (px) — World가 내부 화면을 맞출 때 뺀다
func top_reserved_px() -> float:
	if top_bar == null:
		return 56.0
	return top_bar.position.y + top_bar.size.y + 8.0


# --- 화면 전환 단추 (2026-11-14: 외부 화면 ↔ 내부 화면) ---

## 층 수 단추 세 개 (1개 층 / 2개 층 / 3개 층) — 하나만 눌린 채로 있다
var span_buttons: Array[Button] = []
var _span_row: HBoxContainer
var _split_row: HBoxContainer
var _split_label: Label


## 층 막대 아래: (내부 화면일 때) 층 수 단추, 층 간격 − +
func _build_split_controls() -> void:
	_span_row = HBoxContainer.new()
	_span_row.visible = false
	_span_row.add_theme_constant_override("separation", 2)
	var tips: Array[String] = [
		"고른 층만 크게",
		"두 층 함께 보기 (고른 층 + 위층)",
		"고른 층 + 위·아래층 함께",
	]
	for i in tips.size():
		var span := i + 1
		var b := Button.new()
		b.text = "%d개 층" % span
		b.toggle_mode = true
		b.button_pressed = span == 1
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 13)
		b.tooltip_text = tips[i]
		# 눌린 단추를 다시 눌러도 꺼지지 않는다 (셋 중 하나는 늘 켜져 있다)
		b.toggled.connect(func(on: bool) -> void:
			if on:
				span_selected.emit(span)
			else:
				b.set_pressed_no_signal(true))
		span_buttons.append(b)
		_span_row.add_child(b)
	floor_tabs.add_child(_span_row)
	_split_row = HBoxContainer.new()
	_split_row.visible = false
	for spec: Array in [["−", -1], ["+", 1]]:
		var dir: int = spec[1]
		var b := Button.new()
		b.text = spec[0]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(30, 26)
		b.tooltip_text = "층 간격 좁히기" if dir < 0 else "층 간격 넓히기"
		b.pressed.connect(func() -> void: split_gap_step.emit(dir))
		_split_row.add_child(b)
		if dir < 0:
			_split_label = Label.new()
			_split_label.add_theme_font_size_override("font_size", 13)
			_split_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_split_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_split_row.add_child(_split_label)
	floor_tabs.add_child(_split_row)


## 지금 화면을 단추에 반영한다 (World가 부른다): 내부 화면인가, 층 간격
func set_view_state(interior: bool, lift_px: float) -> void:
	_interior_view = interior
	if _span_row == null:
		return
	_span_row.visible = interior
	_split_row.visible = interior
	_split_label.text = "간격 %dpx" % roundi(lift_px)
	floor_tabs.reset_size()
	# 간격 줄이 막 보이게 됐을 때 자리 잡기를 다음 프레임까지 미루면 그 사이 층 막대 위에 겹쳐 클릭을 가로챈다 — 바로 정렬
	floor_tabs.notification(Container.NOTIFICATION_SORT_CHILDREN)


## 층 수 단추에 지금 값을 반영한다 (World가 부른다). 이 건물에 그만큼 이어진 층이 없으면 그 단추는 끈다
func set_span_state(span: int, max_span: int) -> void:
	for i in span_buttons.size():
		span_buttons[i].set_pressed_no_signal(i + 1 == span)
		span_buttons[i].disabled = i + 1 > max_span


# --- 지휘관 명령 (G3, 2026-11-14 결정) ---

## 펼친 묶음의 명령 칸 (3열)
const BOARD_BUTTON := Vector2(112, 62)
## 묶음 id(report·support·safety·zone) -> 아래 바 단추 / 세부 명령 목록 창
var board_groups: Dictionary = {}
var _flyouts: Dictionary = {}
## 지금 펼쳐진 묶음 ("" = 없음). 한 번에 하나만
var board_group_open := ""
## 명령 id -> Button (지휘관 명령·확인 단추)
var board_buttons: Dictionary = {}
## 이미 한 일이라 흐리게 둘 것인가 (명령 id -> bool). World가 넣는다
var board_done_fn: Callable
## 튜토리얼이 잠근 단추인가 (묶음·명령·확인 단추 id -> bool). World 가 넣는다 (2026-12-13)
var board_lock_fn: Callable
## 지휘관 명령 칸 상태 (명령 id -> CmdButton.STATE_*): 대상(구역·지휘소 자리)을 고르는 중이면 깜빡임 (2026-11-27)
var board_state_fn: Callable


## 아래 바에 보고·지원·안전·구역 네 묶음 단추를 놓는다 (data/commands.json commander_board).
## 묶음을 누르면 그 세부 명령이 단추 위에 펼쳐지고, 명령을 누르거나 다른 곳을 누르면 닫힌다.
## 무엇을 고르고 있든 늘 같은 자리에 있고, 때가 됐다고 나타나거나 빛나지 않는다 — 이미 한 일만 흐려진다.
## 일찍 눌러도 막지 않는다: 그대로 실행·기록되고 평가가 시점·순서를 본다
func _build_board(row: HBoxContainer) -> void:
	for g in CommandCard.load_board():
		var gid := str(g.id)
		var b := _bar_button(gid, str(g.label), "%s — 누르면 세부 명령이 위에 펼쳐집니다" % str(g.label))
		b.toggle_mode = true
		b.toggled.connect(func(on: bool) -> void: open_board_group(gid if on else ""))
		board_groups[gid] = b
		row.add_child(b)
		var fly := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color(SidePanelStyle.BG, 0.96)
		style.border_color = SidePanelStyle.LINE
		style.set_border_width_all(1)
		style.set_corner_radius_all(8)
		style.set_content_margin_all(10)
		fly.add_theme_stylebox_override("panel", style)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		var head := Label.new()
		head.text = "%s 명령" % str(g.label)
		head.add_theme_font_size_override("font_size", 12)
		head.add_theme_color_override("font_color", SidePanelStyle.DIM)
		box.add_child(head)
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 5)
		grid.add_theme_constant_override("v_separation", 5)
		box.add_child(grid)
		for it: Dictionary in g.get("items", []):
			grid.add_child(_make_board_button(it))
		fly.add_child(box)
		fly.visible = false
		add_child(fly)
		_flyouts[gid] = fly


## 묶음의 세부 명령 목록을 편다 ("" 이면 모두 닫는다)
func open_board_group(id: String) -> void:
	board_group_open = id if _flyouts.has(id) else ""
	for gid: String in _flyouts:
		(_flyouts[gid] as Control).visible = gid == board_group_open
		(board_groups[gid] as Button).set_pressed_no_signal(gid == board_group_open)
	_place_flyout()


## 펼쳐진 목록을 그 묶음 단추 바로 위에 놓는다
func _place_flyout() -> void:
	if board_group_open == "" or console == null:
		return
	var fly: Control = _flyouts[board_group_open]
	var b: Control = board_groups[board_group_open]
	fly.size = fly.get_combined_minimum_size()
	fly.position = Vector2(b.global_position.x - global_position.x, console.position.y - fly.size.y - 6.0)


## 펼쳐진 목록 밖을 누르거나 Esc 를 누르면 닫는다 (그 입력은 그대로 흘려보낸다)
func _input(event: InputEvent) -> void:
	if board_group_open == "":
		return
	if event.is_action_pressed("ui_cancel"):
		open_board_group("")
		return
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	if (_flyouts[board_group_open] as Control).get_global_rect().has_point(mb.position):
		return
	for gid: String in board_groups:
		if (board_groups[gid] as Control).get_global_rect().has_point(mb.position):
			return
	open_board_group("")


## 지도 오른쪽에서 정보 창·무전 기록 자리로 비워 두는 폭 (px). 창이 뜨고 사라져도 평면도가 가려지거나 움직이지 않게 늘 같은 값.
## World가 내부 화면을 맞출 때 이만큼 뺀다
func right_reserved_px() -> float:
	return 16.0 + SidePanelStyle.get_default().panel_w + 8.0


func _make_board_button(item: Dictionary) -> CmdButton:
	var b := CmdButton.new()
	var id := str(item.id)
	b.custom_minimum_size = BOARD_BUTTON
	b.set_item(id, str(item.label), "", item.get("danger", false), false)
	var hint := str(item.get("hint", ""))
	var key := CommandCard.commander_key_of(id)
	if key != "":
		hint += "\n단축키: ` 다음 %s" % key
	hint = hint.strip_edges()
	b.set_meta("hint", hint)
	b.tooltip_text = str(item.label) + ("\n" + hint if hint != "" else "")
	b.pressed.connect(func() -> void:
		board_pressed.emit(id)
		open_board_group(""))
	board_buttons[id] = b
	return b


func _locked(id: String) -> bool:
	return board_lock_fn.is_valid() and bool(board_lock_fn.call(id))


## 튜토리얼 단계가 바뀌면 바로 (잠금을 다시 칠한다)
func refresh_board() -> void:
	if sim != null:
		_refresh_board()


## 튜토리얼 화살표가 가리킬 단추 (묶음·명령·확인 단추 id, commander·board·radio·help) — 없으면 null
func tutorial_target(id: String) -> Control:
	if board_groups.has(id):
		return board_groups[id]
	if board_buttons.has(id):
		return board_buttons[id]
	match id:
		"commander":
			return commander_button
		"board":
			return _board_button
		"radio":
			return radio_button
	return null


## 이미 한 일(선언·지원 요청·완진 선언·이양)과 보기 전용에서는 흐리게
func _refresh_board() -> void:
	var targeting := {}
	for id: String in board_buttons:
		var b: CmdButton = board_buttons[id]
		var was_done: bool = board_done_fn.is_valid() and board_done_fn.call(id)
		b.done = was_done
		b.disabled = sim.view_only or was_done or _locked(id)
		b.state = int(board_state_fn.call(id)) if board_state_fn.is_valid() else CmdButton.STATE_NONE
		var hint := str(b.get_meta("hint", ""))
		b.tooltip_text = b.label_text + ("\n" + hint if hint != "" else "") + ("\n\n이미 했습니다" if was_done else "")
		if b.state == CmdButton.STATE_TARGET:
			targeting[id] = true
	# 대상을 고르는 중인 명령이 있으면 그 묶음 단추도 깜빡인다 (목록은 접혀 있으므로)
	for g in CommandCard.load_board():
		var on := false
		for it: Dictionary in g.get("items", []):
			if targeting.has(str(it.id)):
				on = true
		(board_groups[str(g.id)] as CmdButton).state = CmdButton.STATE_TARGET if on else CmdButton.STATE_NONE
		var gb := board_groups[str(g.id)] as CmdButton
		gb.disabled = _locked(str(g.id))
		if gb.disabled and board_group_open == str(g.id):
			open_board_group("")
	if _commander_ring:
		_commander_ring.queue_redraw()


## 왼쪽 열(층 막대)이 올라갈 수 있는 맨 위 (시계는 위 가운데로 옮겨 왼쪽 위는 비어 있다)
const LEFT_TOP := 24.0
## 튜토리얼 안내판 위 끝 (왼쪽 위 화면 모드 글 아래)


## 아래 바·위 가운데 시계·오른쪽 자리(정보 창·무전 기록)·왼쪽 열(층 막대·구조대상자·열화상 범례) 자리 잡기
func _layout_console() -> void:
	if console == null:
		return
	console.position = Vector2(8.0, size.y - BAR_H - 8.0)
	console.size = Vector2(size.x - 16.0, BAR_H)
	# 위 가운데: 상단 바는 화면 정가운데 (2026-11-30 사용자: 지도 영역 가운데는 왼쪽으로 쏠려 보였다. 폭이 작아 오른쪽 창과 겹치지 않는다)
	if top_bar:
		top_bar.size = top_bar.custom_minimum_size
		top_bar.position = Vector2(roundf((size.x - top_bar.size.x) * 0.5), top_bar.top)
	# 오른쪽 자리: 고른 것의 정보 창, 그 아래 (무전 단추를 켰으면) 무전 기록 (튜토리얼 안내판은 2026-12-07부터 왼쪽)
	var rx := size.x - SidePanelStyle.get_default().panel_w - 8.0
	var ry := 16.0
	if side_panel:
		side_panel.size = side_panel.get_combined_minimum_size()
		side_panel.position = Vector2(rx, ry)
		if side_panel.visible:
			ry += side_panel.size.y + 8.0
	if radio_log:
		radio_log.visible = radio_open and not _debug_panel.visible
		radio_log._scroll.custom_minimum_size.y = maxf(120.0, console.position.y - ry - 130.0)
		radio_log.size = radio_log.get_combined_minimum_size()
		radio_log.position = Vector2(rx, ry)
		# 접어 둔 동안 들어온 긴급 무전 수를 단추에 보인다
		if radio_open:
			_radio_urgent_seen = radio_log.urgent_total
		var missed := radio_log.urgent_total - _radio_urgent_seen
		radio_button.badge = maxi(0, missed)
	# 팀 초상 줄은 아래 바 가운데에
	if team_strip:
		team_strip.position = Vector2((size.x - team_strip.custom_minimum_size.x) * 0.5, console.position.y + (BAR_H - team_strip.custom_minimum_size.y) * 0.5)
		team_strip.size = team_strip.custom_minimum_size
	command_ui.board_bottom = console.position.y - 8.0
	_place_flyout()
	# 왼쪽 열 x: 왼쪽 옆 패널 창(지휘권 선언 등)이 열려 있으면 그 오른쪽 — 보며 내부·층을 바꿀 수 있게 (2026-11-27)
	if _floor_tabs_x0 < 0.0:
		_floor_tabs_x0 = floor_tabs.position.x
	var side_right := command_ui.side_panel_right()
	var col_x := side_right + 10.0 if side_right > 0.0 else _floor_tabs_x0
	var left_top := LEFT_TOP
	# 층 막대는 콘솔 위 공간의 60%까지 (아래에 구조대상자 현황·범례 자리)
	var bottom := console.position.y - 8.0
	if floor_bar:
		var max_h := (bottom - left_top) * 0.6
		if absf(max_h - _floor_bar_fit_h) > 4.0:
			_floor_bar_fit_h = max_h
			floor_bar.fit(max_h)
			floor_tabs.reset_size()
	# 층 막대는 위 표시줄과 아래 띠 사이의 위아래 가운데에 (2026-11-14 사용자 결정) — 가운데의 평면도와 눈높이를 맞춘다.
	# 막대 자체를 가운데에 두므로 그 아래 단추 줄이 나타나도 막대는 움직이지 않는다.
	# 아래에 단추·구조대상자 현황·범례가 들어갈 자리가 모자랄 때만 그만큼 위로 올린다
	var below := 0.0
	if _victim_panel and _victim_panel.visible:
		below += _victim_panel.size.y + 8.0
	if _legend and _legend.visible:
		below += _legend.size.y + 8.0
	var bar_h := floor_bar.size.y if floor_bar else floor_tabs.size.y
	var y0 := clampf((LEFT_TOP + bottom - bar_h) * 0.5, left_top, maxf(left_top, bottom - floor_tabs.size.y - below))
	floor_tabs.position.y = y0
	floor_tabs.position.x = col_x
	var y := y0 + floor_tabs.size.y + 8.0
	if _victim_panel:
		_victim_panel.position = Vector2(16.0, y)
		if _victim_panel.visible:
			y += _victim_panel.size.y + 8.0
	if _legend:
		_legend.position = Vector2(16.0, y)


# --- 성능 표시 (F12, 기획안 P14, R15) ---

var _perf: Label


func toggle_perf() -> void:
	if _perf == null:
		_perf = Label.new()
		_perf.add_theme_font_size_override("font_size", 14)
		_perf.add_theme_color_override("font_color", Color("a7f3d0"))
		_perf.add_theme_color_override("font_outline_color", Color.BLACK)
		_perf.add_theme_constant_override("outline_size", 4)
		_perf.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_perf.position = Vector2(16, 64)
		add_child(_perf)
		_perf.visible = false
	_perf.visible = not _perf.visible


## 조작 안내 문구 (게임 메뉴의 조작 도움말)
func help_text() -> String:
	return $HelpLabel.text


func perf_visible() -> bool:
	return _perf != null and _perf.visible


## fps · 프레임 ms · 시뮬레이션 ms · 그리기 호출 · 메모리
func update_perf(sim_ms: float) -> void:
	var fps := Engine.get_frames_per_second()
	_perf.text = "성능 (F12)  %d fps · 프레임 %.1fms · 시뮬레이션 %.1fms · 그리기 %d · 메모리 %dMB" % [fps,
		1000.0 / maxf(1.0, fps), sim_ms, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)]


## 지금 화면에 떠 있는 창(패널)들의 자리 — 무전한 분대를 그 창에 가리지 않는 곳에 세울 때 (CardUi.focus_spot, 2026-12-22).
## 무전 장면 자신과 화면 전체를 덮는 것은 빼고, 보이는 PanelContainer 만
func panel_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var full := get_viewport().get_visible_rect().size
	for n in find_children("*", "PanelContainer", true, false):
		var p := n as PanelContainer
		if not p.is_visible_in_tree() or card_ui.is_ancestor_of(p):
			continue
		var r := p.get_global_rect()
		if r.size.x <= 4.0 or r.size.y <= 4.0 or r.size.x >= full.x * 0.8:
			continue
		out.append(r)
	return out
