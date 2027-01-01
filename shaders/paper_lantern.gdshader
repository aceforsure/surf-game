shader_type spatial;
// A round paper lantern with a candle in it: brightest in the middle, ribbed, with dark rims at top and bottom.
render_mode unshaded, shadows_disabled;

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rib = 0.82 + 0.18 * smoothstep(0.0, 0.35, abs(fract(UV.y * 9.0) - 0.5));
	float rim = smoothstep(0.04, 0.07, UV.y) * (1.0 - smoothstep(0.93, 0.96, UV.y));
	vec3 glow = mix(COLOR.rgb * 0.45, mix(COLOR.rgb, vec3(1.0, 0.72, 0.30), 0.30) * 1.05, facing * facing);
	ALBEDO = mix(vec3(0.10, 0.03, 0.02), glow * rib, rim);
}
