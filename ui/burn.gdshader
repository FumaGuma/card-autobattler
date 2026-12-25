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
	float ragged = noise(p * 0.035) * 0.65 + noise(p * 0.11) * 0.35;
	float height = 1.0 - p.y / size.y;
	float front = (height * 0.75 + ragged * 0.55) * 100.0 - mix(-14.0, 142.0, burnt);
	c.rgb = mix(vec3(0.06, 0.035, 0.025), c.rgb, smoothstep(2.0, 15.0, front));
	c.rgb = mix(c.rgb, vec3(1.0, 0.5, 0.12), 1.0 - smoothstep(0.5, 3.4, abs(front - 1.0)));
	c.a = smoothstep(-0.6, 0.6, front) * (1.0 - smoothstep(-0.6, 0.6, edge));
	COLOR = c;
}
