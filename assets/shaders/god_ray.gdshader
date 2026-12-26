shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;

// Cheap screen space sun shafts for every renderer, Mobile included.
//
// The mesh is a 2x2 quad that the vertex stage puts on the whole screen, so the
// effect is one additive pass and one draw call. There is no depth texture and
// no blur pass: the streaks are an analytic sine around the sun's screen
// position, bent by a single value-noise tap. The scene hides the shafts with
// `GodRays` (a raycast toward the sun), so a building between the camera and
// the sun turns them off.
//
// Costs: ~16 instructions per pixel, no texture, no extra render target.

// Sun position on screen, 0..1 in both axes.
uniform vec2 sun_screen = vec2(0.5, 0.5);
uniform vec3 ray_colour : source_color = vec3(1.0, 0.93, 0.8);
// 0 turns the effect fully off ; the script fades this in and out.
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
// Radius of the glow around the sun, in screen heights.
uniform float radius : hint_range(0.05, 1.5) = 0.6;
// Number of streaks around the sun.
uniform float shaft_density : hint_range(2.0, 40.0) = 11.0;
// Contrast of the streaks. Higher is a sharper star.
uniform float shaft_sharpness : hint_range(0.5, 4.0) = 1.6;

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

void vertex() {
	// Ignores the camera transform: the quad covers the screen from any place.
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	if (intensity <= 0.001) {
		discard;
	}
	// Keep the glow round on a wide screen.
	vec2 aspect = vec2(VIEWPORT_SIZE.x / max(VIEWPORT_SIZE.y, 1.0), 1.0);
	vec2 delta = (SCREEN_UV - sun_screen) * aspect;
	float distance_px = length(delta);
	float angle = atan(delta.y, delta.x);
	float noise = value_noise(vec2(angle * 1.7, distance_px * 3.0 - TIME * 0.02));
	float shafts = sin(angle * shaft_density + noise * 4.0) * 0.5 + 0.5;
	shafts = pow(shafts, shaft_sharpness);
	float falloff = pow(clamp(1.0 - distance_px / radius, 0.0, 1.0), 2.0);
	float core = exp(-distance_px * distance_px * 60.0);
	ALBEDO = ray_colour;
	ALPHA = clamp((shafts * 0.45 + core * 1.2) * falloff * intensity, 0.0, 1.0);
}
