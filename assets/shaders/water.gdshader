shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;

// Sea water for the beach zone. One pass, no texture taps: the waves, the
// shading and the foam are analytic, so the material stays cheap on a phone.
//
// The plane is drawn where the deep water is; the shallow edge fades to the
// sand colour so the shoreline has no hard line. Foam rides the shoreline band
// (`shore_z`) and the swell crests.

uniform vec3 deep_colour : source_color = vec3(0.03, 0.16, 0.24);
uniform vec3 shallow_colour : source_color = vec3(0.11, 0.45, 0.48);
uniform vec3 foam_colour : source_color = vec3(0.93, 0.95, 0.93);
// World z where the water meets the sand.
uniform float shore_z = 470.0;
// Width of the shallow band, in metres.
uniform float shallow_width = 45.0;
// Wave height in metres.
uniform float wave_height = 0.18;
uniform float wave_speed = 0.9;
uniform float wave_scale = 0.045;
uniform float foam_width = 9.0;

varying vec3 world_position;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float wave(vec2 p, float t) {
	float swell = sin(p.x * wave_scale + t * 1.1) * 0.5 + 0.5;
	float cross_swell = sin(p.y * wave_scale * 1.7 - t * 0.7 + p.x * 0.011) * 0.5 + 0.5;
	return wave_height * (swell * cross_swell * 2.0 - 0.6);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += wave(world_position.xz, TIME * wave_speed);
}

void fragment() {
	vec2 p = world_position.xz;
	float depth = clamp((shore_z - world_position.z) / max(shallow_width, 1.0), 0.0, 1.0);
	// depth 0 at the beach, 1 offshore.
	vec3 water = mix(shallow_colour, deep_colour, smoothstep(0.0, 1.0, depth));

	float ripple = value_noise(p * 0.09 + vec2(TIME * 0.21, TIME * 0.13));
	float ripple2 = value_noise(p * 0.21 - vec2(TIME * 0.17, TIME * 0.09));
	vec3 normal = normalize(vec3(
		(ripple - 0.5) * 0.5 + (ripple2 - 0.5) * 0.25,
		1.0,
		(value_noise(p * 0.09 + vec2(17.0, 3.0) + TIME * 0.19) - 0.5) * 0.5
	));

	float crest = smoothstep(0.78, 1.0, ripple * 0.6 + ripple2 * 0.4);
	float shore_foam = 1.0 - smoothstep(0.0, foam_width / max(shallow_width, 1.0), depth);
	float foam = clamp(crest * 0.35 + shore_foam * 0.9, 0.0, 1.0);

	ALBEDO = mix(water, foam_colour, foam);
	ROUGHNESS = mix(0.16, 0.75, foam);
	METALLIC = 0.0;
	SPECULAR = 0.55;
	NORMAL = normal;
	NORMAL_MAP_DEPTH = 0.4;
	// Clear water near the beach so the sand under it shows through.
	ALPHA = mix(0.45, 0.94, smoothstep(0.0, 0.5, depth));
	ALPHA_SCISSOR_THRESHOLD = 0.0;
}
