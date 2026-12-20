shader_type canvas_item;
// Splash title: horizontal slices, scan lines, RGB split and a rare flicker.
// Cheap on purpose: no loops, no screen texture, one pass.

uniform float glitch_amount : hint_range(0.0, 3.0) = 1.0;
uniform float slice_count : hint_range(4.0, 64.0) = 26.0;
uniform float slice_shift : hint_range(0.0, 0.2) = 0.05;
uniform float rgb_split : hint_range(0.0, 0.02) = 0.004;
uniform float scan_lines : hint_range(0.0, 400.0) = 260.0;
uniform float scan_depth : hint_range(0.0, 1.0) = 0.45;
uniform float flicker_amount : hint_range(0.0, 1.0) = 0.12;
uniform float speed : hint_range(0.0, 10.0) = 1.0;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);

float hash(float value) {
	return fract(sin(value * 12.9898) * 43758.5453);
}

void fragment() {
	float t = TIME * speed;
	vec2 uv = UV;

	// Horizontal slices jump sideways now and then.
	float band = floor(uv.y * slice_count);
	float noise = hash(band + floor(t * 6.0) * 31.7);
	float jump = step(0.72, noise) * (hash(noise + 1.0) - 0.5) * slice_shift * glitch_amount;
	uv.x += jump;

	// RGB split: sample the red and blue channels a little off-centre.
	float split = rgb_split * glitch_amount;
	float red = texture(TEXTURE, uv + vec2(split, 0.0)).r;
	float green = texture(TEXTURE, uv).g;
	float blue = texture(TEXTURE, uv - vec2(split, 0.0)).b;
	float alpha = texture(TEXTURE, uv).a;
	vec3 color = vec3(red, green, blue);

	// Scan lines inside the letters.
	float scan = 1.0 - scan_depth * (0.5 + 0.5 * sin((uv.y + t * 0.05) * scan_lines));
	color *= scan;

	// Rare whole-word flicker.
	float flick = 1.0 - flicker_amount * step(0.965, hash(floor(t * 9.0) + 7.0));
	color *= flick;

	COLOR = vec4(color * tint.rgb, alpha * tint.a);
}
