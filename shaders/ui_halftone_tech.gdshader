shader_type canvas_item;

uniform vec4 base_color : source_color = vec4(0.945, 0.973, 0.996, 0.98);
uniform vec4 dot_color : source_color = vec4(0.11, 0.60, 0.96, 0.14);
uniform vec4 stripe_color : source_color = vec4(0.11, 0.60, 0.96, 0.08);
uniform float dot_spacing = 16.0;
uniform float dot_radius = 2.0;

void fragment() {
	vec2 px = UV / max(TEXTURE_PIXEL_SIZE, vec2(0.0001));
	vec2 grid = mod(px, vec2(dot_spacing)) - vec2(dot_spacing * 0.5);
	float dist = length(grid);
	float dot_mask = 1.0 - smoothstep(dot_radius - 0.6, dot_radius + 0.6, dist);

	// Diagonal tech accent fade toward top-right corner
	float corner_fade = smoothstep(0.35, 1.0, UV.x * 0.65 + (1.0 - UV.y) * 0.35);
	float stripe = step(0.82, fract((UV.x - UV.y) * 14.0)) * corner_fade;

	vec4 col = mix(base_color, dot_color, dot_mask * corner_fade * dot_color.a);
	col = mix(col, stripe_color, stripe * stripe_color.a);
	col.a = base_color.a;
	COLOR = col;
}
