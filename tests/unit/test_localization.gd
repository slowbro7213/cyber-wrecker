extends GutTest
## 다국어: 번역 리소스 등록, 스킬 이름·설명의 언어별 누락, 남는 키, 언어 설정.

const LOCALES := GameSettings.LOCALES
const SKILLS_CSV := "res://localization/skills.csv"


func after_each() -> void:
	GameSettings.reset_to_defaults()
	GameSettings.apply_locale()


## project.godot 에 등록된 번역 중 locale 에 해당하는 것
func _translation(locale: String) -> Translation:
	for path: String in ProjectSettings.get_setting("internationalization/locale/translations", []):
		var t := load(path) as Translation
		if t != null and t.locale == locale:
			return t
	return null


## 스킬트리가 쓰는 번역 키 전체 (이름·설명·해금 기능)
func _skill_keys() -> Array[String]:
	var keys: Array[String] = []
	for node in SkillTreeDB.all_nodes():
		var id: String = node["id"]
		keys.append(SkillTreeDB.name_key(id))
		keys.append(SkillTreeDB.desc_key(id))
		var feature: String = node.get("unlocks", "")
		if not feature.is_empty() and not keys.has(SkillTreeDB.feature_key(feature)):
			keys.append(SkillTreeDB.feature_key(feature))
	return keys


func test_translations_registered_for_each_locale() -> void:
	for locale: String in LOCALES:
		assert_not_null(_translation(locale), "%s 번역 리소스 등록" % locale)


func test_every_skill_text_exists_in_every_locale() -> void:
	for locale: String in LOCALES:
		var t := _translation(locale)
		if t == null:
			fail_test("%s 번역 없음" % locale)
			continue
		var missing: Array[String] = []
		for key in _skill_keys():
			if String(t.get_message(key)).strip_edges().is_empty():
				missing.append(key)
		assert_eq(missing, [] as Array[String], "%s: 빠진 스킬 문구" % locale)


## 압축된 번역 리소스는 키 목록을 주지 않으므로 원본 CSV 를 읽는다.
func test_no_orphan_skill_keys() -> void:
	var used := _skill_keys()
	var f := FileAccess.open(SKILLS_CSV, FileAccess.READ)
	assert_not_null(f, "skills.csv 열기")
	if f == null:
		return
	var header := f.get_csv_line()
	assert_eq(Array(header), ["keys"] + LOCALES, "열 = keys + 지원 언어 (GameSettings.LOCALES 와 같은 순서)")
	var orphans: Array[String] = []
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() < 1 or row[0].is_empty():
			continue
		if not used.has(row[0]):
			orphans.append(row[0])
	assert_eq(orphans, [] as Array[String], "스킬트리에 없는 키 (지운 스킬의 문구)")


func test_skill_name_follows_locale() -> void:
	TranslationServer.set_locale("en")
	assert_eq(SkillTreeDB.skill_name("quark_luck"), "Quark's Luck")
	assert_string_contains(SkillTreeDB.skill_desc("overclock"), "5th strike")
	TranslationServer.set_locale("ko")
	assert_eq(SkillTreeDB.skill_name("quark_luck"), "쿼크의 행운")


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
