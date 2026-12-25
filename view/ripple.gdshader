shader_type canvas_item;
// A blow to the table runs through the paper: bends what is drawn below it, and shades the crest of the ripple.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float radius = 200.0;
uniform float strength = 1.0;
uniform float age : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * radius;
	float d = length(p);
	float front = radius * (1.0 - pow(1.0 - age, 2.0)) * 0.9;
	float gap = (d - front) / 24.0;
	float swell = exp(-gap * gap) * (1.0 - age) * strength;
	vec2 out_ = p / max(d, 1.0);
	float slope = -gap * swell;
	vec2 bend = out_ * slope * 15.0;
	vec3 c = textureLod(screen, SCREEN_UV - bend * SCREEN_PIXEL_SIZE, 0.0).rgb;
	// Lit from above, so the side of the crest that faces down is in shade.
	c *= 1.0 + slope * out_.y * -0.55 + swell * 0.1;
	COLOR = vec4(c, smoothstep(0.02, 0.12, swell) * (1.0 - smoothstep(radius * 0.92, radius, d)));
}
