shader_type spatial;
render_mode cull_back;
// A boost pad: bright arrows racing along a dark strip with a glowing frame.
// UV.x is 0 to 1 up the face, UV.y is metres along.

uniform vec2 size = vec2(4.0, 6.0);      // metres: across, along
uniform vec3 hot : source_color = vec3(1.0, 0.62, 0.05);
uniform vec3 pink : source_color = vec3(1.0, 0.12, 0.42);

void fragment() {
	float x = (UV.x - 0.5) * size.x;
	float v = UV.y;
	float edge = min(size.x * 0.5 - abs(x), min(v, size.y - v));
	float frame = 1.0 - smoothstep(0.12, 0.17, edge);
	float ch = fract((v + abs(x) * 0.9) / 1.5 - TIME * 2.2);
	float arrow = smoothstep(0.0, 0.06, ch) * (1.0 - smoothstep(0.46, 0.52, ch));
	float k = clamp(v / max(size.y, 0.1), 0.0, 1.0);
	vec3 glow = mix(hot, pink, k);
	float lit = max(arrow * smoothstep(0.17, 0.3, edge), frame);
	ALBEDO = mix(vec3(0.10, 0.03, 0.16), glow, lit);
	EMISSION = glow * lit * 1.5;
	ROUGHNESS = 0.3;
}
