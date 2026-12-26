# Baked lightmaps: bake these by hand

The engine can bake lightmaps in the editor only, and the bake needs
`RenderingDevice` (a real GPU). This VM has no GPU, so the baking is the
owner's job. These are the steps.

Source: <https://docs.godotengine.org/en/4.7/tutorials/3d/global_illumination/using_lightmap_gi.html>

## Where it is allowed

`docs/render/QUALITY.md`: **no LightmapGI on the 1600 m open world.** A
lightmap only works on static geometry inside one closed space. Use it for
small interiors only:

| Scene | What gets baked | Settings | Output |
| --- | --- | --- | --- |
| `scenes/world/apartment_interior.tscn` (city unit) | floor, walls, ceiling, furniture | texel scale 20, bounces 3, `interior=true`, 1× LightmapGI, `quality=HIGH` | `assets/lightmaps/apartment_interior.lmbake` |
| `scenes/world/house_interior.tscn` (suburb house) | same | texel scale 20, bounces 3, `interior=true` | `assets/lightmaps/house_interior.lmbake` |

If those scenes do not exist yet, do not bake: make the scene first.
`tools/lightmap_ready.gd` lists the mesh instances of the current world and
whether they can take a lightmap (`gi_mode`), so check with it before baking.

## Steps

1. Open the scene in the editor on the machine with the GPU.
2. Add a `LightmapGI` node. Keep it as a child of the scene root.
3. Set `quality` to `HIGH` and `bounces` to 3. A bigger number is slower and
   adds little in a room of this size.
4. For every static `MeshInstance3D`, set `gi_mode = Static` in the inspector
   (GeometryInstance3D → Global Illumination → Mode).
5. Make the imported mesh UV2. Select the mesh, open the import dock, set
   `Generate Lightmap UV2` and reimport. Without UV2 the bake fails with
   "no lightmap UV".
6. Add the lights that must bake: `OmniLight3D` with `light_bake_mode = Static`
   for the ceiling lamp; `light_bake_mode = Dynamic` for anything that moves.
7. Set `LightmapGI.interior = true` so the sky does not leak in.
8. Press **Bake Lightmaps** in the toolbar. A 10×10 m room with 20 texels/m
   takes a few minutes on a normal card.
9. Save the `LightmapGI` data to `assets/lightmaps/<name>.lmbake` and commit
   it. The file holds the atlas; the size grows with the room, expect 4–16 MB.
10. Test on the phone: `LightmapGI` renders in the Mobile renderer, so the
    room should look the same. Compare with a screenshot from `tools/shot.sh`.

## Do not

- Do not put a `LightmapGI` on the street, the beach or the whole map. The
  bake would be huge and the ambient light is already doing that job.
- Do not bake `Dynamic` lights. Their shadows would freeze.
- Do not commit the `.lmbake` if it is over 32 MB; split the room instead.
