// Gas-giant surface: wavy latitude bands, lit by the scene's sun. Drawn on a SphereMesh.
shader_type spatial;

uniform vec3 color_a : source_color = vec3(0.86, 0.52, 0.34);
uniform vec3 color_b : source_color = vec3(0.5, 0.24, 0.22);
uniform vec3 color_c : source_color = vec3(0.96, 0.84, 0.64);

void fragment() {
	float lat = UV.y;
	float warp = sin(UV.x * 18.85 + lat * 9.0) * 0.012 + sin(UV.x * 31.4 - lat * 20.0) * 0.006;
	float y = lat + warp;
	float wide = 0.5 + 0.5 * sin(y * 46.0);
	float fine = 0.5 + 0.5 * sin(y * 113.0 + 1.3);
	vec3 col = mix(color_b, color_a, wide);
	col = mix(col, color_c, smoothstep(0.65, 1.0, fine) * 0.45);
	col *= mix(0.55, 1.0, sin(lat * 3.14159));  // darker poles
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
