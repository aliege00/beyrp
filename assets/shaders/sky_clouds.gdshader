shader_type sky;
// Procedural sky for the open world: a gradient, a sun disk and slow FBM
// clouds on one plane. One shader, no textures, so the sky costs no memory.
//
// The sky is drawn once per frame by the renderer, not per object. The cloud
// noise is four value-noise taps at three octaves, which is cheap enough for a
// phone and hides the empty upper half of the sky.

uniform vec3 sky_top : source_color = vec3(0.29, 0.48, 0.72);
uniform vec3 sky_horizon : source_color = vec3(0.76, 0.82, 0.86);
uniform vec3 ground_colour : source_color = vec3(0.2, 0.21, 0.18);
uniform vec3 sun_colour : source_color = vec3(1.0, 0.95, 0.87);
uniform vec3 cloud_light : source_color = vec3(0.93, 0.94, 0.97);
uniform vec3 cloud_dark : source_color = vec3(0.52, 0.57, 0.65);
uniform vec3 sun_direction = vec3(0.35, 0.62, -0.7);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.42;
uniform float cloud_speed : hint_range(0.0, 0.1) = 0.004;
uniform float cloud_scale : hint_range(0.05, 1.0) = 0.32;
uniform float sun_disk_sharpness : hint_range(64.0, 4096.0) = 900.0;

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

float fbm(vec2 p) {
	float total = 0.0;
	float amplitude = 0.5;
	for (int octave = 0; octave < 4; octave++) {
		total += value_noise(p) * amplitude;
		p = p * 2.07 + vec2(13.1, 7.7);
		amplitude *= 0.5;
	}
	return total;
}

void sky() {
	vec3 direction = normalize(EYEDIR);
	float height = clamp(direction.y, 0.0, 1.0);
	vec3 colour = mix(sky_horizon, sky_top, pow(height, 0.65));
	if (direction.y < 0.0) {
		colour = mix(sky_horizon, ground_colour, clamp(-direction.y * 4.0, 0.0, 1.0));
	}
	float sun = max(dot(direction, normalize(sun_direction)), 0.0);
	colour += sun_colour * pow(sun, sun_disk_sharpness) * 6.0;
	colour += sun_colour * pow(sun, 12.0) * 0.12;

	if (direction.y > 0.015) {
		vec2 plane = direction.xz / direction.y * cloud_scale;
		vec2 drift = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.55);
		float noise_a = fbm(plane + drift);
		float noise_b = fbm(plane * 1.9 - drift * 1.4 + vec2(31.0, 9.0));
		float density = noise_a * 0.65 + noise_b * 0.35;
		float cover = smoothstep(1.0 - cloud_coverage, 1.18 - cloud_coverage, density);
		float horizon_fade = smoothstep(0.0, 0.22, direction.y);
		vec3 cloud = mix(cloud_dark, cloud_light, smoothstep(0.35, 0.85, density));
		cloud += sun_colour * pow(sun, 6.0) * 0.18;
		colour = mix(colour, cloud, cover * horizon_fade);
	}
	COLOR = colour;
}
