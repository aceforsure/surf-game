shader_type sky;
// A tropical sky: deep blue overhead, pale at the horizon, with soft piled-up clouds and a sun.
// Nothing here moves, so the sky only has to be lit once and costs almost nothing per frame.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 zenith : source_color = vec3(0.04, 0.30, 0.86);
uniform vec3 middle : source_color = vec3(0.16, 0.60, 1.0);
uniform vec3 horizon : source_color = vec3(0.74, 0.93, 1.0);
uniform vec3 below : source_color = vec3(0.30, 0.66, 0.82);

float puff(vec2 uv) {
	float f = texture(noise, uv * 0.9).r * 0.56;
	f += texture(noise, uv * 2.3 + 0.21).r * 0.28;
	f += texture(noise, uv * 6.1 + 0.53).g * 0.16;
	return f;
}

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	vec3 col = mix(horizon, middle, smoothstep(0.0, 0.28, up));
	col = mix(col, zenith, smoothstep(0.2, 0.95, up));
	if (d.y < 0.0) {
		col = mix(horizon, below, smoothstep(0.0, 0.12, -d.y));
	}
	vec3 sun = LIGHT0_DIRECTION;
	float s = max(dot(d, sun), 0.0);
	col += LIGHT0_COLOR * (pow(s, 12.0) * 0.10 + pow(s, 180.0) * 0.30);

	if (d.y > 0.015) {
		vec2 uv = d.xz / (d.y + 0.22) * 0.30;
		float c = puff(uv);
		float lit = puff(uv + sun.xz * 0.045);
		float cover = smoothstep(0.545, 0.60, c) * smoothstep(0.015, 0.14, d.y);
		float shade = clamp(0.66 + (c - lit) * 7.0 - (c - 0.6) * 2.2, 0.0, 1.0);
		vec3 cloud = mix(vec3(0.62, 0.74, 0.92), vec3(1.12, 1.08, 1.02), shade);
		cloud += LIGHT0_COLOR * pow(s, 10.0) * 0.2;
		col = mix(col, cloud, cover * 0.96);
	}
	if (!AT_CUBEMAP_PASS) {
		col += LIGHT0_COLOR * smoothstep(0.9994, 0.9997, s) * 12.0;
	}
	COLOR = col;
}
