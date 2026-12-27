shader_type spatial;
// A cheap moving picture for the home TV: colour bars that slide, a scan line
// and a little noise. No texture and no video: a phone pays for one fragment
// shader only while the TV is on screen.

render_mode unshaded, cull_disabled;

uniform float speed = 0.35;
uniform float brightness = 1.15;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	float t = TIME * speed;
	float bars = floor(uv.x * 6.0 + t * 2.0);
	vec3 colour = vec3(0.15, 0.55, 0.95);
	if (int(bars) == 1) {
		colour = vec3(0.95, 0.65, 0.15);
	} else if (int(bars) == 2) {
		colour = vec3(0.2, 0.85, 0.45);
	} else if (int(bars) == 3) {
		colour = vec3(0.85, 0.25, 0.55);
	} else if (int(bars) == 4) {
		colour = vec3(0.75, 0.8, 0.9);
	}
	float scan = 0.85 + 0.15 * sin((uv.y + t) * 240.0);
	float noise = hash(floor(uv * 180.0) + floor(t * 24.0));
	ALBEDO = colour * scan * brightness * (0.85 + 0.15 * noise);
	EMISSION = ALBEDO * 0.65;
}
