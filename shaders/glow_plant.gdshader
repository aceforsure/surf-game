shader_type spatial;
// Mushrooms that glow. Alpha in the vertex colour is how strongly.
render_mode cull_disabled;

void fragment() {
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	ALBEDO = c;
	EMISSION = c * COLOR.a * 1.1;
	ROUGHNESS = 0.35;
}
