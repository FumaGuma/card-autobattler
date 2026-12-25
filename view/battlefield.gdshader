shader_type canvas_item;
// Wooden table and map for the battlefield. Colors come in flat bands to match the flat unit tokens.

uniform vec2 field_center = vec2(640.0, 380.0);
uniform vec2 field_half = vec2(570.0, 220.0);
uniform float side_tint = 0.15; // 0 for menus, where the map belongs to nobody
uniform float ink_lines = 1.0;
uniform float paper_light = 1.0;
uniform vec3 side_a : source_color;
uniform vec3 side_b : source_color;
// The land, from terrain.gd.
const int HILLS = 10;
const int LABELS = 4;
uniform vec4 hills[HILLS];
uniform vec4 ridges[HILLS];
uniform float phase = 0.0;
uniform float height_step = 0.1;
uniform float index_every = 5.0;
uniform vec3 labels[LABELS]; // x and y, and how wide a gap the lines leave there

#include "res://view/paper.gdshaderinc"

float band(float v, float steps) {
	float s = v * steps;
	float w = fwidth(s);
	return (floor(s) + smoothstep(1.0 - w, 1.0, fract(s))) / steps;
}

// The same as height() in terrain.gd.
float height(vec2 p) {
	vec2 q = p + 13.0 * vec2(sin(p.y / 47.0 + phase), sin(p.x / 53.0 + phase * 1.7));
	q += 4.0 * vec2(sin(p.y / 17.0 + phase * 2.3), sin(p.x / 19.0 + phase * 0.6));
	float h = 0.5 + 0.13 * sin(q.x / 131.0 + phase) * sin(q.y / 103.0 + phase * 1.3) + 0.07 * sin((q.x + q.y) / 83.0 + phase * 2.1);
	for (int i = 0; i < HILLS; i++) {
		vec2 gap = q - hills[i].xy;
		float along = dot(gap, ridges[i].xy);
		float across = gap.y * ridges[i].x - gap.x * ridges[i].y;
		h += hills[i].w * exp(-(along * along * ridges[i].z + across * across) * hills[i].z);
	}
	return h;
}

// Contour lines at even height steps, all equally wide however steep the ground is.
float contours(vec2 p) {
	float h = height(p) / height_step;
	vec2 slope = vec2(height(p + vec2(0.5, 0.0)) - height(p - vec2(0.5, 0.0)), height(p + vec2(0.0, 0.5)) - height(p - vec2(0.0, 0.5))) / height_step;
	float away = abs(fract(h + 0.5) - 0.5) / max(length(slope), 0.004);
	float major = 1.0 - step(0.5, mod(floor(h + 0.5), index_every));
	float line = (1.0 - smoothstep(mix(0.35, 0.75, major), mix(1.05, 1.5, major), away)) * mix(0.72, 1.15, major);
	for (int i = 0; i < LABELS; i++) {
		line *= mix(1.0, smoothstep(labels[i].z - 3.0, labels[i].z, distance(p, labels[i].xy)), step(0.5, labels[i].z));
	}
	return line;
}

vec3 table(vec2 p, float edge) {
	// Planks
	float row = floor(p.y / 72.0);
	float grain = fbm(vec2(p.x * 0.006 + row * 13.0, p.y * 0.11));
	vec3 wood = mix(vec3(0.130, 0.080, 0.055), vec3(0.235, 0.150, 0.095), band(grain, 7.0)) * (0.86 + 0.24 * hash(vec2(row, 3.0)));
	wood *= 0.55 + 0.45 * smoothstep(0.0, 2.5, abs(fract(p.y / 72.0 + 0.5) - 0.5) * 72.0);
	float e = torn_edge(p, edge);
	wood *= mix(0.45, 1.0, smoothstep(0.0, 26.0, box(p - field_center - vec2(4.0, 9.0), field_half + 14.0, 6.0)));
	// Vellum with height contours and a grid
	vec3 paper = mix(vec3(0.435, 0.355, 0.240), vec3(0.545, 0.455, 0.315), band(fbm(p * 0.008 + 70.0), 7.0));
	paper *= (0.94 + 0.10 * noise(p * 0.7)) * paper_light;
	float contour = contours(p);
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
