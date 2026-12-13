shader_type particles;
render_mode disable_velocity;

void start() {
	CUSTOM.w = 0.0;
}

void process() {
	float size = CUSTOM.z;
	CUSTOM.x += DELTA;
	float visibility = step(0.0, CUSTOM.x);
	if (visibility > 0.0) {
		VELOCITY.y -= 10.0 * DELTA;
		vec3 position = TRANSFORM[3].xyz + VELOCITY * DELTA;
		float ground = CUSTOM.y + size * 0.35;
		if (position.y <= ground) {
			position.y = ground;
			if (CUSTOM.w == 0.0) {
				VELOCITY = vec3(VELOCITY.x * 0.32, min(0.45, -VELOCITY.y * 0.13),
					VELOCITY.z * 0.32);
			} else {
				VELOCITY = vec3(0.0);
			}
			CUSTOM.w += DELTA;
		}
		TRANSFORM[3].xyz = position;
		visibility *= 1.0 - smoothstep(0.065, 0.14, CUSTOM.w);
		if (CUSTOM.w >= 0.14) {
			ACTIVE = false;
		}
	}
	float scale = max(0.000001, size * visibility);
	TRANSFORM[0].xyz = normalize(TRANSFORM[0].xyz) * scale;
	TRANSFORM[1].xyz = normalize(TRANSFORM[1].xyz) * scale;
	TRANSFORM[2].xyz = normalize(TRANSFORM[2].xyz) * scale;
}
