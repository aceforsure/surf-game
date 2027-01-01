shader_type spatial;
// The stream that runs down the canyon. UV.x crosses it, UV.y runs along it in metres.
render_mode cull_disabled, depth_draw_always;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 deep : source_color = vec3(0.0, 0.52, 0.62);
uniform vec3 shallow : source_color = vec3(0.25, 0.93, 0.86);

void fragment() {
	float edge = abs(UV.x * 2.0 - 1.0);
	vec2 flow = vec2(UV.x * 0.45, UV.y * 0.085);
	float t = TIME * 0.22;
	vec4 a = texture(noise, flow * vec2(1.0, 1.0) - vec2(0.02 * sin(TIME * 0.4), t));
	vec4 b = texture(noise, flow * vec2(2.3, 2.1) + vec2(0.37, -t * 2.6));
	float ripple = a.g * 0.55 + b.g * 0.45;
	float foam = smoothstep(0.55, 0.74, ripple + 0.28 * smoothstep(0.55, 1.0, edge) + 0.10 * sin(UV.y * 0.7 + a.r * 4.0));
	vec3 col = mix(deep, shallow, smoothstep(0.1, 0.9, edge * 0.7 + ripple * 0.5));
	ALBEDO = mix(col, vec3(1.0), foam);
	EMISSION = col * 0.10;
	vec3 nm = vec3((a.g - 0.5) + (b.g - 0.5), (a.b - 0.5) + (b.r - 0.5), 1.0);
	NORMAL_MAP = normalize(nm) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.9;
	ROUGHNESS = mix(0.06, 0.6, foam);
	SPECULAR = 0.6;
	ALPHA = mix(0.86, 1.0, foam) * (1.0 - smoothstep(0.9, 1.0, edge + (a.g - 0.5) * 0.35));
}
