shader_type canvas_item;
render_mode unshaded;
// Scene change: the old frame breaks into slices, the RGB channels drift apart,
// then the screen falls to black. Reversed, the new scene comes back in.
// One pass, no loops. The screen texture is only read while a change runs.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float slice_count : hint_range(4.0, 64.0) = 18.0;
uniform float max_shift : hint_range(0.0, 0.4) = 0.16;
uniform float max_split : hint_range(0.0, 0.05) = 0.012;
uniform vec4 cover_color : source_color = vec4(0.02, 0.02, 0.03, 1.0);

float hash(float value) {
	return fract(sin(value * 12.9898) * 43758.5453);
}

void fragment() {
	float t = TIME;
	float p = progress;
	vec2 uv = SCREEN_UV;

	// Slices jump sideways more and more as the change runs.
	float band = floor(uv.y * slice_count);
	float noise = hash(band + floor(t * 22.0) * 17.0);
	uv.x += (noise - 0.5) * max_shift * p;

	// RGB split grows with the progress.
	float split = max_split * p;
	vec3 color;
	color.r = texture(screen_texture, uv + vec2(split, 0.0)).r;
	color.g = texture(screen_texture, uv).g;
	color.b = texture(screen_texture, uv - vec2(split, 0.0)).b;

	// Fast scan lines on top.
	color *= 1.0 - 0.35 * p * (0.5 + 0.5 * sin(uv.y * 320.0 + t * 40.0));

	// Fall to black in the last part of the cover.
	color = mix(color, cover_color.rgb, smoothstep(0.55, 1.0, p));
	COLOR = vec4(color, 1.0);
}
