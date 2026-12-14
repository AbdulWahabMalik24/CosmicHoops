// Faceted rock for asteroids and the moon: flat-shaded from screen-space derivatives, tinted per
// instance through the MultiMesh colour.
shader_type spatial;

uniform vec3 color : source_color = vec3(0.26, 0.24, 0.27);

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(n, VIEW) < 0.0) {
		n = -n;
	}
	NORMAL = n;
	ALBEDO = color * COLOR.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.15;
}
