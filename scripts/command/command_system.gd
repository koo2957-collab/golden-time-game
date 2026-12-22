class_name CommandSystem
extends RefCounted
## 현장지휘 계층.
## 근거: 2025 재난현장표준작전절차 (조항 번호는 이 판 기준).
##   지휘권 선언 + 최초 상황보고 (SOP 101-1.2, 2.1): 8개 항목 + 차량 진입·회차(교재 참고, 채점 안 함)를 무전으로 송신,
##                                                 그때 확인할 수 있던 사실과 비교해 기록
##   진입 명령 (102-5.2): 명령을 받은 출동대만 건물 안으로 들어간다. 지휘관은 혼자 들어가지 않는다
##   전략 (106-2): 공격·방어·병행. 바꾸면 무전으로 전파하고, 방어로 바꾸면 내부 대원을 철수시킨다
##   대원 보고 (107-1.6): 안전·요구조자·주요 사건을 무전으로 보고 (우선순위 대기열)
##   자동 감속: 위험 징후·요구조자 발견 등 중요한 사건이 생기면 1배속으로 돌아간다
##   후착대·지원 요청 (103): ResourceSystem. 대기 중인 출동대에 처음 명령하면 투입 무전이 먼저 나간다
##   단위대·통솔범위 (105): Organization. 직접 지휘가 적정을 넘으면 명령이 늦게 실행된다
##   현장 정보 (101-2.2, 102-2, 202-2)·현장지휘소 (104-1.3): SiteSurvey. 보완 보고로 상황을 다시 전파한다
##   대원 안전 (108, 109, SSG 9): SafetySystem. 긴급탈출 선언·무선 침묵·긴급탈출 지시·인원점검·RIT·현장안전담당
##   진입 금지 판단 (102-4.1): 진입 명령 때 해당하는 판단 요소를 알리고 기록한다
##   주요 의사결정 기록 (111-2.2): 선언·전략·진입·지원·긴급탈출·종료 때 그때 알던 정보를 남긴다 (디브리핑)
##   작전망 (107-3.2): 단위대 소속 출동대의 일반 보고·응답은 그 단위대 작전망으로 간다 (안전·구조대상자 보고는 지휘망)

enum Strategy { NONE, OFFENSIVE, DEFENSIVE, COMBINED }
const STRATEGY_NAMES: Array[String] = ["미선언", "공격", "방어", "병행"]
const COMMANDER := "현장지휘관"
const DISPATCH_CENTER := "119종합상황실"
## 이 사건이 생기면 1배속으로 돌아간다
const AUTO_SLOW_TYPES: Array[String] = [
	"ff_down", "mayday", "par_no_response", "air_alarm", "victim_found", "rollover_sign", "backdraft_sign", "backdraft", "flameover_sign", "flameover",
	"fgi_warning", "flashover", "rekindle_found", "collapse_sign", "collapse", "gas_explosion", "exposure_ignition", "jump_risk", "sign_warning", "shaft_ignition",
	"crew_trapped",
]
## 대원이 무전으로 보고하는 사건과 우선순위 (107-1.3). 대원 쓰러짐은 SafetySystem의 긴급탈출 선언으로 보고한다
const REPORT_PRIORITY := {
	"air_alarm": Radio.Priority.SAFETY,
	"heat_retreat": Radio.Priority.SAFETY,
	"heat_stress_retreat": Radio.Priority.SAFETY,
	"heat_stress_high": Radio.Priority.SAFETY,
	"rollover_sign": Radio.Priority.SAFETY,
	"flameover_sign": Radio.Priority.SAFETY,
	"flameover": Radio.Priority.SAFETY,
	"backdraft_sign": Radio.Priority.SAFETY,
	"backdraft": Radio.Priority.SAFETY,
	"fgi_warning": Radio.Priority.SAFETY,
	"exit_blocked": Radio.Priority.SAFETY,
	"victim_found": Radio.Priority.VICTIM,
	"door_check_seen": Radio.Priority.VICTIM,
	"hose_resupply": Radio.Priority.TACTICS,
	"hose_charged": Radio.Priority.TACTICS,
	"door_stack": Radio.Priority.TACTICS,
	"air_swap_out": Radio.Priority.SAFETY,
	"crew_trapped": Radio.Priority.SAFETY,
	"hose_left_heat": Radio.Priority.SAFETY,
	"withdraw_resume": Radio.Priority.SAFETY,
	"door_close_failed": Radio.Priority.TACTICS,
	"air_swap_done": Radio.Priority.TACTICS,
	"rehab_rest": Radio.Priority.TACTICS,
	"rehab_checked": Radio.Priority.TACTICS,
	"hose_takeover": Radio.Priority.TACTICS,
	"nozzle_relieved": Radio.Priority.TACTICS,
	"relief_failed": Radio.Priority.TACTICS,
	"steam_mix": Radio.Priority.SAFETY,
	"firebrand_ignition": Radio.Priority.KEY_FACTOR,
	"flow_short": Radio.Priority.KEY_FACTOR,
	"tank_low": Radio.Priority.KEY_FACTOR,
	"below_checked": Radio.Priority.TACTICS,
	"estimate_differs": Radio.Priority.KEY_FACTOR,
	"victim_state": Radio.Priority.VICTIM,
	"staging_ready": Radio.Priority.TACTICS,
	"staging_empty": Radio.Priority.SAFETY,
	"medical_status": Radio.Priority.VICTIM,
	"rescue_pickup": Radio.Priority.VICTIM,
	"victim_rescued": Radio.Priority.VICTIM,
	"victim_recovered": Radio.Priority.VICTIM,
	"ff_rescued": Radio.Priority.VICTIM,
	"search_done": Radio.Priority.VICTIM,
	"crew_entered": Radio.Priority.KEY_FACTOR,
	"door_forced": Radio.Priority.KEY_FACTOR,
	"window_vented": Radio.Priority.KEY_FACTOR,
	"tank_empty": Radio.Priority.KEY_FACTOR,
	"nozzle_weak": Radio.Priority.KEY_FACTOR,
	"nozzle_dry": Radio.Priority.KEY_FACTOR,
	"monitor_dry": Radio.Priority.KEY_FACTOR,
	"squad_staged": Radio.Priority.KEY_FACTOR,
	"vehicle_arrived": Radio.Priority.TACTICS,
	"equipment_missing": Radio.Priority.TACTICS,
	"ember_spotted": Radio.Priority.KEY_FACTOR,
	"tactical_halt": Radio.Priority.KEY_FACTOR,
	"exterior_post": Radio.Priority.TACTICS,
	"exposure_heating": Radio.Priority.KEY_FACTOR,
	"exposure_ignition": Radio.Priority.KEY_FACTOR,
	"collapse_sign": Radio.Priority.SAFETY,
	"collapse": Radio.Priority.SAFETY,
	"gas_explosion": Radio.Priority.SAFETY,
	"gas_shutoff": Radio.Priority.KEY_FACTOR,
	"power_shutoff": Radio.Priority.KEY_FACTOR,
	"shock_risk": Radio.Priority.SAFETY,
	"jump_risk": Radio.Priority.SAFETY,
	"victim_jumped": Radio.Priority.SAFETY,
	"debris_zone": Radio.Priority.KEY_FACTOR,
	"debris_zone_entered": Radio.Priority.SAFETY,
	"air_mat_ready": Radio.Priority.KEY_FACTOR,
	"sign_warning": Radio.Priority.SAFETY,
	"hydrant_out": Radio.Priority.KEY_FACTOR,
	"knockdown_reported": Radio.Priority.KEY_FACTOR,
	"all_clear_declared": Radio.Priority.KEY_FACTOR,
	"end_suggested": Radio.Priority.KEY_FACTOR,
	"shuttle_depart": Radio.Priority.KEY_FACTOR,
	"shuttle_return": Radio.Priority.KEY_FACTOR,
	"sign_fall": Radio.Priority.SAFETY,
	"shaft_heat": Radio.Priority.KEY_FACTOR,
	"shaft_smoke": Radio.Priority.KEY_FACTOR,
	"shaft_ignition": Radio.Priority.KEY_FACTOR,
	"shaft_checked": Radio.Priority.KEY_FACTOR,
	"victim_trapped": Radio.Priority.VICTIM,
	"victim_self_evac": Radio.Priority.KEY_FACTOR,
	"tactical_done": Radio.Priority.TACTICS,
	"fire_found": Radio.Priority.KEY_FACTOR,
	"spray_push": Radio.Priority.SAFETY,
	"search_skipped": Radio.Priority.KEY_FACTOR,
	"search_partial": Radio.Priority.KEY_FACTOR,
	"door_left_open": Radio.Priority.KEY_FACTOR,
	"watch_start": Radio.Priority.TACTICS,
	"rekindle_found": Radio.Priority.KEY_FACTOR,
	"plan_acquired": Radio.Priority.KEY_FACTOR,
	"exit_air_low": Radio.Priority.SAFETY,
	"monitor_crew_inside": Radio.Priority.SAFETY,
	"command_unit_arrived": Radio.Priority.KEY_FACTOR,
	"chief_declared": Radio.Priority.KEY_FACTOR,
	"command_transferred": Radio.Priority.KEY_FACTOR,
	"elevator_too_high": Radio.Priority.SAFETY,
	"crew_disoriented": Radio.Priority.SAFETY,
	"crew_reoriented": Radio.Priority.SAFETY,
	"victim_refuge": Radio.Priority.VICTIM,
	"ppv_start": Radio.Priority.KEY_FACTOR,
	"ppv_no_exhaust": Radio.Priority.KEY_FACTOR,
	"fire_not_found": Radio.Priority.SAFETY,
	"ppv_fire_push": Radio.Priority.SAFETY,
	"monitor_start": Radio.Priority.KEY_FACTOR,
	"indoor_hydrant_empty": Radio.Priority.KEY_FACTOR,
	"panel_fire_floor": Radio.Priority.KEY_FACTOR,
	"plan_diff_found": Radio.Priority.KEY_FACTOR,
	"mission_withdraw": Radio.Priority.SAFETY,
	"overhaul_done": Radio.Priority.KEY_FACTOR,
	"self_spray": Radio.Priority.KEY_FACTOR,
}
## 최초 상황보고 보기 (SOP 101-2.1). 연소 상황 보기는 층 수에 따라 fire_options()로 만든다.
const REPORT_OPTIONS := {
	"victims": ["있음", "없음", "확인 중"],
	"use": ["단독주택", "공동주택", "근린생활시설", "공장·창고"],
	"floors": ["1층", "2층", "3층", "4층 이상"],
	"structure": ["철근콘크리트조", "벽돌조", "목조", "철골조"],
	"hazards": ["특수현상 징후", "붕괴 우려", "위험물(가스 등)", "전기 위험"],
	"activities": ["인명검색", "내부 진입 진압", "외부 방수", "소화전 점령", "배연"],
	"support": ["불필요", "추가 출동대 요청", "대응 1단계 발령"],
	"access": ["진입·회차 가능", "진입 가능, 회차 불가", "진입 불가"],
}
const SMOKE_ONLY := "연기만 확인"
const MULTI_FLOOR_FIRE := "여러 층 화염 확인"
## 지휘 위치를 "펌프차 옆"처럼 부르는 거리 (셀)
const NEAR_VEHICLE_CELLS := 8.0

var fire: FireSim
var units: UnitSystem
var pathfinder: Pathfinder
## 임무 이름 (보고 요청 답에 쓴다)
var tactical: TacticalSystem
## 구역 지정 (P10-2 ⓑ)
var zones: ZoneSystem
## 출동 중 상황실 요청 (P9-1): 예비 소방용수 2개소 이상 선정
var reserve_water := false
var rescue: RescueSystem
var water: WaterSystem
var doors: DoorSystem
var perception: Perception
var clock: SimClock
var events: SimEventLog
## 지휘망
var radio: Radio
var resources: ResourceSystem
var org: Organization
var survey: SiteSurvey
var safety: SafetySystem
## 임무형 내부 지휘: 건물 안 조에게는 무전으로, 경유지는 본 곳에만 (기획안 9-1, R7)
var interior: InteriorOrders
## 지휘소·후착대 임무 받기·구역 설치 (P4-4, SimWorld가 만든다)
var post: CommandPost
## 주요 의사결정과 그때 알던 정보 [{tick, decision, context}] (SOP 111-2.2)
var decisions: Array[Dictionary] = []
## 진입 판단 기록 [{tick, squad, factors, verdict, reason, answer}] (SOP 102-4.1, P10-2)
##   verdict: 그때 상황으로 본 정답(grant·wait·deny), answer: 지휘관이 고른 것 ("" = 진입 명령을 직접 내림)
var entry_checks: Array[Dictionary] = []
## 진입 허가 요청 (P10-2): 입구에서 멈춘 출동대가 무전으로 묻고, 지휘관이 질문 카드로 허가·대기·금지를 답한다
## {squad id: {tick, crew_id, verdict, reason, factors}} — 답하거나 카드 시간이 지나면 지운다
var entry_requests: Dictionary = {}
## 활동 종료 때 지정한 감시 (202-6.5): 출동대 이름 / "관계자 감시 당부" / ""
var watch := ""

## 층 고르기 (P4-5): 지휘관이 고른 층으로 가야 하는 조 {crew id: 층}. 건물 안에서 멈춰 서면
## 계단이 하나면 그 계단으로 가고, 둘 이상이면 어느 계단으로 갈지 지휘관에게 묻는다 (stair_asks)
var floor_goals: Dictionary = {}
## 어느 계단으로 갈지 묻고 답을 기다리는 조 {crew id: {level: 지금 층, goal: 갈 층, cores: [계단 index]}}
var stair_asks: Dictionary = {}
## 지시 창에서 '새 수관 전개'를 고른 조 {crew id: true} — 층에 닿아 화재진압을 시작할 때 놓인 관창을 이어받지 않는다 (2026-12-11)
var floor_new_hose: Dictionary = {}
## 층에 닿으면 시작할 층 단위 임무 {crew id: "search"·"attack"} (지시 창 floor_mission, 2026-11-17)
var floor_missions: Dictionary = {}
## 화재진압 임무를 받고 펌프차 후면에서 호스를 꺼내는 중인 밖의 조 {crew id: {level, entry, kind}} — 다 꺼내면 진입구로 간다 (2026-11-24)
var _hose_first: Dictionary = {}
## 진입구에서 다른 분대가 문을 여는 동안 문 옆 대기 자리에 섰던 조 {crew id: true} — 문이 열리면 그 자리(진입구에서 더 멀다)에서도 들어간다
var _stacked_at_entry: Dictionary = {}
## 층 임무 화재진압이 닿았을 때 잔불정리로 바꾸는 곳 (crew id, 층, tick) -> 바꿨으면 true (SimWorld가 넣는다)
var floor_overhaul: Callable
## 층 임무 재발화 감시가 그 층에 닿았을 때 (crew_id, 층, tick) -> bool — SimWorld 가 RekindleSystem.order_watch 를 넣는다 (2026-11-26)
var floor_watch: Callable
## 계단실 (SimWorld가 만든다)
var stairs: StairCores
## 자원대기소 예비 용기 (2026-12-14) — SimWorld가 넣는다
var conditions: CrewConditionSystem
var _staging_ready_tick := -1
var exposure: ExposureSystem
var _floor_routed: Dictionary = {}  # crew id -> 계단 답을 보낸 틱 (무전 가는 중), -1 = 계단으로 가는 중
## 진입구로 가는 조 {crew id: 진입구 index} (P4-5)
var approach: Dictionary = {}
## 문만 여는 조 (명령판 '문 개방', 2026-12-09 사용자): 문을 연 뒤 들어가지 않고 입구에서 대기한다. crew id → true
var open_only: Dictionary = {}
## 지휘관이 파괴 개방을 허가한 바깥 문 (SOP 202-3.3 진입구 설정을 위한 파괴는 현장지휘관의 명령). opening index → true
var force_allowed: Dictionary = {}
## 파괴 허가를 묻는 중인 문 (opening index → 묻는 조 id) — 답이 오기 전에는 다시 묻지 않는다
var _force_asking: Dictionary = {}
## 문 index -> 파괴 허가 물음이 답 없이 끝난 틱 (그 뒤 _entry_wait_ticks 동안은 다시 묻지 않는다)
var _force_hold: Dictionary = {}
## 계단 답 무전이 닿기를 기다리는 최대 틱 (radio_params stair_answer_wait_s)
var _stair_wait_ticks := 200

## 진입 명령 규칙을 적용할지 (시나리오 = 적용, 지휘 규칙과 무관한 테스트 = 끔)
var entry_order_required := false
## 중요한 사건에 자동 감속할지
var auto_slow := true
## 지휘관이 직접 본 사건을 상황판에 올린다 (KnowledgeBoard.apply — SimWorld가 넣는다). 무전으로 오지 않는다
var on_seen: Callable
## 현장지휘관 (선착대장). 출동대 목록에는 없고 이 계층이 움직인다.
var commander := Firefighter.new()
var commander_title := "선착대장"
## 진입 명령을 받은 출동대 (squad id -> true)
var entry_allowed: Dictionary = {}
var strategy := Strategy.NONE
## 지휘권 선언(최초 상황보고 송신 완료) 틱. 선언 전이면 -1
var command_tick := -1
## 최초 상황보고 내용과 판정. 송신 전이면 빈 사전
var report: Dictionary = {}
## 상황 보완 보고 (101-2.2①) 판정 기록 [{tick, items, correct, scored}]
var report_updates: Array[Dictionary] = []
## 출동 지령 (시나리오 dispatch)
var dispatch: Dictionary = {}
## 선착 차량 배치 결과 (Placement.apply, SOP 200-3.1.1). 비어 있으면 고르지 않음
var placement: Dictionary = {}
## 상황보고 정답 중 도면으로 알 수 없는 것 (시나리오 report_truth: use, vehicle_access, hazards)
var report_truth: Dictionary = {}

var _report_repeat_ticks: int
var _entry_wait_ticks: int
var _events_seen := 0
var _pending_strategy := -1
var _entry_pending: Dictionary = {}  # squad id -> true
var _declaring := false
var _inside: Dictionary = {}  # crew id -> 건물 안에 있었는지
var _last_report: Dictionary = {}  # "종류:보낸 쪽" -> tick
## 조가 마지막으로 무전 보고한 틱 {조 이름: tick} (팀 카드 "마지막 보고 후 경과", 기획안 9-2)
var last_report_tick: Dictionary = {}
var _entry_wait_tick: Dictionary = {}  # crew id -> tick
var _entry_hold: Dictionary = {}  # squad id -> {tick, verdict} (진입 대기를 받음)
var _entry_denied: Dictionary = {}  # squad id -> tick (진입 금지를 받음 — 새 임무를 받으면 풀림)
var _entry_asking: Dictionary = {}  # squad id -> true (요청 무전 송신 중)
var _entry_waiting: Dictionary = {}  # crew id -> {stop: 멈춘 칸, goal: 원래 가려던 칸}
## 입구에서 멈춘 자리에서 이만큼(칸) 안에 있으면 아직 기다리는 것으로 본다
const ENTRY_WAIT_RADIUS := 3.0
var _entry_min_air := 0.7
var _entry_rit_squads := 3
var _held: Array[Dictionary] = []  # 실행을 미룬 명령 {cmd, wait: 투입을 기다리는 출동대, release: 실행 틱}
var _commit_pending: Dictionary = {}  # squad id -> true (투입 무전 송신 중)
var _span_level := 0  # 0 적정 이하, 1 적정 초과, 2 한계 초과


func _init(p_fire: FireSim, p_units: UnitSystem, p_pathfinder: Pathfinder, p_rescue: RescueSystem, p_water: WaterSystem, p_doors: DoorSystem, p_perception: Perception, p_clock: SimClock, params: ParamTable, p_events: SimEventLog) -> void:
	fire = p_fire
	units = p_units
	pathfinder = p_pathfinder
	rescue = p_rescue
	water = p_water
	doors = p_doors
	perception = p_perception
	clock = p_clock
	events = p_events
	radio = Radio.new(params, p_events)
	org = Organization.new(params, p_events)
	interior = InteriorOrders.new(p_fire, p_units, p_perception)
	_report_repeat_ticks = roundi(params.value("report_repeat_s") / SimClock.TICK_DT)
	_entry_wait_ticks = roundi(params.value("entry_wait_repeat_s") / SimClock.TICK_DT)
	_entry_min_air = params.value("entry_min_air_ratio")
	_stair_wait_ticks = roundi(params.value("stair_answer_wait_s") / SimClock.TICK_DT)
	_entry_rit_squads = int(params.value("entry_rit_from_squads"))
	commander.id = -1
	commander.squad_id = -1
	commander.crew_id = -1
	commander.name = "현장지휘관"
	for c in units.crews:
		_inside[c.id] = _indoor(c.leader.level, c.leader.pos)


## 지시 방식 (2026-11-11 사용자 결정 ③): instant = 지휘관 지시가 바로 실행된다(무전 문장은 기록에 남음), span = 통솔범위 초과 지연
func set_order_mode(instant: bool, span: bool) -> void:
	radio.instant_orders = instant
	org.instant_orders = instant
	org.span_delay = span
	for d in org.divisions:
		if d.radio:
			d.radio.instant_orders = instant


## 시나리오의 command(지휘관), dispatch(출동 지령), report_truth를 읽는다.
func apply_scenario(data: Dictionary) -> void:
	dispatch = data.get("dispatch", {})
	report_truth = data.get("report_truth", {})
	var cmd: Dictionary = data.get("commander", {})
	commander.rank = str(cmd.get("rank", ""))
	commander_title = str(cmd.get("title", commander_title))
	# 지휘관도 이름 없이 직책으로 부른다 (2026-12-11 사용자 결정)
	commander.name = commander_title
	var spawn: Array = cmd.get("spawn", [])
	if spawn.size() >= 2:
		commander.pos = Vector2(int(spawn[0]) + 0.5, int(spawn[1]) + 0.5)
		commander.prev_pos = commander.pos
		commander.level = int(cmd.get("level", 1))
		commander.prev_level = commander.level
	# 선착대장은 도착하면 A면 앞에 선다 (2026-12-11 사용자 결정, SiteSurvey.front_post). "stand": "spawn" 이면 시나리오 spawn 그대로
	if str(cmd.get("stand", "front")) == "front" and survey != null:
		var post := survey.front_post()
		if post.x >= 0.0:
			commander.pos = post
			commander.prev_pos = post
			commander.level = survey.building.levels()[0]
			commander.prev_level = commander.level
		# 내릴 때 차에 가리지 않는 자리로 다시 고른다 (2026-12-12 사용자 결정)
		resources.commander_post_fn = func() -> Vector2: return survey.front_post(true)
	entry_order_required = bool(data.get("entry_order_required", true))
	resources.apply_scenario(data)
	survey.apply_scenario(data)


func declared() -> bool:
	return command_tick >= 0


func is_declaring() -> bool:
	return _declaring


func entry_pending(squad_id: int) -> bool:
	return _entry_pending.has(squad_id)


func can_enter(squad_id: int) -> bool:
	return not entry_order_required or entry_allowed.has(squad_id)


## 명령이 전달되기 전의 전략 변경까지 반영한 전략
func effective_strategy() -> Strategy:
	return _pending_strategy as Strategy if _pending_strategy >= 0 else strategy


# --- 틱 단계 ---

## 이동 전: 진입 명령을 받지 않은 대원·지휘관은 건물 입구 앞에서 멈춘다.
func before_move(tick: int) -> void:
	_gate(commander)
	# 투입되지 않은 RIT·현장안전담당은 진입 허가와 상관없이 밖에 머문다
	for c in units.crews:
		if safety.reserved(c.id):
			for ff in c.members():
				_gate(ff)
	if not entry_order_required:
		return
	for c in units.crews:
		if entry_allowed.has(c.squad_id) or safety.deployed.has(c.id) or safety.reserved(c.id):
			continue
		var stopped := false
		var goal: Vector3i = c.leader.path[-1] if not c.leader.path.is_empty() else Vector3i(-1, -1, -1)
		for ff in c.members():
			if _gate(ff):
				stopped = true
		if stopped:
			var last: int = _entry_wait_tick.get(c.id, -_entry_wait_ticks)
			if tick - last >= _entry_wait_ticks:
				_entry_wait_tick[c.id] = tick
				events.add(tick, "entry_wait", {"crew": _crew_name(c)})
			# 입구에서 기다리는 조 (다시 묻기·허가 뒤 원래 가려던 곳으로)
			var stop: Vector3i = c.leader.path[-1] if not c.leader.path.is_empty() else c.leader.cell3()
			_entry_waiting[c.id] = {"stop": stop, "goal": goal}
			_request_entry(c, tick)
	# 입구에서 멈춰 선 조: 대기·시간 초과 뒤 다시 묻는다. 다른 곳으로 가 버렸으면 잊는다
	for crew_id: int in _entry_waiting.keys():
		var c := units.get_crew(crew_id)
		var w: Dictionary = _entry_waiting[crew_id]
		var stop: Vector3i = w.stop
		if c == null or entry_allowed.has(c.squad_id) or _entry_denied.has(c.squad_id) or c.leader.incapacitated:
			_entry_waiting.erase(crew_id)
		elif c.leader.level != stop.z or c.leader.pos.distance_to(Vector2(stop.x, stop.y) + Vector2(0.5, 0.5)) > ENTRY_WAIT_RADIUS:
			if not c.leader.is_moving():
				_entry_waiting.erase(crew_id)
		elif not c.leader.is_moving():
			_request_entry(c, tick)


## 조를 위험한 자리에서 cell 로 물린다. 입구에서 진입 허가를 기다리던 조는 물러난 자리에서 이어 기다린다
## (허가가 나면 원래 가려던 곳으로 간다, 2026-12-15)
func pull_back(crew_id: int, cell: Vector3i) -> void:
	units.order_move([crew_id] as Array[int], cell, pathfinder)
	if not _entry_waiting.has(crew_id):
		return
	var c := units.get_crew(crew_id)
	if not c.leader.path.is_empty():
		_entry_waiting[crew_id]["stop"] = c.leader.path[-1]


# --- 진입 허가 요청 (P10-2, SOP 102-4.1·201-3.7) ---

## 입구에서 멈춘 조가 진입 허가를 무전으로 요청한다. 대기를 받았으면 조건이 바뀌거나 정한 시간이 지나야 다시 묻는다
func _request_entry(c: Crew, tick: int) -> void:
	var sid := c.squad_id
	if _entry_pending.has(sid) or entry_requests.has(sid) or _entry_asking.has(sid) or _entry_denied.has(sid):
		return
	if _entry_hold.has(sid):
		var hold: Dictionary = _entry_hold[sid]
		# 조건 확인은 1초마다 (사무용 PC)
		if (tick - int(hold.tick)) % roundi(1.0 / SimClock.TICK_DT) != 0:
			return
		if tick - int(hold.tick) < _entry_wait_ticks and str(entry_verdict(c, tick).verdict) == str(hold.verdict):
			return
		_entry_hold.erase(sid)
	var v := entry_verdict(c, tick)
	var squad := units.squads[sid]
	var air := PackedStringArray()
	for ff in c.members():
		air.append(Firefighter.bar_text(ff.air_ratio()))
	var factors: PackedStringArray = v.factors
	var body := "%s, %s 입구 앞. 공기 %s, %s.%s 진입 허가 요청." % [_crew_name(c), fire.building.floor_name(c.leader.level),
		", ".join(air), str(v.hose), (" 위험 요소는 %s." % ", ".join(factors)) if not factors.is_empty() else ""]
	_entry_asking[sid] = true
	var ctx := {"crew_id": c.id, "crew": _crew_name(c), "squad": squad.name, "squad_id": sid, "air": ", ".join(air),
		"hose": v.hose, "risk": ", ".join(factors) if not factors.is_empty() else "특이사항 없음",
		"verdict": v.verdict, "reason": v.reason}
	# 즉시 지시 모드: 문 앞에 닿으면 요청이 바로 카드로 (지휘관의 결정을 기다리는 무전)
	radio.send_ack(Radio.Priority.TACTICS, _crew_name(c), COMMANDER, body, tick, _on_entry_asked.bind(sid, ctx, factors))


func _on_entry_asked(tick: int, sid: int, ctx: Dictionary, factors: PackedStringArray) -> void:
	_entry_asking.erase(sid)
	if entry_allowed.has(sid):
		return
	entry_requests[sid] = {"tick": tick, "crew_id": ctx.crew_id, "verdict": ctx.verdict, "reason": ctx.reason, "factors": factors}
	events.add(tick, "entry_request", ctx)


## 지금 진입해도 되는가 (정답 판단, 화면에는 보이지 않음). 무전·관찰로 알게 된 것만 쓴다
##   deny: 방어 전략 / 특수현상 징후 / 붕괴 징후 (SOP 102-4.1 ⑧⑨)
##   wait: 공기 부족 / 진압 임무인데 수관에 물이 아직 안 참 / 출동대가 여럿인데 RIT 미지정 (SSG 9)
##   grant: 그 밖
func entry_verdict(c: Crew, tick: int) -> Dictionary:
	var factors := entry_factors(tick)
	var hose_text := "수관 없음"
	var h: HoseLine = water.hose_of_crew(c.id) if water else null
	if h:
		hose_text = "수관 충수 완료" if h.charged else "수관 충수 전"
	var out := {"verdict": "grant", "reason": "준비 완료·진입 금지 요소 없음", "factors": factors, "hose": hose_text}
	if effective_strategy() == Strategy.DEFENSIVE:
		out.verdict = "deny"
		out.reason = "방어 전략 (SOP 106-2)"
		return out
	for f in factors:
		if f.begins_with("⑧") or f.contains("붕괴"):
			out.verdict = "deny"
			out.reason = "%s (SOP 102-4.1)" % f
			return out
	var low := 1.0
	for ff in c.members():
		low = minf(low, ff.air_ratio())
	if low < _entry_min_air:
		out.verdict = "wait"
		out.reason = "공기 %s — 교체 후 진입" % Firefighter.bar_text(low)
		return out
	var task: TacticalSystem.Task = tactical.task_of_crew(c.id) if tactical else null
	# 진압 임무인가: 방 단위·층 진압(전술) 또는 지시 창의 층 화재진압 (floor_missions — 2026-11-24: 전에는 이것을 보지 않아
	# 지시 창으로 보낸 진압 분대가 마른 호스로 들어가겠다고 해도 '허가'가 정답이었다)
	var attack := task != null and task.action in ["attack", "attack_floor"]
	var target_level := task.target.z if task != null else -1
	if not attack and str(floor_missions.get(c.id, "")) == "attack":
		attack = true
		# 목표 층: 층 고르기 → 호스를 꺼내는 중이면 그때 정한 층 → 없으면 지금 층
		var hf: Dictionary = _hose_first.get(c.id, {})
		target_level = int(floor_goals.get(c.id, hf.get("level", c.leader.level)))
	# 연결송수관(방수구) 수관은 건물 안 방수구에서 결합·충수하므로 입구에서는 마른 호스 가방이 맞다 (SOP 213).
	# 목표 층의 방수구를 쓸 수 있으면 아직 수관이 없어도 그 층에서 결합한다
	var standpipe := h != null and h.outlet >= 0
	if attack and h == null and water and target_level > 0 and water.uses_outlet(target_level):
		standpipe = true
	if h and h.to_outlet:
		hose_text = "방수구 호스 가방 휴대" if standpipe else "수관 가지러 가는 중"
		out.hose = hose_text
	if attack and not standpipe and (h == null or not h.charged):
		out.verdict = "wait"
		out.reason = "진압 임무인데 %s — 물이 찬 수관으로 진입" % hose_text
		return out
	var on_scene := 0
	for s in units.squads:
		if resources.on_scene(s.id):
			on_scene += 1
	if on_scene >= _entry_rit_squads and safety.crews_with(SafetySystem.Role.RIT).is_empty():
		out.verdict = "wait"
		# SSG 9 2.1.1 은 "재난 규모·위험성을 고려해 선제적으로 편성"이라고만 한다 — 출동대 수 기준은 훈련 설정값 (docs/sop2025_gap.md C1)
		out.reason = "출동대 %d개인데 RIT 미지정 (SSG 9 2.1.1 선제 편성 · 출동대 %d개 기준은 훈련 설정)" % [on_scene, _entry_rit_squads]
	return out


## 진입 허가 요청 카드의 답 (CardSystem effect entry_grant·entry_wait·entry_deny)
func answer_entry(sid: int, answer: String, tick: int) -> void:
	if sid < 0 or sid >= units.squads.size():
		return
	var req: Dictionary = entry_requests.get(sid, {})
	entry_requests.erase(sid)
	var squad := units.squads[sid]
	entry_checks.append({"tick": tick, "squad": squad.name, "factors": req.get("factors", PackedStringArray()),
		"verdict": str(req.get("verdict", "")), "reason": str(req.get("reason", "")), "answer": answer})
	match answer:
		"grant":
			order_entry(sid, tick, false)
		"wait":
			_entry_hold[sid] = {"tick": tick, "verdict": str(req.get("verdict", ""))}
			_decide(tick, "%s 진입 대기" % squad.name)
			radio.send(Radio.Priority.TACTICS, COMMANDER, squad.name, "진입 대기하라. 입구에서 대기.", tick)
		"deny":
			_entry_denied[sid] = tick
			_decide(tick, "%s 진입 금지" % squad.name)
			radio.send(Radio.Priority.TACTICS, COMMANDER, squad.name, "진입 금지. 건물 밖에서 대기하라.", tick)
			for cr in squad.crews:
				if tactical:
					tactical.cancel(cr.id)
				for ff in cr.members():
					if not _indoor(ff.level, ff.pos):
						ff.path.clear()
			events.add(tick, "entry_denied", {"squad": squad.name})


## 진입 허가 요청 카드에 답하지 않고 시간이 지남: 정한 시간 뒤 다시 묻는다
## 파괴 개방 허가 카드에 답이 없었다: 그 문 앞 조는 기다리고, 잠시 뒤 다시 묻는다
func force_request_expired(opening_index: int, tick: int) -> void:
	_force_asking.erase(opening_index)
	_force_hold[opening_index] = tick


func entry_request_expired(sid: int, tick: int) -> void:
	if entry_requests.has(sid):
		entry_requests.erase(sid)
		_entry_hold[sid] = {"tick": tick, "verdict": ""}


## 진입 금지를 받은 출동대에 새 임무를 주면 다시 진입 허가를 요청할 수 있다
func clear_entry_denied(squad_id: int) -> void:
	_entry_denied.erase(squad_id)


func after_move(dt: float, tick: int) -> void:
	commander.step(dt, units.walk_speed_cells, 0.0, units.stair_seconds if units.stair_up_s > 0.0 else Callable())
	survey.step(dt, tick)
	resources.step(tick)
	for c in units.crews:
		var inside := _indoor(c.leader.level, c.leader.pos)
		if inside and not _inside.get(c.id, false):
			events.add(tick, "crew_entered", {"crew": _crew_name(c), "floor": fire.building.floor_name(c.leader.level)})
		_inside[c.id] = inside
	# 열기에 막혀 멈춘 철수: 길이 열렸으면 다시 보낸다 (2026-11-25)
	safety.step_withdrawing(tick)


## 사건을 보고 무전·자동 감속으로 바꾸고 무전 채널을 진행한다.
func step(dt: float, tick: int) -> void:
	if post:
		post.step(tick)
	var entries := events.entries
	while _events_seen < entries.size():
		var e := entries[_events_seen]
		_events_seen += 1
		if auto_slow and e.type in AUTO_SLOW_TYPES and clock.speed > 1.0 and observable(e):
			clock.speed = 1.0
			events.add(tick, "auto_slow", {"reason": SimEventLog.describe_text(e)})
		if REPORT_PRIORITY.has(e.type):
			_report(e, tick)
		# 진입구 선택은 판단 기록에 남긴다 (P4-2: 디브리핑에서 급기측 진입 평가)
		if e.type == "entry_route":
			_decide(int(e.tick), "%s 진입구 %s%s — %s층 %s" % [e.crew, e.entry, " (%s)" % e.side if str(e.side) != "" else "", e.target_level, e.action])
		# 진입 금지를 받은 출동대가 새 임무를 받으면 다시 진입 허가를 요청할 수 있다 (P10-2)
		if e.type == "tactical_start" and not _entry_denied.is_empty():
			clear_entry_denied(_squad_of_sender(str(e.get("crew", ""))))
		# 방수구(건물 안)에서 깐 호스를 다 거둔 조는 아직 건물 안이다: 이어서 밖으로 철수 (2026-11-24)
		if e.type == "hose_recovered":
			var rc := units.get_crew(int(e.get("crew_id", -1)))
			if rc != null and _indoor(rc.leader.level, rc.leader.pos):
				safety.withdraw_crew(rc, tick)
	safety.step(tick)
	_step_staging(tick)
	_step_air_swaps(tick)
	safety.step_air_refill(tick)
	_step_hose_first(tick)
	_step_approach(tick)
	_step_floor_goals(tick)
	_check_span(tick)
	radio.step(dt, tick)
	org.step(dt, tick)


## 이번 틱에 실행할 명령을 고른다 (SimWorld가 명령 실행 전에 부른다).
##   아직 도착하지 않은 출동대에 내린 명령은 버린다
##   대기 중인 출동대에 내린 명령은 투입 무전이 전달될 때까지 미룬다
##   통솔범위를 넘었으면 직접 지휘하는 출동대에 내린 명령을 늦게 실행한다
func gate(commands: Array, tick: int) -> Array:
	var ready: Array = []
	var still: Array[Dictionary] = []
	for h in _held:
		# 이미 투입된 출동대는 기다리지 않는다 — 투입 무전이 곧바로 닿으면(_commit 안에서) 이 명령을 줄에 넣기 전에
		# 풀어 주는 일이 지나가 버려 명령이 영영 남았다 (2026-11-17 튜토리얼 점검: 구급대 처치가 실행되지 않음)
		var w: Array[int] = h.wait
		for id in w.duplicate():
			if not resources.is_staged(id):
				w.erase(id)
		if h.wait.is_empty() and tick >= h.release and not h.get("radio", false):
			ready.append(h.cmd)
		else:
			still.append(h)
	_held = still
	var direct := direct_count()
	for cmd in commands:
		if not _role_allows(cmd, tick):
			continue
		# 한 명 보내기로 나간 대원에게는 직접 명령하지 않는다 (대원은 조작하지 않는다 — 2026-11-16 결정)
		var solo_crew := ""
		for id in InteriorOrders.crews_of(cmd):
			var sc := units.get_crew(id)
			if sc != null and sc.solo:
				solo_crew = _crew_name(sc)
		if solo_crew != "":
			events.add(tick, "solo_order_rejected", {"crew": solo_crew})
			continue
		var why := interior.reject_reason(cmd)
		if why != "":
			interior.rejected += 1
			events.add(tick, "order_unseen", {"crew": interior.receiver_of(cmd), "reason": why})
			continue
		var squads := _order_squads(cmd)
		if squads.is_empty():
			ready.append(cmd)
			continue
		var away: PackedStringArray = []
		var staged: Array[int] = []
		for id in squads:
			if resources.is_en_route(id):
				away.append(units.squads[id].name)
			elif resources.is_staged(id):
				staged.append(id)
		if not away.is_empty():
			events.add(tick, "order_en_route", {"squad": "·".join(away)})
			continue
		if not staged.is_empty():
			for id in staged:
				_commit(id, tick)
			_held.append({"cmd": cmd, "wait": staged, "release": tick})
			continue
		var delay := org.order_delay_s(squads, direct)
		if delay > 0.0:
			org.delayed_orders += 1
			# 왜 늦는지 화면에 (단위대를 편성하면 없어진다는 것을 배우게)
			events.add(tick, "order_span_delay", {"delay_s": delay, "direct": direct, "ideal": org.span_ideal})
		if interior.needs_radio(cmd):
			# 건물 안 조: 지휘망으로 지시가 전달된 뒤 실행 (교신·복명복창, 기획안 9-1)
			var h := {"cmd": cmd, "wait": [] as Array[int], "release": tick + roundi(delay / SimClock.TICK_DT), "radio": true}
			_held.append(h)
			interior.relayed += 1
			radio.send(interior.priority_of(cmd), COMMANDER, interior.receiver_of(cmd), interior.order_text(cmd), tick, _on_interior_received.bind(h))
			continue
		if delay > 0.0:
			_held.append({"cmd": cmd, "wait": [] as Array[int], "release": tick + roundi(delay / SimClock.TICK_DT)})
			continue
		ready.append(cmd)
	return ready


## 내부 지시가 전달됨: 다음 틱에 실행하고 조가 복명복창한다
func _on_interior_received(tick: int, h: Dictionary) -> void:
	h.radio = false
	radio.send_ack(interior.priority_of(h.cmd), interior.receiver_of(h.cmd), COMMANDER, interior.ack_text(h.cmd), tick)


## RIT·현장안전담당은 다른 임무를 받지 않는다 (SSG 9 1.2.2). 밖에서 자리를 옮기는 이동은 된다.
## 긴급탈출 상황에서 RIT에 내린 명령은 투입으로 본다.
func _role_allows(cmd: RefCounted, tick: int) -> bool:
	var crew_ids: Array[int] = []
	if cmd is MoveCommand or cmd is EquipmentCommand or cmd is TacticalCommand:
		crew_ids = cmd.crew_ids
	for id in crew_ids:
		var role := safety.role_of(id)
		if role == SafetySystem.Role.NONE or safety.deployed.has(id):
			continue
		if role == SafetySystem.Role.RIT and safety.emergency():
			safety.deploy(id, tick)
			_decide(tick, "RIT 투입 — %s" % _crew_name(units.get_crew(id)))
			continue
		if cmd is MoveCommand:
			continue
		events.add(tick, "role_reserved", {"crew": _crew_name(units.get_crew(id)), "role": SafetySystem.ROLE_NAMES[role]})
		return false
	return true


## 현장지휘관이 직접 지휘하는 수 (단위대 + 단위대에 속하지 않은 현장 출동대)
func direct_count() -> int:
	return org.direct_count(units.squads.size(), resources.on_scene)


## 지금 직접 지휘하는 출동대에 명령하면 늦어지는 시간 (초)
func span_delay_s() -> float:
	return maxf(0.0, direct_count() - org.span_ideal) * org.delay_per_excess_s


## 실행을 기다리는 명령 수 (투입 대기 + 통솔범위 지연)
func held_count() -> int:
	return _held.size()


func commit_pending(squad_id: int) -> bool:
	return _commit_pending.has(squad_id)


# --- 명령 ---

## 지휘권 선언 + 최초 상황보고. answers: fire, victims, use, floors, structure, hazards(배열),
## activities(배열), strategy(Strategy), support, access
func declare(answers: Dictionary, tick: int) -> bool:
	if declared() or _declaring:
		return false
	_declaring = true
	var s: Strategy = int(answers.get("strategy", Strategy.OFFENSIVE)) as Strategy
	_pending_strategy = s
	report = grade_report(answers)
	report["submitted_tick"] = tick
	report["support_answer"] = str(answers.get("support", ""))
	# 지휘 위치 (P4-4): 지도에서 고른 칸, 없으면 지금 선 자리
	var pc: Array = answers.get("post", [])
	report["post_cell"] = Vector2i(int(pc[0]), int(pc[1])) if pc.size() >= 2 else Vector2i(commander.pos.floor())
	_decide(tick, "지휘권 선언, %s 전략" % STRATEGY_NAMES[s])
	radio.send(Radio.Priority.KEY_FACTOR, COMMANDER, "%s, 각 출동대" % DISPATCH_CENTER, _report_text(answers), tick, _on_declared)
	return true


## 출동대에 내부 진입 명령. 방어 전략이면 받아들이지 않는다.
func order_entry(squad_id: int, tick: int, record := true) -> bool:
	if squad_id < 0 or squad_id >= units.squads.size():
		return false
	var squad := units.squads[squad_id]
	if effective_strategy() == Strategy.DEFENSIVE:
		events.add(tick, "entry_rejected", {"squad": squad.name, "reason": "방어 전략에서는 내부 진입 명령을 내릴 수 없음"})
		return false
	if entry_allowed.has(squad_id) or _entry_pending.has(squad_id):
		return false
	_entry_pending[squad_id] = true
	_entry_hold.erase(squad_id)
	entry_requests.erase(squad_id)
	var factors := entry_factors(tick)
	if record:
		entry_checks.append({"tick": tick, "squad": squad.name, "factors": factors, "verdict": "", "reason": "", "answer": ""})
	if not factors.is_empty():
		events.add(tick, "entry_factors", {"squad": squad.name, "factors": " · ".join(factors)})
	_decide(tick, "%s 내부 진입 명령" % squad.name)
	var d := org.division_of(squad_id)
	if d:
		radio.send(Radio.Priority.TACTICS, COMMANDER, _division_call(d), "%s 내부 진입하라." % squad.name, tick, _on_entry_received.bind(squad_id))
	else:
		radio.send(Radio.Priority.TACTICS, COMMANDER, squad.name, "내부 진입하라.", tick, _on_entry_received.bind(squad_id))
	return true


## 전략 변경을 전 대원에게 전파. 방어로 바꾸면 내부 대원 철수 (대원 안전 우선순위).
func order_strategy(s: Strategy, tick: int) -> bool:
	if s == Strategy.NONE or s == effective_strategy():
		return false
	_pending_strategy = s
	_decide(tick, "전략 변경 → %s" % STRATEGY_NAMES[s])
	var body := "전략을 %s(으)로 변경한다." % STRATEGY_NAMES[s]
	var priority := Radio.Priority.TACTICS
	if s == Strategy.DEFENSIVE:
		body = "전략을 방어로 변경한다. 내부 대원은 전원 밖으로 철수하라."
		priority = Radio.Priority.SAFETY
	radio.send(priority, COMMANDER, "전 대원", body, tick, _on_strategy_received.bind(s))
	return true


## 상황 보완 보고 (SOP 101-2.2①): 둘러보기·진술로 알게 된 구조대상자·위험 요소를 다시 전파한다.
## answers: victims, hazards(배열). 그때까지 확인할 수 있던 사실과 비교해 기록한다.
func update_report(answers: Dictionary, tick: int) -> bool:
	if not declared():
		return false
	var truth := observed_truth()
	var hazards: Array[String] = []
	for h in answers.get("hazards", []):
		hazards.append(str(h))
	hazards.sort()
	var hz_text := ", ".join(PackedStringArray(hazards)) if not hazards.is_empty() else "없음"
	var items: Array[Dictionary] = [
		_item(2, "구조대상자", answers.get("victims", ""), truth.victims),
		_item(4, "위험 요소", hz_text, ", ".join(PackedStringArray(truth.hazards)) if not truth.hazards.is_empty() else "없음"),
	]
	var correct := 0
	for it in items:
		if it.correct:
			correct += 1
	var entry := {"tick": tick, "items": items, "correct": correct, "scored": items.size()}
	var body := "상황 보완. 구조대상자 %s. 위험 요소 %s. %s 전략 유지." % [answers.get("victims", ""), hz_text, STRATEGY_NAMES[effective_strategy()]]
	radio.send(Radio.Priority.KEY_FACTOR, COMMANDER, "%s, 각 출동대" % DISPATCH_CENTER, body, tick, _on_update_sent.bind(entry))
	return true


func _on_update_sent(tick: int, entry: Dictionary) -> void:
	entry["sent_tick"] = tick
	report_updates.append(entry)
	events.add(tick, "report_updated", {"correct": entry.correct, "scored": entry.scored})


## 지원 요청 (SOP 103-1.2). level: 지원 수준 보기 글자 (시나리오 support)
func order_support(level: String, tick: int) -> bool:
	if not resources.support_options().has(level) or resources.support_level == level:
		return false
	_decide(tick, "지원 요청 — %s" % level)
	radio.send(Radio.Priority.KEY_FACTOR, COMMANDER, DISPATCH_CENTER, "%s." % level, tick, _on_support_received.bind(level))
	return true


## 긴급탈출 지시 (SSG 9 2.1.7, SOP 109-1.3): 전 대원 즉시 탈출, 진입 허가 취소
func order_evacuation(tick: int) -> void:
	_decide(tick, "긴급탈출 지시")
	_entry_pending.clear()
	safety.order_evacuation(COMMANDER, tick)


## 구역 지정 (P10-2 ⓑ): 안전구역·임시의료소·진입통제선. 확인 → 무전 → 전달되면 적용
##   answers: safe {rect: [x, y, w, h]}, casualty {cell: [x, y]}, line {a: [x, y], b: [x, y]}
func order_zone(kind: String, answers: Dictionary, tick: int) -> bool:
	if zones == null:
		return false
	var name: String = ZoneSystem.KIND_NAMES.get(kind, kind)
	var why := ""
	var warn := ""
	var where := ""
	match kind:
		"safe":
			var r: Array = answers.get("rect", [])
			if r.size() < 4:
				return false
			var rect := Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3]))
			why = zones.safe_reject_reason(rect)
			warn = zones.safe_warning(rect)
			where = zones.where_text(Vector2(rect.get_center()))
		"casualty":
			var c: Array = answers.get("cell", [])
			if c.size() < 2:
				return false
			why = zones.point_reject_reason(Vector2i(int(c[0]), int(c[1])))
			where = zones.where_text(Vector2(int(c[0]), int(c[1])))
		"line":
			var a: Array = answers.get("a", [])
			var b: Array = answers.get("b", [])
			if a.size() < 2 or b.size() < 2:
				return false
			where = zones.where_text((Vector2(float(a[0]), float(a[1])) + Vector2(float(b[0]), float(b[1]))) * 0.5)
		"post", "forward":
			# 지휘소 옮기기·직전대기 장소 (P4-4, SOP 104·103-2.1.3): 건물 밖이어야 한다
			var c: Array = answers.get("cell", [])
			if c.size() < 2:
				return false
			var cell := Vector2i(int(c[0]), int(c[1]))
			if not fire.building.cell(1, cell.x, cell.y) in BuildingData.OUTDOOR:
				why = "건물 밖에만 정할 수 있음"
			name = "현장지휘소" if kind == "post" else "직전대기 장소"
			where = zones.where_text(Vector2(cell))
		_:
			return false
	if why != "":
		events.add(tick, "zone_rejected", {"kind": name, "reason": why})
		return false
	if warn != "":
		events.add(tick, "zone_warning", {"kind": name, "reason": warn})
	if kind == "safe":
		var sr: Array = answers.rect
		zones.planned_safe = Rect2i(int(sr[0]), int(sr[1]), int(sr[2]), int(sr[3]))
	_decide(tick, "%s 지정 — %s" % [name, where])
	radio.send(Radio.Priority.TACTICS, COMMANDER, "각 출동대", "%s 지정, %s." % [name, where], tick, _on_zone_sent.bind(kind, answers))
	return true


func _on_zone_sent(tick: int, kind: String, answers: Dictionary) -> void:
	match kind:
		"post":
			if post:
				post.set_post(Vector2i(int(answers.cell[0]), int(answers.cell[1])), tick, "지휘소 이동")
			return
		"forward":
			if post:
				post.set_forward(Vector2i(int(answers.cell[0]), int(answers.cell[1])), tick)
			return
	# 안전구역·임시의료소·통제선은 대원이 가서 설치한다 (P4-4). 설치가 끝나면 apply_zone
	if post:
		post.install(kind, answers, tick)
	else:
		apply_zone(kind, answers, tick)


## 구역을 실제로 놓는다 (설치 완료)
func apply_zone(kind: String, answers: Dictionary, tick: int) -> void:
	match kind:
		"safe":
			var r: Array = answers.rect
			zones.apply_safe(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])), tick)
		"casualty":
			var c: Array = answers.cell
			# 무전이 가는 사이 안전구역이 바뀌었으면 다시 확인
			var cell := Vector2i(int(c[0]), int(c[1]))
			if zones.point_reject_reason(cell) != "":
				events.add(tick, "zone_rejected", {"kind": ZoneSystem.KIND_NAMES.casualty, "reason": zones.point_reject_reason(cell)})
				return
			zones.apply_casualty(cell, tick)
		"line":
			zones.apply_line(Vector2(float(answers.a[0]), float(answers.a[1])), Vector2(float(answers.b[0]), float(answers.b[1])), tick)
	events.add(tick, "zone_set", {"kind": ZoneSystem.KIND_NAMES.get(kind, kind), "where": zones.log[-1].text if not zones.log.is_empty() else ""})


## 인원점검 (SOP 109-1.3, 200-4.1)
func order_par(tick: int) -> void:
	safety.order_par(COMMANDER, tick)


## 조에 RIT·현장안전담당 임무를 맡기거나 해제한다 (SSG 9, SOP 108-1.4)
func order_role(crew_id: int, role: int, tick: int) -> bool:
	if role != SafetySystem.Role.NONE:
		_decide(tick, "%s 지정 — %s" % [SafetySystem.ROLE_NAMES[role], _crew_name(units.get_crew(crew_id))])
	return safety.order_role(crew_id, role as SafetySystem.Role, COMMANDER, tick)


## 활동 종료 때 감시 지정 (202-6.5)
func set_watch(value: String, tick: int) -> void:
	watch = value
	_decide(tick, "활동 종료 — 재발화 감시: %s" % (value if value != "" else "지정 안 함"))


## 초진 보고가 있었고 지금도 지휘관이 아는 불이 있는가 (SimWorld 가 넣는다 — 진입 금지 판단 요소 ⑥)
var knockdown_seen_fire := Callable()


## 바람 (시나리오 wind.speed_mps)과 강풍 기준 — 진입 금지 판단 요소 ⑦ (SimWorld 가 넣는다)
var wind_mps := 0.0
var strong_wind_mps := 0.0


## 진입 금지 판단 요소 중 지금 해당하는 것 (SOP 102-4.1 ①~⑩, 무전으로 들어온 정보·지휘관이 본 것만). 진입 명령 때 알리고 기록한다
## ① 샤프트(PS) 화염·연기 보고 ⑤ 고립·수관 한계·열 스트레스 교대 요청 ⑦ 강풍 속 화재 (2026-12-08 A7 마무리)
func entry_factors(tick: int) -> PackedStringArray:
	var out: PackedStringArray = []
	var signs: PackedStringArray = []
	for t in ["rollover_sign", "backdraft_sign", "fgi_warning", "flameover_sign", "flameover"]:
		for e in events.of_type(t):
			if tick - int(e.tick) <= safety.factor_recent_ticks and not str(e.room) in signs:
				signs.append(str(e.room))
	if not signs.is_empty():
		out.append("⑧ 특수현상 징후 (%s)" % ", ".join(signs))
	var b := fire.building
	var levels := b.levels()
	for level in levels:
		if level < levels[-1]:
			for y in b.height:
				var found := false
				for x in b.width:
					if _seen_burning(level, x, y):
						found = true
						break
				if found:
					out.append("② 화재 상층부 임무 가능 (%s 화재)" % b.floor_name(level))
					break
			if out.size() > 0 and out[-1].begins_with("②"):
				break
	if not survey.known_hazards().is_empty():
		out.append("⑨ 위험 정보 (%s)" % ", ".join(PackedStringArray(survey.known_hazards())))
	var collapse: PackedStringArray = []
	for e in events.of_type("collapse_sign"):
		collapse.append(str(e.room))
	if not collapse.is_empty():
		out.append("⑨ 붕괴 징후 (%s)" % ", ".join(collapse))
	if _victim_truth() == "있음":
		out.append("⑩ 구조대상자 내부 존재")
	# ③ 시계(視界)가 0인 경우 — 건물 안 대원이 짙은 연기로 방향을 잃었다고 최근 보고했다 (무전으로 들어온 정보만, 2025 차이 A7)
	var dark: PackedStringArray = []
	for e in events.of_type("crew_disoriented"):
		if tick - int(e.tick) <= safety.factor_recent_ticks and not str(e.get("room", "")) in dark:
			dark.append(str(e.get("room", "")))
	if not dark.is_empty():
		out.append("③ 시계 0 (%s)" % ", ".join(dark))
	# ④ 통상적인 소요 시간이 지났는데도 화점을 발견할 수 없는 경우 (화점 못 찾음 보고가 최근에 있었다)
	for e in events.of_type("fire_not_found"):
		if tick - int(e.tick) <= safety.factor_recent_ticks:
			out.append("④ 화점 미발견 (%s)" % str(e.get("crew", "")))
			break
	# ⑥ 건물 안의 출동대가 '초진'을 보고했는데도 밖에서 여전히 진행 중인 화재가 보이는 경우
	if knockdown_seen_fire.is_valid() and bool(knockdown_seen_fire.call()):
		out.append("⑥ 초진 보고 뒤에도 화재가 보임")
	# ① 숨겨진 공간 내에 화재 — 샤프트(PS)로 화염·연기가 번진다는 최근 보고
	for t in ["shaft_heat", "shaft_smoke", "shaft_ignition"]:
		var found := ""
		for e in events.of_type(t):
			if tick - int(e.tick) <= safety.factor_recent_ticks:
				found = str(e.get("floor", e.get("room", "샤프트")))
		if found != "":
			out.append("① 숨겨진 공간 화재 (%s 샤프트)" % found)
			break
	# ⑤ 화재진압 중인 출동대가 지원을 요청 — 고립(엄호·구조 요청)·수관 길이 한계·열 스트레스 교대 요청·긴급탈출
	var asks: PackedStringArray = []
	for t in ["crew_trapped", "hose_limit", "heat_stress_high", "mayday"]:
		for e in events.of_type(t):
			var who := str(e.get("crew", ""))
			if tick - int(e.tick) <= safety.factor_recent_ticks and who != "" and not who in asks:
				asks.append(who)
	if not asks.is_empty():
		out.append("⑤ 지원 요청 (%s)" % ", ".join(asks))
	# ⑦ 바람을 타고 빠르게 번지는 화재 — 강풍(기준 풍속 이상) 속에 지휘관이 본 불이 있다
	if strong_wind_mps > 0.0 and wind_mps >= strong_wind_mps and _any_seen_burning():
		out.append("⑦ 강풍 속 화재 (풍속 %d m/s)" % roundi(wind_mps))
	return out


## 테스트용: 지휘관이 본 불이 있다고 친다
var _seen_burning_any_for_test := false


func _any_seen_burning() -> bool:
	if _seen_burning_any_for_test:
		return true
	var b := fire.building
	for level in b.levels():
		for y in b.height:
			for x in b.width:
				if _seen_burning(level, x, y):
					return true
	return false


## 주요 의사결정과 그때 알던 정보를 기록한다 (SOP 111-2.2 주요 의사결정 근거)
## 지휘관이 알 수 있는 사건인가: 방 이름이 있으면 그 방이 보이거나 곁에 대원이 있어야 한다 (플래시오버·재발화 등 정답 누출 방지)
func observable(e: Dictionary) -> bool:
	var name := str(e.get("room", ""))
	if name == "" or str(e.get("type", "")) in ["victim_found", "victim_trapped", "jump_risk", "collapse", "gas_explosion", "backdraft"]:
		return true
	for c in fire.comps:
		if c.display_name() == name:
			if perception.room_visible(c):
				return true
			for ff in units.firefighters:
				if not ff.incapacitated and ff.level == c.level and c.rect.grow(1).has_point(Vector2i(ff.pos.floor())):
					return true
			return false
	return true


## 판단 기록 (다른 시스템용)
func decide(tick: int, what: String) -> void:
	_decide(tick, what)


func _decide(tick: int, what: String) -> void:
	var t := observed_truth()
	var hz: Array = t.hazards
	decisions.append({
		"tick": tick,
		"decision": what,
		"context": "연소 %s · 구조대상자 %s · 위험 요소 %s · 둘러보기 %d/%d면 · 직접 지휘 %d" % [
			t.fire, t.victims, ", ".join(PackedStringArray(hz)) if not hz.is_empty() else "없음",
			survey.faces_seen.size(), survey.face_keys().size(), direct_count()],
	})


## 단위대 지정 (SOP 105-3.1): 단위지휘관(supervisor 출동대장)·소속 출동대·작전망을 통지한다
func order_division(name: String, supervisor: int, squads: Array[int], tick: int) -> bool:
	if supervisor < 0 or supervisor >= units.squads.size() or not resources.on_scene(supervisor):
		return false
	var members: Array[int] = [supervisor]
	for s in squads:
		if s != supervisor and s >= 0 and s < units.squads.size() and resources.on_scene(s):
			members.append(s)
	var names: PackedStringArray = []
	for s in members:
		names.append(units.squads[s].name)
	var body := "%s 대장을 %s 지휘관으로 지정한다. 소속 %s." % [units.squads[supervisor].name, name, "·".join(names)]
	radio.send(Radio.Priority.TACTICS, COMMANDER, units.squads[supervisor].name, body, tick, _on_division_received.bind(name, supervisor, members))
	return true


func order_division_clear(name: String, tick: int) -> bool:
	var d := org.division_named(name)
	if d == null:
		return false
	radio.send(Radio.Priority.TACTICS, COMMANDER, _division_call(d), "%s 단위대를 해제한다. 소속 출동대는 현장지휘관 직접 지휘." % name, tick, _on_division_cleared.bind(name))
	return true


func move_commander(target: Vector3i) -> void:
	# 선착 펌프차에 타고 있는 동안에는 움직일 수 없다 (내린 뒤부터)
	if commander.aboard:
		return
	survey.touring = false
	var cell := pathfinder.nearest_walkable(target.z, Vector2i(target.x, target.y))
	if cell == Pathfinder.NO_CELL:
		return
	var path := pathfinder.find_path(commander.cell3(), Vector3i(cell.x, cell.y, target.z))
	if not path.is_empty():
		commander.set_path(path)


# --- 무전 수신 처리 ---

func _on_declared(tick: int) -> void:
	_declaring = false
	command_tick = tick
	strategy = report.get("strategy_answer", Strategy.OFFENSIVE)
	_pending_strategy = -1
	var support := str(report.get("support_answer", ""))
	if post:
		post.set_post(report.get("post_cell", Vector2i(commander.pos.floor())), tick, "지휘권 선언")
	events.add(tick, "command_declared", {
		"strategy": STRATEGY_NAMES[strategy],
		"correct": report.correct,
		"scored": report.scored,
	})
	# 상황실은 말투로 (2026-12-08 사용자: 상황실 무전이 글처럼 느껴진다)
	var body := "지휘권 선언과 최초 상황보고 잘 받았습니다."
	if resources.support_options().has(support):
		var names := resources.request_support(support, tick)
		if not names.is_empty():
			body += " %s 지원 출동시키겠습니다." % ", ".join(names)
	radio.send(Radio.Priority.TACTICS, DISPATCH_CENTER, COMMANDER, body, tick)


func _on_entry_received(tick: int, squad_id: int) -> void:
	_entry_pending.erase(squad_id)
	if effective_strategy() == Strategy.DEFENSIVE:
		return
	entry_allowed[squad_id] = true
	var waiting_before := _entry_waiting.duplicate()
	# 입구에서 기다리던 조: 원래 가려던 곳(문 작업 자리·방수 자리·검색 지점 등)으로 다시 간다.
	# 임무 중이어도 문·방수 단계는 길을 다시 찾지 않으므로 여기서 이어 준다 (P9 봇 점검에서 찾음)
	for cr in units.squads[squad_id].crews:
		var w: Dictionary = _entry_waiting.get(cr.id, {})
		var goal: Vector3i = w.get("goal", Vector3i(-1, -1, -1))
		# 아직 입구(멈출 칸)로 걷는 중이어도 다시 보낸다 — 그 길 끝은 입구라, 닿으면 임무를 든 채 서 있었다 (2026-12-18 봇 점검).
		# 다른 곳으로 걷는 중이면(지휘관이 새로 보냄) 건드리지 않는다
		var to_stop: bool = cr.leader.is_moving() and cr.leader.path[-1] == w.get("stop", Vector3i(-1, -1, -1))
		if goal.x >= 0 and (not cr.leader.is_moving() or to_stop):
			units.order_move([cr.id], goal, pathfinder)
		_entry_waiting.erase(cr.id)
	var squad := units.squads[squad_id]
	# 입구에서 기다리던 조 중 갈 층·임무가 아직 없는 조가 있으면 지휘관에게 층을 묻는다 (P4-5: 승인 → 층 고르기)
	var idle: Array[int] = []
	for cr in squad.crews:
		var at_door := approach.has(cr.id) or _entry_waiting.has(cr.id) or waiting_before.has(cr.id)
		if at_door and not floor_goals.has(cr.id) and (tactical == null or tactical.task_of_crew(cr.id) == null):
			idle.append(cr.id)
	if not idle.is_empty():
		events.add(tick, "floor_ask", {"squad": squad.name, "squad_id": squad_id, "crews": idle})
	events.add(tick, "entry_ordered", {
		"squad": squad.name,
		"before_command": not declared(),
		"strategy": STRATEGY_NAMES[strategy],
	})
	var d := org.division_of(squad_id)
	if d:
		d.radio.send_ack(Radio.Priority.TACTICS, squad.name, _division_call(d), "내부 진입 지시 수신, 진입하겠음.", tick)
	else:
		radio.send_ack(Radio.Priority.TACTICS, squad.name, COMMANDER, "내부 진입 명령 수신, 진입하겠음.", tick)


func _on_strategy_received(tick: int, s: Strategy) -> void:
	if _pending_strategy == s:
		_pending_strategy = -1
	strategy = s
	events.add(tick, "strategy_set", {"strategy": STRATEGY_NAMES[s]})
	if s == Strategy.DEFENSIVE:
		entry_allowed.clear()
		_entry_pending.clear()
		safety.withdraw_all(tick)
	# 직접 지휘하는 출동대는 각자, 단위대는 단위지휘관이 한 번 응답한다
	for d in org.divisions:
		radio.send(Radio.Priority.TACTICS, _division_call(d), COMMANDER, "%s 전략 수신, 단위대 전파하겠음." % STRATEGY_NAMES[s], tick)
	for squad in units.squads:
		if resources.on_scene(squad.id) and org.division_of(squad.id) == null:
			radio.send(Radio.Priority.TACTICS, squad.name, COMMANDER, "%s 전략 수신." % STRATEGY_NAMES[s], tick)


func _on_support_received(tick: int, level: String) -> void:
	var names := resources.request_support(level, tick)
	var body := "%s 요청 받았습니다." % level
	if not names.is_empty():
		body += " %s 출동시키겠습니다." % ", ".join(names)
	radio.send(Radio.Priority.TACTICS, DISPATCH_CENTER, COMMANDER, body, tick)


func _on_division_received(tick: int, name: String, supervisor: int, members: Array[int]) -> void:
	var d := org.set_division(name, supervisor, members)
	var names: PackedStringArray = []
	for s in d.squads:
		names.append(units.squads[s].name)
	events.add(tick, "division_set", {
		"division": name,
		"supervisor": units.squads[supervisor].name,
		"squads": "·".join(names),
		"channel": d.radio.channel,
	})
	radio.send(Radio.Priority.TACTICS, _division_call(d), COMMANDER, "%s 지휘 임무 수신. %s 사용." % [name, d.radio.channel], tick)


func _on_division_cleared(tick: int, name: String) -> void:
	if org.clear_division(name):
		events.add(tick, "division_cleared", {"division": name})


## 대기 중인 출동대 투입 (SOP 103-2.1.2). 무전이 전달되면 미뤄 둔 명령을 실행한다.
func _commit(squad_id: int, tick: int) -> void:
	if _commit_pending.has(squad_id):
		return
	_commit_pending[squad_id] = true
	radio.send(Radio.Priority.TACTICS, COMMANDER, units.squads[squad_id].name, "대기 해제, 현장 투입하라.", tick, _on_commit_received.bind(squad_id))


func _on_commit_received(tick: int, squad_id: int) -> void:
	_commit_pending.erase(squad_id)
	resources.commit(squad_id, tick)
	for h in _held:
		h.wait.erase(squad_id)
	radio.send(Radio.Priority.TACTICS, units.squads[squad_id].name, COMMANDER, "투입 명령 수신.", tick)


func _check_span(tick: int) -> void:
	var n := direct_count()
	var level := 2 if n > org.span_max else (1 if n > org.span_ideal else 0)
	if level > _span_level:
		events.add(tick, "span_warning", {
			"level": "한계 초과" if level == 2 else "적정 초과",
			"count": n, "ideal": org.span_ideal, "max": org.span_max,
		})
	_span_level = level


func _report(e: Dictionary, tick: int) -> void:
	# 지휘관이 직접 본 것 (밖에서 열린 창으로 — 롤오버 등): 무전이 아니라 바로 상황판에 (2026-11-25)
	if bool(e.get("seen_by_commander", false)):
		if on_seen.is_valid():
			on_seen.call(e, tick)
		return
	var sender := str(e.get("crew", e.get("vehicle", e.get("squad", ""))))
	if sender == "":
		sender = "진입 대원"
	var key := "%s:%s" % [e.type, sender]
	var last: int = _last_report.get(key, -_report_repeat_ticks)
	if tick - last < _report_repeat_ticks:
		return
	_last_report[key] = tick
	last_report_tick[sender] = tick
	# "… — 진압1 1조"처럼 보낸 쪽 이름으로 끝나는 문장은 이름을 뺀다 (무전 앞에 이미 나온다)
	var body := SimEventLog.describe_text(e).trim_suffix(" — " + sender)
	var priority: Radio.Priority = REPORT_PRIORITY[e.type]
	# 긴급탈출 상황에서는 대원 안전·구조대상자 외의 무전을 멈춘다 (109-1.2.3 무선 침묵)
	if safety.emergency() and priority > Radio.Priority.VICTIM:
		safety.suppressed_reports += 1
		return
	var d := org.division_of(_squad_of_sender(sender))
	# 단위대 소속이면 대원 안전·구조대상자 외의 보고는 단위지휘관에게 작전망으로
	var m: Radio.Message
	if d and priority > Radio.Priority.VICTIM:
		m = d.radio.send(priority, sender, _division_call(d), body + ".", tick)
	else:
		m = radio.send(priority, sender, COMMANDER, body + ".", tick)
	# 상황판(KnowledgeBoard)은 이 보고가 전달될 때 올린다 (P10-1)
	if m:
		m.data = e


# --- 최초 상황보고 ---

## 연소 상황 보기: 연기만 확인 / 층별 화염 확인 / 여러 층 화염 확인
func fire_options() -> Array[String]:
	var out: Array[String] = [SMOKE_ONLY]
	for level in fire.building.levels():
		out.append("%s 화염 확인" % fire.building.floor_name(level))
	out.append(MULTI_FLOOR_FIRE)
	return out


## 지금까지 현장에서 확인할 수 있었던 사실 (보이지 않은 것은 "확인 중"이 정답).
func observed_truth() -> Dictionary:
	var b := fire.building
	var fire_levels: Array[int] = []
	for level in b.levels():
		var found := false
		for y in b.height:
			for x in b.width:
				if _seen_burning(level, x, y):
					found = true
					break
			if found:
				break
		if found:
			fire_levels.append(level)
	var fire_text := SMOKE_ONLY
	if fire_levels.size() == 1:
		fire_text = "%s 화염 확인" % b.floor_name(fire_levels[0])
	elif fire_levels.size() > 1:
		fire_text = MULTI_FLOOR_FIRE
	var hazards: Array[String] = []
	if not events.of_type("rollover_sign").is_empty() or not events.of_type("backdraft_sign").is_empty() or not events.of_type("flameover_sign").is_empty():
		hazards.append("특수현상 징후")
	for h in report_truth.get("hazards", []):
		if not str(h) in hazards:
			hazards.append(str(h))
	for h in survey.known_hazards():
		if not h in hazards:
			hazards.append(h)
	hazards.sort()
	var n := b.levels().size()
	return {
		"fire": fire_text,
		"victims": _victim_truth(),
		"use": str(report_truth.get("use", "")),
		"floors": "%d층" % n if n < 4 else "4층 이상",
		"structure": b.structure,
		"hazards": hazards,
		"access": str(report_truth.get("vehicle_access", "")),
		"strategy": recommended_strategy(),
	}


## 추천 전략 (추정 기준): 플래시오버 전이면 공격, 이후에는 구조대상자 가능성이 있으면 병행, 없으면 방어
func recommended_strategy() -> Strategy:
	var developed := false
	for c in fire.comps:
		if c.flashed:
			developed = true
	if not developed:
		return Strategy.OFFENSIVE
	return Strategy.COMBINED if _victim_truth() == "있음" else Strategy.DEFENSIVE


## 상황보고 답을 확인 가능한 사실과 비교한다. 정답이 없는 항목(활동 계획 등)은 기록만 한다.
func grade_report(answers: Dictionary) -> Dictionary:
	var truth := observed_truth()
	var items: Array[Dictionary] = []
	items.append(_item(1, "도착 출동대", arrived_text(), null))
	items.append(_item(2, "연소 상황", answers.get("fire", ""), truth.fire))
	items.append(_item(2, "구조대상자", answers.get("victims", ""), truth.victims))
	items.append(_item(3, "건물 용도", answers.get("use", ""), truth.use if truth.use != "" else null))
	items.append(_item(3, "층수", answers.get("floors", ""), truth.floors))
	items.append(_item(3, "건축 구조", answers.get("structure", ""), truth.structure))
	var hazards: Array[String] = []
	for h in answers.get("hazards", []):
		hazards.append(str(h))
	hazards.sort()
	items.append(_item(4, "위험 요소", ", ".join(PackedStringArray(hazards)) if not hazards.is_empty() else "없음",
		", ".join(PackedStringArray(truth.hazards)) if not truth.hazards.is_empty() else "없음"))
	items.append(_item(5, "지휘권 선언", "%s, %s" % [commander_title, commander_position_text()], null))
	var acts: Array = answers.get("activities", [])
	items.append(_item(6, "소방 활동", ", ".join(PackedStringArray(acts)) if not acts.is_empty() else "없음", null))
	var s := int(answers.get("strategy", Strategy.OFFENSIVE))
	items.append(_item(7, "전략", STRATEGY_NAMES[s], STRATEGY_NAMES[truth.strategy]))
	items.append(_item(8, "지원 요청", answers.get("support", ""), null))
	# 2025 SOP 101-2.1은 8개 항목이다. 차량 진입·회차는 교재(이전 판) 항목이라 참고로만 남긴다
	items.append(_item(9, "차량 진입·회차 (참고)", answers.get("access", ""), null))
	var correct := 0
	var scored := 0
	for it in items:
		if it.scored:
			scored += 1
			if it.correct:
				correct += 1
	return {"items": items, "correct": correct, "scored": scored, "strategy_answer": s}


## 도착 출동대: 차가 현장에 선 출동대만. 선착 펌프차가 아직 들어오는 중이면 그 출동대 (지휘관이 타고 있다)
func arrived_text() -> String:
	var names: PackedStringArray = []
	for squad in units.squads:
		if resources.truck_in(squad.id):
			names.append(squad.name)
	if names.is_empty() and resources.first_pump() != null:
		return units.squads[resources.first_pump().squad_id].name
	return "·".join(names)


## 지휘 위치: 건물 방면(SOP 105-2.2) + 가까운 차량. 예: "A면 펌프차 옆"
func commander_position_text() -> String:
	var b := fire.building
	var rect := b.footprint(b.levels()[0])
	var p := commander.pos
	var dx := p.x - clampf(p.x, rect.position.x, rect.end.x)
	var dy := p.y - clampf(p.y, rect.position.y, rect.end.y)
	var dir := ""
	if absf(dy) >= absf(dx):
		dir = "south" if dy > 0 else "north"
	else:
		dir = "east" if dx > 0 else "west"
	var face := ""
	for key: String in b.faces:
		if b.faces[key] == dir:
			face = "%s면" % key
	if _indoor(commander.level, p):
		face = "건물 내부"
	var text := face
	var best_d := NEAR_VEHICLE_CELLS
	for v in units.vehicles:
		var d := v.pos.distance_to(p)
		if d < best_d:
			best_d = d
			text = "%s %s 옆" % [face, v.short_name]
	return text


## 구조대상자 가능성 (확인한 정보 기준: 있음 / 없음 / 확인 중)
func victim_truth() -> String:
	return _victim_truth()


func _victim_truth() -> String:
	if bool(dispatch.get("reported_victims", false)):
		return "있음"
	for v in rescue.victims:
		if v.discovered:
			return "있음"
	for c in fire.comps:
		if c.searched_tick < 0 and not fire.is_exposure_comp(c):
			return "확인 중"
	return "없음"


func _report_text(a: Dictionary) -> String:
	var parts: PackedStringArray = []
	parts.append("%s 현장 도착." % arrived_text())
	parts.append("%s %s %s, %s." % [a.get("floors", ""), a.get("structure", ""), a.get("use", ""), a.get("fire", "")])
	parts.append("구조대상자 %s." % a.get("victims", ""))
	var hz: Array = a.get("hazards", [])
	parts.append("위험 요소 %s." % (", ".join(PackedStringArray(hz)) if not hz.is_empty() else "없음"))
	parts.append("%s, %s에서 지휘권 선언." % [commander_title, commander_position_text()])
	var acts: Array = a.get("activities", [])
	if not acts.is_empty():
		parts.append("%s 실시." % ", ".join(PackedStringArray(acts)))
	parts.append("%s 전략." % STRATEGY_NAMES[int(a.get("strategy", Strategy.OFFENSIVE))])
	parts.append("지원 %s." % a.get("support", ""))
	# 차량 진입·회차는 2025년판 8개 항목 밖 — 골랐을 때만 덧붙인다
	if str(a.get("access", "")) != "":
		parts.append("차량 %s." % a.get("access", ""))
	return " ".join(parts)


static func _item(no: int, name: String, answer: Variant, truth: Variant) -> Dictionary:
	var scored := truth != null
	return {
		"no": no,
		"name": name,
		"answer": str(answer),
		"truth": str(truth) if scored else "",
		"scored": scored,
		"correct": scored and str(answer) == str(truth),
	}


# --- 도움 함수 ---

## 건물 밖에 있는 대원이 건물 안으로 들어가려 하면 입구 앞에서 경로를 자른다. 잘랐으면 true.
func _gate(ff: Firefighter) -> bool:
	if ff.path.is_empty() or _indoor(ff.level, ff.pos):
		return false
	for i in ff.path.size():
		var wp := ff.path[i]
		if _indoor(wp.z, Vector2(wp.x, wp.y)):
			ff.path.resize(i)
			return true
	return false


## 대원이 불타는 것을 본 적이 있는 칸인지 (정보 안개가 꺼져 있으면 실제 상태)
func _seen_burning(level: int, x: int, y: int) -> bool:
	var i := fire.grid.index(level, x, y)
	if not perception.enabled:
		return fire.grid.state[i] == FuelGrid.State.BURNING
	return perception.seen_burning[i] == 1


func _indoor(level: int, p: Vector2) -> bool:
	return not fire.building.cell(level, floori(p.x), floori(p.y)) in BuildingData.OUTDOOR


## 명령을 받는 출동대 (투입·통솔범위 판정용). 지휘 명령(선언·전략·지휘관 이동 등)은 빈 배열.
func _order_squads(cmd: RefCounted) -> Array[int]:
	var out: Array[int] = []
	var crew_ids: Array[int] = []
	if cmd is MoveCommand or cmd is TacticalCommand:
		crew_ids = cmd.crew_ids
	elif cmd is EquipmentCommand:
		crew_ids = cmd.crew_ids
		if cmd.action in ["vehicle_move", "hydrant", "supply"]:
			var v := units.get_vehicle(cmd.vehicle_id)
			if v:
				out.append(v.squad_id)
	elif cmd is CommandOrder and cmd.action == "entry":
		out.assign(cmd.squad_ids)
	for id in crew_ids:
		var c := units.get_crew(id)
		if c and not c.squad_id in out:
			out.append(c.squad_id)
	return out


## "진압1 1조", "진압1 펌프차", "진압1" → 진압1의 id (없으면 -1)
func _squad_of_sender(sender: String) -> int:
	for squad in units.squads:
		if sender == squad.name or sender.begins_with(squad.name + " "):
			return squad.id
	return -1


func _division_call(d: Organization.Division) -> String:
	return "%s 지휘관" % d.name


func _crew_name(c: Crew) -> String:
	return units.crew_name(c)


# --- 보고 요청 (분대 명령 칸 A 대기 ▸ 보고 요청, R7c) ---

## 지휘관이 조에게 상황 보고를 요청한다 (SOP 107-1.6). 요청이 전달되면 조가 위치·임무·공기를 보고한다
func request_report(crew_ids: Array, tick: int) -> void:
	for id in crew_ids:
		var c := units.get_crew(int(id))
		if c == null or c.leader.incapacitated:
			continue
		radio.send(Radio.Priority.TACTICS, COMMANDER, _crew_name(c), "현재 위치와 상황 보고하라.", tick, _on_report_requested.bind(c.id))


func _on_report_requested(tick: int, crew_id: int) -> void:
	var c := units.get_crew(crew_id)
	if c == null or c.leader.incapacitated:
		return
	var name := _crew_name(c)
	var room := fire.compartment_at(c.leader.level, floori(c.leader.pos.x), floori(c.leader.pos.y))
	var where := room.display_name() if room else ("%s 외부" % fire.building.floor_name(c.leader.level) if c.leader.level > 1 else "건물 밖")
	var air := 1.0
	for ff in c.members():
		air = minf(air, ff.air_ratio())
	var task := tactical.mission_text(crew_id) if tactical else ""
	var parts: PackedStringArray = ["현재 %s" % where, "임무 %s" % (task if task != "" else "없음(대기)"), "공기 %s" % Firefighter.bar_text(air)]
	if room and room.soot / maxf(room.layer_volume(), 0.05 * room.volume) > 0.02:
		parts.append("짙은 연기")
	last_report_tick[name] = tick
	radio.send(Radio.Priority.TACTICS, name, COMMANDER, ", ".join(parts) + ".", tick)
	events.add(tick, "crew_report", {"crew": name, "text": ", ".join(parts)})


# --- 진입구·층·계단 고르기 (P4-5) ---

## 진입구 안쪽 첫 칸 (로비). 진입 허가 전이면 대원은 문 앞에서 멈춰 허가를 묻는다
func entry_inner(e: EntryPoints.Entry) -> Vector3i:
	var inward := Vector2i(roundi(-e.outward.x), roundi(-e.outward.y))
	var c := pathfinder.nearest_walkable(e.level, e.door + inward, 2)
	if c == Pathfinder.NO_CELL:
		c = e.door
	return Vector3i(c.x, c.y, e.level)


## 밖의 조를 고른 진입구 앞으로 보낸다 (대면 지시라 바로). 이미 안에 있는 조는 그대로.
## 문 앞에 닿으면 진입 허가를 묻고(_step_approach), 허가가 있으면 문을 열고 로비로 들어간다
## only_open = 문만 연다 (명령판 '문 개방', 2026-12-09): 열고 나면 들어가지 않고 입구에서 대기
func order_approach(crew_ids: Array, e: EntryPoints.Entry, tick: int, only_open := false) -> void:
	if e == null:
		return
	var out: Array[int] = []
	for id in crew_ids:
		var c := units.get_crew(int(id))
		if c and not _indoor(c.leader.level, c.leader.pos):
			out.append(c.id)
			if tactical:
				tactical.cancel(c.id)
			if doors:
				doors.cancel(c.id)
			approach[c.id] = e.index
			if only_open:
				open_only[c.id] = true
				floor_goals.erase(c.id)
				floor_missions.erase(c.id)
			else:
				open_only.erase(c.id)
	if out.is_empty():
		return
	units.order_move(out, e.outside, pathfinder, Vector3i(-1, -1, -1), true)
	var names := PackedStringArray()
	for id in out:
		names.append(_crew_name(units.get_crew(id)))
	events.add(tick, "entry_approach", {"crew": ", ".join(names), "entry": e.name, "open_only": only_open})
	_decide(tick, ("%s %s 문 개방" if only_open else "%s 진입구 %s") % [", ".join(names), e.name])


## 지휘관이 층을 골랐다. 안의 조는 무전으로, 밖의 조는 대면으로. 밖의 조는 진입구(e, 없으면 가까운 문)로 들어간다
func order_floor(crew_ids: Array, level: int, e: EntryPoints.Entry, tick: int) -> void:
	if not fire.building.has_level(level):
		return
	var inside: Array[int] = []
	var outside: Array[int] = []
	for id in crew_ids:
		var c := units.get_crew(int(id))
		if c == null:
			continue
		if _indoor(c.leader.level, c.leader.pos):
			inside.append(c.id)
		else:
			outside.append(c.id)
	if not outside.is_empty():
		# 진입구를 고르지 않았으면: 이미 가고 있는 진입구, 없으면 가장 가까운 진입구
		if e == null:
			e = _approach_entry(outside)
		order_approach(outside, e, tick)
		_set_floor_goal(outside, level, tick)
	for id in inside:
		var c := units.get_crew(id)
		radio.send(Radio.Priority.TACTICS, COMMANDER, _crew_name(c), "%s으로 이동하라." % fire.building.floor_name(level), tick,
			func(t: int) -> void: _set_floor_goal([id], level, t))


## 지시 창의 층 임무 (2026-11-17): 그 층으로 보내고(order_floor — 진입구·진입 허가·계단 묻기), 닿으면 층 단위 임무를 시작한다
## new_hose = 화재진압에서 그 층에 놓인 관창을 이어받지 않고 자기 차에서 새 수관을 깐다 (지시 창, 2026-12-11)
func order_floor_mission(crew_ids: Array, level: int, e: EntryPoints.Entry, kind: String, tick: int, new_hose := false) -> void:
	if not fire.building.has_level(level) or not kind in ["search", "attack", "watch"]:
		return
	# 화재진압은 호스부터 (2026-11-24 사용자·현직 소방관): 밖에서 대기하던 조는 문으로 가지 않고 자기 펌프차 후면에서 호스를 꺼낸 뒤
	# 깔면서 진입구로 간다 (docs/motions.md E1 → E4). 전에는 문을 열고 건물에 들어선 뒤에야 차로 돌아가 호스를 꺼냈다.
	# 목표 층의 옥내 방수구를 쓸 수 있으면(연결송수관) 차에서 꺼내 가지 않는다 — 그 층에서 결합한다
	var now: Array = []
	for id in crew_ids:
		var c := units.get_crew(int(id))
		if c == null:
			continue
		# 새 임무: '교체 뒤 관창으로 돌아가기'·'막힌 철수 다시 잇기'는 잊는다 (2026-11-24 검사)
		safety.forget_return(c.id)
		if kind == "attack" and new_hose:
			floor_new_hose[c.id] = true
		else:
			floor_new_hose.erase(c.id)
		# 호스를 든 조가 인명검색을 받았다 (2026-12-09 사용자 결정, 소방전술1 화재 1차·2차 검색 · SOP 202-5.3 정밀탐색):
		# 그 층이나 관창이 있는 층에 아직 불이 있으면 호스를 든 채 1차 검색(호스 줄을 따라 양옆), 불이 꺼졌으면
		# 관창을 그 자리에 두고 맨몸으로 정밀검색 (호스를 든 채 하는 검색은 잔불정리 임무 — 화장실·발코니 인명검색 병행)
		if kind == "search" and water and water.held_hose(c.id) != null:
			if _fire_near_hose(c.id, level):
				events.add(tick, "search_with_hose", {"crew": _crew_name(c), "crew_id": c.id})
				radio.send(Radio.Priority.TACTICS, _crew_name(c), COMMANDER, "불이 남아 있어 호스를 든 채 1차 검색 실시.", tick)
			elif water.drop_nozzle(c.id, tick):
				events.add(tick, "search_hose_left", {"crew": _crew_name(c), "crew_id": c.id})
				radio.send(Radio.Priority.TACTICS, _crew_name(c), COMMANDER, "관창 두고 정밀검색 실시.", tick)
		# 층 검색을 받았으면 꺼내러 가던 호스는 거두고 놓고 간 관창은 주인을 푼다 (2026-11-24 — 호스가 필요 없는 임무)
		if kind != "attack" and water:
			water.cancel_fetch(c.id, tick)
			water.release_dropped(c.id)
			_hose_first.erase(c.id)
		if kind == "attack" and water and not _indoor(c.leader.level, c.leader.pos) and not water.uses_outlet(level) \
				and (water.held_hose(c.id) != null or water.ensure_hose(c.id, level, tick, not new_hose)) and water.fetching(c.id):
			if tactical:
				tactical.cancel(c.id)
			if doors:
				doors.cancel(c.id)
			clear_floor_goal(c.id)
			_hose_first[c.id] = {"level": level, "entry": e, "kind": kind}
			floor_missions[c.id] = kind
			continue
		now.append(c.id)
	if now.is_empty():
		return
	order_floor(now, level, e, tick)
	for id: int in now:
		floor_missions[id] = kind


## 그 조가 든 호스로 아직 불을 상대해야 하는가: 검색할 층이나 관창이 있는 층에 타는 칸이 있다
func _fire_near_hose(crew_id: int, level: int) -> bool:
	var h := water.held_hose(crew_id)
	var nozzle_level := h.points[-1].z if h != null and not h.points.is_empty() else level
	for i in fire.grid.burning:
		var z := fire.grid.cell_of(i).z
		if z == level or z == nozzle_level:
			return true
	return false


## 그 조가 놓인 관창을 잡으러(호스를 따라 건물 안으로) 가도 되는가 (2026-11-24 검사): 이미 건물 안이면 된다.
## 밖이면 그 출동대가 진입 허가를 받았고 지금 진입 금지 요소(방어 전략·특수현상·붕괴 징후)가 없을 때만 — 진입 허가 카드를 건너뛰지 않게
func can_take_hose(crew_id: int) -> bool:
	var c := units.get_crew(crew_id)
	if c == null:
		return false
	if _indoor(c.leader.level, c.leader.pos):
		return true
	if not can_enter(c.squad_id):
		return false
	return str(entry_verdict(c, clock.tick if clock else 0).verdict) != "deny"


## 공기호흡기 교체로 관창을 놓고 나온 조 (2026-11-24 사용자 결정): 교체가 끝나면 "교체 완료, 재진입" 보고 후 호스를 따라
## 관창으로 다시 들어가 잡고 하던 임무를 잇는다. 진입 금지 요소(방어 전략·특수현상·붕괴 징후)가 있으면 들어가지 않고 지시를 기다린다.
## 그 사이 교대조가 관창을 이어받았으면 밖에서 대기
## 자원대기소 지정 (SOP 223-2.8, 2026-12-14 사용자 결정): 그 층 첫 계단 앞에 예비 용기를 올린다 (staging_setup_s 뒤 쓸 수 있음).
## 1층(지상)이면 차 옆에서 바꾸면 되므로 정하지 않는다. 정했으면 true
func order_staging(level: int, tick: int) -> bool:
	if conditions == null or stairs == null or level <= 1 or not fire.building.has_level(level) or stairs.cores(level).is_empty():
		return false
	# 계단 칸이 아닌 계단 앞 바닥 칸 (계단 칸에 세우면 뒤따르는 조원이 위층 같은 자리에서 멈춘다)
	var mid := stairs.center(level, 0)
	var b := fire.building
	var cell := Vector2i(-1, -1)
	var best := INF
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var p := Vector2i(mid.floor()) + Vector2i(dx, dy)
			if not b.is_walkable(level, p.x, p.y) or b.cell(level, p.x, p.y) == BuildingData.Cell.STAIRS:
				continue
			var d := (Vector2(p) + Vector2(0.5, 0.5)).distance_to(mid)
			if d < best:
				best = d
				cell = p
	if cell.x < 0:
		return false
	conditions.staging = Vector3i(cell.x, cell.y, level)
	conditions.staging_ready = false
	conditions.staging_cylinders = conditions.staging_capacity
	_staging_ready_tick = tick + roundi(conditions.staging_setup_s / SimClock.TICK_DT)
	events.add(tick, "staging_set", {"level": fire.building.floor_name(level), "cylinders": conditions.staging_capacity,
		"ready_s": roundi(conditions.staging_setup_s)})
	return true


func _step_staging(tick: int) -> void:
	if conditions == null or conditions.staging.x < 0 or conditions.staging_ready or tick < _staging_ready_tick:
		return
	conditions.staging_ready = true
	events.add(tick, "staging_ready", {"level": fire.building.floor_name(conditions.staging.z), "cylinders": conditions.staging_cylinders})


func _step_air_swaps(tick: int) -> void:
	if safety.air_swaps.is_empty() or water == null:
		return
	for id: int in safety.air_swaps.keys():
		var c := units.get_crew(id)
		var s: Dictionary = safety.air_swaps[id]
		if c == null or c.leader.incapacitated:
			safety.air_swaps.erase(id)
			continue
		var h := water.hose_of_crew(id)
		if str(s.state) == "out":
			# 자원대기소(건물 안)에서 바꾸는 조는 그 곁에 서 있으면 된다 (2026-12-14)
			var at_staging := conditions != null and conditions.near_staging(c.leader.level, c.leader.pos)
			if c.leader.is_moving() or (_indoor(c.leader.level, c.leader.pos) and not at_staging):
				continue
			var full := true
			for ff in c.members():
				if not ff.incapacitated and ff.air_ratio() < safety.air_full_ratio:
					full = false
			if not full:
				continue
			# 휴식·건강 확인 (SOP 201-3.5 휴식처, 111-1.5 건강 확인 뒤 재진입): 열 스트레스가 높은 조원이 있으면 바깥에서 식힌다
			var hot := false
			for ff in c.members():
				if not ff.incapacitated and ff.heat_stress > safety.rehab_stress_ratio:
					hot = true
			if hot:
				if not s.has("rest_tick"):
					s["rest_tick"] = tick
					events.add(tick, "rehab_rest", {"crew": _crew_name(c), "crew_id": id})
				continue
			if s.has("rest_tick"):
				if not s.has("check_tick"):
					s["check_tick"] = tick
				if tick - int(s.check_tick) < safety.rehab_check_ticks:
					continue
				if not s.has("checked"):
					s["checked"] = true
					events.add(tick, "rehab_checked", {"crew": _crew_name(c), "crew_id": id, "s": roundi((tick - int(s.rest_tick)) * SimClock.TICK_DT)})
			if h == null or not h.dropped:
				events.add(tick, "air_swap_done", {"crew": _crew_name(c), "crew_id": id, "text": "교대조가 관창 인수 — 밖에서 대기"})
				safety.air_swaps.erase(id)
				continue
			var v := entry_verdict(c, tick)
			if str(v.verdict) == "deny":
				events.add(tick, "air_swap_done", {"crew": _crew_name(c), "crew_id": id, "text": "재진입 보류 (%s) — 지시 바람" % v.reason})
				safety.air_swaps.erase(id)
				continue
			events.add(tick, "air_swap_done", {"crew": _crew_name(c), "crew_id": id, "text": "호스 따라 재진입"})
			water.return_to_nozzle(id, tick)
			s.state = "back"
		elif h == null or (not h.held() and not h.to_nozzle):
			# 다른 지시를 받아 관창으로 가던 것을 멈췄다
			safety.air_swaps.erase(id)
		elif h.held():
			# 관창을 다시 잡았다: 하던 임무를 잇는다
			var r: Dictionary = s.get("resume", {})
			safety.air_swaps.erase(id)
			if not r.is_empty() and tactical:
				tactical.order(str(r.action), id, r.target, tick)


## 호스를 다 꺼낸 조를 진입구로 보낸다 (order_floor_mission 이 미뤄 둔 것)
func _step_hose_first(tick: int) -> void:
	if _hose_first.is_empty() or water == null:
		return
	for id: int in _hose_first.keys():
		var c := units.get_crew(id)
		if c == null or c.leader.incapacitated or water.hose_of_crew(id) == null:
			_hose_first.erase(id)
			continue
		if water.fetching(id):
			continue
		var w: Dictionary = _hose_first[id]
		_hose_first.erase(id)
		order_floor([id], int(w.level), w.entry, tick)
		floor_missions[id] = str(w.kind)


## 진입구 앞에서 진입 허가를 기다리는 출동대 (P4-5 동시 진입)
func waiting_squads() -> Array[int]:
	var out: Array[int] = []
	var ids: Array = approach.keys() + _entry_waiting.keys()
	for id in ids:
		var c := units.get_crew(int(id))
		if c == null or c.leader.is_moving() or can_enter(c.squad_id) or _entry_denied.has(c.squad_id) or _entry_pending.has(c.squad_id):
			continue
		if not c.squad_id in out:
			out.append(c.squad_id)
	return out


func _approach_entry(crew_ids: Array) -> EntryPoints.Entry:
	# 불난 건물의 문만 (이웃 건물 문으로 들어가 그 집을 '그 층'으로 착각하지 않게, 2026-11-17)
	var list: Array = interior.entries.main_entries() if interior.entries else []
	if list.is_empty() or crew_ids.is_empty():
		return null
	var first := int(crew_ids[0])
	# 이미 가고 있는 진입구 (approach 값은 전체 진입구 목록의 번호)
	if approach.has(first) and int(approach[first]) < interior.entries.list.size():
		return interior.entries.list[int(approach[first])]
	var c := units.get_crew(first)
	var best: EntryPoints.Entry = null
	for en: EntryPoints.Entry in list:
		if en.level == c.leader.level and (best == null or c.leader.pos.distance_to(Vector2(en.outside.x, en.outside.y)) < c.leader.pos.distance_to(Vector2(best.outside.x, best.outside.y))):
			best = en
	return best if best else list[0]


## 진입구로 가는 조 (매 틱 — 진입 허가 재요청이 틱 단위로 맞춰져 있다): 문 앞에 닿으면 허가를 묻는다.
## 허가가 있으면 문을 열고(잠겼으면 파괴) 로비로 들어간다
func _step_approach(tick: int) -> void:
	if approach.is_empty():
		return
	var list: Array = interior.entries.list if interior.entries else []
	for id: int in approach.keys():
		var c := units.get_crew(id)
		var ei: int = approach[id]
		if c == null or c.leader.incapacitated or ei >= list.size():
			approach.erase(id)
			continue
		var e: EntryPoints.Entry = list[ei]
		var dtask: DoorSystem.Task = doors.task_of_crew(id) if doors else null
		if dtask != null and dtask.stacked(id):
			# 다른 분대가 문을 여는 동안 문 옆 대기 자리에 있다 — 그 자리는 진입구에서 멀 수 있다 (2026-11-24 검사에서 찾음)
			_stacked_at_entry[id] = true
		if c.leader.is_moving() or dtask != null:
			continue
		if _indoor(c.leader.level, c.leader.pos):
			approach.erase(id)
			_stacked_at_entry.erase(id)
			continue
		var wait_r := ENTRY_WAIT_RADIUS + (doors.stack_reach_cells() if _stacked_at_entry.has(id) and doors else 0.0)
		if c.leader.level != e.level or c.leader.pos.distance_to(Vector2(e.outside.x, e.outside.y) + Vector2(0.5, 0.5)) > wait_r:
			_stacked_at_entry.erase(id)
			# 다른 곳에 멈췄다 (다른 명령 등) — 잊는다
			approach.erase(id)
			continue
		# 2026-12-09 사용자 결정: 문 먼저 → 연 뒤 진입 허가. 잠긴 문은 파괴 허가를 묻는다 (SOP 202-3.3 진입구 설정을 위한 파괴는
		# 현장지휘관의 명령, 202-3.1 진입 지시는 현장지휘관). 문을 여는 것만으로는 들어가지 않는다 (SSG 4-1.1.5 옆 벽에서 천천히 개방)
		if not e.opening.is_open:
			if e.opening.locked and not force_allowed.has(e.opening.index):
				_request_force(c, e, tick)
				continue
			if doors:
				doors.request(id, Vector3i(e.door.x, e.door.y, e.level), true, tick)
			continue
		if open_only.has(id):
			# 문만 열었다: 입구에서 대기 (다른 분대가 들어가거나 배연·관창 배치에 쓴다)
			approach.erase(id)
			open_only.erase(id)
			_stacked_at_entry.erase(id)
			events.add(tick, "door_opened_hold", {"crew": _crew_name(c), "crew_id": id, "entry": e.name})
			radio.send(Radio.Priority.TACTICS, _crew_name(c), COMMANDER, "%s 개방 완료. 입구에서 대기." % e.name, tick)
			continue
		if not can_enter(c.squad_id):
			if _entry_denied.has(c.squad_id):
				continue
			var last: int = _entry_wait_tick.get(c.id, -_entry_wait_ticks)
			if tick - last >= _entry_wait_ticks:
				_entry_wait_tick[c.id] = tick
				events.add(tick, "entry_wait", {"crew": _crew_name(c)})
			_request_entry(c, tick)
			continue
		approach.erase(id)
		_stacked_at_entry.erase(id)
		units.order_move([id] as Array[int], entry_inner(e), pathfinder)


## 잠긴 바깥 문 앞: 파괴 개방 허가를 무전으로 묻는다 (카드 ENTRY-FORCE-01). 답이 오기 전에는 다시 묻지 않는다
func _request_force(c: Crew, e: EntryPoints.Entry, tick: int) -> void:
	if _force_asking.has(e.opening.index):
		return
	# 지난 물음에 답이 없었다: 입구에서 잠시 기다렸다가 다시 묻는다 (진입 허가와 같은 간격)
	if tick - int(_force_hold.get(e.opening.index, -_entry_wait_ticks)) < _entry_wait_ticks:
		return
	_force_asking[e.opening.index] = c.id
	var o := e.opening
	var ctx := {"crew": _crew_name(c), "crew_id": c.id, "squad_id": c.squad_id, "door_name": e.name, "entry": e.index,
		"door": [o.cells[0].x, o.cells[0].y, o.level], "fire_door": fire.building.is_fire_door(o.cells[0]), "open_only": open_only.has(c.id)}
	radio.send_ack(Radio.Priority.TACTICS, _crew_name(c), COMMANDER, "%s 잠겨 있습니다. 파괴 개방 허가 요청." % e.name, tick,
		func(t: int) -> void: events.add(t, "force_request", ctx))


## 파괴 개방 허가 카드의 답 (CardSystem effect force_entry·force_hold).
## force: 그 문 앞의 조가 파괴해 연다. hold: 파괴하지 않고 문 앞에서 대기 (다른 진입구를 찾거나 다시 지시)
func answer_force(opening_index: int, force: bool, tick: int) -> void:
	_force_asking.erase(opening_index)
	_force_hold.erase(opening_index)
	var names := PackedStringArray()
	var at_door: Array[int] = []
	for id: int in approach.keys():
		var list: Array = interior.entries.list if interior.entries else []
		var ei: int = approach[id]
		if ei < list.size() and (list[ei] as EntryPoints.Entry).opening.index == opening_index:
			at_door.append(id)
			names.append(_crew_name(units.get_crew(id)))
	if force:
		force_allowed[opening_index] = true
		_decide(tick, "%s 파괴 개방 허가" % ", ".join(names))
		return
	for id in at_door:
		approach.erase(id)
		open_only.erase(id)
		_stacked_at_entry.erase(id)
		floor_goals.erase(id)
		floor_missions.erase(id)
	_decide(tick, "%s 파괴 보류 — 문 앞 대기" % ", ".join(names))
	if not names.is_empty():
		radio.send(Radio.Priority.TACTICS, COMMANDER, names[0], "파괴하지 말고 문 앞에서 대기하라.", tick)


func _set_floor_goal(crew_ids: Array, level: int, tick: int) -> void:
	var names := PackedStringArray()
	for id in crew_ids:
		var c := units.get_crew(int(id))
		if c == null:
			continue
		floor_goals[c.id] = level
		_floor_routed.erase(c.id)
		stair_asks.erase(c.id)
		if tactical and _indoor(c.leader.level, c.leader.pos):
			tactical.cancel(c.id)
		names.append(_crew_name(c))
	if not names.is_empty():
		_decide(tick, "%s %s으로" % [", ".join(names), fire.building.floor_name(level)])


## 계단을 골랐다 (stair_asks의 답): 무전으로 알리고, 받으면 그 계단으로
func order_stair(crew_id: int, core: int, tick: int) -> void:
	var c := units.get_crew(crew_id)
	var ask: Dictionary = stair_asks.get(crew_id, {})
	if c == null or stairs == null or ask.is_empty():
		return
	var lv: int = ask.level
	var goal: int = ask.goal
	stair_asks.erase(crew_id)
	_floor_routed[crew_id] = tick
	var label: String = stairs.label(lv, core)
	var sd: String = stairs.side(lv, core, exposure)
	events.add(tick, "stair_picked", {"crew": _crew_name(c), "stair": label, "side": sd, "level": fire.building.floor_name(goal)})
	_decide(tick, "%s %s%s으로 %s" % [_crew_name(c), label, " (%s)" % sd if sd != "" else "", fire.building.floor_name(goal)])
	radio.send(Radio.Priority.TACTICS, COMMANDER, _crew_name(c), "%s으로 %s까지 진입하라." % [label, fire.building.floor_name(goal)], tick,
		func(_t: int) -> void:
			if int(floor_goals.get(crew_id, -1)) == goal:
				_route_by_stair(c, core, goal))


func _route_by_stair(c: Crew, core: int, goal: int) -> void:
	var lv := c.leader.level
	if core < 0 or core >= stairs.cores(lv).size():
		return
	var land: Vector2i = stairs.landing(lv, core, goal)
	if land.x < 0:
		return
	var cells: Array = stairs.cores(lv)[core]
	var via_cell: Vector2i = cells[0]
	for cell: Vector2i in cells:
		if c.leader.pos.distance_to(Vector2(cell) + Vector2(0.5, 0.5)) < c.leader.pos.distance_to(Vector2(via_cell) + Vector2(0.5, 0.5)):
			via_cell = cell
	_floor_routed[c.id] = -1
	units.order_move([c.id] as Array[int], Vector3i(land.x, land.y, goal), pathfinder, Vector3i(via_cell.x, via_cell.y, lv))


## 층을 받은 조 (1초마다): 그 층에 닿으면 끝. 건물 안에서 멈춰 서 있으면 계단을 정한다 —
## 아는 계단(본 적 있거나 도면이 있음)이 하나면 그리로, 둘 이상이면 지휘관에게 묻는다 (기획안 9-1 정보 원칙, SSG 4)
func _step_floor_goals(tick: int) -> void:
	if floor_goals.is_empty() or stairs == null or tick % roundi(1.0 / SimClock.TICK_DT) != 0:
		return
	for id: int in floor_goals.keys():
		var c := units.get_crew(id)
		var goal: int = floor_goals[id]
		if c == null or c.leader.incapacitated:
			clear_floor_goal(id)
			continue
		# 공기를 바꾸러 가는(바꾸는) 조는 다 바꾼 뒤에 그 층으로 간다 — 전에는 자원대기소에 닿자마자 다시 올려 보내
		# 계단을 오르내리다 공기가 떨어져 쓰러졌다 (2026-12-15, 25층 봇)
		if safety.refilling.has(id) or safety.air_swaps.has(id):
			continue
		# 층 임무가 있으면 건물 안에 들어선 뒤에 닿은 것으로 본다 (1층 임무는 진입 허가 뒤 문 안에서 시작)
		var mission := str(floor_missions.get(id, ""))
		var indoor := _indoor(c.leader.level, c.leader.pos)
		var reached := c.leader.level == goal and not c.leader.is_moving() and (mission == "" or indoor)
		# 진입 절차(허가·문 열기)를 마쳤는데 문 앞에서 멈췄다 (열기에 막힘 등): 그 자리에서 임무를 시작한다 —
		# 화재진압은 수관을 펴 문 앞에서 방수하며 들어가고, 못 가면 임무가 '지시 바람'으로 알린다.
		# 전에는 안에 들어서기만 기다려 아무 보고 없이 멈춰 있었다 (2026-11-17 튜토리얼 점검에서 찾음)
		var stuck := mission != "" and not indoor and not c.leader.is_moving() and not approach.has(id) \
			and not _entry_waiting.has(id) and (doors == null or doors.task_of_crew(id) == null)
		if reached or stuck:
			clear_floor_goal(id)
			if reached:
				events.add(tick, "floor_reached", {"crew": _crew_name(c), "crew_id": id, "level": goal})
			if mission == "attack" and floor_overhaul.is_valid() and floor_overhaul.call(id, goal, tick):
				continue
			# 재발화 감시: 그 층의 탄 방을 차례로 돈다. 탄 방이 없으면 그 자리에서 할 일 없음 (완료 보고 카드가 다음 지시를 묻는다)
			if mission == "watch":
				if floor_watch.is_valid():
					floor_watch.call(id, goal, tick)
				continue
			if mission != "" and tactical:
				var mid := Vector2i(fire.building.footprint(goal).get_center())
				tactical.order(mission + "_floor", id, Vector3i(mid.x, mid.y, goal), tick, Vector3i(-1, -1, -1), {"new_hose": floor_new_hose.has(id)})
				floor_new_hose.erase(id)
			continue
		if c.leader.is_moving() or stair_asks.has(id) or not _indoor(c.leader.level, c.leader.pos):
			continue
		# 계단을 정했으면: 무전 답이 가는 중(정한 틱)이면 기다린다. 가다가 멈췄으면(막힘 등) 다시 정한다
		if _floor_routed.has(id):
			var since: int = _floor_routed[id]
			if since >= 0 and tick - since < _stair_wait_ticks:
				continue
			_floor_routed.erase(id)
		var lv := c.leader.level
		if lv == goal:
			continue
		var options: Array[int] = stairs.toward(lv, goal)
		if options.is_empty():
			clear_floor_goal(id)
			events.add(tick, "floor_unreachable", {"crew": _crew_name(c), "level": fire.building.floor_name(goal)})
			continue
		var known: Array[int] = []
		for i in options:
			if interior.plan_known or _core_seen(lv, i):
				known.append(i)
		if known.size() >= 2:
			stair_asks[id] = {"level": lv, "goal": goal, "cores": known}
			var names := PackedStringArray()
			for i in known:
				var sd: String = stairs.side(lv, i, exposure)
				names.append(stairs.label(lv, i) + (" (%s)" % sd if sd != "" else ""))
			# 질문 카드(STAIR-01)용: 앞의 두 계단과 급기측 계단 (SOP 107 3.1④ — 진입은 급기측. 바람이 없으면 둘 다 허용)
			var a: int = known[0]
			var b: int = known[1]
			var best := ""
			if stairs.side(lv, a, exposure) == "급기측":
				best = "a"
			elif stairs.side(lv, b, exposure) == "급기측":
				best = "b"
			events.add(tick, "stair_ask", {"crew": _crew_name(c), "crew_id": id, "level": goal, "options": " · ".join(names),
				"floor": fire.building.floor_name(goal), "stair_a": names[0], "stair_b": names[1], "core_a": a, "core_b": b, "best": best})
			radio.send(Radio.Priority.TACTICS, _crew_name(c), COMMANDER, "계단 %d곳 확인. %s. %s으로 어느 계단을 쓸까요?" % [known.size(), ", ".join(names), fire.building.floor_name(goal)], tick)
			continue
		# 아는 계단이 하나면 그 계단, 아직 못 봤으면 가장 가까운 계단 (대원 스스로)
		var pick: int = known[0] if known.size() == 1 else options[0]
		if known.is_empty():
			var best := INF
			for i in options:
				var d := c.leader.pos.distance_to(stairs.center(lv, i))
				if d < best:
					best = d
					pick = i
		_route_by_stair(c, pick, goal)


## 다른 명령을 받으면 층 목표를 지운다 (MoveCommand·TacticalCommand). 층에 닿은 뒤 시작할 임무도 지운다
func clear_floor_goal(id: int) -> void:
	approach.erase(id)
	open_only.erase(id)
	_stacked_at_entry.erase(id)
	floor_goals.erase(id)
	floor_missions.erase(id)
	_hose_first.erase(id)
	stair_asks.erase(id)
	if tactical:
		tactical.holding.erase(id)
	_floor_routed.erase(id)


func _core_seen(level: int, index: int) -> bool:
	for cell: Vector2i in stairs.cores(level)[index]:
		if perception.is_seen(level, cell.x, cell.y):
			return true
	return false
