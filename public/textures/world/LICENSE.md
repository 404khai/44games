# Surface texture credits

These locally bundled maps are derived from Poly Haven's 1K photographic diffuse
and displacement scans, converted to WebP. Ground and rock color maps pack the
displacement in their alpha channel to avoid redundant shader texture reads.
All source assets are **CC0 1.0**:
https://creativecommons.org/publicdomain/zero/1.0/

Poly Haven confirms redistribution and commercial use are allowed:
https://polyhaven.com/license

| Local prefix | Source | Artist |
| --- | --- | --- |
| sand | https://polyhaven.com/a/sand_01 | Rob Tuytel |
| sandstone | https://polyhaven.com/a/sandstone_cracks | Rob Tuytel |
| grass | https://polyhaven.com/a/aerial_grass_rock | Rob Tuytel |
| trail | https://polyhaven.com/a/rocky_trail | Amal Kumar |
| bark | https://polyhaven.com/a/bark_brown_02 | Rob Tuytel |
| rock | https://polyhaven.com/a/rock_boulder_dry | Dimitrios Savva (photography), Rico Cilliers (processing) |
| grass-atlas | https://polyhaven.com/a/grass_medium_01 | Rob Tuytel (photography), Rico Cilliers (modeling) |
| bush / bush-atlas | https://polyhaven.com/a/searsia_lucida | James Ray Cock (modeling), Jenelle van Heerden (photography) |
| leaf / tree-atlas | https://polyhaven.com/a/tree_small_02 | Rico Cilliers |
| rock-face | https://polyhaven.com/a/rock_face_01 | Dario Barresi |

Foliage atlases are four transparent, CPU-rendered views of the original scanned
models, cropped and packed into 2×2 WebP sheets. Tree leaves are recolored gold.
The matching local GLBs are normalized and decimated derivatives of these CC0
models; they contain geometry only and reuse these local textures. Close meshes
and distant atlas instances are independently budgeted for each quality setting.
The weathered cliff uses the original scan's albedo and tangent-space normal map,
with separate 4,000- and 800-triangle geometry derivatives for High and Performance.

The game loads these files from its own origin, not from Poly Haven's API or CDN.
