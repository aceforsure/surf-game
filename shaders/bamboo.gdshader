shader_type spatial;
// A raft of bamboo poles. The sheet you ride is flat: the roundness of its poles is only light and shade.
// UV.x is the share of the face (0 bottom edge, 1 ridge), UV.y metres along. Colour alpha: 1 the face,
// 0.66 the underside, 0.33 rope (UV round it, metres along), 0 a real pole in the vertex colour.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 paint : source_color = vec3(1.0, 0.36, 0.05);
uniform vec3 deep : source_color = vec3(0.90, 0.06, 0.20);
uniform vec3 light : source_color = vec3(1.0, 0.72, 0.16);
uniform vec3 pale : source_color = vec3(1.0, 0.92, 0.70);
uniform vec3 pop : source_color = vec3(1.0, 0.98, 0.94);
uniform vec3 heart : source_color = vec3(0.86, 0.04, 0.30);
uniform vec3 green : source_color = vec3(0.80, 0.74, 0.28);
uniform vec3 gold : source_color = vec3(0.90, 0.68, 0.30);
uniform vec3 rope : source_color = vec3(0.80, 0.60, 0.36);
uniform float face_m = 9.0;
uniform float length_m = 32.0;
uniform float poles = 25.0;
uniform float lash = 5.5;       // m from rope to rope

const vec3 WHITE = vec3(1.0, 0.95, 0.88);

// The paint on a pole whose middle sits at share u. a: how much of it is paint. Kept in step with _pole_color().
vec4 pole_paint(float u, float id) {
	if (u < 0.085) {
		return vec4(WHITE, 1.0);
	}
	if (abs(u - 0.60) < 0.17) {
		return vec4(light, 1.0);
	}
	if (abs(u - 0.60) < 0.17 + 1.0 / poles || mod(id + 0.5, 3.0) < 1.0) {
		return vec4(paint, 1.0);
	}
	return vec4(0.0);
}

// Distance in metres to the nearest joint of a pole, signed.
float joint(float v, float shift, float size) {
	return (fract(v / size + shift) - 0.5) * size;
}

void fragment() {
	float v = UV.y;
	float part = COLOR.a;
	vec3 tint = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	float px_v = fwidth(v) + 0.002;
	vec3 col;
	vec3 bend = vec3(0.0, 0.0, 1.0);
	float rough = 0.38;
	float shade = 1.0;
	float coat = 0.5;

	if (part > 0.5) {
		float q = UV.x * poles;
		float id = clamp(floor(q), 0.0, poles - 1.0);
		float x = clamp((q - id) * 2.0 - 1.0, -1.0, 1.0);
		float wide = fwidth(q);
		float near = 1.0 - smoothstep(0.22, 0.70, wide);      // far off, the poles melt into an even tone
		float chance = fract(id * 0.618034);
		float uc = (id + 0.5) / poles;
		vec4 streak = texture(noise, vec2(id * 0.173 + x * 0.05, v * 0.035));
		vec4 fine = texture(noise, vec2(UV.x * face_m * 1.7, v * 0.09));

		float j = joint(v, chance * 3.7, 1.7 + chance * 0.8);
		float ring = exp(-j * j * 900.0);
		float lip = smoothstep(0.02, 0.05, abs(j)) * (1.0 - smoothstep(0.05, 0.14, abs(j)));

		if (part < 0.83) {
			ring *= 0.35;
			lip *= 0.5;
		}

		col = mix(green, gold, chance) * mix(0.80, 1.18, streak.g) * mix(0.88, 1.10, fine.r);
		col = mix(col, vec3(0.50, 0.55, 0.10), 0.30 * smoothstep(0.5, 0.0, j) * step(0.0, j));
		vec4 p = part > 0.83 ? pole_paint(uc, id) : vec4(0.0);
		// the paint has worn through a little at the joints
		float worn = smoothstep(0.62, 0.80, fine.g + lip * 0.30 + 0.15 * streak.b);
		vec3 dye = p.rgb * mix(0.88, 1.08, streak.r);
		col = mix(col, dye, p.a * (1.0 - worn * 0.55));

		if (part > 0.83) {
			float d = abs(UV.x - 0.60);
			float pu = fwidth(UV.x) * face_m + 0.002;
			float ch = fract((v + d * face_m * 0.95) / lash + 0.22) * lash;
			float arrow = (1.0 - smoothstep(0.52, 0.52 + px_v * 1.5, abs(ch - 0.6))) * (1.0 - smoothstep(0.0, pu, (d - 0.125) * face_m));
			float edge = (1.0 - smoothstep(0.66, 0.66 + px_v * 1.5, abs(ch - 0.6))) * (1.0 - smoothstep(0.0, pu, (d - 0.143) * face_m));
			col = mix(col, deep, edge * 0.85);
			col = mix(col, WHITE, arrow * (1.0 - worn * 0.15));
			EMISSION = col * (0.10 + 0.06 * arrow);
		}
		col *= 1.0 - 0.55 * ring;
		col *= 1.0 + 0.16 * lip;

		// round light and shade across each pole, and a dark gap between neighbours
		float round_x = x * 0.92 * near;
		float gap = smoothstep(0.0, 0.30, 1.0 - abs(x));
		shade = mix(0.84, mix(0.22, 1.0, gap), near);
		bend = vec3(round_x * 0.95, clamp(-j * 18.0, -1.0, 1.0) * lip * 0.35, 1.0);

		// ropes, lying flush over the poles
		float r = (fract(v / lash) - 0.5) * lash;
		float half_w = 0.30;
		float on = 1.0 - smoothstep(half_w, half_w + px_v, abs(r));
		float shadow = 1.0 - smoothstep(half_w, half_w + 0.14, abs(r));
		col *= 1.0 - 0.45 * shadow;
		if (on > 0.0) {
			float strand = (r / half_w * 0.5 + 0.5) * 5.0;
			float sx = fract(strand) * 2.0 - 1.0;
			float fine_r = 1.0 - smoothstep(0.25, 0.8, fwidth(strand));
			float twist = sin(UV.x * face_m * 52.0 + sx * 2.2 + floor(strand) * 2.0);
			float fine_t = 1.0 - smoothstep(0.6, 2.0, fwidth(UV.x) * face_m * 52.0);
			vec3 rc = rope * mix(0.82, 1.08, fine.b) * (1.0 - 0.20 * (0.5 - 0.5 * twist) * fine_t);
			rc *= mix(0.80, mix(0.35, 1.0, smoothstep(0.0, 0.45, 1.0 - abs(sx))), fine_r);
			rc *= mix(0.95, mix(0.60, 1.0, smoothstep(0.0, 0.5, 1.0 - abs(x))), near);
			col = mix(col, rc, on);
			bend = mix(bend, vec3(round_x * 0.55, sx * 0.8 * fine_r, 1.0), on);
			shade = mix(shade, 1.0, on);
			rough = mix(rough, 0.95, on);
			coat = mix(coat, 0.0, on);
		}
	} else if (part > 0.17) {
		float twist = sin(v * 46.0 + UV.x * 12.566);
		float fine_t = 1.0 - smoothstep(0.6, 2.0, fwidth(v) * 46.0);
		col = rope * (0.86 - 0.24 * (0.5 - 0.5 * twist) * fine_t);
		bend = vec3(0.0, twist * 0.35 * fine_t, 1.0);
		rough = 0.95;
		coat = 0.0;
	} else {
		vec4 streak = texture(noise, vec2(UV.x * 0.5, v * 0.05));
		float j = joint(v, 0.0, 1.45);
		float ring = exp(-j * j * 700.0);
		float lip = smoothstep(0.02, 0.05, abs(j)) * (1.0 - smoothstep(0.05, 0.14, abs(j)));
		col = tint * mix(0.82, 1.12, streak.g) * (1.0 - 0.50 * ring) * (1.0 + 0.16 * lip);
		bend = vec3(0.0, clamp(-j * 18.0, -1.0, 1.0) * lip * 0.35, 1.0);
	}

	ALBEDO = clamp(col * mix(1.0, shade, 0.75), vec3(0.0), vec3(1.0));
	AO = shade;
	AO_LIGHT_AFFECT = 0.35;
	NORMAL = normalize(TANGENT * bend.x + BINORMAL * bend.y + NORMAL * bend.z);
	ROUGHNESS = rough;
	SPECULAR = 0.45;
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = 0.25;
}
