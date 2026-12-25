shader_type spatial;
// Pieces cast shadows but take none, so that a crowd stays readable.
render_mode shadows_disabled;
// Thick paper. Vertex color red marks the cut edge, which shows the bare paper.

uniform sampler2D art : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform float glow = 0.12; // keeps the faces readable in the shade

void fragment() {
	vec3 c = mix(texture(art, UV).rgb, vec3(0.62, 0.54, 0.42), COLOR.r);
	c = mix(c, tint.rgb, tint.a);
	ALBEDO = c;
	EMISSION = c * glow;
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
}
