shader_type spatial;
// 남은 잔해 하이라이트 (LeftoverGuide). 벽 너머에서도 보이도록 깊이 검사 없이 더해 그리고 깜빡인다.
render_mode unshaded, blend_add, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.75, 0.15, 1.0);
uniform float strength = 0.35;
uniform float pulse_speed = 4.0;

void fragment() {
	float pulse = 0.6 + 0.4 * sin(TIME * pulse_speed);
	ALBEDO = color.rgb * strength * pulse;
}
