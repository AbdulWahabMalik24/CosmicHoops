// Basketball net on an open CylinderMesh: a diamond mesh pattern cut out with alpha scissor
// (stays in the opaque pass, so no sorting cost). UV.x wraps around the cylinder.
shader_type spatial;
render_mode cull_disabled, shadows_disabled;

uniform vec3 color : source_color = vec3(0.92, 0.94, 1.0);
uniform float strands = 14.0;   // whole number, so the pattern wraps without a seam
uniform float rows = 5.0;
uniform float thickness = 0.09;

void fragment() {
	vec2 g = vec2(UV.x * strands, UV.y * rows);
	float a = fract(g.x + g.y);
	float b = fract(g.x - g.y);
	float d = min(min(a, 1.0 - a), min(b, 1.0 - b));
	float aa = fwidth(d);
	ALBEDO = color;
	ROUGHNESS = 0.9;
	ALPHA = 1.0 - smoothstep(thickness - aa, thickness + aa, d);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
