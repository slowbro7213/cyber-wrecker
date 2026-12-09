shader_type canvas_item;
// 화면 가장자리 빛 (EdgeFlash). 가장자리에서 가장 밝고 안쪽으로 width 만큼 들어가며 사라진다.

uniform vec4 glow_color : source_color = vec4(1.0, 0.9, 0.25, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
// 빛이 들어오는 깊이 (화면 짧은 변 대비 비율)
uniform float width : hint_range(0.01, 0.5) = 0.12;

void fragment() {
	vec2 size = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 px = UV * size;
	float depth = width * min(size.x, size.y);
	// 가로·세로 가장자리 빛을 따로 구해 합친다 (모서리에 대각선 이음매가 생기지 않게)
	float tx = 1.0 - clamp(min(px.x, size.x - px.x) / depth, 0.0, 1.0);
	float ty = 1.0 - clamp(min(px.y, size.y - px.y) / depth, 0.0, 1.0);
	float t = 1.0 - (1.0 - tx * tx) * (1.0 - ty * ty);
	COLOR = vec4(glow_color.rgb, glow_color.a * intensity * t);
}
