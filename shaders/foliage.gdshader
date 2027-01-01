shader_type spatial;
// Every plant: colour from the vertices, light shining through the leaves, and a breeze.
// Vertex colour alpha says how far a point may sway (0 = rooted).
render_mode cull_disabled, diffuse_burley;

uniform float sway = 0.25;
uniform float speed = 1.5;
uniform float through : hint_range(0.0, 1.0) = 0.45;
uniform float gloss : hint_range(0.0, 1.0) = 0.55;

varying vec3 tint;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = dot(origin.xz, vec2(0.13, 0.09));
	float gust = 0.6 + 0.4 * sin(TIME * 0.5 + phase * 0.4);
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wob = sin(TIME * speed + phase * 6.0) + 0.4 * sin(TIME * speed * 2.7 + p.x * 1.3 + p.z * 1.1);
	vec3 push = vec3(wob, 0.15 * sin(TIME * speed * 1.9 + p.x * 2.0), wob * 0.6) * sway * gust * COLOR.a * COLOR.a;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p + push, 1.0)).xyz;
	// small colour differences from plant to plant
	float v = fract(sin(dot(origin.xz, vec2(12.99, 78.23))) * 43758.5);
	tint = mix(vec3(0.82, 0.93, 0.9), vec3(1.16, 1.06, 0.82), v);
}

void fragment() {
	// The colours were picked by eye, so make them linear. At a triangle's edge a blended colour can dip
	// below zero, and pow() of that is not a number, which the glow would spread into a white blot.
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * tint;
	ALBEDO = c;
	// Godot turns the normal round on back faces. Plants keep the one they were built with, so a tuft
	// shades as one soft shape and not as a pile of separate blades.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	BACKLIGHT = c * vec3(1.05, 1.0, 0.4) * through;
	ROUGHNESS = gloss;
	SPECULAR = 0.3;
}
