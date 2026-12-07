extends Node
## 밸런스 시뮬레이터 CLI 본체. 진입점은 run_sim.gd (사용법은 그 파일 상단).

const PARAM_KEYS := ["card_base", "card_growth", "card_decay", "card_min"]


func _ready() -> void:
	# 실제 세이브/설정을 건드리지 않도록 격리
	GameState.save_path = "user://_balance_sim_save.json"
	GameState.reset_new_game()
	GameSettings.path = "user://_balance_sim_settings.cfg"
	await _dispatch()


func _dispatch() -> void:
	var args := _parse(OS.get_cmdline_user_args())
	var code := 0
	match str(args.get("mode", "summary")):
		"summary":
			code = _summary(args)
		"days":
			_days(args)
		"sweep":
			_sweep(args)
		"calibrate":
			await _calibrate(args)
		_:
			printerr("알 수 없는 --mode")
			code = 2
	get_tree().quit(code)


func _summary(args: Dictionary) -> int:
	var ids: Array = SimProfiles.ids() if str(args.get("profiles", "all")) == "all" else str(args["profiles"]).split(",")
	var seed_list := SimSuite.seeds(int(args.get("seeds", SimSuite.DEFAULT_SEEDS)))
	var params := _single_params(args)
	_print_params(params)
	var violations := 0
	for id in ids:
		var s := SimSuite.run_profile(id, seed_list, int(args.get("days", 200)), params, args.get("set", {}))
		for line in SimSuite.format_summary(s):
			print(line)
		violations += s["violations"].size()
	print("\n목표: %s (기준 유형 %s)" % [str(SimSuite.TARGETS), SimSuite.TARGET_PROFILE])
	print("결과: %s" % ("목표 위반 없음" if violations == 0 else "목표 위반 %d건" % violations))
	return 0 if violations == 0 else 1


func _days(args: Dictionary) -> void:
	var prof := SimProfiles.get_profile(str(args.get("profile", "standard"))).duplicate()
	prof.merge(args.get("set", {}), true)
	var params := _single_params(args)
	_print_params(params)
	var sim := ProgressionSim.new(int(args.get("seed", 1)), prof, params).run(int(args.get("days", 200)))
	for line in SimSuite.format_days(sim):
		print(line)


func _sweep(args: Dictionary) -> void:
	var grid := {}
	for k in PARAM_KEYS:
		if args.has(k):
			grid[k] = Array(str(args[k]).split(",")).map(func(x: String) -> float: return float(x))
	print("탐색 축: %s (나머지는 현재 Balance 값)" % str(grid))
	var res := SimSuite.sweep_card_threshold(grid, str(args.get("profile", SimSuite.TARGET_PROFILE)),
		SimSuite.seeds(int(args.get("seeds", SimSuite.DEFAULT_SEEDS))), int(args.get("days", 200)))
	print("점수 = 목표 간격 위반 수 × 100 + 이상적 날짜와의 오차. 낮을수록 좋음")
	for r in res.slice(0, int(args.get("top", 10))):
		var p: Dictionary = r["params"]
		print("score %7.1f  위반 %2d  base %5.1f growth %4.2f decay %4.2f min %4.2f  예시 %s" % [
			r["score"], r["bad"], p["card_base"], p["card_growth"], p["card_decay"], p["card_min"], str(r["sample"])])


func _calibrate(args: Dictionary) -> void:
	var host := Node3D.new()
	add_child(host)
	var rows: Array = await HitCalibrator.measure(host, HitCalibrator.DEFAULT_RADII, int(args.get("samples", 400)))
	for line in HitCalibrator.format_table(rows):
		print(line)
	print("")
	print("[충격파] 반지름별 조각 수 (상한 %d)" % Balance.SHOCKWAVE_MAX_PIECES)
	rows = await HitCalibrator.measure(host, HitCalibrator.SHOCKWAVE_RADII, int(args.get("samples", 400)) / 4, 7,
		Balance.SHOCKWAVE_MAX_PIECES)
	for line in HitCalibrator.format_table(rows, "SHOCKWAVE_PIECES"):
		print(line)
	host.queue_free()


func _single_params(args: Dictionary) -> Dictionary:
	var p := {}
	for k in PARAM_KEYS:
		if args.has(k) and not str(args[k]).contains(","):
			p[k] = float(args[k])
	return p


func _print_params(p: Dictionary) -> void:
	var shown := ProgressionSim.default_params.duplicate()
	shown.merge(p, true)
	print("카드 임계치 파라미터: %s%s\n" % [str(shown), "  (가정값 적용)" if not p.is_empty() else ""])


## --key=value 파싱. --set=a=b 는 args["set"][a] = b (숫자면 float)
static func _parse(raw: PackedStringArray) -> Dictionary:
	var out := {"set": {}}
	for a in raw:
		if not a.begins_with("--"):
			continue
		var kv := a.substr(2).split("=", true, 1)
		var key := kv[0]
		var val := kv[1] if kv.size() > 1 else "true"
		if key == "set":
			var sv := val.split("=", true, 1)
			if sv.size() == 2:
				out["set"][sv[0]] = float(sv[1]) if sv[1].is_valid_float() else sv[1]
		else:
			out[key] = val
	return out
