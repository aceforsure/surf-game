shader_type spatial;
// Glowing crystals and mushrooms in the cave. Vertex colour: rgb = tint, a = 0 for a crystal and 1 for a
// mushroom. UV.x runs across one facet (so its edges can shine), UV.y from root to tip.
render_mode cull_back;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float energy = 2.0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	// clamped first: pow() of a negative number would spread through the glow as a white blot
	vec3 tint = pow(clamp(COLOR.rgb, vec3(0.0), vec3(1.0)), vec3(2.2));
	float soft = clamp(COLOR.a, 0.0, 1.0);
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float beat = 0.9 + 0.1 * sin(TIME * 1.3 + wpos.x * 0.35 + wpos.z * 0.27);

	// crystal: cloudy veins inside, a deep root, a lit tip and bright facet edges
	float veins = texture(noise, vec2(wpos.x + wpos.z, wpos.y * 0.35) * 0.23).r;
	float edge = 1.0 - smoothstep(0.0, 0.09, min(UV.x, 1.0 - UV.x));
	// every facet gets its own shade, so the shape reads even where the glow drowns the daylight
	float facet = 0.62 + 0.38 * dot(normalize(wnrm), normalize(vec3(0.55, 0.45, 0.7)));
	float inside = (mix(0.10, 0.60, smoothstep(0.30, 0.72, veins)) * mix(0.35, 1.25, UV.y) + 0.22 * (1.0 - facing)) * facet;
	vec3 gem = tint * inside + mix(tint, vec3(1.0), 0.12) * edge * 0.42;

	// mushroom: an even glow, strongest at the rim of the cap
	vec3 shroom = tint * (0.10 + 0.40 * (1.0 - facing) + 0.35 * UV.y);

	ALBEDO = tint * mix(0.30, 0.45, soft);
	EMISSION = mix(gem, shroom, soft) * energy * beat;
	ROUGHNESS = mix(0.22, 0.7, soft);
	SPECULAR = 0.3;
}
