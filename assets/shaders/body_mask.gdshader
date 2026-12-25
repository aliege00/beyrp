// Body skin with a region mask.
//
// The MPFB body carries a `Region` vertex colour: 0 head, 1 torso, 2 arms,
// 3 thighs, 4 calves (written by tools/blender/build_wardrobe.py). A garment
// sets the bits of the regions it covers, and this shader discards those
// pixels. One body mesh and one draw call still hold every region; a shirt
// simply stops the skin under it from being drawn.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform vec4 skin_tint : source_color = vec4(1.0);
uniform float skin_roughness : hint_range(0.0, 1.0) = 0.62;
// Bits of the regions that stay visible. 31 = everything.
instance uniform int visible_mask = 31;
// Fresnel rim light and a soft procedural skin break-up.
uniform float rim_strength : hint_range(0.0, 1.0) = 0.16;
uniform vec3 rim_colour : source_color = vec3(0.95, 0.85, 0.78);
uniform float grain_strength : hint_range(0.0, 0.2) = 0.035;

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

void fragment() {
	int region = int(round(COLOR.r * 255.0));
	if ((visible_mask & (1 << region)) == 0) {
		discard;
	}
	vec3 skin = texture(albedo_texture, UV).rgb * skin_tint.rgb;
	skin *= 1.0 + (value_noise(UV * 90.0) - 0.5) * grain_strength * 2.0;
	ALBEDO = skin;
	ROUGHNESS = skin_roughness;
	METALLIC = 0.0;
	SPECULAR = 0.15;
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.5);
	ALBEDO += rim_colour * fresnel * rim_strength;
}
