shader_type spatial;

// Sandy ground for the big sand slab. All detail is procedural and sampled in world XZ (not UVs):
//  - grain: two octaves of hash value noise with dark speckle, faded with distance to avoid shimmer;
//  - ripples: wind ripples in patches, crests running across the wind, with a normal so the sun rakes them;
//  - sparkle: sparse mica glints near the camera, each twinkling on its own phase;
//  - wet band: a darker, glossier strip just inside the slab's edge, where the sea laps the sand.
// The normal is changed only on upward faces, so the slab's sides keep their own normals.

uniform vec3 base_color : source_color = vec3(0.93, 0.85, 0.66);
uniform vec3 dark_grain : source_color = vec3(0.78, 0.68, 0.5);
uniform float grain_scale : hint_range(1.0, 200.0) = 40.0;
uniform float variation : hint_range(0.0, 1.0) = 0.15;
uniform float bump_strength : hint_range(0.0, 2.0) = 0.6;
uniform float ripple_spacing : hint_range(0.05, 3.0) = 0.45;   // metres between ripple crests
uniform float ripple_amount : hint_range(0.0, 1.0) = 0.35;
uniform float sparkle_amount : hint_range(0.0, 1.0) = 0.5;
uniform vec2 shore_center = vec2(0.0, -150.0);   // slab centre in XZ (MapSunnyShore.SAND_CENTER)
uniform vec2 shore_half = vec2(450.0, 450.0);    // slab half size in XZ (MapSunnyShore.SAND_SIZE / 2)
uniform float wet_width : hint_range(0.0, 10.0) = 3.0;
uniform vec3 wet_color : source_color = vec3(0.74, 0.58, 0.38);

const float TAU_S = 6.28318530718;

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
	float dist = length(VERTEX);
	float near_fade = 1.0 - smoothstep(20.0, 80.0, dist);
	float far_fade = 1.0 - smoothstep(60.0, 220.0, dist);

	// Grain: two octaves, speckled dark where the noise is high.
	float fine = value_noise(p * grain_scale);
	float coarse = value_noise(p * grain_scale * 0.31 + vec2(17.3, 4.1));
	float grain = fine * 0.65 + coarse * 0.35;
	float speck = smoothstep(0.5, 0.85, grain);
	vec3 col = mix(base_color, dark_grain, speck * 0.6 * near_fade);

	// Faint large-scale variation (about +/- variation).
	float large = value_noise(p * 0.06 + vec2(3.1, 7.7));
	col *= 1.0 + (large - 0.5) * 2.0 * variation;

	// Wind ripples: patchy, with a gentle warp so the crests are not ruled lines.
	vec2 rdir = normalize(vec2(0.86, 0.5));
	float patch = smoothstep(0.35, 0.7, value_noise(p * 0.15 + vec2(9.0, 2.0)));
	float warp = 1.2 * value_noise(p * 0.45 + vec2(5.0, 1.0));
	float k = TAU_S / ripple_spacing;
	float phase = k * dot(p, rdir) + warp * 2.0;
	float rip = 0.5 + 0.5 * sin(phase);
	float rmask = patch * ripple_amount * far_fade;
	col *= 1.0 + (rip - 0.5) * 0.18 * rmask;

	// Sparkle: sparse glints of mica, close to the camera only.
	vec2 cell = floor(p * grain_scale * 0.5);
	float h = hash21(cell + vec2(0.5));
	float glint = step(1.0 - 0.035 * sparkle_amount, h) * near_fade;
	float twinkle = 0.5 + 0.5 * sin(TIME * 2.5 + h * 60.0);
	col += vec3(0.28, 0.26, 0.2) * glint * twinkle;

	// Wet band just inside the slab's edge, where the sea meets it.
	float dist_in = min(shore_half.x - abs(p.x - shore_center.x), shore_half.y - abs(p.y - shore_center.y));
	float wet = (1.0 - smoothstep(0.0, wet_width, dist_in)) * (0.8 + 0.2 * fine);
	col = mix(col, wet_color, wet * 0.7);

	// Normal: grain slope from the fine octave (finite differences), plus the ripple slope.
	// Height amplitudes are set so that bump_strength = 1 gives gentle, readable relief.
	vec2 q = p * grain_scale;
	float d = 0.2;
	float gx = value_noise(q + vec2(d, 0.0)) - value_noise(q - vec2(d, 0.0));
	float gz = value_noise(q + vec2(0.0, d)) - value_noise(q - vec2(0.0, d));
	vec2 slope = vec2(gx, gz) / (2.0 * d) * 0.3 * bump_strength * near_fade;
	slope += rdir * cos(phase) * 0.02 * k * rmask * bump_strength;

	vec3 n_w = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float up = smoothstep(0.6, 0.95, n_w.y);
	n_w = normalize(n_w + up * vec3(-slope.x, 0.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_w, 0.0)).xyz);

	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.45, wet * 0.7);
	ROUGHNESS = mix(ROUGHNESS, 0.3, glint * twinkle * 0.6);
}
