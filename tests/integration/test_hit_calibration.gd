extends GutTest
## 시뮬레이터의 1타당 조각 수 표(ProgressionSim.PIECES_PER_HIT)가 현재 평면과 맞는지 실측으로 확인.
## 실패하면: `run_sim.gd -- --mode=calibrate` 결과로 표를 갱신한 뒤 `--mode=summary` 로 밸런스를 다시 본다.

const TOLERANCE := 0.2  # ±20%


func before_all() -> void:
	GameState.reset_new_game()


func test_pieces_per_hit_table_matches_current_plan() -> void:
	var host := Node3D.new()
	add_child(host)
	var base_radius := Balance.BASE_STATS["attack_radius"] * float(Balance.STAT_SCALE["attack_radius"])
	var radii := [base_radius, 1.0]
	var rows: Array = await HitCalibrator.measure(host, radii, 200)
	for r in rows:
		var expected := ProgressionSim.pieces_per_hit(r[0])
		assert_almost_eq(float(r[1]), expected, expected * TOLERANCE,
			"반경 %.2f: 실측 %.2f vs 표 %.2f" % [r[0], r[1], expected])
	host.queue_free()
