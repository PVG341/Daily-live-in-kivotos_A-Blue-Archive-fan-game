shader_type spatial;
render_mode diffuse_toon, specular_disabled;

global uniform vec4 global_shadow_color;
global uniform vec4 global_warm_light_color;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white;
uniform vec4 shadow_color : source_color = vec4(0.56, 0.58, 0.78, 1.0);
uniform float shadow_threshold : hint_range(0.0, 1.0) = 0.45;
uniform float shadow_smoothness : hint_range(0.001, 0.25) = 0.08;
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.0;

uniform float use_ramp_texture : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D toon_ramp : source_color, repeat_disable, hint_default_white;
uniform float shadow_attenuation_weight : hint_range(0.0, 1.0) = 0.85;
uniform float face_shading_softness : hint_range(0.0, 1.0) = 0.0;
uniform float use_global_palette : hint_range(0.0, 1.0) = 0.0;
uniform vec4 rim_color : source_color = vec4(1.0, 0.96, 0.86, 1.0);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.0;
uniform float rim_power : hint_range(1.0, 8.0) = 2.6;
uniform float rim_threshold : hint_range(0.0, 1.0) = 0.45;

uniform float underwater_caustics_strength : hint_range(0.0, 1.5) = 0.0;
uniform float underwater_caustics_scale : hint_range(0.05, 2.0) = 0.28;
uniform float underwater_caustics_speed : hint_range(0.0, 0.5) = 0.04;
uniform float underwater_water_level : hint_range(-10.0, 10.0) = -0.15;
uniform vec4 underwater_caustics_color : source_color = vec4(0.75, 0.98, 0.96, 1.0);
uniform sampler2D caustics_tex : repeat_enable, filter_linear_mipmap, hint_default_black;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec4 tex_color = texture(albedo_texture, UV);
	vec3 base_col = albedo_color.rgb * tex_color.rgb;
	vec3 caust_emit = vec3(0.0);
	if (underwater_caustics_strength > 0.001 && v_world_pos.y < underwater_water_level) {
		float sub_d = underwater_water_level - v_world_pos.y;
		float sub_mask = smoothstep(0.0, 0.15, sub_d) * smoothstep(7.5, 2.2, sub_d);
		float up_face = clamp(v_world_normal.y * 0.72 + 0.35, 0.0, 1.0);
		vec2 c_xz = v_world_pos.xz + v_world_pos.y * vec2(0.18, 0.12);
		float c1 = texture(caustics_tex, c_xz * underwater_caustics_scale + vec2(TIME * underwater_caustics_speed, TIME * underwater_caustics_speed * 0.62)).r;
		float c2 = texture(caustics_tex, c_xz * (underwater_caustics_scale * 1.37) + vec2(-TIME * underwater_caustics_speed * 0.78, TIME * underwater_caustics_speed * 0.54)).r;
		float c_val = pow(clamp(c1 * 0.6 + c2 * 0.4, 0.0, 1.0), 1.4) * underwater_caustics_strength * sub_mask * up_face;
		vec3 caust_col = underwater_caustics_color.rgb * global_warm_light_color.rgb * c_val;
		base_col += caust_col * 0.45;
		caust_emit = caust_col * 0.48;
	}
	ALBEDO = base_col;
	EMISSION = caust_emit;
}

void light() {
	float raw_ndotl = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float biased_ndotl = mix(raw_ndotl, raw_ndotl * 0.65 + 0.35, face_shading_softness);
	float atten = clamp(ATTENUATION, 0.0, 1.0);
	vec3 light_col = LIGHT_COLOR / PI;
	float e0 = clamp(shadow_threshold - shadow_smoothness, 0.0, 0.999);
	float e1 = clamp(shadow_threshold + shadow_smoothness, e0 + 0.001, 1.0);

	if (LIGHT_IS_DIRECTIONAL) {
		float shadow_factor = mix(1.0, atten, shadow_attenuation_weight);
		float lit_input = clamp(min(biased_ndotl, shadow_factor), 0.0, 1.0);
		float band_smooth = smoothstep(e0, e1, lit_input);
		float band_ramp = texture(toon_ramp, vec2(lit_input, 0.5)).r;
		float cel_val = mix(band_smooth, band_ramp, step(0.5, use_ramp_texture));
		vec3 eff_shadow_col = mix(shadow_color.rgb, global_shadow_color.rgb, use_global_palette);
		float face_floor = face_shading_softness * 0.42 * use_global_palette;
		eff_shadow_col = max(eff_shadow_col, vec3(face_floor, face_floor * 1.02, face_floor * 1.15));
		vec3 shaded = mix(eff_shadow_col, vec3(1.0), cel_val);
		DIFFUSE_LIGHT += ALBEDO * shaded * light_col;

		if (rim_strength > 0.001) {
			float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
			float r0 = clamp(rim_threshold, 0.0, 0.99);
			float r1 = clamp(rim_threshold + 0.18, r0 + 0.001, 1.0);
			float rim_mask = smoothstep(r0, r1, fresnel);
			float light_mask = smoothstep(0.12, 0.55, raw_ndotl) * shadow_factor;
			vec3 eff_rim_col = mix(rim_color.rgb, global_warm_light_color.rgb, use_global_palette);
			DIFFUSE_LIGHT += eff_rim_col * rim_mask * light_mask * rim_strength * light_col;
		}
	} else {
		float lit_point = smoothstep(e0, e1, biased_ndotl);
		DIFFUSE_LIGHT += ALBEDO * light_col * atten * mix(0.10, 1.0, lit_point);
		if (rim_strength > 0.001) {
			float fresnel_pt = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
			float rim_pt = smoothstep(rim_threshold, min(1.0, rim_threshold + 0.22), fresnel_pt) * lit_point;
			DIFFUSE_LIGHT += light_col * atten * rim_pt * (rim_strength * 0.65);
		}
	}
}
