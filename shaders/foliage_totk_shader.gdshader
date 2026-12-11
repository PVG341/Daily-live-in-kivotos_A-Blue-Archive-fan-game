shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;

uniform vec4 root_color : source_color = vec4(0.18, 0.44, 0.26, 1.0);
uniform vec4 tip_color : source_color = vec4(0.56, 0.82, 0.36, 1.0);
uniform float gradient_min_y : hint_range(-10.0, 10.0) = 0.0;
uniform float gradient_max_y : hint_range(-10.0, 20.0) = 1.5;
uniform float gradient_power : hint_range(0.2, 4.0) = 1.0;

uniform sampler2D albedo_texture : source_color, hint_default_white;
uniform float use_albedo_texture : hint_range(0.0, 1.0) = 0.0;

uniform float use_upward_normal : hint_range(0.0, 1.0) = 0.0;
uniform vec4 macro_tint_color : source_color = vec4(0.68, 0.84, 0.34, 1.0);
uniform float macro_variation_strength : hint_range(0.0, 1.0) = 0.0;
uniform float macro_variation_scale : hint_range(0.01, 1.0) = 0.14;

uniform float wind_strength : hint_range(0.0, 0.5) = 0.08;
uniform float wind_speed : hint_range(0.0, 6.0) = 1.8;
uniform vec2 wind_direction = vec2(1.0, 0.45);
uniform float wind_time_offset : hint_range(0.0, 100.0) = 0.0;

uniform vec4 shadow_color : source_color = vec4(0.42, 0.46, 0.68, 1.0);
uniform float shadow_threshold : hint_range(0.0, 1.0) = 0.45;
uniform float shadow_smoothness : hint_range(0.001, 0.25) = 0.08;
uniform float use_ramp_texture : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D toon_ramp : source_color, repeat_disable, hint_default_white;
uniform float shadow_attenuation_weight : hint_range(0.0, 1.0) = 0.80;

varying float v_height_t;
varying vec2 v_world_xz;
varying float v_wind_crest;

void vertex() {
	float span = max(0.001, gradient_max_y - gradient_min_y);
	float h = clamp((VERTEX.y - gradient_min_y) / span, 0.0, 1.0);
	v_height_t = h;

	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_xz = world_pos.xz;
	v_wind_crest = 0.0;

	if (wind_strength > 0.0001) {
		vec2 dir = length(wind_direction) > 0.0001 ? normalize(wind_direction) : vec2(1.0, 0.0);
		float phase = TIME * wind_speed + wind_time_offset + dot(world_pos.xz, dir) * 0.45;
		float gust = sin(phase) * 0.65 + cos(phase * 1.73 + world_pos.z * 0.35) * 0.35;
		float sway = gust * (wind_strength * 2.2) * (h * h);
		vec3 world_sway = vec3(dir.x * sway, -abs(sway) * 0.14, dir.y * sway);
		VERTEX += (inverse(MODEL_MATRIX) * vec4(world_sway, 0.0)).xyz;
		v_wind_crest = clamp(gust * 0.5 + 0.5, 0.0, 1.0) * h;
	}
}

void fragment() {
	if (use_upward_normal > 0.5) {
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	}
	float grad = pow(clamp(v_height_t, 0.0, 1.0), gradient_power);
	vec3 base_col = mix(root_color.rgb, tip_color.rgb, grad);
	if (macro_variation_strength > 0.001) {
		float w1 = sin(v_world_xz.x * macro_variation_scale + cos(v_world_xz.y * macro_variation_scale * 0.85));
		float w2 = cos(v_world_xz.y * macro_variation_scale * 1.25 - v_world_xz.x * macro_variation_scale * 0.55);
		float patch_mix = clamp((w1 * 0.5 + w2 * 0.5) * 0.5 + 0.5, 0.0, 1.0);
		float tint_w = mix(patch_mix * 0.72, 1.0, v_wind_crest * 0.55) * macro_variation_strength * smoothstep(0.08, 0.95, v_height_t);
		base_col = mix(base_col, macro_tint_color.rgb, clamp(tint_w, 0.0, 0.85));
	}
	if (use_albedo_texture > 0.5) {
		base_col *= texture(albedo_texture, UV).rgb;
	}
	ALBEDO = base_col;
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
		vec3 shaded = mix(shadow_color.rgb, vec3(1.0), cel_val);
		float tip_sun = smoothstep(0.55, 1.0, v_height_t) * cel_val * 0.12;
		DIFFUSE_LIGHT += ALBEDO * (shaded + vec3(tip_sun)) * light_col;
	} else {
		float lit_point = smoothstep(e0, e1, raw_ndotl);
		DIFFUSE_LIGHT += ALBEDO * light_col * atten * mix(0.35, 1.0, lit_point);
	}
}
