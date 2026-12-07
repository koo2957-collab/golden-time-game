extends SceneTree
## 임시 소리 들어 보기 (점검용, 테스트 목록에 넣지 않음, 2026-12-07): godot --headless --path . -s res://tests/_export_sounds.gd -- 저장폴더
## data/audio/sounds.json 의 gen 소리를 WAV 파일로 저장한다 (반복 소리는 두 바퀴)

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var d := AudioSettings.data()
	var rate := int(d.mix.sample_rate.value)
	for id: String in d.sounds:
		var s: Dictionary = d.sounds[id]
		if not s.has("gen"):
			continue
		var w := SoundSynth.make(str(s.gen), s.get("params", {}), rate)
		w.loop_mode = AudioStreamWAV.LOOP_DISABLED
		var err := w.save_to_wav(out + id + ".wav")
		print("%s.wav %.1f초 %s" % [id, w.data.size() / 2.0 / rate, "저장" if err == OK else "실패 %d" % err])
	quit()
