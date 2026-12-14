// Atmosphere glow: an additive rim on a sphere slightly bigger than the planet.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.62, 0.42);
uniform float power = 3.0;
uniform float strength = 0.9;

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), power);
	ALBEDO = color * rim * strength;
	ALPHA = rim;
}
