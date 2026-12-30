// Body skin with a region mask.
//
// The body mesh carries a `Region` vertex colour (id / 255): 0 head, 1 torso,
// 2 arms, 3 thighs, 4 calves from the GLB, then 5 hand, 6 foot, 7 neck,
// 8 hips, 9 upper arm, 10 lower arm, 11 upper leg, 12 lower leg, which
// ModularCharacter writes by bone at load time. A garment sets the bits of the
// regions it covers, and this shader discards those pixels. Hands and feet
// have no coverage bit, so no garment hides them. One body mesh and one draw
// call still hold every region; a shirt simply stops the skin under it from
// being drawn.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform vec4 skin_tint : source_color = vec4(1.0);
uniform float skin_roughness : hint_range(0.0, 1.0) = 0.62;
// Bits of the regions that stay visible. 8191 = every region.
instance uniform int visible_mask = 8191;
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
	// COLOR.g marks a covered vertex that really lies inside its garment; the
	// crowd and any body without that pass leave it at 0 and keep the region
	// mask alone, so the old mask is the fallback.
	bool flag_pass = any(greaterThan(COLOR.gba, vec3(0.0)));
	if ((visible_mask & (1 << region)) == 0) {
		if (!flag_pass || COLOR.g > 0.5) {
			discard;
		}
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
