shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_toon, specular_disabled;

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

global uniform vec4 global_shadow_color;
global uniform vec4 global_fog_color;
global uniform vec4 global_warm_light_color;
global uniform float global_wind_strength;

uniform vec4 shallow_color : source_color = vec4(0.435, 0.839, 0.769, 1.0);
uniform vec4 mid_color : source_color = vec4(0.227, 0.624, 0.690, 1.0);
uniform vec4 deep_color : source_color = vec4(0.122, 0.435, 0.588, 1.0);
uniform vec4 foam_color : source_color = vec4(0.96, 0.99, 1.0, 1.0);

uniform float depth_absorb : hint_range(0.1, 4.0) = 0.72;
uniform float shallow_alpha : hint_range(0.05, 0.95) = 0.22;
uniform float deep_alpha : hint_range(0.20, 1.0) = 0.86;

uniform float refract_strength : hint_range(0.0, 0.05) = 0.006;
uniform float foam_width : hint_range(0.05, 1.5) = 0.28;
uniform float foam_scale : hint_range(0.05, 2.0) = 0.45;
uniform float foam_cutoff : hint_range(0.1, 0.95) = 0.54;
uniform float caustic_strength : hint_range(0.0, 1.5) = 0.26;
uniform float wave_height : hint_range(0.0, 0.15) = 0.012;

uniform float wave_speed : hint_range(0.0, 3.0) = 0.42;
uniform float wave_steepness : hint_range(0.0, 0.9) = 0.08;
uniform vec4 wave_peak_color : source_color = vec4(0.36, 0.98, 0.90, 1.0);
uniform float wave_peak_strength : hint_range(0.0, 1.0) = 0.08;
uniform float ripple_scale : hint_range(0.05, 2.0) = 0.13;
uniform float ripple_speed : hint_range(0.0, 0.5) = 0.022;
uniform float ripple_normal_strength : hint_range(0.0, 1.5) = 0.12;

uniform float caustic_scale : hint_range(0.05, 2.0) = 0.18;
uniform float caustic_speed : hint_range(0.0, 0.4) = 0.022;
uniform float caustic_min_depth : hint_range(0.0, 1.0) = 0.05;
uniform float caustic_max_depth : hint_range(0.5, 6.0) = 1.65;
uniform vec2 caustic_sun_skew = vec2(0.18, 0.12);

uniform float surface_foam_strength : hint_range(0.0, 1.5) = 0.0;
uniform float surface_foam_scale : hint_range(0.05, 2.0) = 0.26;
uniform float surface_foam_cutoff : hint_range(0.1, 0.95) = 0.78;
uniform vec4 underwater_foam_color : source_color = vec4(0.30, 0.90, 0.88, 1.0);
uniform float underwater_foam_opacity : hint_range(0.0, 1.0) = 0.0;
uniform float underwater_foam_parallax : hint_range(0.0, 0.6) = 0.16;

uniform float specular_size : hint_range(0.005, 0.45) = 0.045;
uniform float specular_hardness : hint_range(0.0, 1.0) = 0.55;
uniform float specular_strength : hint_range(0.0, 2.5) = 0.35;
uniform float fresnel_power : hint_range(0.5, 8.0) = 3.5;
uniform float fresnel_strength : hint_range(0.0, 1.0) = 0.22;
uniform float water_shadow_opacity : hint_range(0.0, 1.0) = 0.65;

uniform float fog_blend : hint_range(0.0, 1.0) = 0.22;
uniform float fog_start : hint_range(5.0, 150.0) = 34.0;
uniform float fog_end : hint_range(20.0, 250.0) = 160.0;

uniform sampler2D cloud_shadow_tex : repeat_enable, filter_linear_mipmap;
uniform float cloud_shadow_strength : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_shadow_scale : hint_range(0.002, 0.1) = 0.018;
uniform vec2 cloud_shadow_speed = vec2(0.010, 0.005);
uniform float cloud_shadow_cutoff : hint_range(0.1, 0.9) = 0.50;
uniform float cloud_shadow_softness : hint_range(0.02, 0.45) = 0.18;

uniform sampler2D water_normal_tex : repeat_enable, filter_linear_mipmap;
uniform float use_water_normal_tex : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D planar_reflection_tex : repeat_disable, filter_linear;
uniform float use_planar_reflection : hint_range(0.0, 1.0) = 0.0;
uniform float reflection_strength : hint_range(0.0, 1.0) = 0.62;
uniform float reflection_distortion : hint_range(0.0, 0.12) = 0.035;
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_cam_dist;
varying float v_wave_height_norm;

void gerstner_wave(
	vec2 xz,
	vec2 dir,
	float steepness,
	float wavelength,
	float amp,
	float speed,
	inout vec3 tangent,
	inout vec3 binormal,
	inout vec3 offset
) {
	if (amp <= 0.00005) {
		return;
	}
	float k = 6.2831853 / max(wavelength, 0.05);
	float c = sqrt(9.8 / k) * speed;
	vec2 d = normalize(dir);
	float f = k * (dot(d, xz) - c * TIME);
	float q = clamp(steepness, 0.0, 0.9) / max(k * amp * 2.0, 0.0001);
	float sin_f = sin(f);
	float cos_f = cos(f);

	offset.x += d.x * (q * amp * cos_f);
	offset.y += amp * sin_f;
	offset.z += d.y * (q * amp * cos_f);

	float wa = k * amp;
	tangent += vec3(
		-d.x * d.x * (q * wa * sin_f),
		d.x * (wa * cos_f),
		-d.x * d.y * (q * wa * sin_f)
	);
	binormal += vec3(
		-d.x * d.y * (q * wa * sin_f),
		d.y * (wa * cos_f),
		-d.y * d.y * (q * wa * sin_f)
	);
}

void vertex() {
	vec3 base_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float eff_amp = wave_height * clamp(global_wind_strength * 10.0 + 0.35, 0.25, 1.35);

	vec3 disp = vec3(0.0);
	vec3 tangent = vec3(1.0, 0.0, 0.0);
	vec3 binormal = vec3(0.0, 0.0, 1.0);

	gerstner_wave(base_wpos.xz, vec2(1.0, 0.35), wave_steepness, 4.2, eff_amp * 0.62, wave_speed, tangent, binormal, disp);
	gerstner_wave(base_wpos.xz, vec2(-0.55, 0.85), wave_steepness * 0.85, 2.8, eff_amp * 0.38, wave_speed * 1.15, tangent, binormal, disp);

	vec3 local_n = normalize(cross(binormal, tangent));
	VERTEX += disp;
	NORMAL = local_n;

	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(mat3(MODEL_MATRIX) * local_n);
	v_cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	v_wave_height_norm = (eff_amp > 0.0005) ? clamp((disp.y / (eff_amp * 1.15)) * 0.5 + 0.5, 0.0, 1.0) : 0.0;
}

float eval_surface_foam(vec2 xz, float scale_f, float wave_crest) {
	float warp = texture(noise_tex, xz * (scale_f * 0.75) + vec2(TIME * 0.03, -TIME * 0.025)).r;
	vec2 warped_xz = xz * scale_f + vec2(warp - 0.5) * 0.28;
	float f1 = texture(noise_tex, warped_xz + vec2(TIME * 0.045, TIME * 0.025)).r;
	float f2 = texture(noise_tex, warped_xz * 1.65 + vec2(-TIME * 0.035, TIME * 0.04)).r;
	float comb = pow(clamp(((f1 * 0.58 + f2 * 0.42) - 0.28) / 0.46, 0.0, 1.0), 1.35);
	return clamp(comb + wave_crest * 0.16, 0.0, 1.0);
}

void fragment() {
	// 2-layer opposite-scrolling normal map (or noise fallback) for gentle ripples, refraction, and shore foam.
	float n1 = 0.5;
	float n2 = 0.5;
	vec2 wave_n_xz = vec2(0.0);
	if (use_water_normal_tex > 0.5) {
		vec2 wn_a = texture(water_normal_tex, v_world_pos.xz * ripple_scale + vec2(TIME * ripple_speed, TIME * ripple_speed * 0.65)).rg * 2.0 - 1.0;
		vec2 wn_b = texture(water_normal_tex, v_world_pos.xz * (ripple_scale * 1.42) - vec2(TIME * ripple_speed * 0.78, TIME * ripple_speed * 0.52)).rg * 2.0 - 1.0;
		wave_n_xz = (wn_a + wn_b) * 0.5;
		n1 = clamp(wn_a.x * 0.42 + 0.5, 0.0, 1.0);
		n2 = clamp(wn_b.y * 0.42 + 0.5, 0.0, 1.0);
	} else {
		n1 = texture(noise_tex, v_world_pos.xz * ripple_scale + vec2(TIME * ripple_speed, TIME * ripple_speed * 0.65)).r;
		n2 = texture(noise_tex, v_world_pos.xz * (ripple_scale * 1.32) + vec2(-TIME * ripple_speed * 0.72, TIME * ripple_speed * 0.85)).r;
		wave_n_xz = vec2(n1 - 0.5, n2 - 0.5);
	}

	vec3 world_n = normalize(v_world_normal + vec3(wave_n_xz.x * ripple_normal_strength, 0.0, wave_n_xz.y * ripple_normal_strength));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	if (!FRONT_FACING) {
		vec3 under_n = normalize(-world_n);
		NORMAL = normalize((VIEW_MATRIX * vec4(under_n, 0.0)).xyz);
		vec3 view_dir = normalize(VIEW);
		float rip = (n1 - 0.5) * 0.14 + (n2 - 0.5) * 0.10;
		float cos_up = clamp(dot(NORMAL, view_dir), 0.0, 1.0);
		float snell = smoothstep(0.46, 0.74, cos_up + rip);

		vec2 under_uv = SCREEN_UV;
		if (refract_strength > 0.0005) {
			vec2 u_off = vec2(n1 - 0.5, n2 - 0.5) * (refract_strength * 1.4) * snell;
			under_uv = clamp(SCREEN_UV + u_off, vec2(0.002), vec2(0.998));
		}
		vec3 sky_screen = texture(screen_tex, under_uv).rgb;
		vec3 window_tint = mix(shallow_color.rgb, global_fog_color.rgb, 0.52);
		vec3 total_refl = mix(deep_color.rgb, mid_color.rgb, clamp(n1 * 0.65, 0.0, 1.0));
		vec3 rim_glow = global_warm_light_color.rgb * smoothstep(0.54, 0.86, n1) * 0.16 * snell;

		ALBEDO = mix(total_refl, window_tint, snell * 0.65);
		EMISSION = sky_screen * mix(0.18, 0.62, snell) + rim_glow;
		ALPHA = mix(0.88, 0.42, snell);
	} else {
		float depth_raw = texture(depth_tex, SCREEN_UV).r;
		vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth_raw);
		vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
		view_pos.xyz /= (abs(view_pos.w) > 0.00001 ? view_pos.w : 0.00001);
		float water_depth = max(0.0, (-view_pos.z) - (-VERTEX.z));

		vec2 refr_uv = SCREEN_UV;
		vec4 refr_view = view_pos;
		float eff_depth = water_depth;
		if (refract_strength > 0.0005) {
			vec2 refr_offset = vec2(n1 - 0.5, n2 - 0.5) * (2.0 * refract_strength) * smoothstep(0.0, 0.35, water_depth);
			vec2 cand_uv = clamp(SCREEN_UV + refr_offset, vec2(0.002), vec2(0.998));
			float refr_raw = texture(depth_tex, cand_uv).r;
			vec3 refr_ndc = vec3(cand_uv * 2.0 - 1.0, refr_raw);
			vec4 cand_view = INV_PROJECTION_MATRIX * vec4(refr_ndc, 1.0);
			cand_view.xyz /= (abs(cand_view.w) > 0.00001 ? cand_view.w : 0.00001);
			float cand_depth = (-cand_view.z) - (-VERTEX.z);
			if (cand_depth > 0.02) {
				refr_uv = cand_uv;
				refr_view = cand_view;
				eff_depth = cand_depth;
			}
		}
		vec3 screen_col = texture(screen_tex, refr_uv).rgb;

		// Conditional seabed-projected caustics (only when visible depth-wise).
		float caustic_val = 0.0;
		if (caustic_strength > 0.001 && eff_depth > caustic_min_depth && eff_depth < caustic_max_depth) {
			vec3 seabed_world_pos = (INV_VIEW_MATRIX * vec4(refr_view.xyz, 1.0)).xyz;
			vec2 c_proj_xz = seabed_world_pos.xz + seabed_world_pos.y * caustic_sun_skew;
			float cn1 = texture(noise_tex, c_proj_xz * caustic_scale + vec2(TIME * caustic_speed, TIME * caustic_speed * 0.55)).r;
			float cn2 = texture(noise_tex, c_proj_xz * (caustic_scale * 1.12) + vec2(-TIME * caustic_speed * 0.72, -TIME * caustic_speed * 0.88)).r;
			float caustic_pat = pow(clamp(1.0 - abs(cn1 - cn2) * 3.2, 0.0, 1.0), 2.4);
			float caustic_depth_mask = smoothstep(caustic_min_depth, caustic_min_depth + 0.25, eff_depth)
				* (1.0 - smoothstep(caustic_max_depth * 0.45, caustic_max_depth, eff_depth));
			float sky_luma = clamp(dot(global_shadow_color.rgb, vec3(0.30, 0.50, 0.20)), 0.0, 1.0);
			float day_caustic_dim = mix(0.14, 1.0, smoothstep(0.22, 0.52, sky_luma))
				* (1.0 - smoothstep(0.35, 0.85, night_factor) * 0.94);
			caustic_val = caustic_pat * caustic_depth_mask * caustic_strength * day_caustic_dim;
		}

		// Depth color + subtle Gerstner wave peak teal highlight.
		float depth_t = clamp(1.0 - exp(-eff_depth * depth_absorb), 0.0, 1.0);
		vec3 water_tint = depth_t < 0.45
			? mix(shallow_color.rgb, mid_color.rgb, depth_t / 0.45)
			: mix(mid_color.rgb, deep_color.rgb, (depth_t - 0.45) / 0.55);
		float peak_t = smoothstep(0.58, 0.95, v_wave_height_norm) * smoothstep(0.12, 0.55, eff_depth) * wave_peak_strength;
		water_tint = mix(water_tint, wave_peak_color.rgb, clamp(peak_t, 0.0, 0.85));

		// Layer 1: Calm broken shoreline & rock-collar foam reusing n1/n2.
		float foam_zone = 1.0 - smoothstep(0.0, foam_width, water_depth);
		float raw_fn = clamp(((n1 * 0.60 + n2 * 0.40) - 0.28) / 0.44, 0.0, 1.0);
		float gap_break = smoothstep(0.32, 0.56, raw_fn + sin(v_world_pos.x * 1.15 - v_world_pos.z * 0.95 + TIME * 0.65) * 0.12);
		float shore_wave = sin(water_depth * 10.0 - TIME * 1.1) * 0.07;
		float foam_band = smoothstep(foam_cutoff, foam_cutoff + 0.08, foam_zone + raw_fn * 0.45 + shore_wave - 0.34) * gap_break;
		float edge_line = (1.0 - smoothstep(0.015, 0.070, water_depth)) * smoothstep(0.24, 0.46, raw_fn);
		float shore_foam = clamp(max(foam_band, edge_line), 0.0, 1.0) * smoothstep(0.0, 0.012, water_depth);

		// Layer 2: Optional surface/crest foam (0.0 by default for calm lakes).
		float surface_foam = 0.0;
		if (surface_foam_strength > 0.001) {
			float sf_raw = eval_surface_foam(v_world_pos.xz, surface_foam_scale, v_wave_height_norm);
			surface_foam = smoothstep(surface_foam_cutoff, surface_foam_cutoff + 0.07, sf_raw)
				* surface_foam_strength
				* smoothstep(0.06, 0.24, water_depth);
		}
		float top_foam = clamp(max(shore_foam, surface_foam), 0.0, 1.0);

		// Layer 3: Optional underwater parallax foam (0.0 by default for calm lakes).
		float uw_foam = 0.0;
		if (underwater_foam_opacity > 0.001) {
			vec3 world_view_dir = normalize(v_world_pos - CAMERA_POSITION_WORLD);
			vec2 parallax_xz = v_world_pos.xz + world_view_dir.xz * (underwater_foam_parallax / max(abs(world_view_dir.y), 0.35));
			float uw_surf_mask = 0.0;
			if (surface_foam_strength > 0.001) {
				float uw_surf = eval_surface_foam(parallax_xz, surface_foam_scale, v_wave_height_norm);
				uw_surf_mask = smoothstep(surface_foam_cutoff - 0.05, surface_foam_cutoff + 0.04, uw_surf) * surface_foam_strength;
			}
			float uw_shore_n = texture(noise_tex, parallax_xz * foam_scale + vec2(TIME * 0.05, -TIME * 0.03)).r;
			float uw_shore_raw = clamp((uw_shore_n - 0.28) / 0.44, 0.0, 1.0);
			float uw_shore_mask = smoothstep(foam_cutoff - 0.08, foam_cutoff + 0.04, foam_zone + uw_shore_raw * 0.44 - 0.32);
			uw_foam = clamp(max(uw_shore_mask, uw_surf_mask), 0.0, 1.0)
				* underwater_foam_opacity
				* smoothstep(0.04, 0.22, water_depth)
				* (1.0 - top_foam);
		}

		// Fresnel reflection: PlanarReflection on HIGH, procedural sky+cloud+stars fallback on MEDIUM.
		float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), fresnel_power);
		float night_refl_floor = night_factor * 0.06;
		float eff_fresnel = clamp(fresnel + night_refl_floor, 0.0, 1.0);
		float refl_w = clamp(eff_fresnel * reflection_strength + fresnel * fresnel_strength * 0.30, 0.0, mix(0.90, 0.92, night_factor))
			* (1.0 - top_foam)
			* smoothstep(0.06, 0.42, water_depth);

		vec3 refl_col = global_fog_color.rgb;
		if (use_planar_reflection > 0.5) {
			vec2 refl_dist = vec2(wave_n_xz.x * 1.35, wave_n_xz.y * mix(1.35, 2.25, night_factor)) * reflection_distortion;
			vec2 refl_uv = clamp(vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + refl_dist, vec2(0.002), vec2(0.998));
			refl_col = texture(planar_reflection_tex, refl_uv).rgb;
		} else {
			vec3 cam_to_surf = normalize(v_world_pos - CAMERA_POSITION_WORLD);
			vec3 refl_dir = reflect(cam_to_surf, world_n);
			float sky_h = clamp(refl_dir.y, 0.0, 1.0);
			vec3 day_sky = mix(global_fog_color.rgb, global_fog_color.rgb * vec3(0.45, 0.72, 1.08), pow(sky_h, 0.65));
			vec3 night_sky = mix(vec3(0.075, 0.137, 0.251), vec3(0.027, 0.063, 0.133), pow(sky_h, 0.65));
			vec3 sky_grad = mix(day_sky, night_sky, night_factor);
			vec2 cloud_uv = v_world_pos.xz * 0.024 + wave_n_xz * mix(0.18, 0.30, night_factor) + refl_dir.xz * 0.35 + vec2(TIME * 0.012, TIME * 0.006);
			float cloud_n = texture(noise_tex, cloud_uv).r;
			float cloud_patch = smoothstep(0.54, 0.74, cloud_n) * (1.0 - sky_h * 0.5);
			vec3 cloud_col_refl = mix(mix(vec3(0.98), global_warm_light_color.rgb, 0.25), vec3(0.30, 0.42, 0.64), night_factor);
			refl_col = mix(sky_grad, cloud_col_refl, cloud_patch * mix(0.65, 0.42, night_factor));
			if (night_factor > 0.25) {
				float star_n = texture(noise_tex, refl_dir.xz * 3.8 + wave_n_xz * 0.45 + vec2(TIME * 0.008, -TIME * 0.005)).r;
				float star_glint = smoothstep(0.76, 0.85, star_n) * smoothstep(0.25, 0.85, night_factor) * (1.0 - cloud_patch);
				refl_col += vec3(0.74, 0.85, 1.0) * star_glint * 0.55;
			}
		}

		float water_alpha = mix(shallow_alpha, deep_alpha, depth_t);
		vec3 tint_mix = mix(water_tint * water_alpha, underwater_foam_color.rgb, uw_foam);
		tint_mix = mix(tint_mix, foam_color.rgb, top_foam);
		tint_mix = mix(tint_mix, tint_mix * (1.0 - refl_w * 0.52), (1.0 - top_foam));

		vec3 bg_mix = screen_col * (1.0 - water_alpha) * (1.0 - top_foam) * (1.0 - uw_foam * 0.45)
			+ global_warm_light_color.rgb * caustic_val * 0.42 * (1.0 - top_foam);
		bg_mix = bg_mix * (1.0 - refl_w * 0.76) + refl_col * refl_w;

		if (fog_blend > 0.001) {
			float fog_t = smoothstep(fog_start, max(fog_start + 1.0, fog_end), v_cam_dist) * fog_blend;
			tint_mix = mix(tint_mix, global_fog_color.rgb * (top_foam + water_alpha * (1.0 - top_foam)), clamp(fog_t, 0.0, 0.70));
		}

		ALBEDO = tint_mix;
		EMISSION = bg_mix;
		ALPHA = smoothstep(0.0, 0.04, water_depth);
	}
}

void light() {
	vec3 light_col = LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		float ndotl = dot(normalize(NORMAL), LIGHT) * 0.5 + 0.5;
		float atten = clamp(ATTENUATION, 0.0, 1.0);
		float band = smoothstep(0.38, 0.54, min(ndotl, mix(1.0, atten, 0.78)));
		float cloud_lit = 1.0;
		if (cloud_shadow_strength > 0.001) {
			float c_raw = texture(cloud_shadow_tex, v_world_pos.xz * cloud_shadow_scale + TIME * cloud_shadow_speed).r;
			float c_cov = smoothstep(cloud_shadow_cutoff - cloud_shadow_softness, cloud_shadow_cutoff + cloud_shadow_softness, c_raw);
			cloud_lit = mix(1.0, 1.0 - cloud_shadow_strength, c_cov);
		}
		band *= cloud_lit;
		vec3 shadow_col = mix(vec3(1.0), global_shadow_color.rgb, water_shadow_opacity);
		vec3 shaded = mix(shadow_col, vec3(1.0), band);
		DIFFUSE_LIGHT += ALBEDO * shaded * light_col * 1.18;

		if (specular_strength > 0.001) {
			vec3 half_vec = normalize(LIGHT + VIEW);
			float ndoth = max(dot(normalize(NORMAL), half_vec), 0.0);
			float thresh = 1.0 - clamp(specular_size, 0.005, 0.45);
			float edge = mix(0.08, 0.004, clamp(specular_hardness, 0.0, 1.0));
			float spec_mask = smoothstep(thresh - edge, thresh + edge, ndoth) * atten * cloud_lit;
			DIFFUSE_LIGHT += global_warm_light_color.rgb * spec_mask * specular_strength * light_col;
		}
	} else {
		float ndotl = dot(normalize(NORMAL), LIGHT) * 0.5 + 0.5;
		float atten = clamp(ATTENUATION, 0.0, 1.0);
		DIFFUSE_LIGHT += ALBEDO * light_col * atten * ndotl;
		if (specular_strength > 0.001) {
			vec3 half_pt = normalize(LIGHT + VIEW);
			float ndoth_pt = max(dot(normalize(NORMAL), half_pt), 0.0);
			float thresh_pt = 1.0 - clamp(specular_size * mix(1.45, 2.25, night_factor), 0.01, 0.65);
			float spec_pt = smoothstep(thresh_pt - 0.05, thresh_pt + 0.02, ndoth_pt) * atten;
			DIFFUSE_LIGHT += light_col * spec_pt * (specular_strength * mix(1.35, 2.85, night_factor));
		}
	}
}
