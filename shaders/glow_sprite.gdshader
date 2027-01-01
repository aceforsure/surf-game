shader_type spatial;
// The halo round a lamp: a small square that always faces you. One MultiMesh draws every halo on the map.
// Instance colour: the light. Custom data: x = phase, y = how much it flickers.
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float haze = 0.0022;

varying float beat;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 centre = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float dist = length(centre);
	// pulled towards you, so a halo is not cut off by the lamp it belongs to
	centre *= 1.0 - min(size * 0.5, dist * 0.5) / max(dist, 0.01);
	float phase = INSTANCE_CUSTOM.x * 6.283;
	beat = 1.0 - INSTANCE_CUSTOM.y * (0.5 + 0.3 * sin(TIME * 11.0 + phase) + 0.2 * sin(TIME * 23.0 + phase * 3.0));
	beat *= exp(-dist * haze) * smoothstep(0.6, 3.0, dist);
	MODELVIEW_MATRIX = mat4(1.0);
	VERTEX = centre + vec3(VERTEX.xy * size * (1.0 + dist * 0.006), 0.0);
}

void fragment() {
	float r = clamp(length(UV - 0.5) * 2.0, 0.0, 1.0);
	float fall = 1.0 - r;
	float glow = fall * fall * fall;
	ALBEDO = COLOR.rgb * (glow * 0.85 + (1.0 - smoothstep(0.0, 0.22, r)) * 0.5) * beat;
	// dims what is behind it a little, so the halo keeps its colour against a bright sky
	ALPHA = glow * 0.55 * clamp(beat, 0.0, 1.0);
}
