// Interior surface shader for code-built box pieces (Building / BuildingCore / StaticGeo).
//
// The boxes have no usable UVs, so textures are projected in WORLD space along the
// face's dominant axis (pieces are axis aligned):
//   side faces   -> side_* set, u along the wall, v = height (one tile = one floor)
//   top faces    -> top_* set    (floor finish: slab top = floor of the storey above)
//   bottom faces -> bottom_* set (ceiling finish: slab bottom = ceiling of this storey)
// With top_bottom_enabled = false every face uses the side set.
// face_enabled: faces whose normal points along face_dir use the face_* set instead
// (one finished side of a layered wall piece; the other faces keep the side set).
//
// Walls: the albedo alpha is a paint mask (1 = painted, may be tinted; 0 = bare material).
// The wall colour is split at dado_height above each floor (floor_height / floor_offset),
// with a painted line and an optional baseboard, all measured in world height so they
// line up across stacked wall pieces.
//
// damage (0..1) reveals cracks from crack_map (visible where mask > 1 - damage).
// grime_map adds low-frequency tone variation at a large world scale to hide tiling.
//
// baked_projection (fallen debris, FloorDebris): the projection uses the world position and
// orientation the surface had before it broke, so a fallen cell keeps its finish. Per vertex,
// CUSTOM0.xyz = original world position, CUSTOM0.w = crack amount (like fracture_damage),
// CUSTOM1 = quaternion (x, y, z, w) rotating mesh-space directions to the original world frame.
// CUSTOM2 = original world impact center and plane normal axis (1 = X, 2 = Y, 3 = Z).
// Lighting still uses the current orientation.
//
// Textures: tools/blender/interior_kit (AGENTS.md section 9). Normal maps are OpenGL
// style and may be imported as 2-channel (RGTC), so Z is reconstructed.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

group_uniforms side;
uniform sampler2D side_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D side_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D side_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 side_tile = vec2(2.8, 3.075);
uniform vec4 side_tint : source_color = vec4(1.0);

group_uniforms dado;
uniform bool dado_enabled = false;
uniform vec4 dado_tint : source_color = vec4(0.62, 0.64, 0.65, 1.0);
uniform float dado_height = 1.1;
uniform vec4 dado_line_color : source_color = vec4(0.3, 0.33, 0.36, 1.0);
uniform float dado_line_width = 0.035;
uniform float baseboard_height = 0.0;
uniform vec4 baseboard_color : source_color = vec4(0.14, 0.13, 0.12, 1.0);
uniform float floor_height = 3.075;
uniform float floor_offset = 0.0;

group_uniforms top_bottom;
uniform bool top_bottom_enabled = false;
uniform sampler2D top_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D top_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D top_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 top_tile = vec2(2.4, 2.4);
uniform vec4 top_tint : source_color = vec4(1.0);
uniform sampler2D bottom_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bottom_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bottom_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 bottom_tile = vec2(2.4, 2.4);
uniform vec4 bottom_tint : source_color = vec4(1.0);

group_uniforms face;
uniform bool face_enabled = false;
uniform vec3 face_dir = vec3(0.0, 0.0, 1.0);
uniform sampler2D face_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D face_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D face_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 face_tile = vec2(2.8, 3.075);
uniform vec4 face_tint : source_color = vec4(1.0);
// Dado / baseboard go on the face set (true, e.g. a finished room side) or stay on the side set
// (false, e.g. a painted wall whose other side is the facade).
uniform bool trim_on_face = true;

group_uniforms wear;
uniform float normal_strength = 1.0;
uniform sampler2D grime_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float grime_scale = 8.0;
uniform float grime_strength = 0.3;
uniform sampler2D crack_map : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform float crack_scale = 2.0;
uniform float damage : hint_range(0.0, 1.0) = 0.0;
instance uniform float fracture_damage = 0.0;
instance uniform vec4 fracture_impact = vec4(0.0);
uniform vec4 crack_color : source_color = vec4(0.10, 0.09, 0.085, 1.0);

group_uniforms debris;
uniform bool baked_projection = false;

varying vec3 v_wpos;
varying vec3 v_wnrm;
varying vec4 v_rot;
varying float v_baked_damage;
varying flat vec4 v_baked_impact;

vec3 rotate_by(vec4 q, vec3 v) {
	return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

void vertex() {
	v_baked_impact = CUSTOM2;
	if (baked_projection) {
		v_wpos = CUSTOM0.xyz;
		v_baked_damage = CUSTOM0.w;
		v_rot = CUSTOM1;
		v_wnrm = normalize(rotate_by(CUSTOM1, NORMAL));
	} else {
		v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
		v_rot = vec4(0.0, 0.0, 0.0, 1.0);
		v_baked_damage = 0.0;
	}
}

vec3 decode_normal(vec3 c) {
	vec2 xy = (c.rg * 2.0 - 1.0) * normal_strength;
	return normalize(vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy)))));
}

// The angular sectors form outward cracks. Irregular cross-links join them as damage grows.
float impact_web(vec2 offset, float loss, float seed, float aa) {
	float radius = length(offset);
	float angle = atan(offset.y, offset.x + 0.000001) + seed;
	float warp = 0.018 * sin(radius * 37.0) + 0.011 * sin(radius * 91.0 + seed);
	float sectors = angle * (9.0 / TAU) + warp / max(0.09, radius);
	float spoke = mod(floor(sectors + 0.5), 9.0);
	float rank = mod(spoke * 4.0, 9.0);
	float growth = smoothstep(0.23 + rank * 0.067, 0.49 + rank * 0.06, loss);
	float reach = growth * (0.67 + 0.45 * fract(spoke * 0.618));
	float spoke_distance = abs(fract(sectors + 0.5) - 0.5) * radius * (TAU / 9.0);
	float width = mix(0.004, 0.017, loss) * mix(1.0, 0.35, radius);
	float radial = (1.0 - smoothstep(width, width + aa, spoke_distance))
		* (1.0 - smoothstep(reach * 0.82, reach + aa, radius)) * growth;

	float links = 0.0;
	for (int ring = 0; ring < 3; ring++) {
		float i = float(ring);
		float sector = mod(floor(sectors), 9.0);
		float arc = fract(sectors);
		float link_growth = smoothstep(0.39 + i * 0.15, 0.62 + i * 0.15, loss);
		float link_radius = 0.15 + i * 0.20
			+ (0.027 + i * 0.008) * sin(angle * 3.0 + i * 1.7)
			- (0.025 + i * 0.008) * (1.0 - abs(arc * 2.0 - 1.0))
			+ 0.009 * sin(angle * 17.0 - i);
		float link_width = width * 0.66;
		float link = 1.0 - smoothstep(link_width, link_width + aa, abs(radius - link_radius));
		float reveal = smoothstep(0.0, 0.18,
			link_growth - 0.7 * fract(sector * 0.618 + i * 0.37) - arc * 0.18);
		links = max(links, link * reveal * min(1.0, link_width / aa));
	}
	return max(radial * min(1.0, width / aa), links);
}

void fragment() {
	vec3 n = normalize(v_wnrm);
	vec3 an = abs(n);
	// Projection: planar coordinates in meters (u right, v up as seen facing the surface)
	// and the matching world tangent frame.
	int kind = 0; // 0 side, 1 top, 2 bottom, 3 face
	vec2 p;
	vec3 t_axis;
	vec3 b_axis;
	if (an.y >= an.x && an.y >= an.z) {
		float s = sign(n.y);
		p = vec2(v_wpos.x, -v_wpos.z * s);
		t_axis = vec3(1.0, 0.0, 0.0);
		b_axis = vec3(0.0, 0.0, -s);
		kind = s > 0.0 ? 1 : 2;
	} else if (an.x >= an.z) {
		float s = sign(n.x);
		p = vec2(-v_wpos.z * s, v_wpos.y - floor_offset);
		t_axis = vec3(0.0, 0.0, -s);
		b_axis = vec3(0.0, 1.0, 0.0);
	} else {
		float s = sign(n.z);
		p = vec2(v_wpos.x * s, v_wpos.y - floor_offset);
		t_axis = vec3(s, 0.0, 0.0);
		b_axis = vec3(0.0, 1.0, 0.0);
	}
	if (!top_bottom_enabled) {
		kind = 0;
	}
	if (face_enabled && dot(n, face_dir) > 0.5) {
		kind = 3;
	}

	vec4 alb;
	vec3 nrm_c;
	vec3 orm;
	vec4 tint;
	if (kind == 1) {
		vec2 uv = vec2(p.x / top_tile.x, -p.y / top_tile.y);
		alb = texture(top_albedo, uv);
		nrm_c = texture(top_normal, uv).rgb;
		orm = texture(top_orm, uv).rgb;
		tint = top_tint;
	} else if (kind == 2) {
		vec2 uv = vec2(p.x / bottom_tile.x, -p.y / bottom_tile.y);
		alb = texture(bottom_albedo, uv);
		nrm_c = texture(bottom_normal, uv).rgb;
		orm = texture(bottom_orm, uv).rgb;
		tint = bottom_tint;
	} else if (kind == 3) {
		vec2 uv = vec2(p.x / face_tile.x, -p.y / face_tile.y);
		alb = texture(face_albedo, uv);
		nrm_c = texture(face_normal, uv).rgb;
		orm = texture(face_orm, uv).rgb;
		tint = face_tint;
	} else {
		vec2 uv = vec2(p.x / side_tile.x, -p.y / side_tile.y);
		alb = texture(side_albedo, uv);
		nrm_c = texture(side_normal, uv).rgb;
		orm = texture(side_orm, uv).rgb;
		tint = side_tint;
	}

	float h = mod(v_wpos.y - floor_offset, floor_height);
	// Dado / baseboard belong to the finish: the face set when it is enabled, else the side set.
	int finish_kind = (face_enabled && trim_on_face) ? 3 : 0;
	float is_side = kind == finish_kind && an.y < 0.5 ? 1.0 : 0.0;
	if (dado_enabled && is_side > 0.5) {
		float aa = fwidth(h) * 1.5;
		float lower = 1.0 - smoothstep(dado_height - aa, dado_height + aa, h);
		tint = mix(tint, dado_tint, lower);
		float line = 1.0 - smoothstep(dado_line_width * 0.5 - aa, dado_line_width * 0.5 + aa,
				abs(h - dado_height));
		tint = mix(tint, dado_line_color, line);
	}
	vec3 col = mix(alb.rgb, alb.rgb * tint.rgb, alb.a);
	if (baseboard_height > 0.0 && is_side > 0.5) {
		float bb = 1.0 - step(baseboard_height, h);
		col = mix(col, baseboard_color.rgb * (0.85 + 0.3 * alb.r), bb);
		orm.g = mix(orm.g, 0.45, bb);
	}

	vec2 gp = (kind == 0 || kind == 3) ? vec2(p.x, v_wpos.y) : v_wpos.xz;
	float g = texture(grime_map, gp / grime_scale).r;
	col *= 1.0 + (g - 0.5) * 2.0 * grime_strength;

	float cell_damage = max(fracture_damage, v_baked_damage);
	float crack_aa = max(0.001, length(fwidth(v_wpos)) * 0.55);
	if (damage > 0.0 || cell_damage > 0.0) {
		float c = texture(crack_map, p / crack_scale).r;
		float vis = smoothstep(1.0 - damage, 1.0 - damage + 0.12, c);
		if (cell_damage > 0.0) {
			// Reveal the strongest cracks on the first hit, then widen and darken them.
			float edge = mix(0.65, 0.12, cell_damage);
			float cracks = smoothstep(edge, edge + 0.14, c);
			vis = max(vis, cracks * sqrt(cell_damage));
			vec4 impact = baked_projection ? v_baked_impact : fracture_impact;
			if (cell_damage > 0.23 && impact.w > 0.0) {
				vec3 delta = v_wpos - impact.xyz;
				vec2 offset = impact.w == 1.0 ? delta.yz
					: (impact.w == 2.0 ? delta.xz : delta.xy);
				float face_weight = impact.w == 1.0 ? an.x : (impact.w == 2.0 ? an.y : an.z);
				float seed = fract(dot(impact.xyz, vec3(0.071, 0.113, 0.031))) * TAU;
				if (face_weight > 0.5 && dot(offset, offset) < 1.44) {
					vis = max(vis, impact_web(offset, cell_damage, seed, crack_aa));
				}
			}
		}
		float darkening = max(damage * 0.15, cell_damage * 0.34);
		col = mix(col * (1.0 - darkening), crack_color.rgb, vis);
		orm.r *= 1.0 - vis * 0.6;
		orm.g = mix(orm.g, 1.0, vis);
	}

	vec3 tn = decode_normal(nrm_c);
	vec3 wn = normalize(t_axis * tn.x + b_axis * tn.y + n * tn.z);
	if (baked_projection) {
		// Original world frame -> mesh space -> current world.
		vec3 mesh_n = rotate_by(vec4(-v_rot.xyz, v_rot.w), wn);
		wn = normalize((MODEL_MATRIX * vec4(mesh_n, 0.0)).xyz);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ALBEDO = col;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
}
