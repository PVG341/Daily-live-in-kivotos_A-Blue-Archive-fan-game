shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec4 halo_color : source_color = vec4(1.0, 0.80, 0.45, 1.0);
uniform float intensity : hint_range(0.0, 4.0) = 1.0;
uniform float core_sharpness : hint_range(2.0, 20.0) = 9.0;
uniform float halo_falloff : hint_range(1.0, 6.0) = 2.6;
uniform float camera_offset : hint_range(0.0, 0.6) = 0.22;

void vertex() {
	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz + INV_VIEW_MATRIX[2].xyz * camera_offset;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	mat4 bb_model = mat4(
		INV_VIEW_MATRIX[0] * sx,
		INV_VIEW_MATRIX[1] * sy,
		INV_VIEW_MATRIX[2],
		vec4(world_origin, 1.0)
	);
	MODELVIEW_MATRIX = VIEW_MATRIX * bb_model;
}

void fragment() {
	float d = length(UV * 2.0 - vec2(1.0));
	float mask = smoothstep(1.0, 0.08, d);
	float core = exp(-d * d * core_sharpness);
	float glow = pow(max(1.0 - d, 0.0001), halo_falloff) * 0.65;
	ALBEDO = halo_color.rgb * ((core + glow) * mask * intensity);
	ALPHA = 1.0;
}
