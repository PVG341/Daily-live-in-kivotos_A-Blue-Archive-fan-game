shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;

global uniform vec4 global_shadow_color;
global uniform vec4 global_warm_light_color;

uniform vec4 root_color : source_color = vec4(0.08, 0.32, 0.26, 1.0);
uniform vec4 tip_color : source_color = vec4(0.26, 0.68, 0.44, 1.0);
uniform vec4 translucency_color : source_color = vec4(0.48, 0.90, 0.66, 1.0);
uniform float translucency_strength : hint_range(0.0, 2.0) = 0.48;
uniform float sway_amplitude : hint_range(0.0, 0.6) = 0.16;
uniform float sway_speed : hint_range(0.0, 4.0) = 1.15;

uniform float water_level : hint_range(-10.0, 10.0) = -0.15;
uniform float underwater_caustics_strength : hint_range(0.0, 1.5) = 0.75;
uniform float underwater_caustics_scale : hint_range(0.05, 2.0) = 0.28;
uniform float underwater_caustics_speed : hint_range(0.0, 0.5) = 0.04;
uniform vec4 underwater_caustics_color : source_color = vec4(0.75, 0.98, 0.96, 1.0);
uniform sampler2D caustics_tex : repeat_enable, filter_linear_mipmap, hint_default_black;

uniform float shadow_threshold : hint_range(0.0, 1.0) = 0.45;
uniform float shadow_smoothness : hint_range(0.001, 0.25) = 0.10;
uniform float use_ramp_texture : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D toon_ramp : source_color, repeat_disable, hint_default_white;
uniform float shadow_attenuation_weight : hint_range(0.0, 1.0) = 0.75;

varying vec3 v_world_pos;
varying float v_height_t;
varying float v_seed;

void vertex() {
	float t = clamp(UV.y, 0.0, 1.0);
	v_height_t = t;
	float phase = INSTANCE_CUSTOM.r * 6.2831853;
	v_seed = INSTANCE_CUSTOM.g;

	vec3 world_base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	// Pin base at UV.y == 0.0 so kelp never detaches from seabed sand.
	float bend = (t > 0.0001) ? pow(t, 1.65) : 0.0;
	float w1 = sin(TIME * sway_speed + phase + world_base.x * 0.55 + world_base.z * 0.35);
	float w2 = cos(TIME * (sway_speed * 0.72) + phase * 1.45 - world_base.z * 0.48 + t * 2.2);
	float sway_x = (w1 * 0.68 + w2 * 0.32) * sway_amplitude * bend;
	float sway_z = (w2 * 0.62 - w1 * 0.38) * sway_amplitude * bend;

	VERTEX.x += sway_x;
	VERTEX.z += sway_z;
	VERTEX.y -= (abs(sway_x) + abs(sway_z)) * 0.14 * bend;

	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float ht = clamp(v_height_t, 0.0, 1.0);
	vec3 base_col = mix(root_color.rgb, tip_color.rgb, smoothstep(0.04, 0.94, ht));
	base_col *= mix(0.88, 1.12, v_seed);
	float rib = 1.0 - abs(UV.x * 2.0 - 1.0);
	base_col = mix(base_col, tip_color.rgb * 1.08, rib * 0.16 * ht);

	vec3 caust_emit = vec3(0.0);
	if (underwater_caustics_strength > 0.001 && v_world_pos.y < water_level) {
		float sub_d = water_level - v_world_pos.y;
		float sub_mask = smoothstep(0.0, 0.15, sub_d) * smoothstep(7.5, 2.2, sub_d);
		vec2 c_xz = v_world_pos.xz + v_world_pos.y * vec2(0.18, 0.12);
		float c1 = texture(caustics_tex, c_xz * underwater_caustics_scale + vec2(TIME * underwater_caustics_speed, TIME * underwater_caustics_speed * 0.62)).r;
		float c2 = texture(caustics_tex, c_xz * (underwater_caustics_scale * 1.37) + vec2(-TIME * underwater_caustics_speed * 0.78, TIME * underwater_caustics_speed * 0.54)).r;
		float c_val = pow(clamp(c1 * 0.6 + c2 * 0.4, 0.0, 1.0), 1.45) * underwater_caustics_strength * sub_mask;
		vec3 caust_col = underwater_caustics_color.rgb * global_warm_light_color.rgb * c_val;
		base_col += caust_col * 0.40;
		caust_emit = caust_col * 0.36;
	}

	ALBEDO = base_col;
	EMISSION = caust_emit;
}

void light() {
	vec3 light_col = LIGHT_COLOR / PI;
	float raw_ndotl = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float atten = clamp(ATTENUATION, 0.0, 1.0);
	float e0 = clamp(shadow_threshold - shadow_smoothness, 0.0, 0.999);
	float e1 = clamp(shadow_threshold + shadow_smoothness, e0 + 0.001, 1.0);

	if (LIGHT_IS_DIRECTIONAL) {
		float shadow_factor = mix(1.0, atten, shadow_attenuation_weight);
		float lit_input = clamp(min(raw_ndotl, shadow_factor), 0.0, 1.0);
		float band_smooth = smoothstep(e0, e1, lit_input);
		float band_ramp = texture(toon_ramp, vec2(lit_input, 0.5)).r;
		float cel_val = mix(band_smooth, band_ramp, step(0.5, use_ramp_texture));
		vec3 teal_shadow = mix(global_shadow_color.rgb, vec3(0.08, 0.36, 0.44), 0.38);
		vec3 shaded = mix(teal_shadow, vec3(1.0), cel_val);
		DIFFUSE_LIGHT += ALBEDO * shaded * light_col;

		float back_dot = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 3.0);
		float sss = back_dot * smoothstep(0.18, 0.95, v_height_t) * translucency_strength * atten;
		float overhead_tip = smoothstep(0.35, 1.0, v_height_t) * 0.16 * translucency_strength * shadow_factor;
		DIFFUSE_LIGHT += translucency_color.rgb * min(sss + overhead_tip, 0.55) * light_col;
	} else {
		float lit_point = smoothstep(e0, e1, raw_ndotl);
		DIFFUSE_LIGHT += ALBEDO * light_col * atten * mix(0.14, 1.0, lit_point);
	}
}
