shader_type particles;
render_mode disable_velocity;

void process() {
	float duration = CUSTOM.y;
	CUSTOM.x += DELTA;
	if (duration <= 0.0 || CUSTOM.x >= duration) {
		ACTIVE = false;
	} else {
		float age = max(CUSTOM.x, 0.0);
		float progress = age / duration;
		COLOR.a = smoothstep(0.0, 0.045, age) * (1.0 - smoothstep(0.27, 1.0, progress));
		if (age > 0.0) {
			vec3 sway = vec3(cos(age * 6.0 + CUSTOM.w), 0.2, sin(age * 6.0 + CUSTOM.w));
			VELOCITY = VELOCITY * exp(-1.9 * DELTA) + sway * (0.28 * DELTA);
			TRANSFORM[3].xyz += VELOCITY * DELTA;
		}
		float size = CUSTOM.z * mix(0.42, 1.45, progress);
		TRANSFORM[0].xyz = vec3(size, 0.0, 0.0);
		TRANSFORM[1].xyz = vec3(0.0, size, 0.0);
		TRANSFORM[2].xyz = vec3(0.0, 0.0, size);
	}
}
