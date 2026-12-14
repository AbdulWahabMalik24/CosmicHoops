// Rounded "glass" panel for world-space UI: a dark gradient fill, a thin glowing border and an
// optional accent bar along the top. Drawn on a QuadMesh; `size` must match the quad (metres) so the
// corners stay round. One draw call, no textures. Used by WorldUtil.add_panel() and WorldButton.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform vec2 size = vec2(1.0, 1.0);
uniform float radius = 0.05;
uniform vec4 fill_top : source_color = vec4(0.07, 0.09, 0.17, 0.9);
uniform vec4 fill_bottom : source_color = vec4(0.025, 0.03, 0.07, 0.9);
uniform vec4 border_color : source_color = vec4(0.4, 0.82, 1.0, 0.85);
uniform float border_width = 0.004;
uniform vec4 accent_color : source_color = vec4(1.0, 0.55, 0.18, 1.0);
uniform float accent_height = 0.0;   // metres; 0 = no accent bar
uniform float highlight = 0.0;       // 0..1, brightens the whole panel (hover / press)

float sd_round_box(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + vec2(r);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * size;          // metres, +y up
	p.y = -p.y;
	float r = min(radius, min(size.x, size.y) * 0.5);
	float d = sd_round_box(p, size * 0.5, r);
	float aa = max(fwidth(d), 0.0005);
	float inside = 1.0 - smoothstep(-aa, aa, d);

	vec4 fill = mix(fill_top, fill_bottom, UV.y);
	// Soft sheen near the top edge.
	fill.rgb += vec3(0.05, 0.07, 0.1) * (1.0 - smoothstep(0.0, 0.35, UV.y)) * fill.a;

	float border = smoothstep(-border_width - aa, -border_width + aa, d) * inside;
	// Border is brightest at the top and fades a little toward the bottom.
	float border_strength = border_color.a * mix(1.0, 0.55, UV.y);

	float accent = 0.0;
	if (accent_height > 0.0) {
		accent = smoothstep(size.y * 0.5 - accent_height - aa, size.y * 0.5 - accent_height + aa, p.y) * inside;
	}

	vec3 col = fill.rgb;
	col = mix(col, border_color.rgb, border * border_strength);
	col = mix(col, accent_color.rgb, accent);
	col += highlight * border_color.rgb * 0.25;

	float alpha = max(fill.a, max(border * border_strength, accent)) * inside;
	ALBEDO = col;
	ALPHA = clamp(alpha + highlight * 0.1 * inside, 0.0, 1.0);
}
