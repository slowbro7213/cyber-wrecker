class_name FacadeDB
extends RefCounted
## 동 외관 정의: 외벽 색 띠, 저층부(로비·포디움) 마감, 외관 키트 메쉬 이름.
## 외관 키트(assets/models/apartment, tools/blender/apartment_kit/build_kit.py)의 재질·메쉬 이름을 쓴다.
## 색 띠는 외벽 조각(작업층)과 외피(FacadeShell, 아래층)가 같은 규칙으로 고른다. 그래서 띠 경계 = 조각 경계다.

const KIT_PATH := "res://assets/models/apartment/apartment_kit.glb"
const MATERIAL_DIR := "res://assets/materials/apartment/"

## 세대·면별 띠 색 (MAT_Panel_* 이름). 면: front = +z(앞면, 캠프 쪽), back = -z, side = ±x
const UNIT_BANDS := {
	"A": {"front": "MAT_Panel_Cream", "back": "MAT_Panel_Cream", "side": "MAT_Panel_LightGray"},
	"B": {"front": "MAT_Panel_Gray", "back": "MAT_Panel_Gray", "side": "MAT_Panel_LightGray"},
}
## 평면에 없는 세대의 기본 띠
const DEFAULT_BAND := "MAT_Panel_Cream"
## 코어(계단홀·계단실·승강기)의 바깥 면
const CORE_BAND := "MAT_Panel_DarkBrown"
## 거실 전창(sliding) 둘레 강조 띠. 조각 중심이 전창 가장자리에서 BAY_MARGIN 안이면 이 색
const BAY_BAND := "MAT_Panel_Brown"
const BAY_MARGIN := 1.4

## 저층부: 이 층 수(0 = 1층 로비, 1 = 2층 포디움)까지 석재 마감, 그 위에 코니스
const STONE_FLOORS := 2
const STONE := "MAT_Stone_Limestone"
## 1층 걸레받이(화강석) 높이
const PLINTH := "MAT_Stone_Granite"
const PLINTH_HEIGHT := 0.3
## 외피 안쪽(창 너머로 보이는 빈 세대) 색
const INTERIOR_DARK := Color(0.07, 0.07, 0.075)

## 외관 키트 메쉬
const CORNICE := "SM_Apt_Lobby_Cornice_2p8m"
const CORNICE_CORNER := "SM_Apt_Lobby_Cornice_Corner"
const BAND_JOINT := "SM_Apt_Facade_BandJoint"
## 공동현관 포털 (문 없음: 코어 로비문 개구부를 그대로 둔다). 안쪽 폭은 로비문보다 넓다 (build_kit.PORTAL_CLEAR_HW)
const PORTAL := "SM_Apt_Lobby_EntrancePortal_2p8m"
const PORTAL_CLEAR_HALF := 1.27
const PORTAL_DEPTH := 1.2
## 길이를 맞춰 늘이는 키트 모듈의 기준 폭 (Balance.WALL_SEG_MAX 와 같다)
const MODULE_WIDTH := 2.8


## 면 이름 (out = 바깥쪽 법선, 건물 좌표 xz)
static func face_of(out: Vector2) -> String:
	if absf(out.x) > absf(out.y):
		return "side"
	return "front" if out.y > 0.0 else "back"


## 세대 외벽 조각 하나의 띠 재질. along = 조각 중심의 벽 방향 좌표, openings = 그 벽의 개구부(unit_walls)
static func band_for(unit_id: String, out: Vector2, along: float, openings: Array) -> String:
	for o: Dictionary in openings:
		if o["type"] == "sliding" and absf(along - float(o["at"])) <= float(o["w"]) * 0.5 + BAY_MARGIN:
			return BAY_BAND
	var bands: Dictionary = UNIT_BANDS.get(unit_id, {})
	return String(bands.get(face_of(out), DEFAULT_BAND))


## 층 f 의 외벽 마감 재질 (저층부는 석재, 그 위는 band)
static func surface_for(f: int, band: String) -> String:
	return STONE if f < STONE_FLOORS else band
