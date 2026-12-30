# World save and export format

One world per phone, forever. The save is a single JSON document; an export is the same
document plus the definitions. `scripts/analyse_export.py` reads both.

## Files on the phone (user://world/)

| File | Role |
|---|---|
| world.json | the world |
| world.json.tmp | a save in progress |
| world.prev.json | the save before; read only if world.json is damaged |
| backups/before-import-*.json | the world as it was before each import |
| backups/replaced-*/ | the files of the world an import replaced |
| import.new/, import.old/ | an import under way; found at start-up, it is undone |
| wiped/<time>/ | worlds moved aside by "Wipe world" (debug builds only) |
| ../exports/*.json | a copy of each export (also written to the Download folder) |

**Writing:** the new document goes to world.json.tmp and is flushed; world.json is
renamed to world.prev.json; the tmp file is renamed to world.json. Renames are atomic,
so a kill at any instant leaves at least one complete file.

**Loading:** read every file present, skip any that fail to parse, and take the one with
the highest `save_seq`. If files exist but none can be read, the game stops with the
reason and writes nothing: it never founds a new world over a damaged one. A world from
a newer version of the game is refused, never overwritten.

**Forward-only:** the player is never offered an older save. Import is the one exception
(honour system, design 4.11): the current world is backed up first, and the imported
world is saved with a `save_seq` above the old one so it wins on the next load.

## The document

```json
{
  "format": "foreverhome-world",
  "format_version": 6,
  "game_version": "0.6.0",
  "save_seq": 18234,
  "saved_at_utc": "2026-11-09T09:12:44Z",
  "data_fingerprint": "sha256 of the definitions it was saved with",
  "founded_utc": "2026-11-09T08:00:00Z",
  "seed": "1234567",
  "rng_state": "-1966449618399012673",
  "clock": { "game_seconds": 1234567 },
  "next_id": 412,
  "pc": 2,
  "homestead": 9,
  "map": { "id": "slice_region", "tile_changes": [] },
  "weather": { "day": 4, "offset": -1.2 },
  "structures": [ { "id": 1, "type": "hut", "pos": [46, 124], "storage": [ { "item": "roots", "qty": 5, "spoil": 10.0 } ] },
                  { "id": 2, "type": "campfire", "pos": [51, 127], "fuel": 3.5 },
                  { "id": 27, "type": "field", "pos": [50, 133],
                    "crop": { "id": "barley", "sown": 1209600, "progress": 7.5, "tended": 1468800, "neglect": 1, "failed": "" } } ],
  "plans": [ { "id": 40, "type": "drying_rack", "pos": [50, 134], "delivered": { "poles": 4 }, "labour": 0.0 } ],
  "depleted": [ [61, 112, "forage_berries", 1123200] ],
  "entities": [ { "id": 10, "kind": "person", "name": "Wren", "persistent": true, "born": -88106400,
                  "pos": [77, 126], "needs": { "food": 72.4 }, "skills": {}, "attributes": { "strength": 10 },
                  "modifiers": [], "inventory": [ { "item": "berries", "qty": 6, "spoil": 4.5 } ],
                  "action": { "type": "walk", "path": [[78, 126], [79, 125]], "progress": 27 },
                  "health": 100.0, "alive": true, "died": 0, "cause": "",
                  "hp": 4, "hp_max": 6, "wounds": 2, "injuries": [ { "id": "deep_cut", "since": 1230000, "treated": false } ],
                  "stance": { "intent": "defensive", "method": "melee" }, "animal": "", "hostile": false,
                  "combat": { "engaged_by": [41], "move": 10, "next": 1234570, "side_start": 1, "target": 41 } },
                { "id": 41, "kind": "animal", "name": "Wolf", "persistent": false, "animal": "wolf", "hostile": true,
                  "hp": 0, "hp_max": 6, "attributes": { "strength": 9, "dexterity": 12, "willpower": 10 }, "needs": { "food": 31.5 },
                  "combat": { "engaged_by": [10], "move": 0, "next": 1234570, "target": 10 } } ],
  "opinions": [ [2, 7, 45.0] ],
  "bonds": [ { "id": 3, "type": "home", "a": 2, "b": 1, "since": 21600, "state": {} } ],
  "events": [ { "t": 21600, "kind": "founded", "who": [2, 1], "data": { "name": "the homestead" } } ],
  "homestead_history": [],
  "obituaries": []
}
```

A field's crop (Slice 4) rides on its structure as `crop` with no format change: `id` (a
crop definition, resolved through the aliases on load; unknown means a bare field and a
problem reported), `sown` and `tended` (game seconds), `progress` (days, a float in halves),
`neglect` (days), `failed` (`""`, `"frost"` or `"rotted"`). `sim/systems/farming.gd` owns it.

An export adds `"exported_at_utc"` and `"definitions"` (every loaded definition, by kind,
plus config and aliases), so an export is a complete record of what was played.

### Conventions

- **Time** is integer game seconds since day 0, 00:00 (`game/sim/core/clock.gd`).
  `born` is negative for anyone born before the world began.
- **Ids** are integers from one counter (`next_id`) shared by every kind of thing and
  never reused.
- **Collections are arrays sorted by id**, so the file is stable and iteration order
  can't change how the world plays.
- **Floats are rounded to 9 decimal places** in the live world and again on load, because
  Godot's text-to-float parsing isn't exact; both copies then hold the same numbers, so a
  loaded world continues bit for bit.
- **`seed` and `rng_state` are strings**: 64-bit integers don't survive JSON's doubles.
- **Opinions are sparse**: `[from, to, value]` only for pairs that have interacted.
- **Events are structured**, not text: `{t, kind, who: [ids], data}`. The words are made
  when shown (`game/view/event_text.gd`), so wording can change without rewriting history.
- **Definitions are referenced by id.** Tuning the data changes existing worlds, which is
  the point while tuning. Renamed ids resolve through `data/aliases.json`; ids that no
  longer exist are dropped on load and reported in a `data_changed` event.

### Versions

| Format | Game | Change |
|---|---|---|
| 1 | 0.1.x (M0) | first format |
| 2 | 0.2.0 (M1) | `map`, `structures`, each entity's `action` (a walk in progress: the route and the seconds into the current step). v1 worlds are moved onto the slice map: structures laid out, people placed at the spawn |
| 15 | 0.56.0 | `map.made` (optional): a map made from the world's seed (`sim/systems/mapgen.gd`), kept whole so a later build never moves its tiles: `{v, seed, size: [w, h], terrain: "z1:<bytes>:<base64 of the rows, deflated>", meta: {...}}`, `meta` being map.json's `map` (places, structures, cast, stores, livestock, gates, passers_by); `map.id` is then `made1_<seed>`. A world on the hand-made map (`slice_region`, 384 x 320) moves to `grown_region`, that map grown to 768 x 640 round it (every tile, place and id as they were; the new villages arrive on load). The land's book (the homestead entity's `ai.land`) keys a square row x 4096 + column (it was row x 24, the old map's squares across): the step rewrites an older world's keys. v14 worlds: no `made` |
| 14 (0.53, no change of format) | 0.53.0 | Optional top-level `paths` (systems/paths.gd): `{laid: {path kind: [x, y, x, y, ...]}, foot: [x, y, tenths, ...]}`, the paths laid or worn on the ground and the footfall wearing it, whole numbers, in tile order; left out when both are empty. A person may carry `ai.pave` (the kind they lay as they walk). Older worlds: no paths, no footfall |
| 14 (0.49, no change of format) | 0.49.0 | A person's or kept animal's `tier` may be 3 (far, a day at a time: systems/tier3.gd), with `t2.t3` the game second its time has been lived to; a place entity's `ai.t3` is `{day, taken: {process: items}, fresh: {item: n}}`, the household's day so far. Whole numbers only. Older worlds go to tier 3 on their first minutes |
| 14 | (the peoples) | Each person: `people`, an id in data/peoples (other entities: `""`); a pending child (`pending[]`) carries `people` too; a far place (`far.places[]`) may carry `folk`, its own people's id, drawn from the world's RNG on its first day after founding or after loading an older world. A person's people's need rates are `modifiers` entries with source `people:<id>`, rewritten on load to match the data. v13 worlds: every person and pending child is `human`; an unknown people loads as the default and is reported |
| 13 | 0.30.0 | A stack of made gear may carry a grade, `q` (1 good, 2 fine; absent = plain), in packs and stores (`systems/quality.gd`, `systems/inventory.gd`); a kept animal's `ai.cared` is when it was last cared for (`systems/livestock.gd`). Older worlds have neither, which already means plain and never cared for: the step rewrites nothing |
| 12 | 0.16.0 (Slice 7) | `far`: the wider world beyond the map, free-form (`systems/far.gd` owns its shape: far settlements with their stores and troubles, travellers on the road). v11 worlds come through with `{}` and the far world is founded on its first day |
| 11 | 0.11.0 (Slice 5) | Each entity: `conditions` (sicknesses, `[{id, since, stage, treated}]`, systems/disease.gd) and `owner` (an animal's keeper: the place entity's id, -1 when wild: livestock, systems/livestock.gd). v10 worlds come through well and with every animal wild. Livestock (no format change): a kept animal is `persistent` with `owner` set, in tier 1 or 2 (`t2.penned` while away); its `ai` carries `yielded_day` (the day it last gave its product) and `starving_since` (game time its food ran out, while it has); a work `action` may carry `target` (the animal it's for). Event kinds `livestock_came`, `born_animal`, `strayed`, `livestock_killed`, `livestock_starved` (all `{animal, place}`; history when the place is the player's), `bought_animal` (`{animal, from, price}`), `slaughtered` (`{animal, drops, place}`), `fed_animal` (`{animal, process}`); `died`'s cause `hunger` or `slaughtered` on an animal. A world saved before the map had a place's pen gains the pen (where nothing stands) and its animals on load (`Livestock.populate_map`), once, as v10 worlds gained the hermitage; a pen spot built over since means no pen and no herd for that world |
| 10 | 0.10.0 (Slice 4, magic) | Each entity: `spells` (ids known, sorted), `keep_until` (a keep spell holds the pack until this game time; 0 when none), `glow` (`{spell, until}` while a warmth spell is on them, else `{}`). A learned spell's lasting price is an entry in the existing `modifiers` (`{need, rate_mult, source: "spell:<id>"}`); a spell lesson's hours are `learning["spell:<id>"]`. Event kinds `learned_spell` (history), `cast` (`{spell, kind, target, need, drain}`); `attacked` gains `spell` for a bolt; `treated` gains `spell` when a mend did it. v9 worlds come through knowing no spells; a place the map gained since the save (the hermitage, with its hut, store and Maud) is placed on load (`World.populate_new_places`), once, as the map's people were for v4 worlds |
| 9 | 0.9.0 (Slice 3, combat) | Each entity: `hp`, `hp_max` (Cairn HP), `wounds` (Strength lost to wounds; `attributes.strength + wounds` is its max), `injuries` `[{id, since, treated}]`, `stance` `{intent, method}`, `animal` (definition id for kind `animal`), `hostile`, `combat` (the fight it's in: `target`, `engaged_by`, `next`, `move`, `side_start`, `morale_checked`, `bled`, `panic`, `was`, `flight`, `hold`, `fought`; `{}` when not). Animals are ephemeral entities (`persistent` false). Event kinds `engaged`, `attacked`, `killed`, `subdued`, `injured`, `treated`, `injury_healed`, `morale_broke`, `fled`, `fight_over`, `ally_joined`, `hunted`, `animals_came`, `recovered`; `woke` gains reason `fight`; `died` and the obituaries gain cause `wounds`. v8 worlds come through whole at 6 HP, unhurt, defensive and hand to hand |
| 8 | 0.8.0 (Slice 2) | `pending`: offspring raised away, `[{name, born, parents, home, arrive}]`. A `parent` bond type (data) |
| 7 | 0.8.0 (Slice 2) | `lineage`: the characters the player has been, `[{id, from, until}]` (`until` -1 for the current one). Older worlds get a one-entry lineage |
| 6 | 0.6.0 (M5) | People's `tier` (1 bubble, 2 settlement) and `t2` (activity, spot, work hours); world `ledger` (item -> how many should exist) and `passer`. Event kinds `left_place`, `passing_through`, `passed_on`, `settled`. v5 worlds start everyone in the bubble and count their ledger from what exists |
| 5 | 0.5.0 (M4) | People: `in_break`, `break_state`, `moodlets`, `learning`, `ai` (goal, promises, think times), `bed`, `colour`, `offers_work`; world `place_ids` and `people_placed`. Actions `chat` and `teach`. v4 worlds gain the map's people and places on load |
| 4 | 0.4.0 (M3) | Stacks carry `spoil` (hours of spoiling) instead of `made`; fires have `fuel`, stores `storage`; `plans` and `depleted`; `action` can be `work` or `build`. v3 worlds get fresh food, lit fires (the starting fuel) and empty stores |
| 3 | 0.3.0 (M2) | `weather` (today's swing), and each entity's `health`, `alive`, `died`, `cause`; `action` can also be `{"type": "sleep", "since", "forced"}`. v2 worlds load healthy with average weather |

## Changing the format

The homestead is forever, so no format change may orphan a world:

1. bump `LATEST` in `game/sim/save/migrate.gd` and add the step from the previous version;
2. generate a fixture with `tools/sim_run.gd` and add it as `fixtures/saves/vN_*.json`;
3. `tests/test_save.py` loads every fixture and fails if a version has none.
