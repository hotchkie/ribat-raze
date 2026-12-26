shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_albedo_texture = false;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_normal_texture = false;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.85;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.90;
uniform vec3 uv1_scale = vec3(1.0, 1.0, 1.0);
uniform bool use_triplanar = false;

uniform vec3 shadow_tint : source_color = vec3(0.36, 0.22, 0.14); // Warm umber shadow band
uniform vec3 mid_tint : source_color = vec3(0.76, 0.70, 0.64);
uniform vec3 highlight_tint : source_color = vec3(0.98, 0.93, 0.86);
uniform vec3 rim_color : source_color = vec3(1.0, 0.88, 0.66);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.14;
uniform vec3 emission_color : source_color = vec3(0.0, 0.0, 0.0);
uniform float emission_energy : hint_range(0.0, 4.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 sample_triplanar(sampler2D tex, vec3 wpos, vec3 wnrm, vec3 scale_v) {
	vec3 blend = abs(wnrm);
	blend = max(blend - 0.2, vec3(0.001));
	blend /= (blend.x + blend.y + blend.z);
	vec3 p = wpos * scale_v;
	vec3 cx = texture(tex, p.zy).rgb;
	vec3 cy = texture(tex, p.xz).rgb;
	vec3 cz = texture(tex, p.xy).rgb;
	return cx * blend.x + cy * blend.y + cz * blend.z;
}

void fragment() {
	vec3 base_col = albedo_color.rgb;
	if (use_albedo_texture) {
		if (use_triplanar) {
			base_col *= sample_triplanar(albedo_texture, v_world_pos, v_world_normal, uv1_scale);
		} else {
			base_col *= texture(albedo_texture, UV * uv1_scale.xy).rgb;
		}
	}
	ALBEDO = base_col;
	ROUGHNESS = roughness_val;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	if (use_normal_texture && !use_triplanar) {
		NORMAL_MAP = texture(normal_texture, UV * uv1_scale.xy).rgb;
		NORMAL_MAP_DEPTH = normal_strength;
	}
	EMISSION = emission_color * emission_energy;
}

void light() {
	// 3-band warm stylized cel/toon irradiance (Godot multiplies by ALBEDO automatically!)
	float ndl = dot(NORMAL, LIGHT);
	float lit = ndl * ATTENUATION;

	float band_mid = smoothstep(0.04, 0.16, lit);
	float band_hi  = smoothstep(0.54, 0.66, lit);

	vec3 irrad = mix(shadow_tint, mid_tint, band_mid);
	irrad = mix(irrad, highlight_tint, band_hi);

	// Subtle warm rim light on sunlit edge
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = smoothstep(0.66, 0.90, 1.0 - ndv) * band_mid * rim_strength;

	DIFFUSE_LIGHT += (irrad + rim_color * rim) * LIGHT_COLOR * 0.50;
}
