shader_type spatial;
// A surf ramp, painted like a longboard: planks, a glossy coat, a light racing stripe where you want to
// ride, arrows that point the way, and a white wave along the bottom edge as a warning that it ends there.
// UV.x is 0 at the bottom edge and 1 at the ridge. UV.y is metres along the ramp.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 paint : source_color = vec3(1.0, 0.36, 0.10);
uniform vec3 paint_low : source_color = vec3(0.95, 0.12, 0.22);
uniform vec3 stripe : source_color = vec3(1.0, 0.80, 0.30);
uniform float face_m = 8.0;
uniform float marks = 1.0;      // 1 on the surf face, 0 on the back

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float px_u = fwidth(u) + 0.0005;
	float px_v = fwidth(v) + 0.001;
	vec4 n = texture(noise, vec2(u * face_m * 0.05, v * 0.05));
	vec4 grain = texture(noise, vec2(u * face_m * 1.1, v * 0.045));

	vec3 col = mix(paint_low, paint, smoothstep(0.0, 0.75, u));

	// stripe and arrows
	float d = abs(u - 0.60);
	float band = (1.0 - smoothstep(0.17, 0.17 + px_u * 1.5, d)) * marks;
	col = mix(col, stripe, band * 0.75);
	float pins = (1.0 - smoothstep(0.006, 0.006 + px_u * 1.5, abs(d - 0.20))) * marks;
	col = mix(col, vec3(1.0, 0.97, 0.9), pins);
	float ch = fract((v + d * face_m * 0.95) / 5.0);
	float soft = px_v / 5.0 * 1.5;
	float arrow = smoothstep(0.0, soft, ch) * (1.0 - smoothstep(0.17, 0.17 + soft, ch)) * (1.0 - smoothstep(0.125, 0.125 + px_u * 1.5, d)) * marks;
	col = mix(col, vec3(1.0, 0.99, 0.95), arrow);

	// the wave along the bottom edge
	float crest = 0.085 + 0.030 * sin(v * 1.9) + 0.014 * sin(v * 4.3 + 1.0);
	float wave = (1.0 - smoothstep(crest, crest + px_u * 1.5, u)) * marks;
	float crest2 = crest + 0.045;
	float wave2 = (1.0 - smoothstep(crest2, crest2 + px_u * 1.5, u)) * marks;
	col = mix(col, mix(col, vec3(1.0), 0.45), wave2);
	col = mix(col, vec3(1.0, 0.98, 0.94), wave);

	// planks
	float pl = u * face_m / 0.72;
	float seam = smoothstep(0.0, 0.035 + px_u * face_m, abs(fract(pl) - 0.5) * 2.0 - 0.0);
	float gap = 1.0 - smoothstep(0.93, 0.985, abs(fract(pl) * 2.0 - 1.0));
	float butt = 1.0 - smoothstep(0.0, 0.03 + px_v, abs(fract(v / 3.6 + floor(pl) * 0.37) - 0.5) * 3.6 - 1.77);
	float tone = 0.93 + 0.12 * fract(sin(floor(pl) * 12.9 + floor(v / 3.6 + floor(pl) * 0.37) * 7.7) * 437.5);
	col *= tone * mix(0.90, 1.06, grain.g);
	col *= mix(0.55, 1.0, gap);

	ALBEDO = col;
	EMISSION = col * (0.03 + 0.06 * arrow);
	ROUGHNESS = mix(0.26, 0.5, n.g) + (1.0 - gap) * 0.3;
	SPECULAR = 0.5;
	CLEARCOAT = 0.7;
	CLEARCOAT_ROUGHNESS = 0.12;
	NORMAL_MAP = normalize(vec3((1.0 - gap) * (fract(pl) > 0.5 ? 0.5 : -0.5), (grain.b - 0.5) * 0.18, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.8;
}
