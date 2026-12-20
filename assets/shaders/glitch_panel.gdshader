shader_type canvas_item;
// Menu button panel: slices, RGB split and scan lines over a PNG or the
// generated placeholder. The intensity rises on hover, on focus and on press.
// One pass, no loops, no screen texture: cheap enough for a weak phone.

uniform sampler2D panel_texture : source_color, filter_linear;
uniform float intensity : hint_range(0.0, 1.0) = 0.2;
uniform float slice_count : hint_range(4.0, 64.0) = 22.0;
uniform float max_shift : hint_range(0.0, 0.2) = 0.05;
uniform float max_split : hint_range(0.0, 0.02) = 0.006;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);

float hash(float value) {
	return fract(sin(value * 12.9898) * 43758.5453);
}

void fragment() {
	float t = TIME;
	vec2 uv = UV;

	float band = floor(uv.y * slice_count);
	float noise = hash(band + floor(t * 7.0) * 11.0);
	uv.x += (noise - 0.5) * max_shift * intensity;

	float split = max_split * intensity;
	vec3 color;
	color.r = texture(panel_texture, uv + vec2(split, 0.0)).r;
	color.g = texture(panel_texture, uv).g;
	color.b = texture(panel_texture, uv - vec2(split, 0.0)).b;
	float alpha = texture(panel_texture, uv).a;

	// Scan lines and a slow bright sweep keep the panel alive at rest.
	color *= 1.0 - 0.25 * intensity * (0.5 + 0.5 * sin(uv.y * 240.0 + t * 18.0));
	color += vec3(0.05, 0.09, 0.12) * intensity * smoothstep(0.96, 1.0, sin(uv.y * 3.0 - t * 0.7) * 0.5 + 0.5);

	COLOR = vec4(color * tint.rgb, alpha * tint.a);
}
