shader_type sky;
// The last light before dusk. A huge soft sun stands low over the sea. The colours run from gold at the
// horizon through coral and magenta to deep violet-blue overhead, and turn to cool dusk behind you. Clouds
// catch the light from below, and the first stars are out. Nothing moves, so it is only drawn once.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 zenith : source_color = vec3(0.10, 0.08, 0.36);
uniform vec3 middle : source_color = vec3(0.50, 0.17, 0.52);
uniform vec3 horizon : source_color = vec3(1.0, 0.66, 0.26);
uniform vec3 magenta : source_color = vec3(0.88, 0.27, 0.48);
uniform vec3 coral : source_color = vec3(1.0, 0.43, 0.30);
uniform vec3 dusk : source_color = vec3(0.36, 0.28, 0.56);        // the horizon behind you
uniform vec3 dusk_pink : source_color = vec3(0.74, 0.38, 0.58);   // and the rosy belt above it
uniform vec3 below : source_color = vec3(0.24, 0.16, 0.36);
uniform vec3 sun_core : source_color = vec3(1.0, 0.90, 0.62);
uniform vec3 sun_rim : source_color = vec3(1.0, 0.50, 0.18);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.52, 0.28);
uniform vec3 cloud_pink : source_color = vec3(0.96, 0.36, 0.50);
uniform vec3 cloud_dark : source_color = vec3(0.30, 0.17, 0.46);
uniform float sun_size = 4.3;        // degrees from the sun's middle to its rim
uniform float stars = 1.0;

float puff(vec2 uv) {
	float f = texture(noise, uv * 0.9).r * 0.56;
	f += texture(noise, uv * 2.3 + 0.21).r * 0.28;
	f += texture(noise, uv * 6.1 + 0.53).g * 0.16;
	return f;
}

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

// One star in some of the cells of a grid laid over the sky.
float star_field(vec3 d, float cells, float share) {
	vec3 p = d * cells;
	vec3 id = floor(p);
	float pick = hash(id);
	vec3 at = vec3(hash(id + 3.1), hash(id + 7.7), hash(id + 13.3)) * 0.6 + 0.2;
	float r = length(fract(p) - at);
	return step(1.0 - share, pick) * (1.0 - smoothstep(0.03, 0.17, r)) * (0.35 + 0.65 * hash(id + 21.0));
}

void sky() {
	vec3 d = EYEDIR;
	vec3 sun = LIGHT0_DIRECTION;
	float s = clamp(dot(d, sun), -1.0, 1.0);
	float up = max(d.y, 0.0);
	// 1 on the sun's side of the sky, 0 behind you
	float side = dot(normalize(d.xz + vec2(0.0001)), normalize(sun.xz + vec2(0.0001))) * 0.5 + 0.5;
	float near = smoothstep(0.25, 1.0, side);

	// the sun's side, from the horizon up. The warm bands reach higher the nearer they are to the sun
	float h = up / mix(0.72, 1.0, near);
	vec3 warm = mix(horizon, coral, smoothstep(0.02, 0.15, h));
	warm = mix(warm, magenta, smoothstep(0.11, 0.30, h));
	warm = mix(warm, middle, smoothstep(0.24, 0.52, h));
	// behind you: the blue shadow of the earth, with the pink belt on it
	vec3 cool = mix(dusk, dusk_pink, smoothstep(0.03, 0.17, up));
	cool = mix(cool, middle * vec3(0.72, 0.9, 1.12), smoothstep(0.17, 0.48, up));
	vec3 col = mix(cool, warm, near);
	col = mix(col, zenith, smoothstep(0.34, 0.90, up));
	if (d.y < 0.0) {
		col = mix(col, below, smoothstep(0.0, 0.16, -d.y));
	}

	// the glow of the air round the sun, wider than it is high
	vec3 flat_d = normalize(vec3(d.x, d.y * 1.5 - sun.y * 0.5, d.z));
	float w = max(dot(flat_d, sun), 0.0);
	float halo = pow(w, 9.0) * 0.16 + pow(w, 48.0) * 0.26;
	float close = pow(max(s, 0.0), 420.0) * 0.55;
	col += sun_rim * halo + mix(sun_rim, sun_core, 0.5) * close;

	// the first stars, overhead and away from the light
	float night = smoothstep(0.30, 0.72, up) * (1.0 - 0.75 * near * (1.0 - smoothstep(0.5, 0.9, up)));
	if (stars > 0.0 && night > 0.0 && !AT_CUBEMAP_PASS) {
		float st = star_field(d, 58.0, 0.10) + star_field(d.zxy, 31.0, 0.05) * 1.7;
		col += vec3(0.95, 0.92, 1.0) * st * night * stars;
	}

	// the sun itself: big and soft, gold at the top and deeper towards the sea
	float angle = degrees(acos(clamp(s, -1.0, 1.0)));
	float disc = 1.0 - smoothstep(sun_size * 0.90, sun_size * 1.06, angle);
	if (!AT_CUBEMAP_PASS) {
		float high = clamp((d.y - sun.y) / sin(radians(sun_size)) * 0.5 + 0.5, 0.0, 1.0);
		vec3 face = mix(sun_rim * 1.5, sun_core * 2.3, smoothstep(0.0, 0.75, high));
		col = mix(col, face, disc);
	}

	if (d.y > 0.012) {
		// high thin streaks, drawn out along the horizon
		vec2 hv = d.xz / (d.y + 0.16);
		vec2 across = vec2(-sun.z, sun.x);
		vec2 sv = vec2(dot(hv, across) * 0.045, dot(hv, sun.xz) * 0.30);
		float wisp = texture(noise, sv + 0.13).r * 0.55 + texture(noise, sv * 2.7 + 0.4).g * 0.30 + texture(noise, sv * vec2(5.0, 9.0)).b * 0.15;
		float veil = smoothstep(0.50, 0.70, wisp) * smoothstep(0.05, 0.16, d.y) * (1.0 - smoothstep(0.55, 0.9, d.y));
		vec3 silk = mix(cloud_pink, cloud_lit, smoothstep(0.55, 0.98, side) * (1.0 - smoothstep(0.1, 0.5, up)));
		silk = mix(cloud_dark * 1.3, silk, 0.30 + 0.70 * smoothstep(0.1, 0.9, side));
		col = mix(col, silk * 1.05, veil * 0.55);

		// piled-up clouds. The low sun shines under them, so the rim that faces it burns and the heart stays purple
		vec2 uv = d.xz / (d.y + 0.22) * 0.30 + 0.07;
		float c = puff(uv);
		float lit = puff(uv + sun.xz * 0.050);
		float cover = smoothstep(0.545, 0.600, c) * smoothstep(0.012, 0.10, d.y);
		float thick = smoothstep(0.57, 0.72, c);
		float burn = clamp(0.42 + (c - lit) * 8.5 - thick * 0.45, 0.0, 1.0);
		float warmth = smoothstep(0.35, 1.0, side) * (1.0 - smoothstep(0.20, 0.75, up));
		vec3 edge = mix(cloud_pink * mix(0.72, 1.0, side), cloud_lit * 1.25, warmth);
		vec3 heart = mix(cloud_dark, cloud_pink * 0.55, 0.30 * warmth);
		vec3 cloud = mix(heart, edge, burn);
		cloud += sun_rim * pow(max(s, 0.0), 14.0) * 0.45 * (1.0 - thick * 0.6);
		// far clouds melt into the haze
		cloud = mix(col, cloud, smoothstep(0.0, 0.16, d.y) * 0.5 + 0.5);
		col = mix(col, cloud, cover * (1.0 - disc * 0.55) * 0.94);
	}
	COLOR = max(col, vec3(0.0));
}
