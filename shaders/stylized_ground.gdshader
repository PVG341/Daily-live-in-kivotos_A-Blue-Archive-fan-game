shader_type spatial;
render_mode diffuse_toon, specular_disabled;

global uniform vec4 global_shadow_color;
global uniform vec4 global_fog_color;
global uniform vec4 global_warm_light_color;
global uniform float global_wind_strength;

uniform vec4 ground_dark_color : source_color = vec4(0.24, 0.45, 0.22, 1.0);
uniform vec4 ground_light_color : source_color = vec4(0.34, 0.58, 0.27, 1.0);
uniform vec4 macro_tint_color : source_color = vec4(0.608, 0.714, 0.290, 1.0);
uniform float macro_variation_strength : hint_range(0.0, 1.0) = 0.42;
uniform float macro_variation_scale : hint_range(0.01, 1.0) = 0.14;
uniform float root_ao_tint : hint_range(0.6, 1.0) = 0.92;

uniform float shadow_threshold : hint_range(0.0, 1.0) = 0.45;
uniform float shadow_smoothness : hint_range(0.001, 0.25) = 0.08;
uniform float use_ramp_texture : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D toon_ramp : source_color, repeat_disable, hint_default_white;
uniform float shadow_attenuation_weight : hint_range(0.0, 1.0) = 0.80;

uniform float fog_blend : hint_range(0.0, 1.0) = 0.20;
uniform float fog_start : hint_range(5.0, 150.0) = 34.0;
uniform float fog_end : hint_range(20.0, 250.0) = 160.0;

uniform sampler2D painterly_field_tex : repeat_enable, filter_linear_mipmap;
uniform float use_painterly_field_tex : hint_range(0.0, 1.0) = 0.0;
uniform float painterly_field_scale : hint_range(0.005, 0.5) = 0.045;
uniform float hill_normal_strength : hint_range(0.0, 2.0) = 0.92;
uniform float hill_shadow_min : hint_range(0.0, 1.0) = 0.26;
uniform float hill_shadow_max : hint_range(0.0, 1.0) = 0.84;

uniform sampler2D path_mask_tex : repeat_disable, filter_linear;
uniform vec4 path_mask_bounds = vec4(-24.0, -24.0, 48.0, 48.0);
uniform float use_path_mask : hint_range(0.0, 1.0) = 0.0;
uniform vec4 path_light_color : source_color = vec4(0.84, 0.75, 0.54, 1.0);
uniform vec4 path_dark_color : source_color = vec4(0.68, 0.58, 0.40, 1.0);

uniform float use_global_palette : hint_range(0.0, 1.0) = 1.0;
uniform float wind_strength : hint_range(0.0, 0.5) = 0.09;
uniform float wind_speed : hint_range(0.0, 6.0) = 1.75;
uniform vec2 wind_direction = vec2(1.0, 0.45);
uniform vec2 wind_wave_tiling = vec2(0.35, 1.0);
uniform float wind_distortion : hint_range(0.0, 2.0) = 0.8;
uniform float wind_time_offset : hint_range(0.0, 100.0) = 0.0;
uniform vec4 wind_band_color : source_color = vec4(0.15, 0.42, 0.24, 1.0);
uniform float wind_band_strength : hint_range(0.0, 1.0) = 0.0;

uniform sampler2D cloud_shadow_tex : repeat_enable, filter_linear_mipmap;
uniform float cloud_shadow_strength : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_shadow_scale : hint_range(0.002, 0.1) = 0.018;
uniform vec2 cloud_shadow_speed = vec2(0.010, 0.005);
uniform float cloud_shadow_cutoff : hint_range(0.1, 0.9) = 0.50;
uniform float cloud_shadow_softness : hint_range(0.02, 0.45) = 0.18;

varying vec2 v_world_xz;
varying float v_cam_dist;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float meadow_macro_noise(vec2 world_xz, float scale) {
	float n1 = value_noise(world_xz * scale);
	float n2 = value_noise(world_xz * (scale * 2.15) + vec2(13.7, 7.9));
	return clamp(n1 * 0.68 + n2 * 0.32, 0.0, 1.0);
}

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_xz = world_pos.xz;
	v_cam_dist = length(CAMERA_POSITION_WORLD - world_pos);
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 pf = vec3(0.5, 0.5, 0.5);
	float fine_n = 0.5;
	if (use_painterly_field_tex > 0.5) {
		pf = texture(painterly_field_tex, v_world_xz * painterly_field_scale).rgb;
	} else {
		pf.r = meadow_macro_noise(v_world_xz, macro_variation_scale);
		fine_n = value_noise(v_world_xz * 0.85);
	}

	float path_t = 0.0;
	if (use_path_mask > 0.5) {
		vec2 raw_uv = (v_world_xz - path_mask_bounds.xy) / max(path_mask_bounds.zw, vec2(0.001));
		float in_bounds = step(0.0, raw_uv.x) * step(raw_uv.x, 1.0) * step(0.0, raw_uv.y) * step(raw_uv.y, 1.0);
		float path_raw = texture(path_mask_tex, clamp(raw_uv, vec2(0.0), vec2(1.0))).r * in_bounds;
		path_t = smoothstep(0.22, 0.78, path_raw + (pf.r - 0.5) * 0.16) * in_bounds;
	}

	if (use_painterly_field_tex > 0.5) {
		vec2 hill_xz = (pf.gb * 2.0 - 1.0) * hill_normal_strength * mix(1.0, 0.35, path_t);
		vec3 world_n = normalize(v_world_normal + vec3(hill_xz.x, 0.0, hill_xz.y));
		NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	}

	vec3 meadow_col = mix(
		ground_dark_color.rgb,
		ground_light_color.rgb,
		use_painterly_field_tex > 0.5 ? pf.r : clamp(pf.r * 0.72 + fine_n * 0.28, 0.0, 1.0)
	);
	float tint_amt = use_painterly_field_tex > 0.5
		? smoothstep(0.45, 0.98, pf.r) * macro_variation_strength * 0.55
		: clamp(pf.r * macro_variation_strength * 0.45, 0.0, 0.45);
	meadow_col = mix(meadow_col, macro_tint_color.rgb, clamp(tint_amt, 0.0, 0.65));
	meadow_col *= root_ao_tint;

	float eff_wind = mix(wind_strength, global_wind_strength, use_global_palette);
	if (wind_band_strength > 0.001 && eff_wind > 0.0001) {
		vec2 w_dir = length(wind_direction) > 0.0001 ? normalize(wind_direction) : vec2(1.0, 0.0);
		vec2 across_dir = vec2(-w_dir.y, w_dir.x);
		vec2 wave_uv = vec2(dot(v_world_xz, across_dir), dot(v_world_xz, w_dir)) * (wind_wave_tiling * 0.24);
		float distort = sin(wave_uv.x * 2.1 + wave_uv.y * 1.4) * wind_distortion
			+ cos(wave_uv.x * 3.7 - wave_uv.y * 2.3) * (wind_distortion * 0.55);
		float phase = wave_uv.y * 3.2 - (TIME * wind_speed + wind_time_offset) + distort;
		float wave_band = smoothstep(0.18, 0.86, sin(phase) * 0.5 + 0.5);
		meadow_col = mix(meadow_col, wind_band_color.rgb, clamp(wave_band * wind_band_strength * (1.0 - path_t), 0.0, 0.55));
	}

	vec3 path_col = mix(path_dark_color.rgb, path_light_color.rgb, pf.r);
	vec3 col = mix(meadow_col, path_col, path_t);

	if (fog_blend > 0.001) {
		float fog_t = smoothstep(fog_start, max(fog_start + 1.0, fog_end), v_cam_dist) * fog_blend;
		col = mix(col, global_fog_color.rgb, clamp(fog_t, 0.0, 0.75));
	}
	ALBEDO = col;
}

void light() {
	float raw_ndotl = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float atten = clamp(ATTENUATION, 0.0, 1.0);
	vec3 light_col = LIGHT_COLOR / PI;
	float thresh_shift = shadow_threshold - 0.45;
	float h_min = clamp(hill_shadow_min + thresh_shift, 0.0, 0.92);
	float h_max = clamp(hill_shadow_max + thresh_shift, h_min + 0.04, 1.0);
	float e0 = clamp(shadow_threshold - shadow_smoothness, 0.0, 0.999);
	float e1 = clamp(shadow_threshold + shadow_smoothness, e0 + 0.001, 1.0);

	if (LIGHT_IS_DIRECTIONAL) {
		float hill_lit = smoothstep(h_min, h_max, raw_ndotl);
		float shadow_factor = mix(1.0, atten, shadow_attenuation_weight);
		float band_smooth = smoothstep(e0, e1, shadow_factor);
		float band_ramp = texture(toon_ramp, vec2(shadow_factor, 0.5)).r;
		float cast_lit = mix(band_smooth, band_ramp, step(0.5, use_ramp_texture));
		float cloud_lit = 1.0;
		if (cloud_shadow_strength > 0.001) {
			float c_raw = texture(cloud_shadow_tex, v_world_xz * cloud_shadow_scale + TIME * cloud_shadow_speed).r;
			float c_cov = smoothstep(cloud_shadow_cutoff - cloud_shadow_softness, cloud_shadow_cutoff + cloud_shadow_softness, c_raw);
			cloud_lit = mix(1.0, 1.0 - cloud_shadow_strength, c_cov);
		}
		float final_lit = hill_lit * cast_lit * cloud_lit;

		vec3 shaded = mix(global_shadow_color.rgb, vec3(1.0), final_lit);
		vec3 warm_hint = mix(vec3(1.0), global_warm_light_color.rgb, 0.16 * final_lit);
		DIFFUSE_LIGHT += ALBEDO * shaded * warm_hint * light_col;
	} else {
		float lit_point = smoothstep(e0, e1, raw_ndotl);
		DIFFUSE_LIGHT += ALBEDO * light_col * atten * mix(0.12, 1.0, lit_point);
	}
}
