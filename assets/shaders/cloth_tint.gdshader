// One cloth material for every colour and pattern of a fabric.
//
// `albedo_texture` is a grey fabric so the tint alone picks the colour.
// `pattern` draws the design into the shader, so one small texture set and one
// material cover stripes, checks, pinstripes, a washed denim tone and an
// abstract print. No extra texture is loaded for a variant.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap;
uniform sampler2D orm_texture : filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.8, 0.8, 0.8, 1.0);
// 0 plain, 1 stripes, 2 checks, 3 pinstripe, 4 denim wash, 5 abstract print.
uniform int pattern = 0;
uniform float pattern_scale = 18.0;
uniform vec4 pattern_color : source_color = vec4(0.9, 0.9, 0.9, 1.0);
uniform float pattern_strength : hint_range(0.0, 1.0) = 0.55;
uniform float cloth_roughness : hint_range(0.0, 1.0) = 0.92;
// Procedural fibre grain: a little value noise on the albedo, so a flat tint
// still has weave under it. No extra texture.
uniform float grain_strength : hint_range(0.0, 0.3) = 0.07;
// The garment UV covers the whole piece once; the weave is tiled over it so the
// fabric reads as cloth and not as a giant check pattern.
uniform float weave_tile = 6.0;
// Fresnel rim light: the edge of a figure catches the sky.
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

float stripe(float value, float width) {
	float wave = fract(value);
	return smoothstep(0.5 - width, 0.5, wave) - smoothstep(0.5, 0.5 + width, wave);
}

void fragment() {
	vec2 weave = UV * weave_tile;
	vec3 fabric = texture(albedo_texture, weave).rgb;
	vec3 base = fabric * tint.rgb;
	// Fibre grain at two scales: fine weave plus a soft thread unevenness.
	float grain = value_noise(UV * 160.0) * 0.6 + value_noise(UV * 47.0) * 0.4;
	base *= 1.0 + (grain - 0.5) * grain_strength * 2.0;
	vec2 uv = UV * pattern_scale;
	float mask = 0.0;
	if (pattern == 1) {
		mask = stripe(uv.y, 0.24);
	} else if (pattern == 2) {
		float a = stripe(uv.x, 0.22);
		float b = stripe(uv.y, 0.22);
		mask = max(a, b) * 0.75 + min(a, b) * 0.25;
	} else if (pattern == 3) {
		mask = stripe(uv.x * 2.0, 0.06);
	} else if (pattern == 4) {
		float wash = sin(uv.x * 0.9 + sin(uv.y * 1.7)) * 0.5 + 0.5;
		mask = wash * 0.4;
	} else if (pattern == 5) {
		// Own abstract print: rings and a soft wave, no letter or logo.
		vec2 cell = fract(uv * 0.35) - 0.5;
		float ring = smoothstep(0.21, 0.18, length(cell));
		float wave = smoothstep(0.46, 0.5, fract(uv.y * 0.12 + sin(uv.x * 0.6) * 0.2));
		mask = clamp(ring * 0.8 + wave * 0.25, 0.0, 1.0);
	}
	vec3 pattern_rgb = pattern_color.rgb * (0.55 + 0.45 * fabric);
	ALBEDO = mix(base, pattern_rgb, clamp(mask, 0.0, 1.0) * pattern_strength);
	NORMAL_MAP = texture(normal_texture, weave).rgb;
	NORMAL_MAP_DEPTH = 0.8;
	vec3 orm = texture(orm_texture, weave).rgb;
	AO = orm.r;
	ROUGHNESS = mix(cloth_roughness, orm.g, 0.5) + (grain - 0.5) * 0.06;
	METALLIC = 0.0;
	SPECULAR = 0.1;
	// Fresnel rim: strongest on the silhouette, almost nothing face on.
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.5);
	ALBEDO += rim_colour * fresnel * rim_strength;
}
