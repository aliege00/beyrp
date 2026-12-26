shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// One ground shader for every blended surface in the city.
//
// Layer blending:
//   * The zone map is a world-space RGBA mask, 1 pixel = 1 m, sampled with the
//     world position so the pattern never moves with the mesh.
//   * Each channel is one layer weight: R, G, B and A.
//   * The per-layer height map pushes the weights near an edge, so the border
//     follows the bumps of both materials instead of a straight line.
//   * Low-frequency noise warps the zone lookup, so the border is not smooth.
//
// Anti tiling:
//   * UV comes from world position, not from the mesh.
//   * Every layer has its own scale and rotation.
//   * A macro noise brightens and darkens the whole patch, and a small noise
//     offset breaks the texture grid. No second texture tap is needed, so the
//     shader stays inside the Mobile sample budget.
//
// The textures are VRAM-compressed Texture2DArrays imported by Godot
// (`tools/build_ground_arrays.gd`), one array per map type, one layer per set.
// `scripts/terrain/ground_patch.gd` binds them and sets the quality uniforms.

uniform sampler2DArray albedo_layers : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray normal_layers : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray orm_layers : filter_linear_mipmap, repeat_enable;
uniform sampler2DArray height_layers : filter_linear_mipmap, repeat_enable;
uniform sampler2D zone_map : filter_linear, repeat_disable;

// Number of real layers in the arrays. 1 to 4.
uniform int layer_count : hint_range(1, 4) = 4;
// World rectangle the zone map covers, in metres.
uniform vec2 world_origin = vec2(-120.0, -120.0);
uniform float world_extent = 240.0;
// Size of one texture tile on the ground, in metres.
uniform float tile_meters = 6.0;
// How far the noise can move the border, in metres.
uniform float edge_warp_meters = 2.5;
// How hard the height map pushes the border. 0 = pure zone map.
uniform float height_sharpness : hint_range(0.0, 2.0) = 0.6;
// Width of the zone band that the height map may bend.
uniform float blend_softness : hint_range(0.01, 1.0) = 0.25;
// Strength of the large-scale brightness variation (anti tiling).
uniform float macro_strength : hint_range(0.0, 0.5) = 0.18;
// Noise offset of the texture grid, in tiles.
uniform float grid_jitter : hint_range(0.0, 0.5) = 0.12;
// Normal map strength.
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
// Height blend on or off. LOW sets this false and skips the four height samples.
uniform bool height_enabled = true;
// Anti tiling on or off: per-layer rotation, grid jitter and macro brightness.
// LOW sets this false, so the layers share one plain world UV.
uniform bool anti_tiling = true;
// Drop pixels where every channel is empty. Used by the road overlay.
uniform bool cut_empty = false;
// Brightness of the blended albedo. 1.0 is the raw texture. The Poly Haven
// asphalt and soil sets are close to real reflectance, which reads almost
// black under the ACES grade; the gain lifts the ground to the stylised look.
uniform float albedo_gain : hint_range(0.5, 3.0) = 1.7;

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

float fbm2(vec2 p) {
	return value_noise(p) * 0.65 + value_noise(p * 2.13 + 17.0) * 0.35;
}

vec2 rot_uv(vec2 p, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = world_position.xz;

	// Warp the zone lookup so a border is never a clean line.
	vec2 warp = vec2(
		fbm2(wp * 0.055 + vec2(11.3, 4.7)),
		fbm2(wp * 0.055 + vec2(71.9, 23.1))
	) - 0.5;
	vec2 zone_uv = (wp + warp * edge_warp_meters - world_origin) / world_extent;
	vec4 zone = texture(zone_map, zone_uv);

	vec4 weight = vec4(zone.r, zone.g, zone.b, zone.a);
	weight.g = layer_count > 1 ? weight.g : 0.0;
	weight.b = layer_count > 2 ? weight.b : 0.0;
	weight.a = layer_count > 3 ? weight.a : 0.0;
	float weight_sum = weight.r + weight.g + weight.b + weight.a;
	if (cut_empty && weight_sum < 0.02) {
		discard;
	}
	if (weight_sum < 0.0001) {
		weight = vec4(1.0, 0.0, 0.0, 0.0);
		weight_sum = 1.0;
	}

	// Per-layer UV: own scale, own rotation, small noise offset.
	vec2 jitter = vec2(0.0);
	if (anti_tiling) {
		jitter = vec2(fbm2(wp * 0.09), fbm2(wp * 0.09 + 53.0)) - 0.5;
	}
	float base_scale = 1.0 / max(tile_meters, 0.1);
	vec2 uv0 = wp * base_scale + jitter * grid_jitter;
	vec2 uv1 = uv0;
	vec2 uv2 = uv0;
	vec2 uv3 = uv0;
	if (anti_tiling) {
		uv1 = rot_uv(wp, 0.62) * base_scale * 1.17 + jitter * grid_jitter;
		uv2 = rot_uv(wp, 1.41) * base_scale * 0.83 - jitter * grid_jitter;
		uv3 = rot_uv(wp, 2.31) * base_scale * 1.31 + jitter * grid_jitter;
	}

	// Height maps bend the weights near the border. Each layer is behind a
	// `layer_count` test, so a two-layer ground takes two height samples, not four.
	if (height_enabled) {
		float h0 = texture(height_layers, vec3(uv0, 0.0)).r;
		weight.r *= 1.0 + (h0 - 0.5) * height_sharpness * smoothstep(0.0, blend_softness, weight.r);
		if (layer_count > 1) {
			float h1 = texture(height_layers, vec3(uv1, 1.0)).r;
			weight.g *= 1.0 + (h1 - 0.5) * height_sharpness * smoothstep(0.0, blend_softness, weight.g);
		}
		if (layer_count > 2) {
			float h2 = texture(height_layers, vec3(uv2, 2.0)).r;
			weight.b *= 1.0 + (h2 - 0.5) * height_sharpness * smoothstep(0.0, blend_softness, weight.b);
		}
		if (layer_count > 3) {
			float h3 = texture(height_layers, vec3(uv3, 3.0)).r;
			weight.a *= 1.0 + (h3 - 0.5) * height_sharpness * smoothstep(0.0, blend_softness, weight.a);
		}
		weight = max(weight, vec4(0.0));
	}
	weight /= max(weight.r + weight.g + weight.b + weight.a, 0.0001);

	// Every sample sits behind a `layer_count` test. LOW (2) reads 2 + 2 + 2
	// textures and no height map; HIGH (4) reads all four of each.
	vec3 albedo = vec3(0.0);
	vec3 normal_sample = vec3(0.0);
	vec3 orm = vec3(0.0);
	albedo += texture(albedo_layers, vec3(uv0, 0.0)).rgb * weight.r;
	normal_sample += texture(normal_layers, vec3(uv0, 0.0)).rgb * weight.r;
	orm += texture(orm_layers, vec3(uv0, 0.0)).rgb * weight.r;
	if (layer_count > 1) {
		albedo += texture(albedo_layers, vec3(uv1, 1.0)).rgb * weight.g;
		normal_sample += texture(normal_layers, vec3(uv1, 1.0)).rgb * weight.g;
		orm += texture(orm_layers, vec3(uv1, 1.0)).rgb * weight.g;
	}
	if (layer_count > 2) {
		albedo += texture(albedo_layers, vec3(uv2, 2.0)).rgb * weight.b;
		normal_sample += texture(normal_layers, vec3(uv2, 2.0)).rgb * weight.b;
		orm += texture(orm_layers, vec3(uv2, 2.0)).rgb * weight.b;
	}
	if (layer_count > 3) {
		albedo += texture(albedo_layers, vec3(uv3, 3.0)).rgb * weight.a;
		normal_sample += texture(normal_layers, vec3(uv3, 3.0)).rgb * weight.a;
		orm += texture(orm_layers, vec3(uv3, 3.0)).rgb * weight.a;
	}

	// Large-scale brightness variation hides the repeat of every layer.
	if (anti_tiling) {
		float macro = fbm2(wp * 0.021 + 3.7);
		albedo *= mix(1.0 - macro_strength, 1.0 + macro_strength, macro);
	}

	ALBEDO = clamp(albedo * albedo_gain, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(orm.g, 0.05, 1.0);
	METALLIC = orm.b;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.15;
	vec3 tangent_normal = normalize(normal_sample * 2.0 - 1.0);
	NORMAL_MAP = normalize(mix(vec3(0.0, 0.0, 1.0), tangent_normal, normal_strength));
	NORMAL_MAP_DEPTH = 1.0;
}
