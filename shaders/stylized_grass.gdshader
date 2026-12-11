shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;

global uniform vec4 global_shadow_color;
global uniform vec4 global_fog_color;
global uniform vec4 global_warm_light_color;
global uniform float global_wind_strength;

uniform vec4 root_color : source_color = vec4(0.227, 0.431, 0.208, 1.0);
uniform vec4 tip_color : source_color = vec4(0.533, 0.769, 0.286, 1.0);
uniform vec4 macro_tint_color : source_color = vec4(0.72, 0.85, 0.32, 1.0);
uniform float macro_variation_strength : hint_range(0.0, 1.0) = 0.42;
uniform float macro_variation_scale : hint_range(0.01, 1.0) = 0.14;
uniform float gradient_power : hint_range(0.2, 4.0) = 0.88;
uniform float root_ao_strength : hint_range(0.0, 0.5) = 0.16;

uniform float use_upward_normal : hint_range(0.0, 1.0) = 1.0;
uniform float use_global_palette : hint_range(0.0, 1.0) = 1.0;

uniform float wind_strength : hint_range(0.0, 0.5) = 0.09;
uniform float wind_speed : hint_range(0.0, 6.0) = 1.75;
uniform vec2 wind_direction = vec2(1.0, 0.45);
uniform float wind_time_offset : hint_range(0.0, 100.0) = 0.0;

uniform float fade_start : hint_range(5.0, 120.0) = 34.0;
uniform float fade_end : hint_range(8.0, 180.0) = 65.0;

uniform vec4 shadow_color : source_color = vec4(0.46, 0.50, 0.74, 1.0);
uniform float shadow_threshold : hint_range(0.0, 1.0) = 0.45;
uniform float shadow_smoothness : hint_range(0.001, 0.25) = 0.08;
uniform float use_ramp_texture : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D toon_ramp : source_color, repeat_disable, hint_default_white;
uniform float shadow_attenuation_weight : hint_range(0.0, 1.0) = 0.78;

uniform float fog_blend : hint_range(0.0, 1.0) = 0.20;
uniform float fog_start : hint_range(5.0, 150.0) = 34.0;
uniform float fog_end : hint_range(20.0, 250.0) = 160.0;

uniform sampler2D painterly_field_tex : repeat_enable, filter_linear_mipmap;
uniform float use_painterly_field_tex : hint_range(0.0, 1.0) = 0.0;
uniform float painterly_field_scale : hint_range(0.005, 0.5) = 0.045;
uniform float hill_normal_strength : hint_range(0.0, 2.0) = 0.92;
uniform vec2 wind_wave_tiling = vec2(0.35, 1.0);
uniform float wind_distortion : hint_range(0.0, 2.0) = 0.8;
uniform float static_lean_amount : hint_range(0.0, 0.6) = 0.22;
uniform vec4 wind_band_color : source_color = vec4(0.10, 0.36, 0.23, 1.0);
uniform float wind_band_strength : hint_range(0.0, 1.0) = 0.36;
uniform vec4 path_blend_color : source_color = vec4(0.76, 0.71, 0.56, 1.0);
uniform float blade_gradient_strength : hint_range(0.0, 0.6) = 0.24;
uniform float hill_shadow_min : hint_range(0.0, 1.0) = 0.26;
uniform float hill_shadow_max : hint_range(0.0, 1.0) = 0.84;
uniform float tier_width_boost : hint_range(0.5, 2.0) = 1.0;
uniform float view_widen_amount : hint_range(0.0, 0.15) = 0.048;

uniform sampler2D cloud_shadow_tex : repeat_enable, filter_linear_mipmap;
uniform float cloud_shadow_strength : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_shadow_scale : hint_range(0.002, 0.1) = 0.018;
uniform vec2 cloud_shadow_speed = vec2(0.010, 0.005);
uniform float cloud_shadow_cutoff : hint_range(0.1, 0.9) = 0.50;
uniform float cloud_shadow_softness : hint_range(0.02, 0.45) = 0.18;

uniform float lod_fade_enable : hint_range(0.0, 1.0) = 0.0;
uniform float lod0_fade_radius : hint_range(5.0, 60.0) = 15.0;
uniform float lod1_fade_radius : hint_range(10.0, 90.0) = 33.0;
uniform float lod1_rank_cutoff : hint_range(0.0, 1.0) = 0.40;
uniform float lod2_rank_cutoff : hint_range(0.0, 1.0) = 0.17;

varying float v_height_t;
varying vec2 v_world_xz;
varying float v_wind_map;
varying float v_cam_dist;
varying float v_edge_blend;
varying float v_tuft_seed;
varying vec2 v_terrain_n_xz;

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
	float h = clamp(UV.y, 0.0, 1.0);
	v_height_t = h;

	v_edge_blend = clamp(INSTANCE_CUSTOM.r, 0.0, 1.0);
	float tuft_rank = clamp(INSTANCE_CUSTOM.g, 0.0, 1.0);
	v_tuft_seed = fract(tuft_rank * 97.31);
	v_terrain_n_xz = dot(INSTANCE_CUSTOM.ba, INSTANCE_CUSTOM.ba) > 0.0001
		? (INSTANCE_CUSTOM.ba * 2.0 - 1.0)
		: vec2(0.0);

	vec3 inst_root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float cam_dist = length(CAMERA_POSITION_WORLD - inst_root);
	v_cam_dist = cam_dist;

	float dist_scale = 1.0 - smoothstep(fade_start, max(fade_start + 1.0, fade_end), cam_dist);
	float sprout_scale = 1.0;
	if (lod_fade_enable > 0.5) {
		if (tuft_rank >= lod1_rank_cutoff) {
			float t = clamp((tuft_rank - lod1_rank_cutoff) / max(1.0 - lod1_rank_cutoff, 0.001), 0.0, 1.0);
			float d_thr = lod0_fade_radius + (t - 0.5) * 5.0;
			sprout_scale = smoothstep(d_thr + 2.2, d_thr - 2.2, cam_dist);
		} else if (tuft_rank >= lod2_rank_cutoff) {
			float t = clamp((tuft_rank - lod2_rank_cutoff) / max(lod1_rank_cutoff - lod2_rank_cutoff, 0.001), 0.0, 1.0);
			float d_thr = lod1_fade_radius + (t - 0.5) * 6.4;
			sprout_scale = smoothstep(d_thr + 2.8, d_thr - 2.8, cam_dist);
		}
	}
	float combined_scale = dist_scale * sprout_scale;
	float inst_h_scale = clamp(length(MODEL_MATRIX[1].xyz), 0.15, 2.5);
	VERTEX.xz *= tier_width_boost;
	VERTEX *= combined_scale;

	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_xz = world_pos.xz;
	v_wind_map = 0.0;

	vec2 dir = length(wind_direction) > 0.0001 ? normalize(wind_direction) : vec2(1.0, 0.0);
	mat4 inv_model = inverse(MODEL_MATRIX);

	if (view_widen_amount > 0.0005 && combined_scale > 0.001) {
		vec3 blade_r_local = vec3(COLOR.r * 2.0 - 1.0, 0.0, COLOR.g * 2.0 - 1.0);
		if (dot(blade_r_local, blade_r_local) > 0.01) {
			vec3 blade_r_raw = (MODEL_MATRIX * vec4(blade_r_local, 0.0)).xyz;
			vec3 cam_r_raw = vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z);
			vec3 view_raw = CAMERA_POSITION_WORLD - inst_root;
			if (dot(blade_r_raw, blade_r_raw) > 0.0001 && dot(cam_r_raw, cam_r_raw) > 0.0001 && dot(view_raw, view_raw) > 0.0001) {
				vec3 blade_r_world = normalize(blade_r_raw);
				vec3 cam_r_world = normalize(cam_r_raw);
				vec3 view_dir = normalize(view_raw);
				float side_sign = (UV.x - 0.5) * 2.0;
				float flip = dot(blade_r_world, cam_r_world) >= 0.0 ? 1.0 : -1.0;
				float edge_on = 1.0 - abs(dot(blade_r_world, cam_r_world));
				float horizon_factor = clamp(1.0 - abs(view_dir.y) * 1.15, 0.0, 1.0);
				float widen = side_sign * flip * view_widen_amount * edge_on * horizon_factor * (1.0 - h * 0.82) * inst_h_scale * combined_scale;
				VERTEX += (inv_model * vec4(cam_r_world * widen, 0.0)).xyz;
			}
		}
	}

	float static_bend = static_lean_amount * inst_h_scale * pow(h, 1.55) * combined_scale;
	if (static_bend > 0.0001) {
		vec3 static_world = vec3(dir.x * static_bend, -static_bend * 0.14, dir.y * static_bend);
		VERTEX += (inv_model * vec4(static_world, 0.0)).xyz;
	}

	float eff_wind = mix(wind_strength, global_wind_strength, use_global_palette);
	if (eff_wind > 0.0001 && combined_scale > 0.001) {
		vec2 along_dir = dir;
		vec2 across_dir = vec2(-dir.y, dir.x);
		vec2 wave_uv = vec2(dot(world_pos.xz, across_dir), dot(world_pos.xz, along_dir)) * (wind_wave_tiling * 0.24);
		float distort = sin(wave_uv.x * 2.1 + wave_uv.y * 1.4) * wind_distortion
			+ cos(wave_uv.x * 3.7 - wave_uv.y * 2.3) * (wind_distortion * 0.55);
		float phase = wave_uv.y * 3.2 - (TIME * wind_speed + wind_time_offset) + distort;
		float wave_band = clamp(sin(phase) * 0.5 + 0.5, 0.0, 1.0);
		wave_band = smoothstep(0.18, 0.86, wave_band);

		float micro = sin(TIME * (wind_speed * 2.35) + v_tuft_seed * 6.28318 + dot(world_pos.xz, across_dir) * 0.9) * 0.18;
		float sway_scalar = ((wave_band - 0.18) * 1.45 + micro) * (eff_wind * 2.35) * inst_h_scale * pow(h, 1.6) * combined_scale;
		vec3 world_sway = vec3(along_dir.x * sway_scalar, -abs(sway_scalar) * 0.14, along_dir.y * sway_scalar);
		VERTEX += (inv_model * vec4(world_sway, 0.0)).xyz;
		v_wind_map = wave_band * smoothstep(0.06, 0.88, h);
	}
}

void fragment() {
	float h = clamp(v_height_t, 0.0, 1.0);
	vec3 pf = vec3(0.5, 0.5, 0.5);
	if (use_painterly_field_tex > 0.5) {
		pf = texture(painterly_field_tex, v_world_xz * painterly_field_scale).rgb;
	} else {
		pf.r = meadow_macro_noise(v_world_xz, macro_variation_scale);
	}

	if (use_upward_normal > 0.5) {
		vec2 hill_xz = (pf.gb * 2.0 - 1.0) * hill_normal_strength;
		float terrain_ny = sqrt(max(0.05, 1.0 - dot(v_terrain_n_xz, v_terrain_n_xz)));
		vec3 world_n = normalize(vec3(
			v_terrain_n_xz.x + hill_xz.x,
			max(0.25, terrain_ny),
			v_terrain_n_xz.y + hill_xz.y
		));
		NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	}

	vec3 patch_col = mix(root_color.rgb, tip_color.rgb, pf.r);
	if (macro_variation_strength > 0.001) {
		float tint_w = smoothstep(0.45, 0.98, pf.r) * macro_variation_strength * 0.55;
		patch_col = mix(patch_col, macro_tint_color.rgb, clamp(tint_w, 0.0, 0.65));
	}

	patch_col = mix(patch_col, tip_color.rgb * 1.08, clamp(blade_gradient_strength * pow(h, gradient_power), 0.0, 0.60));
	patch_col = mix(patch_col, wind_band_color.rgb, clamp(v_wind_map * wind_band_strength, 0.0, 0.65));

	float ao = mix(1.0 - root_ao_strength, 1.0, smoothstep(0.0, 0.32, h));
	patch_col *= ao;

	if (v_edge_blend > 0.001) {
		float root_edge_w = v_edge_blend * 0.38 * (1.0 - smoothstep(0.0, 0.72, h));
		patch_col = mix(patch_col, path_blend_color.rgb, clamp(root_edge_w, 0.0, 0.38));
	}

	if (fog_blend > 0.001) {
		float fog_t = smoothstep(fog_start, max(fog_start + 1.0, fog_end), v_cam_dist) * fog_blend;
		patch_col = mix(patch_col, global_fog_color.rgb, clamp(fog_t, 0.0, 0.75));
	}
	ALBEDO = patch_col;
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

		vec3 eff_shadow_col = mix(shadow_color.rgb, global_shadow_color.rgb, use_global_palette);
		vec3 shaded = mix(eff_shadow_col, vec3(1.0), final_lit);
		vec3 warm_tip = global_warm_light_color.rgb * smoothstep(0.45, 1.0, v_height_t) * final_lit * 0.14 * use_global_palette;
		DIFFUSE_LIGHT += ALBEDO * (shaded + warm_tip) * light_col;
	} else {
		float lit_point = smoothstep(e0, e1, raw_ndotl);
		DIFFUSE_LIGHT += ALBEDO * light_col * atten * mix(0.12, 1.0, lit_point);
	}
}
