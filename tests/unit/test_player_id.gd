extends GutTest
## 플레이어 ID: 형식, 새 게임 생성, 저장·로드 유지, 옛 세이브 보정

var _saved := {}


func before_each() -> void:
	_saved = GameState.to_dict()


func after_each() -> void:
	GameState.from_dict(_saved)


func test_generate_matches_format() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 50:
		var id := PlayerId.generate(rng)
		assert_true(PlayerId.is_valid(id), id)
		assert_eq(id.length(), PlayerId.PREFIX.length() + PlayerId.DIGITS)


func test_is_valid_rejects_bad_ids() -> void:
	for bad in ["", "ID-12345", "ID-1234567", "id-123456", "ID-12a456", "XX-123456"]:
		assert_false(PlayerId.is_valid(bad), bad)
	assert_true(PlayerId.is_valid("ID-000000"), "앞자리 0 허용")


func test_new_game_creates_valid_id() -> void:
	GameState.reset_new_game()
	assert_true(PlayerId.is_valid(GameState.player_id()))


func test_id_survives_save_roundtrip() -> void:
	GameState.reset_new_game()
	var id := GameState.player_id()
	var d := GameState.to_dict()
	assert_eq(str(d["player_id"]), id)
	GameState.from_dict(d)
	assert_eq(GameState.player_id(), id, "로드해도 같은 ID")
	GameState.from_dict(GameState.to_dict())
	assert_eq(GameState.player_id(), id, "다시 저장·로드해도 같은 ID")


func test_old_or_broken_save_gets_valid_id_once() -> void:
	var d := GameState.to_dict()
	d.erase("player_id")
	GameState.from_dict(d)
	var id := GameState.player_id()
	assert_true(PlayerId.is_valid(id), "ID 없는 옛 세이브는 새로 만든다")
	GameState.from_dict(GameState.to_dict())
	assert_eq(GameState.player_id(), id, "만든 뒤로는 고정")
	d["player_id"] = "ID-abc"
	GameState.from_dict(d)
	assert_true(PlayerId.is_valid(GameState.player_id()), "깨진 ID도 새로 만든다")
