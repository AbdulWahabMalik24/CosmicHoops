// Court floor: glossy dark deck with glowing basketball markings, a faint 1 m grid, a tinted key and
// a ring on the shooting spot. Everything is drawn in this one shader (one draw call, no textures).
// Positions are the PlaneMesh's own x/z in metres; the hoop's rim is at (0, hoop_z).
shader_type spatial;

uniform vec2 floor_size = vec2(12.0, 16.0);
uniform vec3 base_color : source_color = vec3(0.045, 0.05, 0.085);
uniform vec3 line_color : source_color = vec3(0.45, 0.82, 1.0);
uniform vec3 accent_color : source_color = vec3(1.0, 0.55, 0.2);
uniform float line_width = 0.05;
uniform float hoop_z = -5.0;
uniform float baseline_z = -6.6;
uniform float free_throw_z = -0.6;
uniform float key_half_width = 2.45;
uniform float three_radius = 5.4;
uniform float three_corner_x = 5.1;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

float line_mask(float dist, float width) {
	float aa = max(fwidth(dist), 0.0005) * 1.2;
	return 1.0 - smoothstep(width * 0.5 - aa, width * 0.5 + aa, abs(dist));
}

float segment(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}

void fragment() {
	vec2 p = local_pos.xz;
	float w = line_width;
	float lines = 0.0;

	// Court boundary (baseline behind the hoop, sidelines, far line).
	float bx = floor_size.x * 0.5 - 0.3;
	float bz = floor_size.y * 0.5 - 0.3;
	lines = max(lines, line_mask(segment(p, vec2(-bx, baseline_z), vec2(bx, baseline_z)), w));
	lines = max(lines, line_mask(segment(p, vec2(-bx, baseline_z), vec2(-bx, bz)), w));
	lines = max(lines, line_mask(segment(p, vec2(bx, baseline_z), vec2(bx, bz)), w));
	lines = max(lines, line_mask(segment(p, vec2(-bx, bz), vec2(bx, bz)), w));

	// Key and free-throw line.
	float kx = key_half_width;
	lines = max(lines, line_mask(segment(p, vec2(-kx, baseline_z), vec2(-kx, free_throw_z)), w));
	lines = max(lines, line_mask(segment(p, vec2(kx, baseline_z), vec2(kx, free_throw_z)), w));
	lines = max(lines, line_mask(segment(p, vec2(-kx, free_throw_z), vec2(kx, free_throw_z)), w));
	lines = max(lines, line_mask(length(p - vec2(0.0, free_throw_z)) - 1.8, w));

	// Three-point line: straight corners, then an arc around the rim.
	float join_z = hoop_z + sqrt(max(three_radius * three_radius - three_corner_x * three_corner_x, 0.0));
	lines = max(lines, line_mask(segment(p, vec2(-three_corner_x, baseline_z), vec2(-three_corner_x, join_z)), w));
	lines = max(lines, line_mask(segment(p, vec2(three_corner_x, baseline_z), vec2(three_corner_x, join_z)), w));
	lines = max(lines, line_mask(length(p - vec2(0.0, hoop_z)) - three_radius, w) * step(join_z, p.y));

	// Faint 1 m grid, fading out toward the edges.
	float edge = min(floor_size.x * 0.5 - abs(p.x), floor_size.y * 0.5 - abs(p.y));
	float edge_fade = smoothstep(0.0, 1.5, edge);
	float grid_dist = min(abs(fract(p.x + 0.5) - 0.5), abs(fract(p.y + 0.5) - 0.5));
	float grid = line_mask(grid_dist, 0.012) * edge_fade;

	float key = step(abs(p.x), kx) * step(baseline_z, p.y) * step(p.y, free_throw_z);
	float spot = line_mask(length(p) - 0.42, 0.035);

	vec3 albedo = mix(base_color, accent_color * 0.2, key * 0.3);
	ALBEDO = albedo * mix(0.5, 1.0, edge_fade);
	METALLIC = 0.35;
	ROUGHNESS = 0.3;
	EMISSION = line_color * (lines * 0.85 + grid * 0.06) + accent_color * (spot * 1.1 + key * 0.025);
}
