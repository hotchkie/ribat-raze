shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_opaque;

uniform vec3 sand_base : source_color = vec3(0.880, 0.590, 0.275);
uniform vec3 sand_warm : source_color = vec3(0.815, 0.530, 0.235);
uniform vec3 horizon_sand : source_color = vec3(0.911, 0.615, 0.291);
uniform vec3 shadow_tint : source_color = vec3(0.46, 0.34, 0.24);

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Subtle procedural desert sand grain near the arena
	float grain_fine = noise2d(v_world_pos.xz * 1.45);
	float grain_soft = noise2d(vec2(v_world_pos.x * 0.14, v_world_pos.z * 0.38));
	float n = mix(grain_soft, grain_fine, 0.35);
	vec3 local_sand = mix(sand_warm, sand_base, 0.32 + n * 0.56);

	// Soft subtle contact grounding under the ribat footprint
	float ribat_dist = length(vec2(v_world_pos.x * 0.82, v_world_pos.z * 1.15));
	float ribat_ao = smoothstep(3.0, 10.5, ribat_dist);
	local_sand *= mix(0.92, 1.0, ribat_ao);

	// Smoothly transition into exact unshaded painted backdrop sand color before alpha-feathering out
	float z_color_blend = smoothstep(3.0, 16.0, -v_world_pos.z);
	float x_color_blend = smoothstep(14.0, 30.0, abs(v_world_pos.x));
	float unshaded_blend = clamp(max(z_color_blend, x_color_blend * 0.85), 0.0, 1.0);

	// Wide, completely seamless alpha-feather fade so NO dividing line ever appears
	float z_alpha = 1.0 - smoothstep(10.0, 26.0, -v_world_pos.z);
	float x_alpha = 1.0 - smoothstep(24.0, 44.0, abs(v_world_pos.x));
	float alpha = clamp(z_alpha * x_alpha, 0.0, 1.0);

	ALBEDO = local_sand * (1.0 - unshaded_blend);
	EMISSION = horizon_sand * unshaded_blend;
	ALPHA = alpha;
	ROUGHNESS = 0.98;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}

void light() {
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	float lit = ndl * ATTENUATION;
	float band = smoothstep(0.06, 0.24, lit);
	float z_fade = smoothstep(6.0, 18.0, -v_world_pos.z);
	vec3 shad_irrad = shadow_tint;
	vec3 lit_irrad  = vec3(0.96, 0.94, 0.92);
	vec3 irrad = mix(shad_irrad, lit_irrad, mix(band, 1.0, z_fade * 0.9));
	DIFFUSE_LIGHT += irrad * LIGHT_COLOR * 0.42;
}
