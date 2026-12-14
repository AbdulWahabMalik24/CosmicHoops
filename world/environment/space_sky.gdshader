// Deep-space sky: a dark gradient, three soft nebula clouds, a faint galactic band and a sun that
// follows the DirectionalLight3D. No textures and no TIME, so Godot bakes its reflections once.
shader_type sky;

uniform vec3 zenith : source_color = vec3(0.006, 0.008, 0.024);
uniform vec3 horizon : source_color = vec3(0.03, 0.022, 0.065);
uniform vec3 nebula_a : source_color = vec3(0.42, 0.09, 0.36);
uniform vec3 nebula_a_dir = vec3(-0.55, 0.3, -0.78);
uniform vec3 nebula_b : source_color = vec3(0.05, 0.26, 0.36);
uniform vec3 nebula_b_dir = vec3(0.75, 0.12, -0.55);
uniform vec3 nebula_c : source_color = vec3(0.2, 0.1, 0.42);
uniform vec3 nebula_c_dir = vec3(0.15, 0.55, 0.82);
uniform vec3 band_normal = vec3(0.35, 1.0, 0.2);
uniform vec3 band_color : source_color = vec3(0.13, 0.11, 0.22);

float glow_toward(vec3 d, vec3 centre, float sharpness) {
	return pow(max(dot(d, normalize(centre)), 0.0), sharpness);
}

void sky() {
	vec3 d = EYEDIR;
	vec3 col = mix(horizon, zenith, smoothstep(-0.05, 0.6, abs(d.y)));

	// Cheap "wisps" so the clouds aren't perfect blobs (no noise texture needed).
	float wisp = 0.5 + 0.5 * sin(d.x * 9.0 + sin(d.y * 7.0 + d.z * 5.0) * 2.0) * sin(d.z * 8.0 - d.y * 4.0);
	col += nebula_a * glow_toward(d, nebula_a_dir, 5.0) * (0.55 + 0.45 * wisp);
	col += nebula_b * glow_toward(d, nebula_b_dir, 7.0) * (0.6 + 0.4 * (1.0 - wisp));
	col += nebula_c * glow_toward(d, nebula_c_dir, 4.0) * 0.8;

	float band_dist = dot(d, normalize(band_normal)) / 0.16;
	col += band_color * exp(-band_dist * band_dist) * (0.5 + 0.5 * wisp);

	if (LIGHT0_ENABLED) {
		float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
		vec3 sun = LIGHT0_COLOR;
		col += sun * smoothstep(0.99965, 0.99985, s) * 3.0;  // disc
		col += sun * pow(s, 400.0) * 0.8;                     // corona
		col += sun * pow(s, 10.0) * 0.05;                     // wide haze
	}
	COLOR = col;
}
