shader_type spatial;
// Falling water: white streaks racing down a turquoise sheet, torn at the sides. UV.y is metres from the top.
render_mode cull_disabled, depth_draw_always;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

void fragment() {
	float side = abs(UV.x * 2.0 - 1.0);
	float t = TIME * 0.55;
	float a = texture(noise, vec2(UV.x * 1.3, UV.y * 0.022 - t)).g;
	float b = texture(noise, vec2(UV.x * 3.7 + 0.3, UV.y * 0.045 - t * 1.7)).g;
	float c = texture(noise, vec2(UV.x * 0.8 + 0.6, UV.y * 0.012 - t * 0.7)).r;
	float streak = smoothstep(0.36, 0.72, a * 0.5 + b * 0.5);
	ALBEDO = mix(vec3(0.30, 0.82, 0.90), vec3(1.0), streak);
	EMISSION = vec3(0.55, 0.85, 0.95) * 0.12;
	ROUGHNESS = 0.35;
	float torn = 1.0 - smoothstep(0.72, 0.98, side + (c - 0.5) * 0.9);
	ALPHA = clamp(torn * mix(0.55, 1.0, streak), 0.0, 1.0);
}
