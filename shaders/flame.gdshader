shader_type spatial;
// A flame, for torches and the bonfire: an upright square that turns to face you, cut into licking tongues
// by noise. Instance custom data: x = phase, so no two burn alike.
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

varying float phase;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.0);
	vec3 away = CAMERA_POSITION_WORLD - foot;
	vec3 x = normalize(vec3(away.z, 0.0, -away.x) + vec3(0.0001, 0.0, 0.0));
	vec3 p = foot + x * VERTEX.x * size.x + vec3(0.0, VERTEX.y * size.y, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	MODELVIEW_MATRIX = mat4(1.0);
	phase = INSTANCE_CUSTOM.x;
}

void fragment() {
	float y = 1.0 - UV.y;
	float x = UV.x * 2.0 - 1.0;
	float t = TIME + phase * 37.0;
	float n = texture(noise, vec2(UV.x * 0.35 + phase, UV.y * 0.30 + t * 0.55)).g;
	float n2 = texture(noise, vec2(UV.x * 0.9 + phase * 3.0, UV.y * 0.6 + t * 1.1)).r;
	x += (n - 0.5) * 1.5 * y + 0.12 * sin(t * 5.0 + y * 4.0) * y;
	float body = (1.0 - y) * sqrt(max(y, 0.0) * 1.1 + 0.05) * 1.45;      // round at the foot, a point at the top
	float d = body - abs(x) - (n2 - 0.42) * (0.25 + 0.75 * y);
	float mask = smoothstep(0.0, 0.16, d) * smoothstep(0.0, 0.05, y);
	float heat = clamp(d * 1.35 + 0.05 - y * 0.35, 0.0, 1.0);
	vec3 col = mix(vec3(0.95, 0.10, 0.02), vec3(1.0, 0.42, 0.05), smoothstep(0.0, 0.35, heat));
	col = mix(col, vec3(1.0, 0.80, 0.36), smoothstep(0.35, 0.9, heat));
	// covers what is behind it, so a flame stays orange against a bright sky
	ALBEDO = col * mask * (0.95 + 0.65 * heat);
	ALPHA = mask * 0.88;
}
