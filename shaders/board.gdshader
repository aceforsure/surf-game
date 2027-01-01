shader_type spatial;
// A giant surfboard: airbrushed resin with a sunburst nose, hibiscus flowers, retro stripes at the tail,
// a wooden stringer down the middle, and thin pin lines that follow the outline.
// UV.x is the share of the face (0 bottom edge, 1 ridge), UV.y metres along. UV2 is where the board begins
// and ends here. Colour alpha: 1 deck, 0.66 rail, 0.33 underside, 0 plain painted part in the vertex colour.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 paint : source_color = vec3(1.0, 0.36, 0.05);
uniform vec3 deep : source_color = vec3(0.90, 0.06, 0.20);
uniform vec3 light : source_color = vec3(1.0, 0.72, 0.16);
uniform vec3 pale : source_color = vec3(1.0, 0.92, 0.70);
uniform vec3 pop : source_color = vec3(1.0, 0.98, 0.94);
uniform vec3 heart : source_color = vec3(0.86, 0.04, 0.30);
uniform float face_m = 9.0;
uniform float length_m = 32.0;

const vec3 WHITE = vec3(1.0, 0.95, 0.88);

// 1 inside, 0 outside, with an edge one pixel soft. d is metres past the edge, px the size of a pixel.
float ink(float d, float px) {
	return 1.0 - smoothstep(-px, px, d);
}

// Lays a hibiscus over col: five ruffled petals with veins, a dark heart and a yellow stamen.
vec3 flower(vec3 col, vec2 p, float r, float turn, vec3 petal, vec3 middle, float px) {
	float l = length(p);
	if (l > r * 1.25) {
		return col;
	}
	float a = atan(p.y, p.x + 1e-4) + turn;
	float lobe = sqrt(abs(cos(a * 2.5)));
	float rim = r * (0.42 + 0.58 * lobe) * (1.0 + 0.035 * sin(a * 23.0));
	float q = l / r;
	vec3 c = mix(petal, mix(petal, middle, 0.45), smoothstep(0.75, 0.25, q));
	c = mix(c, middle, (1.0 - smoothstep(0.10, 0.34, q)));
	// veins, and a shaded crease between petals
	c *= 1.0 - 0.16 * smoothstep(0.75, 1.0, abs(sin(a * 12.5))) * smoothstep(0.95, 0.4, q) * smoothstep(0.2, 0.4, q);
	c *= mix(0.72, 1.0, smoothstep(0.0, 0.55, lobe));
	col = mix(col, mix(deep, vec3(0.0), 0.35), ink(l - rim - r * 0.06, px) * 0.75);
	col = mix(col, c, ink(l - rim, px));
	// the stamen leans out over one petal
	vec2 d = vec2(cos(turn + 0.9), -sin(turn + 0.9));
	float along = clamp(dot(p, d), 0.0, r * 0.62);
	float stem = length(p - d * along) - r * 0.045;
	col = mix(col, vec3(1.0, 0.62, 0.04), ink(stem, px));
	col = mix(col, vec3(1.0, 0.80, 0.12), ink(length(p - d * r * 0.62) - r * 0.11, px));
	return col;
}

// A pointed leaf with a pale rib.
vec3 leaf(vec3 col, vec2 p, float r, float turn, vec3 c, float px) {
	float s = sin(turn);
	float k = cos(turn);
	p = vec2(p.x * k + p.y * s, p.y * k - p.x * s) / r;
	float t = clamp(p.x, 0.0, 1.0);
	float w = 0.30 * sin(3.14159 * sqrt(t));
	float e = max(abs(p.y) - w, max(-p.x, p.x - 1.0)) * r;
	col = mix(col, c * (0.85 + 0.3 * step(0.0, p.y)), ink(e, px));
	return mix(col, c * 1.9, ink(max(abs(p.y) - 0.015, max(-p.x, p.x - 0.92)) * r, px) * 0.8);
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	vec3 tint = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	vec4 n = texture(noise, vec2(u * face_m, v) * 0.045);
	float part = COLOR.a;
	float px = max(fwidth(u) * face_m, fwidth(v)) * 0.75 + 0.002;
	float gloss = 0.20;
	vec3 col;

	if (part > 0.83) {
		// metres in from the outline, measured square to it
		float in_low = (u - UV2.x) * face_m * COLOR.r;
		float in_top = (UV2.y - u) * face_m * COLOR.g;
		float rim = min(in_low, in_top);
		float x = u * face_m;
		vec2 p = vec2(x, v);

		// airbrushed fade: deep at the low side, bright towards the ridge, glowing at nose and tail
		col = mix(deep, paint, smoothstep(0.02, 0.50, u + (n.r - 0.5) * 0.10));
		col = mix(col, light, smoothstep(0.62, 1.05, u + (n.g - 0.5) * 0.10) * 0.75);

		// a sun at the nose, its rays fanning out down the board
		vec2 s = p - vec2(0.56 * face_m, 1.2);
		float sl = length(s);
		float ray = abs(fract(atan(s.x, s.y + 1e-4) * 14.0 / 6.28318 + 0.25) * 2.0 - 1.0);
		float soft = px * 14.0 / (3.14159 * max(sl, 0.3));
		float fan = smoothstep(0.5 - soft, 0.5 + soft, ray) * (1.0 - smoothstep(8.5, 12.0, sl));
		col = mix(col, mix(paint, deep, 0.35), 1.0 - smoothstep(7.0, 12.0, sl));
		col = mix(col, mix(light, pale, 0.30), fan * 0.95);
		col = mix(col, WHITE, ink(sl - 2.35, px));
		col = mix(col, mix(light, paint, smoothstep(0.3, 2.0, sl) * 0.6), ink(sl - 2.05, px));

		// big faint blooms in the airbrush, then the crisp ones over them
		float ghost = 0.0;
		for (int i = 0; i < 4; i++) {
			vec2 g = p - vec2(face_m * (i % 2 == 0 ? 0.80 : 0.20), 10.5 + float(i) * 4.6);
			float a = atan(g.y, g.x + 1e-4) + float(i);
			ghost = max(ghost, ink(length(g) - 2.3 * (0.42 + 0.58 * sqrt(abs(cos(a * 2.5)))), px));
		}
		col = mix(col, mix(light, pale, 0.3), ghost * 0.28 * (1.0 - smoothstep(length_m - 9.0, length_m - 7.5, v)));
		vec3 green = mix(vec3(0.01, 0.26, 0.07), deep, 0.08);
		float step_m = (length_m - 20.0) / 2.0;
		for (int i = 0; i < 3; i++) {
			vec2 f = p - vec2(face_m * 0.225, 11.0 + float(i) * step_m);
			float t = float(i) * 1.3 + 0.4;
			col = leaf(col, f, 2.3, 1.25, green, px);
			col = leaf(col, f, 2.3, -1.15, green, px);
			col = leaf(col, f, 2.0, -2.2, green, px);
			col = leaf(col, f, 2.0, 2.2, green, px);
			col = flower(col, f, 1.45, t, pop, heart, px);
			f = p - vec2(face_m * 0.875, 11.0 + (float(i) + 0.5) * step_m);
			col = leaf(col, f, 1.6, 1.5, green, px);
			col = leaf(col, f, 1.6, -1.5, green, px);
			col = flower(col, f, 0.88, t + 0.7, pop, heart, px);
		}

		// retro stripes across the tail
		float z = v - (length_m - 6.6) + abs(u - 0.5) * 2.6;
		col = mix(col, deep, ink(-z, px));
		col = mix(col, light, ink(abs(z - 0.75) - 0.42, px));
		col = mix(col, WHITE, ink(abs(z - 1.75) - 0.36, px));
		col = mix(col, paint, ink(abs(z - 2.70) - 0.36, px));
		col = mix(col, light, ink(abs(z - 3.55) - 0.26, px));

		// the line to ride, with arrows
		float d = abs(u - 0.60);
		float on = smoothstep(3.0, 4.5, v);
		float band = ink((d - 0.15) * face_m, px) * on;
		col = mix(col, mix(light, paint, 0.22), band * 0.88);
		// the stringer: a strip of pale wood between two dark glue lines, showing through the paint
		float wood = abs(u - (UV2.x + UV2.y) * 0.5) * face_m;
		vec4 grain = texture(noise, vec2(u * face_m * 2.3, v * 0.05));
		col = mix(col, vec3(0.20, 0.07, 0.02), ink(wood - 0.13, px));
		col = mix(col, vec3(0.78, 0.46, 0.20) * mix(0.7, 1.15, grain.g), ink(wood - 0.085, px));
		float pins = ink((abs(d - 0.168)) * face_m - 0.045, px) * on;
		col = mix(col, WHITE, pins);
		float ch = fract((v + d * face_m * 0.95) / 5.0) * 5.0;
		float arrow = ink(abs(ch - 0.55) - 0.50, px * 1.3) * ink((d - 0.115) * face_m, px) * on;
		float shade = ink(abs(ch - 0.55) - 0.60, px * 1.3) * ink((d - 0.126) * face_m, px) * on;
		col = mix(col, deep, shade * 0.9);
		col = mix(col, WHITE, arrow);

		// pin lines round the outline, and white along the low side: the board ends here
		col = mix(col, WHITE, ink(abs(rim - 0.42) - 0.035, px));
		col = mix(col, mix(deep, vec3(0.0), 0.2), ink(rim - 0.22, px));
		float wave = 0.62 + 0.14 * sin(v * 2.4);
		float warn = smoothstep(0.35, 0.6, COLOR.r) * step(u, 0.5);
		col = mix(col, mix(deep, vec3(0.0), 0.15), ink(in_low - wave - 0.10, px) * warn);
		col = mix(col, WHITE, ink(in_low - wave, px) * warn);
		EMISSION = col * (0.15 + 0.06 * arrow);
	} else if (part > 0.5) {
		// rails: white along the low side, bright paint along the ridge
		col = mix(WHITE, light, smoothstep(0.50, 0.56, u));
		EMISSION = col * 0.14;
	} else if (part > 0.17) {
		float rim = min((u - UV2.x) * COLOR.r, (UV2.y - u) * COLOR.g) * face_m;
		col = mix(deep, paint, smoothstep(0.1, 0.9, u));
		float z = fract(v / 9.0) * 9.0 + abs(u - 0.5) * 3.0;
		col = mix(col, light, ink(abs(z - 3.0) - 0.7, px));
		col = mix(col, WHITE, ink(abs(z - 4.3) - 0.25, px));
		col = mix(col, vec3(0.55, 0.30, 0.12), ink(abs(u - (UV2.x + UV2.y) * 0.5) * face_m - 0.10, px));
		col = mix(col, WHITE, ink(abs(rim - 0.5) - 0.05, px));
		EMISSION = col * 0.10;
	} else {
		col = tint;
		gloss = 0.25;
		EMISSION = col * 0.10;
	}

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = gloss + 0.10 * n.b;
	SPECULAR = 0.4;
	CLEARCOAT = 0.5;
	CLEARCOAT_ROUGHNESS = 0.05;
}
