// Laser-pointer beam: bright at the controller, fading out along its length. Additive, so it glows
// without sorting problems. Drawn on a thin CylinderMesh whose UV.y runs along the beam.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(0.4, 0.82, 1.0, 1.0);
uniform float intensity = 0.9;

void fragment() {
	// UV.y is 0 at the top of the cylinder (controller end) and 1 at the far end.
	float fade = 1.0 - smoothstep(0.0, 1.0, UV.y);
	ALBEDO = color.rgb * intensity * (0.25 + 0.75 * fade);
	ALPHA = fade;
}
