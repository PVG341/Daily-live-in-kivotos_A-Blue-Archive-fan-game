shader_type spatial;
render_mode cull_front, unshaded;

uniform vec4 outline_color : source_color = vec4(0.14, 0.13, 0.22, 1.0);
uniform float outline_width : hint_range(0.0, 0.05) = 0.0045;
uniform float distance_fade_enabled : hint_range(0.0, 1.0) = 0.0;
uniform float fade_start_dist : hint_range(1.0, 30.0) = 3.0;
uniform float fade_end_dist : hint_range(5.0, 80.0) = 22.0;
uniform float min_width_scale : hint_range(0.0, 1.0) = 0.20;

void vertex() {
	float width_scale = 1.0;
	if (distance_fade_enabled > 0.5) {
		vec3 view_pos = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float cam_dist = length(view_pos);
		float t = clamp((cam_dist - fade_start_dist) / max(0.001, fade_end_dist - fade_start_dist), 0.0, 1.0);
		width_scale = mix(1.0, min_width_scale, t);
	}
	VERTEX += NORMAL * (outline_width * width_scale);
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
