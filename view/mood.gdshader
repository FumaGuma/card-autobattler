shader_type canvas_item;
// Lays a battle's mood over the painted map and table: a tint, something creeping in from the map's edges
// (burns, frost, moss) and drifting mist. Colors come in flat bands to match the map.

#include "res://view/paper.gdshaderinc"

uniform sampler2D grain : repeat_enable, filter_linear;
uniform vec2 field_center = vec2(640.0, 380.0);
uniform vec2 field_half = vec2(570.0, 220.0);
uniform vec4 tint : source_color = vec4(0.0); // alpha is the strength
uniform float creep = 0.0; // how far in from the edge, in pixels
uniform vec4 creep_color : source_color = vec4(0.0);
uniform vec4 rim_color : source_color = vec4(0.0);
uniform float rim_pulse = 0.0;
uniform vec4 mist_color : source_color = vec4(0.0);
// With a reach, the mood only spreads that far from a point, as on the route map.
uniform vec2 seep_from = vec2(0.0);
uniform float seep_reach = 0.0;

vec4 over(vec4 below, vec4 above) {
	float a = above.a + below.a * (1.0 - above.a);
	return vec4((above.rgb * above.a + below.rgb * below.a * (1.0 - above.a)) / max(a, 0.001), a);
}

void fragment() {
	vec2 p = UV * vec2(1280.0, 720.0);
	vec4 c = tint;
	vec2 d = abs(p - field_center) - field_half;
	float inside = -max(d.x, d.y);
	if (creep > 0.0) {
		float on_map = 1.0 - smoothstep(-0.8, 0.8, torn_edge(p, box(p - field_center, field_half, 10.0)));
		float ragged = texture(grain, p / 640.0).r * 0.85 + texture(grain, p / 210.0).r * 0.15;
		// Below 0 is covered. The corners fill first.
		float corner = length(max(d + 150.0, 0.0)) / 150.0;
		float edge = inside + 12.0 - creep * (0.35 + 1.5 * (ragged - 0.25)) * (0.75 + 0.45 * corner);
		float body = 1.0 - smoothstep(-1.2, 1.2, edge);
		float half_way = 0.55 * (1.0 - smoothstep(9.0, 11.0, edge));
		c = over(c, vec4(creep_color.rgb, creep_color.a * max(body, half_way * 0.6) * on_map));
		float glow = 0.75 + 0.25 * sin(TIME * 2.6 + ragged * 40.0) * rim_pulse;
		float rim = 1.0 - smoothstep(0.8, 3.2, abs(edge));
		c = over(c, vec4(rim_color.rgb, rim_color.a * rim * glow * on_map));
	}
	if (mist_color.a > 0.0) {
		float m = texture(grain, p / vec2(900.0, 520.0) + vec2(TIME * 0.011, 0.0)).r * 0.6
			+ texture(grain, p / vec2(520.0, 300.0) - vec2(TIME * 0.017, TIME * 0.004)).r * 0.4;
		float veil = smoothstep(0.30, 0.85, m) * smoothstep(90.0, 230.0, p.y) * (0.35 + 0.65 * smoothstep(-30.0, 40.0, inside));
		c = over(c, vec4(mist_color.rgb, mist_color.a * veil));
	}
	if (seep_reach > 0.0) {
		float far = distance(p, seep_from) + (texture(grain, p / 700.0).r - 0.5) * seep_reach * 0.7;
		c.a *= 1.0 - smoothstep(seep_reach * 0.5, seep_reach, far);
	}
	COLOR = c;
}
