# Vehicle reference: sizes and model sources

Written for the vehicle pass. The game uses **fictional brand and model names**.
The numbers below are real production cars, used only as proportions; no real
badge, logo or exact body shape is copied.

All lengths in millimetres. Width is without mirrors where the source says so.
The tyre diameter is the outside diameter, not the rim size. The last column is
an art-direction estimate: the share of the length taken by the hood, the
cabin and the rear (trunk, bed or cargo body). It is a starting point for the
model, not a manufacturer figure.

| Type (reference car) | Length x width x height | Wheelbase | Tyre Ø | Hood / cabin / rear | Source |
|---|---:|---:|---:|---:|---|
| Hatchback (VW Golf VIII, 2021) | 4 258 x 1 799 x 1 478 | 2 631 | 632 | 28 / 57 / 15 % | [VW specs](https://media.vw.com/assets/documents/original/12381-2021GolfTechSpecsFINAL.pdf) |
| Sedan (Toyota Camry, 2025) | 4 915 x 1 840 x 1 445 | 2 825 | 673 | 32 / 48 / 20 % | [Toyota brochure](https://www.toyota.com/content/dam/toyota/brochures/pdf/2025/my25-camry-ebrochure.pdf) |
| Sports coupe (Toyota GR86, 2026) | 4 265 x 1 775 x 1 310 | 2 575 | 625 | 34 / 48 / 18 % | [Toyota Canada](https://toyotacanada.scene7.com/is/content/toyotacanada/2026%20GR86%20Product%20Information%20ENpdf) |
| SUV (Ford Explorer, 2025) | 5 047 x 2 004 x 1 768 | 3 025 | 789 | 25 / 58 / 17 % | [Ford specs](https://www.fromtheroad.ford.com/content/dam/fordmediasite/us/en/library/2025/specs/2025-Ford-Explorer-Technical-Specs.pdf) |
| Pickup (Ford F-150, 2026, SuperCrew) | 5 893 x 2 029 x 1 915 cab | 3 693 | 775 | 21 / 31 / 48 % bed | [Ford specs](https://www.fromtheroad.ford.com/content/dam/fordmediasite/us/en/library/2026/specs/2026_Ford_F150_Specs.pdf) |
| Panel van (Ford Transit Cargo, 2025) | 5 586 x 2 065 x 2 088 | 3 299 | 712 | 17 / 33 / 50 % body | [Ford specs](https://www.fromtheroad.ford.com/content/dam/fordmediasite/us/en/library/2025/specs/2025%20Ford%20Transit%20Technical%20Specifications.pdf) |
| Taxi (Toyota Crown Comfort) | 4 695 x 1 695 x 1 515 | 2 785 | 635 | 29 / 49 / 22 % | [Toyota](https://global.toyota/en/detail/7912522) |
| Police cruiser (Ford Crown Victoria PI, 2011) | 5 385 x 1 989 x 1 481 | 2 911 | 690 | 32 / 48 / 20 % | [Ford police brochure](https://cvpi.club/library/2011%20Police%20Brochure.pdf) |

The ambulance and the fire truck keep the van and the truck proportions of the
panel van and the pickup; their real bodies are box conversions, so the box
volume matters more than the base car. Measure them in Blender, not here.

## What the model has to carry

Per type, `tools/blender/build_vehicle.py` expects these parts. A part that is
not in the raw model is reported as missing, never invented:

- body, four separate wheels (own origin at the wheel centre), glass, doors,
  front lights, rear lights, interior (LOD0 only).

Budgets for the split model, from the request:

| LOD | Triangles | Interior | Glass |
|---|---:|---|---|
| LOD0 | <= 25 000 | yes: wheel, dash, seats, console, roof | see-through, alpha blend |
| LOD1 | <= 9 000 | no | dark opaque |
| LOD2 | <= 3 000 | no | dark opaque |

`build_vehicle.py` currently uses 15 000 / 6 000 / 2 000 and a 50 % / 20 %
decimation share. Those numbers are lower than the new budget on purpose: the
script can be raised to 25 000 / 9 000 / 3 000 once a raw model is in the repo
and the result is measured.

## Free model sources

All of these ship **stylised** cars. None is a scan of a real car, which suits
the fictional-brand rule. The licences are per pack or per model, so check the
page you download from.

| Source | Licence | Use | Geometry |
|---|---|---|---|
| [Kenney Car Kit](https://kenney.nl/assets/car-kit) | CC0 | free, no credit needed | low-poly blocks, separate wheel assets, no interior |
| [Quaternius Cars Pack](https://quaternius.com/packs/cars.html) | CC0 for this pack | free, no credit needed | low-poly, 8 models |
| [Poly Pizza](https://poly.pizza/) | per model: CC0 or CC BY | CC BY needs a credit line in `THIRD_PARTY.md` | mostly low-poly, parts vary |
| [Sketchfab, cars, downloadable, CC0 filter](https://sketchfab.com/search?category=cars-vehicles&features=downloadable&licenses=322a749bcfa841b29dff1e8a1bb74b0b&type=models) | CC0 filter, per model | free, no credit needed | from blocky to detailed; wheels and interiors vary |

Rules for a public repo:

- CC0 or CC BY only. A model with no licence file is not copied.
- Every CC BY model gets its author, title, source URL and licence in
  `THIRD_PARTY.md` before the `.glb` is committed.
- Paid or unclear licences stay out of the commit.
- Real brand badges, grilles copied exactly or logos are removed.

## Status

- The dimensions and sources above were read from the linked pages. The models
  were **not downloaded** in this step, so the geometry column comes from the
  pack descriptions, not from an inspected file.
- `assets/vehicles/raw/` is where the owner puts a raw model. Nothing is in it
  yet except the old sedan, so 8 types cannot be built until the models are
  there or are modelled from primitives.
