# Credits

Foreverhome is designed and playtested by its designer and built with Claude Code (Anthropic).
The art on the title and credits screens and between the lands, the map's tiles, its people,
some of the item icons, and the typefaces are third-party work under open licences, listed here
and in the game (Menu → Credits). Everything else on screen is drawn by the game's own code.

## Inspired by

- **RimWorld** (Ludeon Studios) and **Dwarf Fortress** (Bay 12 Games): the simulation.
- **Stardew Valley** (ConcernedApe), **Terraria** (Re-Logic) and **Pokémon Red and Blue**
  (Game Freak): the look. No art from any of them is used.
- **Albion Online** (Sandbox Interactive): seed that comes back from a well-tended field.

## Rules

Combat is adapted from **Cairn** by Yochai Gal, licensed under CC-BY-SA 4.0. Any adapted
rules text that is distributed is CC-BY-SA 4.0 with attribution.

## Art

**Luis Zuno (ansimuz) — "Country Side Platform Tiles"** — CC0 (public domain)
<https://opengameart.org/content/country-side-platform-tiles>
- `game/art/title/*.png`, verbatim. The title screen drifts the sky and the pine wood
  and crops the old tree and the meadow's edge from the pack's tileset at load
  (`game/view/title_screen.gd`); the files are untouched.

**Luis Zuno (ansimuz) — "Forest Background"** — CC0 (public domain)
<https://opengameart.org/content/forest-background>
- `game/art/credits/*.png`: its four parallax layers, verbatim, drifting behind the
  rolling credits (`game/view/credits_screen.gd`).

**Luis Zuno (ansimuz) — "Gothicvania Town", "Magic Cliffs Environment", "Mountain at Dusk Background"**
<https://opengameart.org/content/gothicvania-town> — CC0 (public domain)
<https://opengameart.org/content/magic-cliffs-environment> — CC0 on OpenGameArt (the pack's own
licence file says CC-BY 3.0, so it is credited here and in the game either way)
<https://opengameart.org/content/mountain-at-dusk-background> — CC0 (public domain)
- `game/art/lands/*.png` (licence note beside them, `LICENSE-ansimuz.txt`): panned and crossfaded
  on the screen shown while the next land is made or caught up (`game/view/crossing_screen.gd`),
  each with its credit under it. The town and the cliffs are the packs' own preview scenes,
  verbatim; the mountains are the pack's five layers laid into one picture (the sky twice across,
  the second without its moon), nothing redrawn.

**Kenney Vleugels, with Lynn Evers — "Roguelike/RPG pack"** — CC0 (public domain)
<https://opengameart.org/content/roguelikerpg-pack-1700-tiles> · <https://kenney.nl>
- `game/art/tiles/roguelike.png` (the transparent sheet, verbatim; licence text beside
  it): the land, the buildings, the fields (`game/view/tile_art.gd` says which tile is what).
- Since 0.40 the well, and the fittings of the buildings found by exploring (barn doors,
  crates, sacks, staddle stones, the healer's sign, herbs, tools, a smokehouse's hatch, a
  root cellar's stone face, a watchtower's lookout and legs), are original pixel art drawn
  for the game in the pack's manner and colours, a pixel a letter (`tile_art.gd`, `DRAWN`);
  the buildings around them are composed from the pack's tiles. No CC0 well in a matching
  style was found (Kenney's Tiny Town and the OpenGameArt "Tiny 16" well have heavy dark
  outlines, the latter at twice the pixel density), so none is carried.

**Kenney (kenney.nl) — "Roguelike Characters"** — CC0 (public domain)
<https://opengameart.org/content/roguelike-character-pack>
- `game/art/tiles/people.png` (licence beside it, `LICENSE-people.txt`): every person on
  the map since 0.24, put together from its bodies, trousers, shirts and hair
  (`view/tile_art.gd`, `_folk`); the shirt is recoloured to each person's own colour.
  Much of what people wear and hold on the map is cut from the same sheet and recoloured, and the
  rest is original pixel art in its manner (`game/view/gear_art.gd`).

The animals on the map (wolf, deer, boar, rabbit, dog, cat, goat, hen, sheep, cow, and pig) are original pixel art, drawn a pixel a letter
in `game/view/tile_art.gd` (`ANIMALS`). Until 0.26 they, and until 0.24 the people, came from
Clint Bellanger's "Tiny Creatures" (CC0), no longer carried.

**Henrique Lazarini (7Soul1) — "496 pixel art icons for medieval/fantasy RPG"** — CC0 (public domain)
<https://opengameart.org/content/496-pixel-art-icons-for-medievalfantasy-rpg>
- `game/art/icons/*.png` (every file not named `FH_*`): one icon per item, verbatim with
  their original names; each item's definition names its icon (`"icon"` in
  `game/data/items/*.json`). Shown in the pack, storage and trade lists.
- `game/art/icons/FH_dried_mushrooms.png` and `FH_deathcap.png`: the pack's mushroom, recoloured;
  `FH_emberberry.png`: its cherry, recoloured; and `FH_moonberry.png`: its grapes, recoloured.
- `game/art/icons/FH_steel.png`, `FH_steel_axe.png`, and `FH_steel_knife.png`: the pack's iron
  bar, axe, and dagger, their metal recoloured a blue-grey steel by `game/tools/make_item_icons.gd`.

The other `game/art/icons/FH_*.png` (the crops, seeds, foods, tools, clothes, weapons,
staffs, idols, written plans, and the rest the pack has no icon for) are original pixel art
drawn by `game/tools/make_item_icons.gd`.

The pictures beside the sheets' figures and on the buttons (`game/art/stats/FH_stat_*.png`) and
each spell's picture (`game/art/spells/FH_spell_*.png`) are original pixel art drawn by
`game/tools/make_ui_icons.gd`; the d-pad (`game/art/pad/FH_pad_*.png`) by `game/tools/make_dpad.gd`.

The app icon is original pixel art drawn by `game/tools/make_icons.gd`. The name and the icon
are reserved: see TRADEMARKS.md.

### Pictures from the artists' studio

Each stands in place of one of the pictures above.

<!-- artists' pictures: written by a script from game/art/made and makers.json -->

**Foreverhome AI** — CC-BY 4.0, made by AI
<https://foreverhome.pixelinterrupt.nz/>
- `game/art/made/structure/sung_lantern.png`
- `game/art/made/structure/sung_lantern.unlit.png`

<!-- end of artists' pictures -->

## Music and sound

All of it is in `game/audio`, built by `scripts/make_audio.py` from the files linked below
(it downloads them, so the build can be repeated). The script changes only how the files
are delivered: each track is re-encoded as Ogg Vorbis and brought to one loudness, silence
at its head trimmed; the ambience loops are crossfaded end-into-start; the effects are
folded to mono and evened out. `game/view/sound.gd` decides when each plays.

**Alexandr Zhelanov** — CC-BY <https://opengameart.org/users/alexandr-zhelanov>
- "Peaceful Place" — CC-BY 3.0 <https://opengameart.org/content/peaceful-place> → `music/day_peaceful_place.ogg`
- "Path to Lake Land" — CC-BY 3.0 <https://opengameart.org/content/path-to-lake-land> → `day_lake_land`
- "Mystery Forest" — CC-BY 3.0 <https://opengameart.org/content/mystery-forest> → `night_mystery_forest`
- "Dark Forest" — CC-BY 4.0 <https://opengameart.org/content/dark-forest-1> → `danger_dark_forest`
- "FreeEasyRPGSTRATEGYSounds" — CC-BY 4.0 <https://opengameart.org/content/freeeasyrpgstrategysounds>
  → `sfx/*.ogg` (footsteps, clicks, foley, blows, bites, the fanfares; the script lists which is which)

**Matthew Pablo** — CC-BY 3.0 <https://www.matthewpablo.com>
- "Woodland Fantasy" <https://opengameart.org/content/woodland-fantasy> → `day_woodland`
- "Enchanted Festival" <https://opengameart.org/content/enchanted-festival> → `day_festival`
- "Soliloquy" <https://opengameart.org/content/soliloquy> → `night_soliloquy` (and the credits)

**RandomMind** — CC0 <https://opengameart.org/users/randommind>
- "Medieval: The Bard's Tale" — CC0 <https://opengameart.org/content/medieval-the-bards-tale> → `day_bards_tale`
- "Medieval: The Old Tower Inn" — CC0 <https://opengameart.org/content/medieval-the-old-tower-inn> → `day_old_tower_inn`
- "Medieval: Harvest Season" — CC0 <https://opengameart.org/content/medieval-harvest-season> → `day_harvest_season`
- "Medieval: Exploration" — CC0 <https://opengameart.org/content/medieval-exploration> → `day_exploration`
- "Medieval: Minstrel Dance" — CC0 <https://opengameart.org/content/medieval-minstrel-dance> → `day_minstrel_dance`
- "Fantasy: Rising Moon" — CC0 <https://opengameart.org/content/fantasy-rising-moon> → `night_rising_moon`
- "Fantasy: Lament for a Warrior's Soul" — CC0 <https://opengameart.org/content/fantasy-lament-for-a-warriors-soul> → `night_lament`
- "Medieval: Battle" — CC0 <https://opengameart.org/content/medieval-battle> → `danger_medieval_battle`

**cynicmusic** — CC0
- "Town Theme RPG" — CC0 <https://opengameart.org/content/town-theme-rpg> → `title_town_theme`
- "Dark Forest Theme" — CC0 <https://opengameart.org/content/dark-forest-theme> → `danger_forest_theme`

**Tsorthan Grove — "The Winged Forest"** — CC0 <https://opengameart.org/content/the-winged-forest> → `night_winged_forest`

**pauliuw — "The Field Of Dreams"** — CC0 <https://opengameart.org/content/the-field-of-dreams> → `night_field_of_dreams`

**Kistol — "Snowfall"** — CC0 <https://opengameart.org/content/snowfall> → `night_snowfall`

**TinyWorlds — "Forest Ambience"** — CC0 <https://opengameart.org/content/forest-ambience> → `ambience/day.ogg`

**Wolfgang_ — "Crickets Ambient Noise"** — CC0 <https://opengameart.org/content/crickets-ambient-noise-loopable> → `ambience/night.ogg`

**PagDev — "Fireplace Sound loop"** — CC0 <https://opengameart.org/content/fireplace-sound-loop> → `ambience/fire.ogg`

Licence texts: CC-BY 3.0 <https://creativecommons.org/licenses/by/3.0/>, CC-BY 4.0
<https://creativecommons.org/licenses/by/4.0/>.

## Words

The poem that closes the credits is Irish, from the 8th or 9th century, author unknown, with
an English translation adapted from Kuno Meyer's of 1913. Both are in the public domain.

## Typeface

**Jersey 15 and Jersey 25**, © The Soft Type Project Authors (designed by Sarah
Cadigan-Fried) — SIL Open Font License 1.1 (`game/fonts/OFL-jersey15.txt`,
`OFL-jersey25.txt`). <https://github.com/scfried/soft-type-jersey>

**Jacquarda Bastarda 9** (the world map's titles), © 2023 The Soft Type Project Authors
(designed by Sarah Cadigan-Fried) — SIL Open Font License 1.1
(`game/fonts/OFL-jacquardabastarda9.txt`). <https://github.com/scfried/soft-type-jacquarda-bastarda>

## Engine

**Godot Engine**, © the Godot contributors — MIT licence.

> CC0 asks for no credit; it is given because the work deserves it. The repo carries the
> files rather than fetching them, so the APK builds offline.
