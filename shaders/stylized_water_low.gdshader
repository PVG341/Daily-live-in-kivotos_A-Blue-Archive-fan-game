shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_toon, specular_disabled;

global uniform vec4 global_shadow_color;
global uniform vec4 global_warm_light_color;

uniform vec4 shallow_color : source_color = vec4(0.435, 0.839, 0.769, 1.0);
uniform vec4 deep_color : source_color = vec4(0.122, 0.435, 0.588, 1.0);
uniform float surface_alpha : hint_range(0.3, 1.0) = 0.78;

varying vec2 v_uv_centered;

void vertex() {
	v_uv_centered = UV * 2.0 - vec2(1.0);
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
		ALBEDO = mix(deep_color.rgb, shallow_color.rgb, 0.35);
		ALPHA = 0.68;
	} else {
		float radial_t = clamp(length(v_uv_centered) * 0.85, 0.0, 1.0);
		ALBEDO = mix(deep_color.rgb, shallow_color.rgb, radial_t);
		ALPHA = surface_alpha;
	}
}

void light() {
	vec3 light_col = LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		float ndotl = dot(NORMAL, LIGHT) * 0.5 + 0.5;
		float atten = clamp(ATTENUATION, 0.0, 1.0);
		float band = smoothstep(0.38, 0.55, min(ndotl, mix(1.0, atten, 0.65)));
		vec3 shaded = mix(global_shadow_color.rgb, vec3(1.0), band);
		DIFFUSE_LIGHT += ALBEDO * shaded * mix(vec3(1.0), global_warm_light_color.rgb, 0.12 * band) * light_col;
	} else {
		float ndotl = dot(NORMAL, LIGHT) * 0.5 + 0.5;
		DIFFUSE_LIGHT += ALBEDO * light_col * clamp(ATTENUATION, 0.0, 1.0) * ndotl;
	}
}
