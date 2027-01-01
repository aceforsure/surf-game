shader_type spatial;
// The worn face of a sandstone slab: layers of sediment polished smooth, with faded painted patterns,
// arrows along the line to ride, white teeth at the bottom edge, and moss creeping in from the ridge.
// UV.x is the share of the face (0 bottom edge, 1 ridge), UV.y metres along.

uniform sampler2D cliff_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 paint : source_color = vec3(1.0, 0.36, 0.05);
uniform vec3 deep : source_color = vec3(0.90, 0.06, 0.20);
uniform vec3 light : source_color = vec3(1.0, 0.72, 0.16);
uniform vec3 pale : source_color = vec3(1.0, 0.92, 0.70);
uniform vec3 pop : source_color = vec3(1.0, 0.98, 0.94);
uniform vec3 heart : source_color = vec3(0.86, 0.04, 0.30);
uniform vec3 rock_a : source_color = vec3(0.93, 0.62, 0.40);
uniform vec3 rock_b : source_color = vec3(1.0, 0.84, 0.62);
uniform vec3 rock_c : source_color = vec3(0.76, 0.42, 0.29);
uniform float face_m = 8.0;
uniform float length_m = 36.0;

const vec3 WHITE = vec3(1.0, 0.95, 0.88);
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float ink(float d, float px) {
	return 1.0 - smoothstep(-px, px, d);
}

// A row of triangles standing on x = 0, `tall` high and `wide` apart.
float teeth(float x, float v, float tall, float wide, float px) {
	float t = abs(fract(v / wide) * 2.0 - 1.0);
	return ink(max(-x, x - tall * t), px);
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	vec2 p = vec2(u * face_m, v);
	float px = max(fwidth(p.x), fwidth(p.y)) * 0.75 + 0.003;
	vec4 big = texture(noise, p * 0.021);
	vec4 mid = texture(noise, p * 0.095);
	vec4 fine = texture(noise, p * 0.55);

	// layers of sediment: level in the world, so they slant across the face as the canyon's do
	float h = wpos.y + (big.r - 0.5) * 2.4 + (mid.g - 0.5) * 0.5;
	float b1 = smoothstep(0.3, 0.7, texture(noise, vec2(h * 0.045, 0.31)).r * 1.9 - 0.45);
	float b2 = smoothstep(0.35, 0.9, sin(h * 2.1) * 0.5 + 0.5);
	float b3 = smoothstep(0.80, 1.0, sin(h * 5.3 + 1.0) * 0.5 + 0.5);
	vec3 rock = mix(rock_a, rock_b, b1);
	rock = mix(rock, rock_c, b2 * 0.38);
	rock = mix(rock, rock_b * 1.08, b3 * 0.5);
	float tex = dot(texture(cliff_albedo, p.yx * 0.11).rgb, vec3(0.333)) * 2.1;
	rock *= mix(tex, 1.0, 0.45) * mix(0.90, 1.08, fine.r);

	// --- paint
	vec3 col = rock;
	float d = abs(u - 0.60);
	float band = ink((d - 0.16) * face_m, px);
	vec3 ground = light;
	float cover = 0.0;                     // how much paint lies here
	vec3 dye = vec3(0.0);

	// a broad wash of colour on both sides of the band, so the slab reads from far away
	float wash = ink((d - 0.34) * face_m, px) * step(0.12, u);
	dye = mix(dye, paint, wash);
	cover = max(cover, wash * 0.84);

	// low panel: a row of carved suns and diamonds
	vec2 c = vec2(p.x - 0.345 * face_m, (fract(v / 4.0) - 0.5) * 4.0);
	float l = length(c);
	float s = 0.0;
	float size = face_m * 0.082;
	float ang = atan(c.x, c.y + 1e-4);
	float fan = abs(fract(ang * 12.0 / 6.28318) * 2.0 - 1.0);
	s = max(s, ink(l - size * 0.32, px));
	s = max(s, ink(abs(l - size * 0.56) - size * 0.09, px));
	s = max(s, ink(max(abs(l - size * 0.93) - size * 0.22, (fan - (1.15 - l / size) * 1.3) * size * 0.25), px));
	// between the suns, a diamond within a diamond
	vec2 k = vec2(c.x, 2.0 - abs(c.y));
	s = max(s, ink(abs(abs(k.x) + k.y * 0.9 - size * 0.55) - size * 0.09, px));
	s = max(s, ink(abs(k.x) + k.y * 0.9 - size * 0.26, px));
	dye = mix(dye, WHITE, s * wash);
	cover = max(cover, s * 0.95);

	// border rows of triangles on both sides of the band
	float e = (d - 0.168) * face_m;
	float row = teeth(e, v, face_m * 0.050, 0.74, px);
	dye = mix(dye, deep, row);
	cover = max(cover, row * 0.95);
	float line = ink(abs((d - 0.335) * face_m) - 0.055, px) * step(0.12, u);
	dye = mix(dye, deep, line);
	cover = max(cover, line * 0.95);

	// high panel: a zigzag with dots in its bends
	float zig = abs(fract(v / 1.5) * 2.0 - 1.0);
	float y = (u - 0.845) * face_m;
	float zz = ink(abs(y - (zig - 0.5) * face_m * 0.07) - 0.10, px) * step(0.79, u);
	dye = mix(dye, WHITE, zz);
	cover = max(cover, zz * 0.95);

	// the band and its arrows
	dye = mix(dye, light, band);
	cover = max(cover, band * 0.95);
	float pin = ink(abs((d - 0.163) * face_m) - 0.05, px);
	dye = mix(dye, WHITE, pin);
	cover = max(cover, pin);
	float ch = fract((v + d * face_m * 0.95) / 5.0) * 5.0;
	float arrow = ink(abs(ch - 0.60) - 0.50, px * 1.3) * ink((d - 0.122) * face_m, px);
	float shade = ink(abs(ch - 0.60) - 0.64, px * 1.3) * ink((d - 0.138) * face_m, px);
	dye = mix(dye, deep, shade);
	dye = mix(dye, WHITE, arrow);

	// white teeth along the bottom edge: the rock ends here
	float warn = max(ink(u * face_m - 0.42, px), teeth(u * face_m - 0.40, v, 0.55, 0.9, px));
	float warn_edge = max(ink(u * face_m - 0.52, px), teeth(u * face_m - 0.52, v, 0.62, 0.9, px));
	dye = mix(dye, deep, warn_edge);
	dye = mix(dye, WHITE, warn);
	cover = max(cover, max(warn_edge * 0.9, warn));

	// the years have worn it: thin everywhere, gone in patches and off the harder layers
	float wear = mid.r * 0.50 + fine.g * 0.35 + b3 * 0.14 + (1.0 - tex) * 0.16;
	float keep = 1.0 - smoothstep(0.50, 0.68, wear);
	float must = max(max(arrow, shade), warn) * 0.55 + band * 0.25;      // what you steer by stays readable
	cover *= mix(keep, 1.0, 0.25 + must);
	col = mix(col, dye * mix(0.80, 1.10, tex * 0.6 + fine.b * 0.4) * (0.94 + 0.06 * b1), cover);

	// moss along the ridge, and in spots lower down
	float moss = smoothstep(0.0, 0.10, (u - 1.0) + 0.13 * mid.b + 0.07 * fine.g - 0.02);
	col = mix(col, vec3(0.13, 0.30, 0.03) * mix(0.6, 1.5, fine.r), moss * 0.92);

	vec3 nt = texture(cliff_normal, p.yx * 0.11).rgb * 2.0 - 1.0;
	vec3 bend = vec3(nt.y * 0.22, nt.x * 0.22, 1.0);
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	EMISSION = col * (0.09 + 0.06 * arrow);
	NORMAL = normalize(TANGENT * bend.x + BINORMAL * bend.y + NORMAL * bend.z);
	ROUGHNESS = mix(0.62, 0.50, cover) + 0.15 * fine.g + 0.2 * moss;
	SPECULAR = 0.4;
}
