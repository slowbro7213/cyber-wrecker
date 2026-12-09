extends GutTest
## 다국어: 영역별 번역 CSV 의 등록, 언어별 누락·빈 칸, 남는 키, 영역 간 중복 키, 언어 간 포맷 자리표시자, 언어 설정.
## 압축된 번역 리소스는 키 목록을 주지 않으므로 원본 CSV 를 읽는다.

const LOCALES := GameSettings.LOCALES
const DIR := "res://localization/"
const AREAS := ["skills", "weapons", "shop", "cards", "lore", "endings", "adjutant", "stats", "ui"]
const UI_KEY_PATTERN := "\"(UI_[A-Z0-9_]+)\""
const FORMAT_PATTERN := "%[-+0-9.]*[dfs]"  # 인자를 받는 자리표시자 (%% 는 제외)


func after_each() -> void:
	GameSettings.reset_to_defaults()
	GameSettings.apply_locale()


## 영역 CSV 가 가져야 할 키 (데이터·코드에서 만든 것)
func _expected_keys(area: String) -> Array[String]:
	var keys: Array[String] = []
	match area:
		"skills":
			for node in SkillTreeDB.all_nodes():
				var id: String = node["id"]
				keys.append(SkillTreeDB.name_key(id))
				keys.append(SkillTreeDB.desc_key(id))
				var feature: String = node.get("unlocks", "")
				if not feature.is_empty() and not keys.has(SkillTreeDB.feature_key(feature)):
					keys.append(SkillTreeDB.feature_key(feature))
		"weapons":
			for id: String in WeaponDB.WEAPONS:
				keys.append(WeaponDB.name_key(id))
				keys.append(WeaponDB.desc_key(id))
		"shop":
			for tab: String in ShopDB.TABS:
				keys.append(ShopDB.tab_key(tab))
			for id: String in ShopDB.ITEMS:
				keys.append(ShopDB.name_key(id))
				keys.append(ShopDB.desc_key(id))
		"cards":
			for id: String in CardDB.CARDS:
				keys.append(CardDB.name_key(id))
		"lore":
			for e: Dictionary in LoreDB.ENTRIES:
				keys.append(LoreDB.title_key(e["id"]))
				keys.append(LoreDB.body_key(e["id"]))
		"endings":
			for id: String in EndingResolver.ENDINGS:
				keys.append(EndingResolver.title_key(id))
				keys.append(EndingResolver.body_key(id))
		"adjutant":
			keys = AdjutantLines.all_keys()
		"stats":
			for k: String in Balance.BASE_STATS:
				keys.append("STAT_%s" % k.to_upper())
			for m: String in Balance.MATERIAL_ORDER:
				keys.append("MATERIAL_%s" % m.to_upper())
			for r: String in Res.ALL:
				keys.append(Res.name_key(r))
			keys.append("RES_FREE")
		"ui":
			keys = _ui_keys_in_code()
			for id: String in HintDB.HINTS:
				keys.append(HintDB.text_key(id))
	return keys


## scripts/ 의 코드에 문자열로 적힌 UI_ 키
func _ui_keys_in_code() -> Array[String]:
	var re := RegEx.create_from_string(UI_KEY_PATTERN)
	var keys: Array[String] = []
	for path in _gd_files("res://scripts"):
		for m in re.search_all(FileAccess.get_file_as_string(path)):
			if not keys.has(m.get_string(1)):
				keys.append(m.get_string(1))
	return keys


func _gd_files(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_gd_files(dir.path_join(d)))
	return out


## CSV 행: 키 → 언어별 문구 (헤더 검사 포함)
func _read_csv(area: String) -> Dictionary:
	var rows := {}
	var f := FileAccess.open(DIR + area + ".csv", FileAccess.READ)
	assert_not_null(f, "%s.csv 열기" % area)
	if f == null:
		return rows
	assert_eq(Array(f.get_csv_line()), ["keys"] + LOCALES, "%s.csv 열 = keys + GameSettings.LOCALES" % area)
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() < 1 or row[0].is_empty():
			continue
		assert_false(rows.has(row[0]), "%s.csv 안에서 중복 키 %s" % [area, row[0]])
		rows[row[0]] = row.slice(1)
	return rows


func _formats(text: String) -> Array[String]:
	var out: Array[String] = []
	for m in RegEx.create_from_string(FORMAT_PATTERN).search_all(text):
		out.append(m.get_string())
	return out


func test_every_area_registered_for_each_locale() -> void:
	var registered: Array = ProjectSettings.get_setting("internationalization/locale/translations", [])
	for area: String in AREAS:
		for locale: String in LOCALES:
			var path := "%s%s.%s.translation" % [DIR, area, locale]
			assert_true(registered.has(path), "project.godot 에 %s 등록" % path)


func test_csv_keys_match_data_and_code() -> void:
	for area: String in AREAS:
		var rows := _read_csv(area)
		var expected := _expected_keys(area)
		var missing: Array[String] = []
		for k in expected:
			if not rows.has(k):
				missing.append(k)
		var orphans: Array[String] = []
		for k: String in rows:
			if not expected.has(k):
				orphans.append(k)
		assert_eq(missing, [] as Array[String], "%s.csv 에 빠진 키" % area)
		assert_eq(orphans, [] as Array[String], "%s.csv 에만 있는 키 (지운 항목의 문구)" % area)


func test_every_cell_filled_and_formats_match() -> void:
	for area: String in AREAS:
		var rows := _read_csv(area)
		for key: String in rows:
			var texts: PackedStringArray = rows[key]
			assert_eq(texts.size(), LOCALES.size(), "%s: 언어 수" % key)
			for i in texts.size():
				assert_false(texts[i].strip_edges().is_empty(), "%s: %s 빈 칸" % [key, LOCALES[i]])
			for i in range(1, texts.size()):
				assert_eq(_formats(texts[i]), _formats(texts[0]), "%s: %s 포맷 자리표시자가 %s 와 같음" % [key, LOCALES[i], LOCALES[0]])


func test_no_duplicate_keys_across_areas() -> void:
	var seen_in := {}
	for area: String in AREAS:
		for key: String in _read_csv(area):
			assert_false(seen_in.has(key), "%s 가 %s.csv 와 %s.csv 에 모두 있음" % [key, seen_in.get(key, ""), area])
			seen_in[key] = area


func test_every_key_translates_in_every_locale() -> void:
	for locale: String in LOCALES:
		TranslationServer.set_locale(locale)
		var untranslated: Array[String] = []
		for area: String in AREAS:
			for key in _expected_keys(area):
				if Loc.t(key) == key:
					untranslated.append(key)
		assert_eq(untranslated, [] as Array[String], "%s: 가져오기 결과에 없는 키 (--import 필요)" % locale)


func test_text_follows_locale() -> void:
	TranslationServer.set_locale("en")
	assert_eq(SkillTreeDB.skill_name("quark_luck"), "Quark's Luck")
	assert_string_contains(SkillTreeDB.skill_desc("overclock"), "5th strike")
	assert_eq(WeaponDB.weapon_name("sledgehammer"), "Sledgehammer")
	assert_eq(Res.format_cost({}), "Free")
	assert_eq(Balance.stat_label("damage"), "Damage")
	assert_string_contains(LoreDB.body("note_child_drawing"), "\n", "CSV 의 \\n 은 줄바꿈으로 가져온다")
	TranslationServer.set_locale("ko")
	assert_eq(SkillTreeDB.skill_name("quark_luck"), "쿼크의 행운")
	assert_eq(WeaponDB.weapon_name("sledgehammer"), "오함마")


## 고정 문구는 키를 그대로 넣는다: Label·Button 이 현재 언어로 자동 번역해 그린다 (언어 전환 즉시 반영).
func test_key_text_is_auto_translated_by_controls() -> void:
	for locale: String in LOCALES:
		TranslationServer.set_locale(locale)
		var by_key := UiKit.label("UI_SETTINGS_MASTER_VOLUME", 16)
		var by_text := UiKit.label(tr("UI_SETTINGS_MASTER_VOLUME"), 16)
		add_child_autofree(by_key)
		add_child_autofree(by_text)
		assert_eq(by_key.get_minimum_size(), by_text.get_minimum_size(), "%s: 키를 넣은 라벨이 번역문 크기로 그려진다" % locale)


func test_locale_setting_defaults_and_rejects_unknown() -> void:
	assert_eq(GameSettings.locale, "ko", "기본 언어 한국어")
	GameSettings.set_locale("en")
	assert_eq(GameSettings.locale, "en")
	GameSettings.set_locale("xx")
	assert_eq(GameSettings.locale, GameSettings.DEFAULT_LOCALE, "지원하지 않는 언어는 기본값")


func test_locale_saved_and_loaded() -> void:
	GameSettings.set_locale("en")
	GameSettings.save_settings()
	GameSettings.reset_to_defaults()
	GameSettings.load_settings()
	assert_eq(GameSettings.locale, "en", "settings.cfg 에 저장된 언어")
	DirAccess.remove_absolute(GameSettings.path)  # 뒤에 뜨는 main 씬이 영어 설정을 읽지 않게
