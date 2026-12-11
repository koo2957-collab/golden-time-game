extends TestSuite
## 2026-12-11 사용자 결정: 대원·운전원·지휘관에게 이름이 없다. 대원은 임무로 부른다 ("진압1 1조 관창수", 같은 임무가 둘이면 "구조대원2")


func test_members_called_by_role() -> void:
	var sim := SimWorld.from_scenario("res://data/scenarios/sop214_1_day_living.json")
	var seen := {}
	for ff in sim.units.firefighters:
		var base := UnitSystem.role_label(ff.role)
		assert_true(ff.name == base or (ff.name.begins_with(base) and ff.name.substr(base.length()).is_valid_int()), "임무로 부름 (%s / %s)" % [ff.name, ff.role])
		var key := "%d|%s" % [ff.squad_id, ff.name]
		assert_true(not seen.has(key), "한 출동대 안에서 겹치지 않음 (%s)" % key)
		seen[key] = true
	for v in sim.units.vehicles:
		assert_eq(v.driver_label(), "운전원", "운전원도 이름 없음")


func test_role_label_and_numbering() -> void:
	assert_eq(UnitSystem.role_label("구급대장 (1급 응급구조사)"), "구급대장", "괄호 속 자격은 뺀다")
	assert_eq(UnitSystem.role_label(""), "대원", "임무가 없으면 '대원'")
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	var squad := sim.units.add_squad({"id": "t", "name": "구조9", "type": "구조대", "crews": [{"spawn": [44, 26], "members": [
		{"rank": "소방위", "role": "구조팀장", "officer": true}, {"rank": "소방장", "role": "구조대원"}, {"rank": "소방교", "role": "구조대원"}]}]})
	var names := squad.crews[0].list.map(func(f: Firefighter) -> String: return f.name)
	assert_eq(names, ["구조팀장", "구조대원1", "구조대원2"], "같은 임무는 번호")


func test_commander_has_no_name() -> void:
	var sim := SimWorld.from_scenario("res://data/scenarios/sop214_1_day_living.json")
	assert_eq(sim.command.commander.name, sim.command.commander_title, "지휘관은 직책으로 부른다")
	assert_eq(sim.command.commander_title, "선착대장", "선착대장")


func test_no_names_in_data() -> void:
	var re := RegEx.new()
	re.compile("\"name\": \"[^\"]*\", \"rank\"|\"traits\"")
	for dir in ["res://data/scenarios", "res://data/units"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".json"):
				assert_true(re.search(FileAccess.get_file_as_string(dir + "/" + f)) == null, "%s/%s 에 사람 이름·개성 없음" % [dir, f])
