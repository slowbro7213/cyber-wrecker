class_name Res
extends RefCounted
## 자원 정의.

const AGGREGATE := "aggregate"
const REBAR := "rebar"
const WOOD := "wood"
const COPPER := "copper"
const GLASS := "glass"
const RUBBER := "rubber"

const ALL := [AGGREGATE, REBAR, WOOD, COPPER, GLASS, RUBBER]
const COMMON := [AGGREGATE, REBAR]
const SPECIAL := [WOOD, COPPER, GLASS, RUBBER]

## 번역 키 (localization/stats.csv)
static func name_key(id: String) -> String:
	return "RES_%s" % id.to_upper()


## 현재 언어의 자원 이름
static func res_name(id: String) -> String:
	return Loc.t(name_key(id))


## 골재 환산 가치
const VALUE := {
	AGGREGATE: 1,
	REBAR: 5,
	WOOD: 10,
	COPPER: 100,
	GLASS: 500,
	RUBBER: 1000,
}

const COLORS := {
	AGGREGATE: Color(0.62, 0.6, 0.56),
	REBAR: Color(0.55, 0.3, 0.2),
	WOOD: Color(0.6, 0.42, 0.22),
	COPPER: Color(0.85, 0.5, 0.25),
	GLASS: Color(0.55, 0.85, 0.95),
	RUBBER: Color(0.15, 0.15, 0.15),
}


static func format_cost(cost: Dictionary) -> String:
	if cost.is_empty():
		return Loc.t("RES_FREE")
	var parts: PackedStringArray = []
	for id in ALL:
		if cost.has(id):
			parts.append("%s %d" % [res_name(id), int(cost[id])])
	return ", ".join(parts)
