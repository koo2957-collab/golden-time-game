class_name CommandUi
extends Control
## 지휘 화면 요소:
##   출동 중 장면 (시작 시, DispatchUi), 지휘권 선언·최초 상황보고 양식 (SOP 101-2.1), 전략 변경 창 (106-2),
##   방어 전략 중 진입 명령 확인 창, 무전 기록 (107), 진입 현황 (201-3.7),
##   조직·지원 창: 지원 요청 (103-1.2), 단위대 지정·해제 (105-3.1), 통솔범위 표시 (105)
##   진술 창 (관계인 클릭, 202-1.2), 현장 정보 창 (F, 101-2.2), 상황 보완 보고 창 (101-2.2①),
##   둘러보기·현장지휘소 판정 표시 (102-2.2, 104-1.3), 활동 종료 선언 확인 창 (113-1.1, 200-4.1, 202-6.5)
##   대원 안전 (109, SSG 9, 108-1.4): 긴급탈출 지시·인원점검 버튼, 조직 창의 RIT·현장안전담당 지정, 긴급탈출 상황 표시
## 창이 열려 있는 동안 게임 시간은 멈춘다 (dialog_changed로 알린다). 단 지휘권 선언·상황 보완 보고 창은 멈추지 않는다
## (2026-12-17 사용자 결정: 360° 둘러보며 쓴다 — reporting()).

## 지휘 명령을 내릴 때 (world가 sim.issue로 넘긴다)
signal order_issued(order: CommandOrder)
## 창이 열리거나 닫힐 때
signal dialog_changed(open: bool)
## 종료 창을 열 때 (교육 모드 힌트)
signal end_dialog_opened
## 지휘권 선언에서 '지도에서 지휘소 고르기'를 골랐다 (P4-4) — 화면이 클릭을 받아 선언을 마친다
signal post_pick_requested(answers: Dictionary)

const RADIO_LINES := 6
## 오른쪽 전술상황판 폭 (기획안 9-2)
const RADIO_WIDTH := 540.0
const PLACEHOLDER := "— 선택 —"
const TEXT_COLOR := Color("e2e8f0")
const DIM_COLOR := Color("94a3b8")
const RADIO_COLOR := Color("a7f3d0")
const REFRESH_S := 0.2
const WARN_COLOR := Color("fca5a5")
## 관계인 진술 장면의 강조 색 (무전 = 하늘색, 판단 = 주황, 관계인 = 초록)
const WITNESS_COLOR := Color("86efac")

var sim: SimWorld
var _refresh := 0.0
var _radio_panel: PanelContainer
var _radio_label: Label
var _entry_label: Label
## 팀 카드 (조마다 한 줄: 위치·임무·공기·마지막 보고). 클릭 = 선택, 더블클릭 = 화면 이동 (R7c). 끌어다 놓기 임무는 없앴다 (2026-11-17)
var _team_box: VBoxContainer
var _team_buttons: Dictionary = {}  # 조 id -> Button
var _team_press := -1
## 팀 카드 클릭 (선택)·더블클릭(화면 이동)
signal team_selected(crew_id: int, focus: bool)
## 출동 중 장면 (기획안 4-4, 2026-11-14): 차가 달리는 동안 지령·상황실 요청·장비·조별 임무·차량 배치를 하나씩 묻는다.
## 도착하면 고른 것을 여기서 명령으로 내린다 (_arrive)
var dispatch: DispatchUi
var _report: PanelContainer
var _strategy: PanelContainer
var _confirm: PanelContainer
var _confirm_squads: Array[int] = []
var _report_submit: Button
## 지휘 위치 고르기 (P4-4): 0 지금 선 자리 / 1 지도에서 고르기
var _post_choice: ChipGroup
## 지휘 위치 칩마다 뜻: here 지금 선 자리 / zone 지도에 표시된 현장지휘소 자리 / map 지도에서 고르기
var _post_keys: Array[String] = []
## 지휘 위치를 직접 골랐는가 — 고르기 전에는 걷는 중이면 'A면 앞 자리'가 기본이 된다 (2026-12-17 사용자 결정)
var _post_picked := false
## 상황보고 양식 (2026-11-27 사용자 결정: 왼쪽 옆 패널 + 칩 — 바깥을 보며 체크). 하나 고르는 항목 / 여럿 고르는 항목
var _options: Dictionary = {}  # 항목 -> ChipGroup (하나)
var _checks: Dictionary = {}  # 항목 -> ChipGroup (여럿)
## 고르지 않아도 송신되는 참고 항목 -> ChipGroup (하나)
var _optional: Dictionary = {}
var _auto_labels: Dictionary = {}  # 항목 -> Label
var _report_bar: ProgressBar
var _report_count: Label
## 옆 패널로 여는 창 (가운데가 아니라 왼쪽, 아래 명령 바 위까지)
var _side_panels: Array[PanelContainer] = []
var _strategy_buttons: Array[Button] = []
var _span_label: Label
var _receo_label: RichTextLabel
var _todo_label: Label
var _board_title: Label
var _board_body: VBoxContainer
## 상황판 내용이 하단 콘솔에 닿지 않게 스크롤 (R7c)
var _board_scroll: ScrollContainer
## 상황판이 내려갈 수 있는 화면 y (HUD가 하단 콘솔 위로 맞춘다. 0이면 화면 끝)
var board_bottom := 0.0
var _fold_button: Button
## 전술상황판을 접었는가 (Tab)
var board_folded := false
## 처음 차량이 들어오는 간격 (data/command/phase_params.json arrival_gap_s)
var arrive_gap_s := 5.0
## 오른쪽 무전 기록 패널 (P10-1, Hud가 넣는다) — 알림·카드를 그 왼쪽 가운데에
var right_panel: Control
## 무전 기록 패널 오른쪽에 있는 것(지휘관 명령 기둥)이 차지하는 폭 — HUD가 넣는다
var right_inset := 0.0
var _org: PanelContainer
var _org_name: ChipGroup
var _org_supervisor: ChipGroup
var _org_members: ChipGroup
var _org_pick_box: VBoxContainer  # 단위지휘관·소속 출동대 칩 (창을 열 때마다 다시 만든다)
var _org_assign: Button
var _org_list: VBoxContainer
var _org_squads: Array[int] = []  # 단위지휘관 보기 순서 -> squad id
var _survey_label: Label
var _witness: PanelContainer
var _witness_index := -1
var _witness_title: Label
var _witness_status: Label
var _witness_answers: Label
## 관계인 답이 말하듯 한 문장씩 나온다 (2026-12-08)
var _witness_reveal := SpeechReveal.new()
var _witness_questions: VBoxContainer  # 질문 단추 (안 물은 것은 누르면 바로 묻고, 물은 것은 그 답을 다시 본다)
var _witness_move: Button
## 관계인 진술 장면 (2026-11-27 사용자 결정 — 무전 카드와 같은 먹물 장면): 뒤 어둡게 · 시민 그림 · 고른 질문 · 그 답
var _witness_shade: ColorRect
var _witness_portrait: TextureRect
var _witness_question: Label
## 지금 답을 보여 주는 질문 key (없으면 "")
var _witness_pick := ""
## 이 창에서 방금 물은 질문 (창이 떠 있는 동안 시계가 멈춰 명령이 다음 틱에 들어가므로, 답을 먼저 보여 준다)
var _witness_heard: Array[String] = []
var _info: PanelContainer
var _info_label: Label
var _update: PanelContainer
var _update_victims: ChipGroup
var _update_hazards: ChipGroup
## 보고 창 아래의 '무전 N건 대기' 줄 (두 창에 하나씩)
var _waiting_labels: Array[Label] = []
var _update_send: Button
var _end: PanelContainer
## 완진 선언 창 (노출된 곳 확인 목록)
var _all_clear: PanelContainer
var _all_clear_status: Label
var _end_warning: Label
var _end_status: Label
var _end_watch: ChipGroup
var _end_watch_box: VBoxContainer
## 안전 임무 창 (지휘관 명령 칸 '안전' ▸ RIT 지정·안전담당 지정): 조를 눌러 맡긴다
var _role: PanelContainer
var _role_kind := 0
var _role_title: Label
var _role_box: HFlowContainer


func setup(p_sim: SimWorld) -> void:
	sim = p_sim
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrive_gap_s = float(sim._phase_params.value("arrival_gap_s"))
	_build_radio_panel()
	dispatch = DispatchUi.new()
	add_child(dispatch)
	dispatch.setup(sim)
	dispatch.finished.connect(_arrive)
	_build_report()
	_build_strategy()
	_build_confirm()
	_build_org()
	_build_witness()
	_build_info()
	_build_update()
	_build_end()
	_build_all_clear()
	_build_role()


func _process(delta: float) -> void:
	if sim == null:
		return
	if _witness != null and _witness.visible:
		_witness_reveal.step(delta)
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = REFRESH_S
		_refresh_radio()
		# 지휘대 도착: 처음 한 번은 브리핑 창을 연다 (R13). 이양·완진 선언 단추는 지휘관 명령 칸에 늘 있다
		var t := sim.transfer
		# 대면하러 가는 동안 단추 글을 맞춘다 (도착하면 '브리핑하고 이양')
		if transfer_visible():
			_update_transfer()
		if reporting():
			_refresh_reporting()
		if t.arrived() and not t.transferred() and not _transfer_prompted and not any_dialog_open():
			_transfer_prompted = true
			open_transfer_dialog()


## 전술상황판 접기·펴기 (Tab). 접으면 제목(확인 필요 수)과 지휘 버튼만 남는다
func toggle_board() -> void:
	board_folded = not board_folded
	# 지휘 버튼은 하단 콘솔로 옮겼으므로(R6b) 접으면 제목만 남는다
	_board_scroll.visible = not board_folded
	_fold_button.text = "◀ 펴기 (Tab)" if board_folded else "▶ 접기 (Tab)"
	_radio_panel.reset_size()


## 상황판이 가리지 않는 지도 영역의 가운데 x (알림·질문 카드를 여기에 띄운다)
func map_center_x() -> float:
	# 무전 기록 패널 자리는 접거나 숨겨도 비워 둔다 (카드·알림 자리가 왔다 갔다 하지 않게)
	if right_panel:
		return (size.x - RadioLogPanel.WIDTH - 16.0 - right_inset) * 0.5
	if _radio_panel == null or not _radio_panel.visible:
		return size.x * 0.5
	return (size.x - _radio_panel.size.x - 16.0) * 0.5


## 확인 필요 항목: 아직 해결되지 않은 일 (기획안 9-2). 해결되면 사라진다. 지휘관이 아는 정보만 쓴다
func todo_items() -> Array[String]:
	var out: Array[String] = []
	var cmd := sim.command
	if cmd.safety.emergency():
		out.append("긴급탈출 상황 — 쓰러진 대원 구출 (RIT)")
	if sim.transfer.arrived() and not sim.transfer.transferred():
		out.append("지휘대 도착 — 지휘권 이양 브리핑 (SOP 112)")
	var waiting := sim.cards.queue.size()
	if waiting > 0:
		out.append("대원 판단 요청 %d건 대기" % waiting)
	for r: String in cmd.survey.reported_rooms:
		var room: Compartment = null
		for c in sim.fire.comps:
			if c.id == r:
				room = c
		if room and room.searched_tick < 0:
			out.append("%s — 구조대상자 제보, 미검색" % room.display_name())
	for p in sim.ems.patients:
		if p.stage == EmsSystem.Stage.WAITING and sim.ems.on_scene(p):
			out.append("%s — 처치 대기" % sim.rescue.victims[p.victim_id].label())
	if sim.gas.open and sim.gas.known(cmd.survey):
		out.append("%s 열림 — 차단 필요" % sim.gas.valve_text)
	if sim.power.live and sim.power.known(cmd.survey):
		out.append("%s 통전 중 — 차단 필요" % sim.power.panel_text)
	# 물탱크 25% 이하 (운전원 경고 무전, 기획안 5-4)
	for v in sim.units.vehicles:
		if v.is_pump() and v.tank_capacity > 0.0 and v.tank_l <= v.tank_capacity * 0.25 and v.hydrant < 0:
			out.append("%s 물 %d%% — 급수원 확인" % [sim.water._name(v), roundi(v.tank_l / v.tank_capacity * 100.0)])
	if sim.water.hydrants_out.size() > 0 and sim.events.of_type("hydrant_out").size() > 0 and sim.shuttle.tankers.is_empty():
		out.append("소화전 고장 — 물탱크차 순환보수 미지정")
	for lv: int in sim.shafts.hot:
		if not sim.shafts.checked.has(lv + 1) and sim.shafts.shaft_rooms.has(lv + 1):
			out.append("%s 샤프트 확인 필요" % sim.building.floor_name(lv + 1))
	for id: int in sim.falls.warned:
		if not sim.falls.jumped.has(id) and sim.rescue.victims[id].state == Victim.State.CONSCIOUS and sim.falls.mats.is_empty():
			out.append("%s 창가 — 공기안전매트 없음" % sim.rescue.victims[id].label())
	if sim.phases.knockdown_tick >= 0 and sim.phases.all_clear.is_empty() and sim.rekindle.spotted_cells().size() > 0:
		out.append("찾은 불씨 %d곳 — 잔불정리" % sim.rekindle.spotted_cells().size())
	return out


## 보고 창(지휘권 선언·최초 상황보고, 상황 보완 보고)이 열려 있는가 — 이 창은 현장 시계를 멈추지 않는다.
## 지휘관이 건물을 도는 동안 보이는 것을 체크한다 (2026-12-17 사용자 결정)
func reporting() -> bool:
	return _report.visible or _update.visible


## 현장 시계를 멈추는 창이 열려 있는가
func holds_clock() -> bool:
	return transfer_visible() or (any_dialog_open() and not reporting())


func any_dialog_open() -> bool:
	return dispatch.active or _report.visible or _strategy.visible or _confirm.visible or _org.visible \
		or _witness.visible or _info.visible or _update.visible or _end.visible or _all_clear.visible or _role.visible


## 지휘 버튼 / C: 선언 전이면 상황보고 양식, 선언 후면 전략 변경 창
func open_command_dialog() -> void:
	if any_dialog_open() or sim.command.is_declaring():
		return
	if sim.command.declared():
		_open(_strategy)
		var current := sim.command.effective_strategy()
		for i in _strategy_buttons.size():
			_strategy_buttons[i].disabled = i + 1 == current
	else:
		_default_post("here")
		_refresh_reporting()
		_update_submit()
		_open(_report)


## 보고 창이 열려 있는 동안에도 시계가 흐르므로 도착 출동대·지휘관 자리·기다리는 무전 수를 계속 맞춘다
func _refresh_reporting() -> void:
	_auto_labels["arrived"].text = sim.command.arrived_text()
	_auto_labels["commander"].text = "%s %s, %s" % [sim.command.commander.rank,
		sim.command.commander_title, sim.command.commander_position_text()]
	# 걷는 중에 송신하면 '지금 선 자리'는 지나가던 곳이 된다 → 걷기 시작하면 기본을 A면 앞 자리로 (다 돌아도 그대로)
	if _report.visible and not _post_picked and sim.command.commander.is_moving():
		_default_post("front")
	var n := sim.cards.queue.filter(func(c: CardSystem.Card) -> bool: return c.urgency != CardUi.URGENT).size()
	for l in _waiting_labels:
		l.text = "무전 %d건 대기 — 이 창을 닫으면 나옵니다" % n
		l.visible = n > 0


## 지휘 위치의 기본 칩 (직접 고른 뒤에는 바꾸지 않는다)
func _default_post(key: String) -> void:
	var i := _post_keys.find(key)
	if _post_picked or i < 0 or _post_choice.selected_index() == i:
		return
	_post_choice.select_index(i)
	_post_picked = false


## 지금 고른 지휘 위치 (here 지금 선 자리 · front A면 앞 · zone 표시된 자리 · map 지도에서 고르기)
func post_key() -> String:
	var i := _post_choice.selected_index()
	return _post_keys[i] if i >= 0 else "here"


## 지휘 위치 칩을 고른다 (조작 점검용)
func set_post_choice(key: String) -> void:
	_post_choice.select_index(_post_keys.find(key))


func _waiting_label() -> Label:
	var l := _label("", 13, SidePanelStyle.DIM)
	l.visible = false
	_waiting_labels.append(l)
	return l


## 상황 보완 보고 창 (지휘관 명령 칸 '보고'). 최초 상황보고 뒤에 쓴다
func open_update_dialog() -> void:
	if any_dialog_open():
		return
	_update_victims.clear()
	_update_hazards.clear()
	_refresh_reporting()
	_open(_update)


func report_visible() -> bool:
	return _report.visible


func all_clear_visible() -> bool:
	return _all_clear.visible


## 안전 임무 창 (지휘관 명령 칸 '안전'): 현장에 있는 조를 눌러 RIT·현장안전담당을 맡긴다. 맡은 조를 누르면 해제
func open_role_dialog(role: int) -> void:
	if any_dialog_open():
		return
	_role_kind = role
	_rebuild_role()
	_open(_role)


func role_visible() -> bool:
	return _role.visible


## 안전 임무 창에 보이는 조 (조작 점검용)
func role_crews() -> Array[int]:
	var out: Array[int] = []
	for b in _role_box.get_children():
		out.append(int(b.get_meta("crew")))
	return out


## 안전 임무 창에서 그 조를 누른다 (조작 점검용)
func pick_role_crew(crew_id: int) -> void:
	for b: Button in _role_box.get_children():
		if int(b.get_meta("crew")) == crew_id:
			b.pressed.emit()
			return


## 단위대 창 (지휘관 명령 칸 '지원' ▸ 단위대 지정): 단위대 지정·해제
func open_org_dialog() -> void:
	if any_dialog_open():
		return
	_rebuild_org()
	_open(_org)


func org_visible() -> bool:
	return _org.visible


## 단위대 지정 (조작 점검용): 이름·단위지휘관·소속 출동대를 고르고 지정한다
func assign_division(name: String, supervisor: int, members: Array[int]) -> void:
	_org_name.select_text(name)
	_org_supervisor.select_index(_org_squads.find(supervisor))
	for i in _org_squads.size():
		_org_members.buttons()[i].button_pressed = _org_squads[i] in members
	_submit_division()


## 관계인 진술 창 (관계인 클릭)
func open_witness(index: int) -> void:
	# 보고 창을 쓰다가 관계인에게 물을 수 있다 — 보고 창은 접어 둔다 (고른 칩은 남는다, 2026-12-17)
	if reporting():
		_close(_report)
		_close(_update)
	if any_dialog_open() or index < 0 or index >= sim.command.survey.witnesses.size():
		return
	_witness_index = index
	_witness_heard.clear()
	_witness_pick = ""
	_rebuild_witness()
	_open(_witness)
	# 무전 카드처럼 화면 가운데, 작은 화면이면 줄여서
	var k := minf(1.0, minf(size.x / (CardUi.SCENE.x + 40.0), size.y / (CardUi.SCENE.y + 40.0)))
	_witness.scale = Vector2(k, k)
	_witness.position = Vector2((size.x - CardUi.SCENE.x * k) * 0.5, maxf(20.0, (size.y - CardUi.SCENE.y * k) * 0.46))
	_witness_shade.visible = true


func witness_visible() -> bool:
	return _witness.visible


## 진술 창에서 그 질문 단추들을 누른다 (조작 점검용)
func ask_witness(questions: Array[String]) -> void:
	for q in questions:
		ask_question(q)


## 질문 단추를 누른다 (2026-11-27 사용자 결정): 안 물은 질문이면 바로 묻고, 그 질문의 답만 보인다.
## 이미 물은 질문이면 다시 묻지 않고 그 답을 다시 보여 준다
func ask_question(q: String) -> void:
	var survey := sim.command.survey
	if not _witness.visible:
		return
	var w := survey.witnesses[_witness_index]
	if not w.statements.has(q):
		return
	if not (w.asked.has(q) or q in _witness_heard):
		if not survey.in_ask_range(_witness_index):
			return
		order_issued.emit(CommandOrder.make("ask", [], _witness_index, Vector3i.ZERO, {"questions": [q] as Array[String]}))
		_witness_heard.append(q)
	_witness_pick = q
	_rebuild_witness()


## 진술 장면의 질문 단추 key (조작 점검용)
func witness_question_keys() -> Array[String]:
	var out: Array[String] = []
	for b in _witness_questions.get_children():
		if b.has_meta("q"):
			out.append(str(b.get_meta("q")))
	return out


## 진술 장면에 지금 보이는 답 (조작 점검용)
func witness_answer() -> String:
	return _witness_answers.text


## 관계인의 시민 그림 (data/art.json citizen_portraits): 시나리오 portrait > 이름 낱말 규칙 > default
static func citizen_portrait_path(w: Witness) -> String:
	var cfg: Dictionary = SpriteArt.config().get("citizen_portraits", {})
	var key := w.portrait
	if key == "":
		for r: Array in cfg.get("rules", []):
			if w.name.contains(str(r[0])):
				key = str(r[1])
				break
	if key == "":
		key = str(cfg.get("default", "man"))
	return str(cfg.get(key, ""))


## 현장 정보 창 (지휘관 명령 칸 옆 현장 정보 단추): 둘러보기·진술·물증 기록
func open_info_dialog() -> void:
	if any_dialog_open():
		return
	_info_label.text = _info_text()
	_open(_info)


func info_visible() -> bool:
	return _info.visible


## 열린 창을 모두 닫는다 (디브리핑으로 넘어갈 때)
func close_all() -> void:
	# 출동 중이면 도착 명령 없이 닫는다
	if dispatch.active:
		dispatch.cancel()
		if not any_dialog_open():
			dialog_changed.emit(false)
	for p in [_report, _strategy, _confirm, _org, _witness, _info, _update, _end, _all_clear, _role, _transfer]:
		if p:
			_close(p)
	_radio_panel.visible = false


## 활동 종료 선언을 확인하는 창 (조작 점검용으로도 쓴다)
func open_end_confirm() -> void:
	_close(_strategy)
	if not any_dialog_open():
		_rebuild_end()
		_open(_end)
		end_dialog_opened.emit()


func confirm_end() -> void:
	var watch := ""
	if _end_watch.selected_index() > 0:
		watch = _end_watch.selected_text()
	order_issued.emit(CommandOrder.make("end", [], 0, Vector3i.ZERO, {"watch": watch}))
	_close(_end)


## 종료 창의 감시 지정을 고른다 (조작 점검용): 0 지정 안 함, 1 관계자, 2부터 출동대 감시조
func set_end_watch(i: int) -> void:
	_end_watch.select_index(i)


## 출동 단계를 시작한다: 출동 중 장면과 준비판을 띄운다 (현장 시계는 도착할 때까지 멈춘다)
func show_dispatch() -> void:
	if sim.command.dispatch.is_empty():
		return
	dispatch.open()
	dialog_changed.emit(true)


func dispatch_visible() -> bool:
	return dispatch.active


## 출동 진행률 (0~1). 출동 중이 아니면 -1 (도시 위 소방차, P9-1)
func dispatch_progress() -> float:
	return dispatch.progress()


## 출동 중에 정한 선착 차량 배치 (보기 순서, 없으면 -1)
func dispatch_placement() -> int:
	return dispatch.placement_pick()


## Enter: 장면의 확인 단추, 결정을 모두 마쳤으면 남은 길을 건너뛰고 도착 (결정은 건너뛸 수 없다)
func close_dispatch() -> void:
	dispatch.enter()


## 양식의 답 (선택하지 않은 항목은 빈 문자열)
func report_answers() -> Dictionary:
	var a := {}
	for key: String in _options:
		a[key] = (_options[key] as ChipGroup).selected_text()
	for key: String in _checks:
		a[key] = (_checks[key] as ChipGroup).picked()
	for key: String in _optional:
		a[key] = (_optional[key] as ChipGroup).selected_text()
	a["strategy"] = CommandSystem.STRATEGY_NAMES.find(a["strategy"]) if a["strategy"] != "" else 0
	return a


## 양식 항목을 보기 글자로 고른다 (조작 점검용)
func set_report_choice(key: String, text: String) -> void:
	((_options[key] if _options.has(key) else _optional[key]) as ChipGroup).select_text(text)
	_update_submit()


func submit_report() -> void:
	var a := report_answers()
	if not _report_complete():
		return
	_close(_report)
	var key := post_key()
	if key == "front":
		# 선착대장이 내려 서는 자리와 같은 기준 (SOP 104-1.1·1.3). 차에 가리지 않는 곳이 없으면 가리는 곳이라도
		var p := sim.command.survey.front_post(true)
		if p.x < 0.0:
			p = sim.command.survey.front_post()
		if p.x >= 0.0:
			a["post"] = [floori(p.x), floori(p.y)]
	if key == "map":
		post_pick_requested.emit(a)
		return
	if key == "zone":
		var c := Rect2(sim.building.zone_rect("command_post")).get_center()
		a["post"] = [floori(c.x), floori(c.y)]
	order_issued.emit(CommandOrder.make("declare", [], 0, Vector3i.ZERO, a))


# --- 내부 ---

func _open(panel: PanelContainer) -> void:
	panel.visible = true
	if panel in _side_panels:
		_place_side(panel)
	else:
		panel.reset_size()
		panel.position = ((size - panel.get_combined_minimum_size()) / 2.0).floor()
	dialog_changed.emit(true)


## 옆 패널: 왼쪽, 출동 지령 창과 같은 높이에서 아래 명령 바 위까지 (내용이 길면 안에서 굴린다)
func _place_side(panel: PanelContainer) -> void:
	var st := SidePanelStyle.get_default()
	var bottom := (board_bottom if board_bottom > 0.0 else size.y) - st.dialog_bottom_gap
	panel.custom_minimum_size = Vector2(st.dialog_w, maxf(240.0, bottom - st.dialog_top))
	panel.reset_size()
	panel.position = Vector2(12.0, st.dialog_top)


## 열려 있는 옆 패널의 오른쪽 끝 화면 x (없으면 0) — HUD가 왼쪽 층 막대를 그 옆으로 비킨다
func side_panel_right() -> float:
	for p in _side_panels:
		if p.visible:
			return p.position.x + p.size.x
	return 0.0


func _close(panel: PanelContainer) -> void:
	if not panel.visible:
		return
	panel.visible = false
	if panel == _witness:
		_witness_shade.visible = false
	dialog_changed.emit(any_dialog_open())


func _report_complete() -> bool:
	return _report_left() == 0


## 아직 고르지 않은 (하나 고르는) 항목 수
func _report_left() -> int:
	var n := 0
	for key: String in _options:
		if not (_options[key] as ChipGroup).has_choice():
			n += 1
	return n


func _update_submit() -> void:
	if _report_submit:
		var left := _report_left()
		_report_submit.disabled = left > 0
		_report_submit.text = "무전 송신" if left == 0 else "무전 송신 (%d개 남음)" % left
		if _report_bar:
			_report_bar.max_value = _options.size()
			_report_bar.value = _options.size() - left
			_report_count.text = "%d / %d" % [_options.size() - left, _options.size()]


func _refresh_radio() -> void:
	var silent: PackedStringArray = []
	for id in sim.command.safety.par_no_response:
		var c := sim.units.get_crew(id)
		silent.append("%s (%s)" % [sim.units.crew_name(c), sim.building.floor_name(c.leader.level)])
	_par_alert.text = "⚠ 인원 점검 무응답: %s — 긴급탈출 상황 선포·RIT 투입을 판단하세요" % ", ".join(silent)
	_par_alert.visible = not silent.is_empty()
	var bottom := board_bottom if board_bottom > 0.0 else size.y - 16.0
	var room := maxf(160.0, bottom - 64.0 - 60.0)
	_board_scroll.custom_minimum_size = Vector2(RADIO_WIDTH, minf(_board_body.get_combined_minimum_size().y, room))
	_radio_panel.reset_size()
	_radio_panel.position = Vector2(size.x - _radio_panel.size.x - 16.0, 64.0)
	var radio := sim.command.radio
	var lines: PackedStringArray = ["무전 기록 (최근 순, 지휘망)" + ("   대기 %d건" % radio.queue.size() if not radio.queue.is_empty() else "")]
	if radio.current:
		lines.append("▶ 송신 중 %d%%  %s" % [roundi(radio.progress() * 100.0), radio.current.text()])
	# 무전과 답한 질문 카드("질문 → 내 답")를 시간 순으로 섞어 최근 것부터
	var items: Array = []
	var start := maxi(0, radio.history.size() - RADIO_LINES)
	for i in range(start, radio.history.size()):
		var m := radio.history[i]
		items.append([m.end_tick, m.text()])
	for e in sim.events.of_type("card_answered").slice(-RADIO_LINES):
		items.append([int(e.tick), "질문: %s → %s" % [e.title, e.option]])
	items.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for it in items.slice(0, RADIO_LINES):
		var t := int(int(it[0]) * SimClock.TICK_DT)
		lines.append("%02d:%02d  %s" % [floori(t / 60.0), t % 60, it[1]])
	# 작전망: 단위대마다 송신 중이거나 마지막 무전 한 줄
	for d in sim.command.org.divisions:
		var r := d.radio
		var last := "(무전 없음)"
		if r.current:
			last = "▶ %d%%  %s" % [roundi(r.progress() * 100.0), r.current.text()]
		elif not r.history.is_empty():
			last = r.history[-1].text()
		lines.append("[%s · %s] %s" % [r.channel, d.name, last])
	_radio_label.text = "\n".join(lines)
	_entry_label.text = _entry_text()
	_refresh_team_cards()
	var cmd := sim.command
	var n := cmd.direct_count()
	var span := "직접 지휘 %d (적정 %d, 한계 %d)" % [n, cmd.org.span_ideal, cmd.org.span_max]
	if n > cmd.org.span_ideal:
		span += " — 초과: 명령 %.0f초 지연. 단위대를 지정하세요 (지휘관 명령 칸 '지원')" % cmd.span_delay_s()
	if cmd.held_count() > 0:
		span += "  · 실행 대기 명령 %d건" % cmd.held_count()
	_span_label.text = span
	_survey_label.text = _survey_text()
	_receo_label.text = _receo_text()
	var todo := todo_items()
	_todo_label.text = "확인 필요\n" + "\n".join(todo.map(func(t: String) -> String: return "• " + t)) if not todo.is_empty() else ""
	_board_title.text = "전술상황판%s" % ("  · 확인 필요 %d" % todo.size() if not todo.is_empty() else "")
	_span_label.add_theme_color_override("font_color", WARN_COLOR if n > cmd.org.span_ideal else DIM_COLOR)


## 진입 현황: 출동대별 진입 허가, 건물 안 조와 공기 잔량
func _entry_text() -> String:
	var cmd := sim.command
	var lines: PackedStringArray = ["전략: %s%s" % [CommandSystem.STRATEGY_NAMES[cmd.strategy],
		"" if cmd.declared() else "  (지휘권 미선언)"]]
	if cmd.safety.emergency():
		lines.insert(0, "⚠ 긴급탈출 상황 — 무선 침묵 (SOP 109). 쓰러진 대원에게 RIT·가까운 조 투입 (우클릭)")
	var res := cmd.resources
	for squad in sim.units.squads:
		if squad.hidden:
			continue
		if res.is_en_route(squad.id):
			lines.append("%s: 현장 접근 중" % squad.name)
			continue
		var state := "진입 허가" if cmd.entry_allowed.has(squad.id) else ("진입 명령 송신 중" if cmd.entry_pending(squad.id) else "진입 대기")
		if not cmd.entry_order_required:
			state = "제한 없음"
		if res.is_staged(squad.id):
			state = "투입 무전 송신 중" if cmd.commit_pending(squad.id) else "대기1단계 (명령하면 투입)"
		var d := cmd.org.division_of(squad.id)
		if d:
			state += " · %s%s" % [d.name, " 지휘" if d.supervisor == squad.id else ""]
		var inside: PackedStringArray = []
		for c in squad.crews:
			var role := cmd.safety.role_of(c.id)
			if role != SafetySystem.Role.NONE:
				state += " · %s %s%s" % [sim.units.crew_short(c), "RIT" if role == SafetySystem.Role.RIT else "안전담당", " 투입" if cmd.safety.deployed.has(c.id) else ""]
			if not sim.building.cell(c.leader.level, floori(c.leader.pos.x), floori(c.leader.pos.y)) in BuildingData.OUTDOOR:
				var air := 1.0
				for m in c.list:
					air = minf(air, m.air_ratio())
				inside.append("%s %s 공기 %s" % [sim.units.crew_short(c), sim.building.floor_name(c.leader.level), Firefighter.bar_text(air)])
		# 조별 위치·공기는 아래 팀 카드에 (R7c)
		lines.append("%s: %s%s" % [squad.name, state, "  · 내부 %d조" % inside.size() if not inside.is_empty() else ""])
	for u in res.upcoming(sim.clock.tick):
		var eta := roundi(u.eta_s)
		lines.append("%s: %s 출동 중 — %s" % [u.name, u.reason,
			"약 %d분 %02d초 뒤 도착" % [eta / 60, eta % 60] if eta > 0 else "대기 장소 자리 기다림"])
	return "\n".join(lines)


## (숨김) 예전 오른쪽 상황판. P10-1에서 무전 기록은 RadioLogPanel, 요약·팀 카드·확인 필요는 TacticalBoard로 옮겼다. 여기서 만든 위젯을 그쪽이 가져다 쓴다. 접기
func _build_radio_panel() -> void:
	_radio_panel = PanelContainer.new()
	_radio_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radio_panel.position = Vector2(16, 64)
	_radio_panel.custom_minimum_size = Vector2(RADIO_WIDTH, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.07, 0.12, 0.72)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(8)
	_radio_panel.add_theme_stylebox_override("panel", style)
	var outer := VBoxContainer.new()
	_radio_panel.add_child(outer)
	var head := HBoxContainer.new()
	_board_title = _label("전술상황판", 17, Color("fdba74"))
	_board_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_board_title)
	_fold_button = _button("▶ 접기 (Tab)", toggle_board)
	head.add_child(_fold_button)
	outer.add_child(head)
	# 긴급 줄: 인원 점검 무응답 조 (P10-2). 접어도 보인다 — 정식 고정줄은 P10-1
	_par_alert = _label("", 16, Color("fca5a5"))
	_par_alert.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_par_alert.custom_minimum_size = Vector2(RADIO_WIDTH - 16, 0)
	_par_alert.visible = false
	outer.add_child(_par_alert)
	var box := VBoxContainer.new()
	_board_body = box
	_board_scroll = ScrollContainer.new()
	_board_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_board_scroll.add_child(box)
	outer.add_child(_board_scroll)
	_receo_label = RichTextLabel.new()
	_receo_label.bbcode_enabled = true
	_receo_label.fit_content = true
	_receo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_receo_label.custom_minimum_size = Vector2(RADIO_WIDTH - 16, 0)
	_receo_label.add_theme_font_size_override("normal_font_size", 15)
	box.add_child(_receo_label)
	box.add_child(_label("팀 현황", 15, Color("fdba74")))
	_entry_label = _label("", 14, TEXT_COLOR)
	box.add_child(_entry_label)
	_team_box = VBoxContainer.new()
	_team_box.add_theme_constant_override("separation", 2)
	box.add_child(_team_box)
	_todo_label = _label("", 15, WARN_COLOR)
	_todo_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_todo_label.custom_minimum_size = Vector2(RADIO_WIDTH - 16, 0)
	box.add_child(_todo_label)
	box.add_child(HSeparator.new())
	_radio_label = _label("", 14, RADIO_COLOR)
	_radio_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_radio_label.custom_minimum_size = Vector2(RADIO_WIDTH - 16, 0)
	box.add_child(_radio_label)
	_span_label = _label("", 15, DIM_COLOR)
	_span_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_span_label.custom_minimum_size = Vector2(RADIO_WIDTH - 16, 0)
	box.add_child(_span_label)
	_survey_label = _label("", 15, TEXT_COLOR)
	_survey_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_survey_label.custom_minimum_size = Vector2(RADIO_WIDTH - 16, 0)
	box.add_child(_survey_label)
	add_child(_radio_panel)


## 현장 도착 (차가 현장 앞에 닿았거나 건너뜀): 출동 중에 고른 것을 명령으로 내린다 (기록·다시 하기 대상).
## 정하지 않은 것은 내리지 않는다 — 준비하지 않은 것 (2026-11-14 사용자 결정)
func _arrive() -> void:
	var r := dispatch.result()
	var early := sim.clock.tick <= Placement.MAX_TICK
	if bool(r.has_loadout) and sim.loadout.is_empty() and early:
		order_issued.emit(CommandOrder.make("loadout", [], 0, Vector3i.ZERO, {"items": r.loadout}))
	if int(r.placement) >= 0 and sim.command.placement.is_empty() and early:
		order_issued.emit(CommandOrder.make("placement", [], int(r.placement)))
	# 도착 후 임무 미리 정하기 (P9-1): 정한 조는 차에서 내리자마자 움직인다
	if not (r.preassign as Dictionary).is_empty():
		order_issued.emit(CommandOrder.make("preassign", [], 0, Vector3i.ZERO, {"tasks": r.preassign}))
	# 출동 단계 카드(예비 소방용수·관계자 조치 요청): 도착한 뒤에 다시 묻지 않는다
	if not (r.cards as Dictionary).is_empty():
		order_issued.emit(CommandOrder.make("dispatch_answers", [], 0, Vector3i.ZERO, {"cards": r.cards}))
	# 차량이 지도 가장자리에서 한 대씩 들어온다 (펌프차 먼저, 기획안 6-1·P4-1)
	order_issued.emit(CommandOrder.make("arrive", [], 0, Vector3i.ZERO, {"gap_s": arrive_gap_s}))
	dispatch.cancel()
	if not any_dialog_open():
		dialog_changed.emit(false)


func _build_report() -> void:
	# 옆 패널 (2026-11-27 사용자 결정: 가운데 창이 건물을 가려 바깥을 보며 체크할 수 없다 → 출동 지령 창과 같은 왼쪽 자리, 칩으로 한 번에 고르기)
	_report = _side_dialog("지휘권 선언 · 최초 상황보고", "SOP 101-2.1 · 시간은 계속 흐릅니다. 건물을 돌며 확인하세요.\n모르면 '확인 중'.")
	var head: VBoxContainer = _side_head(_report)
	var prog := HBoxContainer.new()
	prog.add_theme_constant_override("separation", 10)
	_report_bar = _progress_bar()
	_report_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prog.add_child(_report_bar)
	_report_count = _label("", 13, SidePanelStyle.DIM)
	prog.add_child(_report_count)
	head.add_child(prog)
	var body := _side_body(_report)
	var opts := CommandSystem.REPORT_OPTIONS
	_row_auto(body, "① 도착 출동대", "arrived")
	_row_option(body, "② 연소 상황", "fire", sim.command.fire_options())
	_row_option(body, "② 구조대상자", "victims", opts.victims)
	_row_option(body, "③ 건물 용도", "use", opts.use)
	_row_option(body, "③ 층수", "floors", opts.floors)
	_row_option(body, "③ 건축 구조", "structure", opts.structure)
	_row_checks(body, "④ 위험 요소 (여럿 · 없으면 비움)", "hazards", opts.hazards)
	_row_auto(body, "⑤ 지휘권 선언", "commander")
	# 지휘 위치 = 현장지휘소 (SOP 101-2.1⑤, 104). 선언하면 고정지휘 (P4-4)
	body.add_child(_row_title("⑤ 지휘 위치 (지휘소)"))
	# 지도에 현장지휘소 자리 표시가 있으면 그 자리도 고를 수 있다 (2026-12-13 사용자 결정 — 기본은 지금 선 자리, 위치 판단은 그대로 평가)
	var post_texts: Array[String] = ["지금 선 자리"]
	_post_keys = ["here"]
	if sim.command.survey.front_post().x >= 0.0:
		post_texts.append("A면 앞 자리")
		_post_keys.append("front")
	if sim.building.zone_rect("command_post").size.x > 0:
		post_texts.append("표시된 현장지휘소 자리")
		_post_keys.append("zone")
	post_texts.append("지도에서 고르기 (송신 뒤 클릭)")
	_post_keys.append("map")
	_post_choice = ChipGroup.new().setup(post_texts)
	_post_choice.select_index(0)
	_post_choice.changed.connect(func() -> void: _post_picked = true)
	# 지휘 위치는 늘 하나 — 고른 칩을 다시 눌러 풀면 '지금 선 자리'로
	_post_choice.changed.connect(func() -> void:
		if not _post_choice.has_choice():
			_post_choice.select_index(0))
	body.add_child(_post_choice)
	_row_checks(body, "⑥ 소방 활동 (여럿)", "activities", opts.activities)
	_row_option(body, "⑦ 전략", "strategy", ["공격", "방어", "병행"])
	_row_option(body, "⑧ 지원 요청", "support", opts.support)
	# 차량 진입·회차는 2025년판 8개 항목에 없다 (SOP 101-2.1 — docs/sop2025_gap.md A5): 골라도 되고 비워도 되는 참고 항목
	body.add_child(_row_title("참고 · 차량 진입·회차 (8개 항목 밖 — 비워도 됩니다)"))
	var access := ChipGroup.new().setup(opts.access)
	body.add_child(access)
	_optional["access"] = access
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	var cancel := _button("취소  Esc", func() -> void: _close(_report))
	cancel.custom_minimum_size = Vector2(130, 42)
	buttons.add_child(cancel)
	_report_submit = _button("무전 송신", submit_report)
	_report_submit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_accent_button(_report_submit)
	buttons.add_child(_report_submit)
	_side_outer(_report).add_child(_waiting_label())
	_side_outer(_report).add_child(buttons)
	_update_submit()


func _build_strategy() -> void:
	_strategy = _card_dialog("전략 변경", "SOP 106-2 · 무전으로 전 대원에게 전파합니다")
	var body := _card_body(_strategy)
	var notes := ["내부 진입해 검색·진압", "외부에서 연소 확대 방지 · 내부 대원 철수", "내부 진입과 외부 방어를 함께"]
	for i in 3:
		var s := i + 1
		var b := _choice_button(CommandSystem.STRATEGY_NAMES[s], notes[i], func() -> void:
			order_issued.emit(CommandOrder.make("strategy", [], s))
			_close(_strategy))
		body.add_child(b)
		_strategy_buttons.append(b)
	_card_outer(_strategy).add_child(_button_row([_button("취소  Esc", func() -> void: _close(_strategy))]))


func _build_confirm() -> void:
	_confirm = _card_dialog("방어 전략 중 진입", "SOP 106-2.1.3 · 방어 전략에서는 내부 진입을 하지 않습니다")
	var l := _label("병행 전략으로 바꿔 전파하고 진입 명령을 내리시겠습니까?", 17, SidePanelStyle.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_body(_confirm).add_child(l)
	var go := _button("병행으로 바꾸고 진입", func() -> void:
		order_issued.emit(CommandOrder.make("strategy", [], CommandSystem.Strategy.COMBINED))
		order_issued.emit(CommandOrder.make("entry", _confirm_squads))
		_close(_confirm))
	_accent_button(go)
	go.custom_minimum_size = Vector2(220, 42)
	_card_outer(_confirm).add_child(_button_row([_button("취소  Esc", func() -> void: _close(_confirm)), go]))


func _build_org() -> void:
	_org = _side_dialog("단위대 지정", "SOP 105 · 출동대장 한 명이 출동대를 묶어 지휘합니다.\n단위대는 통솔범위에서 1로 셉니다.")
	var body := _side_body(_org)
	body.add_child(_row_title("단위대"))
	_org_name = ChipGroup.new().setup(Organization.division_names(sim.building))
	_org_name.changed.connect(_update_org_assign)
	body.add_child(_org_name)
	_org_pick_box = VBoxContainer.new()
	_org_pick_box.add_theme_constant_override("separation", 6)
	body.add_child(_org_pick_box)
	_org_assign = _button("단위대 지정 (무전)", _submit_division)
	_accent_button(_org_assign)
	_org_assign.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_spacer(6))
	body.add_child(_org_assign)
	body.add_child(_spacer(8))
	body.add_child(_row_title("현재 단위대"))
	_org_list = VBoxContainer.new()
	_org_list.add_theme_constant_override("separation", 6)
	body.add_child(_org_list)
	_side_outer(_org).add_child(_button_row([_button("닫기  Esc", func() -> void: _close(_org))]))


## 창을 열 때마다 현장 출동대·단위대에 맞춰 다시 만든다
func _rebuild_org() -> void:
	var cmd := sim.command
	_org_squads.clear()
	for c in _org_pick_box.get_children():
		_org_pick_box.remove_child(c)
		c.queue_free()
	var names: Array[String] = []
	for squad in sim.units.squads:
		if not cmd.resources.on_scene(squad.id):
			continue
		_org_squads.append(squad.id)
		names.append(squad.name)
	var bosses: Array[String] = []
	for n in names:
		bosses.append("%s 대장" % n)
	_org_pick_box.add_child(_row_title("단위지휘관"))
	_org_supervisor = ChipGroup.new().setup(bosses)
	_org_supervisor.changed.connect(_update_org_assign)
	_org_pick_box.add_child(_org_supervisor)
	_org_pick_box.add_child(_row_title("소속 출동대 (여럿)"))
	_org_members = ChipGroup.new().setup(names, true)
	_org_pick_box.add_child(_org_members)
	_org_name.clear()
	if _org_name.buttons().size() > 0:
		_org_name.select_index(0)
	_update_org_assign()
	for c in _org_list.get_children():
		_org_list.remove_child(c)
		c.queue_free()
	if cmd.org.divisions.is_empty():
		_org_list.add_child(_label("없음 — 모든 출동대를 현장지휘관이 직접 지휘", 15, SidePanelStyle.MUTED))
	for d in cmd.org.divisions:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var members: PackedStringArray = []
		for id in d.squads:
			members.append(sim.units.squads[id].name)
		var l := _label("%s — 지휘 %s 대장 · 소속 %s · %s" % [d.name, sim.units.squads[d.supervisor].name, "·".join(members), d.radio.channel], 15, SidePanelStyle.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var dname := d.name
		var b := _button("해제", func() -> void:
			order_issued.emit(CommandOrder.make("division_clear", [], 0, Vector3i.ZERO, {"name": dname}))
			_close(_org))
		b.custom_minimum_size = Vector2(70, 34)
		row.add_child(b)
		_org_list.add_child(row)


func _update_org_assign() -> void:
	if _org_assign:
		_org_assign.disabled = not _org_name.has_choice() or _org_supervisor == null or not _org_supervisor.has_choice()


func _submit_division() -> void:
	var i := _org_supervisor.selected_index()
	if i < 0 or i >= _org_squads.size() or not _org_name.has_choice():
		return
	var supervisor := _org_squads[i]
	var members: Array[int] = []
	var btns := _org_members.buttons()
	for k in btns.size():
		if btns[k].button_pressed:
			members.append(_org_squads[k])
	order_issued.emit(CommandOrder.make("division", members, supervisor, Vector3i.ZERO, {"name": _org_name.selected_text()}))
	_close(_org)


## 대원 안전 + RECEO 상태판 (SOP 106-1.1② 전술적 우선순위, 208-1.1 RECEO). 확인한 정보 기준,
## 처리되지 않은 첫 줄을 '현재 우선'으로 강조한다.
func _receo_text() -> String:
	var lines: PackedStringArray = ["[color=#94a3b8]우선순위 (대원 안전 → RECEO)[/color]"]
	var marked := false
	for it: Array in receo_items():
		var mark := ""
		var color := "94a3b8"
		if it[0] and not marked:
			mark = "▶ "
			color = "fde68a"
			marked = true
		elif it[0]:
			color = "e2e8f0"
		lines.append("[color=#%s]%s%s: %s[/color]" % [color, mark, it[1], it[2]])
	lines.append("[color=#94a3b8]구역: %s[/color]" % zones_text())
	# 임시의료소장의 사상자 현황 보고 (무전으로 받은 것만, SOP 402-3.2.1)
	if not sim.knowledge.medical.is_empty():
		lines.append("[color=#fca5a5]사상자: %s[/color]" % str(sim.knowledge.medical.text))
	return "\n".join(lines)


## 우선순위 항목 [[해당하는가, 이름, 내용], …] — 대원 안전, R 구조, E 외부, C 확산, E 진압, O 잔불 순서.
## 전술상황판(화이트보드)도 이것으로 자기 색(마커)으로 쓴다
func receo_items() -> Array:
	var cmd := sim.command
	var b := sim.building
	var inside := 0
	var min_air := 1.0
	for ff in sim.units.firefighters:
		if not b.cell(ff.level, floori(ff.pos.x), floori(ff.pos.y)) in BuildingData.OUTDOOR:
			inside += 1
			min_air = minf(min_air, ff.air_ratio())
	var signs := 0
	for t in ["rollover_sign", "backdraft_sign", "fgi_warning", "flameover_sign", "flameover"]:
		for e in sim.events.of_type(t):
			if sim.clock.tick - int(e.tick) <= cmd.safety.factor_recent_ticks:
				signs += 1
	var possible := cmd.victim_truth() == "있음"
	var found := 0
	var saved := 0
	for v in sim.rescue.victims:
		if v.discovered:
			found += 1
		if v.state == Victim.State.RESCUED:
			saved += 1
	var unsearched := 0
	for c in sim.fire.comps:
		if c.searched_tick < 0 and not sim.fire.is_exposure_comp(c):
			unsearched += 1
	var rooms := {}
	var grid := sim.fire.grid
	for i in grid.burning:
		if not sim.perception.enabled or sim.perception.seen_burning[i] == 1:
			var p := grid.cell_of(i)
			var c := sim.fire.compartment_at(p.z, p.x, p.y)
			if c:
				rooms[c.index] = true
	var flashed := 0
	for c in sim.fire.comps:
		if c.flashed:
			flashed += 1
	var nozzles := 0
	for h in sim.water.hoses:
		if h.flowing:
			nozzles += 1
	var embers := sim.rekindle.spotted_cells().size()
	var ex := sim.exposure
	var exposure_text := "인접 건물 없음"
	var exposure_hot := false
	if ex.has_exposure():
		var r := ex.max_ratio()
		exposure_hot = r >= 0.2 or not ex.ignited.is_empty()
		exposure_text = "%s 연소 확대됨" % ex.label() if not ex.ignited.is_empty() else "%s 가열 %d%%" % [ex.label(), roundi(r * 100.0)]
	if sim.gas.has_gas():
		exposure_text += " · 가스 %s" % ("차단됨" if not sim.gas.open else "열림")
	if sim.power.has_power():
		exposure_text += " · 전기 %s" % ("차단됨" if not sim.power.live else "통전")
	var items := [
		[cmd.safety.emergency() or signs > 0 or (inside > 0 and min_air < 0.3), "안전",
			"%s내부 %d명%s%s" % ["⚠ 긴급탈출 · " if cmd.safety.emergency() else "", inside,
			" · 최저 공기 %s" % Firefighter.bar_text(min_air) if inside > 0 else "", " · 특수현상 징후 %d" % signs if signs > 0 else ""]],
		[(possible and (found > saved or unsearched > 0)) or sim.ems.waiting_count() > 0, "R 구조",
			"구조대상자 %s · 발견 %d · 구조 %d · 미검색 구획 %d%s" % ["가능성 있음" if possible else "없음", found, saved, unsearched,
			" · 처치 대기 %d" % sim.ems.waiting_count() if sim.ems.waiting_count() > 0 else ""]],
		[flashed > 0 or exposure_hot, "E 외부", "%s · %s" % ["창 화염 분출 가능 %d구획" % flashed if flashed > 0 else "징후 없음", exposure_text]],
		[rooms.size() > 1, "C 확산", "연소 확인 구획 %d" % rooms.size()],
		[rooms.size() > 0, "E 진압", "방수 중 관창 %d" % nozzles],
		[embers > 0, "O 잔불", "찾은 불씨 %d" % embers],
	]
	return items


## 상황판 외부 구역 한 줄 (P10-2 ⓑ): "안전구역 ✓ · 임시의료소 – · 진입통제선 – · 분류소 설치 중"
func zones_text() -> String:
	var z: ZoneSystem = sim.zones
	var parts: PackedStringArray = ["안전구역 %s" % ("✓" if z.has_safe() else "–")]
	if z.triage.x >= 0 and z.triage != z.casualty:
		parts.append("분류소 ✓ (임시의료소 대신)")
	else:
		# 의료소장이 그 자리에 차렸으면 '운영' (2026-12-13)
		parts.append("임시의료소 %s" % ("운영" if z.triage.x >= 0 else "✓" if z.casualty.x >= 0 else "–"))
		if not z.triage_setup.is_empty():
			parts.append("임시의료소 설치 중" if z.triage_setup.cell == z.casualty else "분류소 설치 중")
	if z.medical_chief >= 0:
		var mc := sim.units.get_crew(z.medical_chief)
		if mc:
			parts.append("의료소장 %s" % sim.units.crew_name(mc))
	parts.append("진입통제선 %s" % ("✓" if z.line.size() == 2 else "–"))
	return " · ".join(parts)


## 둘러보기 현황과 현장지휘소 판정 한 줄
func _survey_text() -> String:
	var survey := sim.command.survey
	var faces: PackedStringArray = []
	for key in survey.face_keys():
		faces.append("%s%s" % [key, "✓" if survey.face_seen(key) else "–"])
	var p := survey.post
	var text := "둘러보기 %s" % " ".join(faces)
	if not p.is_empty():
		text += "  ·  지휘 위치: 관찰 %s%s · 안전 %s (건물에서 %.1fm) · 동선 %s" % [p.observe,
			"(%s면)" % p.faces if p.faces != "" else "", p.safety, p.distance_m, p.route]
	return text


## 출동 정보 (P9-1): 상황실 지령 줄 + 출동 중 요청 결과
func dispatch_info_text() -> String:
	var lines: PackedStringArray = ["출동 정보"]
	for l in sim.command.dispatch.get("lines", []):
		lines.append("· " + str(l))
	for e in sim.events.entries:
		if e.type in ["dispatch_request", "relay_fire_location"] or (e.type == "gas_shutoff" and str(e.get("crew", "")).contains("관계자")):
			lines.append("· " + SimEventLog.describe_text(e))
	return "\n".join(lines)


func _info_text() -> String:
	var survey := sim.command.survey
	# 출동 정보(지령 원문·출동 중 요청 결과)는 전술상황판에서 이 창으로 옮겼다 (2026-11-15: 상황판에는 중요한 것만)
	var lines: PackedStringArray = [dispatch_info_text(), "", _survey_text(), ""]
	if survey.log.is_empty():
		lines.append("아직 확인한 정보가 없습니다.")
	for entry in survey.log:
		var t := int(entry.tick * SimClock.TICK_DT)
		lines.append("%02d:%02d  [%s] %s — %s" % [floori(t / 60.0), t % 60, entry.kind, entry.source, entry.text])
	var hz := survey.known_hazards()
	lines.append("")
	lines.append("확인한 위험 요소: %s" % (", ".join(PackedStringArray(hz)) if not hz.is_empty() else "없음"))
	return "\n".join(lines)


## 관계인 진술 장면: 무전 카드와 같은 먹물 바탕 · 왼쪽 시민 그림 · 오른쪽 이름 → 고른 질문 → 그 답 → 둥근 질문 단추
func _build_witness() -> void:
	_witness_shade = ColorRect.new()
	_witness_shade.color = Color(0.02, 0.03, 0.05, 0.5)
	_witness_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_witness_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_witness_shade.visible = false
	add_child(_witness_shade)
	_witness = PanelContainer.new()
	_witness.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var scene := Control.new()
	scene.custom_minimum_size = CardUi.SCENE
	scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_witness.add_child(scene)
	var blot := TextureRect.new()
	blot.texture = CardUi._texture(CardUi.BLOT_PATH)
	blot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	blot.stretch_mode = TextureRect.STRETCH_SCALE
	blot.size = CardUi.SCENE
	blot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene.add_child(blot)
	_witness_portrait = TextureRect.new()
	_witness_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_witness_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_witness_portrait.position = Vector2(86, 118)
	_witness_portrait.size = Vector2(460, 382)
	_witness_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene.add_child(_witness_portrait)
	var box := VBoxContainer.new()
	box.position = Vector2(548, 84)
	box.custom_minimum_size = Vector2(CardUi.TEXT_W, 0)
	box.add_theme_constant_override("separation", 8)
	scene.add_child(box)
	var tag := _label("관계인 · 말은 틀릴 수도 있습니다 (SOP 101-2.2②)", 14, WITNESS_COLOR)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(tag)
	var orn := Control.new()
	orn.custom_minimum_size = Vector2(CardUi.TEXT_W, 14)
	orn.draw.connect(func() -> void: CardUi.draw_ornament(orn, WITNESS_COLOR))
	box.add_child(orn)
	_witness_title = _label("", 26, Color.WHITE)
	_witness_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_witness_title)
	_witness_question = _label("", 15, DIM_COLOR)
	_witness_question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_witness_question)
	_witness_answers = _label("", 20, Color("dcfce7"))
	_witness_answers.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_witness_answers.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_witness_answers.custom_minimum_size = Vector2(CardUi.TEXT_W, 84)
	_witness_answers.add_theme_constant_override("line_spacing", 5)
	box.add_child(_witness_answers)
	_witness_questions = VBoxContainer.new()
	_witness_questions.add_theme_constant_override("separation", 8)
	box.add_child(_witness_questions)
	_witness_status = _label("", 14, DIM_COLOR)
	_witness_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_witness_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_witness_status.custom_minimum_size = Vector2(CardUi.TEXT_W, 0)
	box.add_child(_witness_status)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	_witness_move = CardUi.pill(200)
	_witness_move.text = "지휘관 이동"
	_witness_move.pressed.connect(func() -> void:
		var w := sim.command.survey.witnesses[_witness_index]
		order_issued.emit(CommandOrder.make("commander_move", [], 0, Vector3i(floori(w.pos.x) + 1, floori(w.pos.y), 1)))
		_close(_witness))
	row.add_child(_witness_move)
	var close := CardUi.pill(160)
	close.text = "닫기  Esc"
	close.pressed.connect(func() -> void: _close(_witness))
	row.add_child(close)
	box.add_child(row)
	add_child(_witness)
	_witness.visible = false


func _rebuild_witness() -> void:
	var survey := sim.command.survey
	var w := survey.witnesses[_witness_index]
	_witness_title.text = w.label()
	_witness_portrait.texture = CardUi._texture(citizen_portrait_path(w))
	var near := survey.in_ask_range(_witness_index)
	_witness_status.text = "" if near else "지휘관이 가까이(3m) 가야 물을 수 있습니다 — '지휘관 이동'을 누르거나 관계인을 우클릭하세요."
	_witness_status.visible = not near
	_witness_move.visible = not near
	var heard: Array[String] = []
	for q: String in w.asked:
		heard.append(q)
	for q in _witness_heard:
		if not q in heard:
			heard.append(q)
	if _witness_pick != "" and _witness_pick in heard:
		_witness_question.text = str(SiteSurvey.QUESTIONS[_witness_pick])
		# 한 문장은 한 줄, 말하듯 한 문장씩 (같은 답을 다시 그릴 때는 처음부터 다시 하지 않는다)
		var said := "“%s”" % TextLines.split(str(w.statements[_witness_pick].get("text", "")).strip_edges())
		if said != _witness_answers.text:
			_witness_answers.text = said
			_witness_reveal.start(_witness_answers)
		_witness_answers.add_theme_color_override("font_color", Color("dcfce7"))
	else:
		_witness_question.text = ""
		_witness_answers.text = "물어볼 것을 고르세요." if near else ""
		_witness_answers.visible_characters = -1
		_witness_answers.add_theme_color_override("font_color", DIM_COLOR)
	for c in _witness_questions.get_children():
		_witness_questions.remove_child(c)
		c.queue_free()
	for q: String in SiteSurvey.QUESTIONS:
		if not w.statements.has(q):
			continue
		var key := q
		var b := CardUi.pill()
		var done := q in heard
		b.text = ("✓ " if done else "") + str(SiteSurvey.QUESTIONS[q])
		b.disabled = not near and not done
		if q == _witness_pick:
			var on := StyleBoxFlat.new()
			on.bg_color = Color(0.12, 0.22, 0.16, 0.95)
			on.set_corner_radius_all(22)
			on.set_border_width_all(2)
			on.border_color = WITNESS_COLOR
			on.content_margin_left = 22
			on.content_margin_right = 22
			on.content_margin_top = 9
			on.content_margin_bottom = 9
			for st: String in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(st, on)
		var dis := StyleBoxFlat.new()
		dis.bg_color = Color(0.07, 0.1, 0.13, 0.5)
		dis.set_corner_radius_all(22)
		dis.set_border_width_all(1)
		dis.border_color = Color(CardUi.LINE_COLOR, 0.2)
		b.add_theme_stylebox_override("disabled", dis)
		b.add_theme_color_override("font_disabled_color", Color(DIM_COLOR, 0.6))
		if done and q != _witness_pick:
			b.add_theme_color_override("font_color", DIM_COLOR)
		b.pressed.connect(func() -> void: ask_question(key))
		b.set_meta("q", q)
		_witness_questions.add_child(b)


func _build_info() -> void:
	_info = _side_dialog("현장 정보", "SOP 101-2.2, 202-2 · 둘러보기·진술·물증으로 확인한 것")
	_info_label = _label("", 16, SidePanelStyle.TEXT)
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_side_body(_info).add_child(_info_label)
	_side_outer(_info).add_child(_button_row([_button("닫기  Esc", func() -> void: _close(_info))]))


func _build_update() -> void:
	_update = _side_dialog("상황 보완 보고", "SOP 101-2.2① · 확인한 사실로 다시 보고합니다.\n전략은 그대로입니다.")
	var body := _side_body(_update)
	body.add_child(_row_title("② 구조대상자"))
	_update_victims = ChipGroup.new().setup(CommandSystem.REPORT_OPTIONS.victims)
	body.add_child(_update_victims)
	body.add_child(_row_title("④ 위험 요소 (여럿, 없으면 비움)"))
	_update_hazards = ChipGroup.new().setup(CommandSystem.REPORT_OPTIONS.hazards, true)
	body.add_child(_update_hazards)
	_update_send = _button("무전 송신", func() -> void:
		if not _update_victims.has_choice():
			return
		order_issued.emit(CommandOrder.make("update_report", [], 0, Vector3i.ZERO,
			{"victims": _update_victims.selected_text(), "hazards": _update_hazards.picked()}))
		_close(_update))
	_send_button(_update_send)
	_update_victims.changed.connect(func() -> void: _update_send.disabled = not _update_victims.has_choice())
	_update_send.disabled = true
	_side_outer(_update).add_child(_waiting_label())
	_side_outer(_update).add_child(_button_row([_button("취소  Esc", func() -> void: _close(_update)), _update_send], true))


func _build_end() -> void:
	_end = _side_dialog("활동 종료 선언", "SOP 113-1.1 · 활동을 끝내고 디브리핑으로 갑니다.\n남은 불·구조대상자는 그대로 평가됩니다.")
	var body := _side_body(_end)
	_end_warning = _label("", 15, WARN_COLOR)
	_end_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_end_warning)
	body.add_child(_row_title("인원점검 (SOP 200-4.1)"))
	_end_status = _label("", 16, SidePanelStyle.TEXT)
	_end_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_end_status)
	body.add_child(_row_title("재발화 감시 (SOP 202-6.5)"))
	_end_watch_box = VBoxContainer.new()
	body.add_child(_end_watch_box)
	var go := _button("종료하고 디브리핑", confirm_end)
	_send_button(go)
	_side_outer(_end).add_child(_button_row([_button("취소  Esc", func() -> void: _close(_end)), go], true))


## 활동 종료 선언 경고 (기획안 8-3, P11-1): 완진 전 · 연소 중으로 본 구역 · 발화층·직상층 등 미검색 구역.
## 지휘관이 아는 정보만 쓴다. 비어 있으면 작전 완료로 끝난다
func end_warnings() -> PackedStringArray:
	var out: PackedStringArray = []
	if sim.phases.all_clear.is_empty():
		out.append("⚠ 아직 완진 선언 전입니다.\n그대로 종료하면 지금 상태로 평가합니다 (완진 선언 → 인원점검 → 감시 지정 → 종료가 원칙).")
	var burning: Array[Compartment] = sim.seen_burning_rooms()
	if not burning.is_empty():
		out.append("⚠ 연소 중으로 본 곳 %d곳: %s" % [burning.size(), _room_list(burning)])
	var unsearched: Array[Compartment] = sim.unsearched_rooms()
	if not unsearched.is_empty():
		out.append("⚠ 검색하지 않은 곳 %d곳: %s — 남은 구조대상자는 미구조로 처리됩니다 (기획안 8-3)" % [unsearched.size(), _room_list(unsearched)])
	# 구조·인계·인원점검 (2026-11-13: 작전 완료 조건)
	for gap in sim.completion_gaps():
		if gap.contains("구조") or gap.contains("인원점검"):
			out.append("⚠ %s" % gap)
	if not out.is_empty():
		out.append("→ 지금 종료하면 '조기 종료'로 기록됩니다.\n모두 마치면 '작전 완료'입니다.")
	return out


func _room_list(rooms: Array[Compartment]) -> String:
	var names: PackedStringArray = []
	for c in rooms.slice(0, 5):
		names.append(c.display_name())
	return ", ".join(names) + (" 외" if rooms.size() > 5 else "")


## 종료 창: 인원점검 상태(200-4.1)와 감시 보기를 지금 상황으로 채운다
func _rebuild_end() -> void:
	var cmd := sim.command
	var pars := cmd.safety.par_log
	var inside := 0
	for ff in sim.units.firefighters:
		if not sim.building.cell(ff.level, floori(ff.pos.x), floori(ff.pos.y)) in BuildingData.OUTDOOR:
			inside += 1
	var par_text := "%s" % ("하지 않음 — 지휘관 명령 칸 '안전'의 인원 점검으로 먼저 확인하세요 (SOP 200-4.1)" if pars.is_empty()
		else "마지막 %s (%s)" % [_time(pars[-1].tick), "이상 없음" if pars[-1].missing == 0 and pars[-1].indoor == 0 else "건물 안 %d명, 미확인 %d명" % [pars[-1].indoor, pars[-1].missing]])
	_end_status.text = "%s\n지금 건물 안 대원: %d명" % [par_text, inside]
	_end_warning.text = "\n".join(end_warnings())
	var items: Array[String] = ["지정 안 함", "관계자에게 감시 당부"]
	# 재발화 감시를 맡긴 분대가 있으면 그 분대를 미리 고른다 (2026-11-26)
	var watching := {}
	for w in sim.rekindle.watches:
		var wc := sim.units.get_crew(w.crew_id)
		if wc != null:
			watching[wc.squad_id] = true
	var pick := 0
	for squad in sim.units.squads:
		if cmd.resources.on_scene(squad.id):
			items.append("%s 감시조" % squad.name)
			if pick == 0 and watching.has(squad.id):
				pick = items.size() - 1
	for c in _end_watch_box.get_children():
		_end_watch_box.remove_child(c)
		c.queue_free()
	_end_watch = ChipGroup.new().setup(items)
	_end_watch_box.add_child(_end_watch)
	_end_watch.select_index(pick)


## 완진 선언 창: 지휘관이 알 수 있는 것만으로 노출된 곳 확인 목록을 보여 준다 (소방전술 I 8단계 ⑥)
func open_all_clear() -> void:
	_close(_strategy)
	if any_dialog_open() or not sim.phases.all_clear.is_empty():
		return
	_all_clear_status.text = all_clear_checklist()
	_open(_all_clear)


func all_clear_checklist() -> String:
	var ph := sim.phases
	var lines: PackedStringArray = []
	lines.append("%s 초진 보고 %s" % ["✓" if ph.knockdown_tick >= 0 else "✗", _time(ph.knockdown_tick) if ph.knockdown_tick >= 0 else "없음"])
	var origin_level := -1
	for e in sim.events.of_type("ignition"):
		var c := sim.fire.compartment_at(int(e.cell[2]), int(e.cell[0]), int(e.cell[1]))
		if c:
			origin_level = c.level
			break
	for pair in [[origin_level, "발화층"], [origin_level + 1, "직상층"]]:
		var lv: int = pair[0]
		if not sim.building.has_level(lv):
			continue
		var total := 0
		var done := 0
		var cross := 0
		for c in ph.search_targets():
			if c.level == lv:
				total += 1
				if ph.secondary.has(c.index):
					done += 1
				if ph.secondary_cross.has(c.index) or ph.primary_cross.has(c.index):
					cross += 1
		# 교차탐색 (SOP 202-5.2): 처음 검색한 출동대와 다른 출동대가 다시 본 방 수 — 초진 전·2차 검색 모두 (감점 없이 표시)
		lines.append("%s %s(%s) 2차 검색 %d/%d · 다른 출동대가 교차탐색 %d" % ["✓" if done == total else "✗", pair[1], sim.building.floor_name(lv), done, total, cross])
	var seen := 0
	for i in sim.fire.grid.burning:
		if not sim.perception.enabled or sim.perception.seen_burning[i] == 1:
			seen += 1
	lines.append("%s 보이는 불 %s" % ["✓" if seen == 0 else "✗", "없음" if seen == 0 else "%d곳" % seen])
	var embers := sim.rekindle.spotted_cells().size()
	lines.append("%s 찾은 불씨 %s · 잔불정리 %d회" % ["✓" if embers == 0 else "✗", "없음" if embers == 0 else "%d곳 남음" % embers, sim.events.of_type("overhaul_done").size()])
	return "\n".join(lines)


func _build_all_clear() -> void:
	_all_clear = _side_dialog("완진 선언", "SOP 202-6, 소방전술 I 8단계 ⑥ · 발화층·직상층·진압 구역을 모두 확인했으면 선언합니다.\n남은 불은 그대로 평가됩니다.")
	var body := _side_body(_all_clear)
	body.add_child(_row_title("확인 목록 (지휘관이 아는 것만)"))
	_all_clear_status = _label("", 17, SidePanelStyle.TEXT)
	_all_clear_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_all_clear_status)
	body.add_child(_spacer(6))
	var after := _label("선언 뒤에는 인원 점검(지휘관 명령 칸 '안전')과 활동 종료(재발화 감시 지정)로 마무리합니다.", 14, SidePanelStyle.DIM)
	after.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(after)
	var go := _button("완진 선언 (무전)", confirm_all_clear)
	_send_button(go)
	_side_outer(_all_clear).add_child(_button_row([_button("취소  Esc", func() -> void: _close(_all_clear)), go], true))


## 안전 임무 창: 조 단추만 있다. 누르면 무전으로 지정하고 닫는다
func _build_role() -> void:
	_role = _card_dialog("", "맡길 조를 누르세요.\n맡은 조는 다른 임무를 받지 않고 밖에서 대기합니다.\n이미 맡은 조를 누르면 해제합니다")
	_role_title = _card_title(_role)
	_role_box = HFlowContainer.new()
	_role_box.add_theme_constant_override("h_separation", 6)
	_role_box.add_theme_constant_override("v_separation", 6)
	_card_body(_role).add_child(_role_box)
	_card_outer(_role).add_child(_button_row([_button("취소  Esc", func() -> void: _close(_role))]))


## 창을 열 때마다 현장에 있는 조로 다시 만든다
func _rebuild_role() -> void:
	var cmd := sim.command
	_role_title.text = "RIT 지정 (SSG 9)" if _role_kind == SafetySystem.Role.RIT else "현장안전담당 지정 (SOP 108-1.4)"
	for c in _role_box.get_children():
		_role_box.remove_child(c)
		c.queue_free()
	for c in sim.units.crews:
		if c.solo or not cmd.resources.on_scene(c.squad_id):
			continue
		var crew_id := c.id
		var now := cmd.safety.role_of(crew_id)
		var text := sim.units.crew_name(c)
		if now != SafetySystem.Role.NONE:
			text += "  · %s%s" % [SafetySystem.ROLE_NAMES[now], " (누르면 해제)" if now == _role_kind else ""]
		var give: int = SafetySystem.Role.NONE if now == _role_kind else _role_kind
		var b := Button.new()
		b.text = text
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		ChipGroup.style_chip(b)
		b.toggle_mode = true
		b.set_pressed_no_signal(now == _role_kind)
		b.pressed.connect(func() -> void:
			order_issued.emit(CommandOrder.make("role", [crew_id], give))
			_close(_role))
		b.set_meta("crew", crew_id)
		_role_box.add_child(b)


func confirm_all_clear() -> void:
	order_issued.emit(CommandOrder.make("all_clear"))
	_close(_all_clear)


static func _time(tick: int) -> String:
	var t := int(tick * SimClock.TICK_DT)
	return "%02d:%02d" % [floori(t / 60.0), t % 60]


func _row_title(title: String) -> Label:
	var l := _label(title, 15, SidePanelStyle.DIM)
	l.custom_minimum_size = Vector2(0, 28)
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	return l


func _row_auto(body: VBoxContainer, title: String, key: String) -> void:
	body.add_child(_row_title(title))
	var l := _label("", 16, SidePanelStyle.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(l)
	_auto_labels[key] = l


func _row_option(body: VBoxContainer, title: String, key: String, items: Array) -> void:
	body.add_child(_row_title(title))
	var g := ChipGroup.new().setup(items)
	g.changed.connect(_update_submit)
	body.add_child(g)
	_options[key] = g


func _row_checks(body: VBoxContainer, title: String, key: String, items: Array) -> void:
	body.add_child(_row_title(title))
	var g := ChipGroup.new().setup(items, true)
	body.add_child(g)
	_checks[key] = g


## 옆 패널 창 (2026-11-27): 패널 > 바깥 상자 [머리(제목·설명) · 굴리는 본문 · (만든 쪽이 아래 단추 줄을 붙인다)] + 왼쪽 노란 강조 줄.
## 오른쪽 정보 창(SidePanelStyle)과 같은 색
func _side_dialog(title: String, sub: String) -> PanelContainer:
	var st := SidePanelStyle.get_default()
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(SidePanelStyle.BG, 0.94)
	style.border_color = SidePanelStyle.LINE
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(16)
	style.content_margin_left = 22
	panel.add_theme_stylebox_override("panel", style)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	panel.add_child(outer)
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.add_child(_label(title, 21, st.accent.lightened(0.35)))
	# 근거 조항은 첫 줄, 설명은 한 문장 한 줄 (2026-12-08 글자 줄이기)
	var s := _label(TextLines.split(sub.replace(" · ", "
")) if sub.begins_with("SOP") else TextLines.split(sub), 13, SidePanelStyle.DIM)
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.custom_minimum_size = Vector2(st.dialog_w - 50.0, 0)
	head.add_child(s)
	outer.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.custom_minimum_size = Vector2(st.dialog_w - 60.0, 0)
	scroll.add_child(body)
	outer.add_child(scroll)
	add_child(panel)
	# 왼쪽 강조 줄: 패널 바탕 위에 직접 그린다 (자식 노드로 두면 컨테이너가 패널 크기로 늘린다)
	panel.draw.connect(func() -> void:
		panel.draw_rect(Rect2(1.0, 8.0, 4.0, panel.size.y - 16.0), st.accent))
	panel.visible = false
	_side_panels.append(panel)
	return panel


func _side_outer(panel: PanelContainer) -> VBoxContainer:
	return panel.get_child(0)


func _side_head(panel: PanelContainer) -> VBoxContainer:
	return _side_outer(panel).get_child(0)


## 옆 패널 창의 굴리는 본문
func _side_body(panel: PanelContainer) -> VBoxContainer:
	var scroll: ScrollContainer = _side_outer(panel).get_child(1)
	return scroll.get_child(0)


## 진행 막대 (고른 항목 수)
func _progress_bar() -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 6)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := StyleBoxFlat.new()
	bg.bg_color = SidePanelStyle.TRACK
	bg.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = SidePanelStyle.get_default().accent
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


## 주 단추 (송신 등): 노란 테두리, 못 누를 때는 흐리게
func _accent_button(b: Button) -> void:
	var accent := SidePanelStyle.get_default().accent
	for k: String in ["normal", "hover", "pressed", "disabled"]:
		var s := StyleBoxFlat.new()
		s.set_corner_radius_all(8)
		s.set_border_width_all(1 if k == "disabled" else 2)
		s.bg_color = Color(SidePanelStyle.CHIP_BG, 0.6) if k == "disabled" else Color(accent, {"normal": 0.14, "hover": 0.22, "pressed": 0.3}[k])
		s.border_color = SidePanelStyle.LINE if k == "disabled" else accent
		b.add_theme_stylebox_override(k, s)
	b.add_theme_color_override("font_color", accent.lightened(0.45))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", SidePanelStyle.DIM)
	b.add_theme_font_size_override("font_size", 16)


## 옆 패널 제목 글자 (열 때마다 바꾸는 창)
func _side_title(panel: PanelContainer) -> Label:
	return _side_head(panel).get_child(0)


## 가운데 작은 확인 카드 (2026-11-27 창 통일): 전략 변경·방어 중 진입·안전 임무처럼 짧게 고르는 것.
## 옆 패널과 같은 색·글자, 위쪽 노란 강조 줄. 패널 > 바깥 상자 [머리 · 본문 · (만든 쪽이 단추 줄을 붙인다)]
func _card_dialog(title: String, sub: String) -> PanelContainer:
	var st := SidePanelStyle.get_default()
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(st.card_w, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(SidePanelStyle.BG, 0.97)
	style.border_color = SidePanelStyle.LINE
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(20)
	style.content_margin_top = 22
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 14
	panel.add_theme_stylebox_override("panel", style)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 14)
	panel.add_child(outer)
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.add_child(_label(title, 21, st.accent.lightened(0.35)))
	var s := _label(sub, 14, SidePanelStyle.DIM)
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.custom_minimum_size = Vector2(st.card_w - 44.0, 0)
	head.add_child(s)
	outer.add_child(head)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	outer.add_child(body)
	add_child(panel)
	panel.draw.connect(func() -> void:
		panel.draw_rect(Rect2(10.0, 1.0, panel.size.x - 20.0, 4.0), st.accent))
	panel.visible = false
	return panel


func _card_outer(panel: PanelContainer) -> VBoxContainer:
	return panel.get_child(0)


func _card_title(panel: PanelContainer) -> Label:
	return (_card_outer(panel).get_child(0) as VBoxContainer).get_child(0)


func _card_body(panel: PanelContainer) -> VBoxContainer:
	return _card_outer(panel).get_child(1)


## 고르는 큰 단추: 굵은 이름 + 아래 한 줄 설명 (전략 변경)
func _choice_button(title: String, note: String, on_press: Callable) -> Button:
	var b := _button("%s\n%s" % [title, note], on_press)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 60)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


## 아래 단추 줄 (오른쪽 정렬). fill_last: 마지막 단추(주 단추)를 남은 폭만큼 넓힌다
func _button_row(buttons: Array, fill_last := false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_END
	for i in buttons.size():
		var b: Button = buttons[i]
		if fill_last and i == buttons.size() - 1:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elif b.custom_minimum_size.x > 140.0:
			b.custom_minimum_size = Vector2(130, 42)
		row.add_child(b)
	return row


## 보내는 단추 (송신·선언): 노란 주 단추
func _send_button(b: Button) -> void:
	_accent_button(b)
	b.custom_minimum_size = Vector2(160, 42)


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## 보통 단추 (취소·닫기·고르기): 옆 패널과 같은 어두운 바탕 + 얇은 테두리
func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(160, 42)
	var accent := SidePanelStyle.get_default().accent
	for k: String in ["normal", "hover", "pressed", "disabled"]:
		var s := StyleBoxFlat.new()
		s.set_corner_radius_all(8)
		s.set_border_width_all(1)
		s.content_margin_left = 14
		s.content_margin_right = 14
		s.content_margin_top = 6
		s.content_margin_bottom = 6
		s.bg_color = {"normal": SidePanelStyle.CHIP_BG, "hover": SidePanelStyle.CHIP_BG.lightened(0.08),
			"pressed": Color(accent, 0.16), "disabled": Color(SidePanelStyle.CHIP_BG, 0.45)}[k]
		s.border_color = {"normal": SidePanelStyle.LINE, "hover": Color(accent, 0.55),
			"pressed": accent, "disabled": Color(SidePanelStyle.LINE, 0.4)}[k]
		b.add_theme_stylebox_override(k, s)
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", SidePanelStyle.TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", SidePanelStyle.MUTED)
	b.pressed.connect(on_press)
	return b


# --- 팀 카드 (기획안 9-2 ②, R7c) ---

const TEAM_REPORT_STALE_S := 90.0

## 팀 카드 글자색 바꿔 쓰기 {text, dim, warn, danger} — 전술상황판(흰 판)이 마커 색으로 넣는다. 비어 있으면 어두운 바탕용 색
var paper_palette: Dictionary = {}
## 팀 카드를 두 줄로 쓴다: 첫 줄 = 누가·어디·무엇, 둘째 줄(건물 안일 때만) = 잔압·보고 — 글자가 큰 전술상황판용 (2026-11-15)
var team_compact := false


## 현장에 있는 조마다 한 줄. 출동대가 새로 도착하면 카드를 더한다
func _refresh_team_cards() -> void:
	if _team_box == null:
		return
	for c in sim.units.crews:
		var on_scene := not sim.command.resources.is_en_route(c.squad_id)
		if on_scene and not _team_buttons.has(c.id):
			var b := Button.new()
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.focus_mode = Control.FOCUS_NONE
			b.add_theme_font_size_override("font_size", 13)
			b.custom_minimum_size = Vector2(RADIO_WIDTH - 16, 0)
			b.mouse_filter = Control.MOUSE_FILTER_STOP
			b.tooltip_text = "클릭: 선택 · 더블클릭: 화면 이동 (임무는 지도에서 층 우클릭)"
			b.gui_input.connect(_on_team_input.bind(c.id, b))
			_team_box.add_child(b)
			_team_buttons[c.id] = b
		if _team_buttons.has(c.id):
			var b: Button = _team_buttons[c.id]
			# 글·색이 바뀔 때만 넣는다 — 0.2초마다 색 덮어쓰기 5개를 다시 넣으면 테마가 바뀐 것으로 보고 버튼마다
			# 다시 배치해 외부 화면에서 새로 고침 한 번에 18ms를 썼다 (2026-12-08 성능)
			var text := team_text(c.id)
			if b.text != text:
				b.text = text
			# 마우스를 올려도 글자색이 바뀌지 않게 (흰 판 위에서 흰 글씨가 되지 않도록)
			var col := _team_color(c.id)
			if b.get_meta("team_color", Color.TRANSPARENT) != col:
				b.set_meta("team_color", col)
				for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
					b.add_theme_color_override(key, col)


## "진압1 1조 · 1층 거실 · 층 진압 (1층 거실) · 공기 215bar · 보고 12초 전" (판단 요청 대기 중이면 앞에 ?)
func team_text(crew_id: int) -> String:
	var c := sim.units.get_crew(crew_id)
	var squad := sim.units.squads[c.squad_id]
	var name := sim.units.crew_name(c)
	var inside := sim.command.interior.crew_inside(crew_id)
	var room := sim.fire.compartment_at(c.leader.level, floori(c.leader.pos.x), floori(c.leader.pos.y))
	var where := (room.display_name() if room else sim.building.floor_name(c.leader.level)) if inside else "밖"
	var task := sim.tactical.mission_text(crew_id)
	var parts: PackedStringArray = [name, where, task if task != "" else "임무 없음"]
	if c.leader.incapacitated:
		parts[2] = "쓰러짐"
	if inside:
		var air := 1.0
		var need := 0.0
		for ff in c.members():
			air = minf(air, ff.air_ratio())
			need = maxf(need, ff.exit_air_l / maxf(1.0, ff.air_capacity))
		# 잔압(bar)과 출구까지 필요한 공기 (기획안 5-6, R9)
		parts.append("잔압 %dbar (출구 %dbar)" % [roundi(air * 300.0), maxi(1, roundi(need * 300.0))])
		var last := int(sim.command.last_report_tick.get(name, -1))
		parts.append("보고 %d초 전" % roundi((sim.clock.tick - last) * SimClock.TICK_DT) if last >= 0 else "보고 없음")
	var waiting := sim.cards.queue.any(func(q: CardSystem.Card) -> bool: return q.crew_id == crew_id)
	if team_compact and parts.size() > 3:
		return ("? " if waiting else "") + " · ".join(parts.slice(0, 3)) + "\n    " + " · ".join(parts.slice(3))
	return ("? " if waiting else "") + " · ".join(parts)


## 쓰러짐·공기 부족 = 빨강, 보고가 오래됨 = 노랑 (기획안 9-2)
func _team_color(crew_id: int) -> Color:
	var c := sim.units.get_crew(crew_id)
	if c.leader.incapacitated:
		return paper_palette.get("danger", Color("f87171"))
	if not sim.command.interior.crew_inside(crew_id):
		return paper_palette.get("dim", DIM_COLOR)
	var air := 1.0
	for ff in c.members():
		air = minf(air, ff.air_ratio())
	if air < 0.3:
		return paper_palette.get("danger", Color("f87171"))
	var name := sim.units.crew_name(c)
	var last := int(sim.command.last_report_tick.get(name, -1))
	if last < 0 or (sim.clock.tick - last) * SimClock.TICK_DT > TEAM_REPORT_STALE_S:
		return paper_palette.get("warn", WARN_COLOR)
	return paper_palette.get("text", TEXT_COLOR)


## 팀 카드 누르기: 한 번 = 고르기, 두 번 = 고르고 그 조로 화면 이동. 끌어다 놓아 임무 주기는 없앴다 (2026-11-17)
func _on_team_input(event: InputEvent, crew_id: int, b: Button) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_team_press = crew_id
			if event.double_click:
				team_selected.emit(crew_id, true)
				_team_press = -1
		elif _team_press == crew_id:
			if b.get_global_rect().has_point(event.global_position):
				team_selected.emit(crew_id, false)
			_team_press = -1


# --- 지휘권 이양 (SOP 112, R13) ---

var _transfer: PanelContainer
## 무전 패널 맨 위 긴급 줄 (인원 점검 무응답)
var _par_alert: Label
var _transfer_prompted := false
var _transfer_opts: Dictionary = {}  # 항목 -> ChipGroup
var _transfer_send: Button


## 지휘권 이양 브리핑 창: 항목마다 지금 아는 사실을 고른다 (보기는 판 시드로 섞는다). 옆 패널 (2026-11-27 창 통일)
func open_transfer_dialog() -> void:
	var t := sim.transfer
	if not t.arrived() or t.transferred() or any_dialog_open():
		return
	if _transfer:
		_side_panels.erase(_transfer)
		_transfer.queue_free()
	_transfer = _side_dialog("지휘권 이양 브리핑 — %s 도착" % str(t.unit.get("name", "지휘대")),
		"SOP 112 · 항목마다 확인한 사실을 고르세요.\n모르면 '확인 중'.")
	var body := _side_body(_transfer)
	var opts := t.options()
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.rng_seed + 112
	_transfer_opts.clear()
	for k: String in CommandTransfer.ITEMS:
		body.add_child(_row_title(CommandTransfer.ITEM_NAMES[k]))
		var list: Array = (opts[k] as Array).duplicate()
		for i in range(list.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp = list[i]
			list[i] = list[j]
			list[j] = tmp
		var g := ChipGroup.new().setup(list)
		g.changed.connect(_update_transfer)
		body.add_child(g)
		_transfer_opts[k] = g
	_transfer_send = _button("브리핑하고 이양 (무전)", confirm_transfer)
	_send_button(_transfer_send)
	_side_outer(_transfer).add_child(_button_row([_button("나중에", func() -> void: _close(_transfer)), _transfer_send], true))
	_update_transfer()
	_open(_transfer)


func _update_transfer() -> void:
	var left := 0
	for k: String in _transfer_opts:
		if not (_transfer_opts[k] as ChipGroup).has_choice():
			left += 1
	_transfer_send.disabled = left > 0
	_transfer_send.text = "브리핑하고 이양 (무전)" if left == 0 else "브리핑하고 이양 (%d개 남음)" % left
	# 대면 인수인계 (SOP 112-2.1.2): 지휘관이 지휘대장 곁에 없으면 먼저 그리로 간다
	if left == 0 and not sim.transfer.can_meet():
		_transfer_send.text = "지휘대장과 대면 — 지휘소로 가기"


func transfer_visible() -> bool:
	return _transfer != null and _transfer.visible


## 고른 내용으로 이양 (CommandOrder "transfer" — 다시 하기 기록)
func confirm_transfer() -> void:
	if not sim.transfer.can_meet():
		_go_meet_chief()
		return
	var answers := {}
	for k: String in _transfer_opts:
		answers[k] = (_transfer_opts[k] as ChipGroup).selected_text()
	order_issued.emit(CommandOrder.make("transfer", [], 0, Vector3i.ZERO, answers))
	_close(_transfer)


## 지휘관을 지휘대장 만날 곳(지휘소, 없으면 건물 밖 가장 가까운 차량 곁)으로 보낸다. 브리핑 창은 열어 둔다 — 도착하면 단추가 '이양'으로 바뀐다
func _go_meet_chief() -> void:
	var spot := sim.transfer.meet_spot()
	if spot.x < 0:
		var best := Vector2(-1, -1)
		for v in sim.units.vehicles:
			if not v.away and (best.x < 0 or v.pos.distance_to(sim.command.commander.pos) < best.distance_to(sim.command.commander.pos)):
				best = v.pos
		spot = Vector2i(best.floor()) + Vector2i(0, -2)
	order_issued.emit(CommandOrder.make("commander_move", [], 0, Vector3i(spot.x, spot.y, sim.fire.building.levels()[0])))


## 조작 점검용: 항목마다 첫 번째(사실) 보기를 고른다
func pick_transfer_truth() -> void:
	var truth := sim.transfer.options()
	for k: String in _transfer_opts:
		(_transfer_opts[k] as ChipGroup).select_text(str(truth[k][0]))
