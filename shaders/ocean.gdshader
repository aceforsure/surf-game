shader_type spatial;
// The sea. It knows the island's height map, so the water pales over the shallows and breaks in
// foam lines that roll up the beach.
render_mode cull_back, depth_draw_always;

uniform sampler2D ground : filter_linear, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec2 ground_origin;
uniform vec2 ground_size;
uniform vec3 deep_color : source_color = vec3(0.0, 0.25, 0.62);
uniform vec3 mid_color : source_color = vec3(0.0, 0.60, 0.80);
uniform vec3 shallow_color : source_color = vec3(0.35, 0.95, 0.86);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 g = (wpos.xz - ground_origin) / ground_size;
	vec2 rim = smoothstep(vec2(0.0), vec2(0.05), g) * (1.0 - smoothstep(vec2(0.95), vec2(1.0), g));
	float inside = rim.x * rim.y;
	float depth = mix(14.0, -texture(ground, clamp(g, vec2(0.002), vec2(0.998))).r, inside);
	float t = TIME;
	vec4 a = texture(noise, wpos.xz * 0.021 + vec2(t * 0.008, t * 0.011));
	vec4 b = texture(noise, wpos.xz * 0.067 - vec2(t * 0.019, t * 0.006));
	vec4 c = texture(noise, wpos.xz * 0.0041 + vec2(t * 0.002, 0.0));
	float dist = length(CAMERA_POSITION_WORLD - wpos);
	float calm = exp(-dist * 0.0035);

	vec3 col = mix(shallow_color, mid_color, smoothstep(0.2, 3.5, depth));
	col = mix(col, deep_color, smoothstep(3.0, 13.0, depth) * (0.72 + 0.28 * c.r));
	// foam: lines that roll in, and a soft lace at the water's edge
	float roll = sin(depth * 2.6 + t * 0.9 + a.r * 5.0);
	float lines = smoothstep(0.90, 1.0, roll) * (1.0 - smoothstep(0.6, 3.4, depth)) * smoothstep(0.4, 0.62, b.g);
	float lace = (1.0 - smoothstep(0.05, 0.55 + 0.25 * sin(t * 0.7 + a.r * 6.0), depth)) * smoothstep(0.35, 0.6, b.g + 0.15);
	float caps = smoothstep(0.69, 0.78, a.g * 0.6 + b.g * 0.4) * smoothstep(5.0, 9.0, depth) * calm * 0.7;
	float foam = clamp(lines + lace + caps, 0.0, 1.0);

	ALBEDO = mix(col, vec3(1.0), foam);
	EMISSION = col * 0.07;
	NORMAL_MAP = normalize(vec3((a.g + b.g - 1.0) * 1.2, (a.b + b.b - 1.0) * 0.5 + (b.r - 0.5), 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.55 * calm + 0.12;
	ROUGHNESS = mix(0.08, 0.7, foam) + 0.12 * (1.0 - calm);
	SPECULAR = 0.55;
	ALPHA = mix(0.55, 1.0, max(smoothstep(0.0, 2.2, depth), foam));
}
