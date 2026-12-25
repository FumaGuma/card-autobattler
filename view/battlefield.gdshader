shader_type canvas_item;
// Wooden table and map for the battlefield. Colors come in flat bands to match the flat unit tokens.

uniform vec2 field_center = vec2(640.0, 380.0);
uniform vec2 field_half = vec2(570.0, 220.0);
uniform float side_tint = 0.15; // 0 for menus, where the map belongs to nobody
uniform float ink_lines = 1.0;
uniform float paper_light = 1.0;
uniform vec3 side_a : source_color;
uniform vec3 side_b : source_color;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + 17.3;
		a *= 0.5;
	}
	return v;
}

float box(vec2 p, vec2 half_size, float r) {
	vec2 d = abs(p) - half_size + r;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

float band(float v, float steps) {
	float s = v * steps;
	float w = fwidth(s);
	return (floor(s) + smoothstep(1.0 - w, 1.0, fract(s))) / steps;
}

vec3 table(vec2 p, float edge) {
	// Planks
	float row = floor(p.y / 72.0);
	float grain = fbm(vec2(p.x * 0.006 + row * 13.0, p.y * 0.11));
	vec3 wood = mix(vec3(0.130, 0.080, 0.055), vec3(0.235, 0.150, 0.095), band(grain, 7.0)) * (0.86 + 0.24 * hash(vec2(row, 3.0)));
	wood *= 0.55 + 0.45 * smoothstep(0.0, 2.5, abs(fract(p.y / 72.0 + 0.5) - 0.5) * 72.0);
	float e = edge - 16.0 + (fbm(p * 0.05) - 0.5) * 15.0;
	wood *= mix(0.45, 1.0, smoothstep(0.0, 26.0, box(p - field_center - vec2(4.0, 9.0), field_half + 14.0, 6.0)));
	// Vellum with height contours and a grid
	float h = fbm(p * vec2(0.0042, 0.0052) + 4.0);
	vec3 paper = mix(vec3(0.435, 0.355, 0.240), vec3(0.545, 0.455, 0.315), band(fbm(p * 0.008 + 70.0), 7.0));
	paper *= (0.94 + 0.10 * noise(p * 0.7)) * paper_light;
	float lines = h * 15.0;
	float contour = 1.0 - smoothstep(0.0, 1.0, abs(fract(lines - 0.5) - 0.5) / fwidth(lines) - 0.35);
	vec2 g = abs(fract((p - field_center) / 95.0 - 0.5) - 0.5) * 95.0;
	float grid = 1.0 - smoothstep(0.4, 1.1, min(g.x, g.y));
	vec3 ink = vec3(0.215, 0.140, 0.085);
	paper = mix(paper, ink, (contour * 0.30 + grid * 0.10) * ink_lines);
	paper *= mix(0.62, 1.0, smoothstep(0.0, -46.0, e));
	float frame = abs(edge + 4.0);
	paper = mix(paper, ink, (1.0 - smoothstep(0.8, 1.6, frame)) * 0.7);
	return mix(paper, wood, smoothstep(-0.8, 0.8, e));
}

void fragment() {
	vec2 p = UV * vec2(1280.0, 720.0);
	float edge = box(p - field_center, field_half, 10.0);
	vec3 c = table(p, edge);
	// Each side's home edge carries a hint of its color.
	float x = (p.x - field_center.x) / field_half.x;
	float inside = 1.0 - smoothstep(-6.0, 6.0, edge);
	c = mix(c, side_a, side_tint * inside * smoothstep(-0.72, -1.02, x));
	c = mix(c, side_b, side_tint * inside * smoothstep(0.72, 1.02, x));
	// Quiet the corners.
	c *= 1.0 - 0.38 * smoothstep(0.75, 1.25, length((p - vec2(640.0, 380.0)) / vec2(720.0, 420.0)));
	COLOR = vec4(c, 1.0);
}
