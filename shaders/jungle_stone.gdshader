shader_type spatial;
// Mossy stone and bark for Lost Canopy, laid on from three sides. Moss gathers on whatever faces up.
render_mode cull_back;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 dark : source_color = vec3(0.30, 0.31, 0.27);
uniform vec3 light : source_color = vec3(0.68, 0.66, 0.55);
uniform vec3 moss : source_color = vec3(0.26, 0.42, 0.08);
uniform float moss_amount = 0.5;
uniform float scale = 0.12;
uniform vec3 stretch = vec3(1.0);
uniform vec2 blocks = vec2(0.0);      // stone blocks: width and height in m, 0 = none
varying vec3 wp; varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
void fragment() {
	vec3 n = normalize(wn); vec3 w = pow(abs(n), vec3(4.0)); w /= w.x + w.y + w.z;
	vec3 p = wp * stretch * scale;
	vec3 a = texture(tex, vec2(p.z, -p.y)).rgb * w.x + texture(tex, vec2(p.x, -p.y)).rgb * w.z + texture(tex, p.xz).rgb * w.y;
	vec3 nx = texture(nrm, vec2(p.z, -p.y)).rgb * 2.0 - 1.0; vec3 nz = texture(nrm, vec2(p.x, -p.y)).rgb * 2.0 - 1.0;
	vec3 bn = normalize(n * 1.1 + vec3(0.0, -nx.y, nx.x) * w.x + vec3(nz.x, -nz.y, 0.0) * w.z);
	float l = clamp(dot(a, vec3(0.333)) * 1.9, 0.0, 1.3);
	vec4 big = texture(noise, wp.xz * 0.021 + wp.y * 0.013); vec4 mid = texture(noise, vec2(wp.x + wp.z, wp.y) * 0.09);
	vec3 col = mix(dark, light, clamp(l * 0.8 + (big.r - 0.5) * 0.6, 0.0, 1.0));
	float ao = 1.0;
	if (blocks.x > 0.0) {
		float h = (abs(n.x) > abs(n.z)) ? wp.z : wp.x;
		float row = floor(wp.y / blocks.y); vec2 f = vec2(fract(h / blocks.x + 0.5 * mod(row, 2.0)), fract(wp.y / blocks.y));
		vec2 e = min(f, 1.0 - f) * blocks; float gap = smoothstep(0.03, 0.10, min(e.x, e.y) + (mid.g - 0.5) * 0.05);
		float k = mix(1.0, gap, 1.0 - w.y); ao = mix(0.35, 1.0, k); col *= ao;
		col *= 0.85 + 0.3 * fract(sin(dot(vec2(floor(h / blocks.x + 0.5 * mod(row, 2.0)), row), vec2(12.9, 78.2))) * 437.5);
	}
	float m = smoothstep(0.62 - moss_amount * 0.55, 0.85 - moss_amount * 0.35, max(n.y, 0.0) * 0.75 + mid.r * 0.45 + big.g * 0.25);
	col = mix(col, moss * (0.65 + 0.9 * mid.g), m);
	ALBEDO = col; NORMAL = normalize((VIEW_MATRIX * vec4(mix(bn, n, m * 0.5), 0.0)).xyz); ROUGHNESS = 0.9; AO = ao;
}
