# Asset License Log — Aquarium 3D (Milestone 1)

All third-party assets are free-license (CC0 unless noted). Nothing from paid asset
packs has been copied or duplicated. Every entry lists source + license so future
milestones can audit redistribution.

| Asset | Path | Source | License | Notes |
|---|---|---|---|---|
| Ansteys Beach Evening HDRI (2K) | `assets/hdris/ansteys_beach_evening_2k.hdr` | Poly Haven (polyhaven.com) | CC0 | Environment lighting + dome background |
| Sand 01 texture set (diff/rough/normal, 2K) | `assets/textures/sand_01_*_2k.jpg` | Poly Haven | CC0 | Substrate bed; caustics added procedurally in `shaders/sand.gdshader` |
| Pebbles texture set (diff/normal, 2K) | `assets/textures/pebbles_*_2k.jpg` | Poly Haven | CC0 | Reserved for Milestone 2 substrate variation |
| Namaqualand Boulder 02 (glTF+bin+textures) | `assets/models/namaqualand_boulder_02/` | Poly Haven (photogrammetry scan) | CC0 | Tank decor rock |
| Namaqualand Rocks 01 (glTF+bin+textures) | `assets/models/namaqualand_rocks_01/` | Poly Haven (photogrammetry scan) | CC0 | Tank decor rocks |
| Pachira Aquatica 01 (glTF+bin+textures) | `assets/models/pachira_aquatica_01/` | Poly Haven (photogrammetry scan) | CC0 | Used as aquatic plant stand-in; sway shader planned for Milestone 2 |
| Fish geometry + skin | `scripts/fish_mesh.gd`, `shaders/fish.gdshader` | Original work (this project) | Proprietary to project | Procedural lofted body + fins; fully procedural PBR-style shading; no downloaded fish models used |
| Water / glass / sand / dome shaders | `shaders/*.gdshader` | Original work (this project) | Proprietary to project | Hand-written Godot 4 spatial shaders |
| Godot Engine 4.8 stable (portable) | `tools/godot/` | godotengine.org | MIT | Engine binary, not shipped with the project content |

## Policy
- Only CC0 / free-license sources were downloaded. Paid packs (e.g. premium
  Sketchfab items, Asset Store packs) were **not** copied or imitated asset-by-asset.
- If a future milestone adds CC-BY assets, record attribution here and in-game credits.
- Fish are original procedural geometry; improving them (anatomy, animation) is
  unrestricted since we authored them.