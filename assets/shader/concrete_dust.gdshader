shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;

varying flat float phase;
varying flat float age;
uniform vec4 sand_color : source_color = vec4(0.81, 0.72, 0.57, 1.0);

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = mat4(vec4(size, 0.0, 0.0, 0.0),
		vec4(0.0, size, 0.0, 0.0), vec4(0.0, 0.0, size, 0.0), MODELVIEW_MATRIX[3]);
	phase = INSTANCE_CUSTOM.w;
	age = max(0.0, INSTANCE_CUSTOM.x);
}

vec2 dust_gradient(vec2 cell) {
	vec2 hash = fract(vec2(dot(cell, vec2(127.1, 311.7)),
		dot(cell, vec2(269.5, 183.3))) * 0.1031);
	return fract((hash + hash.yx * 19.19) * hash.yx * 67.13) * 2.0 - 1.0;
}

// Three simplex corners produce a continuous field without axis-aligned bands.
float dust_noise(vec2 p) {
	vec2 cell = floor(p + (p.x + p.y) * 0.3660254);
	vec2 a = p - cell + (cell.x + cell.y) * 0.2113249;
	vec2 middle = a.x > a.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
	vec2 b = a - middle + 0.2113249;
	vec2 c = a - 0.5773503;
	vec3 weight = max(0.5 - vec3(dot(a, a), dot(b, b), dot(c, c)), 0.0);
	weight *= weight;
	return 70.0 * dot(weight * weight, vec3(dot(dust_gradient(cell), a),
		dot(dust_gradient(cell + middle), b), dot(dust_gradient(cell + 1.0), c)));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 direction = vec2(cos(phase), sin(phase));
	vec2 q = vec2(dot(p, direction), dot(p, vec2(-direction.y, direction.x)));
	q.x *= 0.83;
	vec2 seed = vec2(phase * 7.23, phase * -3.91);
	float swell = dust_noise(q * 1.72 + seed + vec2(0.28, -0.91) * age);
	float wisps = dust_noise(q * 4.7 - seed - vec2(0.67, 0.43) * age);
	float edge = length(q) + swell * 0.29 + wisps * 0.085;
	float falloff = (1.0 - smoothstep(0.1, 0.82, edge))
		* (1.0 - smoothstep(0.74, 0.99, length(p)));
	float grain = dust_noise(q * 15.0 + seed * 1.17);
	float density = falloff * clamp(0.78 + swell * 0.24 + wisps * 0.18 + grain * 0.13, 0.0, 1.0);
	ALBEDO = sand_color.rgb * COLOR.rgb;
	ROUGHNESS = 1.0;
	ALPHA = COLOR.a * density * 0.48;
}
