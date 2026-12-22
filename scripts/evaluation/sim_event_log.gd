class_name SimEventLog
extends RefCounted
## 시뮬레이션에서 일어난 사건의 기록 (예: 거실 플래시오버, 방1 창 파손).
## 디브리핑 타임라인과 평가의 원재료가 된다.

var entries: Array[Dictionary] = []


func add(tick: int, type: String, data: Dictionary = {}) -> void:
	var entry := data.duplicate()
	entry["tick"] = tick
	entry["time_s"] = tick * SimClock.TICK_DT
	entry["type"] = type
	entries.append(entry)


func of_type(type: String) -> Array[Dictionary]:
	return entries.filter(func(e: Dictionary) -> bool: return e.type == type)


## 사건을 한 줄 문장으로 (예: "06:02 플래시오버 — 1층 거실 (597℃)")
static func describe(e: Dictionary) -> String:
	var t := int(e.time_s)
	return "%02d:%02d  %s" % [floori(t / 60.0), t % 60, describe_text(e)]


## 시각 없이 사건 내용만 (무전 보고 본문 등)
static func describe_text(e: Dictionary) -> String:
	var text := ""
	match e.type:
		"ignition":
			text = "발화 — %s (%s)" % [e.room, e.material]
		"stage":
			text = "%s  %s → %s" % [e.room, e.from, e.to]
		"flashover":
			text = "플래시오버 — %s (%d℃)" % [e.room, int(e.temp_c)]
		"window_broken":
			text = "유리창 파손 — %s" % e.room
		"smoke":
			text = "연기 유입 — %s" % e.room
		"door_opened":
			text = "문 개방 — %s" % e.get("room", "")
		"door_closed":
			text = "문 폐쇄 — %s" % e.get("room", "")
		"door_forced":
			text = "잠긴 문 파괴 (강제 개방) — %s" % e.room
		"door_cannot_close":
			text = "문을 닫을 수 없음 (파괴됨·통로에 사람) — %s" % e.crew
		"door_unreachable":
			text = "문 앞으로 갈 수 없음 — %s" % e.crew
		"crew_trapped":
			text = "퇴로 차단 — 열기로 나가는 길이 막힘, %s %s 식은 곳에서 대기, 엄호 방수·구조 요청 — %s" % [e.floor, e.room, e.crew]
		"hose_left_heat":
			text = "열기로 호스 회수 중단 — 수관을 놓아 두고 식은 곳으로 물러남 — %s" % e.crew
		"withdraw_resume":
			text = "퇴로 확보, 철수 재개 — %s" % e.crew
		"hose_abandoned":
			text = "관창으로 가지 못함 — 수관을 놓아 둔다 — %s" % e.crew
		"door_close_failed":
			text = "화재실 문을 닫지 못함 — 하던 임무를 잇는다 — %s" % e.crew
		"nozzle_dropped":
			text = "관창을 놓고 이탈 (%s) — %s" % [e.level, e.crew]
		"hose_recover":
			text = "관창 놓고 호스 회수하며 철수 — %s" % e.crew
		"hose_recovered":
			text = "호스 회수 완료 — %s" % e.crew
		"nozzle_return":
			text = "호스 따라 관창으로 이동 — %s" % e.crew
		"nozzle_picked_up":
			text = "관창 다시 잡음 — %s" % e.crew
		"hose_takeover":
			text = "%s이(가) 놓고 간 관창 인수 (%s) — %s" % [e.from, e.level, e.crew] if str(e.get("from", "")) != "" else "놓인 관창 인수 (%s) — %s" % [e.level, e.crew]
		"air_swap_out":
			text = "공기호흡기 교체 — 관창 놓고 호스 따라 탈출 — %s" % e.crew
		"air_refill_go":
			text = "공기 부족 — 공기호흡기 교체하러 %s로 — %s" % [e.get("where", "차"), e.crew]
		"air_swap_done":
			text = "공기호흡기 교체 완료, %s — %s" % [e.text, e.crew]
		"hose_fetch_cancel":
			text = "호스 연장 취소 (다른 지시) — %s" % e.crew
		"door_stack":
			text = "%s 문 개방 중, 문 옆 대기 (%s) — %s" % [e.worker, e.room, e.crew]
		"heat_blocked":
			text = "열기가 강해 더 접근할 수 없음 — %s" % e.crew
		"heat_retreat":
			text = "열기로 후퇴 — %s" % e.crew
		"heat_stress_retreat":
			text = "열 스트레스 높음 — 식힐 곳으로 물러남 — %s" % e.crew
		"heat_stress_high":
			text = "열 스트레스 높음 — 교대·후퇴 필요 — %s" % e.crew
		"air_alarm":
			text = "공기호흡기 경보 (%s — 탈출 압력) — %s" % [Firefighter.bar_text(Firefighter.alarm_ratio), e.crew]
		"scba_swapped":
			text = "공기호흡기 교체 — %s" % e.crew
		"ff_down":
			text = "대원 행동 불능 (%s) — %s" % [e.reason, e.crew]
		"below_checked":
			text = "직하층 확인 — %s (%s)" % [e.text, e.crew]
		"estimate_differs":
			text = "%s 구조가 다릅니다 — %s (직하층 %s와 다름, %s)" % [e.unit, e.actual, e.from, e.crew]
		"flow_short":
			text = "수량이 부족합니다 — %s (필요 %dL/분, 지금 %dL/분) %s" % [e.room, e.required, e.applied, e.crew]
		"tank_low":
			text = "%s 물탱크 %d%% 남음 — 급수 필요 (%s)" % [e.vehicle, e.percent, e.crew]
		"steam_mix":
			text = "수증기로 열기가 내려옵니다 — %s, 배기구 없이 분무 (%s)" % [e.room, e.crew]
		"firebrand_ignition":
			text = "비화 — 불티가 %s에 옮겨 붙음 (풍속 %.0fm/s)" % [e.target, e.wind_mps]
		"work_start":
			text = "%s %s 시작 — 약 %d초 (%d인, 호스 %d본) %s" % [e.vehicle, e.work, e.seconds, e.people, e.lengths, e.driver]
		"hose_resupply":
			text = "호스가 모자랍니다 — 차량에서 더 가져옵니다 (%s, %d본째)" % [e.crew, e.lengths]
		"hose_charged":
			text = "수관 충수 완료 (%d본 약 %dm) — %s" % [e.lengths, e.meters, e.crew]
		"door_check_seen":
			text = "%s 현관문에 도어체크가 걸려 있습니다 — 안에 사람이 있을 수 있습니다 (%s)" % [e.unit, e.crew]
		"victim_found":
			text = "요구조자 발견 (%s) — %s, %s, %s" % [e.how, e.who, e.room, e.state]
		"victim_heard":
			text = "%s: %s 쪽에서 사람 소리 — 위치 확인 안 됨, 검색 필요" % [e.crew, e.room]
		"victim_state":
			text = "요구조자 상태 악화 — %s: %s" % [e.who, e.state]
		"victim_rescued":
			text = "구조 완료 — %s (%s)" % [e.who, e.state]
		"victim_recovered":
			text = "요구조자 수습 (사망) — %s" % e.who
		"ff_rescued":
			text = "대원 구출 완료 — %s" % e.who
		"rescue_pickup":
			text = "구조 대상 확보, 이송 중 — %s → %s" % [e.crew, e.who]
		"rescue_hose_crew":
			text = "수관 담당 조는 구조할 수 없음 — 다른 조를 투입하세요 (%s)" % e.crew
		"exit_blocked":
			text = "나갈 길이 없음 (외부 문 개방 필요) — %s" % e.crew
		"search_start":
			text = "인명검색 시작 — %s: %s" % [e.crew, e.room]
		"search_done":
			text = "검색 완료 — %s%s%s (%s)" % [e.room, " · 교차탐색" if bool(e.get("cross", false)) else "",
				" · 일부 미검색(길 막힘)" if bool(e.get("partial", false)) else "", e.crew]
		"search_partial":
			text = "%s — %s" % [e.text, e.crew]
		"rollover_sign":
			text = "롤오버 징후 (천장 화염, 플래시오버 임박) — %s" % e.room
		"flameover_sign":
			text = "%s 벽면 그을음·열기 — 플래임오버 우려 (%s)" % [e.room, e.crew]
		"flameover":
			text = "플래임오버 — %s 벽·바닥 표면으로 화염 급속 확산%s" % [e.room, " · 안에 %s" % e.crews if str(e.get("crews", "")) != "" else ""]
		"backdraft_sign":
			text = "백드래프트 징후 (문틈 검은 연기·휘파람 소리·문 뜨거움) — %s" % e.room
		"backdraft":
			text = "백드래프트 발생 — %s" % e.room
		"fgi_warning":
			text = "350℃ 이상 — 즉시 대피 (%s)" % e.room
		"window_vented":
			text = "창 파괴 (배연) — %s" % e.room
		"hydrant_connected":
			text = "소화전 점령 — %s%s" % [e.vehicle, _driver(e)]
		"hydrant_disconnected":
			text = "소화전 연결 해제 — %s" % e.vehicle
		"supply_connected":
			text = "급수 연결 — %s → %s%s" % [e.vehicle, e.to, _driver(e)]
		"hose_fetch":
			text = "수관 가지러 감 — %s (%s 후면)" % [e.crew, e.vehicle]
		"hose_laid":
			text = "수관 연장 — %s (%s)" % [e.crew, e.vehicle]
		"hose_too_short":
			text = "수관 길이 부족 — %s" % e.crew
		"hose_limit":
			text = "수관 길이 한계 — %s" % e.crew
		"tank_empty":
			text = "탱크 물 소진 — %s" % e.vehicle
		"nozzle_weak":
			text = "수압이 약합니다 — 물이 %d%%만 나옵니다 (%s)" % [e.percent, e.crew]
		"nozzle_dry":
			text = "관창 물이 안 나옵니다 — 급수 확인 바랍니다 (%s)" % e.crew
		"monitor_dry":
			text = "방수포 물이 떨어졌습니다 — %s (%s)" % [e.vehicle, e.crew]
		"vehicle_locked":
			text = "방수 중인 수관이 연결되어 차를 옮길 수 없음 — 수관을 먼저 거둬야 함 — %s%s" % [e.vehicle, _driver(e)]
		"ff_located":
			text = "쓰러진 대원 발견 — %s (%s, %s, 쓰러진 뒤 %d초)" % [e.who, e.how, e.room, int(e.seconds)]
		"ff_seek":
			text = "쓰러진 대원 찾으러 감 — %s → %s (마지막 무전 위치부터 %d곳)" % [e.crew, e.who, int(e.spots)]
		"ff_not_found":
			text = "쓰러진 대원을 찾지 못함 — %s (찾아갈 곳을 다 봄, 다시 지시 필요) → %s" % [e.crew, e.who]
		"hydrant_full":
			text = "소화전 점령 못 함: 이 소화전에는 이미 수관 %d개가 붙어 있음 — 다른 소화전으로 — %s%s" % [int(e.max), e.vehicle, _driver(e)]
		"hydrant_too_far":
			text = "소화전 점령 못 함: 약 %dm — 실린 수관 %d본으로 %d본 모자람 (차를 옮기려면 땅 우클릭) — %s%s" % [int(e.dist_m), int(e.have), int(e.short), e.vehicle, _driver(e)]
		"supply_too_far":
			text = "급수 연결 못 함: %s까지 약 %dm — 실린 수관 %d본으로 %d본 모자람 (차를 옮기려면 땅 우클릭) — %s%s" % [e.to, int(e.dist_m), int(e.have), int(e.short), e.vehicle, _driver(e)]
		"vehicle_moved_cut":
			text = "차량 이동으로 급수 끊김 (%s) — %s%s" % [e.links, e.vehicle, _driver(e)]
		"vehicle_blocked":
			text = "차량 이동 불가 (차도·다른 차량) — %s%s" % [e.vehicle, _driver(e)]
		"spray_start":
			text = "방수 시작 — %s (%s)" % [e.crew, e.pattern]
		"spray_stop":
			text = "방수 중지 — %s" % e.crew
		"spray_unreachable":
			text = "방수 위치 없음 (물줄기가 닿는 곳에 갈 수 없음) — %s" % e.crew
		"exterior_post", "exterior_cycle":
			text = "%s — %s" % [e.text, e.crew]
		"radio":
			var channel := str(e.get("channel", "지휘망"))
			text = "[무전%s] %s" % ["" if channel == "지휘망" else " " + channel, e.text]
		"command_declared":
			text = "지휘권 선언 (최초 상황보고 %d/%d 항목 일치, %s 전략)" % [e.correct, e.scored, e.strategy]
		"strategy_set":
			text = "전략 전파 — %s" % e.strategy
		"entry_ordered":
			text = "내부 진입 명령 — %s" % e.squad
		"order_span_delay":
			text = "통솔범위 초과(직접 지휘 %d > %d) — 명령 %.0f초 지연. 단위대를 편성하면 없어진다" % [int(e.direct), int(e.ideal), float(e.delay_s)]
		"entry_all":
			text = "동시 진입 허가 — %s" % e.squads
		"entry_approach":
			text = "진입구로 이동 — %s → %s" % [e.crew, e.entry]
		"floor_ask":
			text = "진입 허가 — %s: 올라갈 층을 고르세요" % e.squad
		"stair_ask":
			text = "계단 확인 — %s: %s (어느 계단으로?)" % [e.crew, e.options]
		"stair_picked":
			text = "계단 지정 — %s: %s%s" % [e.crew, e.stair, " (%s)" % e.side if str(e.side) != "" else ""]
		"floor_reached":
			text = "목표 층 도착 — %s" % e.crew
		"floor_unreachable":
			text = "그 층으로 이어진 계단 없음 — %s (%s)" % [e.crew, e.level]
		"entry_rejected":
			text = "진입 명령 불가 (%s) — %s" % [e.reason, e.squad]
		"entry_wait":
			text = "진입 허가 대기 (입구 앞에서 멈춤) — %s" % e.crew
		"entry_request":
			text = "진입 허가 요청 — %s" % e.crew
		"entry_denied":
			text = "진입 금지 — %s 밖에서 대기" % e.squad
		"crew_entered":
			text = "%s 진입 — %s" % [e.floor, e.crew]
		"withdraw":
			var how := {"leave": " (관창 두고)", "recover": " (수관 거두며)"}
			text = "철수%s — %s" % [how.get(str(e.get("hose", "")), ""), e.crew]
		"relieved":
			text = "관창을 넘기고 철수 — %s" % e.crew
		"relief_start":
			text = "관창 교대하러 호스를 따라 이동 (%s, %s 관창) — %s" % [e.level, e.from, e.crew]
		"nozzle_relieved":
			text = "관창 교대 — %s → %s (%s)%s" % [e.from, e.crew, e.level, ", 방수 끊김 없음" if bool(e.get("flowing", false)) else ""]
		"relief_failed":
			text = "관창 교대·수관 이어받기 못 함: %s — %s" % [e.reason, e.crew]
		"hose_gap":
			text = "방수 공백 %d초 — 놓인 관창을 다시 잡기까지 (%s) — %s" % [int(e.gap_s), e.level, e.crew]
		"hose_recover_burning":
			text = "화재 진행 중 수관 회수 (%s) — 그 수관으로는 다시 방수할 수 없다 — %s" % [e.level, e.crew]
		"auto_slow":
			text = "자동 감속 (1배속): %s" % e.reason
		"squad_dispatched":
			text = "%s 출동 — %s (약 %d분 뒤 도착)" % [e.reason, e.squads, roundi(e.eta_s / 60.0)]
		"squad_arriving":
			text = "현장 접근 — %s" % e.squad
		"staging_full":
			text = "대기 장소에 자리가 없어 진입로에서 대기 — %s" % e.squad
		"squad_staged":
			if bool(e.get("direct", false)):
				# 2착 안전센터: 대기1단계 없이 현장 도착 (SOP 103-2.1)
				text = "현장 도착 (2착, 인원 %d명, %s) — 임무 주십시오 — %s" % [e.people, e.vehicles, e.squad]
			else:
				text = "대기1단계 장소 도착 (%s, 인원 %d명, %s) — %s" % [e.place, e.people, e.vehicles, e.squad]
			if bool(e.get("undeclared", false)):
				# 지휘권 선언 전 도착 (2025 차이 A10, 용어 '대기1단계': 지휘권 선언 후 대기)
				text += " · 현장지휘관 지휘권 선언 바랍니다"
		"rit_more_needed":
			text = "RIT 투입 — 추가 RIT 를 지정하세요 (SSG 9 3.1.4)"
		"rit_more_assigned":
			text = "추가 RIT 지정 — %s (투입 %d초 뒤)" % [e.crew, e.delay_s]
		"driver_hydrant":
			text = "후착 운전원이 소화전 점령에 나섬 — %s" % e.vehicle
		"relay_connected":
			text = "중계 송수 — %s → %s (분당 %dL)%s" % [e.vehicle, e.to, int(e.get("lpm", 0)), _driver(e)]
		"relay_too_far":
			text = "중계 송수 못 함: 선착 펌프차가 수관 적재 길이보다 멀다 — %s → %s%s" % [e.vehicle, e.to, _driver(e)]
		"squad_committed":
			text = "대기 해제, 현장 투입 — %s" % e.squad
		"order_en_route":
			text = "아직 현장에 도착하지 않아 명령할 수 없음 — %s" % e.squad
		"support_requested":
			text = "지원 요청 — %s" % e.level
		"division_set":
			text = "단위대 지정 — %s (지휘: %s 대장, 소속: %s, %s)" % [e.division, e.supervisor, e.squads, e.channel]
		"division_cleared":
			text = "단위대 해제 — %s" % e.division
		"face_seen":
			text = "%s면 확인 (둘러보기 %d/%d)" % [e.face, e.count, e.total]
		"site_info_found":
			text = ("%s면에서 확인 — %s" % [e.face, e.text]) if e.has("face") else "확인 — %s (%s)" % [e.text, e.get("crew", "")]
		"clue_found":
			text = "물증 — %s" % e.text
		"witness_arrived":
			text = "관계인 도착 — %s" % e.witness
		"statement":
			text = "진술 — %s: \"%s\"" % [e.witness, e.text]
		"ask_too_far":
			text = "관계인에게 질문하려면 지휘관이 가까이 가야 함 — %s" % e.witness
		"ask_cancelled":
			text = "지휘관이 움직여 질문이 끊김 — %s" % e.witness
		"command_post":
			text = "현장지휘소 — 관찰 %s%s · 안전 %s (건물에서 %.1fm) · 동선 %s" % [e.observe, " (%s면)" % e.faces if e.faces != "" else "", e.safety, e.distance_m, e.route]
		"report_updated":
			text = "상황 보완 보고 (%d/%d 항목 일치)" % [e.correct, e.scored]
		"ember_spotted":
			text = "불씨 확인 (열화상) — %s %d곳 — %s" % [e.room, e.count, e.crew]
		"overhaul_start":
			text = "잔불정리 시작 — %s: %s" % [e.crew, e.room]
		"overhaul_done":
			text = "잔불정리 완료 — %s, 불씨 %d곳 제거 — %s" % [e.room, e.embers, e.crew]
		"spray_push":
			text = "%s 방수로 열기·연기가 %s(으)로 밀림%s — %s" % [e.room, e.to, " (배기구로 대부분 빠짐)" if e.vented else " — 문을 닫거나 배연 먼저", e.crew]
		"victim_lowering":
			text = "%s 내려놓는 중 (%s) — %s" % [e.who, e.where, e.crew]
		"rekindle":
			text = "재발화 — %s" % e.room
		"search_skipped":
			text = "%s — %s" % [e.text, e.crew]
		"door_left_open":
			text = "%s 열기로 닫지 못함 — %s" % [e.room, e.crew]
		"watch_start":
			text = "%s 재발화 감시 — 탄 방을 차례로 확인 — %s" % [e.level, e.crew]
		"self_spray":
			text = "%s 가까이 불 — 스스로 방수 실시 — %s" % [e.room, e.crew]
		"self_spray_done":
			text = "가까운 불 진화, 방수 중지 — %s" % e.crew
		"rekindle_found":
			text = "%s 재발화 (화점 재발생) — %s" % [e.room, e.crew]
		"mayday":
			text = "긴급탈출 선언 — %s %s, %s%s" % [e.crew, e.who, e.where, " (무전 응답 없음)" if e.silent else ""]
		"emergency_cleared":
			text = "긴급탈출 상황 해제"
		"evacuation_ordered":
			text = "긴급탈출 지시 전파 — 전 대원 탈출"
		"evacuate":
			text = "긴급탈출 — %s" % e.crew
		"preassign_start":
			text = "미리 정한 임무 시작 — %s (%s)" % [e.crew, {"attack": "화점진압", "search": "인명검색", "office": "방재실 연락", "officer": "현장안전담당"}.get(e.task, e.task)]
		"dispatch_request":
			text = "상황실 요청 — %s" % e.what
		"relay_fire_location":
			text = "관계자 확인: 발화 위치 %s" % e.room
		"reserve_hydrant":
			text = "예비 소방용수로 이동 — %s" % e.vehicle
		"vehicle_arrived":
			text = "%s 현장 도착" % e.vehicle
		"equipment_missing":
			text = "%s 없음 — %s" % [e.item, e.crew]
		"equipment_fetch":
			text = "장비 가지러 %s로 — %s" % [e.vehicle, e.crew]
		"equipment_fetched":
			text = "%s 챙김 — %s" % [e.item, e.crew]
		"entry_route":
			text = "진입구 %s%s — %s" % [e.entry, " (%s)" % e.side if str(e.side) != "" else "", e.crew]
		"nozzle_choice":
			text = "주수 방법 문의 — %s (%s)" % [e.crew, e.room]
		"nozzle_default":
			text = "지시 없어 분무로 방수 시작 — %s" % e.crew
		"nozzle_switch":
			text = "가스층 냉각 → 화점 직사로 전환 — %s (%s)" % [e.crew, e.room]
		"nozzle_3d":
			text = "%s: %s" % [e.crew, e.text]
		"pulse_check":
			text = "%s: %s 문 상부 숏 펄싱 — %s" % [e.crew, e.room, e.reading]
		"three_d_big_room":
			text = "%s: %s 넓음(약 %d㎡) — 3D 주수 효과 낮음, 직사·대량 방수 검토" % [e.crew, e.room, e.area]
		"victim_handover":
			text = "구조자 인계 — %s → %s (%s)" % [e.who, e.where, e.by]
		"rescue_no_point":
			text = "임시의료소 없음 — %s가 %s를 업고 입구에서 대기" % [e.crew, e.who]
		"rescue_need_point":
			text = "내려놓을 곳 지정 필요 — %s가 %s를 업고 대기 (업은 조를 고르고 여기 내려놓기, 또는 임시의료소 지정)" % [e.crew, e.who]
		"put_down_order":
			text = "%s 내려놓을 곳 지시 — %s" % [e.who, e.crew]
		"put_down_rejected":
			text = "내려놓기 안 됨 — %s (%s)" % [e.reason, e.crew]
		"to_medical_order":
			text = "%s 임시의료소로 — %s" % [e.who, e.crew]
		"observe_order":
			text = "%s 곁에서 구조자 관찰 — %s" % [e.who, e.crew]
		"observe_end":
			text = "구조자 관찰 끝 — %s" % e.crew
		"ems_takeover":
			text = "%s가 %s에게서 %s 넘겨받으러 감" % [e.crew, e.from, e.who]
		"dropoff_policy":
			text = "구조자 둘 곳 — %s" % e.policy
		"triage_needed":
			text = "1차 분류 요청 — %s" % e.who
		"triage_auto":
			text = "걸을 수 있음 → 비응급(녹색) — %s" % e.who
		"triage_tagged":
			text = "중증도 분류 %s — %s" % [e.tag, e.who]
		"zone_set":
			text = "%s 지정 — %s" % [e.kind, e.where]
		"zone_rejected":
			text = "%s 지정 안 됨 — %s" % [e.kind, e.reason]
		"zone_warning":
			text = "%s 주의 — %s" % [e.kind, e.reason]
		"triage_post_order":
			text = "%s 설치하러 감 — %s (%s)" % [e.get("name", "분류소"), e.crew, e.where]
		"triage_post_set":
			text = "%s 설치 — %s (%s)" % [e.get("name", "분류소"), e.crew, e.where]
		"ems_on_scene":
			text = ("구급대 현장 도착 — 응급처치·이송 장비 꺼내는 중 (%s)" if bool(e.get("unloading", true)) else "구급대 현장 도착 (%s)") % e.crew
		"ems_ready":
			text = "장비 갖춤 — %s에서 대기 (%s)" % [e.where, e.crew]
		"staging_set":
			text = "자원대기소 %s 지정 — 예비 용기 %d개 올리는 중 (%d초)" % [e.level, int(e.cylinders), int(e.ready_s)]
		"staging_ready":
			text = "자원대기소 %s 준비 — 예비 용기 %d개, 공기호흡기 교체 가능" % [e.level, int(e.cylinders)]
		"staging_empty":
			text = "자원대기소 %s 예비 용기 소진 — 차 옆에서 교체" % e.level
		"medical_chief_set":
			text = "임시의료소장 지정 — %s (분류·처치·이송 지휘, 사상자 현황 보고)" % e.crew
		"medical_status":
			text = "임시의료소장 보고: %s — %s" % [e.text, e.crew]
		"par_no_response":
			text = "인원점검 무응답 — %s (%s)" % [e.crew, e.where]
		"par_done":
			text = "인원점검 — %s" % ("이상 없음" if e.missing == 0 and e.indoor == 0 else "건물 안 %d명, 미확인 %d명" % [e.indoor, e.missing])
		"role_assigned":
			text = "%s — %s" % [e.role, e.crew]
		"squad_split":
			text = "분대 나누기 — %s: 1조 %s / 2조 %s" % [e.squad, e.first, e.second]
		"squad_merged":
			text = "분대 합치기 — %s" % e.squad
		"regroup_rejected":
			text = "%s 불가 (%s) — %s" % [e.what, e.reason, e.squad]
		"solo_sent":
			text = "한 명 보내기 — %s: %s" % [e.crew, e.task]
		"solo_done":
			text = "%s — %s, 분대로 복귀 (%s)" % [e.crew, e.task, e.why]
		"solo_back":
			text = "분대 복귀 — %s%s" % [e.crew, " (%s 전달)" % e.item if str(e.item) != "" else ""]
		"solo_rejected":
			text = "%s 불가 (%s) — %s" % [e.task, e.reason, e.squad]
		"solo_order_rejected":
			text = "%s은(는) 임무 중인 한 명 — 직접 명령할 수 없음 (팀장 둥근 버튼의 '복귀')" % e.crew
		"work_helped":
			text = "%s %s — %s이(가) 도와 둘이서 (남은 시간 절반)" % [e.vehicle, e.work, e.crew]
		"role_reserved":
			text = "%s은 다른 임무를 받지 않음 (SSG 9 1.2.2) — %s" % [e.role, e.crew]
		"rit_deployed":
			text = "RIT 투입 — %s (남은 RIT %d조, 추가 지정 필요 SSG 9 3.1.4)" % [e.crew, e.remaining]
		"officer_warning":
			text = "현장안전담당 경고 — %s %s 공기 %dbar" % [e.crew, e.who, e.air]
		"entry_factors":
			text = "진입 금지 판단 요소 (SOP 102-4.1) — %s: %s" % [e.squad, e.factors]
		"tactical_start":
			text = "%s 시작%s — %s" % [e.action, " (%s)" % e.room if e.has("room") else "", e.crew]
		"tactical_halt":
			text = "%s — %s" % [e.reason, e.crew]
		"loadout":
			text = "출동 준비 — 적재 장비: %s" % (e.items if str(e.items) != "" else "기본 장비만")
		"lifeline_laid":
			text = "라이트라인 설치 %dm — %s" % [int(e.length_m), e.crew]
		"crew_disoriented":
			text = "%s에서 방향감각 상실 — 위치를 모름, 라이트라인·구조 바람 (SOP 217)" % e.room
		"crew_reoriented":
			text = "방향 되찾음 — %s" % e.crew
		"victim_refuge":
			text = "%s 피난안전구역(%s) 도착" % [e.who, e.floor]
		"command_unit_arrived":
			text = "%s 도착 — 지휘권 이양 브리핑 바람 (SOP 112)" % e.unit
		"chief_declared":
			text = "선착대 지휘권 선언 없음 — %s 현장지휘 선언 (SOP 101-1.2.1)" % e.chief
		"command_transferred":
			text = "지휘권 이양 완료 — 지금부터 %s 지휘 (브리핑 정확도 %d%%)" % [e.crew, int(e.accuracy)]
		"card_delegated":
			text = "%s 대리 처리: %s" % [e.by, e.title]
		"elevator_ride":
			text = "비상용승강기 — %s로 (약 %d초)" % [e.floor, int(e.seconds)]
		"elevator_arrived":
			text = "승강기 도착 — %s" % e.floor
		"elevator_far":
			text = "승강장(계단실 옆)으로 먼저 가야 승강기를 탈 수 있다"
		"elevator_too_high":
			text = "%s까지 승강기 운행 — 화재층(%s) 2개층 아래까지만 (SOP 222)" % [e.floor, e.fire_floor]
		"monitor_start":
			text = "방수포 방수 — %s (%s)" % [e.room, e.vehicle]
		"monitor_stop":
			text = "방수포 중지 — %s" % e.vehicle
		"monitor_no_target":
			text = "방수포는 바깥 창·문을 겨눠야 합니다 — %s" % e.vehicle
		"monitor_too_far":
			text = "방수포 사거리 밖 — %s" % e.vehicle
		"monitor_crew_inside":
			text = "진입대원이 있는 %s에 방수포 사용 — 즉시 중지 (SOP 207-1.1)" % e.room
		"ppv_start":
			text = "송풍기 양압배연 시작 — %s 문" % e.room
		"ppv_stop":
			text = "송풍기 정지 — %s" % (e.crew if not e.has("room") else "%s (%s)" % [e.room, e.crew])
		"ppv_no_door":
			text = "송풍기를 놓지 못함 — %s" % str(e.get("reason", "문 앞에 놓아야 합니다"))
		"ppv_carry":
			text = "%s 송풍기 운반 → %s 문 (약 %d초)" % [e.drivers, e.room, int(e.seconds)]
		"ppv_fetch":
			text = "%s 송풍기 가지러 %s로 — %s 문에 설치" % [e.crew, e.vehicle, e.room]
		"ppv_no_exhaust":
			text = "배출구가 없어 연기가 빠지지 않음 — 창을 깨거나 열어 배출구 확보"
		"aerial_deploying":
			text = "%s 전개 시작 — 약 %d초 (%s)" % [e.vehicle, e.seconds, e.driver]
		"aerial_deployed":
			text = "%s 전개 완료" % e.vehicle
		"aerial_stowed":
			text = "%s 붐 접음 (차량 이동)" % e.vehicle
		"aerial_debris":
			text = "%s 낙하물 구역 안 — 전개 보류, 자리를 옮길 것 (SOP 209)" % e.vehicle
		"aerial_out_of_reach":
			text = "%s 닿지 않음 (%s) — %s" % [e.vehicle, e.who, e.reason]
		"aerial_no_target":
			text = "%s 바스켓 구조 대상 아님 — 발견된 창가 요구조자를 고를 것" % e.vehicle
		"aerial_no_window":
			text = "%s %s 곁에 바깥 창이 없어 바스켓이 닿지 않음" % [e.vehicle, e.who]
		"aerial_busy":
			text = "%s 바스켓 구조 중" % e.vehicle
		"aerial_rescue_start":
			text = "%s 바스켓 구조 시작 — %s %s, 약 %d초" % [e.vehicle, e.floor, e.who, e.eta_s]
		"aerial_no_feed":
			text = "%s 방수포 물 없음 — 가까이(40m) 펌프차가 없다" % e.vehicle
		"monitor_crew_check":
			text = "%s 방수포 확인 요청 — %s에 진입대 있음 (SOP 207-1.1)" % [e.vehicle, e.room]
		"command_post_set":
			text = "현장지휘소 — %s (%s) · 관찰 %s · 안전 %s(건물에서 %sm) · 동선 %s" % [e.where, e.why, e.observe, e.safety, e.distance_m, e.route]
		"post_danger":
			text = "지휘소가 낙하물 위험반경 안 — 건물에서 %sm (위험반경 %sm)" % [e.distance_m, e.danger_m]
		"forward_set":
			text = "직전대기 장소 — %s (후착대는 여기 모여 무전으로 임무를 받는다)" % e.where
		"command_mode":
			text = "지휘 방식: %s%s" % [e.mode, {"이동지휘": " — 상황판 갱신이 늦고 일상 보고를 놓칠 수 있음",
				"전진지휘": " — 대원과 함께 위험지역 안. 상황판 갱신이 늦고 일상 보고를 놓칠 수 있음"}.get(str(e.mode), "")]
			if str(e.get("why", "")) != "":
				text += "
%s" % e.why
		"radio_missed":
			text = "%s 보고를 놓침 (지휘소를 떠나 있음)" % e.sender
		"squad_wait":
			text = "%s 임무 받기까지 %d초 대기" % [e.squad, e.wait_s]
		"zone_install_go":
			text = "%s 설치하러 감 — %s" % [e.kind, e.crew]
		"zone_no_crew":
			text = "%s를 설치할 임무 없는 조가 없음 — 조가 비면 설치" % e.kind
		"ppv_exhaust_order":
			text = "배기구 확보 — %s이(가) %s 창 개방" % [e.crew, e.room]
		"ppv_exhaust_none":
			text = "배기구로 열 창을 맡을 조가 없음 — 송풍기 조 외 대원 필요"
		"fire_not_found":
			text = "%s %d분째 화점 못 찾음, 시계 0 (%s, 공기 %s)" % [e.crew, e.minutes, e.room, e.air]
		"evac_priority":
			text = "대피 안내 순서 — %s" % e.order
		"staging_long":
			text = "대기1단계 장기화 — %s에 출동대 %d개 대기" % [e.place, int(e.count)]
		"ems_crowded":
			text = "%s 응급실이 넘침 — %s 인계 대기 (%d명째)" % [e.hospital, e.who, int(e.count)]
		"staging2_set":
			text = "자원대기소(대기2단계) 지정 — %s, 자원대기소장 %s (SOP 103-2.2·103-3)" % [e.place, e.lead]
		"squad_to_staging2":
			text = "%s 도착 — %s(자원대기소)에서 대기" % [e.squad, e.place]
		"staging2_release":
			text = "%s — %s(자원대기소)에서 현장으로 출발" % [e.squad, e.place]
		"transfer_not_met":
			text = "지휘권 이양 못 함 — 지휘대장과 대면 인수인계 (SOP 112-2.1.2), 지휘소로"
		"rehab_rest":
			text = "열 스트레스 — 공기 교체 뒤 바깥에서 휴식 (SOP 201-3.5) — %s" % e.crew
		"rehab_checked":
			text = "휴식 %d초 · 건강 확인 끝 — 재진입 가능 — %s" % [int(e.s), e.crew]
		"foam_start":
			text = "%s 급기구로 고발포 주입 시작 — 약 %d초 뒤 질식 소화 (SOP 217-2.6)" % [e.floor, int(e.s)]
		"foam_done":
			text = "%s 고발포 충만 — 불길 잡힘" % e.floor
		"foam_victim":
			text = "%s 거품 속에 %s — 구조 전 고발포 주입 (SOP 217-2.7)" % [e.floor, e.victim]
		"evac_zone":
			text = "대피 범위 — %d~%d층만 대피, 나머지 세대 안 대기 (SOP 222-2.2)" % [maxi(1, int(e["from"])), int(e.to)]
		"rit_misused":
			text = "RIT(%s)를 %s 호스 연장에 투입 — 대기 RIT 없음 (SSG 9)" % [e.crew, e.helping]
		"tanker_idle":
			text = "%s 급수 연결 없이 대기 — 펌프차 물만 사용" % e.vehicle
		"ppv_fire_push":
			text = "화점(%s)이 바람길에 있음 — 불이 배출구 쪽으로 커질 수 있다. 배출구 위치·요구조자 확인" % e.room
		"exit_air_low":
			text = "출구까지 공기 약 %dbar 필요, 잔압 %dbar — 퇴각 건의" % [int(e.need_bar), int(e.air_bar)]
		"plan_acquired":
			text = "도면 확보 — %s" % e.source
		"panel_fire_floor":
			text = "수신반 확인: 화재 신호 %s" % e.floors
		"plan_diff_found":
			text = "도면과 다름 — %s %s" % [e.floor, e.note]
		"fire_found":
			text = "화점 발견 — %s" % e.room
		"tactical_next":
			text = "다음 방 %s — %s" % [e.room, e.crew]
		"crew_hold":
			text = "현 위치 대기 — %s" % e.crew
		"crew_report":
			text = "상황 보고: %s — %s" % [e.text, e.crew]
		"order_unseen":
			text = "%s (%s)" % [e.reason, e.crew]
		"tactical_done":
			text = "%s — %s" % [e.text, e.crew]
		"exposure_heating":
			text = "%s 외벽 가열 (%s 화염) — 경계관창 필요" % [e.target, e.get("from", "")]
		"exposure_ignition":
			text = "%s으로 연소 확대" % e.target
		"collapse_sign":
			text = "붕괴 징후 (폭음·균열음) — %s" % e.room
		"collapse":
			text = "붕괴 — %s" % e.room
		"gas_off_start":
			text = "가스 밸브 차단하러 감 — %s" % e.crew
		"gas_shutoff":
			text = "%s 차단 — %s" % [e.what, e.crew]
		"gas_explosion":
			text = "가스 폭발 — %s" % e.room
		"power_off_start":
			text = "%s 차단하러 감 — %s" % [e.what, e.crew]
		"power_shutoff":
			text = "%s 전원 차단 — %s" % [e.what, e.crew]
		"shock_risk":
			text = "%s 통전 중 — 감전 위험 · 전원 차단 확인 바랍니다 (%s)" % [e.what, e.crew]
		"fdc_connected":
			text = "송수구 연결 — %s%s" % [e.vehicle, _driver(e)]
		"fdc_too_far":
			text = "송수구가 멀어 연결 못함 — %s%s" % [e.vehicle, _driver(e)]
		"fdc_not_connected":
			text = "송수구 미연결 — 방수구 사용 불가 (%s)" % e.crew
		"hose_to_outlet":
			text = "방수구로 호스 가방 휴대 — %s (%s 방수구에서 연결)" % [e.crew, e.level]
		"hose_outlet_laid":
			text = "%s에서 수관 연장 — %s (%s)" % ["옥내소화전" if e.get("indoor", false) else "방수구", e.crew, e.level]
		"indoor_hydrant_empty":
			text = "옥내소화전 수조 소진 — 송수구에 펌프차를 연결해야 방수 계속"
		"card_asked":
			text = "판단 요청 [%s] — %s" % [e.urgency, e.title]
		"card_answered":
			text = "지시 — %s: %s" % [e.title, e.option]
		"card_timeout":
			text = "응답 없음 — %s (지시 대기)" % e.title
		"dispatch_unprepared":
			text = "출동 중 정하지 않음 — %s" % e.title
		"card_overflow":
			text = "판단 요청 대기 중 — %s" % e.title
		"card_info_check":
			text = "정보 확인 중 (약 %d초) — %s" % [e.seconds, e.crew]
		"radio_recall":
			text = "%s: 지휘관, 응답 바랍니다 — %s (%d초째 대기)" % [e.crew, e.title, int(e.get("waited_s", 0))]
		"crew_decided":
			text = "%s 판단 — %s: %s" % [e.crew, e.title, e.option]
		"card_preordered":
			text = "출동 중 준비대로 처리 — %s" % e.title
		"realism":
			text = "난이도 — %s" % e.name
		"phase":
			text = "활동 단계 — %s" % e.phase
		"knockdown_reported":
			text = "초진 — %s (%s)" % [e.rooms, e.crew]
		"secondary_search_done":
			text = "2차 검색 완료 — %s%s" % [e.room, " (다른 출동대가 교차탐색)" if bool(e.get("cross", false)) else ""]
		"all_clear_declared":
			text = "완진 선언 — 잔불정리·감시·인원점검 후 활동 종료"
		"end_suggested":
			text = "더 할 일이 없습니다 — %s" % ("인원점검 후 활동 종료하세요" if e.get("all_clear", false) else "완진 선언 후 활동 종료를 검토하세요")
		"hydrant_out":
			text = "소화전 사용 불가(고장) — %s%s" % [e.vehicle, _driver(e)]
		"shuttle_on":
			text = "순환보수 지정 — %s%s, 수원: %s" % [e.vehicle, _driver(e), e.source]
		"shuttle_off":
			text = "순환보수 해제 — %s" % e.vehicle
		"shuttle_depart":
			text = "급수하러 출발 — %s%s → %s (약 %d분 %02d초 뒤 복귀)" % [e.vehicle, _driver(e), e.source, int(e.eta_s) / 60, int(e.eta_s) % 60]
		"shuttle_return":
			text = "급수 마치고 복귀 — %s%s" % [e.vehicle, _driver(e)]
		"sign_warning":
			text = "간판 뒤 화염 분출 — %s 낙하 위험, 아래 접근 금지" % e.name
		"sign_fall":
			text = "간판 낙하 — %s" % e.name
		"shaft_heat":
			text = "%s 샤프트(PS)로 화염·연기 유입 — 위층 확인 필요" % e.floor
		"shaft_smoke":
			text = "%s 샤프트(PS)에서 연기 — 배관 관통부 연소 우려" % e.floor
		"shaft_ignition":
			text = "샤프트 통해 연소 확대 — %s" % e.room
		"shaft_checked":
			text = "%s 샤프트(PS) 확인·차단" % e.floor
		"evac_trapped":
			text = "%s 대피 중 %s에서 연기에 갇힘 (아무도 못 봄)" % [e.who, e.room]
		"victim_trapped":
			text = "119 신고: %s에 사람이 연기에 갇혀 있다 (상황실 전달)" % e.get("unit", e.get("room", "건물 안"))
		"victim_self_evac":
			text = "자력 대피 — %s 밖으로 나옴" % e.who
		"jump_risk":
			text = "창가 요구조자가 뛰어내리려 함 — %s, %s (공기안전매트 필요)" % [e.who, e.room]
		"victim_jumped":
			text = "%s 창에서 추락 — %s" % [e.who, "공기안전매트에 착지" if e.mat else "매트 없음"]
		"air_mat_start":
			text = "공기안전매트 설치하러 감 — %s" % e.crew
		"air_mat_ready":
			text = "공기안전매트 설치 완료 — %s" % e.crew
		"debris_zone":
			text = "낙하물 위험 — %s %s 창 파손, 아래 반경 %.1fm 접근 금지" % [e.floor, e.get("face", ""), e.radius_m]
		"debris_zone_entered":
			text = "낙하물 위험구역에 대원 진입 — %s" % e.crew
		"placement":
			text = "선착 차량 배치 — %s" % e.name
		"ems_triage":
			text = "환자 분류 %s — %s (SOP 402)" % [e.triage, e.who]
		"ems_treat_order":
			text = "처치 지시 — %s → %s (%s)" % [e.crew, e.who, e.triage]
		"ems_treat_start":
			text = "응급처치 시작 — %s, %s" % [e.crew, e.who]
		"ems_treated":
			text = "응급처치 완료 — %s (%s)%s" % [e.who, e.crew, "" if e.get("auto", false) else " — 이송 지시 바람"]
		"ems_cot_fetch":
			text = "이송 준비 — %s, 구급차에서 주 들것을 가져와 %s(%s) 이송 (SOP 402-2.3.2)" % [e.crew, e.who, e.triage]
		"ems_cot_transfer":
			text = "주 들것에 옮겨 고정 — %s, %s" % [e.crew, e.who]
		"vehicle_leaving":
			text = "%s 현장 출발 — %s 운전" % [e.vehicle, e.driver]
		"vehicle_back":
			text = "%s 현장 도착(복귀)" % e.vehicle
		"ems_carry":
			text = "들것으로 구급차까지 이동 — %s, %s" % [e.crew, e.who]
		"ems_depart":
			text = "환자 이송 출발 — %s (%s) → %s, %s 운전" % [e.who, e.triage, e.hospital, e.driver]
		"ems_handover":
			text = "병원 인계 — %s → %s" % [e.who, e.hospital]
		"ems_returned":
			text = "구급대 복귀 — %s" % e.squad
		"ems_no_ambulance":
			text = "구급차 없음 (이송 중) — %s" % e.crew
		"activity_ended":
			text = "활동 종료 — %s" % e.reason
		"span_warning":
			text = "통솔범위 %s — 직접 지휘 %d개 (적정 %d, 한계 %d). 단위지휘관을 지정하세요 (SOP 105)" % [e.level, e.count, e.ideal, e.max]
		_:
			text = str(e.type)
	return text


static func _driver(e: Dictionary) -> String:
	return " (운전원)" if e.has("driver") else ""
