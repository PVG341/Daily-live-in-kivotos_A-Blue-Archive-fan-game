shader_type sky;

uniform vec4 sky_top_color : source_color = vec4(0.28, 0.62, 0.96, 1.0);
uniform vec4 sky_horizon_color : source_color = vec4(0.76, 0.90, 1.0, 1.0);
uniform vec4 ground_bottom_color : source_color = vec4(0.18, 0.24, 0.30, 1.0);
uniform vec4 ground_horizon_color : source_color = vec4(0.68, 0.76, 0.84, 1.0);

uniform vec4 cloud_color : source_color = vec4(0.98, 0.99, 1.0, 1.0);
uniform vec4 cloud_shadow_color : source_color = vec4(0.66, 0.78, 0.90, 1.0);
uniform vec4 moon_color : source_color = vec4(0.498, 0.612, 0.839, 1.0);
uniform vec4 sun_color : source_color = vec4(1.0, 0.95, 0.84, 1.0);

uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.44;
uniform float cloud_speed : hint_range(0.0, 0.1) = 0.008;
uniform float star_density : hint_range(0.0, 1.0) = 0.78;
uniform float star_twinkle_speed : hint_range(0.0, 6.0) = 2.2;
uniform float quality_level : hint_range(0.0, 2.0) = 2.0;

float hash21(vec2 p) {
	vec3 p3 = fract(p.xyx * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float cloud_fbm(vec2 p, float octs) {
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	float v = vnoise(p) * 0.56;
	float w = 0.56;
	vec2 q = rot * (p * 2.03) + vec2(11.3, 4.7);
	v += vnoise(q) * 0.29;
	w += 0.29;
	if (octs > 2.5) {
		q = rot * (q * 2.06) - vec2(5.1, 9.2);
		v += vnoise(q) * 0.15;
		w += 0.15;
	}
	return v / w;
}

float eval_star_layer(vec3 dir, float scale, float density_thresh, float rad_scale) {
	vec3 gp = dir * scale;
	vec3 cell = floor(gp);
	vec3 rnd = hash33(cell);
	if (rnd.x < density_thresh) {
		return 0.0;
	}
	vec3 star_dir = normalize(cell + vec3(0.5) + (rnd - vec3(0.5)) * 0.42);
	float d = length(dir - star_dir) * scale;
	float rad = mix(0.055, 0.115, rnd.y) * rad_scale;
	float dot_mask = smoothstep(rad, 0.0, d);
	float twinkle = 0.65 + 0.35 * sin(TIME * star_twinkle_speed + rnd.z * 37.7 + rnd.y * 19.3);
	return dot_mask * twinkle * mix(0.65, 1.0, rnd.z);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float horizon_t = clamp(dir.y, 0.0, 1.0);
	vec3 col = mix(sky_horizon_color.rgb, sky_top_color.rgb, pow(horizon_t, 0.55));
	if (dir.y < 0.0) {
		col = mix(ground_horizon_color.rgb, ground_bottom_color.rgb, clamp(-dir.y * 3.0, 0.0, 1.0));
	}

	float cloud_alpha = 0.0;
	if (quality_level >= 0.5 && dir.y > 0.005) {
		vec2 sky_uv = dir.xz / max(dir.y + 0.16, 0.08);
		vec2 cloud_uv = sky_uv * 0.85 + vec2(TIME * cloud_speed, TIME * cloud_speed * 0.35);
		vec2 warp = vec2(
			vnoise(sky_uv * 0.65 + vec2(TIME * cloud_speed * 0.22, 0.0)),
			vnoise(sky_uv * 0.65 + vec2(7.3, 2.9 - TIME * cloud_speed * 0.18))
		) - 0.5;
		cloud_uv += warp * 0.45;
		float octs = (quality_level >= 1.5) ? 3.0 : 2.0;
		float n_main = cloud_fbm(cloud_uv, octs);
		float c_raw = n_main;
		if (quality_level >= 1.5) {
			float n_fin = vnoise(cloud_uv * 2.15 - vec2(TIME * cloud_speed * 0.65, TIME * cloud_speed * 0.25));
			c_raw = mix(n_main, n_fin, 0.16);
		}
		float thresh = mix(0.72, 0.36, cloud_coverage);
		float hor_fade = smoothstep(0.01, 0.20, dir.y);
		cloud_alpha = smoothstep(thresh, thresh + 0.19, c_raw) * hor_fade * mix(0.78, 0.56, night_factor);
		float shade_t = smoothstep(thresh, thresh + 0.28, c_raw);
		vec3 c_col = mix(cloud_shadow_color.rgb, cloud_color.rgb, shade_t);
		if (LIGHT0_ENABLED) {
			float sun_align = pow(clamp(dot(dir, normalize(LIGHT0_DIRECTION)), 0.0, 1.0), 3.0);
			vec3 rim_c = mix(sun_color.rgb, moon_color.rgb, night_factor);
			c_col = mix(c_col, rim_c * 1.15, sun_align * 0.38 * (1.0 - shade_t * 0.45));
		}
		col = mix(col, c_col, clamp(cloud_alpha, 0.0, 0.90));
	}

	float night_vis = smoothstep(0.18, 0.72, night_factor);
	if (night_vis > 0.005 && dir.y > 0.02 && star_density > 0.01) {
		float thresh_hero = mix(0.998, 0.945, star_density);
		float s_hero = eval_star_layer(dir, 82.0, thresh_hero, 1.0);
		float s_fine = (quality_level >= 1.0)
			? eval_star_layer(dir + vec3(0.17, -0.09, 0.23), 148.0, mix(0.996, 0.925, star_density), 0.78) * 0.75
			: 0.0;
		float horizon_clear = smoothstep(0.02, 0.22, dir.y);
		float cloud_clear = 1.0 - clamp(cloud_alpha * 1.15, 0.0, 0.92);
		float star_luma = (s_hero + s_fine) * night_vis * horizon_clear * cloud_clear;
		vec3 star_tint = mix(vec3(0.84, 0.90, 1.0), vec3(1.0, 0.96, 0.86), hash21(floor(dir.xz * 64.0)));
		col += star_tint * star_luma * 1.45;
	}

	if (LIGHT0_ENABLED && dir.y > -0.08) {
		vec3 light_dir = normalize(LIGHT0_DIRECTION);
		float ldot = clamp(dot(dir, light_dir), 0.0, 1.0);
		float sun_vis = 1.0 - smoothstep(0.35, 0.78, night_factor);
		float moon_vis = smoothstep(0.28, 0.76, night_factor);
		float above_h = smoothstep(-0.04, 0.05, dir.y);

		if (sun_vis > 0.005) {
			float s_halo = pow(ldot, 16.0) * 0.26 + pow(ldot, 96.0) * 0.45;
			float s_disk = smoothstep(0.9982, 0.9990, ldot);
			col += sun_color.rgb * (s_halo * 0.70 + s_disk * 1.8) * sun_vis * above_h * (1.0 - cloud_alpha * 0.55);
		}
		if (moon_vis > 0.005) {
			float m_halo = pow(ldot, 36.0) * 0.26 + pow(ldot, 160.0) * 0.45;
			float m_disk = smoothstep(0.9980, 0.9988, ldot);
			vec3 m_core_col = mix(moon_color.rgb * 1.35, vec3(0.90, 0.95, 1.0), 0.55);
			col += moon_color.rgb * m_halo * moon_vis * above_h * (1.0 - cloud_alpha * 0.45);
			col = mix(col, m_core_col * 1.25, m_disk * moon_vis * above_h * (1.0 - cloud_alpha * 0.78));
		}
	}

	COLOR = col;
}
