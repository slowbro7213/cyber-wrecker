class_name SimSuite
extends RefCounted
## 밸런스 시뮬레이터 — 여러 시드 × 플레이어 유형 실행, 요약, 목표 점검, 카드 임계치 탐색.
## CLI(run_sim.gd)와 GUT 테스트가 같은 함수를 쓴다.

## 밸런스 목표. "standard" 유형에 대해 점검한다. 목표를 바꾸면 사용자와 합의한 뒤 여기와 docs/DESIGN.md §9 를 같이 고친다.
const TARGETS := {
	"card_first_day": [2, 4],   # 첫 영감 카드가 나오는 날
	"card_gap": [2, 4],         # 카드 사이 간격(일). 약 3일마다 1장
	"max_days": 60,             # 이 안에 건물 철거가 끝나야 한다 (진행 막힘 방지, 모든 유형)
}
const TARGET_PROFILE := "standard"
const DEFAULT_SEEDS := 12


static func seeds(n: int) -> Array:
	return range(1, n + 1)


## 한 유형을 여러 시드로 돌려 요약
static func run_profile(profile_id: String, seed_list: Array, max_days: int = 200,
		params: Dictionary = {}, profile_overrides: Dictionary = {}) -> Dictionary:
	var prof := SimProfiles.get_profile(profile_id).duplicate()
	prof.merge(profile_overrides, true)
	var runs: Array[ProgressionSim] = []
	for s in seed_list:
		runs.append(ProgressionSim.new(s, prof, params).run(max_days))
	return summarize(profile_id, runs)


static func summarize(profile_id: String, runs: Array[ProgressionSim]) -> Dictionary:
	var finish_days := []
	var unfinished := 0
	var card_counts := []
	var first_cards := []
	var gaps := []
	var day1_demo := []
	var day1_seconds := []
	var endings := {}
	var weapon_days := {}
	for sim in runs:
		if sim.done:
			finish_days.append(sim.day)
			endings[sim.ending] = int(endings.get(sim.ending, 0)) + 1
		else:
			unfinished += 1
		var cd := sim.card_days()
		card_counts.append(cd.size())
		if not cd.is_empty():
			first_cards.append(cd[0])
		for i in range(1, cd.size()):
			gaps.append(cd[i] - cd[i - 1])
		if not sim.days_log.is_empty():
			day1_demo.append(float(sim.days_log[0]["demolition"]))
			day1_seconds.append(float(sim.days_log[0]["work_seconds"]))
		for w in sim.weapon_days:
			if not weapon_days.has(w):
				weapon_days[w] = []
			weapon_days[w].append(sim.weapon_days[w])
	var weapon_median := {}
	for w in weapon_days:
		weapon_median[w] = _median(weapon_days[w])
	var out := {
		"profile": profile_id,
		"seeds": runs.size(),
		"finish_median": _median(finish_days), "finish_min": _min(finish_days), "finish_max": _max(finish_days),
		"unfinished": unfinished,
		"cards_median": _median(card_counts),
		"first_card_median": _median(first_cards), "first_card_min": _min(first_cards), "first_card_max": _max(first_cards),
		"gap_min": _min(gaps), "gap_max": _max(gaps),
		"day1_demolition": _median(day1_demo), "day1_seconds": _median(day1_seconds),
		"weapon_days": weapon_median,
		"endings": endings,
		"sample_card_days": runs[0].card_days() if not runs.is_empty() else [],
	}
	out["violations"] = check_targets(out)
	return out


## 목표 위반 목록 (비어 있으면 통과)
static func check_targets(summary: Dictionary) -> Array[String]:
	var v: Array[String] = []
	if not SimProfiles.get_profile(summary["profile"]).get("must_finish", true):
		pass
	elif int(summary["unfinished"]) > 0:
		v.append("%d개 시드가 %d일 안에 끝나지 않음 (진행 막힘?)" % [summary["unfinished"], TARGETS["max_days"]])
	elif float(summary["finish_max"]) > TARGETS["max_days"]:
		v.append("완료 최대 %d일 > %d일" % [summary["finish_max"], TARGETS["max_days"]])
	if summary["profile"] != TARGET_PROFILE:
		return v
	if summary["first_card_min"] is String:
		v.append("영감 카드가 한 장도 나오지 않음")
		return v
	var fc: Array = TARGETS["card_first_day"]
	if summary["first_card_min"] < fc[0] or summary["first_card_max"] > fc[1]:
		v.append("첫 카드 %s~%s일 (목표 %d~%d)" % [summary["first_card_min"], summary["first_card_max"], fc[0], fc[1]])
	var g: Array = TARGETS["card_gap"]
	if not (summary["gap_min"] is String) and summary["gap_min"] < g[0] or not (summary["gap_max"] is String) and summary["gap_max"] > g[1]:
		v.append("카드 간격 %s~%s일 (목표 %d~%d)" % [summary["gap_min"], summary["gap_max"], g[0], g[1]])
	return v


## 카드 임계치 파라미터 격자 탐색. grid = {"card_base": [..], "card_growth": [..], "card_decay": [..], "card_min": [..]}
## 빠진 키는 현재 Balance 값. 반환: 점수 오름차순 [{params, bad, score, sample}]
static func sweep_card_threshold(grid: Dictionary, profile_id: String = TARGET_PROFILE,
		seed_list: Array = seeds(DEFAULT_SEEDS), max_days: int = 200) -> Array:
	var keys := ["card_base", "card_growth", "card_decay", "card_min"]
	var axes := []
	for k in keys:
		axes.append(grid.get(k, [ProgressionSim.default_params[k]]))
	var results := []
	for a in axes[0]:
		for b in axes[1]:
			for c in axes[2]:
				for d in axes[3]:
					var p := {"card_base": float(a), "card_growth": float(b), "card_decay": float(c), "card_min": float(d)}
					results.append(_score_params(p, profile_id, seed_list, max_days))
	results.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x["score"] < y["score"])
	return results


## 점수 = 목표 간격 위반 수 × 100 + Σ(카드 i 의 날 - 3(i+1))² × 0.2
static func _score_params(p: Dictionary, profile_id: String, seed_list: Array, max_days: int) -> Dictionary:
	var g: Array = TARGETS["card_gap"]
	var fc: Array = TARGETS["card_first_day"]
	var ideal: float = (g[0] + g[1]) * 0.5
	var bad := 0
	var err := 0.0
	var sample := []
	for s in seed_list:
		var sim := ProgressionSim.new(s, SimProfiles.get_profile(profile_id), p).run(max_days)
		var cd := sim.card_days()
		if sample.is_empty():
			sample = cd
		for i in cd.size():
			err += pow(cd[i] - ideal * (i + 1), 2) * 0.2
			var gap: int = cd[i] - (cd[i - 1] if i > 0 else 0)
			var lo: int = fc[0] if i == 0 else g[0]
			var hi: int = fc[1] if i == 0 else g[1]
			if gap < lo or gap > hi:
				bad += 1
		var last: int = cd[-1] if not cd.is_empty() else 0
		if sim.day - last > g[1]:
			bad += 1
	return {"params": p, "bad": bad, "score": bad * 100 + err, "sample": sample}


# ---------------------------------------------------------------- 출력
static func format_summary(s: Dictionary) -> PackedStringArray:
	var prof := SimProfiles.get_profile(s["profile"])
	var lines: PackedStringArray = []
	lines.append("■ %s [%s] — 시드 %d개" % [prof.get("name", s["profile"]), s["profile"], s["seeds"]])
	lines.append("  완료: 중앙 %s일 (최소 %s, 최대 %s)%s" % [s["finish_median"], s["finish_min"], s["finish_max"],
		"  ※ 미완료 %d" % s["unfinished"] if s["unfinished"] > 0 else ""])
	lines.append("  1일차: 작업 %.0f초, 철거량 %.1f" % [s["day1_seconds"], s["day1_demolition"]])
	lines.append("  카드: %s장, 첫 카드 %s일차(%s~%s), 간격 %s~%s일, 예시 %s" % [s["cards_median"], s["first_card_median"],
		s["first_card_min"], s["first_card_max"], s["gap_min"], s["gap_max"], str(s["sample_card_days"])])
	var wparts: PackedStringArray = []
	for w in WeaponDB.ORDER:
		if s["weapon_days"].has(w):
			wparts.append("%s %s일" % [WeaponDB.get_weapon(w)["name"], s["weapon_days"][w]])
	lines.append("  무기 획득(중앙): %s" % (", ".join(wparts) if not wparts.is_empty() else "없음"))
	var eparts: PackedStringArray = []
	for e in s["endings"]:
		eparts.append("%s ×%d" % [e, s["endings"][e]])
	lines.append("  엔딩: %s" % ", ".join(eparts))
	for v in s["violations"]:
		lines.append("  ⚠ 목표 위반: " + v)
	return lines


static func format_days(sim: ProgressionSim) -> PackedStringArray:
	var lines: PackedStringArray = []
	lines.append("day | 작업(초) | 철거량 | 누적 | 카드 | 층")
	for rec in sim.days_log:
		lines.append("%3d | %7.0f | %7.1f | %8.1f | %s | %2dF |" % [rec["day"], rec["work_seconds"], rec["demolition"],
			rec["total"], "★" if rec["cards"] > 0 else " ", int(rec["floor"]) + 1])
	lines.append("완료=%s 엔딩=%s 무기=%s 스킬=%s" % [sim.done, sim.ending, sim.weapon, str(sim.skills)])
	lines.append("아이템=%s 카드=%s" % [str(sim.items), str(sim.cards)])
	return lines


static func _median(a: Array) -> Variant:
	if a.is_empty():
		return "-"
	var s := a.duplicate()
	s.sort()
	return s[s.size() / 2]


static func _min(a: Array) -> Variant:
	return a.min() if not a.is_empty() else "-"


static func _max(a: Array) -> Variant:
	return a.max() if not a.is_empty() else "-"
