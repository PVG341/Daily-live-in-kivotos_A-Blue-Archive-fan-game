shader_type spatial;
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

uniform vec4 fog_color : source_color = vec4(0.055, 0.345, 0.435, 1.0);
uniform vec4 shallow_tint : source_color = vec4(0.14, 0.62, 0.68, 1.0);
uniform vec3 absorption_coeffs = vec3(0.36, 0.13, 0.08);
uniform float fog_start_dist : hint_range(0.0, 20.0) = 1.2;
uniform float fog_density : hint_range(0.0, 1.0) = 0.14;
uniform float distortion_strength : hint_range(0.0, 0.015) = 0.0022;
uniform float wave_speed : hint_range(0.0, 5.0) = 1.45;
uniform float top_shimmer_strength : hint_range(0.0, 0.4) = 0.06;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.22;
uniform float depth_factor : hint_range(0.0, 1.0) = 0.45;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float t = TIME * wave_speed;
	float w1 = sin(SCREEN_UV.y * 20.0 + t + SCREEN_UV.x * 7.0);
	float w2 = cos(SCREEN_UV.x * 16.0 - t * 0.85 + SCREEN_UV.y * 5.5);
	float edge_damp = smoothstep(0.0, 0.08, SCREEN_UV.x)
		* smoothstep(1.0, 0.92, SCREEN_UV.x)
		* smoothstep(0.0, 0.08, SCREEN_UV.y)
		* smoothstep(1.0, 0.92, SCREEN_UV.y);
	vec2 samp_uv = clamp(SCREEN_UV + vec2(w1, w2) * distortion_strength * edge_damp, vec2(0.002), vec2(0.998));

	vec3 scene_col = texture(screen_tex, samp_uv).rgb;
	float depth_raw = texture(depth_tex, samp_uv).r;

	float scene_dist = 45.0;
	if (depth_raw > 0.00001) {
		vec3 ndc = vec3(samp_uv * 2.0 - 1.0, depth_raw);
		vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
		view_pos.xyz /= (abs(view_pos.w) > 0.00001 ? view_pos.w : 0.00001);
		scene_dist = clamp(length(view_pos.xyz), 0.0, 80.0);
	}

	// Beer-Lambert Law: red wavelength attenuates ~3-4x faster than green/blue underwater.
	vec3 transmittance = exp(-scene_dist * max(absorption_coeffs, vec3(0.0)));
	vec3 absorbed = scene_col * transmittance;

	float fog_t = 1.0 - exp(-max(0.0, scene_dist - fog_start_dist) * fog_density);
	vec3 eff_fog = mix(shallow_tint.rgb, fog_color.rgb, clamp(0.45 + clamp(depth_factor, 0.0, 1.0) * 0.45, 0.0, 1.0));
	vec3 final_col = mix(absorbed, eff_fog, clamp(fog_t, 0.0, 0.94));

	float top_band = smoothstep(0.62, 0.0, SCREEN_UV.y);
	float s1 = sin(SCREEN_UV.x * 18.0 + SCREEN_UV.y * 6.5 + t * 0.9) * 0.5 + 0.5;
	float s2 = cos(SCREEN_UV.x * 27.0 - SCREEN_UV.y * 9.0 - t * 1.1) * 0.5 + 0.5;
	float top_shimmer = pow(max(s1 * s2, 0.0001), 2.4) * top_band * top_shimmer_strength;
	final_col += shallow_tint.rgb * top_shimmer;

	vec2 v_centered = SCREEN_UV * 2.0 - vec2(1.0);
	float vig = clamp(dot(v_centered, v_centered) * 0.52 * vignette_strength, 0.0, 0.55);
	final_col = mix(final_col, fog_color.rgb * 0.35, vig);

	ALBEDO = final_col;
	ALPHA = 1.0;
}
