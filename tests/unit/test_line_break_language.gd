extends GutTest
## 한글 줄바꿈 언어 (LineBreakLanguage): 띄어쓰기 단위로 줄을 바꾸고, 글자 노드에 언어에 맞는 태그가 들어간다.

const SENTENCE := "비용 최적화를 위해 단독 작업, 현장 자원 재활용으로 진행합니다. 여기서 30년 살았는데"


func after_each() -> void:
	GameSettings.reset_to_defaults()
	GameSettings.apply_locale()


## 좁은 폭에서 태그를 주면 띄어쓰기 자리에서만 줄이 바뀐다 (주지 않으면 음절 사이에서도 바뀐다).
func test_korean_tag_breaks_only_at_spaces() -> void:
	assert_false(_breaks_only_at_spaces(""), "기본 규칙: 음절 사이에서도 끊긴다 (전제 확인)")
	assert_true(_breaks_only_at_spaces(LineBreakLanguage.BREAK_LANGUAGE["ko"]), "ko 태그: 띄어쓰기에서만")


func test_component_tags_text_nodes_for_current_locale() -> void:
	GameSettings.set_locale("ko")
	GameSettings.apply_locale()
	var comp := LineBreakLanguage.new()
	add_child_autofree(comp)
	var label := Label.new()
	add_child_autofree(label)
	var label3d := Label3D.new()
	add_child_autofree(label3d)
	var plain := Node.new()
	add_child_autofree(plain)
	var tag: String = LineBreakLanguage.BREAK_LANGUAGE["ko"]
	assert_eq(label.language, tag, "새로 들어온 Label")
	assert_eq(label3d.language, tag, "Label3D")

	GameSettings.set_locale("en")
	GameSettings.apply_locale()
	await wait_process_frames(1)
	assert_eq(label.language, "", "영어는 기본 규칙")
	GameSettings.set_locale("ko")
	GameSettings.apply_locale()
	await wait_process_frames(1)
	assert_eq(label.language, tag, "다시 한국어")


func test_explicit_language_is_kept() -> void:
	var label := Label.new()
	label.language = "ja"
	LineBreakLanguage.apply_to(label, "ko@lw=phrase")
	assert_eq(label.language, "ja", "직접 정한 언어는 그대로")


func _breaks_only_at_spaces(language: String) -> bool:
	var ts := TextServerManager.get_primary_interface()
	var rid := ts.create_shaped_text()
	ts.shaped_text_add_string(rid, SENTENCE, UiKit.font().get_rids(), 16, {}, language)
	var breaks := ts.shaped_text_get_line_breaks(rid, 150.0, 0,
			TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND)
	ts.free_rid(rid)
	assert_gt(breaks.size(), 2, "여러 줄로 나뉜다")
	for i in range(2, breaks.size(), 2):   # 둘째 줄부터 각 줄의 시작
		if SENTENCE[breaks[i] - 1] != " ":
			return false
	return true
