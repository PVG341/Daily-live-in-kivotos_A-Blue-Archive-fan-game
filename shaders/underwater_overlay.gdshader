shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 tint_color : source_color = vec4(0.10, 0.54, 0.64, 1.0);
uniform vec4 deep_tint_color : source_color = vec4(0.04, 0.25, 0.40, 1.0);
uniform float depth_factor : hint_range(0.0, 1.0) = 0.40;
uniform float distortion_strength : hint_range(0.0, 0.02) = 0.0045;
uniform float wave_speed : hint_range(0.0, 5.0) = 1.8;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.38;
uniform float caustic_shimmer : hint_range(0.0, 0.4) = 0.09;

void fragment() {
	float t = TIME * wave_speed;
	float w1 = sin(SCREEN_UV.y * 22.0 + t + SCREEN_UV.x * 8.0);
	float w2 = cos(SCREEN_UV.x * 18.0 - t * 0.85 + SCREEN_UV.y * 6.0);
	float edge_damp = smoothstep(0.0, 0.08, SCREEN_UV.x)
		* smoothstep(1.0, 0.92, SCREEN_UV.x)
		* smoothstep(0.0, 0.08, SCREEN_UV.y)
		* smoothstep(1.0, 0.92, SCREEN_UV.y);
	vec2 uv_off = vec2(w1, w2) * distortion_strength * edge_damp;
	vec2 samp_uv = clamp(SCREEN_UV + uv_off, vec2(0.002), vec2(0.998));
	vec3 col = texture(screen_tex, samp_uv).rgb;

	float df = clamp(depth_factor, 0.0, 1.0);
	vec3 target_tint = mix(tint_color.rgb, deep_tint_color.rgb, df * 0.72);
	col = mix(col, target_tint, mix(0.24, 0.48, df));

	float caust_band = sin(SCREEN_UV.x * 19.0 + SCREEN_UV.y * 7.5 + t * 0.9) * 0.5 + 0.5;
	float caust_fine = cos(SCREEN_UV.x * 29.0 - SCREEN_UV.y * 11.0 - t * 1.15) * 0.5 + 0.5;
	float caust = pow(max(caust_band * caust_fine, 0.0001), 2.2) * smoothstep(0.65, 0.0, SCREEN_UV.y);
	col += tint_color.rgb * caust * caustic_shimmer;

	vec2 v_centered = SCREEN_UV * 2.0 - vec2(1.0);
	float vig = clamp(dot(v_centered, v_centered) * 0.55 * vignette_strength, 0.0, 0.65);
	col = mix(col, deep_tint_color.rgb * 0.35, vig);

	COLOR = vec4(col, 1.0);
}
