shader_type canvas_item;
// A title's cloth ribbon: a woven band with braided gold edges, and forked tails folded in behind it.

#include "res://view/paper.gdshaderinc"

uniform vec2 size = vec2(400.0, 70.0); // of the ribbon, without the margin around it
uniform float margin = 24.0;
uniform float tail = 46.0;
uniform float fold = 18.0;
uniform float drop = 10.0; // how much lower the tails hang
uniform float trim = 1.0; // scales the cords, the bow and the waving, for small ribbons
uniform vec4 cloth : source_color = vec4(0.58, 0.13, 0.11, 1.0);
uniform vec4 gold : source_color = vec4(0.85, 0.65, 0.3, 1.0);

// Threads, and soft folds that run down the cloth. Around 1.
float weave(vec2 p, float folds) {
	float threads = 0.5 + 0.25 * sin(p.x * 2.1) * sin(p.y * 2.1) + 0.5 * (noise(p * vec2(0.25, 1.3)) * 0.5 + noise(p * vec2(1.3, 0.25)) * 0.5 - 0.5);
	float soft = noise(vec2(p.x * 0.024 + p.y * 0.006 + 3.0, 1.5)) * 0.7 + noise(vec2(p.x * 0.07 - p.y * 0.01, 8.0)) * 0.3;
	return 0.86 + 0.16 * threads + (soft - 0.5) * folds;
}

// A braided cord. `along` runs with it, `off` is the distance from its middle.
vec4 braid(float along, float off) {
	along /= trim;
	off /= trim;
	float strand = 0.5 + 0.5 * sin(along * 1.05 + off * 1.3);
	float round_ = 1.0 - pow(abs(off) / 2.3, 2.0) * 0.5;
	float shine = pow(0.5 + 0.5 * sin(along * 0.014 - TIME * 0.7), 12.0);
	vec3 c = gold.rgb * mix(0.5, 1.12, strand) * round_ + vec3(0.4, 0.34, 0.2) * shine * strand;
	return vec4(c, 1.0 - smoothstep(1.7, 2.5, abs(off)));
}

vec4 over(vec4 below, vec3 c, float a) {
	return vec4(mix(below.rgb, c, a / max(a + below.a * (1.0 - a), 0.001)), a + below.a * (1.0 - a));
}

void fragment() {
	vec2 p = UV * (size + margin * 2.0) - margin;
	float middle = size.x * 0.5;
	float h = size.y - drop;
	float side = abs(p.x - middle);
	float band = middle - tail;
	// The middle bows up a little.
	float bow = (5.0 * pow(min(side / max(middle, 1.0), 1.0), 2.0) - 2.0) * trim;
	float y = p.y - bow;
	float fray = (noise(p * 0.55) - 0.5) * 1.3;

	// The tails, waving slowly at their ends.
	float u = side - (band - fold);
	float reach = tail + fold;
	float wave = sin(u * 0.09 - TIME * 1.6 + (p.x < middle ? 0.0 : 1.7)) * 2.2 * trim * clamp((u - fold) / tail, 0.0, 1.0);
	float v = y - drop - wave;
	float limit = reach - 17.0 * trim * (1.0 - abs(2.0 * v / h - 1.0));
	float in_tail = max(max(-u, (u - limit) * 0.85), max(-v, v - h)) + fray;
	float in_band = max(side - band, max(-y, y - h)) + fray * 0.7;

	// One soft shadow for all of it.
	float below = max(side - band, max(-(y - 9.0), y - 9.0 - h));
	below = min(below, max(max(-u, u - limit), max(-(v - 7.0), v - 7.0 - h)));
	vec4 c = vec4(0.0, 0.0, 0.0, 0.42 * (1.0 - smoothstep(-7.0, 7.0, below)));

	float ripple = 0.5 + 0.5 * cos(u * 0.09 - TIME * 1.6 + (p.x < middle ? 0.0 : 1.7));
	float tucked = smoothstep(fold - 2.0, fold + 26.0 * trim, u);
	vec3 back = cloth.rgb * 0.74 * weave(p, 0.35) * mix(0.4, 1.0, tucked) * mix(0.86, 1.12, ripple);
	vec4 cord = braid(u, min(v, h - v) - 6.0 * trim);
	back = mix(back, cord.rgb * 0.75 * mix(0.45, 1.0, tucked), cord.a);
	c = over(c, back, 1.0 - smoothstep(-0.7, 0.5, in_tail));

	// Where the cloth folds back under the band.
	float turn = max(max(-u, u - fold), max(h - 1.0 - y, y - h - drop * (1.0 - u / fold)));
	c = over(c, cloth.rgb * 0.3, 1.0 - smoothstep(-0.7, 0.5, turn));

	// The band, rounded like a scroll: lit from above and darker toward the folds.
	float across = clamp(y / h, 0.0, 1.0);
	float light = 1.06 - 0.3 * across * across - 0.34 * smoothstep(band - 46.0 * trim, band, side);
	vec3 front = cloth.rgb * weave(p, 0.42) * light;
	float hem = min(y, h - y);
	front *= 1.0 - 0.3 * (1.0 - smoothstep(0.0, 4.0 * trim, abs(hem - 8.5 * trim)));
	cord = braid(p.x, hem - 6.5 * trim);
	front = mix(front, cord.rgb * mix(1.0, light, 0.7), cord.a);
	c = over(c, front, 1.0 - smoothstep(-0.7, 0.5, in_band));
	COLOR = vec4(c.rgb, c.a * COLOR.a);
}
