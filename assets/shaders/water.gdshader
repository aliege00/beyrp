shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;

// Sea water for the beach zone. One pass, no texture taps for the waves: the
// swell, the foam, the caustics and the sun glitter are analytic, so the sea
// stays cheap on a phone.
//
// The plane is drawn where the deep water is; the shallow edge fades to the
// sand colour so the shoreline has no hard line. Foam rides the shoreline band
// (`shore_z`) and the swell crests.
//
// Planar reflection: when `reflection_texture` is set (HIGH and MEDIUM), the
// pixel is tinted with the mirrored camera image at the same screen position.
// LOW leaves the texture empty and the shader falls back to the analytic sky
// colour in the fresnel term, so the water still reads as water for no cost.
//
// Caustics: two moving value-noise layers near the shallow edge. They only
// brighten the water where the sun can reach the sand, and stop at LOW with
// `caustic_strength` = 0.

uniform vec3 deep_colour : source_color = vec3(0.03, 0.16, 0.24);
uniform vec3 shallow_colour : source_color = vec3(0.11, 0.45, 0.48);
uniform vec3 foam_colour : source_color = vec3(0.93, 0.95, 0.93);
uniform vec3 sky_colour : source_color = vec3(0.62, 0.75, 0.88);
// World z where the water meets the sand.
uniform float shore_z = 470.0;
// Width of the shallow band, in metres.
uniform float shallow_width = 45.0;
// Wave height in metres.
uniform float wave_height = 0.18;
uniform float wave_speed = 0.9;
uniform float wave_scale = 0.045;
uniform float foam_width = 9.0;
// Mirrored camera image; empty on LOW.
uniform sampler2D reflection_texture : filter_linear, repeat_disable;
uniform float reflection_strength : hint_range(0.0, 1.0) = 0.0;
uniform float caustic_strength : hint_range(0.0, 1.0) = 0.55;
uniform float caustic_scale : hint_range(0.05, 1.0) = 0.22;
uniform float fresnel_power : hint_range(1.0, 8.0) = 4.0;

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

// Bright lines where two moving noise fields cross: the classic caustic look.
float caustic(vec2 p, float t) {
	vec2 drift = vec2(t * 0.06, -t * 0.045);
	float a = value_noise(p * caustic_scale + drift);
	float b = value_noise(p * caustic_scale * 1.7 - drift * 1.6 + vec2(19.0, 7.0));
	float lines = abs(a - b);
	return smoothstep(0.16, 0.0, lines);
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

	// Caustics sit on the shallow band and fade with the foam.
	float caustic_band = 1.0 - smoothstep(0.0, 0.55, depth);
	float caustics = caustic(p, TIME) * caustic_strength * caustic_band * (1.0 - foam);
	water += vec3(0.35, 0.45, 0.38) * caustics * 0.55;

	ALBEDO = mix(water, foam_colour, foam);
	ROUGHNESS = mix(0.16, 0.75, foam);
	METALLIC = 0.0;
	SPECULAR = 0.55;
	NORMAL = normal;
	NORMAL_MAP_DEPTH = 0.4;

	// Fresnel: the water is clear when looked down into and mirror-like at a
	// grazing angle. The reflection image replaces the analytic sky when the
	// pass is on.
	float fresnel = pow(1.0 - clamp(dot(normal, VIEW), 0.0, 1.0), fresnel_power);
	vec3 mirror = sky_colour;
	if (reflection_strength > 0.001) {
		vec2 screen = SCREEN_UV + normal.xz * 0.035;
		vec3 reflected = texture(reflection_texture, vec2(screen.x, 1.0 - screen.y)).rgb;
		mirror = mix(sky_colour, reflected, clamp(reflection_strength * 2.0, 0.0, 1.0));
	}
	ALBEDO = mix(ALBEDO, mirror, fresnel * mix(0.35, 0.8, reflection_strength));
	ROUGHNESS = mix(ROUGHNESS, 0.06, fresnel * 0.7);
	// A thin bright rim on the crests sells the moving surface.
	RIM = 0.35 + fresnel * 0.45;
	RIM_TINT = 0.6;

	// Clear water near the beach so the sand under it shows through.
	ALPHA = mix(0.45, 0.94, smoothstep(0.0, 0.5, depth));
	ALPHA_SCISSOR_THRESHOLD = 0.0;
}
