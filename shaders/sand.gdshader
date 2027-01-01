shader_type spatial;

// Stylised sand for flat ground. The grain is hash-based value noise sampled
// in world XZ (not UVs), two octaves, plus a slow large-scale tint so the
// ground is not one flat colour. The fine octave fades with distance to
// avoid shimmer. No wet band yet.

uniform vec3 base_color : source_color = vec3(0.93, 0.85, 0.66);
uniform vec3 dark_grain : source_color = vec3(0.78, 0.68, 0.5);
uniform float grain_scale : hint_range(1.0, 200.0) = 40.0;
uniform float variation : hint_range(0.0, 1.0) = 0.15;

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
	// World-space XZ position of this fragment (VERTEX is in view space here).
	vec2 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz;

	// Two octaves of grain.
	float fine = value_noise(p * grain_scale);
	float coarse = value_noise(p * grain_scale * 0.31 + vec2(17.3, 4.1));
	float grain = fine * 0.65 + coarse * 0.35;
	float speck = smoothstep(0.5, 0.85, grain);

	// Fade the fine grain out with distance so it does not shimmer.
	float near_fade = 1.0 - smoothstep(20.0, 80.0, length(VERTEX));
	vec3 col = mix(base_color, dark_grain, speck * 0.6 * near_fade);

	// Faint large-scale variation (about +/- variation).
	float large = value_noise(p * 0.06 + vec2(3.1, 7.7));
	col *= 1.0 + (large - 0.5) * 2.0 * variation;

	ALBEDO = col;
	ROUGHNESS = 0.95;
}
