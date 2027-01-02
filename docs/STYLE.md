# Foreverhome: how it looks

**Cosy with teeth.** A bright village in daylight; the dark is something that comes to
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

## Sheets (designer, 2026-12-28)

The hand is at the bottom of the screen. Every new or redone sheet:

- **Is one of two sizes** (1.5): full, up to the top bar, for tabs, long lists, and anything to read; or half
  the screen, for a quick choice (are you sure, how many, a name, Equip). Both stand on the bottom of the
  screen, so the buttons and Close are always in the same place. Every sheet is full unless it calls
  `half()` after `open()`; a half one whose words don't fit when it opens is a full one instead. Cards that
  come up by themselves (`centre_card()`) are not sheets, and are as tall as their words.
- **Shows a picture and a number rather than words** wherever those can say it (designer, 2026-12-31: "a
  picture speaks a thousand words"): a skill is its picture and level, a cost its item and count. The same
  picture means the same thing on every sheet, and a long press says what it is.
- **Keeps one height** while it is open. A sheet that keeps resizing is worse than one with spare room.
- **Reading starts at the top**: the name, the picture, the facts, and the words.
- **Buttons sit at the bottom**, above Close, when there are only a few. Mostly, not always: a long
  list of rows, each with its own button, still runs from the top.
- **Spare room falls between the two**, never at the top. `Sheet.fit()` does both of these by itself for a
  sheet with six or fewer things to press, no sections, and no folds; `game/tools/ui_layout150_check.gd`
  opens every sheet and measures it. A new sheet gets a line in its table.
- **What can't be done is folded last**, under everything else (designer, 1.3.1).
- **A tab opens at its top**, however far the last one was scrolled.
- **Notifications wait behind an open sheet** and show when it closes (designer, 2026-12-28), but for the
  urgent (about to collapse or die, under attack) and the answer to a tap in that sheet. A card that
  comes up by itself (a lesson offer, a request) sits over a notification already up and leaves it where it is.
- **A fight starting closes the sheet.** One opened during the fight stays.
- **A line stands over pinned rows** (1.3.2): anything pinned under the list (`foot()`) has a clear rule
  above it, so what scrolls and what stays are told apart.
- **A picture at a button's left stands as far in as the main menu's** (designer, 1.6): `UI.ICON_IN`, 16 px
  from the button's edge, on tabs, rows, and big buttons alike. Only a bar of tabs too tight for its words
  brings them nearer the edge.
- **What is only read is not a button** (1.3.2): a picture, a name, figures, and words (`reading()`).
  A greyed button is for what could be done and can't be yet.
- **A button does something; a row that opens a page looks like one** (designer, 2027-01-01: "Don't make them
  buttons unless clicking them does an action"): wood for an action, pale with a › for a page (`nav()`, or
  `"nav": true` on a `compact` row). `tests/test_pages_look.py` holds every row to it.
- **A page opened from a sheet goes back by the button in Close's place** (`back_to()`), never by a
  row at the top.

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
- **Light on the map says what is being done** (1.6 smelter, 1.7 the rest): a fire only kept in is a low ember
  glow after dark; worked at, it is bright by day too and lights the ground before it. Each has its own look: a
  smelter's embers or flames, a forge blown nearly white with sparks flying, a cooking fire's tall flames, a
  hut's gold windows and thicker smoke, a shrine's candles (one for each who prays) in its god's colour. It is
  read from what the simulation has somebody doing, never made up. Keep them few: a new one needs something
  new to say.
- **Ground differs a little from tile to tile**, by where the tile is and never by chance: the cobbles, the earth
  of roads, paths, and village ground, fields, and bridges. Small things only (a pebble, a sunken stone, a grey
  plank), so that tiles still meet.
- Items: 7Soul1's 496 icons, one per item, named by the item's `icon` in its definition
  (a new item is still a JSON edit; without an icon the row is just words).
  Where the pack has nothing fitting (an egg, hay, seed, logs), draw one in its style
  rather than borrow a lookalike: 34 x 34, a dark 1 px outline, light from the top left
  (`tools/make_item_icons.gd` writes `FH_<item>.png`).
- Toasts sit on their own parchment panel: no words straight on the map except the on-map
  colours (names, floaters).
- New art must be CC0 or similarly open, carried in the repo, and credited in CREDITS.md
  and `view/credits_screen.gd`.
