# Asset License Log — Aquarium 3D

Every distributable asset in this repository is listed below with its source and
license. Code is MIT (see the root [LICENSE](../LICENSE)); original creative
assets authored for this project are released under **CC BY 4.0**; third-party
assets keep their original license terms.

## Third-party assets

| Asset | Path | Source | License | Notes |
|---|---|---|---|---|
| Ansteys Beach Evening HDRI (2K) | `assets/hdris/ansteys_beach_evening_2k.hdr` | Poly Haven (polyhaven.com) | CC0 | Environment lighting + dome background |
| Cinema Lobby HDRI (4K) | `assets/hdris/cinema_lobby_4k.hdr` | Poly Haven (polyhaven.com), downscaled 8K→4096×2048 in Blender | CC0 | Environment dome background (`shaders/dome.gdshader`) |
| Sand 01 texture set (diff/rough/normal, 2K) | `assets/textures/sand_01_*_2k.jpg` | Poly Haven | CC0 | Substrate bed; caustics added procedurally in `shaders/sand.gdshader` |
| Pebbles texture set (diff/normal, 2K) | `assets/textures/pebbles_*_2k.jpg` | Poly Haven | CC0 | Substrate variation |
| Legacy Iwagumi stone albedo (2K) | `assets/textures/iwagumi_stone_albedo_2k.png` | Adapted in Blender from the Poly Haven pebble diffuse texture above | CC0 source texture; project adaptation CC BY 4.0 | Earlier pebble-derived map; no longer used by the rebuilt aquascape |
| True Ray Tracing addon | `addons/True_Ray_Tracing/` | Community addon (MIT, © starstudio445-max; see `addons/True_Ray_Tracing/LICENSE.txt`) | MIT | Opt-in via `--rt`; degrades to raster path when hardware acceleration structures are unavailable |
| Brushed aluminum / leakage / scratches / metal sheet brush textures (2K, normalized) | `assets/textures/fab/normalized/T_*_2k.png` | Quixel Megascans via Fab (fab.com) — scanned (MKX), resized 8K→2K and color-normalized for this project | Quixel EULA | Glass-grime detail maps for `shaders/glass.gdshader`; raw 8K source zips are git-ignored (exceed GitHub 100 MB file limit; EULA discourages redistributing raw Megascans assets) — re-download from Fab if ever needed |
| Godot Engine 4.8 (dev machine only) | `tools/` (git-ignored) | godotengine.org | MIT | Engine binary; not part of this repository |

## Original project assets (CC BY 4.0)

| Asset | Path | Origin | Notes |
|---|---|---|---|
| Iwagumi slate strata texture set (2K base color, normal, roughness) | `assets/textures/iwagumi_strata_*_2k.png` | Procedurally generated in Blender for this project | Original layered slate detail for the high-poly rock meshes |
| Fish models + textures (cardinal tetra, panda corydoras, platy, guppy, honey gourami) | `assets/fish/` | Generated for this project (AI-assisted), then rigged/animated in-project | Skinned 9-bone rigs, per-species parameters in `species_parameters.json` |
| Duck / lagoon diorama | `Duck3D_AstraLight/` (`Lagoon.glb`, `AquariumDuck.tscn`, `Studio.tscn`) | Generated for this project (AI-assisted) | Duck body with spring-damper buoyancy in `scripts/duck.gd` |
| Proto A Iwagumi tank and aquascape | `assets/models/aquarium_iwagumi_proto_a.glb`; editable source in `assets/models/blender_source/` | Modeled in Blender for this project | Flat glass tank, frame, LED housing, three high-poly layered stones, and dense low carpet planting |
| Bubble particle mesh and shader | `assets/models/aquarium_bubble_particle.tres`, `shaders/bubble.gdshader` | Hand-authored for this project | Small bottom-fed bubble streams with a thin-film rim and surface wake interaction |
| All shaders | `shaders/*.gdshader` | Hand-written for this project | Water, glass, sand, bubbles, duck, dome, VHS |
| All scripts / audio | `scripts/`, `scenes/` | Hand-written for this project | Audio is fully procedural (synthesized WAVs at startup) |

## Policy

- Only freely redistributable sources are vendored. Paid asset packs are not used.
- Third-party assets keep their original license; they are never re-licensed.
- Any new asset must be recorded in this table before it is committed.
