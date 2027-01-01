shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, shadows_disabled;

// Stylised sea for a large subdivided PlaneMesh, lit by the scene's sun.
//  - shape: three directional sine waves in world XZ (vertex displacement, as before);
//  - detail: two scrolling noise octaves tilt the normal, so the sun glitters across the surface;
//  - depth: the sea has no floor to read, so the distance from the sand slab's edge stands in for depth:
//    turquoise by the shore, deepening to blue further out;
//  - Fresnel: more sky colour at grazing angles, taken from a sky gradient along the reflection direction;
//  - sun glints: a reflection lobe towards sun_dir;
//  - foam: on wave crests, and as a lapping band where the sea meets the sand edge.
// No screen or depth textures are read. Displacement goes into local VERTEX.y, so the mesh should not be
// rotated or scaled on Y.

uniform vec3 deep_color : source_color = vec3(0.05, 0.42, 0.62);
uniform vec3 shallow_color : source_color = vec3(0.25, 0.85, 0.85);
uniform vec3 foam_color : source_color = vec3(0.98, 0.99, 1.0);
uniform vec3 sky_reflect : source_color = vec3(0.3, 0.6, 1.0);     // sky reflected overhead
uniform vec3 sky_horizon : source_color = vec3(0.75, 0.95, 1.0);   // sky reflected near the horizon
uniform float wave_height : hint_range(0.0, 2.0) = 0.1;
uniform float wave_speed : hint_range(0.0, 5.0) = 0.6;
uniform float wave_scale : hint_range(0.001, 0.5) = 0.05;
uniform float foam_amount : hint_range(0.0, 1.0) = 0.22;
uniform vec3 sun_dir = vec3(0.506, 0.470, 0.723);                   // towards the sun (from main.gd's sun_rot)
uniform float glint_strength : hint_range(0.0, 4.0) = 1.2;
uniform float detail_strength : hint_range(0.0, 2.0) = 0.8;
uniform vec2 shore_center = vec2(0.0, -150.0);                      // sand slab centre in XZ
uniform vec2 shore_half = vec2(450.0, 450.0);                       // sand slab half size in XZ
uniform float depth_fade : hint_range(1.0, 400.0) = 90.0;           // metres from the shore to full deep colour
uniform float shore_foam_width : hint_range(0.0, 8.0) = 4.0;        // metres of lapping foam by the sand

const float TAU_F = 6.28318530718;

varying float v_height;
varying vec3 v_world;
varying vec3 v_normal;

// One directional sine wave. Adds its slope to grad and returns its height.
// phase = k * (dot(dir, p) - speed * t), so the crest speed is speed.
float sine_wave(vec2 p, vec2 dir, float k, float speed, float amp, float t, inout vec2 grad) {
	float phase = k * (dot(dir, p) - speed * t);
	grad += dir * (amp * k * cos(phase));
	return amp * sin(phase);
}

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = world_pos.xz;
	float k0 = TAU_F * wave_scale;

	vec2 grad = vec2(0.0);
	float h = 0.0;
	// Amplitude weights sum to 1.0, so the height stays within +/- wave_height.
	h += sine_wave(p, normalize(vec2(1.0, 0.25)), k0 * 1.0, wave_speed * 1.0, wave_height * 0.6, TIME, grad);
	h += sine_wave(p, normalize(vec2(-0.5, 0.85)), k0 * 1.7, wave_speed * 1.3, wave_height * 0.27, TIME, grad);
	h += sine_wave(p, normalize(vec2(0.35, -0.94)), k0 * 2.9, wave_speed * 0.8, wave_height * 0.13, TIME, grad);

	VERTEX.y += h;
	// Normal of the height field y = h(x, z) is (-dh/dx, 1, -dh/dz).
	NORMAL = normalize(vec3(-grad.x, 1.0, -grad.y));
	v_normal = NORMAL;
	v_height = h;
	v_world = world_pos;
}

// Hash-based 2D value noise (no textures).
float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.x, p.y, p.x) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Two drifting noise octaves, used for the detail normal.
float detail_height(vec2 q, float t) {
	return 0.65 * value_noise(q * 0.9 + vec2(t * 0.25, t * 0.18))
		+ 0.35 * value_noise(q * 2.4 + vec2(-t * 0.45, t * 0.31));
}

void fragment() {
	vec2 p = v_world.xz;
	float t = TIME;

	// Distance from the sand slab's edge: 0 on the shore, growing out to sea.
	vec2 qb = abs(p - shore_center) - shore_half;
	float from_shore = length(max(qb, vec2(0.0)));

	// Detail normal: finite differences of the drifting noise, tilting the wave normal.
	float e = 0.35;
	float dx = detail_height(p + vec2(e, 0.0), t) - detail_height(p - vec2(e, 0.0), t);
	float dz = detail_height(p + vec2(0.0, e), t) - detail_height(p - vec2(0.0, e), t);
	vec2 slope = vec2(dx, dz) / (2.0 * e) * detail_strength * 0.3;
	vec3 wn = normalize(v_normal + vec3(-slope.x, 0.0, -slope.y));

	// Colour: turquoise by the shore, deep blue further out, with a slow patchy variation.
	float patch = value_noise(p * 0.35 + vec2(t * 0.05, t * 0.03));
	float crest = smoothstep(-wave_height, wave_height, v_height);
	vec3 base = mix(shallow_color, deep_color, smoothstep(0.0, depth_fade, from_shore));
	base *= 0.92 + 0.16 * patch;
	base = mix(base, base * 1.12 + vec3(0.02), crest * 0.35);

	// Fresnel: the reflected sky takes over at grazing angles. Its colour comes from the reflection
	// direction, so the sea picks up the horizon near the far edge and the blue overhead.
	vec3 view_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);   // surface to camera
	float ndv = clamp(dot(wn, view_w), 0.0, 1.0);
	float fres = clamp((0.02 + 0.98 * pow(1.0 - ndv, 5.0)) * 1.2, 0.0, 0.9);
	vec3 refl = reflect(-view_w, wn);
	vec3 sky = mix(sky_horizon, sky_reflect, smoothstep(0.0, 0.45, refl.y));
	vec3 col = mix(base, sky, fres);

	// Sun glints: a tight lobe around the reflection of the sun, plus a broad sheen.
	vec3 sun = normalize(sun_dir);
	float sd = max(dot(refl, sun), 0.0);
	col += vec3(1.0, 0.97, 0.88) * (pow(sd, 220.0) * glint_strength + pow(sd, 18.0) * 0.08);

	// Crest foam, as before, and a lapping band of foam where the sea meets the sand.
	float foam_noise = value_noise(p * 1.2 + vec2(-t * 0.4, t * 0.3));
	float edge = wave_height * (1.0 - foam_amount);
	float foam_signal = v_height + (foam_noise - 0.5) * wave_height * 0.5;
	float crest_foam = smoothstep(edge, edge + wave_height * 0.2 + 0.001, foam_signal);
	float lap = max(shore_foam_width, 0.001) * (0.7 + 0.3 * sin(t * 1.3 + from_shore * 0.9)) * (0.75 + 0.5 * foam_noise);
	float shore_foam = 1.0 - smoothstep(lap * 0.35, lap, from_shore);
	float foam = clamp(max(crest_foam * 0.85, shore_foam * 0.92), 0.0, 1.0);
	col = mix(col, foam_color, foam);

	ALBEDO = col;
	ROUGHNESS = mix(0.18, 0.75, foam);
	SPECULAR = 0.5;
	METALLIC = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
