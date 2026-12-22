class_name GroundLayers
extends Resource
## One texture set for one ground layer, in the order the zone map uses.
##
## Layer 0 is the R channel of the zone map, layer 1 the G channel, layer 2 the
## B channel and layer 3 the A channel. Every array must have the same length.
## The four map types become the four [Texture2DArray] uniforms of
## `assets/shaders/ground_blend.gdshader`.

## Base colour, sRGB. Used for zone channel R in [member order] 0 and so on.
@export var albedo: Array[Texture2D] = []
## Tangent-space normal map, OpenGL style (+Y up).
@export var normal: Array[Texture2D] = []
## Packed AO / roughness / metal: R = AO, G = roughness, B = metal.
@export var orm: Array[Texture2D] = []
## Height, greyscale. Bends the border between two layers.
@export var height: Array[Texture2D] = []


## Number of usable layers: the shortest of the four arrays.
func layer_count() -> int:
	var count := mini(albedo.size(), normal.size())
	count = mini(count, orm.size())
	count = mini(count, height.size())
	return mini(count, 4)


## True when every map type has the same number of entries.
func is_consistent() -> bool:
	var count := albedo.size()
	return normal.size() == count and orm.size() == count and height.size() == count
