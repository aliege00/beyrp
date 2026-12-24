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

void fragment() {
	int region = int(round(COLOR.r * 255.0));
	if ((visible_mask & (1 << region)) == 0) {
		discard;
	}
	ALBEDO = texture(albedo_texture, UV).rgb * skin_tint.rgb;
	ROUGHNESS = skin_roughness;
	METALLIC = 0.0;
	SPECULAR = 0.15;
}
