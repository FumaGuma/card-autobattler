shader_type canvas_item;
// Laid over a card: the grain and worn edges of the map's paper, gold leaf on the border of better cards, and
// candlelight that follows the mouse. All of it is faint, so the text stays easy to read.

#include "res://view/paper.gdshaderinc"

uniform vec2 size = vec2(244.0, 310.0);
uniform float border = 3.0;
uniform float radius = 9.0;
uniform float seed = 0.0;
uniform vec4 leaf : source_color = vec4(0.0); // alpha is how much of it there is
uniform vec2 light = vec2(0.5); // where the light falls, as a share of the card
uniform float lit = 0.0;

void fragment() {
	vec2 p = UV * size;
	float edge = box(p - size * 0.5, size * 0.5, radius);
	float on_card = 1.0 - smoothstep(-1.0, 0.0, edge);
	vec2 q = p + seed * 37.0;
	// Fibres, blotches and wear toward the edges.
	float fibre = noise(q * vec2(0.9, 0.22)) * 0.6 + noise(q * 1.7) * 0.4;
	float blotch = noise(q * 0.022) * 0.65 + noise(q * 0.06) * 0.35;
	float wear = smoothstep(-34.0, 2.0, edge + (blotch - 0.5) * 26.0);
	float shade = 0.07 * smoothstep(0.45, 0.85, fibre) + 0.05 * smoothstep(0.4, 0.9, blotch) + 0.24 * wear * wear;
	vec4 c = vec4(0.22, 0.13, 0.06, shade);
	// Warm light around the mouse.
	float glow = lit * 0.26 * (1.0 - smoothstep(0.0, 190.0, distance(p, light * size)));
	c = vec4(mix(c.rgb, vec3(1.0, 0.86, 0.58), glow / max(glow + c.a * (1.0 - glow), 0.001)), glow + c.a * (1.0 - glow));
	// Gold leaf on the border, laid on by hand: worn thin in places, and catching the light in a moving band.
	float rim = smoothstep(-border - 0.8, -border + 0.2, edge);
	float band = p.x * 0.8 + p.y - light.x * lit * 260.0 - TIME * 38.0;
	float shine = pow(0.5 + 0.5 * sin(band * 0.021), 5.0);
	float worn = mix(0.55, 1.0, smoothstep(0.1, 0.5, noise(q * 0.09)));
	vec3 metal = mix(leaf.rgb * 0.62, mix(leaf.rgb, vec3(1.0, 0.98, 0.88), 0.6), shine);
	c = mix(c, vec4(metal, 1.0), rim * worn * leaf.a);
	COLOR = vec4(c.rgb, c.a * on_card * COLOR.a);
}
