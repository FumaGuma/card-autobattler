shader_type spatial;
// The painted map and table, plus the marks the battle leaves on them.

uniform sampler2D ground : filter_linear_mipmap_anisotropic;
uniform sampler2D marks : filter_linear, repeat_disable;
uniform vec2 marks_from; // where the marks' texture begins and ends, in UV
uniform vec2 marks_to;
uniform float gain = 1.15; // the 2D map is painted dark, as if already lit

void fragment() {
	vec3 c = texture(ground, UV).rgb;
	vec2 at = (UV - marks_from) / (marks_to - marks_from);
	if (at.x > 0.0 && at.y > 0.0 && at.x < 1.0 && at.y < 1.0) {
		vec4 m = texture(marks, at);
		c = c * (1.0 - m.a) + m.rgb;
	}
	// Gentler than a true conversion, so the wood doesn't sink into black.
	c = mix(vec3(dot(c, vec3(0.3, 0.6, 0.1))), c, 0.8);
	ALBEDO = pow(c, vec3(1.45)) * gain;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}
