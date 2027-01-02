shader_type spatial;
// The faces you surf in Lost Canopy: leaf, snake scales, temple stone and wood, all with the same painted line.
render_mode cull_disabled;
// kind 0 leaf, 1 snake, 2 temple stone, 3 wood. UV.x 0 bottom to 1 ridge, UV.y metres along.
uniform int kind = 0;
uniform float face = 9.0;
uniform float len = 30.0;
uniform vec3 a : source_color = vec3(0.16, 0.52, 0.14);
uniform vec3 b : source_color = vec3(0.44, 0.74, 0.18);
uniform vec3 mark : source_color = vec3(1.0, 0.55, 0.1);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
void fragment() {
	float u = UV.x; float v = UV.y; float x = (u - 0.58) * face;
	vec4 n = texture(noise, vec2(v, x) * 0.07); vec4 n2 = texture(noise, vec2(v, x) * 0.31);
	vec3 col; float rough = 0.55; vec3 glow = vec3(0.0);
	if (kind == 0) {
		float vein = abs(fract((v - abs(x) * 0.75) / 1.7) - 0.5); float rib = smoothstep(0.03, 0.0, abs(vein - 0.5) * 1.0);
		col = mix(a, b, clamp(0.35 + n.r * 0.6 + smoothstep(0.0, 0.5, vein) * 0.25, 0.0, 1.0)); col = mix(col, b * 1.25, max(rib, smoothstep(0.16, 0.08, abs(x))));
		rough = 0.55;
	} else if (kind == 1) {
		vec2 g = vec2(v * 1.25, x * 1.25); g.x += 0.5 * mod(floor(g.y * 2.0), 2.0); vec2 f = vec2(fract(g.x) - 0.5, fract(g.y * 2.0) * 0.5 - 0.1);
		float s = smoothstep(0.50, 0.40, length(f * vec2(1.0, 1.15))); 
		float dia = abs(fract(v / 9.0) - 0.5) * 2.0 * 2.2 + abs(x) * 0.42; float d = smoothstep(1.25, 1.1, dia); float ring = smoothstep(0.16, 0.08, abs(dia - 1.3));
		col = mix(a, b, n.r); col = mix(col, mark, d * 0.95); col = mix(col, vec3(0.05, 0.10, 0.06), ring); col *= mix(0.45, 1.1, s); rough = 0.6;
	} else if (kind == 2) {
		float row = floor(x / 1.3); vec2 f = vec2(fract(v / 2.4 + 0.5 * mod(row, 2.0)), fract(x / 1.3)); vec2 e = min(f, 1.0 - f) * vec2(2.4, 1.3); float gap = smoothstep(0.02, 0.09, min(e.x, e.y));
		col = mix(a, b, clamp(texture(tex, vec2(v, x) * 0.12).r * 1.5 + (n.r - 0.5) * 0.5, 0.0, 1.0)) * mix(0.35, 1.0, gap);
		vec2 q = vec2(fract(v / 4.8) * 4.8 - 2.4, x - 3.0 + 0.55); float r = max(abs(q.x), abs(q.y)); float gl = smoothstep(0.1, 0.03, abs(r - 1.0)) + smoothstep(0.1, 0.03, abs(r - 0.55)) * step(q.x, 0.3);
		col = mix(col, mark, clamp(gl, 0.0, 1.0) * 0.85); glow = mark * clamp(gl, 0.0, 1.0) * 0.5;
		col = mix(col, vec3(0.20, 0.38, 0.07), smoothstep(0.60, 0.72, n2.g * 0.5 + n.b * 0.6)); rough = 0.85;
	} else {
		col = mix(a, b, clamp(texture(tex, vec2(v * 0.10, x * 0.35)).r * 1.3, 0.0, 1.0)); col *= 0.75 + 0.35 * smoothstep(0.02, 0.10, abs(fract(x / 1.1) - 0.5)); col = mix(col, vec3(0.20, 0.40, 0.08), smoothstep(0.55, 0.68, n2.g * 0.45 + n.b * 0.6)); rough = 0.8;
	}
	// the line to ride, the same on every kind: a pale band, arrows, and coloured edges
	float mid = (u - 0.60) * face; float band = smoothstep(1.02, 0.94, abs(mid));
	col = mix(col, mark * 0.9, band * (kind == 1 ? 0.0 : 0.5));
	float ch = fract((v + abs(mid) * 0.8) / 4.5); float arrow = band * step(abs(mid), 0.85) * smoothstep(0.0, 0.02, ch) * smoothstep(0.17, 0.15, ch);
	col = mix(col, vec3(0.86, 0.84, 0.76), arrow); glow += vec3(1.0, 0.95, 0.8) * arrow * 0.06;
	float low = smoothstep(0.26, 0.20, u * face); col = mix(col, vec3(1.0), low); float hi = smoothstep(0.34, 0.28, (1.0 - u) * face); col = mix(col, mark, hi); glow += mark * hi * 0.35;
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0)); EMISSION = glow; ROUGHNESS = rough; SPECULAR = 0.25;
	if (kind == 0) { BACKLIGHT = col * 0.6; }
}
