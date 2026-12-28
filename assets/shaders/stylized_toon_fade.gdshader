shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_opaque;

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_albedo_texture = false;
uniform vec3 uv1_scale = vec3(1.0, 1.0, 1.0);
uniform bool use_triplanar = false;
uniform float alpha : hint_range(0.0, 1.0) = 1.0;

varying vec3 v_obj_pos;
varying vec3 v_obj_normal;

void vertex() {
	vec3 obj_scale = vec3(
		length(MODEL_MATRIX[0].xyz),
		length(MODEL_MATRIX[1].xyz),
		length(MODEL_MATRIX[2].xyz)
	);
	v_obj_pos = VERTEX * obj_scale;
	v_obj_normal = normalize(NORMAL / max(obj_scale, vec3(0.0001)));
}

vec3 sample_triplanar(sampler2D tex, vec3 wpos, vec3 wnrm, vec3 scale_v) {
	vec3 blend = abs(wnrm);
	blend = max(blend - 0.2, vec3(0.001));
	blend /= (blend.x + blend.y + blend.z);
	vec3 p = wpos * scale_v;
	return texture(tex, p.zy).rgb * blend.x + texture(tex, p.xz).rgb * blend.y + texture(tex, p.xy).rgb * blend.z;
}

void fragment() {
	vec3 base_col = albedo_color.rgb;
	if (use_albedo_texture) {
		if (use_triplanar) {
			base_col *= sample_triplanar(albedo_texture, v_obj_pos, v_obj_normal, uv1_scale);
		} else {
			base_col *= texture(albedo_texture, UV * uv1_scale.xy).rgb;
		}
	}
	ALBEDO = base_col;
	ROUGHNESS = 0.9;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	ALPHA = alpha;
}
