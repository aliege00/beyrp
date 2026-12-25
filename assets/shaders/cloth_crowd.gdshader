// The crowd cloth after the merge: one mesh, one material, one draw call.
//
// `CrowdMerge` bakes each garment into one surface and writes the per-garment
// values into the mesh:
//   * COLOR.rgb  — the tint
//   * UV2.x      — the atlas tile (0..4)
//   * UV2.y      — the pattern id (0 plain, 1 stripes, 2 checks, 3 pinstripe)
// The shader is the same as `cloth_atlas.gdshader`, but the values come from
// the vertex data instead of instance uniforms, so people with different
// clothes can share one draw call.

shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley;

uniform sampler2D atlas_albedo : source_color, filter_linear_mipmap;
uniform sampler2D atlas_normal : hint_normal, filter_linear_mipmap;
uniform sampler2D atlas_orm : filter_linear_mipmap;
uniform vec2 atlas_size = vec2(1024.0, 1536.0);
uniform vec2 tile_size = vec2(512.0, 512.0);
uniform int atlas_columns = 2;
uniform float grain_strength : hint_range(0.0, 0.3) = 0.07;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.22;
uniform vec3 rim_colour : source_color = vec3(0.72, 0.82, 0.95);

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

vec2 tile_uv(vec2 uv, float tile) {
	int index = int(tile);
	int column = index % atlas_columns;
	int row = index / atlas_columns;
	vec2 origin = vec2(float(column), float(row)) * tile_size / atlas_size;
	return origin + fract(uv) * tile_size / atlas_size;
}

float stripe(float value, float width) {
	float wave = fract(value);
	return smoothstep(0.5 - width, 0.5, wave) - smoothstep(0.5, 0.5 + width, wave);
}

void fragment() {
	vec4 baked = COLOR;
	float tile = UV2.x;
	float pattern = UV2.y;
	vec2 uv = tile_uv(UV, tile);
	vec3 base = texture(atlas_albedo, uv).rgb * baked.rgb;
	float grain = value_noise(UV * 160.0) * 0.6 + value_noise(UV * 47.0) * 0.4;
	base *= 1.0 + (grain - 0.5) * grain_strength * 2.0;

	vec2 scaled = UV * 18.0;
	float mask = 0.0;
	if (pattern > 0.5 && pattern < 1.5) {
		mask = stripe(scaled.y, 0.24);
	} else if (pattern > 1.5 && pattern < 2.5) {
		mask = max(stripe(scaled.x, 0.22), stripe(scaled.y, 0.22)) * 0.75;
	} else if (pattern > 2.5) {
		mask = stripe(scaled.x * 2.0, 0.06);
	}
	vec3 pattern_colour = baked.rgb * 1.35 + vec3(0.08);
	ALBEDO = mix(base, pattern_colour, clamp(mask, 0.0, 1.0) * 0.55);

	NORMAL_MAP = texture(atlas_normal, uv).rgb;
	NORMAL_MAP_DEPTH = 0.8;
	vec3 orm = texture(atlas_orm, uv).rgb;
	AO = orm.r;
	ROUGHNESS = mix(0.92, orm.g, 0.5) + (grain - 0.5) * 0.06;
	METALLIC = 0.0;
	SPECULAR = 0.1;
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.5);
	ALBEDO += rim_colour * fresnel * rim_strength;
}
