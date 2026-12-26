shader_type spatial;
render_mode cull_front, unshaded, depth_draw_opaque;

uniform vec4 outline_color : source_color = vec4(0.141, 0.082, 0.043, 1.0); // #24150B dark umber
uniform float outline_width : hint_range(0.0, 0.12) = 0.022;
uniform float distance_scale : hint_range(0.0, 0.02) = 0.0008;

void vertex() {
	vec3 view_pos = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float cam_dist = length(view_pos);
	float w = outline_width + clamp((cam_dist - 6.0) * distance_scale, 0.0, 0.018);

	// Compensate for non-uniform model scaling so outline thickness stays crisp in world units
	vec3 scale_vec = vec3(
		length(MODEL_MATRIX[0].xyz),
		length(MODEL_MATRIX[1].xyz),
		length(MODEL_MATRIX[2].xyz)
	);
	vec3 inv_scale = 1.0 / max(scale_vec, vec3(0.001));
	VERTEX += normalize(NORMAL) * w * inv_scale;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
