shader_type spatial;
// A soft line of light along the edge of a ramp. The mesh is a thin strip: NORMAL holds the way across it,
// UV.x runs from -1 to 1 over it and UV.y is metres along. It grows a little with distance, so the next ramp
// still shows its outline from far away.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float energy = 1.15;
uniform float haze = 0.0025;

void vertex() {
	vec3 to_eye = CAMERA_POSITION_WORLD - VERTEX;
	float dist = length(to_eye);
	VERTEX += NORMAL * UV.x * (0.24 + 0.006 * min(dist, 120.0));
	VERTEX += to_eye / max(dist, 0.01) * (0.02 + dist * 0.0015);
}

void fragment() {
	float x = abs(UV.x);
	float core = 1.0 - smoothstep(0.05, 0.26, x);
	float soft = (1.0 - x) * (1.0 - x);
	// slow beads of light run ahead of the rider
	float bead = 0.5 + 0.5 * sin(UV.y * 0.42 - TIME * 4.0);
	float ends = COLOR.a;
	vec3 tint = COLOR.rgb;
	float dist = length(VERTEX);
	ALBEDO = (tint * soft * 0.42 + mix(tint, vec3(1.0), 0.12) * core * (0.75 + 0.35 * bead * bead)) * energy * ends * exp(-dist * haze);
}
