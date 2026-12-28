shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_opaque, ambient_light_disabled;

uniform sampler2D vista_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool use_vista_tex = false;
uniform vec3 sand_base : source_color = vec3(0.840, 0.605, 0.345);
uniform vec3 sand_warm : source_color = vec3(0.775, 0.545, 0.305);
uniform vec3 horizon_sand : source_color = vec3(0.865, 0.625, 0.355);
uniform vec3 shadow_tint : source_color = vec3(0.56, 0.46, 0.38);
uniform vec3 sun_dir = vec3(-0.44, 0.615, 0.654);

// Must match PanoramicDesertVista cylinder in desert_environment.gd
const float VISTA_RADIUS = 66.0;
const float VISTA_CENTER_Z = 10.0;
const float VISTA_Y_BOTTOM = -19.5;
const float VISTA_Y_TOP = 36.5;
const float VISTA_ARC_SPAN = 1.5084175;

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

vec3 sample_vista_exact(vec3 cam_pos, vec3 world_pos, out float out_v) {
	vec3 dir = normalize(world_pos - cam_pos);
	vec2 o = vec2(cam_pos.x, cam_pos.z - VISTA_CENTER_Z);
	vec2 d = dir.xz;
	float a_q = max(dot(d, d), 0.00001);
	float b_q = 2.0 * dot(o, d);
	float c_q = dot(o, o) - VISTA_RADIUS * VISTA_RADIUS;
	float disc = max(b_q * b_q - 4.0 * a_q * c_q, 0.0);
	float t = (-b_q + sqrt(disc)) / (2.0 * a_q);
	vec3 hit = cam_pos + dir * t;

	float ang = atan(hit.x, -(hit.z - VISTA_CENTER_Z));
	float u = clamp(ang / VISTA_ARC_SPAN + 0.5, 0.002, 0.998);
	float raw_v = (VISTA_Y_TOP - hit.y) / (VISTA_Y_TOP - VISTA_Y_BOTTOM);
	out_v = raw_v;
	float v = clamp(raw_v, 0.002, 0.996);

	vec3 exact = texture(vista_tex, vec2(u, v)).rgb;
	// If the foreground ray approaches or exceeds the bottom edge of the backdrop texture,
	// smoothly dissolve into the backdrop's own averaged foreground sand tone (zero vertical streaks!).
	if (raw_v > 0.86) {
		float avg_w = smoothstep(0.86, 1.00, raw_v);
		vec3 avg_sand = (
			texture(vista_tex, vec2(0.22, 0.95)).rgb +
			texture(vista_tex, vec2(0.36, 0.95)).rgb +
			texture(vista_tex, vec2(0.50, 0.95)).rgb +
			texture(vista_tex, vec2(0.64, 0.95)).rgb +
			texture(vista_tex, vec2(0.78, 0.95)).rgb
		) * 0.20;
		exact = mix(exact, avg_sand, avg_w);
	}
	return exact;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float v_coord = 0.85;
	vec3 bg_col = horizon_sand;
	if (use_vista_tex) {
		bg_col = sample_vista_exact(CAMERA_POSITION_WORLD, v_world_pos, v_coord);
	}

	// Subtle procedural desert sand grain & wind ripples near the arena
	float grain_fine = noise2d(v_world_pos.xz * 1.65);
	float ripple = noise2d(vec2(v_world_pos.x * 0.16, v_world_pos.z * 0.55));
	float n = mix(ripple, grain_fine, 0.38);

	// Blend foreground sand seamlessly from the backdrop's own sand palette
	vec3 fg_mod = bg_col * (0.945 + n * 0.095);
	// Very gentle contact grounding under the ribat footprint
	float ribat_dist = length(vec2(v_world_pos.x * 0.80, v_world_pos.z * 1.10));
	float ribat_ao = smoothstep(2.8, 10.5, ribat_dist);
	fg_mod *= mix(0.92, 1.0, ribat_ao);

	// Smoothly dissolve foreground grain/AO into 100% exact backdrop pixel color
	float z_blend = smoothstep(2.5, 13.5, -v_world_pos.z);
	float x_blend = smoothstep(13.0, 27.0, abs(v_world_pos.x));
	float unshaded_blend = clamp(max(z_blend, x_blend * 0.85), 0.0, 1.0);

	// Wide alpha-feather after the color already matches 100%, eliminating any seam
	float z_alpha = 1.0 - smoothstep(11.0, 24.0, -v_world_pos.z);
	float x_alpha = 1.0 - smoothstep(24.0, 42.0, abs(v_world_pos.x));
	float alpha = clamp(z_alpha * x_alpha, 0.0, 1.0);

	vec3 final_col = mix(fg_mod, bg_col, unshaded_blend);

	ALBEDO = final_col * (1.0 - unshaded_blend);
	EMISSION = bg_col * unshaded_blend;
	ALPHA = alpha;
	ROUGHNESS = 0.98;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}

void light() {
	// Only the primary shadow-casting sun modulates the ground so unshadowed sand
	// matches the painted backdrop at exact 1.0x luminance with zero seam.
	vec3 sun_view = normalize((VIEW_MATRIX * vec4(sun_dir, 0.0)).xyz);
	if (dot(normalize(LIGHT), sun_view) > 0.5) {
		float ndl = max(dot(NORMAL, LIGHT), 0.0);
		float lit = ndl * ATTENUATION;
		float band = smoothstep(0.06, 0.26, lit);
		float z_fade = smoothstep(4.5, 14.0, -v_world_pos.z);
		float shadow_mask = mix(band, 1.0, z_fade);
		vec3 shad_mult = clamp(shadow_tint * 1.15, vec3(0.38), vec3(0.78));
		vec3 shade = mix(shad_mult, vec3(1.0), shadow_mask);
		DIFFUSE_LIGHT += shade;
	}
}
