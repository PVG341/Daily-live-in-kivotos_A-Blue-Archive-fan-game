shader_type spatial;
render_mode diffuse_toon, specular_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

global uniform vec4 global_shadow_color;
global uniform vec4 global_fog_color;
global uniform vec4 global_warm_light_color;

uniform vec4 dry_sand_color : source_color = vec4(0.96, 0.90, 0.72, 1.0);
uniform vec4 sand_ripple_tint : source_color = vec4(0.90, 0.82, 0.62, 1.0);
uniform vec4 wet_sand_color : source_color = vec4(0.68, 0.59, 0.43, 1.0);
uniform vec4 pebble_color : source_color = vec4(0.62, 0.55, 0.44, 1.0);

uniform float pebble_density : hint_range(0.0, 1.0) = 0.55;
uniform float water_level : hint_range(-5.0, 5.0) = -0.15;
uniform float wet_band_height : hint_range(0.05, 1.0) = 0.28;

uniform float shadow_threshold : hint_range(0.0, 1.0) = 0.45;
uniform float shadow_smoothness : hint_range(0.001, 0.25) = 0.08;
uniform float use_ramp_texture : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D toon_ramp : source_color, repeat_disable, hint_default_white;
uniform float shadow_attenuation_weight : hint_range(0.0, 1.0) = 0.80;

uniform float fog_blend : hint_range(0.0, 1.0) = 0.18;
uniform float fog_start : hint_range(5.0, 150.0) = 34.0;
uniform float fog_end : hint_range(20.0, 250.0) = 160.0;

uniform sampler2D cloud_shadow_tex : repeat_enable, filter_linear_mipmap;
uniform float cloud_shadow_strength : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_shadow_scale : hint_range(0.002, 0.1) = 0.018;
uniform vec2 cloud_shadow_speed = vec2(0.010, 0.005);
uniform float cloud_shadow_cutoff : hint_range(0.1, 0.9) = 0.50;
uniform float cloud_shadow_softness : hint_range(0.02, 0.45) = 0.18;

uniform float underwater_caustics_strength : hint_range(0.0, 1.5) = 0.0;
uniform float underwater_caustics_scale : hint_range(0.05, 2.0) = 0.28;
uniform float underwater_caustics_speed : hint_range(0.0, 0.5) = 0.04;
uniform vec4 underwater_caustics_color : source_color = vec4(0.75, 0.98, 0.96, 1.0);
uniform sampler2D caustics_tex : repeat_enable, filter_linear_mipmap, hint_default_black;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_cam_dist;

float hash21(vec2 p) {
	p = fract(p * vec2(217.31, 513.79));
	p += dot(p, p + 39.17);
	return fract(p.x * p.y);
}

float pebble_specks(vec2 world_xz, float grid_scale, float thresh) {
	vec2 gv = world_xz * grid_scale;
	vec2 id = floor(gv);
	vec2 uv = fract(gv) - vec2(0.5);
	float rnd = hash21(id);
	if (rnd < thresh) {
		return 0.0;
	}
	vec2 jitter = vec2(hash21(id + vec2(3.1, 1.7)), hash21(id + vec2(7.3, 5.9))) - vec2(0.5);
	float rad = mix(0.08, 0.21, fract(rnd * 17.3));
	float d = length(uv - jitter * 0.45);
	return 1.0 - smoothstep(rad * 0.65, rad, d);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
}

void fragment() {
	float n_broad = texture(noise_tex, v_world_pos.xz * 0.18).r;
	float ripple = sin(v_world_pos.x * 2.2 + v_world_pos.z * 1.4 + n_broad * 4.5) * 0.5 + 0.5;
	vec3 sand_col = mix(dry_sand_color.rgb, sand_ripple_tint.rgb, ripple * 0.24 + (n_broad - 0.5) * 0.12);

	float grain_fine = texture(noise_tex, v_world_pos.xz * 3.8).r;
	sand_col *= mix(0.95, 1.03, grain_fine);

	float p_med = pebble_specks(v_world_pos.xz, 3.2, 1.0 - clamp(pebble_density * 0.22, 0.0, 0.45));
	float p_small = pebble_specks(v_world_pos.xz + vec2(11.4, 6.2), 6.5, 1.0 - clamp(pebble_density * 0.30, 0.0, 0.55));
	float p_mask = clamp(p_med * 0.65 + p_small * 0.40, 0.0, 0.85);
	sand_col = mix(sand_col, pebble_color.rgb, p_mask);

	float wet_t = smoothstep(water_level - 0.05, water_level + wet_band_height, v_world_pos.y);
	sand_col = mix(wet_sand_color.rgb, sand_col, wet_t);

	vec3 caust_emit = vec3(0.0);
	if (underwater_caustics_strength > 0.001 && v_world_pos.y < water_level) {
		float sub_d = water_level - v_world_pos.y;
		float sub_mask = smoothstep(0.0, 0.15, sub_d) * smoothstep(7.5, 2.2, sub_d);
		float up_face = clamp(v_world_normal.y * 0.72 + 0.35, 0.0, 1.0);
		vec2 c_xz = v_world_pos.xz + v_world_pos.y * vec2(0.18, 0.12);
		float c1 = texture(caustics_tex, c_xz * underwater_caustics_scale + vec2(TIME * underwater_caustics_speed, TIME * underwater_caustics_speed * 0.62)).r;
		float c2 = texture(caustics_tex, c_xz * (underwater_caustics_scale * 1.37) + vec2(-TIME * underwater_caustics_speed * 0.78, TIME * underwater_caustics_speed * 0.54)).r;
		float c_val = pow(clamp(c1 * 0.6 + c2 * 0.4, 0.0, 1.0), 1.4) * underwater_caustics_strength * sub_mask * up_face;
		vec3 caust_col = underwater_caustics_color.rgb * global_warm_light_color.rgb * c_val;
		sand_col += caust_col * 0.48;
		caust_emit = caust_col * 0.50;
	}

	if (fog_blend > 0.001) {
		float fog_t = smoothstep(fog_start, max(fog_start + 1.0, fog_end), v_cam_dist) * fog_blend;
		sand_col = mix(sand_col, global_fog_color.rgb, clamp(fog_t, 0.0, 0.70));
	}
	ALBEDO = sand_col;
	EMISSION = caust_emit;
}

void light() {
	float raw_ndotl = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float atten = clamp(ATTENUATION, 0.0, 1.0);
	vec3 light_col = LIGHT_COLOR / PI;
	float e0 = clamp(shadow_threshold - shadow_smoothness, 0.0, 0.999);
	float e1 = clamp(shadow_threshold + shadow_smoothness, e0 + 0.001, 1.0);

	if (LIGHT_IS_DIRECTIONAL) {
		float shadow_factor = mix(1.0, atten, shadow_attenuation_weight);
		float lit_input = clamp(min(raw_ndotl, shadow_factor), 0.0, 1.0);
		float band_smooth = smoothstep(e0, e1, lit_input);
		float band_ramp = texture(toon_ramp, vec2(lit_input, 0.5)).r;
		float cel_val = mix(band_smooth, band_ramp, step(0.5, use_ramp_texture));
		if (cloud_shadow_strength > 0.001) {
			float c_raw = texture(cloud_shadow_tex, v_world_pos.xz * cloud_shadow_scale + TIME * cloud_shadow_speed).r;
			float c_cov = smoothstep(cloud_shadow_cutoff - cloud_shadow_softness, cloud_shadow_cutoff + cloud_shadow_softness, c_raw);
			cel_val *= mix(1.0, 1.0 - cloud_shadow_strength, c_cov);
		}
		vec3 shaded = mix(global_shadow_color.rgb, vec3(1.0), cel_val);
		vec3 warm_hint = mix(vec3(1.0), global_warm_light_color.rgb, 0.16 * cel_val);
		DIFFUSE_LIGHT += ALBEDO * shaded * warm_hint * light_col;
	} else {
		float lit_point = smoothstep(e0, e1, raw_ndotl);
		DIFFUSE_LIGHT += ALBEDO * light_col * atten * mix(0.12, 1.0, lit_point);
	}
}
