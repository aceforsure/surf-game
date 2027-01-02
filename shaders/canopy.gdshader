shader_type spatial;
// Tree crowns and bushes: lumpy shapes wrapped in a tile of painted leaves. At the outline the gaps between
// leaves are cut away, so a crown ends in leaves and not in a smooth edge. Vertex colour: the tint, and in
// alpha how much light reaches that point of the crown.
render_mode cull_disabled, diffuse_burley;

uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float size = 0.24;         // tiles per metre
uniform float sway = 0.35;
uniform float cut = 1.0;

varying vec3 wpos;
varying vec3 wnrm;
varying vec3 tint;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float phase = dot(wpos.xz, vec2(0.05, 0.04));
	vec3 push = vec3(sin(TIME * 0.9 + phase * 3.0), 0.5 * sin(TIME * 1.3 + phase * 5.0), cos(TIME * 0.7 + phase * 2.0)) * sway;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wpos + push * smoothstep(2.0, 14.0, wpos.y - origin.y), 1.0)).xyz;
	float v = fract(sin(dot(floor(origin.xz * 4.0), vec2(12.99, 78.23))) * 43758.5);
	tint = mix(vec3(0.72, 0.95, 0.90), vec3(1.25, 1.08, 0.72), v);
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 w = pow(abs(n), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 p = wpos * size;
	vec4 l = texture(leaves, vec2(p.z, -p.y)) * w.x + texture(leaves, vec2(p.x, -p.y)) * w.z + texture(leaves, p.xz) * w.y;
	float facing = abs(dot(normalize(NORMAL), VIEW));
	if (cut > 0.0 && l.a < smoothstep(0.62, 0.10, facing) * 1.02) {
		discard;
	}
	vec4 big = texture(noise, wpos.xz * 0.013 + wpos.y * 0.009);
	vec3 c = l.rgb * pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * tint * (0.70 + 0.65 * big.r);
	float lit = COLOR.a * mix(0.55, 1.1, l.a);
	ALBEDO = clamp(c * mix(0.35, 1.25, lit), vec3(0.0), vec3(1.0));
	// each leaf catches the light a little differently
	vec3 bump = normalize(n + (l.rgb - vec3(0.13, 0.27, 0.05)) * 1.2 * vec3(1.0, -0.6, -1.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(bump, 0.0)).xyz);
	BACKLIGHT = c * vec3(1.1, 1.0, 0.35) * 0.55 * COLOR.a;
	ROUGHNESS = 0.62;
	SPECULAR = 0.28;
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.45;
}
