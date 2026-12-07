class_name FoamSystem
extends RefCounted
## 고발포 주입 (SOP 217-2.6 지하층: 진입이 곤란하고 구조대상자가 없으면 고발포·가스계 약제 주입, 2.7 있을 것 같으면 미분무·살수설비).
## 지휘관이 고르면(BASEMENT-FOAM-01) 급기구로 거품을 넣기 시작하고, 정해진 시간(foam_fill_s) 뒤 그 층의 불이 질식으로 꺼진다.
## 그때 아직 구조되지 않은 사람이 그 층에 있으면 거품 속에 갇힌다 — 무전·평가에 남긴다 (게임 설정 — 상태를 바꾸지는 않음, 2026-12-08 B8)

var fire: FireSim
var rescue: RescueSystem
var events: SimEventLog
## 주입하는 층 (시작 전 -9999)
var level := -9999
var start_tick := -1
var done := false
var _fill_ticks := 1800


func _init(p_fire: FireSim, p_rescue: RescueSystem, params: ParamTable, p_events: SimEventLog) -> void:
	fire = p_fire
	rescue = p_rescue
	events = p_events
	_fill_ticks = roundi(params.value("foam_fill_s") / SimClock.TICK_DT)


func active() -> bool:
	return start_tick >= 0 and not done


func start(p_level: int, tick: int) -> bool:
	if start_tick >= 0:
		return false
	level = p_level
	start_tick = tick
	events.add(tick, "foam_start", {"floor": fire.building.floor_name(level), "s": roundi(_fill_ticks * SimClock.TICK_DT)})
	return true


func step(tick: int) -> void:
	if not active() or tick - start_tick < _fill_ticks:
		return
	done = true
	var n := 0
	for i in fire.grid.burning.duplicate():
		if fire.grid.cell_of(i).z == level and fire.grid.state[i] == FuelGrid.State.BURNING:
			fire.grid.apply_water(i, 1.0e6, 1.0)
			n += 1
	events.add(tick, "foam_done", {"floor": fire.building.floor_name(level), "cells": n})
	for v in rescue.victims:
		if v.level == level and v.alive() and v.state != Victim.State.RESCUED and v.carried_by < 0:
			events.add(tick, "foam_victim", {"floor": fire.building.floor_name(level), "victim": v.label()})


## 거품을 넣는 동안 안에 있던 사람이 있었나 (평가)
func victims_inside() -> int:
	return events.of_type("foam_victim").size()
