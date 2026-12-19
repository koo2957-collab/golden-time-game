class_name EmsSystem
extends RefCounted
## 구급대 현장처치·이송·인계 (SOP 400 구급 공통, 402 중증도 분류).
##   구조된 사람(밖으로 나온 요구조자)은 환자가 된다. 구조 때 상태로 중증도를 나눈다:
##     긴급(의식 잃음) / 응급(의식은 있지만 노출이 크거나 거동 불편) / 비응급
##   처치: 구급대 조가 환자 옆에서 정해진 시간 처치한다 (400-3.2). 긴급 환자는 처치가 늦으면 사망한다
##   이송: 구급차에서 주 들것을 내려 환자에게 밀고 가 옮겨 눕히고, 구급차로 밀고 와 실으면 출발한다 (401-3.1·3.2).
##     빈 구급차가 있으면 분류표 순서(402-2.3.2 긴급 → 응급 → 비응급)대로 지시 없이 이송한다. 정해진 시간 뒤 병원 인계
##   구급차는 길을 따라 지도 밖으로 나가고, 복귀할 때 다시 들어와 대원이 내린다 (2026-12-10)

enum Triage { URGENT, EMERGENT, MINOR, DELAYED }
## FETCHING = 구급차에서 주 들것을 가져와 환자를 옮겨 눕히는 중 (2026-12-10, 끝에 붙여 예전 번호를 지킨다)
enum Stage { WAITING, TREATING, TREATED, CARRYING, AWAY, HANDED, FETCHING }

const TRIAGE_NAMES := {Triage.URGENT: "긴급", Triage.EMERGENT: "응급", Triage.MINOR: "비응급", Triage.DELAYED: "지연"}
const TRIAGE_COLORS := {Triage.URGENT: Color("ef4444"), Triage.EMERGENT: Color("facc15"), Triage.MINOR: Color("22c55e"), Triage.DELAYED: Color("1f2937")}
## 자동 처치 순서 (분류표, -1 = 미분류는 응급 다음). 지연은 처치하지 않는다 (START)
const TAG_ORDER := {Triage.URGENT: 0, Triage.EMERGENT: 1, -1: 2, Triage.MINOR: 3}
const STAGE_NAMES := {
	Stage.WAITING: "처치 대기", Stage.TREATING: "처치 중", Stage.TREATED: "처치 완료",
	Stage.CARRYING: "구급차로 옮기는 중", Stage.AWAY: "이송 중", Stage.HANDED: "병원 인계",
	Stage.FETCHING: "들것 가져오는 중",
}
## 들것 단계 (Patient.cot_phase): 구급차로 감 → 들것 내림 → 빈 들것 밀고 감 → 옮겨 눕힘 / 구급차에 실음(CARRYING 끝)
const COT_TO_AMB := "to_amb"
const COT_UNLOAD := "unload"
const COT_PUSH := "push"
const COT_TRANSFER := "transfer"
const COT_LOAD := "load"


class Patient:
	extends RefCounted
	var victim_id := 0
	## 실제 중증도 (START 기준, 화면에 보이지 않음): 처치 시간·악화에 쓴다
	var triage := Triage.MINOR
	## 분류한 중증도 (분류 카드 답 / 걸을 수 있으면 자동 비응급, -1 = 미분류): 자동 처치 순서·표시에 쓴다
	var tag := -1
	var tag_tick := -1
	## 분류 카드를 물었는가
	var asked := false
	## 처치 없이 지난 시간 (관찰 대원이 있으면 느리게 흐른다)
	var untreated_s := 0.0
	var stage := Stage.WAITING
	var crew_id := -1
	var treat_left := 0.0
	var treat_start_tick := -1
	var treated_tick := -1
	var depart_tick := -1
	var handover_tick := -1
	var vehicle_id := -1
	## 이송이 끝나면 처치 완료 후 자동으로 이송할지 (입문 자동화)
	var auto_transport := false
	## 이송한 병원과 인계까지 걸리는 시간 (응급실이 넘치면 길어진다, SOP 402-2.3.3)
	var hospital_name := ""
	var handover_s := 0.0
	## 들것 단계 (COT_*)와 그 단계의 남은 시간 (초)
	var cot_phase := ""
	var phase_left := 0.0
	var phase_total := 0.0


var units: UnitSystem
var rescue: RescueSystem
var pathfinder: Pathfinder
var events: SimEventLog
var patients: Array[Patient] = []
## 처치 완료 뒤 자동 이송 (TacticalSystem 자동화 수준 입문이면 true)
var auto_transport := true
## 처치가 끝난 환자는 빈 구급차가 있으면 분류표 순서대로 지시 없이 이송 (ems_params auto_transport, SOP 402-2.3.2)
var _order_auto := true
## 구급차가 현장을 떠나고(지도 밖으로 달려 나감)·돌아오는(들어와 대원이 내림) 길 — ResourceSystem.drive_off·drive_back.
## 비어 있으면 예전처럼 그 자리에서 사라지고 나타난다 (시험용)
var leave_scene: Callable
var return_scene: Callable
## 구급차 id -> 떠날 때 선 자리·방향 {pos, heading} (돌아올 자리)
var parked: Dictionary = {}
var hospital := "인근 응급의료기관"
## 나눠 보낼 병원들 (첫째 = hospital). 시나리오 ems.hospitals, 없으면 hospital 과 가상의 둘째 병원
var hospitals: Array[String] = []
## 병원을 나눠 보낸다 (HOSPITAL-SPLIT-01 카드, SOP 402-2.3.3). 아니면 모두 첫째 병원으로
var split := false
## 병원별 보낸 환자 수
var sent: Dictionary = {}
var split_patients := 3
var _capacity := 2
var _crowded_s := 300.0
## 분류소·임시의료소 (P10-2 ⓒ): 분류소 근처에서 쉬는 구급대는 분류표 순서대로 알아서 처치한다
var zones: ZoneSystem
## 사망 판정 노출량 (RescueSystem과 같음 — '지연' 판단)
var fed_death := 1.0
## 구급차 id -> 복귀 tick
var returning: Dictionary = {}
## 분류를 기다리는 환자 곁으로 간 구급대 {조 id: 요구조자 id} (2026-12-07 — 분류 카드에 답하면 바로 처치)
var standby: Dictionary = {}

var _treat_s: Dictionary
var _critical_s: float
var _transport_s: float
var _return_s: float
var _carry_factor: float
var _cot_unload_s := 15.0
var _cot_transfer_s := 20.0
var _cot_load_s := 15.0
var _worsen_s := 900.0
var _observe_factor := 0.5
var _observe_cells := 4.0
var _start_rr := 30.0
var _start_crt := 2.0
var _urgent_fed := 0.6
var _delayed_ratio := 0.9
var _post_cells := 12.0
## 도착한 구급대 (2026-12-13 사용자 결정 ⑥ — SOP 400-3.1): 내리면 구급차 뒤에서 장비를 갖추고(kit_unload_s) 임시의료소로,
## 의료소가 없으면 구급차 옆에서 기다린다. {조 id: 장비를 다 꺼내는 틱} 꺼내는 중 / {조 id: true} 다 갖춤
var unloading: Dictionary = {}
var equipped: Dictionary = {}
## 먼저 도착한 순서 (조 id) — 의료소장 지정 단추가 고를 선착 구급대
var arrived_order: Array[int] = []
## 차에 탄 것을 본 구급대 조 — 처음부터 땅에 놓인 조(시나리오·시험 판)는 장비를 갖춘 것으로 본다
var _seen_aboard: Dictionary = {}
## 구조자 관찰 (2026-12-19): {조 id: {victim, goal: Vector3i, arrived: bool}}
var observers: Dictionary = {}
## 관찰이 끝나면 돌아갈 원래 임무 {조 id: TacticalSystem.after_carry 꼴} — 관찰 끝 지시 때 돌려준다
var resume: Dictionary = {}
## 원래 임무 돌려주기 (조 id, info) — SimWorld가 TacticalSystem.after_carry에 넣게 잇는다
var give_back: Callable
var _kit_unload_s := 20.0
## 임시의료소장 사상자 현황 보고: 마지막 보고 글·틱
var _chief_report_ticks := 600
var _last_status := ""
var _last_status_tick := -100000


func _init(p_units: UnitSystem, p_rescue: RescueSystem, p_pathfinder: Pathfinder, params: ParamTable, p_events: SimEventLog) -> void:
	units = p_units
	rescue = p_rescue
	pathfinder = p_pathfinder
	events = p_events
	_treat_s = {
		Triage.URGENT: params.value("treat_urgent_s"),
		Triage.EMERGENT: params.value("treat_emergent_s"),
		Triage.MINOR: params.value("treat_minor_s"),
	}
	_critical_s = params.value("urgent_untreated_death_s")
	_transport_s = params.value("transport_s")
	_return_s = params.value("return_s")
	_carry_factor = params.value("stretcher_speed_factor")
	_worsen_s = params.value("emergent_worsen_s")
	_observe_factor = params.value("observe_factor")
	var cell_m := rescue.fire.building.cell_size_m
	_observe_cells = params.value("observe_range_m") / cell_m
	_start_rr = params.value("start_rr_threshold")
	_start_crt = params.value("start_crt_s")
	_urgent_fed = params.value("start_urgent_fed")
	_delayed_ratio = params.value("start_delayed_fed_ratio")
	_post_cells = params.value("post_range_m") / cell_m
	if params.params.has("auto_transport"):
		_order_auto = params.value("auto_transport") > 0.5
	if params.params.has("cot_unload_s"):
		_cot_unload_s = params.value("cot_unload_s")
		_cot_transfer_s = params.value("cot_transfer_s")
		_cot_load_s = params.value("cot_load_s")
	if params.params.has("kit_unload_s"):
		_kit_unload_s = params.value("kit_unload_s")
	if params.params.has("chief_report_s"):
		_chief_report_ticks = roundi(params.value("chief_report_s") / SimClock.TICK_DT)
	if params.params.has("hospital_capacity"):
		_capacity = int(params.value("hospital_capacity"))
		_crowded_s = params.value("crowded_handover_s")
		split_patients = int(params.value("hospital_split_patients"))
	hospitals.assign([hospital, "△△병원 응급실 (가상)"])


func apply_scenario(data: Dictionary) -> void:
	var ems: Dictionary = data.get("ems", {})
	hospital = str(ems.get("hospital", hospital))
	hospitals.assign(ems.get("hospitals", [hospital, "△△병원 응급실 (가상)"]))
	if not hospitals.has(hospital):
		hospitals.push_front(hospital)


## 이번 환자를 보낼 병원: 나눠 보내면 가장 적게 받은 곳, 아니면 첫째 병원
func _pick_hospital() -> String:
	if not split:
		return hospital
	var best := hospitals[0]
	for h in hospitals:
		if int(sent.get(h, 0)) < int(sent.get(best, 0)):
			best = h
	return best


func is_ems_crew(crew_id: int) -> bool:
	var s := units.squad_of_crew(crew_id)
	return s != null and s.type == "구급대"


func patient_of(victim_id: int) -> Patient:
	for p in patients:
		if p.victim_id == victim_id:
			return p
	return null


## 그 조가 맡은 환자 (없으면 null). 처치가 끝나 이송을 기다리는 환자는 조를 붙잡지 않는다 —
## 전에는 처치 완료 환자도 '맡은 환자'로 쳐서 이송 지시가 없으면 그 조가 다음 환자에게 가지 않고 서 있었다 (2026-12-10)
func patient_of_crew(crew_id: int) -> Patient:
	for p in patients:
		if p.crew_id == crew_id and p.stage in [Stage.TREATING, Stage.FETCHING, Stage.CARRYING]:
			return p
	return null


func waiting_count() -> int:
	var n := 0
	for p in patients:
		if p.stage == Stage.WAITING and rescue.victims[p.victim_id].state == Victim.State.RESCUED:
			n += 1
	return n


## 현장에 보이는 환자인가 (이송 전, 사망 전)
func on_scene(p: Patient) -> bool:
	return p.stage in [Stage.WAITING, Stage.TREATING, Stage.TREATED, Stage.FETCHING, Stage.CARRYING] and rescue.victims[p.victim_id].state == Victim.State.RESCUED


func triage_name(p: Patient) -> String:
	return TRIAGE_NAMES[p.triage]


## 처치 명령: 구급대 조가 환자에게 가서 처치한다
func order_treat(crew_id: int, victim_id: int, tick: int) -> bool:
	var p := patient_of(victim_id)
	var c := units.get_crew(crew_id)
	if p == null or c == null or not is_ems_crew(crew_id) or not on_scene(p) or p.stage != Stage.WAITING:
		return false
	cancel(crew_id)
	# 지휘관이 직접 처치를 시키면 장비 꺼내기를 마친 것으로 본다
	if unloading.has(crew_id):
		unloading.erase(crew_id)
		equipped[crew_id] = true
	p.crew_id = crew_id
	p.stage = Stage.TREATING
	p.treat_left = _treat_s.get(p.triage, _treat_s[Triage.URGENT])
	p.auto_transport = auto_transport
	_go_near(c, rescue.victims[victim_id].pos)
	events.add(tick, "ems_treat_order", {"crew": _crew_name(c), "who": rescue.victims[victim_id].label(), "triage": triage_name(p)})
	return true


## 이송 명령: 처치한 환자를 그 출동대의 구급차로 옮겨 태운다
func order_transport(crew_id: int, victim_id: int, tick: int) -> bool:
	var p := patient_of(victim_id)
	var c := units.get_crew(crew_id)
	if p == null or c == null or not is_ems_crew(crew_id) or p.stage != Stage.TREATED:
		return false
	var amb := _ambulance_of(c.squad_id)
	if amb == null:
		events.add(tick, "ems_no_ambulance", {"crew": _crew_name(c)})
		return false
	if p.crew_id != crew_id:
		cancel(crew_id)
	p.crew_id = crew_id
	_start_fetch(p, c, amb, tick)
	return true


## 다른 명령을 받으면 처치·이송을 그만둔다 (처치 중이면 환자는 다시 처치 대기)
func cancel(crew_id: int) -> void:
	observers.erase(crew_id)
	resume.erase(crew_id)
	for p in patients:
		if p.crew_id != crew_id:
			continue
		match p.stage:
			Stage.TREATING:
				p.stage = Stage.WAITING
				p.crew_id = -1
			Stage.CARRYING:
				# 들것에 누운 채 그 자리에 둔다 (다시 이송하면 들것째 민다)
				p.stage = Stage.TREATED
				p.crew_id = -1
				p.cot_phase = ""
				rescue.victims[p.victim_id].carried_by = -1
				for ff in units.get_crew(crew_id).members():
					ff.carry_factor = 1.0
			Stage.FETCHING:
				p.stage = Stage.TREATED
				p.crew_id = -1
				p.cot_phase = ""
			Stage.TREATED:
				p.crew_id = -1


func step(dt: float, tick: int) -> void:
	_step_arrivals(tick)
	_step_observers(tick)
	_step_chief(tick)
	_admit(tick)
	_auto_transport(tick)
	_auto_treat(tick)
	for p in patients:
		var v := rescue.victims[p.victim_id]
		if v.state != Victim.State.RESCUED:
			continue
		match p.stage:
			Stage.WAITING:
				_deteriorate(p, v, dt, tick)
			Stage.TREATING:
				_deteriorate(p, v, dt, tick)
				if v.state == Victim.State.RESCUED:
					_step_treat(p, v, dt, tick)
			Stage.FETCHING:
				_step_fetch(p, v, dt, tick)
			Stage.CARRYING:
				_step_carry(p, v, dt, tick)
			Stage.AWAY:
				if p.handover_tick < 0 and tick >= p.depart_tick + roundi(p.handover_s / SimClock.TICK_DT):
					p.stage = Stage.HANDED
					p.handover_tick = tick
					events.add(tick, "ems_handover", {"who": v.label(), "hospital": p.hospital_name, "triage": triage_name(p)})
	for vid: int in returning.keys():
		if tick >= returning[vid]:
			_return(units.get_vehicle(vid), tick)
			returning.erase(vid)


## 먼저 도착해 현장에 있는 구급대 조 (없으면 -1) — 의료소장 지정 단추
func senior_crew() -> int:
	for id in arrived_order:
		var c := units.get_crew(id)
		if c and not c.leader.aboard and not c.leader.incapacitated:
			return id
	return -1


## 장비를 꺼내는 중인가 (그동안은 처치·이송·넘겨받기를 하지 않는다)
func is_unloading(crew_id: int) -> bool:
	return unloading.has(crew_id)


# --- 내부 ---

## 도착 (SOP 400-3.1 현장 도착 → 3.1.4 장비구비): 차에서 내린 구급대는 구급차 뒤에서 장비를 꺼내고, 다 갖추면
## 임시의료소(분류소)로 간다. 의료소가 없으면 구급차 옆에서 기다린다 (환자가 나오면 _idle_ems가 넘겨받으러 간다)
func _step_arrivals(tick: int) -> void:
	for c in units.crews:
		if not is_ems_crew(c.id) or equipped.has(c.id):
			continue
		if c.leader.aboard:
			_seen_aboard[c.id] = true
			continue
		if c.leader.incapacitated:
			continue
		if not unloading.has(c.id):
			var first := arrived_order.is_empty()
			arrived_order.append(c.id)
			var kit := _seen_aboard.has(c.id)
			events.add(tick, "ems_on_scene", {"crew": _crew_name(c), "crew_id": c.id, "first": first,
				"mci": rescue.victims.size() >= 2, "unloading": kit})
			if not kit:
				equipped[c.id] = true
				continue
			unloading[c.id] = tick + roundi(_kit_unload_s / SimClock.TICK_DT)
			var amb := _ambulance_of(c.squad_id)
			if amb:
				_go_near(c, cot_spot(amb))
			continue
		if tick < int(unloading[c.id]) or c.leader.is_moving():
			continue
		unloading.erase(c.id)
		equipped[c.id] = true
		var where := "구급차 옆"
		if zones != null and zones.destination().x >= 0:
			where = zones.post_name()
			_go_near(c, Vector2(zones.destination()) + Vector2(1.0, 0.5))
		events.add(tick, "ems_ready", {"crew": _crew_name(c), "crew_id": c.id, "where": where})


## 임시의료소장 (SOP 402-3): 지정되면 의료소 자리로 가서 차리고(분류소 설치와 같은 일), 사상자 현황이 바뀌면 보고한다
func _step_chief(tick: int) -> void:
	if zones == null or zones.medical_chief < 0:
		return
	var c := units.get_crew(zones.medical_chief)
	if c == null or c.leader.aboard or c.leader.incapacitated:
		return
	# 의료소 자리가 정해졌고 아직 차리지 않았으면 간다 (따로 차린 분류소가 있으면 그것을 쓴다)
	if zones.casualty.x >= 0 and zones.triage.x < 0 and zones.triage_setup.is_empty() and equipped.has(c.id) 			and patient_of_crew(c.id) == null and not c.leader.is_moving():
		zones.order_triage(c.id, zones.casualty, pathfinder, tick)
	_report_status(c, tick)


## 사상자 현황 보고 (SOP 402-3.2.1): 환자가 있고 현황이 바뀌었을 때만, chief_report_s 마다 한 번까지
func _report_status(c: Crew, tick: int) -> void:
	if patients.is_empty() or tick - _last_status_tick < _chief_report_ticks:
		return
	var counts := {}
	var sent_n := 0
	for p in patients:
		if p.stage in [Stage.AWAY, Stage.HANDED]:
			sent_n += 1
		var name := "미분류" if p.tag < 0 else str(TRIAGE_NAMES[p.tag])
		counts[name] = int(counts.get(name, 0)) + 1
	var bits: PackedStringArray = []
	for k: String in ["긴급", "응급", "비응급", "지연", "미분류"]:
		if counts.has(k):
			bits.append("%s %d" % [k, int(counts[k])])
	var text := "환자 %d명 (%s) · 이송 %d명" % [patients.size(), " · ".join(bits), sent_n]
	if text == _last_status:
		return
	_last_status = text
	_last_status_tick = tick
	events.add(tick, "medical_status", {"crew": _crew_name(c), "crew_id": c.id, "text": text})


## 새로 구조된 사람을 환자로 등록하고 중증도를 나눈다 (402 중증도 분류)
func _admit(tick: int) -> void:
	for v in rescue.victims:
		if v.state != Victim.State.RESCUED or patient_of(v.id) != null:
			continue
		var p := Patient.new()
		p.victim_id = v.id
		p.triage = start_category(v)
		patients.append(p)
		events.add(tick, "ems_triage", {"who": v.label(), "triage": triage_name(p)})
		# START 1단계: 걸을 수 있으면 비응급(녹색). 아니면 분류 카드로 묻는다 (구조자 운반을 쓰는 판만, P10-2 ⓒ)
		if not rescue.dropoff_enabled:
			continue
		if walking(v):
			p.tag = Triage.MINOR
			p.tag_tick = tick
			events.add(tick, "triage_auto", {"who": v.label()})
		else:
			p.asked = true
			events.add(tick, "triage_needed", {"who": v.label(), "victim_id": v.id, "crew_id": _asker(v), "crew": _asker_name(v),
				"clues": start_clues(v, p.triage), "verdict": ["urgent", "emergent", "minor", "delayed"][p.triage]})


## 처치를 받기 전 악화 (처치를 시작하면 멈춘다): 응급은 emergent_worsen_s 뒤 긴급으로, 긴급은 처치가 늦으면 사망.
## 곁에 대원이 서 있으면(구조자 관찰) 시간이 observe_factor만큼 느리게 흐른다 (P10-2 ⓒ, 게임 설정값)
func _deteriorate(p: Patient, v: Victim, dt: float, tick: int) -> void:
	if p.treat_start_tick >= 0 or p.triage in [Triage.MINOR, Triage.DELAYED]:
		return
	p.untreated_s += dt * (_observe_factor if observed(v) else 1.0)
	if p.triage == Triage.EMERGENT:
		if p.untreated_s >= _worsen_s:
			p.triage = Triage.URGENT
			p.untreated_s = 0.0
			v.state_at_rescue = Victim.State.UNCONSCIOUS
			events.add(tick, "victim_state", {"who": v.label(), "state": "상태 악화 (긴급)", "reason": "처치 지연"})
		return
	if p.untreated_s >= _critical_s:
		v.state = Victim.State.DEAD
		events.add(tick, "victim_state", {"who": v.label(), "state": Victim.STATE_NAMES[Victim.State.DEAD], "reason": "구조 후 응급처치 지연"})


func _step_treat(p: Patient, v: Victim, dt: float, tick: int) -> void:
	var c := units.get_crew(p.crew_id)
	if c.leader.incapacitated:
		cancel(p.crew_id)
		return
	if c.leader.is_moving():
		return
	if c.leader.pos.distance_to(v.pos) > 2.0:
		_go_near(c, v.pos)
		return
	if p.treat_start_tick < 0:
		p.treat_start_tick = tick
		events.add(tick, "ems_treat_start", {"crew": _crew_name(c), "who": v.label(), "triage": triage_name(p)})
	p.treat_left -= dt
	if p.treat_left > 0.0:
		return
	p.stage = Stage.TREATED
	p.treated_tick = tick
	events.add(tick, "ems_treated", {"crew": _crew_name(c), "who": v.label(), "triage": triage_name(p), "auto": p.auto_transport or _order_auto})
	# 이송은 _auto_transport 가 분류표 순서로 고른다 (입문 자동화도 같은 길). 이 조는 다음 일을 받을 수 있다
	p.crew_id = -1


# --- START 분류 (P10-2 ⓒ, 교재: 구급 START) ---

## 걸을 수 있는가 (START 1단계): 의식이 있고 노출이 적고 다치지 않았고 거동이 불편하지 않음
func walking(v: Victim) -> bool:
	return v.state_at_rescue == Victim.State.CONSCIOUS and v.fed() < 0.3 and not v.fell and not v.mobility.contains("불편") and v.age < 75


## 실제 중증도: 숨을 쉬지 않음 → 지연, 의식 없음·호흡 빠름(노출 큼) → 긴급, 걷지 못함 → 응급, 걸음 → 비응급
func start_category(v: Victim) -> int:
	if v.state_at_rescue == Victim.State.UNCONSCIOUS and v.fed() >= fed_death * _delayed_ratio:
		return Triage.DELAYED
	if v.state_at_rescue == Victim.State.UNCONSCIOUS or v.fed() >= _urgent_fed:
		return Triage.URGENT
	if walking(v):
		return Triage.MINOR
	return Triage.EMERGENT


## 분류 카드에 보이는 단서 (실제 중증도에서 만든다. 기준 호흡 30회·재충혈 2초는 교재)
func start_clues(v: Victim, category: int) -> String:
	var rr_hi := roundi(_start_rr) + 4
	match category:
		Triage.DELAYED:
			return "호흡 없음 — 기도를 열어도 숨을 쉬지 않음. 요골맥박 없음"
		Triage.URGENT:
			if v.state_at_rescue == Victim.State.UNCONSCIOUS:
				return "의식 없음, 호흡 %d회/분, 요골맥박 약함, 지시를 따르지 못함" % rr_hi
			return "호흡 %d회/분, 모세혈관 재충혈 %.0f초, 묻는 말에 겨우 대답" % [rr_hi - 2, _start_crt + 1.0]
		Triage.EMERGENT:
			return "걷지 못함, 호흡 %d회/분, 요골맥박 있음, 모세혈관 재충혈 %.1f초, 지시를 따름" % [roundi(_start_rr) - 8, _start_crt - 0.5]
	return "걸을 수 있음"


## 분류 카드 답 (CardSystem effect tag_urgent·tag_emergent·tag_minor·tag_delayed)
func set_tag(victim_id: int, tag: int, tick: int) -> void:
	var p := patient_of(victim_id)
	if p == null:
		return
	p.tag = tag
	p.tag_tick = tick
	events.add(tick, "triage_tagged", {"who": rescue.victims[victim_id].label(), "tag": TRIAGE_NAMES[tag]})


func tag_name(p: Patient) -> String:
	return TRIAGE_NAMES[p.tag] if p.tag >= 0 else "미분류"


## 화면에 보이는 분류 (실제 중증도는 숨긴다): 분류 카드를 쓰는 판은 고른 분류표, 아니면 예전처럼 자동 분류
func shown_name(p: Patient) -> String:
	return tag_name(p) if rescue.dropoff_enabled else triage_name(p)


func shown_color(p: Patient) -> Color:
	if not rescue.dropoff_enabled:
		return TRIAGE_COLORS[p.triage]
	return TRIAGE_COLORS[p.tag] if p.tag >= 0 else Color("94a3b8")


## 요구조자 구조·구급 흐름 (2026-12-07 사용자: 어떻게 구성되는지 알 수 없다) — 화면 표시용
##   {"step": 지금 단계, "next": 다음에 할 일 한 줄, "index": 단계 번호 0~5 (-1 = 흐름 밖)}
##   단계: 업혀 이동 → 내려놓음 → 분류 대기 → 처치 중 → 이송 대기 → 이송 (게임 설정값 — SOP 2025에 세부 절차 없음)
const FLOW_STEPS: Array[String] = ["업혀 이동", "내려놓음", "분류 대기", "처치 중", "이송 대기", "이송"]


func flow(v: Victim) -> Dictionary:
	if not v.discovered:
		return {"step": "", "next": "", "index": -1}
	if v.state != Victim.State.RESCUED:
		if not v.alive():
			return {"step": "사망", "next": "", "index": -1}
		var t: RescueSystem.CarryTask = null
		for ct in rescue.carries:
			if ct.kind == "victim" and ct.target_id == v.id:
				t = ct
		if t == null or not t.carrying:
			return {"step": "구조 대기", "next": "구조대를 고르고 요구조자를 클릭 (구조)", "index": -1}
		if t.lower_until >= 0:
			return {"step": "내려놓는 중", "next": "%s에 눕히는 중" % t.lower_where, "index": 1}
		var c := units.get_crew(t.crew_id)
		var outside := c.leader.level == 1 and rescue.fire.building.cell(1, floori(c.leader.pos.x), floori(c.leader.pos.y)) in BuildingData.OUTDOOR
		if not outside:
			return {"step": FLOW_STEPS[0], "next": "밖으로 나오는 중 (%s)" % _crew_name(c), "index": 0}
		if t.put_cell.x >= 0:
			return {"step": FLOW_STEPS[0], "next": "지정한 곳으로 옮기는 중", "index": 0}
		var dest := rescue.dropoff_target()
		if not dest.is_empty():
			return {"step": FLOW_STEPS[0], "next": "%s(으)로 옮기는 중" % dest.kind, "index": 0}
		if t.ems_crew >= 0:
			return {"step": FLOW_STEPS[0], "next": "구급대가 넘겨받으러 오는 중", "index": 0}
		return {"step": FLOW_STEPS[0], "next": "내려놓을 곳 지정 필요 — 업은 조를 고르고 여기 내려놓기, 또는 임시의료소 지정", "index": 0}
	var p := patient_of(v.id)
	if p == null:
		return {"step": FLOW_STEPS[1], "next": "", "index": 1}
	var ems_here := units.crews.any(func(c: Crew) -> bool: return is_ems_crew(c.id) and not c.leader.aboard and not c.leader.incapacitated)
	match p.stage:
		Stage.WAITING:
			if rescue.dropoff_enabled and p.asked and p.tag < 0:
				return {"step": FLOW_STEPS[2], "next": "분류 카드(무전)에 답하세요 — 답하면 구급대가 처치", "index": 2}
			if p.tag == Triage.DELAYED:
				return {"step": "지연(흑색)", "next": "처치하지 않음", "index": 2}
			if not ems_here:
				return {"step": STAGE_NAMES[Stage.WAITING], "next": "구급대 도착 대기 — 오면 알아서 처치 (곁에 대원을 세우면 악화가 느림)", "index": 2}
			return {"step": STAGE_NAMES[Stage.WAITING], "next": "구급대가 곧 처치 (급한 분류부터)", "index": 2}
		Stage.TREATING:
			return {"step": FLOW_STEPS[3], "next": "처치가 끝나면 이송 대기", "index": 3}
		Stage.TREATED:
			if _order_auto or p.auto_transport:
				return {"step": FLOW_STEPS[4], "next": "빈 구급차가 있으면 분류 순서(긴급 → 응급 → 비응급)대로 이송 — 서두르려면 구급대 고르고 환자 클릭", "index": 4}
			return {"step": FLOW_STEPS[4], "next": "구급대 고르고 이송 — 처치한 환자를 클릭", "index": 4}
		Stage.FETCHING:
			return {"step": FLOW_STEPS[5], "next": "구급차에서 들것을 가져와 옮겨 눕히는 중", "index": 5}
		Stage.CARRYING:
			return {"step": FLOW_STEPS[5], "next": "구급차로 옮기는 중", "index": 5}
		Stage.AWAY:
			return {"step": FLOW_STEPS[5], "next": "%s(으)로 이송 중" % (p.hospital_name if p.hospital_name != "" else hospital), "index": 5}
	return {"step": STAGE_NAMES[Stage.HANDED], "next": "", "index": 5}


## 구조자 관찰 (2026-12-19 사용자 결정): 지휘관이 맡긴 조가 곁에 가서 무릎을 꿇고 지켜보는가, 또는 구급대가 곁에 멈춰 있는가.
## 지나가다 곁에 선 조는 관찰이 아니다
func observed(v: Victim) -> bool:
	for id: int in observers:
		var o: Dictionary = observers[id]
		if int(o.victim) == v.id and bool(o.arrived):
			return true
	for c in units.crews:
		if not is_ems_crew(c.id) or c.leader.incapacitated or c.leader.aboard or c.leader.level != v.level or c.leader.is_moving():
			continue
		if c.leader.pos.distance_to(v.pos) <= _observe_cells:
			return true
	return false


## 구조자 관찰을 맡긴다: 구조된(내려놓은) 사람 곁 칸으로 가서 무릎을 꿇고 지켜본다. 구급대가 처치를 시작하거나 그 사람이
## 옮겨지거나 숨지거나, 조가 다른 지시를 받으면 끝난다 (게임 설정값 — SOP 2025에 관찰 절차 없음, 효과는 observe_factor)
func order_observe(crew_id: int, victim_id: int, tick: int) -> bool:
	var c := units.get_crew(crew_id)
	if c == null or c.leader.incapacitated or c.leader.aboard or victim_id < 0 or victim_id >= rescue.victims.size():
		return false
	var v := rescue.victims[victim_id]
	if v.state != Victim.State.RESCUED or v.carried_by >= 0:
		return false
	var vp := Vector2i(v.pos.floor())
	var goal := pathfinder.nearest_walkable(v.level, vp + Vector2i(1, 0))
	if goal == Pathfinder.NO_CELL:
		return false
	observers[crew_id] = {"victim": victim_id, "goal": Vector3i(goal.x, goal.y, v.level), "arrived": false}
	if c.leader.level != v.level or c.leader.pos.distance_to(v.pos) > _observe_cells:
		units.order_move([crew_id] as Array[int], Vector3i(goal.x, goal.y, v.level), pathfinder)
	else:
		for ff in c.members():
			ff.path.clear()
	events.add(tick, "observe_order", {"crew": _crew_name(c), "who": v.label()})
	return true


## 관찰을 그만둔다. 되돌려 줄 원래 임무(resume)가 있으면 돌려준다 (없으면 빈 것)
func stop_observe(crew_id: int) -> Dictionary:
	var info: Dictionary = resume.get(crew_id, {})
	observers.erase(crew_id)
	resume.erase(crew_id)
	return info


## 그 조가 관찰하는 사람 id (-1 = 관찰 안 함). arrived_only = 곁에 닿아 앉은 뒤만
func observing(crew_id: int, arrived_only := false) -> int:
	var o: Dictionary = observers.get(crew_id, {})
	if o.is_empty() or (arrived_only and not bool(o.arrived)):
		return -1
	return int(o.victim)


func _step_observers(tick: int) -> void:
	# 내려놓고 관찰 (RescueSystem이 내려놓기를 마치며 남긴 것)
	for id: int in rescue.observe_next.keys():
		var vid := int(rescue.observe_next[id])
		rescue.observe_next.erase(id)
		order_observe(id, vid, tick)
	for id: int in observers.keys():
		var o: Dictionary = observers[id]
		var c := units.get_crew(id)
		var v := rescue.victims[int(o.victim)]
		var p := patient_of(v.id)
		# 할 일이 끝남 (구급대가 넘겨받음·옮겨짐·숨짐): 원래 임무가 있으면 돌려준다
		var handed := v.state != Victim.State.RESCUED or v.carried_by >= 0 or (p != null and p.stage != Stage.WAITING)
		var dropped := c == null or c.leader.incapacitated or c.leader.aboard or rescue.task_of_crew(id) != null
		if not handed and not dropped:
			if bool(o.arrived):
				dropped = c.leader.is_moving()
			elif c.leader.is_moving():
				dropped = c.leader.path.is_empty() or c.leader.path[-1] != o.goal
			elif c.leader.level == v.level and c.leader.pos.distance_to(v.pos) <= _observe_cells:
				o.arrived = true
			else:
				dropped = true
		if handed or dropped:
			var info := stop_observe(id)
			if handed and not dropped and not info.is_empty() and give_back.is_valid():
				give_back.call(id, info)


## 분류 카드를 묻는 조: 현장 구급대 > 구조한 조
func _asker(v: Victim) -> int:
	for c in units.crews:
		if is_ems_crew(c.id) and not c.leader.aboard and not c.leader.incapacitated:
			return c.id
	return v.rescued_by


func _asker_name(v: Victim) -> String:
	var c := units.get_crew(_asker(v))
	return _crew_name(c) if c else "현장 대원"


## 분류소·집결지 근처에서 쉬는 구급대는 분류표 순서(긴급 → 응급 → 미분류 → 비응급, 지연 제외)로 알아서 처치한다
## 현장에 내려 할 일 없이 서 있는 구급대는 처치를 기다리는 환자에게 스스로 가서 처치한다 (2026-11-26 사용자: 구급대원이 하는
## 행동이 없다 — 전에는 임시의료소 곁에 이미 서 있는 구급대만 처치했다. SOP 400 현장 평가·처치, EMERGENCY 시리즈의 자동 처치).
## 분류가 급한 환자부터(긴급 → 응급 → 미분류 → 비응급), 같으면 가까운 환자. 지연(사망)은 처치하지 않는다
func _auto_treat(tick: int) -> void:
	# 구조자 운반 규칙을 쓰지 않는 판(규칙을 끈 시험 판)은 예전처럼 집결지 곁의 구급대만
	var anywhere := rescue.dropoff_enabled
	var post := Vector2(zones.destination()) + Vector2(0.5, 0.5) if zones != null and zones.destination().x >= 0 else Vector2(-1, -1)
	if not anywhere and post.x < 0:
		return
	# 분류를 기다리는 환자가 있으면 비응급(걷는 환자)은 뒤로 — 더 급한 사람이 있을 수 있다 (START)
	var tag_pending := patients.any(func(q: Patient) -> bool: return q.stage == Stage.WAITING and q.asked and q.tag < 0)
	for c in units.crews:
		if not is_ems_crew(c.id) or c.leader.aboard or c.leader.incapacitated or unloading.has(c.id):
			continue
		# 걷는 중이면 건너뛴다 — 분류를 기다리는 환자 곁으로 가던 조는 분류가 나오면 바로 처치로 바꾼다
		if c.leader.is_moving() and not standby.has(c.id):
			continue
		if patient_of_crew(c.id) != null:
			continue
		if not anywhere and c.leader.pos.distance_to(post) > _post_cells:
			continue
		var best: Patient = null
		var best_d := INF
		for p in patients:
			if p.stage != Stage.WAITING or not on_scene(p) or p.tag == Triage.DELAYED:
				continue
			# 분류 카드를 기다리는 환자는 지휘관이 분류한 뒤에 (분류표 순서로 처치한다는 훈련 — START)
			if p.asked and p.tag < 0:
				continue
			if tag_pending and p.tag == Triage.MINOR:
				continue
			if not anywhere and rescue.victims[p.victim_id].pos.distance_to(post) > _post_cells:
				continue
			var d := c.leader.pos.distance_to(rescue.victims[p.victim_id].pos)
			if best == null or int(TAG_ORDER[p.tag]) < int(TAG_ORDER[best.tag]) or (p.tag == best.tag and d < best_d):
				best = p
				best_d = d
		if best:
			standby.erase(c.id)
			order_treat(c.id, best.victim_id, tick)
		elif anywhere:
			_idle_ems(c, tick)


## 할 일이 없는 구급대 (2026-12-07 사용자: 구급대원이 오면 알아서 요구조자에게 와서 처치·이송해야 한다 — 게임 설정값):
##   1) 갈 곳이 없어 업은 채 서 있는 구조 조가 있으면 그 조에게 가서 넘겨받는다 (RescueSystem._step_outdoor가 내려놓는다)
##   2) 분류를 기다리는 환자가 있으면 곁에 가서 선다 (관찰 — 악화가 느려지고, 분류 카드에 답하면 바로 처치)
func _idle_ems(c: Crew, tick: int) -> void:
	var stranded := rescue.stranded_carries()
	for t in stranded:
		if t.ems_crew == c.id:
			return
	for t in stranded:
		if t.ems_crew >= 0:
			continue
		var carrier := units.get_crew(t.crew_id)
		t.ems_crew = c.id
		standby.erase(c.id)
		_go_near(c, carrier.leader.pos + Vector2(1.0, 0.0))
		events.add(tick, "ems_takeover", {"crew": _crew_name(c), "from": _crew_name(carrier), "who": rescue.victims[t.target_id].label()})
		return
	var mine := int(standby.get(c.id, -1))
	var target: Patient = patient_of(mine) if mine >= 0 else null
	if target == null or target.stage != Stage.WAITING or not on_scene(target) or not (target.asked and target.tag < 0):
		standby.erase(c.id)
		target = null
		var best_d := INF
		for p in patients:
			if p.stage != Stage.WAITING or not on_scene(p) or not (p.asked and p.tag < 0) or standby.values().has(p.victim_id):
				continue
			var d := c.leader.pos.distance_to(rescue.victims[p.victim_id].pos)
			if d < best_d:
				target = p
				best_d = d
		if target == null:
			# 할 일이 없으면 임시의료소(분류소) 곁에서 기다린다 — 의료소가 나중에 정해져도 그리로 (2026-12-13 ⑥)
			if zones != null and zones.destination().x >= 0 and not c.leader.is_moving():
				var post := Vector2(zones.destination()) + Vector2(0.5, 0.5)
				if c.leader.pos.distance_to(post) > _post_cells:
					_go_near(c, post + Vector2(0.5, 0.0))
			return
		standby[c.id] = target.victim_id
	var vpos := rescue.victims[target.victim_id].pos
	if c.leader.pos.distance_to(vpos) > 2.0 and not c.leader.is_moving():
		_go_near(c, vpos + Vector2(1.0, 0.0))


## 처치가 끝난 환자를 이송한다 (2026-12-10 사용자 결정, SOP 402-2.3.2): 쉬는 구급대 조마다 자기 출동대의 빈 구급차가 있으면
## 처치를 마친 환자 가운데 분류표 순서(긴급 → 응급 → 미분류 → 비응급)가 가장 앞선 환자를, 같으면 가까운 환자를 이송한다.
## 처치를 기다리는 환자가 더 급하면(분류 순서가 앞서면) 처치를 먼저 한다 (402-3.2.3 처치 후 이송반 인계 — 한 조가 둘 다 맡는다).
## auto_transport(입문)는 예전처럼 처치한 환자를 모두 자동 이송. ems_params auto_transport 0 이면 입문 환자만
func _auto_transport(tick: int) -> void:
	for c in units.crews:
		if not is_ems_crew(c.id) or c.leader.aboard or c.leader.incapacitated or patient_of_crew(c.id) != null or unloading.has(c.id):
			continue
		if c.leader.is_moving() and not standby.has(c.id):
			continue
		var amb := _ambulance_of(c.squad_id)
		if amb == null:
			continue
		var best: Patient = null
		var best_d := INF
		for p in patients:
			if p.stage != Stage.TREATED or p.crew_id >= 0 or not on_scene(p) or not (_order_auto or p.auto_transport):
				continue
			var d := c.leader.pos.distance_to(rescue.victims[p.victim_id].pos)
			if best == null or _order(p) < _order(best) or (_order(p) == _order(best) and d < best_d):
				best = p
				best_d = d
		if best == null or _waiting_order() < _order(best):
			continue
		standby.erase(c.id)
		_start_fetch(best, c, amb, tick)


## 이송·처치 순서 (작을수록 먼저): 분류 카드를 쓰는 판은 고른 분류표, 아니면 실제 중증도. 지연은 맨 뒤
func _order(p: Patient) -> int:
	var key := p.tag if rescue.dropoff_enabled else p.triage
	return int(TAG_ORDER.get(key, 9))


## 처치를 기다리는 환자 가운데 가장 급한 순서 (없으면 큰 수). 분류를 기다리는 환자는 미분류 순서로 본다
func _waiting_order() -> int:
	var best := 99
	for p in patients:
		if p.stage == Stage.WAITING and on_scene(p) and p.tag != Triage.DELAYED:
			best = mini(best, _order(p))
	return best


## 이송 시작: 구급차 뒤로 가서 주 들것을 내린다 (SOP 401-3.2.1 주 들것). 그다음 빈 들것을 밀고 환자에게 가서 옮겨 눕힌다
func _start_fetch(p: Patient, c: Crew, amb: Vehicle, tick: int) -> void:
	p.stage = Stage.FETCHING
	p.crew_id = c.id
	p.vehicle_id = amb.id
	_set_phase(p, COT_TO_AMB, 0.0)
	_go_near(c, cot_spot(amb))
	events.add(tick, "ems_cot_fetch", {"crew": _crew_name(c), "who": rescue.victims[p.victim_id].label(), "triage": shown_name(p)})


func _set_phase(p: Patient, phase: String, seconds: float) -> void:
	p.cot_phase = phase
	p.phase_left = seconds
	p.phase_total = seconds


## 들것을 내리고 싣는 자리: 구급차 뒷문 바로 뒤 (칸 좌표)
func cot_spot(amb: Vehicle) -> Vector2:
	return amb.rear_point(COT_BEHIND_M / rescue.fire.building.cell_size_m)


## 구급차 뒷문 뒤 들것 자리까지 (m) — 화면 설정
const COT_BEHIND_M := 1.0
## 목표 자리에 이만큼(칸) 안이면 닿은 것으로 본다 (길찾기가 가장 가까운 걸을 수 있는 칸으로 보내므로 넉넉히)
const REACH_CELLS := 3.0


## 목표에 닿았는가: 멈춰 섰고 가까이 있다. 멈췄는데 멀면 다시 걸어간다 (false)
func _reached(c: Crew, at: Vector2) -> bool:
	if c.leader.is_moving():
		return false
	if c.leader.pos.distance_to(at) <= REACH_CELLS:
		return true
	_go_near(c, at)
	return false


func _step_fetch(p: Patient, v: Victim, dt: float, tick: int) -> void:
	var c := units.get_crew(p.crew_id)
	var amb := units.get_vehicle(p.vehicle_id)
	if c == null or amb == null or c.leader.incapacitated or c.leader.aboard or amb.away or amb.moving:
		cancel(p.crew_id)
		return
	match p.cot_phase:
		COT_TO_AMB:
			if _reached(c, cot_spot(amb)):
				_set_phase(p, COT_UNLOAD, _cot_unload_s)
		COT_UNLOAD:
			p.phase_left -= dt
			if p.phase_left <= 0.0:
				_set_phase(p, COT_PUSH, 0.0)
				_go_near(c, v.pos)
		COT_PUSH:
			if _reached(c, v.pos):
				_set_phase(p, COT_TRANSFER, _cot_transfer_s)
				events.add(tick, "ems_cot_transfer", {"crew": _crew_name(c), "who": v.label()})
		COT_TRANSFER:
			p.phase_left -= dt
			if p.phase_left <= 0.0:
				_start_carry(p, c, amb, tick)


## 들것에 눕힌 환자를 구급차로 민다
func _start_carry(p: Patient, c: Crew, amb: Vehicle, tick: int) -> void:
	var v := rescue.victims[p.victim_id]
	p.stage = Stage.CARRYING
	p.vehicle_id = amb.id
	_set_phase(p, "", 0.0)
	v.carried_by = c.id
	for ff in c.members():
		ff.carry_factor = _carry_factor
	_go_near(c, cot_spot(amb))
	events.add(tick, "ems_carry", {"crew": _crew_name(c), "who": v.label()})


func _step_carry(p: Patient, v: Victim, dt: float, tick: int) -> void:
	var c := units.get_crew(p.crew_id)
	var amb := units.get_vehicle(p.vehicle_id)
	if c == null or amb == null or c.leader.incapacitated or amb.away or amb.moving:
		cancel(p.crew_id)
		return
	v.pos = c.leader.pos
	if p.cot_phase == COT_LOAD:
		p.phase_left -= dt
		if p.phase_left <= 0.0:
			_depart(p, v, c, amb, tick)
		return
	if _reached(c, cot_spot(amb)):
		_set_phase(p, COT_LOAD, _cot_load_s)


## 환자를 태우고 출발: 구급차는 길을 따라 지도 밖으로 나간다 (ResourceSystem.drive_off). 그 조는 인계 후 복귀할 때까지 현장에 없다
func _depart(p: Patient, v: Victim, c: Crew, amb: Vehicle, tick: int) -> void:
	v.carried_by = -1
	p.stage = Stage.AWAY
	_set_phase(p, "", 0.0)
	p.depart_tick = tick
	for ff in c.members():
		ff.carry_factor = 1.0
		ff.aboard = true
		ff.path.clear()
		ff.pos = amb.pos
		ff.prev_pos = ff.pos
	parked[amb.id] = {"pos": amb.pos, "heading": amb.heading}
	if leave_scene.is_valid():
		leave_scene.call(amb, tick)
	else:
		amb.away = true
		amb.moving = false
	# 병원 고르기: 한 곳에 몰리면 응급실이 넘쳐 인계가 늦다 (SOP 402-2.3.3, 2026-12-08 B9)
	p.hospital_name = _pick_hospital()
	sent[p.hospital_name] = int(sent.get(p.hospital_name, 0)) + 1
	p.handover_s = _transport_s
	if int(sent[p.hospital_name]) > _capacity:
		p.handover_s += _crowded_s
		events.add(tick, "ems_crowded", {"hospital": p.hospital_name, "count": sent[p.hospital_name], "who": v.label()})
	returning[amb.id] = tick + roundi((p.handover_s + _return_s) / SimClock.TICK_DT)
	events.add(tick, "ems_depart", {"crew": _crew_name(c), "who": v.label(), "triage": triage_name(p), "hospital": p.hospital_name, "driver": amb.driver_label(),
		"patients": patients.size(), "split": split})


## 복귀: 떠날 때 섰던 자리로 길 끝에서 들어와 대원이 내린다 (ResourceSystem.drive_back). 들어올 길이 없으면 그 자리에 나타난다
func _return(amb: Vehicle, tick: int) -> void:
	var squad := units.squads[amb.squad_id]
	var back: Dictionary = parked.get(amb.id, {})
	parked.erase(amb.id)
	events.add(tick, "ems_returned", {"squad": squad.name})
	if return_scene.is_valid() and not back.is_empty() and bool(return_scene.call(amb, back.pos, back.heading, tick)):
		return
	amb.away = false
	if not back.is_empty():
		amb.pos = back.pos
		amb.prev_pos = amb.pos
		amb.heading = back.heading
	for c in squad.crews:
		for i in c.members().size():
			var ff := c.members()[i]
			if ff.aboard:
				ff.aboard = false
				var spot := pathfinder.nearest_walkable(1, Vector2i((amb.pos + Vector2(0, 3 + i)).floor()))
				if spot != Pathfinder.NO_CELL:
					ff.pos = Vector2(spot) + Vector2(0.5, 0.5)
				ff.prev_pos = ff.pos


func _go_near(c: Crew, p: Vector2) -> void:
	var spot := pathfinder.nearest_walkable(1, Vector2i(p.floor()))
	if spot != Pathfinder.NO_CELL:
		units.order_move([c.id] as Array[int], Vector3i(spot.x, spot.y, 1), pathfinder)


## 그 출동대의 쓸 수 있는 구급차: 현장에 서 있고(떠나는 중·돌아오는 중이 아님) 다른 환자를 싣고 있지 않다
func _ambulance_of(squad_id: int) -> Vehicle:
	for v in units.vehicles_of_squad(squad_id):
		if v.type != "구급차" or v.away or v.moving or parked.has(v.id):
			continue
		if patients.any(func(q: Patient) -> bool: return q.vehicle_id == v.id and q.stage in [Stage.FETCHING, Stage.CARRYING]):
			continue
		return v
	return null


func _crew_name(c: Crew) -> String:
	return units.crew_name(c)
