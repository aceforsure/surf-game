shader_type spatial;
// Firelight on the sand round a torch. It multiplies what is already on screen, so the sand and its ripples
// show through just as under a real lamp, without the cost of one. Vertex colour: rgb the light, a its strength.
render_mode unshaded, blend_mul, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float energy = 3.4;

void vertex() {
	vec3 to_eye = CAMERA_POSITION_WORLD - VERTEX;
	float dist = length(to_eye);
	VERTEX += to_eye / max(dist, 0.01) * min(0.20 + dist * 0.006, dist * 0.3);
}

void fragment() {
	float r = clamp(length(UV), 0.0, 1.0);
	float fall = (1.0 - r * r);
	float waver = 0.93 + 0.07 * sin(TIME * 7.0 + COLOR.a * 50.0) * sin(TIME * 3.1 + COLOR.a * 90.0);
	ALBEDO = vec3(1.0) + COLOR.rgb * energy * fall * fall * waver * exp(-length(VERTEX) * 0.004);
}
