shader_type canvas_item;
// Burns a picture of a card away from its lower edge up, with a glowing rim like the map's in a dragon fight.

#include "res://view/paper.gdshaderinc"

uniform vec2 size = vec2(220.0, 266.0); // of the picture
uniform vec2 card = vec2(180.0, 226.0); // of the card in the middle of it
uniform float radius = 9.0;
uniform vec3 gem = vec3(0.0); // center and size of the gem that sticks out
uniform float burnt : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV * size;
	vec4 c = texture(TEXTURE, UV);
	float edge = min(box(p - size * 0.5, card * 0.5, radius), distance(p, gem.xy) - gem.z);
	// How far this spot is above the fire, in pixels. One edge climbs from the lower left corner, and the noise
	// only makes it wavy: it is too weak to open holes ahead of the fire.
	float climb = (size.y - p.y) + p.x * 0.3;
	float wave = (noise(p * 0.022) - 0.5) * 44.0 + (noise(p * 0.09) - 0.5) * 11.0;
	float front = climb + wave - mix(-10.0, size.y + size.x * 0.3 + 10.0, burnt);
	// From the fire up: a glowing rim, black char, then scorched brown paper.
	c.rgb *= mix(vec3(0.42, 0.27, 0.16), vec3(1.0), smoothstep(10.0, 46.0, front));
	c.rgb = mix(vec3(0.05, 0.03, 0.02), c.rgb, smoothstep(5.0, 17.0, front));
	float flicker = 0.75 + 0.25 * noise(p * 0.12 + vec2(0.0, TIME * 9.0));
	c.rgb = mix(c.rgb, vec3(1.0, 0.46, 0.1) * flicker, 1.0 - smoothstep(2.0, 6.5, front));
	c.rgb = mix(c.rgb, vec3(1.0, 0.86, 0.5), 1.0 - smoothstep(0.5, 2.6, front));
	c.a = smoothstep(-0.6, 0.6, front) * (1.0 - smoothstep(-0.6, 0.6, edge));
	COLOR = c;
}
