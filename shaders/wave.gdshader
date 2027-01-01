shader_type spatial;
// A giant breaking wave. Deep blue at the foot, sunlit green water near the lip, white foam where it
// breaks. A flowing band with foam arrows marks the line to ride, and a white edge warns where the face ends.
// UV.x is 0 at the bottom edge of the face and 1 at the ridge, UV.y is metres along the wave.
// UV2.x is metres up the water from the bottom edge, and keeps counting over the lip and down the back.
// COLOR: r foam, g how much sun shines through, b 1 on the surf face only, a how much the foam bobs.
render_mode cull_back, depth_draw_opaque;

uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lace_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 deep : source_color = vec3(0.0, 0.10, 0.36);
uniform vec3 body : source_color = vec3(0.0, 0.46, 0.68);
uniform vec3 bright : source_color = vec3(0.10, 0.90, 0.72);
uniform vec3 lip : source_color = vec3(0.55, 1.0, 0.80);
uniform vec3 band_color : source_color = vec3(0.10, 0.95, 0.90);
uniform vec3 foam_color : source_color = vec3(0.97, 1.0, 1.0);
uniform float face_m = 9.5;
uniform float length_m = 50.0;

varying float foam_v;
varying float thin_v;

void vertex() {
	float w = COLOR.a;
	VERTEX += NORMAL * w * 0.10 * sin(TIME * 2.3 + UV.y * 1.7 + UV2.x * 2.1);
}

void fragment() {
	float t = TIME;
	float u = UV.x;
	float v = UV.y;
	float s = UV2.x;
	float face = smoothstep(0.5, 0.95, COLOR.b);
	float sun = COLOR.g;
	float px_u = fwidth(u) + 0.0005;
	float px_v = fwidth(v) + 0.001;
	float far = clamp(px_v * 1.6, 0.0, 1.0);

	// the water is drawn up the face in long arcs, so the streaks lean back more the higher they get
	float arc = v + 0.30 * s + 0.045 * s * min(abs(s), 11.0);
	vec4 wide = texture(noise, vec2(arc * 0.020, s * 0.010 - t * 0.022));
	vec4 mid = texture(noise, vec2(arc * 0.085, s * 0.011 - t * 0.045), 0.8);
	vec4 fine = texture(noise, vec2(arc * 0.31 + wide.r * 0.3, s * 0.022 - t * 0.085), 0.7);
	float streak = smoothstep(0.40, 0.66, mid.g * 0.65 + fine.r * 0.35);
	float thread = smoothstep(0.56, 0.70, fine.g * 0.7 + mid.b * 0.3) * (1.0 - 0.6 * far);

	// colour by depth of water
	float h = clamp(sun + (wide.g - 0.5) * 0.30, 0.0, 1.0);
	vec3 col = mix(deep, body, smoothstep(0.02, 0.42, h));
	col = mix(col, bright, smoothstep(0.34, 0.74, h));
	col = mix(col, lip, smoothstep(0.76, 1.0, h));
	col *= mix(mix(0.62, 0.80, h), 1.12, streak);
	col = mix(col, mix(bright, lip, 0.5), thread * (0.08 + 0.22 * h));

	// foam lacing: a net of thin white lines that is torn open by the noise and carried up the face
	vec2 lp = vec2(arc * 0.105, s * 0.085 - t * 0.055) + (wide.rb - 0.5) * 0.25;
	float cell = texture(lace_tex, lp).r;
	float cell2 = texture(lace_tex, lp * 2.3 + vec2(0.37, t * 0.03)).r;
	float torn = smoothstep(0.50, 0.66, wide.b * 0.55 + mid.r * 0.45 + 0.05 * h);
	float net = (1.0 - smoothstep(0.03, 0.15 + 0.15 * torn, cell)) * torn;
	float foam = net * mix(0.25, 0.75, h);

	// the line to ride: a brighter band with arrows of foam flowing the way you go
	float ends = smoothstep(0.0, 4.0, v) * smoothstep(0.0, 4.0, length_m - v) * face;
	float d = abs(u - 0.60);
	float ragged = 0.012 * sin(v * 0.9 + t * 0.7) + 0.008 * sin(v * 2.3 - t * 1.1);
	float band = (1.0 - smoothstep(0.10, 0.19 + px_u, d + ragged)) * ends;
	col = mix(col, band_color * mix(0.86, 1.12, streak), band * 0.72);
	float edge_line = (1.0 - smoothstep(0.008, 0.014 + px_u * 1.5, abs(d - 0.185 + ragged))) * ends;
	foam = max(foam * (1.0 - band * 0.75), edge_line * (0.16 + 0.34 * smoothstep(0.05, 0.25, cell2)));
	float ch = fract((v + d * face_m * 0.95 - t * 3.2) / 6.0);
	float soft = px_v / 6.0 * 1.5;
	// inside the arrow the foam thins out towards its tail
	float head = smoothstep(0.0, 0.015 + soft, 0.20 - ch) * smoothstep(0.0, 0.05 + soft, ch);
	float arrow = head * (1.0 - smoothstep(0.125, 0.135 + px_u * 1.5, d)) * ends;
	arrow *= 0.62 + 0.38 * smoothstep(0.05, 0.22, cell2 + 0.14 * far);
	foam = max(foam, arrow * 0.92);

	// the white edge along the bottom, which washes up and down
	float wash = 0.060 + 0.022 * sin(v * 1.3 + t * 0.9) + 0.014 * sin(v * 3.1 - t * 1.4) + 0.008 * sin(v * 7.3 + t * 2.0);
	float edge = (1.0 - smoothstep(wash, wash + 0.012 + px_u * 1.5, u)) * face;
	float froth = (1.0 - smoothstep(wash, wash + 0.15, u)) * face;
	froth *= 1.0 - smoothstep(0.06, 0.26, cell2);
	foam = max(foam, max(edge, froth * 0.8));

	// built-up foam on the lip, the edges and where the wave meets the sand
	float heap = COLOR.r + (1.0 - cell2) * 0.30 * smoothstep(0.02, 0.35, COLOR.r) + (fine.b - 0.5) * 0.5 * smoothstep(0.0, 0.3, COLOR.r);
	float thick = smoothstep(0.42, 0.62, heap);
	foam = max(foam, thick);
	foam_v = foam;
	thin_v = mix(h, 0.75, max(foam, band));

	// little suns on the water
	vec2 gp = vec2(v, s) * 2.2;
	vec2 cellp = floor(gp);
	float rnd = fract(sin(dot(cellp, vec2(12.99, 78.23))) * 437.58);
	float spot = 1.0 - smoothstep(0.02, 0.16, length(fract(gp) - 0.5 - 0.25 * vec2(sin(rnd * 40.0), cos(rnd * 70.0))));
	float twinkle = smoothstep(0.90, 1.0, sin(t * (1.5 + rnd * 2.5) + rnd * 60.0));
	float spark = spot * twinkle * step(0.62, rnd) * (1.0 - foam) * (1.0 - smoothstep(0.10, 0.30, px_v)) * (0.3 + 0.7 * h);

	vec3 white = foam_color * mix(0.80, 1.0, smoothstep(0.0, 0.30, cell2));
	white = mix(white, mix(col, foam_color, 0.55), 0.35 * (1.0 - thick) * (1.0 - arrow));
	ALBEDO = mix(col, white, foam);
	// sunlight that comes through the water, strongest where the wave is thin
	EMISSION = col * mix(0.04, 0.30, h * h) * (1.0 - foam) + foam_color * foam * 0.10 + vec3(1.0, 0.98, 0.9) * spark * 1.3;
	NORMAL_MAP = vec3(0.5 + (mid.r - 0.5) * 0.55 + (fine.g - 0.5) * 0.55, 0.5 + (fine.b - 0.5) * 0.22 + (cell2 - 0.3) * 0.25 * thick, 1.0);
	NORMAL_MAP_DEPTH = mix(0.9, 0.25, far) + thick * 0.5;
	ROUGHNESS = mix(0.10, 0.85, foam) + 0.10 * far;
	SPECULAR = mix(0.5, 0.2, foam);
}

// Soft light that wraps round the wave, since water glows when the sun is behind it. The wave's own
// shadow is kept light for the same reason.
void light() {
	// lamps (the cave has some) must fade out with distance, so only the sun's shadow is softened
	float shade = LIGHT_IS_DIRECTIONAL ? mix(1.0, ATTENUATION, 0.55) : ATTENUATION;
	float nl = dot(NORMAL, LIGHT);
	float wrapped = clamp(nl * 0.62 + 0.38, 0.0, 1.0);
	float through = max(-nl, 0.0) * thin_v * 1.5;
	DIFFUSE_LIGHT += LIGHT_COLOR * (shade * wrapped + through * (LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION)) / PI;
	vec3 half_way = normalize(LIGHT + VIEW);
	float nh = max(dot(NORMAL, half_way), 0.0);
	float glint = pow(nh, 220.0) * 0.9 + pow(nh, 40.0) * 0.05;
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * glint * step(0.0, nl) * (1.0 - foam_v);
}
