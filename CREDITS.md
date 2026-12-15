# CREDITS — 003 Outpost Assault

## Third-party assets

All pre-existing art, music and sound assets are licensed under the
Creative Commons Attribution 4.0 International license (CC BY 4.0).

- Full license: https://creativecommons.org/licenses/by/4.0/legalcode
- More information: https://creativecommons.org/licenses/by/4.0/
- Upstream project: Quiver's *Outpost Assault* (MIT), mobile adaptation by
  cykbot12 (cykgames 003). See `LICENSE_ASSETS.txt` at repo root.

## W5 polish additions (2026-12-15)

No third-party assets were added by the W5 polish pass. All new visual
elements are **procedurally generated at runtime** by
`scenes/maps/fx/ambient_fx.gd` (no external files, no license obligations):

| Asset | Size | Generation |
|-------|------|------------|
| Parallax cloud haze | 256x256 px | `cloud_texture()`, seeded RNG, soft radial blobs |
| Ambient particle dot | 32x32 px | `dot_texture()`, radial alpha falloff |
| Point-light sprite | 128x128 px | `light_texture()`, radial falloff |

All generated textures are <=512 px, cached in static vars (created once,
never per frame). New maps `map_dunes.tscn` / `map_grove.tscn` reuse the
existing CC BY 4.0 tileset (`scenes/maps/assets/tilesets/field.tres`) with
different layouts, decor sets, water placement, spawn patterns and enemy
mixes; they are regenerated deterministically by `tools/gen_maps.py`.