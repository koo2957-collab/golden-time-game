class_name Evaluator
extends RefCounted
## 활동이 끝난 뒤 SOP 판정·평가·디브리핑 자료를 만든다.
##   규칙 (data/sop/rules.json): 시나리오 evaluation.rules가 고른 규칙마다 check 함수로 0~1 점수와 설명을 낸다
##   근거: 2025 재난현장표준작전절차 조항·원문(sop, text) + 소방전술 원리(tactic, tactic_text)
##   축: 대원 안전 → 인명구조 → 재산 보호 → 화재 안정화 → 지휘 절차 (SOP 106-1.1② 순서 = 가중치 순서)
##   등급: S~D. 규칙의 cap 기준에 못 미치면 등급 상한 (대원 안전 108-1.2, 인명구조 최우선 214-2.1)
##   디브리핑 (113-2.1): ① 계획 ② 실제(타임라인·숨은 정보 공개) ③ 왜(판단 → 결과 → 조항) ④ 다음에는(약점·강점)
## 게임 중에는 점수를 보여 주지 않는다.

const RULES_PATH := "res://data/sop/rules.json"
const REPORT_DIR := "user://reports"
const GRADE_ORDER := ["S", "A", "B", "C", "D"]
## 잘한 점으로 보는 점수 / 고칠 점으로 보는 점수
const STRENGTH_MIN := 0.85
const WEAKNESS_MAX := 0.6
const MAX_STRENGTHS := 4
const MAX_WEAKNESSES := 3
## 타임라인에 올리는 사건
const TIMELINE_TYPES: Array[String] = [
	"ignition", "flashover", "backdraft", "command_declared", "strategy_set", "entry_ordered", "crew_entered",
	"face_seen", "site_info_found", "clue_found", "statement", "report_updated", "victim_found", "victim_rescued",
	"victim_state", "victim_recovered", "ff_down", "ff_rescued", "air_alarm", "withdraw", "squad_staged",
	"squad_committed", "support_requested", "division_set", "span_warning", "command_post", "ember_spotted",
	"overhaul_done", "rekindle", "rekindle_found", "mayday", "emergency_cleared", "evacuation_ordered", "par_done", "role_assigned",
	"rit_deployed", "entry_factors", "activity_ended",
	# 수관 교대·방수 공백 (2026-12-11 사용자 결정 — 점수가 아니라 기록)
	"nozzle_relieved", "hose_gap", "hose_recover_burning",
]

var sim: SimWorld
var _params: Dictionary = {}


## 평가 결과 (디브리핑·저장용 사전)
static func evaluate(p_sim: SimWorld) -> Dictionary:
	var e := Evaluator.new()
	e.sim = p_sim
	return e._run()


## 결과를 user://reports/에 저장하고 경로를 돌려준다 (실패하면 빈 문자열)
static func save(report: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(REPORT_DIR)
	var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "").replace("-", "").replace(" ", "_")
	var path := "%s/%s_%s.json" % [REPORT_DIR, report.get("scenario_id", "scenario"), stamp]
	report["saved_at"] = Time.get_datetime_string_from_system(false, true)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(report, "  "))
	return path


func _run() -> Dictionary:
	var data: Variant = JsonData.load_file(RULES_PATH)
	if not data is Dictionary:
		return {}
	var cfg: Dictionary = sim.scenario.get("evaluation", {})
	var overrides: Dictionary = cfg.get("params", {})
	var library := {}
	for r: Dictionary in data.get("rules", []):
		library[str(r.id)] = r
	var results: Array[Dictionary] = []
	for id in cfg.get("rules", []):
		if not library.has(str(id)):
			push_error("SOP 규칙 '%s'가 rules.json에 없습니다." % id)
			continue
		var rule: Dictionary = library[str(id)]
		_params = rule.get("params", {}).duplicate()
		_params.merge(overrides.get(str(id), {}), true)
		var out: Dictionary = call("_check_" + str(rule.check))
		var res := {
			"id": rule.id, "sop": rule.sop, "title": rule.title, "axis": rule.axis, "type": rule.get("type", ""),
			"source": rule.get("source", ""), "text": rule.get("text", ""), "advice": rule.get("advice", ""),
			"tactic": rule.get("tactic", ""), "tactic_text": rule.get("tactic_text", ""),
			"cap": rule.get("cap", {}),
			"applicable": not out.is_empty(),
			"score": float(out.get("score", 0.0)),
			"detail": str(out.get("detail", "해당 없음")),
		}
		res["violated"] = not res.cap.is_empty() and res.applicable and res.score < float(res.cap.get("below", 0.5))
		results.append(res)
	var axes: Array[Dictionary] = []
	var total_w := 0.0
	var total := 0.0
	# 전소: 재산보호·화재진압 0점 (기획안 8-3)
	var zero_axes: Array = data.get("burnout_zero_axes", []) if sim.end_type == MissionEndChecker.END_BURNOUT else []
	for a: Dictionary in data.get("axes", []):
		var scores: Array[float] = []
		for r in results:
			if r.axis == a.id and r.applicable:
				scores.append(r.score)
		if zero_axes.has(a.id):
			scores = [0.0]
		var axis := {"id": a.id, "name": a.name, "weight": float(a.weight), "applicable": not scores.is_empty(), "score": 0.0}
		if not scores.is_empty():
			var sum := 0.0
			for s in scores:
				sum += s
			axis.score = sum / scores.size()
			total += axis.weight * axis.score
			total_w += axis.weight
		axes.append(axis)
	var points := 100.0 * total / total_w if total_w > 0.0 else 0.0
	var grade: String = grade_for(points, data.get("grades", []), false, "D")[0]
	var capped := false
	var cap_reasons: Array = []
	for r in results:
		if r.violated:
			var g := grade_for(points, data.get("grades", []), true, str(r.cap.get("grade", "C")))
			if g[1] and GRADE_ORDER.find(str(g[0])) > GRADE_ORDER.find(grade):
				grade = g[0]
			if g[1]:
				capped = true
				cap_reasons.append("%s (SOP %s) → 최고 %s" % [r.title, r.sop, r.cap.get("grade", "C")])
	# 질문 카드 치명 선택 → 등급 상한 (기획안 8장)
	var fatal := sim.cards.log.filter(func(e: Dictionary) -> bool: return e.result == "answered" and e.grade == "치명")
	if not fatal.is_empty():
		var fcap := str(data.get("card_fatal_cap", "B"))
		var g := grade_for(points, data.get("grades", []), true, fcap)
		if g[1] and GRADE_ORDER.find(str(g[0])) > GRADE_ORDER.find(grade):
			grade = g[0]
		if g[1]:
			capped = true
			cap_reasons.append("치명 판단 %d건 (%s) → 최고 %s" % [fatal.size(), ", ".join(PackedStringArray(fatal.map(func(e: Dictionary) -> String: return "%s, %s" % [e.title, e.sop]))), fcap])
	return {
		"scenario_id": str(sim.scenario.get("id", "")),
		"rules_version": int(data.get("rules_version", 1)),
		"basis": str(data.get("basis", "")),
		"scenario_title": str(sim.scenario.get("title", "")),
		"seed": sim.rng_seed,
		"mode": sim.play_mode,
		"difficulty": sim.tactical.level_name,
		"realism": sim.realism,
		"cards": sim.cards.log,
		"end_reason": sim.end_reason,
		"end_type": sim.end_type,
		# 소실 정도 (화재1 5쪽: 전소 70% 이상 · 반소 30~70% · 부분소)
		"loss_ratio": snappedf(sim.mission_end.loss_ratio(), 0.01),
		"loss_class": sim.mission_end.loss_class(),
		# 끝까지 마치지 않고 나간 판 (임무 포기·처음부터 다시·메인 메뉴·게임 종료, 기획안 8-4). 등급은 참고용
		"result": "미완료" if sim.end_type == MissionEndChecker.END_INCOMPLETE else "완료",
		"profile": Profile.load_profile(),
		"pause_count": sim.pause_count,
		# 진화 기록 (기획안 5-9 디브리핑): 총 사용 수량·수손·초진·완진·재발화
		"water_total_l": roundi(_sum_comps("water_applied_l")),
		# 수관을 채우는 데 든 물 — 방수량(water_total_l)에는 넣지 않는다 (2026-12-22 사용자 결정)
		"hose_fill_l": roundi(sim.water.hose_fill_total_l) if sim.water != null else 0,
		"water_damage_l": roundi(_sum_comps("water_damage_l")),
		"knockdown_s": sim.phases.knockdown_tick * SimClock.TICK_DT if sim.phases.knockdown_tick >= 0 else -1.0,
		"all_clear_s": int(sim.phases.all_clear.get("tick", -1)) * SimClock.TICK_DT if not sim.phases.all_clear.is_empty() else -1.0,
		"rekindles": sim.rekindle.rekindles,
		"end_time_s": sim.ended_tick * SimClock.TICK_DT,
		"points": snappedf(points, 0.1),
		"grade": grade,
		"capped": capped,
		"cap_reasons": cap_reasons,
		"axes": axes,
		"rules": results,
		"plan": _plan(cfg),
		"timeline": _timeline(),
		"decisions": _decisions(),
		"card_lines": _card_lines(),
		"intel_lines": _intel_lines(),
		"timeline_ticks": _timeline_ticks(),
		"replayable": sim.replayable,
		"instructor_params": InstructorSettings.changed_params(),
		"hidden": _hidden(),
		"strengths": _strengths(results),
		"weaknesses": _weaknesses(results),
	}


## 점수 → 등급. 중대 위반이면 cap보다 좋은 등급을 줄 수 없다 (SOP 108-1.2). [등급, 상한 적용 여부]
static func grade_for(points: float, grades: Array, violated: bool, cap: String) -> Array:
	var grade := "D"
	for g: Array in grades:
		if points >= float(g[0]):
			grade = str(g[1])
			break
	if violated and GRADE_ORDER.find(grade) < GRADE_ORDER.find(cap):
		return [cap, true]
	return [grade, false]


# --- 판정 함수: {score, detail}. 해당 없으면 빈 사전 ---

func _check_ff_down() -> Dictionary:
	var downs := sim.events.of_type("ff_down")
	if downs.is_empty():
		return {"score": 1.0, "detail": "행동 불능 대원 없음"}
	var names: PackedStringArray = []
	for e in downs:
		names.append("%s %s(%s)" % [_t(e.tick), e.crew, e.reason])
	return {"score": 0.0, "detail": "행동 불능 %d명: %s" % [downs.size(), ", ".join(names)]}


func _check_air_exit() -> Dictionary:
	var list := sim.recorder.air_exposures
	if list.is_empty():
		return {}
	var sum := 0.0
	var worst := 0.0
	var worst_ff := -1
	for x in list:
		var end: int = x.end_tick if x.end_tick >= 0 else sim.ended_tick
		var dur: float = (end - x.start_tick) * SimClock.TICK_DT
		sum += _linear(dur, _params.good_s, _params.bad_s)
		if dur > worst:
			worst = dur
			worst_ff = x.ff
	var ff := sim.units.firefighters[worst_ff] if worst_ff >= 0 else null
	return {"score": sum / list.size(), "detail": "공기 경보 %d건, 경보 후 건물 안에 가장 오래 있던 시간 %d초%s (기준 %d초)" % [
		list.size(), roundi(worst), " — %s" % ff.name if ff else "", int(_params.good_s)]}


func _check_withdraw() -> Dictionary:
	var sets := sim.events.of_type("strategy_set").filter(func(e: Dictionary) -> bool: return e.strategy == "방어")
	if sets.is_empty():
		return {}
	var e: Dictionary = sets[0]
	var start: int = e.tick / SimRecorder.EVERY_TICKS
	var rec := sim.recorder
	for i in range(start, rec.seconds()):
		if rec.indoor[i] == 0:
			var dur := float(i - start)
			return {"score": _linear(dur, _params.good_s, _params.bad_s), "detail": "방어 전환(%s) 후 %d초 만에 내부 대원 철수 완료" % [_t(e.tick), roundi(dur)]}
	return {"score": 0.0, "detail": "방어 전환(%s) 후 끝까지 건물 안에 대원이 남음" % _t(e.tick)}


func _check_command_post() -> Dictionary:
	# 지휘소를 정했으면(P4-4) 정한 지휘소들을, 아니면 지휘관이 30초 이상 머문 자리를 본다
	var posts := sim.command.survey.post_log
	var designated: Array[Dictionary] = []
	if sim.command.post:
		for p: Dictionary in sim.command.post.log:
			var e: Dictionary = p.eval.duplicate()
			e["tick"] = p.tick
			designated.append(e)
	if not designated.is_empty():
		posts = designated
	# 전진지휘 (SOP 101-3, 2026-12-08 B2): 큰 재난이거나 이양받은 뒤 지휘관이 건물 안에 들어갔으면 지적
	var wrong_forward: Array[Dictionary] = []
	if sim.command.post:
		for f: Dictionary in sim.command.post.forward_log:
			if str(f.why) != "":
				wrong_forward.append(f)
	if posts.is_empty():
		if wrong_forward.is_empty():
			return {}
		return {"score": 0.3, "detail": "%s 전진지휘 — %s" % [_t(wrong_forward[0].tick), wrong_forward[0].why]}
	var sum := 0.0
	var parts: PackedStringArray = []
	for p in posts:
		var o: float = {"좋음": 1.0, "보통": 0.6}.get(p.observe, 0.2)
		var s: float = {"안전": 1.0, "주의": 0.6}.get(p.safety, 0.0)
		var r := 1.0 if p.route == "양호" else 0.0
		sum += (o + s + r) / 3.0
		parts.append("%s 관찰 %s · 안전 %s(%.1fm) · 동선 %s" % [_t(p.tick), p.observe, p.safety, p.distance_m, p.route])
	var detail := "; ".join(parts)
	if sim.command.post:
		var w := sim.command.post.wait_summary(sim.clock.tick)
		if not sim.command.post.waits.is_empty():
			detail += " / 후착대 임무 대기 총 %d초 (%s)" % [w.total_s, w.detail]
		if designated.is_empty():
			detail += " / 지휘소를 정하지 않음"
	var score := sum / posts.size()
	if not wrong_forward.is_empty():
		score *= 0.5
		detail += " / %s 전진지휘 — %s" % [_t(wrong_forward[0].tick), wrong_forward[0].why]
	return {"score": score, "detail": detail}


func _check_survival() -> Dictionary:
	var victims := sim.rescue.victims
	if victims.is_empty():
		return {}
	var sum := 0.0
	var parts: PackedStringArray = []
	for v in victims:
		var s := 0.0
		if v.state == Victim.State.RESCUED:
			s = 1.0 if v.state_at_rescue == Victim.State.CONSCIOUS else float(_params.unconscious)
		sum += s
		parts.append("%s %s" % [v.label(), _victim_outcome(v)])
	return {"score": sum / victims.size(), "detail": ", ".join(parts)}


func _check_rescue_time() -> Dictionary:
	var victims := sim.rescue.victims
	if victims.is_empty():
		return {}
	var sum := 0.0
	var parts: PackedStringArray = []
	for v in victims:
		if v.state == Victim.State.RESCUED:
			var t := v.rescued_tick * SimClock.TICK_DT
			sum += _linear(t, _params.good_s, _params.bad_s)
			parts.append("%s %s" % [v.label(), _t(v.rescued_tick)])
		else:
			parts.append("%s 구조 못함" % v.label())
	return {"score": sum / victims.size(), "detail": "%s (기준 %d분 안)" % [", ".join(parts), int(_params.good_s / 60)]}


## 질문 카드 판단 (기획안 8장 SOP 준수): 최선 1·허용 0.5·오답·치명·미응답 0, 출동 중 준비는 최선. 카드가 하나라도 있었을 때만.
## 대원 판단 장면을 꺼서 대원이 스스로 처리한 카드(crew_auto)는 지휘관의 판단이 아니므로 세지 않는다 (예전에는 '대기 밀림' 0점으로 잡혔다)
func _check_cards() -> Dictionary:
	var lg := sim.cards.log.filter(func(e: Dictionary) -> bool: return str(e.get("result", "")) != "crew_auto")
	if lg.is_empty():
		return {}
	var sum := 0.0
	var counts := {}
	for e in lg:
		var key: String = e.grade if e.result in ["answered", "preordered"] else ("미응답" if e.result in ["timeout", "unprepared"] else "대기 밀림")
		# preordered = 출동 중 정해 둔 예비 소방용수로 카드 없이 처리
		if e.result == "preordered":
			key = "출동 중 준비"
		elif e.result == "delegated":
			key = "단위지휘관 대리"
			sum += float(CardSystem.GRADE_SCORE.get(e.grade, 0.0))
		counts[key] = int(counts.get(key, 0)) + 1
		if e.result in ["answered", "preordered"]:
			sum += float(CardSystem.GRADE_SCORE.get(e.grade, 0.0))
	var parts: PackedStringArray = []
	for k in ["최선", "출동 중 준비", "단위지휘관 대리", "허용", "오답", "치명", "미응답", "대기 밀림"]:
		if counts.has(k):
			parts.append("%s %d" % [k, counts[k]])
	return {"score": sum / lg.size(), "detail": "판단 요청 %d건 — %s" % [lg.size(), ", ".join(parts)]}


## 완진 선언의 정확성 (소방전술 I 8단계 ⑥, SOP 202-6): 활동을 끝냈을 때만
func _check_all_clear() -> Dictionary:
	if not sim.ended():
		return {}
	var ac := sim.phases.all_clear
	if ac.is_empty():
		return {"score": 0.0, "detail": "완진 선언 없이 활동 종료"}
	var after := sim.events.of_type("rekindle").filter(func(e: Dictionary) -> bool: return int(e.tick) >= int(ac.tick)).size()
	if int(ac.burning) > 0:
		return {"score": 0.0, "detail": "%s 완진 선언 — 그때 아직 연소 중 (타는 칸 %d)" % [_t(ac.tick), ac.burning]}
	if after > 0:
		return {"score": 0.3, "detail": "%s 완진 선언 뒤 재발화 %d건" % [_t(ac.tick), after]}
	if int(ac.embers) > 0:
		return {"score": 0.6, "detail": "%s 완진 선언 — 숨은 불씨 %d곳이 남아 있었음 (재발화 위험)" % [_t(ac.tick), ac.embers]}
	return {"score": 1.0, "detail": "%s 완진 선언 — 불과 숨은 불씨 모두 없음" % _t(ac.tick)}


## 2차 검색 (소방전술 I 8단계 ⑤, SOP 202-6.3): 초진에 이르렀을 때만. 완진 선언(없으면 종료) 전까지 다시 검색한 구획 비율
func _check_secondary() -> Dictionary:
	var ph := sim.phases
	if ph.knockdown_tick < 0:
		return {}
	var limit := int(ph.all_clear.get("tick", sim.ended_tick if sim.ended() else sim.clock.tick))
	var targets := ph.search_targets()
	var done := 0
	for c in targets:
		if ph.secondary.has(c.index) and int(ph.secondary[c.index]) <= limit:
			done += 1
	return {"score": float(done) / maxf(1.0, targets.size()) if targets.size() > 0 else 1.0,
		"detail": "초진(%s) 뒤 2차 검색 %d/%d구획" % [_t(ph.knockdown_tick), done, targets.size()]}


## 마무리 순서 (SOP 202-6.5, 200-4.1, 113): 완진 선언 → 인원점검 → 감시 지정 → 활동 종료
func _check_close_out() -> Dictionary:
	if not sim.ended():
		return {}
	var ac := sim.phases.all_clear
	var parts: PackedStringArray = []
	var score := 0.0
	if not ac.is_empty():
		score += 0.4
		parts.append("완진 선언 %s" % _t(ac.tick))
	else:
		parts.append("완진 선언 없음")
	var par_after := sim.events.of_type("par_done").filter(func(e: Dictionary) -> bool: return not ac.is_empty() and int(e.tick) >= int(ac.tick))
	if not par_after.is_empty():
		score += 0.3
		parts.append("인원점검 %s" % _t(par_after[0].tick))
	else:
		parts.append("완진 뒤 인원점검 없음")
	var watch := sim.command.watch
	if watch != "":
		score += 0.3
		parts.append("감시: %s" % watch)
	else:
		parts.append("재발화 감시 지정 없음")
	return {"score": score, "detail": " → ".join(parts)}


## 순환보수 (SOP 200-3.1.1.3): 소화전을 쓸 수 없고 원거리 수원이 있는 시나리오에서만
func _check_shuttle() -> Dictionary:
	var sh := sim.shuttle
	if not sh.available() or sim.water.hydrants_out.is_empty():
		return {}
	var pump := sim.units.vehicles_of_squad(0).filter(func(v: Vehicle) -> bool: return v.is_pump())
	var dry := sim.events.of_type("tank_empty").filter(func(e: Dictionary) -> bool:
		return not pump.is_empty() and e.vehicle == pump[0].display_name(sim.units.squads[0].name))
	var on := sim.events.of_type("shuttle_on")
	if on.is_empty():
		return {"score": 0.0 if not dry.is_empty() else 0.4, "detail": "순환보수를 지시하지 않음%s" % (" — 선착 펌프차 물 소진 %s" % _t(dry[0].tick) if not dry.is_empty() else "")}
	if not dry.is_empty():
		return {"score": 0.5, "detail": "순환보수 %s 지시(왕복 %d회), 그래도 선착 펌프차 물 소진 %s" % [_t(on[0].tick), sh.trips(), _t(dry[0].tick)]}
	return {"score": 1.0, "detail": "순환보수 %s 지시(왕복 %d회) — 선착 펌프차 물이 끊기지 않음" % [_t(on[0].tick), sh.trips()]}


## 샤프트 확인 (SOP 212-2.3): 샤프트로 불·연기가 들었을 때만
func _check_shaft() -> Dictionary:
	var sh := sim.shafts
	if sh.hot.is_empty():
		return {}
	var spread := sh.ignited.size()
	var first := sh.hot.values().min() as int
	if spread > 0:
		return {"score": 0.0, "detail": "샤프트로 %d개 층에 연소 확대 — 위층 샤프트를 확인하지 않음" % spread}
	if sh.checked.is_empty():
		return {"score": 0.5, "detail": "샤프트 유입(%s) 뒤 확인하지 않았지만 확대 전에 끝남" % _t(first)}
	var t := (sh.checked.values().min() as int - first) * SimClock.TICK_DT
	return {"score": _linear(t, _params.good_s, _params.bad_s), "detail": "샤프트 유입 %s, %d초 뒤 확인·차단" % [_t(first), roundi(t)]}


## 창가 주민 추락 대비 공기안전매트 (SOP 213-2.4.3): 뛰어내리려 한 사람이 있을 때만
func _check_air_mat() -> Dictionary:
	var f := sim.falls
	if f.warned.is_empty():
		return {}
	var parts: PackedStringArray = []
	var sum := 0.0
	for id: int in f.warned:
		var v := sim.rescue.victims[id]
		if f.jumped.has(id):
			var on_mat: bool = f.jumped[id].mat
			sum += 1.0 if on_mat else 0.0
			parts.append("%s 추락 — %s" % [v.label(), "매트에 착지" if on_mat else "매트 없음 (사망)"])
		elif v.state == Victim.State.RESCUED:
			sum += 1.0 if not f.mats.is_empty() else 0.7
			parts.append("%s 창가에서 구조%s" % [v.label(), " (매트 대비함)" if not f.mats.is_empty() else " (매트 없이)"])
		else:
			parts.append("%s %s" % [v.label(), v.state_name()])
	return {"score": sum / f.warned.size(), "detail": ", ".join(parts)}


## 낙하물 안전구역 (SOP 213-2.7.1): 3층 이상 창이 깨졌을 때만
func _check_debris() -> Dictionary:
	var f := sim.falls
	if f.zones.is_empty():
		return {}
	var s := f.zone_seconds
	return {"score": _linear(s, _params.good_s, _params.bad_s), "detail": "낙하물 위험구역 %d곳, 구역 안 대원 체류 합계 %d초 (기준 %d초 이하)" % [f.zones.size(), roundi(s), int(_params.good_s)]}


## 지휘권 이양 (SOP 112, R13): 지휘대가 도착한 시나리오만. 브리핑 정확도 60% + 이양까지 걸린 시간 40%
func _check_transfer() -> Dictionary:
	var t := sim.transfer
	if t == null or not t.arrived():
		return {}
	# 선착대장이 끝내 선언하지 않아 지휘대장이 선언했으면 점수를 반으로 하고 앞에 적는다 (SOP 101-1.2.1, 2025 차이 A8)
	var undeclared := "선착대 지휘권 미선언 — 지휘대장이 도착해 선언 · " if t.chief_declared_tick >= 0 else ""
	if not t.transferred():
		return {"score": 0.0, "detail": undeclared + "지휘대가 도착했지만 지휘권을 이양하지 않음"}
	var delay := (t.transferred_tick - t.arrived_tick) * SimClock.TICK_DT
	var score := (0.6 * t.accuracy + 0.4 * _linear(delay, _params.good_s, _params.bad_s)) * (0.5 if undeclared != "" else 1.0)
	var wrong: PackedStringArray = []
	for b in t.briefing:
		if not b.correct:
			wrong.append(b.item)
	return {"score": score, "detail": undeclared + "브리핑 정확도 %d%% · 도착 %d초 뒤 이양%s" % [roundi(t.accuracy * 100.0), roundi(delay),
		" · 틀린 항목: %s" % ", ".join(wrong) if not wrong.is_empty() else ""]}


## 비상용승강기 운행 범위 (SOP 222, R13): 승강기를 탔을 때만
func _check_elevator() -> Dictionary:
	var e := sim.elevator
	var rides := sim.events.of_type("elevator_ride").size()
	if e == null or rides == 0:
		return {}
	if e.violations == 0:
		return {"score": 1.0, "detail": "승강기 %d회 — 모두 화재층 2개층 아래까지" % rides}
	return {"score": 0.0, "detail": "화재층 2개층 아래보다 높이 승강기 운행 %d회 (SOP 222 위반)" % e.violations}


## 방수포와 진입대원 (SOP 207-1.1, R11): 방수포를 썼을 때만
func _check_monitor() -> Dictionary:
	var m := sim.monitors
	var used := sim.events.of_type("monitor_start").size()
	if used == 0:
		return {}
	if m.violations == 0:
		return {"score": 1.0, "detail": "방수포 %d회 — 진입대원이 있는 방에는 쓰지 않음" % used}
	return {"score": 0.0, "detail": "진입대원이 있는 방에 방수포 %d회 (SOP 207-1.1 위반)" % m.violations}


## 연결송수관 활용 (SOP 200-3.3.1, 213-1.3): 연결송수관이 있는 건물에서 2층 이상 방수가 있었을 때
func _check_standpipe() -> Dictionary:
	if not sim.building.has_standpipe():
		return {}
	var upper := sim.water.hoses.filter(func(h: HoseLine) -> bool: return h.target.z > 1 or h.points[-1].z > 1)
	if upper.is_empty():
		return {}
	var from_outlet := upper.filter(func(h: HoseLine) -> bool: return h.outlet >= 0).size()
	if from_outlet > 0:
		return {"score": 1.0, "detail": "상층 방수 %d줄 중 %d줄을 방수구에서 연장 (송수구 연결)" % [upper.size(), from_outlet]}
	if sim.water.fdc_vehicle >= 0:
		return {"score": 0.5, "detail": "송수구는 연결했지만 상층 수관을 모두 펌프차에서 계단으로 연장"}
	return {"score": 0.2, "detail": "연결송수관을 쓰지 않고 상층까지 펌프차 수관을 계단으로 연장 (시간·인력 소모)"}


## 선착 차량 배치 (SOP 200-3.1.1): 시나리오에 배치 보기가 있을 때만
func _check_placement() -> Dictionary:
	if Placement.options(sim).is_empty():
		return {}
	var p := sim.command.placement
	if p.is_empty():
		return {"score": 0.5, "detail": "배치를 고르지 않음 (편성 기본 위치)"}
	return {"score": float(p.score), "detail": "%s — %s" % [p.name, p.feedback]}


## 구조 후 응급처치 (SOP 400-3.2, 402): 구조된 환자마다 구조 → 처치 시작 시간. 긴급 환자 처치 지연 사망은 0점
func _check_ems_treat() -> Dictionary:
	var ems := sim.ems
	if ems.patients.is_empty():
		return {}
	var sum := 0.0
	var parts: PackedStringArray = []
	for p in ems.patients:
		var v := sim.rescue.victims[p.victim_id]
		if v.state == Victim.State.DEAD:
			parts.append("%s(%s) 처치 지연으로 사망" % [v.label(), ems.triage_name(p)])
			continue
		if p.treat_start_tick < 0:
			parts.append("%s(%s) 처치 못함" % [v.label(), ems.triage_name(p)])
			continue
		var wait := (p.treat_start_tick - v.rescued_tick) * SimClock.TICK_DT
		var good: float = _params.good_s if p.triage == EmsSystem.Triage.URGENT else _params.good_s * 2.0
		sum += _linear(wait, good, _params.bad_s)
		parts.append("%s(%s) 구조 %d초 뒤 처치" % [v.label(), ems.triage_name(p), roundi(wait)])
	return {"score": sum / ems.patients.size(), "detail": ", ".join(parts)}


## 진입구 선택 (P4-2): 진입 지시마다 급기측(풍상)·측면·배기측 점수. 고층(연결송수관) 화재층 이상 진압은
## 화재층 바로 아래 방수구에서 수관을 연결했는지도 본다 (직하층 거점)
func _check_entry_route() -> Dictionary:
	var routes := sim.events.of_type("entry_route")
	if routes.is_empty():
		return {}
	var sum := 0.0
	var n := 0
	var parts: PackedStringArray = []
	for e in routes:
		var side := str(e.side)
		if side != "":
			var s: float = {"급기측": _params.supply, "측면": _params.side, "배기측": _params.exhaust}.get(side, _params.side)
			sum += s
			n += 1
			parts.append("%s %s (%s)" % [e.crew, e.entry, side])
		if sim.building.has_standpipe() and int(e.target_level) >= 3 and str(e.action).contains("진압"):
			var h := sim.water.hose_of_crew(int(e.get("crew_id", -1)))
			var below := h != null and h.outlet >= 0 and sim.building.outlets[h.outlet].z == int(e.target_level) - 1
			sum += _params.below_floor if below else _params.other_floor
			n += 1
			parts.append("%s %s층 진압 — %s" % [e.crew, e.target_level, "직하층 방수구 거점" if below else "직하층 거점 아님"])
	if n == 0:
		return {}
	return {"score": sum / n, "detail": "; ".join(parts)}


## 중증도 분류 (START, P10-2 ⓒ): 분류 카드로 물은 환자마다 고른 분류가 실제와 맞는가. 사람마다 한 줄
## 실제보다 높게 분류(과분류)는 절반, 살릴 수 있는 사람을 지연으로 분류하면 0
func _check_triage() -> Dictionary:
	var ems := sim.ems
	var asked: Array = ems.patients.filter(func(p: EmsSystem.Patient) -> bool: return p.asked)
	if asked.is_empty():
		return {}
	var sum := 0.0
	var parts: PackedStringArray = []
	for p: EmsSystem.Patient in asked:
		var v := sim.rescue.victims[p.victim_id]
		var s := 0.0
		if p.tag == p.triage:
			s = 1.0
		elif p.tag >= 0 and p.tag != EmsSystem.Triage.DELAYED and int(EmsSystem.TAG_ORDER.get(p.tag, 9)) < int(EmsSystem.TAG_ORDER.get(p.triage, 9)):
			s = 0.5
		sum += s
		var result: String = "사망" if v.state == Victim.State.DEAD else str(EmsSystem.STAGE_NAMES[p.stage])
		var wait := "처치 못함" if p.treat_start_tick < 0 else "구조 후 %d초에 처치" % roundi((p.treat_start_tick - v.rescued_tick) * SimClock.TICK_DT)
		parts.append("%s 실제 %s · 분류 %s%s · %s · %s" % [v.label(), EmsSystem.TRIAGE_NAMES[p.triage], ems.tag_name(p),
			"" if s >= 1.0 else " (틀림)", wait, result])
	return {"score": sum / asked.size(), "detail": "; ".join(parts)}


## 구조자 인계 장소 (P10-2 ⓒ): 임시의료소·분류소(·구급차 옆)로 옮겼는가. 입구에 두면 0
func _check_dropoff() -> Dictionary:
	var done: Array = sim.rescue.victims.filter(func(v: Victim) -> bool: return v.dropoff != "")
	if done.is_empty():
		return {}
	var sum := 0.0
	var parts: PackedStringArray = []
	for v: Victim in done:
		var s := {"임시의료소": 1.0, "분류소": 1.0, "구급차 옆": 0.5}.get(v.dropoff, 0.0) as float
		sum += s
		parts.append("%s → %s%s" % [v.label(), v.dropoff, "" if s > 0.0 else " (연기·동선 방해)"])
	return {"score": sum / done.size(), "detail": ", ".join(parts)}


## 임시의료소장 지정 (SOP 402-3.1, 2026-12-13 사용자 결정): 환자가 2명 이상인 판만 본다. 구급대가 온 판에서
## 첫 환자를 이송 보내기 전에 정했으면 1, 늦게 정했으면 0.5, 끝까지 안 정했으면 0
func _check_medical_chief() -> Dictionary:
	if sim.rescue.victims.size() < 2 or sim.ems.arrived_order.is_empty():
		return {}
	var set_ev := sim.events.of_type("medical_chief_set")
	if set_ev.is_empty():
		return {"score": 0.0, "detail": "임시의료소장을 정하지 않음 — 구급대가 각자 처치·이송"}
	var t := int(set_ev[0].tick)
	var dep := sim.events.of_type("ems_depart")
	var crew := str(set_ev[0].get("crew", ""))
	if dep.is_empty() or t <= int(dep[0].tick):
		return {"score": 1.0, "detail": "%s를 임시의료소장으로 지정 (첫 이송 전)" % crew}
	return {"score": 0.5, "detail": "%s를 임시의료소장으로 지정 — 첫 이송 뒤에야 정함" % crew}


## 처치 후 이송 (SOP 400-3.3·3.4): 구조 → 이송 출발 시간
func _check_ems_transport() -> Dictionary:
	var ems := sim.ems
	if ems.patients.is_empty():
		return {}
	var sum := 0.0
	var parts: PackedStringArray = []
	for p in ems.patients:
		var v := sim.rescue.victims[p.victim_id]
		if p.depart_tick < 0:
			parts.append("%s 이송 못함" % v.label())
			continue
		var t := (p.depart_tick - v.rescued_tick) * SimClock.TICK_DT
		sum += _linear(t, _params.good_s, _params.bad_s)
		parts.append("%s 구조 %d분 %02d초 뒤 이송 출발%s" % [v.label(), roundi(t) / 60, roundi(t) % 60, " · %s 병원 인계" % _t(p.handover_tick) if p.handover_tick >= 0 else ""])
	var score := sum / ems.patients.size()
	# 이송 우선순위 긴급 → 응급 → 비응급 (SOP 402-2.3.2, 2026-12-08 B9): 더 급한 환자가 현장에 남았는데 덜 급한 환자를 먼저 보냈으면
	var order_bad := _transport_order_breach()
	if order_bad != "":
		score *= 0.7
		parts.append(order_bad)
	# 한 병원에 몰림 (SOP 402-2.3.3)
	var crowded := sim.events.of_type("ems_crowded")
	if not crowded.is_empty():
		score *= 0.8
		parts.append("%s에 몰려 인계 지연 %d명 — 병원을 나눠 보낸다 (SOP 402-2.3.3)" % [crowded[0].hospital, crowded.size()])
	return {"score": score, "detail": ", ".join(parts)}


## 덜 급한 환자를 먼저 보낸 첫 사례 글 (없으면 ""). 급한 정도 = 분류표(없으면 실제 중증도), 지연(사망)은 맨 뒤
func _transport_order_breach() -> String:
	var ems := sim.ems
	var rank := func(p: EmsSystem.Patient) -> int:
		var t: int = p.tag if p.tag >= 0 else p.triage
		return {EmsSystem.Triage.URGENT: 0, EmsSystem.Triage.EMERGENT: 1, EmsSystem.Triage.MINOR: 2}.get(t, 3)
	for p in ems.patients:
		if p.depart_tick < 0:
			continue
		for q in ems.patients:
			if q == p or rank.call(q) >= rank.call(p):
				continue
			var vq := sim.rescue.victims[q.victim_id]
			# q 가 p 출발 때 이미 구조돼 현장에 있었고 살아 있었는데 p 보다 늦게(또는 못) 떠났다
			if vq.rescued_tick >= 0 and vq.rescued_tick <= p.depart_tick and (q.depart_tick < 0 or q.depart_tick > p.depart_tick) and vq.state != Victim.State.DEAD:
				return "%s %s 환자를 %s 환자(%s)보다 먼저 이송 — 긴급 → 응급 → 비응급 순 (SOP 402-2.3.2)" % [
					_t(p.depart_tick), ems.triage_name(p), ems.triage_name(q), vq.label()]
	return ""


func _check_search_order() -> Dictionary:
	var origin := _origin_room()
	var searched: Array[Compartment] = []
	for c in sim.fire.comps:
		if c.searched_tick >= 0:
			searched.append(c)
	if searched.is_empty():
		return {} if sim.rescue.victims.is_empty() else {"score": 0.0, "detail": "인명검색을 하지 않음"}
	if origin == null or searched.size() < 2:
		return {}  # 한 곳만 검색하면 순서를 판정할 수 없다
	searched.sort_custom(func(a: Compartment, b: Compartment) -> bool: return a.searched_tick < b.searched_tick)
	var reported := sim.command.survey.reported_rooms
	var order: Array[Compartment] = []
	for c in searched:
		if not reported.has(c.id):  # 위치가 알려진 구조대상자 방은 예외
			order.append(c)
	var names: PackedStringArray = []
	for c in searched:
		names.append("%s(%s)" % [c.display_name(), _category_name(_category(c, origin))])
	var pairs := 0
	var inversions := 0
	for i in order.size():
		for j in range(i + 1, order.size()):
			pairs += 1
			if _category(order[i], origin) > _category(order[j], origin):
				inversions += 1
	var score := 1.0 - float(inversions) / pairs if pairs > 0 else 1.0
	return {"score": score, "detail": "검색 순서: %s%s" % [" → ".join(names), " (순서 어긋남 %d건)" % inversions if inversions > 0 else ""]}


func _check_spread() -> Dictionary:
	var origin := _origin_room()
	var spread: PackedStringArray = []
	var flashed: PackedStringArray = []
	for c in sim.fire.comps:
		if c.ever_burned and c != origin and not sim.fire.is_exposure_comp(c):
			spread.append(c.display_name())
		if c.flashed:
			flashed.append(c.display_name())
	var bad := float(_params.get("bad_rooms", 4))
	var detail := "화점실 밖으로 번진 구획 %d곳%s" % [spread.size(), ": " + ", ".join(spread) if not spread.is_empty() else ""]
	if not flashed.is_empty():
		detail += " · 플래시오버: " + ", ".join(flashed)
	return {"score": clampf(1.0 - spread.size() / bad, 0.0, 1.0), "detail": detail}


## 인접 건물 연소 확대 방지 (SOP 214-2.4): 가열이 시작되지 않았으면 해당 없음
func _check_exposure() -> Dictionary:
	var ex := sim.exposure
	if not ex.has_exposure() or ex.peak < float(_params.get("min_ratio", 0.2)):
		return {}
	var name := ex.label()
	if not ex.ignited.is_empty():
		var e: Dictionary = sim.events.of_type("exposure_ignition")[0]
		return {"score": 0.0, "detail": "%s %s으로 연소 확대 — 경계관창을 두지 않음" % [_t(e.tick), e.target]}
	var pct := roundi(ex.peak * 100.0)
	if ex.protected_tick < 0:
		return {"score": 0.3, "detail": "%s 외벽 가열 최고 %d%% — 경계관창 없이 불이 옮겨 붙지 않았을 뿐" % [name, pct]}
	return {"score": clampf(1.0 - maxf(0.0, ex.peak - 0.4) / 0.6, 0.4, 1.0),
		"detail": "%s 외벽 가열 최고 %d%% · 경계관창 %s부터" % [name, pct, _t(ex.protected_tick)]}


## 가스 차단 (SOP 214-2.2): 가스 시설이 없으면 해당 없음
func _check_gas() -> Dictionary:
	var g := sim.gas
	if not g.has_gas():
		return {}
	if g.exploded:
		return {"score": 0.0, "detail": "밸브가 열린 채 가스 폭발 (%s)" % g.valve_text}
	if g.closed_tick < 0:
		return {"score": 0.1, "detail": "%s를 끝까지 차단하지 않음" % g.valve_text}
	var t := g.closed_tick * SimClock.TICK_DT
	return {"score": _linear(t, _params.good_s, _params.bad_s), "detail": "%s 차단 %s (기준 %d분 이내)" % [g.valve_text, _t(g.closed_tick), int(_params.good_s / 60)]}


## 전기 차단 (SOP 200-3.2.1) · 통전 설비 주수 금지 (206-2.7): 전기설비가 없으면 해당 없음 (2026-12-08 B4)
func _check_power() -> Dictionary:
	var pw := sim.power
	if not pw.has_power():
		return {}
	var shocks := sim.events.of_type("shock_risk")
	if not shocks.is_empty():
		var e: Dictionary = shocks[0]
		return {"score": 0.0, "detail": "%s 전원 차단 전 %s 쪽으로 주수 — 감전 위험 (%s)" % [_t(e.tick), pw.facility_text, e.crew]}
	if pw.off_tick < 0:
		return {"score": 0.3, "detail": "%s을 끝까지 차단하지 않음 (설비 쪽 주수는 없었음)" % pw.panel_text}
	var t := pw.off_tick * SimClock.TICK_DT
	return {"score": _linear(t, _params.good_s, _params.bad_s), "detail": "%s 차단 %s (기준 %d분 이내)" % [pw.panel_text, _t(pw.off_tick), int(_params.good_s / 60)]}


## 붕괴 징후 후 철수 (SOP 205-3.5, 214-2.5): 징후가 없으면 해당 없음
func _check_collapse() -> Dictionary:
	var first := sim.collapse.first_sign_tick()
	if first < 0:
		return {}
	for e in sim.events.of_type("ff_down"):
		if e.reason == "붕괴":
			return {"score": 0.0, "detail": "붕괴 징후(%s) 뒤 철수하지 않아 대원이 붕괴에 휘말림" % _t(first)}
	var start: int = first / SimRecorder.EVERY_TICKS
	var rec := sim.recorder
	for i in range(start, rec.seconds()):
		if rec.indoor[i] == 0:
			var dur := float(i - start)
			return {"score": _linear(dur, _params.good_s, _params.bad_s), "detail": "붕괴 징후(%s) 후 %d초 만에 내부 대원 철수" % [_t(first), roundi(dur)]}
	return {"score": 0.0, "detail": "붕괴 징후(%s) 후에도 건물 안에 대원이 남음" % _t(first)}


func _check_water_damage() -> Dictionary:
	var total := 0.0
	for c in sim.fire.comps:
		total += c.water_damage_l
	return {"score": _linear(total, _params.good_l, _params.bad_l), "detail": "수손 물량 약 %dL (기준 %dL 이하)" % [roundi(total), int(_params.good_l)]}


func _check_extinguish() -> Dictionary:
	var rec := sim.recorder
	if rec.seconds() == 0:
		return {}
	if rec.burning[rec.seconds() - 1] > 0 or sim.fire.grid.burning.size() > 0:
		return {"score": 0.0, "detail": "활동 종료 때 아직 연소 중 (완진 못함)"}
	var last := -1
	for i in rec.seconds():
		if rec.burning[i] > 0:
			last = i
	var t := float(last + 1)
	return {"score": _linear(t, _params.good_s, _params.bad_s), "detail": "완진 %s (기준 %d분)" % [_t(roundi(t / SimClock.TICK_DT)), int(_params.good_s / 60)]}


## 잔화정리 순서: 위층에서 아래층으로 (화재1 261쪽). 두 층 이상 정리했을 때만
func _check_overhaul_order() -> Dictionary:
	var order := sim.rekindle.overhaul_order
	var levels := {}
	for o in order:
		levels[int(o.level)] = true
	if levels.size() < 2:
		return {}
	var wrong := 0
	for k in range(1, order.size()):
		if int(order[k].level) > int(order[k - 1].level):
			wrong += 1
	return {"score": 1.0 - float(wrong) / (order.size() - 1),
		"detail": "잔화정리 %d곳, 아래층을 먼저 하고 위층으로 올라간 경우 %d번" % [order.size(), wrong]}


func _check_overhaul() -> Dictionary:
	var rk := sim.rekindle
	if rk.embers_created == 0:
		return {}
	var left := rk.embers.size()
	if rk.rekindles > 0:
		return {"score": 0.0, "detail": "재발화 %d건 — 숨은 불씨를 정리하지 못함" % rk.rekindles}
	var score := float(rk.embers_cleared) / (rk.embers_cleared + left) if rk.embers_cleared + left > 0 else 1.0
	return {"score": score, "detail": "숨은 불씨 %d곳 중 잔불정리로 %d곳 제거, 종료 때 %d곳 남음" % [rk.embers_created, rk.embers_cleared, left]}


func _check_rit() -> Dictionary:
	var first := _first_entry_tick()
	if first < 0:
		return {}
	var assigned := -1
	for r in sim.command.safety.role_log:
		if r.role == SafetySystem.Role.RIT:
			assigned = r.tick
			break
	if assigned < 0:
		return {"score": 0.0, "detail": "RIT를 편성하지 않음 (첫 진입 %s)" % _t(first)}
	if assigned <= first:
		return {"score": 1.0, "detail": "첫 진입(%s) 전 %s에 RIT 편성" % [_t(first), _t(assigned)]}
	var late := (assigned - first) * SimClock.TICK_DT
	return {"score": 0.6 if late <= float(_params.late_s) else 0.3, "detail": "첫 진입(%s) 뒤 %d초 지나 RIT 편성 (%s)" % [_t(first), roundi(late), _t(assigned)]}


func _check_emergency() -> Dictionary:
	var safety := sim.command.safety
	if safety.mayday_log.is_empty() and safety.evacuation_log.is_empty():
		return {}
	var scores: Array[float] = []
	var parts: PackedStringArray = []
	for m in safety.mayday_log:
		var t0: int = m.tick
		var resp := -1
		for c in sim.command_log.entries:
			if c is EquipmentCommand and c.action == "rescue_ff" and c.tick >= t0:
				resp = c.tick
				break
		for d in safety.rit_deploy_log:
			if d.tick >= t0 and (resp < 0 or d.tick < resp):
				resp = d.tick
		if resp < 0:
			scores.append(0.0)
			parts.append("%s 긴급탈출 선언 — 구출 투입 없음" % _t(t0))
		else:
			var dt := (resp - t0) * SimClock.TICK_DT
			scores.append(_linear(dt, _params.rescue_good_s, _params.rescue_bad_s))
			parts.append("%s 긴급탈출 선언 — %d초 뒤 구출 투입" % [_t(t0), roundi(dt)])
	for t0 in safety.evacuation_log:
		var par := -1
		for p in safety.par_log:
			if p.tick >= t0:
				par = p.tick
				break
		if par < 0:
			scores.append(0.0)
			parts.append("%s 긴급탈출 지시 — 인원점검 없음" % _t(t0))
		else:
			var dt := (par - t0) * SimClock.TICK_DT
			scores.append(_linear(dt, _params.par_good_s, _params.par_bad_s))
			parts.append("%s 긴급탈출 지시 — %d초 뒤 인원점검" % [_t(t0), roundi(dt)])
	var sum := 0.0
	for x in scores:
		sum += x
	return {"score": sum / scores.size(), "detail": "; ".join(parts)}


func _check_officer() -> Dictionary:
	var first := _first_entry_tick()
	if first < 0:
		return {}
	for r in sim.command.safety.role_log:
		if r.role == SafetySystem.Role.OFFICER:
			if r.tick <= first:
				return {"score": 1.0, "detail": "첫 진입 전 %s에 현장안전담당 지정" % _t(r.tick)}
			return {"score": 0.5, "detail": "첫 진입(%s) 뒤 %s에 현장안전담당 지정" % [_t(first), _t(r.tick)]}
	return {"score": 0.0, "detail": "현장안전담당을 지정하지 않음"}


## 진입 통제 (SOP 102-4.1, P10-2): 진입 허가 요청마다 고른 답(허가·대기·금지)이 그때 상황의 정답과 맞는가.
## 직접 내린 진입 명령(예전 방식)은 특수현상 징후(⑧)가 있었으면 틀린 것으로 본다
const ENTRY_ANSWER_NAMES := {"grant": "허가", "wait": "대기", "deny": "금지", "": "진입 명령"}
## 정답과 다른 답의 점수 (지나치게 조심한 쪽은 절반)
const ENTRY_PARTIAL := {"grant:wait": 0.5, "wait:deny": 0.5, "deny:wait": 0.5}


func _check_entry_judgment() -> Dictionary:
	var checks := sim.command.entry_checks
	if checks.is_empty():
		return {}
	var total := 0.0
	var parts: PackedStringArray = []
	for c in checks:
		var answer := str(c.get("answer", ""))
		var verdict := str(c.get("verdict", ""))
		if answer == "" or verdict == "":
			var sign := false
			for x: String in c.factors:
				if x.begins_with("⑧"):
					sign = true
			total += 0.0 if sign else 1.0
			var f: PackedStringArray = c.factors
			parts.append("%s %s %s%s" % [_t(c.tick), c.squad, ENTRY_ANSWER_NAMES.get(answer, answer),
				" — " + " · ".join(f) if not f.is_empty() else " — 해당 요소 없음"])
			continue
		var s := 1.0 if answer == verdict else float(ENTRY_PARTIAL.get("%s:%s" % [verdict, answer], 0.0))
		total += s
		var judged := "맞음" if s >= 1.0 else "정답: " + str(ENTRY_ANSWER_NAMES[verdict])
		parts.append("%s %s 진입 요청 → %s (%s — %s)" % [_t(c.tick), c.squad, ENTRY_ANSWER_NAMES[answer], judged, str(c.get("reason", ""))])
	return {"score": total / float(checks.size()), "detail": "; ".join(parts)}


func _check_water_supply() -> Dictionary:
	var squads := sim.units.squads
	if squads.is_empty() or sim.building.hydrants.is_empty():
		return {}
	var tanker: Vehicle = null
	for v in sim.units.vehicles_of_squad(0):
		if v.transfer_lpm > 0.0:
			tanker = v
	if tanker == null:
		return {}
	var name := tanker.display_name(squads[0].name)
	var supply := -1
	var hydrant := -1
	for e in sim.events.of_type("supply_connected"):
		if e.vehicle == name and supply < 0:
			supply = e.tick
	for e in sim.events.of_type("hydrant_connected"):
		if e.vehicle == name and hydrant < 0:
			hydrant = e.tick
	var a := _linear(supply * SimClock.TICK_DT, _params.good_s, _params.bad_s) if supply >= 0 else 0.0
	var b := _linear(hydrant * SimClock.TICK_DT, _params.good_s, _params.bad_s) if hydrant >= 0 else 0.0
	if sim.water.hydrants_out.size() >= sim.building.hydrants.size():
		return {"score": a, "detail": "%s — 펌프차 급수 %s (소화전 고장 — 점령 판정 제외)" % [name, _t(supply) if supply >= 0 else "안 함"]}
	return {"score": (a + b) / 2.0, "detail": "%s — 펌프차 급수 %s, 소화전 점령 %s (기준 %d분 안)" % [
		name, _t(supply) if supply >= 0 else "안 함", _t(hydrant) if hydrant >= 0 else "안 함", int(_params.good_s / 60)]}


func _check_watch() -> Dictionary:
	var rk := sim.rekindle
	var out := sim.fire.grid.burning.size() == 0
	if not out:
		return {}
	var w := sim.command.watch
	if w != "":
		return {"score": 1.0, "detail": "재발화 감시: %s" % w}
	if rk.embers.is_empty():
		return {"score": 0.5, "detail": "감시를 지정하지 않음 (남은 불씨는 없음)"}
	return {"score": 0.0, "detail": "불씨 %d곳이 남았는데 감시를 지정하지 않음" % rk.embers.size()}


func _check_par_end() -> Dictionary:
	if _first_entry_tick() < 0:
		return {}
	var rec := sim.recorder
	var last_inside := -1
	for i in rec.seconds():
		if rec.indoor[i] > 0:
			last_inside = i
	var last_tick := (last_inside + 1) * SimRecorder.EVERY_TICKS
	var pars := sim.command.safety.par_log
	if pars.is_empty():
		return {"score": 0.0, "detail": "인원점검을 하지 않음"}
	var final: Dictionary = pars[-1]
	if last_inside >= rec.seconds() - 1:
		return {"score": 0.2, "detail": "종료 때 아직 건물 안에 대원이 있음 (마지막 인원점검 %s)" % _t(final.tick)}
	if final.tick >= last_tick:
		return {"score": 1.0, "detail": "대원이 모두 나온 뒤 %s 인원점검%s" % [_t(final.tick), "" if final.missing == 0 else " (미확인 %d명)" % final.missing]}
	return {"score": 0.4, "detail": "마지막 인원점검(%s)이 대원이 모두 나오기(%s) 전" % [_t(final.tick), _t(last_tick)]}


func _check_declare_time() -> Dictionary:
	var cmd := sim.command
	if not cmd.declared():
		return {"score": 0.0, "detail": "지휘권을 선언하지 않음"}
	var t := cmd.command_tick * SimClock.TICK_DT
	return {"score": _linear(t, _params.good_s, _params.bad_s), "detail": "지휘권 선언 %s (기준 %d분 안)" % [_t(cmd.command_tick), int(_params.good_s / 60)]}


func _check_report_accuracy() -> Dictionary:
	var cmd := sim.command
	if cmd.report.is_empty():
		return {"score": 0.0, "detail": "최초 상황보고를 하지 않음"}
	var correct := 0
	var scored := 0
	var wrong: PackedStringArray = []
	for it: Dictionary in cmd.report.items:
		if not it.scored or it.name == "전략":
			continue
		scored += 1
		if it.correct:
			correct += 1
		else:
			wrong.append("%s: '%s' → 확인 가능했던 사실 '%s'" % [it.name, it.answer, it.truth])
	var detail := "%d/%d 항목 일치" % [correct, scored]
	if not wrong.is_empty():
		detail += " — " + "; ".join(wrong)
	return {"score": float(correct) / scored if scored > 0 else 0.0, "detail": detail}


func _check_strategy_fit() -> Dictionary:
	var cmd := sim.command
	if cmd.report.is_empty():
		return {"score": 0.0, "detail": "전략을 선언하지 않음"}
	for it: Dictionary in cmd.report.items:
		if it.name == "전략":
			return {"score": 1.0 if it.correct else 0.0, "detail": "선언한 전략 '%s', 그때 상황에 맞는 전략 '%s'" % [it.answer, it.truth]}
	return {}


func _check_survey() -> Dictionary:
	var survey := sim.command.survey
	var total := survey.face_keys().size()
	var seen := survey.faces_seen.size()
	var score := 0.6 * seen / maxf(1.0, total)
	var known := survey.known_hazards()
	var reported: Array[String] = []
	if not sim.command.report.is_empty():
		for it: Dictionary in sim.command.report.items:
			if it.name == "위험 요소":
				for h in str(it.answer).split(", "):
					reported.append(h)
	for u in sim.command.report_updates:
		for it: Dictionary in u.items:
			if it.name == "위험 요소":
				for h in str(it.answer).split(", "):
					reported.append(h)
	var missing: PackedStringArray = []
	for h in known:
		if not h in reported:
			missing.append(h)
	if known.is_empty():
		score += 0.4 * seen / maxf(1.0, total)
	elif missing.is_empty():
		score += 0.4
	var detail := "확인한 면 %d/%d" % [seen, total]
	if not known.is_empty():
		detail += " · 확인한 위험 요소 %s %s" % [", ".join(PackedStringArray(known)), "보고함" if missing.is_empty() else "보고 안 함 (보완 보고 필요)"]
	return {"score": score, "detail": detail}


func _check_witness_check() -> Dictionary:
	var misleading: PackedStringArray = []
	for w in sim.command.survey.witnesses:
		for q: String in w.asked:
			var st: Dictionary = w.statements[q]
			if not bool(st.get("reliable", true)):
				misleading.append("%s: \"%s\"" % [w.label(), st.get("text", "")])
	if misleading.is_empty():
		return {}
	var all_found := true
	for v in sim.rescue.victims:
		if not v.discovered:
			all_found = false
	return {"score": 1.0 if all_found else 0.0, "detail": "틀린 진술을 들음 — %s. %s" % [
		"; ".join(misleading), "그래도 구조대상자를 모두 찾음" if all_found else "찾지 못한 구조대상자가 남음"]}


func _check_span() -> Dictionary:
	var rec := sim.recorder
	var ideal := sim.command.org.span_ideal
	var over := 0
	var peak := 0
	for i in rec.seconds():
		peak = maxi(peak, rec.direct[i])
		if rec.direct[i] > ideal:
			over += 1
	if peak <= ideal:
		return {}
	return {"score": _linear(over, _params.good_s, _params.bad_s), "detail": "직접 지휘가 적정(%d)을 넘은 시간 %d초, 최대 %d" % [ideal, over, peak]}


# --- 디브리핑 자료 ---

## ① 무엇을 계획했나
func _plan(cfg: Dictionary) -> Dictionary:
	var cmd := sim.command
	var items: Array = []
	if not cmd.report.is_empty():
		for it: Dictionary in cmd.report.items:
			items.append({"no": it.no, "name": it.name, "answer": it.answer, "truth": it.truth, "scored": it.scored, "correct": it.correct})
	var org: PackedStringArray = []
	for e in sim.events.of_type("division_set"):
		org.append("%s %s 단위대 (지휘 %s, 소속 %s)" % [_t(e.tick), e.division, e.supervisor, e.squads])
	var strategies: PackedStringArray = []
	for e in sim.events.of_type("strategy_set"):
		strategies.append("%s %s" % [_t(e.tick), e.strategy])
	return {
		"objectives": cfg.get("objectives", []),
		"end_state": str(cfg.get("end_state", "")),
		"declared": "%s (%s 전략)" % [_t(cmd.command_tick), CommandSystem.STRATEGY_NAMES[cmd.report.get("strategy_answer", 0)]] if cmd.declared() else "선언하지 않음",
		"report_items": items,
		"strategy_changes": Array(strategies),
		"organization": Array(org),
		"support": "%s %s" % [_t(cmd.resources.support_tick), cmd.resources.support_level] if cmd.resources.support_level != "" else "요청하지 않음",
	}


## ② 실제로 무슨 일이: 주요 사건
func _timeline() -> Array:
	var out: Array = []
	for e in sim.events.entries:
		if e.type in TIMELINE_TYPES:
			out.append(SimEventLog.describe(e))
	return out


## 주요 의사결정과 그때 알던 정보 (SOP 111-2.2)
## 질문 카드 판단 해설 (기획안 8-1 ②): 내 선택·등급·SOP·해설
func _card_lines() -> Array:
	var out: Array = []
	for e in sim.cards.log:
		var result := str(e.get("result", ""))
		var what := "미응답 (지시 대기)" if result == "timeout" else "출동 중 정하지 않음" if result == "unprepared" else ("대기 중 밀림" if result == "overflow" else str(e.get("option", "")))
		var grade := "출동 중 준비" if result == "preordered" else (str(e.get("grade", "")) if str(e.get("grade", "")) != "" else "—")
		if result == "delegated":
			grade = "단위지휘관 대리"
		elif result == "crew_auto":
			grade = "대원 판단 (SOP대로)"
		out.append("%s [%s] %s → %s (%s) — %s" % [_t(int(e.get("asked_tick", 0))), grade, e.get("title", ""), what, e.get("sop", ""), e.get("debrief", "")])
	return out


## 도면과 구조 정보 (기획안 9-1, R8): 언제 어디서 얻었는가, 도면과 실제가 다른 곳을 확인했는가
func _intel_lines() -> Array:
	var out: Array = []
	var pl := sim.plan
	if pl == null or (pl.office.is_empty() and not pl.known and pl.diffs.is_empty()):
		return out
	if pl.known:
		out.append("%s 도면 확보 — %s%s" % [_t(pl.acquired_tick), pl.source,
			" · 수신반 화재 신호 %s" % pl.panel_floors if pl.panel_floors != "" else ""])
	elif not pl.office.is_empty():
		out.append("도면 없이 진행 — %s에 조를 보내면 평면도와 수신반 발화층을 얻을 수 있었다 (SOP 235)" % pl.office.name)
	for i in pl.diffs.size():
		var d: Dictionary = pl.diffs[i]
		out.append("%s · %s %s" % ["대원이 확인함" if i in pl.found_diffs else "확인 못 함", sim.building.floor_name(int(d.level)), d.note])
	return out


func _decisions() -> Array:
	var out: Array = []
	for d in sim.command.decisions:
		out.append({"time": _t(d.tick), "decision": d.decision, "context": d.context})
	return out


func _first_entry_tick() -> int:
	var e := sim.events.of_type("crew_entered")
	return int(e[0].tick) if not e.is_empty() else -1


func _timeline_ticks() -> Array:
	var out: Array = []
	for e in sim.events.entries:
		if e.type in TIMELINE_TYPES:
			out.append(e.tick)
	return out


## ② 숨은 정보 공개: 구조대상자 실제 위치·결과, 진술의 진위, 면 정보, 구획별 화재
func _hidden() -> Dictionary:
	var victims: Array = []
	for v in sim.rescue.victims:
		var room := sim.fire.compartment_at(v.level, floori(v.pos.x), floori(v.pos.y))
		victims.append("%s — 실제 위치 %s · %s%s" % [v.label(), room.display_name() if room else "?",
			"발견 %s · " % _t(v.discovered_tick) if v.discovered else "", _victim_outcome(v)])
	var statements: Array = []
	for w in sim.command.survey.witnesses:
		for q: String in w.statements:
			var st: Dictionary = w.statements[q]
			var heard := w.asked.has(q)
			statements.append("%s %s: \"%s\" — %s%s" % [w.label(), "(들음)" if heard else "(묻지 않음)", st.get("text", ""),
				"사실" if bool(st.get("reliable", true)) else "틀림", " (%s)" % st.note if st.has("note") else ""])
	var rooms: Array = []
	for c in sim.fire.comps:
		if c.ever_burned:
			rooms.append("%s — %s%s" % [c.display_name(), c.stage_name(), ", 플래시오버 %s" % _t(c.flashover_tick) if c.flashed else ""])
	var faces: Array = []
	for info: Dictionary in sim.scenario.get("site", {}).get("faces", []):
		var key := str(info.get("face", ""))
		faces.append("%s면: %s — %s" % [key, info.get("text", ""), "확인함" if sim.command.survey.face_seen(key) else "확인 못함"])
	return {"victims": victims, "statements": statements, "fire_rooms": rooms, "faces": faces}


## ④ 잘한 점: 기준 이상인 규칙. 없으면 가장 나은 규칙 하나 (SOP 113-3.1 칭찬 필수)
func _strengths(results: Array[Dictionary]) -> Array:
	var good := results.filter(func(r: Dictionary) -> bool: return r.applicable and r.score >= STRENGTH_MIN)
	if good.is_empty():
		var best: Dictionary = {}
		for r in results:
			if r.applicable and (best.is_empty() or r.score > best.score):
				best = r
		if not best.is_empty():
			good = [best]
	var out: Array = []
	for r: Dictionary in good.slice(0, MAX_STRENGTHS):
		out.append({"sop": r.sop, "title": r.title, "detail": r.detail})
	return out


## ④ 고칠 점: 점수가 낮은 규칙부터 (고칠 수 있는 항목, 조항과 다음 행동)
func _weaknesses(results: Array[Dictionary]) -> Array:
	var bad := results.filter(func(r: Dictionary) -> bool: return r.applicable and r.score < WEAKNESS_MAX)
	bad.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a.violated and not b.violated) or (a.violated == b.violated and a.score < b.score))
	var out: Array = []
	for r: Dictionary in bad.slice(0, MAX_WEAKNESSES):
		out.append({"sop": r.sop, "title": r.title, "detail": r.detail, "advice": r.advice})
	return out


# --- 도움 ---

func _origin_room() -> Compartment:
	var ign := sim.events.of_type("ignition")
	if ign.is_empty():
		return null
	for c in sim.fire.comps:
		if c.display_name() == ign[0].room:
			return c
	return null


## 진입 우선순위 범주 (SOP 202-3.1.2): 0 화점실, 1 인근실, 2 연소층, 3 화점직상층, 4 화점상층, 5 화점하층
func _category(c: Compartment, origin: Compartment) -> int:
	if c == origin:
		return 0
	if c.level == origin.level:
		for oi in c.openings:
			var o := sim.fire.openings[oi]
			if o.kind == Opening.Kind.DOOR and (o.room_a == origin.index or o.room_b == origin.index):
				return 1
		return 2
	if c.level == origin.level + 1:
		return 3
	return 4 if c.level > origin.level else 5


static func _category_name(cat: int) -> String:
	return ["화점실", "인근실", "연소층", "직상층", "상층", "하층"][cat]


func _victim_outcome(v: Victim) -> String:
	match v.state:
		Victim.State.RESCUED:
			var p := sim.ems.patient_of(v.id)
			var ems_text := ""
			if p:
				ems_text = " · %s · %s" % [sim.ems.triage_name(p), EmsSystem.STAGE_NAMES[p.stage]]
			return "%s 구조 (%s)%s" % [_t(v.rescued_tick), Victim.STATE_NAMES[v.state_at_rescue], ems_text]
		Victim.State.DEAD:
			return "사망"
	return "발견했지만 구조 못함" if v.discovered else "발견 못함"


static func _linear(value: float, good: float, bad: float) -> float:
	if value <= good:
		return 1.0
	if value >= bad:
		return 0.0
	return 1.0 - (value - good) / (bad - good)


static func _t(tick: int) -> String:
	if tick < 0:
		return "--:--"
	var s := int(tick * SimClock.TICK_DT)
	return "%02d:%02d" % [floori(s / 60.0), s % 60]


func _sum_comps(field: String) -> float:
	var total := 0.0
	for c in sim.fire.comps:
		total += float(c.get(field))
	return total
