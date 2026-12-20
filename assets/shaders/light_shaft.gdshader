shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Fake light shaft through a hole in the wall: an additive quad with soft
// edges, a fade along its length and a slow flicker. Mobile renderer, so no
// volumetric fog is used anywhere in the menu.

uniform vec4 shaft_color : source_color = vec4(0.82, 0.9, 1.0, 0.6);
uniform float strength : hint_range(0.0, 1.0) = 0.6;
uniform float flicker_speed : hint_range(0.0, 4.0) = 0.8;
uniform float flicker_amount : hint_range(0.0, 1.0) = 0.18;
uniform float edge_softness : hint_range(0.01, 0.5) = 0.22;

void fragment() {
	float edge = smoothstep(0.0, edge_softness, UV.x) * smoothstep(1.0, 1.0 - edge_softness, UV.x);
	float fade = pow(1.0 - UV.y, 1.5);
	float flicker = 1.0 - flicker_amount * (0.5 + 0.5 * sin(TIME * flicker_speed * 3.0 + UV.y * 5.0));
	ALBEDO = shaft_color.rgb;
	ALPHA = shaft_color.a * strength * edge * fade * flicker;
}
