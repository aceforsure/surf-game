shader_type spatial;
// The island's ground: layered sandstone on steep faces, rippled sand on the canyon floor and the
// beach, grass on ledges and the plateau. Vertex colour: r = how much sky a point sees (baked),
// g = sand, b = wet sand by the stream.
render_mode cull_back;

uniform sampler2D cliff_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_ripple : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

uniform vec3 sand_light : source_color = vec3(0.97, 0.80, 0.55);
uniform vec3 sand_dark : source_color = vec3(0.86, 0.61, 0.36);
uniform vec3 rock_a : source_color = vec3(0.90, 0.47, 0.26);
uniform vec3 rock_b : source_color = vec3(1.0, 0.72, 0.46);
uniform vec3 rock_c : source_color = vec3(0.70, 0.33, 0.24);
uniform float green = 1.0;       // 0 on loose boulders, which carry no grass
uniform vec3 grass_tint : source_color = vec3(0.40, 0.70, 0.13);

uniform vec2 grass_edge = vec2(0.24, 0.40);   // how steep the ground may be before grass thins out, and ends

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 unpack(vec3 t) {
	return t * 2.0 - 1.0;
}

void fragment() {
	vec3 n = normalize(wnrm);
	float steep = 1.0 - n.y;
	vec4 big = texture(noise, wpos.xz * 0.011);
	vec4 mid = texture(noise, wpos.xz * 0.061);

	// --- rock, projected from the two sides and the top
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	const float RS = 0.085;
	vec2 ux = vec2(wpos.z, -wpos.y) * RS;
	vec2 uz = vec2(wpos.x, -wpos.y) * RS;
	vec2 uy = wpos.xz * RS;
	vec4 ra = texture(cliff_albedo, ux) * w.x + texture(cliff_albedo, uz) * w.z + texture(cliff_albedo, uy) * w.y;
	vec3 far_rock = (texture(cliff_albedo, ux * 0.23 + 0.37).rgb * w.x + texture(cliff_albedo, uz * 0.23 + 0.37).rgb * w.z + texture(cliff_albedo, uy * 0.23).rgb * w.y);
	vec3 nx = unpack(texture(cliff_normal, ux).rgb);
	vec3 nz = unpack(texture(cliff_normal, uz).rgb);
	vec3 ny = unpack(texture(cliff_normal, uy).rgb);
	vec3 rn = normalize(vec3(0.0, -nx.y, nx.x) * w.x * 1.3 + vec3(nz.x, -nz.y, 0.0) * w.z * 1.3 + vec3(ny.x, 0.0, ny.y) * w.y + n * 1.0);
	// bands of colour run through the cliff, bent a little so they never look ruled
	float band = wpos.y * 0.145 + big.r * 3.2 + mid.g * 0.5;
	float b1 = smoothstep(0.25, 0.75, texture(noise, vec2(band * 0.13, 0.31)).r * 1.9 - 0.45);
	float b2 = smoothstep(0.55, 0.8, sin(band * 2.1) * 0.5 + 0.5);
	vec3 strata = mix(mix(rock_a, rock_b, b1), rock_c, b2 * 0.55);
	float rock_l = dot(ra.rgb, vec3(0.333)) * 2.1;
	float far_l = dot(far_rock, vec3(0.333)) * 2.3;
	vec3 rock = strata * mix(rock_l, 1.0, 0.18) * mix(far_l, 1.0, 0.45);

	// --- grass
	vec2 gu = wpos.xz * 0.16;
	vec3 ga = texture(grass_albedo, gu).rgb;
	float gl = dot(ga, vec3(0.3, 0.55, 0.15)) * 2.6;
	vec3 grass = grass_tint * mix(gl, 1.0, 0.25) * mix(vec3(0.72, 0.88, 0.85), vec3(1.25, 1.08, 0.75), smoothstep(0.35, 0.68, big.g * 0.5 + mid.r * 0.5));
	vec3 gn = unpack(texture(grass_normal, gu).rgb);

	// --- sand
	vec4 sr = texture(sand_ripple, wpos.xz * 0.21 + big.rg * 0.35);
	vec4 sr2 = texture(sand_ripple, wpos.zx * 0.053);
	float dune = smoothstep(0.3, 0.72, mid.r * 0.6 + sr.a * 0.4);
	vec3 sand = mix(sand_dark, sand_light, dune);
	sand *= 0.94 + 0.12 * texture(noise, wpos.xz * 1.7).b;
	float shore = (1.0 - smoothstep(0.5, 1.7, wpos.y + (mid.g - 0.5) * 0.5));
	float wet = max(smoothstep(0.25, 0.9, COLOR.b + (mid.g - 0.5) * 0.5), shore);
	sand = mix(sand, sand * vec3(0.62, 0.56, 0.52), wet);
	vec3 sn = unpack(sr.rgb) * vec3(1.0, 1.0, 1.0);

	// --- where each one shows
	float edge = (mid.r - 0.5) * 0.9 + (ra.a - 0.5) * 0.35;
	float is_sand = smoothstep(0.42, 0.58, COLOR.g + edge * 0.5);
	float is_grass = (1.0 - smoothstep(grass_edge.x, grass_edge.y, steep + edge * 0.28)) * (1.0 - is_sand) * green;
	vec3 col = mix(mix(rock, grass, is_grass), sand, is_sand);
	vec3 flat_n = normalize(n + vec3(mix(gn.x, sn.x, is_sand), 0.0, mix(gn.y, sn.y, is_sand)) * mix(0.8, 0.55, is_sand));
	vec3 out_n = normalize(mix(rn, flat_n, max(is_sand, is_grass)));

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(out_n, 0.0)).xyz);
	ROUGHNESS = mix(mix(0.86, 0.95, is_grass), mix(0.9, 0.28, wet), is_sand);
	SPECULAR = mix(0.35, 0.5, wet * is_sand);
	AO = clamp(COLOR.r * 1.25, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.25;
}
