// Planetary ring on a flat QuadMesh: banded, semi-transparent, with a dark gap.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.92, 0.8, 0.6);
uniform float inner = 0.6;
uniform float outer = 0.98;

void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float ring = smoothstep(inner, inner + 0.02, r) * (1.0 - smoothstep(outer - 0.02, outer, r));
	float bands = 0.55 + 0.45 * sin(r * 140.0) * sin(r * 37.0 + 1.0);
	float gap = 1.0 - (1.0 - smoothstep(0.0, 0.012, abs(r - 0.8))) * 0.85;
	ALBEDO = color * (0.7 + 0.3 * bands);
	ALPHA = ring * bands * gap * 0.75;
}
