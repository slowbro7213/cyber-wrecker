class_name CardDB
extends RefCounted
## 영감 카드. 누적 철거량 임계치 돌파 시 3장 제시 → 1장 필수 선택. 중복 획득 가능(스택).

const CARDS := {
	"fatigue_fracture": {"name": "콘크리트 피로 파괴", "weight": 10, "mods": {"add": {"damage": 2}}},
	"resonance": {"name": "공명 주파수", "weight": 10, "mods": {"mul": {"attack_speed": 0.1}}},
	"shatter_radius": {"name": "파쇄 반경", "weight": 8, "mods": {"add": {"attack_radius": 0.25}}},
	"weak_point_sensor": {"name": "약점 감지기", "weight": 8, "mods": {"add": {"crit_chance": 0.02}}},
	"overload_strike": {"name": "과부하 타격", "weight": 6, "mods": {"add": {"crit_mult": 0.4}}},
	"power_saving": {"name": "절전 모드", "weight": 8, "mods": {"mul": {"energy_drain": -0.1}}},
	"efficient_actuator": {"name": "고효율 액추에이터", "weight": 8, "mods": {"mul": {"energy_per_attack": -0.1}}},
	"scavenger_instinct": {"name": "수거 본능", "weight": 6, "mods": {"add": {"pickup_radius": 1.0}, "mul": {"resource_yield": 0.1}}},
	"long_arm": {"name": "긴 팔", "weight": 5, "mods": {"add": {"attack_range": 0.75}}},
}


static func get_card(id: String) -> Dictionary:
	return CARDS.get(id, {})


## 가중치 기반 중복 없는 count장 추첨
static func roll_offer(rng: RandomNumberGenerator, count: int = 3) -> Array[String]:
	var pool: Array = CARDS.keys()
	var out: Array[String] = []
	while out.size() < count and not pool.is_empty():
		var total := 0
		for id in pool:
			total += int(CARDS[id]["weight"])
		var pick := rng.randi_range(1, total)
		for id in pool:
			pick -= int(CARDS[id]["weight"])
			if pick <= 0:
				out.append(id)
				pool.erase(id)
				break
	return out
