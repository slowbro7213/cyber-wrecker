shader_type spatial;
// 자원 픽업 (PickupField 의 MultiMesh). 불투명 기본 PBR, 추가 패스 없음 (AGENTS.md §5 대량 반복 오브젝트).
// 인스턴스 데이터 INSTANCE_CUSTOM: rgb = 선형 색(기본색에 곱함), a = 시작 각도(rad).
// 제자리 회전은 노드·인스턴스 변환을 매 프레임 고치지 않고 여기서 메쉬 원점의 세로축으로 돌린다.
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
uniform float specular_amount : hint_range(0.0, 1.0) = 0.5;
// 자체 발광 = 인스턴스 색 × 이 값 (상자 픽업)
uniform float emission_strength = 0.0;
// 회전 속도(rad/s)
uniform float spin_speed = 2.5;

varying vec3 tint;

void vertex() {
	float a = INSTANCE_CUSTOM.a + TIME * spin_speed;
	float c = cos(a);
	float s = sin(a);
	// Basis(Vector3.UP, a) 와 같은 회전 (열 우선)
	mat3 r = mat3(vec3(c, 0.0, -s), vec3(0.0, 1.0, 0.0), vec3(s, 0.0, c));
	VERTEX = r * VERTEX;
	NORMAL = r * NORMAL;
	TANGENT = r * TANGENT;
	BINORMAL = r * BINORMAL;
	tint = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	ALBEDO = texture(albedo_texture, UV).rgb * tint;
	ROUGHNESS = roughness;
	METALLIC = 0.0;
	SPECULAR = specular_amount;
	EMISSION = tint * emission_strength;
}
