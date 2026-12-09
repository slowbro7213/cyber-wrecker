class_name AdjutantLines
extends RefCounted
## AI 부관 대사. 상부(기업) 지침에 충실, 효율/최적화만 말한다.

## 이벤트 → 대사 수. 문구는 localization/adjutant.csv 의 ADJUTANT_<이벤트>_<번호> (1부터).
const LINES := {
	"day_start": 2,
	"enter_building": 2,
	"low_energy": 1,
	"floor_cleared": 2,
	"day_end": 2,
	"purchase": 1,
	"cannot_afford": 1,
	"crafted": 1,
	"craft_cannot_afford": 1,
	"fabricator_locked": 1,
	"lore_found": 2,
	"tablet_no_power": 1,
	"card": 1,
	"building_done": 1,
}


## 번역 키
static func line_key(event: String, index: int) -> String:
	return "ADJUTANT_%s_%d" % [event.to_upper(), index + 1]


## 모든 대사의 번역 키
static func all_keys() -> Array[String]:
	var out: Array[String] = []
	for event: String in LINES:
		for i in int(LINES[event]):
			out.append(line_key(event, i))
	return out


## event 대사 중 하나 (현재 언어). 없는 이벤트면 "".
static func pick(event: String, rng: RandomNumberGenerator) -> String:
	var n := int(LINES.get(event, 0))
	if n <= 0:
		return ""
	return Loc.t(line_key(event, rng.randi_range(0, n - 1)))
