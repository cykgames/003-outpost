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

## BGM + game-over SFX (audio-replacement pass, 2026-12-19)

The game previously had **no audio at all**. This pass adds one menu track
plus one track per map (field / dunes / grove), selected automatically from
the current scene path (`assets/scripts/music.gd`, A/B crossfade on
`scene_changed`), and a one-shot game-over sting. All tracks trimmed to
45 s, mono, 32 kbps OGG. Downloaded 2026-12-19; source pages and licenses
verified per track:

| File | Track | Source page | License |
|---|---|---|---|
| `assets/audio/bgm/menu.ogg` | Determination | https://opengameart.org/content/determination | CC0 1.0 |
| `assets/audio/bgm/field.ogg` | Action Theme Song | https://opengameart.org/content/action-theme-song | CC0 1.0 |
| `assets/audio/bgm/dunes.ogg` | Covert Operations | https://opengameart.org/content/covert-operations | CC0 1.0 |
| `assets/audio/bgm/grove.ogg` | Lost in the Meadows | https://opengameart.org/content/lost-in-the-meadows | OGA-BY 3.0 |
| `assets/audio/game_over.ogg` | lowDown (Digital Audio) | https://kenney.nl/assets/digital-audio | CC0 1.0 |

OGA-BY 3.0 requires attribution — this table is that attribution.
CC0 = public domain dedication, credited as good practice.