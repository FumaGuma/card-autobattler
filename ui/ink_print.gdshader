shader_type canvas_item;
// Prints an icon in ink, like a woodcut pressed onto paper: uneven, with gaps where the ink didn't take.

#include "res://view/paper.gdshaderinc"

uniform vec4 ink : source_color = vec4(0.2, 0.13, 0.08, 1.0);
uniform vec2 size = vec2(120.0);
uniform float strength = 0.2;

void fragment() {
	vec2 p = UV * size;
	float shape = texture(TEXTURE, UV).a;
	// Lines cut into the block, broken up by the grain of the paper.
	float cut = smoothstep(0.12, 0.34, abs(fract((p.x + p.y) / 7.0 + noise(p * 0.05) * 0.8) - 0.5) + 0.22 * noise(p * 0.3));
	float took = smoothstep(0.18, 0.5, noise(p * 0.32) * 0.6 + noise(p * 0.06) * 0.4);
	COLOR = vec4(ink.rgb, shape * strength * took * mix(0.45, 1.0, cut) * COLOR.a);
}
