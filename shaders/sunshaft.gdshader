shader_type spatial;
// A beam of sun through a gap in the leaves: a sheet along the light that turns round its own length.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec3 tint : source_color = vec3(1.0, 0.92, 0.60);
uniform float power = 0.20;

varying float away;
varying float beat;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 along = MODEL_MATRIX[1].xyz;
	vec3 side = normalize(cross(normalize(along), CAMERA_POSITION_WORLD - c));
	vec3 w = c + along * VERTEX.y + side * VERTEX.x * length(MODEL_MATRIX[0].xyz) * (1.15 - VERTEX.y * 0.6);
	beat = 0.75 + 0.25 * sin(TIME * 0.35 + c.x * 0.3 + c.z * 0.2);
	vec4 v = VIEW_MATRIX * vec4(w, 1.0);
	away = -v.z;
	VERTEX = v.xyz;
}

void fragment() {
	float e = smoothstep(0.0, 0.5, UV.x) * smoothstep(1.0, 0.5, UV.x);
	float y = smoothstep(0.0, 0.15, UV.y) * (1.0 - smoothstep(0.35, 1.0, UV.y));
	ALBEDO = tint * e * e * y * power * beat * smoothstep(4.0, 22.0, away) * (1.0 - smoothstep(130.0, 230.0, away));
}
