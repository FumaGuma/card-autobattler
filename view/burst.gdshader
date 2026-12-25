shader_type canvas_item;
// Magic waves, wards and explosions for battle_fx.gd and unit_view.gd, in flat inked tones like a woodcut.
// The quad reaches `reach` times the effect's radius from its middle.

#include "res://view/paper.gdshaderinc"

uniform int kind = 0; // 0 wave, 1 ward, 2 explosion
uniform float radius = 50.0;
uniform float reach = 1.5;
uniform float age : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.2, 1.0);

vec4 wave(vec2 p, float d) {
	float front = 1.0 - pow(1.0 - age, 3.0);
	float angle = atan(p.y, p.x);
	float rough = fbm(vec2(cos(angle), sin(angle)) * 3.0 + seed + age);
	float gap = front * (0.93 + rough * 0.14) - d;
	// A brush stroke for the crest, thinning out in streaks behind it.
	float width = 0.16 * (1.0 - age * 0.6);
	float crest = smoothstep(0.0, 0.02, gap) * (1.0 - smoothstep(width * 0.25, width, gap));
	float hairs = smoothstep(0.25, 0.65, noise(vec2(angle * 26.0 + seed, gap * 9.0)));
	float trail = smoothstep(0.0, 0.03, gap) * (1.0 - smoothstep(0.0, 0.62, gap)) * hairs;
	float fade = 1.0 - smoothstep(0.45, 1.0, age);
	return vec4(mix(tint.rgb, vec3(1.0), crest * 0.4), max(crest * 0.95, trail * 0.42) * fade * tint.a);
}

vec4 ward(vec2 p, float d) {
	// A glass bubble: a bright rim, bands of light that drift over it, and a glint.
	float rim = smoothstep(0.62, 0.98, d);
	float bands = smoothstep(0.55, 0.75, noise(vec2(p.x * 0.07 + p.y * 0.11 - TIME * 1.3, p.y * 0.03 + seed)));
	vec2 g = p / radius - vec2(-0.42, -0.5);
	float glint = 1.0 - smoothstep(0.08, 0.2, length(g * mat2(vec2(0.75, -0.65), vec2(0.65, 0.75)) * vec2(0.7, 1.9)));
	float a = 0.08 + 0.62 * rim * rim + 0.16 * bands + 0.75 * glint;
	return vec4(mix(tint.rgb, vec3(1.0), max(glint, bands * 0.35)), min(a, 0.95) * (1.0 - smoothstep(0.97, 1.0, d)) * tint.a);
}

vec4 over(vec4 below, vec3 c, float a) {
	return vec4(mix(below.rgb, c, a / max(a + below.a * (1.0 - a), 0.001)), a + below.a * (1.0 - a));
}

// A starburst cut from colored paper with inked edges. It snaps open, tears open from the middle so that the units
// show again, and leaves round puffs that shrink away. Distances are in pixels, for crisp edges at any size.
vec4 boom(vec2 p, float d) {
	const vec3 INK = vec3(0.16, 0.09, 0.05);
	const float SPIKES = 11.0;
	float angle = atan(p.y, p.x) / TAU + 0.5;
	float r = d * radius;
	vec4 c = vec4(INK, 0.0);

	// Puffs of smoke, below the burst.
	float puffing = clamp((age - 0.16) / 0.84, 0.0, 1.0);
	if (puffing > 0.0) {
		float body = 1e5;
		float shine = 1e5;
		for (int i = 0; i < 9; i++) {
			float n = float(i);
			float turn = (n + 0.9 * hash(vec2(n, seed))) / 9.0 * TAU + seed;
			float out_ = mix(0.45, 0.72 + 0.26 * hash(vec2(n, seed + 5.0)), 1.0 - pow(1.0 - puffing, 2.5));
			float big = radius * (0.17 + 0.2 * hash(vec2(n, seed + 9.0))) * (1.0 - pow(puffing, 2.6));
			vec2 q = p - vec2(cos(turn), sin(turn)) * radius * out_ + vec2(0.0, radius * 0.16 * puffing);
			body = min(body, length(q) - big);
			shine = min(shine, length(q + vec2(0.16, 0.24) * big) - big * 0.68);
		}
		float there = 1.0 - smoothstep(0.92, 1.0, puffing);
		c = over(c, INK, (1.0 - smoothstep(1.4, 2.4, body)) * there * 0.9);
		c = over(c, vec3(0.66, 0.52, 0.36), (1.0 - smoothstep(-0.6, 0.4, body)) * there);
		c = over(c, vec3(0.88, 0.77, 0.58), (1.0 - smoothstep(-0.5, 0.5, shine)) * (1.0 - smoothstep(-0.6, 0.4, body)) * there);
	}

	// The star: long and short spikes in turn, no two alike.
	float open = clamp(age / 0.2, 0.0, 1.0) - 1.0;
	float grow = 1.0 + 2.7 * open * open * open + 1.7 * open * open;
	float place = angle * SPIKES + seed;
	float spike = mod(floor(place), SPIKES);
	float tip = 1.0 - abs(2.0 * fract(place) - 1.0);
	float edge = radius * grow * mix(0.6, 0.92 + 0.3 * hash(vec2(spike, floor(seed * 7.0))), pow(tip, 1.25));
	float tear = clamp((age - 0.2) / 0.34, 0.0, 1.0);
	float hole = radius * 1.25 * tear * tear * (0.84 + 0.16 * cos(angle * TAU * 9.0 + seed));
	float star = (1.0 - smoothstep(-0.7, 0.7, r - edge)) * smoothstep(-0.7, 0.7, r - hole) * step(age, 0.56);
	float share = r / max(edge, 1.0) + age * 0.5;
	vec3 paper = vec3(1.0, 0.95, 0.78);
	paper = mix(paper, vec3(1.0, 0.76, 0.25), smoothstep(0.42, 0.44, share));
	paper = mix(paper, vec3(0.95, 0.46, 0.13), smoothstep(0.68, 0.70, share));
	paper = mix(paper, vec3(0.72, 0.18, 0.09), smoothstep(0.98, 1.0, share));
	paper = mix(paper, INK, max(smoothstep(-3.0, -2.0, r - edge), (1.0 - smoothstep(1.6, 2.6, r - hole)) * step(0.001, tear)));
	c = over(c, paper, star);

	// Ink strokes that fly outward.
	float dash = abs(fract(angle * 8.0 + seed * 0.37) - 0.5) / 8.0 * TAU * r;
	float from = radius * mix(0.9, 1.42, clamp(age / 0.4, 0.0, 1.0));
	float to = radius * mix(1.0, 1.46, clamp(age / 0.22, 0.0, 1.0));
	float stroke = (1.0 - smoothstep(0.8, 1.8, dash)) * smoothstep(-0.7, 0.7, r - from) * (1.0 - smoothstep(-0.7, 0.7, r - to));
	return over(c, INK, stroke * 0.85);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * radius * reach;
	float d = length(p) / radius;
	vec4 c = kind == 0 ? wave(p, d) : (kind == 1 ? ward(p, d) : boom(p, d));
	COLOR = vec4(c.rgb, c.a * COLOR.a);
}
