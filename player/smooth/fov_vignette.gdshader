shader_type spatial;
// Vignette for field-of-view restriction. Drawn on a small sphere centred on the head, so it works for
// both eyes. Everything farther than `aperture` radians from the view direction fades to the colour.
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_mix;

// Half-angle (radians) of the fully clear cone around the view direction.
uniform float aperture = 1.3;
// Width (radians) of the fade from clear to fully dark, outside the aperture.
uniform float feather = 0.3;
uniform vec4 vignette_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);

varying vec3 view_dir;

void vertex() {
	// Direction of this point on the sphere in the camera's own space (-Z is straight ahead).
	view_dir = normalize(VERTEX);
}

void fragment() {
	float angle = acos(clamp(dot(normalize(view_dir), vec3(0.0, 0.0, -1.0)), -1.0, 1.0));
	ALBEDO = vignette_color.rgb;
	ALPHA = smoothstep(aperture, aperture + feather, angle) * vignette_color.a;
}
