shader_type spatial;
// Mist between the trees. Each sheet turns to the camera, and melts away where it meets the ground.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

uniform vec3 tint : source_color = vec3(0.80, 0.96, 0.86);
uniform float power = 0.34;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;

varying float seed;
varying float away;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 f = CAMERA_POSITION_WORLD - c;
	vec3 side = normalize(vec3(f.z, 0.0, -f.x) + vec3(1e-4));
	vec3 w = c + side * VERTEX.x * length(MODEL_MATRIX[0].xyz) + vec3(0.0, VERTEX.y * length(MODEL_MATRIX[1].xyz), 0.0);
	seed = fract(c.x * 0.013 + c.z * 0.007);
	vec4 v = VIEW_MATRIX * vec4(w, 1.0);
	away = -v.z;
	VERTEX = v.xyz;
}

void fragment() {
	vec2 c = (UV - 0.5) * 2.0;
	float d = clamp(1.0 - dot(c, c), 0.0, 1.0);
	float n = texture(noise, UV * vec2(0.5, 0.25) + vec2(seed + TIME * 0.006, seed * 3.0)).r;
	float z = texture(depth_tex, SCREEN_UV).r;
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float soft = clamp((-p.z / p.w - away) / 7.0, 0.0, 1.0);
	ALBEDO = tint;
	ALPHA = clamp(d * d * power * (0.35 + 1.3 * n) * soft * smoothstep(5.0, 26.0, away), 0.0, 1.0);
}
