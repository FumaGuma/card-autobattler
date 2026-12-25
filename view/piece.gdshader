shader_type canvas_item;
// Paints a unit's piece: brushed enamel on wood, lit from above, with whatever the unit suffers from showing on it.
// Dead pieces burn to ash. Drawn over the flat shapes of unit_view.gd, whose colors stay what they are.

#include "res://view/paper.gdshaderinc"

uniform float radius = 20.0;
uniform float seed = 0.0;
uniform float frost : hint_range(0.0, 1.0) = 0.0;
uniform float venom : hint_range(0.0, 1.0) = 0.0;
uniform float burnt : hint_range(0.0, 1.0) = 0.0;

varying vec2 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec4 c = COLOR;
	vec2 p = at / radius;
	vec2 q = at + seed * 53.0;
	// Brush strokes, worn spots, and light from above.
	float brush = noise(vec2(q.x * 0.16 + q.y * 0.05, q.y * 0.75));
	float light = 1.05 - 0.2 * p.y + (brush - 0.5) * 0.16;
	light -= 0.12 * smoothstep(0.62, 0.78, noise(q * 0.22));
	c.rgb *= light;
	// A glint on the enamel.
	float glint = 1.0 - smoothstep(0.1, 0.62, length((p - vec2(-0.32, -0.5)) * vec2(0.8, 1.5)));
	c.rgb += vec3(1.0, 0.94, 0.8) * glint * 0.17;

	if (venom > 0.0) {
		// Blotches that well up, mostly around the rim, so the icon stays clear.
		float blot = noise(q * 0.17 + vec2(0.0, TIME * 0.9)) * 0.7 + noise(q * 0.4 + vec2(0.0, TIME * 1.6)) * 0.3;
		blot -= 0.3 * (1.0 - smoothstep(0.35, 0.85, length(p)));
		float sick = smoothstep(0.5, 0.56, blot) * venom;
		c.rgb = mix(c.rgb, vec3(0.32, 0.62, 0.12) * (0.75 + 0.6 * blot), sick * 0.8);
		c.rgb = mix(c.rgb, vec3(0.1, 0.22, 0.04), smoothstep(0.03, 0.0, abs(blot - 0.52)) * venom * 0.7);
	}
	if (frost > 0.0) {
		// Ice creeping in from the rim, with needles. The middle keeps the side's color.
		float angle = atan(p.y, p.x);
		float needles = abs(fract(angle * 2.9 + noise(q * 0.12) * 1.6) - 0.5) * 0.55 + noise(q * 0.45) * 0.3;
		float ice = smoothstep(-0.03, 0.07, length(p) - 1.0 + frost * 0.42 - needles * 0.8);
		c.rgb = mix(c.rgb, mix(vec3(0.62, 0.84, 0.96), vec3(1.0), needles), ice * 0.9);
	}
	if (burnt > 0.0) {
		float left = noise(q * 0.09) * 0.42 + noise(q * 0.3) * 0.14 + (1.0 - length(p) * 0.7) * 0.6 - mix(-0.25, 1.18, burnt);
		c.rgb = mix(vec3(0.07, 0.045, 0.03), c.rgb, smoothstep(0.05, 0.28, left));
		c.rgb = mix(vec3(1.0, 0.5, 0.12), c.rgb, smoothstep(0.015, 0.06, left));
		c.a *= smoothstep(-0.015, 0.015, left);
	}
	COLOR = c;
}
