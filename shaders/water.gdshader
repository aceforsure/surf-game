shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, shadows_disabled;

// Stylised translucent sea for a large subdivided PlaneMesh.
// Waves are sums of three directional sines in world XZ, so the pattern
// does not change when the mesh moves. Displacement goes into local
// VERTEX.y, so the mesh should not be rotated or scaled on Y.
// No screen or depth textures are read.

uniform vec3 deep_color : source_color = vec3(0.05, 0.42, 0.62);
uniform vec3 shallow_color : source_color = vec3(0.25, 0.85, 0.85);
uniform vec3 foam_color : source_color = vec3(0.98, 0.99, 1.0);
uniform vec3 sky_reflect : source_color = vec3(0.7, 0.85, 1.0);
uniform float wave_height : hint_range(0.0, 2.0) = 0.1;
uniform float wave_speed : hint_range(0.0, 5.0) = 0.6;
uniform float wave_scale : hint_range(0.001, 0.5) = 0.05;
uniform float foam_amount : hint_range(0.0, 1.0) = 0.22;

const float TAU_F = 6.28318530718;

varying float v_height;
varying vec3 v_world;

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

void fragment() {
	vec2 p = v_world.xz;

	// Patchy deep/shallow colour from drifting noise, biased towards crests.
	float patch = value_noise(p * 0.35 + vec2(TIME * 0.05, TIME * 0.03));
	float crest = smoothstep(-wave_height, wave_height, v_height);
	float shade = clamp(patch * 0.6 + crest * 0.4, 0.0, 1.0);
	vec3 base = mix(deep_color, shallow_color, smoothstep(0.4, 0.9, shade));

	// Fresnel: more sky colour at grazing angles. Clamp so pow() never gets a negative base.
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.0);
	vec3 col = mix(base, sky_reflect, fresnel);

	// Foam on wave tops: height above a threshold, with a little noise on the edge.
	float foam_noise = value_noise(p * 1.2 + vec2(-TIME * 0.4, TIME * 0.3));
	float edge = wave_height * (1.0 - foam_amount);
	float foam_signal = v_height + (foam_noise - 0.5) * wave_height * 0.5;
	float foam = smoothstep(edge, edge + wave_height * 0.2 + 0.001, foam_signal);

	ALBEDO = mix(col, foam_color, foam * 0.85);
	ROUGHNESS = 0.15;
	SPECULAR = 0.6;
	METALLIC = 0.0;
	ALPHA = 0.92;
}
