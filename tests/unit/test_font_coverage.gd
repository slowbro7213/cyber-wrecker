extends GutTest
## UI 글꼴(서브셋, tools/fonts/subset_font.py)이 게임에 나오는 모든 글자를 가지고 있는지.
## 대상: 번역 CSV 전체와 scripts/ 의 문자열 리터럴(포맷 기호 "·", "×" 등).

const CSV_DIR := "res://localization/"
const SCRIPT_DIR := "res://scripts/"


func test_font_has_every_csv_character() -> void:
	var text := ""
	for file in DirAccess.get_files_at(CSV_DIR):
		if file.ends_with(".csv"):
			text += FileAccess.get_file_as_string(CSV_DIR + file)
	_assert_covered(text, "localization")


func test_font_has_every_script_literal_character() -> void:
	var literal := RegEx.create_from_string("\"[^\"\\n]*\"")
	var text := ""
	for path in _script_files(SCRIPT_DIR):
		for m in literal.search_all(FileAccess.get_file_as_string(path)):
			text += m.get_string()
	_assert_covered(text, "scripts")


func _assert_covered(text: String, source: String) -> void:
	var font := UiKit.font()
	var missing: Array[String] = []
	for i in text.length():
		var c := text.unicode_at(i)
		if c >= 0x20 and not font.has_char(c):
			var ch := "U+%04X %s" % [c, String.chr(c)]
			if not missing.has(ch):
				missing.append(ch)
	assert_eq(missing, [] as Array[String], "%s 글자가 UI 글꼴에 없음" % source)


func _script_files(dir: String) -> Array[String]:
	var out: Array[String] = []
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			out.append(dir + file)
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_script_files(dir + sub + "/"))
	return out
