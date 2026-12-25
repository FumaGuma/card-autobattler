shader_type canvas_item;
// Magic waves and wards for battle_fx.gd and unit_view.gd, in flat inked tones like a woodcut.
// The quad reaches `reach` times the effect's radius from its middle.

#include "res://view/paper.gdshaderinc"

uniform int kind = 0; // 0 wave, 1 ward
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

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * radius * reach;
	float d = length(p) / radius;
	vec4 c = kind == 0 ? wave(p, d) : ward(p, d);
	COLOR = vec4(c.rgb, c.a * COLOR.a);
}
