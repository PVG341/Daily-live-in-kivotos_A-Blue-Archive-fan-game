shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

uniform vec4 ray_color : source_color = vec4(0.68, 0.98, 0.94, 1.0);
uniform float ray_intensity : hint_range(0.0, 1.5) = 0.42;
uniform float scroll_speed : hint_range(0.0, 2.0) = 0.35;
uniform float ray_phase : hint_range(0.0, 6.283) = 0.0;
uniform float sway_speed : hint_range(0.0, 3.0) = 1.05;
uniform float sway_amplitude : hint_range(0.0, 0.5) = 0.18;
uniform float ripple_distortion : hint_range(0.0, 0.3) = 0.085;

void vertex() {
	float depth_t = clamp(0.5 - VERTEX.y * 0.3125, 0.0, 1.0);
	float w1 = sin(TIME * sway_speed + ray_phase + depth_t * 2.6);
	float w2 = cos(TIME * (sway_speed * 0.68) + ray_phase * 1.43 - depth_t * 1.85);
	float drift = mix(0.32, 1.0, depth_t);
	VERTEX.x += (w1 * 0.65 + w2 * 0.35) * sway_amplitude * drift;
	VERTEX.z += (w2 * 0.55 - w1 * 0.45) * sway_amplitude * 0.65 * drift;
}

void fragment() {
	float u = clamp(UV.x, 0.0, 1.0);
	float v = clamp(UV.y, 0.0, 1.0);
	float wave_warp = sin(v * 5.2 - TIME * (sway_speed * 1.25) + ray_phase) * ripple_distortion
		+ cos(v * 8.4 + TIME * (sway_speed * 0.85) + ray_phase * 1.7) * (ripple_distortion * 0.45);
	float u_w = clamp(u + wave_warp, 0.0, 1.0);
	float edge_x = pow(max(sin(u_w * PI), 0.0001), 2.6);
	float s1 = 0.5 + 0.5 * sin(u_w * 15.70796 + ray_phase - TIME * scroll_speed * 1.45 - v * 2.2);
	float s2 = 0.5 + 0.5 * sin(u_w * 23.56194 - ray_phase * 1.37 + TIME * scroll_speed * 1.05 - v * 3.4);
	float striation = mix(0.28, 1.0, pow(clamp(s1 * 0.62 + s2 * 0.38, 0.0, 1.0), 1.35));
	float beam = edge_x * striation;
	float vert = smoothstep(0.02, 0.45, v) * smoothstep(1.0, 0.72, v);
	float pulse = 0.72 + 0.28 * sin(TIME * (scroll_speed * 1.35) - v * 3.8 + u_w * 6.28318 + ray_phase);
	float view_fade = pow(max(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0001), 0.65);

	float fade = beam * vert * pulse * view_fade;
	float out_alpha = clamp(fade * ray_intensity, 0.0, 1.0);
	ALBEDO = ray_color.rgb;
	ALPHA = out_alpha;
}
