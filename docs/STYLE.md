# Foreverhome: how it looks

**Cosy with teeth.** A bright homestead in daylight; the dark is something that comes to
it. Brighter than 4hex on purpose. Points of reference: Stardew Valley, Terraria, Pokémon
Red/Blue (pixel art; not RimWorld's drawn style).

## Colours (`game/view/palette.gd`: the only place colours are named)

| Role | Colour | Use |
|---|---|---|
| Parchment | `PANEL` #f7ecd0, `BG` #e9d8b0, `PANEL_HI` #e3d0a4 | every panel, sheet and page |
| Dark wood | `BUTTON_BORDER` #7a4a26 | every frame and edge (2 px), the d-pad |
| Honeyed wood | `BUTTON` #e2a95c | buttons (a 4 px lower edge: they stand proud until pressed) |
| Ink | `TEXT` #3a2718, `MUTED` #7d6548 | words |
| Ember | `HEARTH` #c2541a | titles, headings, the pressed button, the accent |
| Leaf | `GOOD` #3e7d2e | things going well |
| **The teeth** | `DANGER` #b0222e | blood red, sparingly: hostiles, wounds, the Flee button, the fight bar's frame. If it isn't a threat, it isn't red |
| Winter | `COLD` #2f6f9f | cold |
| Over the map | `ON_MAP` cream on `OUTLINE`, `ON_MAP_DANGER`, `ON_MAP_GOOD` | names and floating words (`Palette.on_map(c)`) |

## Type (`game/view/ui_theme.gd`)

Jersey (OFL): Jersey 15 for reading, Jersey 25 for buttons and titles (`UI.font(weight)`,
600+ is the heavy cut). It runs small: every size goes through `UI.px(n)` (×1.3), so sizes
in code read as ordinary design sizes (15 body, 13 notes, 18+ titles).

## Shapes

`UI.frame()` is the box: parchment, a 2 px dark-wood border, 4 px corners, a soft drop
shadow, no anti-aliasing. Pixel art is drawn at whole-number scales with nearest filtering.

## Sound (`game/view/sound.gd`, `scripts/make_audio.py`)

Paced like RimWorld: one whole track, then a long quiet with the ambience up, then another.
Day tracks are warm; night ones sparse; one tense track while something hostile is near (the
teeth). Ambience is birdsong by day, crickets by night, a crackle beside a lit fire. Effects
are small and frequent ones are quiet. Music and Effects each switch off in the menu.

## Art

- Title: ansimuz "Country Side" (day, the cosy). Credits: ansimuz "Forest" (dusk, the teeth).
- The land and buildings: Kenney's Roguelike/RPG pack. People: Kenney's Roguelike
  Characters, its companion (soft brown lines, no black: assembled a layer at a time).
  Animals: drawn for the game, a pixel a letter, in the same soft lines (`TileArt.ANIMALS`). One sheet each, so the map is consistent; anything without a tile falls
  back to `tile_art.gd`'s generated look until a tile is chosen.
- Items: 7Soul1's 496 icons, one per item, named by the item's `icon` in its definition
  (a new item is still a JSON edit; without an icon the row is just words).
  Where the pack has nothing fitting (an egg, hay, seed, logs), draw one in its style
  rather than borrow a lookalike: 34 x 34, a dark 1 px outline, light from the top left
  (`tools/make_item_icons.gd` writes `FH_<item>.png`).
- Toasts sit on their own parchment panel: no words straight on the map except the on-map
  colours (names, floaters).
- New art must be CC0 or similarly open, carried in the repo, and credited in CREDITS.md
  and `view/credits_screen.gd`.
