// The crowd cloth: one material, one 1024 x 1536 fabric atlas.
//
// Every NPC garment samples the same three atlas textures. The tile index, the
// tint and the pattern are instance uniforms, so a whole street of people is
// one material and the renderer only changes cheap per-instance values.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley;

uniform sampler2D atlas_albedo : source_color, filter_linear_mipmap;
uniform sampler2D atlas_normal : hint_normal, filter_linear_mipmap;
uniform sampler2D atlas_orm : filter_linear_mipmap;
uniform vec2 atlas_size = vec2(1024.0, 1536.0);
uniform vec2 tile_size = vec2(512.0, 512.0);
uniform int atlas_columns = 2;
instance uniform int tile = 0;
instance uniform vec4 tint = vec4(0.8, 0.8, 0.8, 1.0);
instance uniform int pattern = 0;
instance uniform vec4 pattern_color : source_color = vec4(0.9, 0.9, 0.9, 1.0);

vec2 tile_uv(vec2 uv) {
	int column = tile % atlas_columns;
	int row = tile / atlas_columns;
	vec2 origin = vec2(float(column), float(row)) * tile_size / atlas_size;
	return origin + fract(uv) * tile_size / atlas_size;
}

float stripe(float value, float width) {
	float wave = fract(value);
	return smoothstep(0.5 - width, 0.5, wave) - smoothstep(0.5, 0.5 + width, wave);
}

void fragment() {
	vec2 uv = tile_uv(UV);
	vec3 base = texture(atlas_albedo, uv).rgb * tint.rgb;
	vec2 scaled = UV * 18.0;
	float mask = 0.0;
	if (pattern == 1) {
		mask = stripe(scaled.y, 0.24);
	} else if (pattern == 2) {
		mask = max(stripe(scaled.x, 0.22), stripe(scaled.y, 0.22)) * 0.75;
	} else if (pattern == 3) {
		mask = stripe(scaled.x * 2.0, 0.06);
	} else if (pattern == 4) {
		mask = (sin(scaled.x * 0.9 + sin(scaled.y * 1.7)) * 0.5 + 0.5) * 0.4;
	}
	ALBEDO = mix(base, pattern_color.rgb, mask * 0.55);
	NORMAL_MAP = texture(atlas_normal, uv).rgb;
	NORMAL_MAP_DEPTH = 0.8;
	vec3 orm = texture(atlas_orm, uv).rgb;
	AO = orm.r;
	ROUGHNESS = mix(0.92, orm.g, 0.5);
	METALLIC = 0.0;
	SPECULAR = 0.1;
}
