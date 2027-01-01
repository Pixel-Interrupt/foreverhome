# Definition data format

Everything the world is made of lives in `game/data/` as JSON. Adding content means
editing these files, with no code change. The game validates all of it at start-up and
refuses to run on bad data, listing every problem. Check it without the phone:

```bash
godot --headless --path game --script res://tools/check_data.gd [-- --data /abs/dir]
```

The authority is `game/sim/defs/schema.gd` (shapes) and `game/sim/defs/vocab.gd` (words).

## Files

```
data/<kind>/*.json     {"schema": 1, "<kind>": [ definition, ... ]}
data/config/*.json     {"schema": 1, "<section>": { ... }, ...}
data/aliases.json      optional: {"schema": 1, "aliases": {"items": {"old_id": "new_id"}}}
```

Kinds: `needs`, `bonds`, `items`, `processes`, `structures`, `skills`, `terrain`, `intents`,
`methods`, `injuries`, `animals`, `spells`, `crops`.
A kind's folder can hold any number of files; they are merged, so a new food can be a
new file. Every definition has an `id` (lower_snake_case, unique within its kind), a
`label`, and an optional `notes` (JSON has no comments, so notes go there).

Validation catches: unknown keys (typos), words outside the vocabulary, references to
definitions that don't exist, duplicate ids, out-of-range values, stages out of order,
bonds whose roles don't match, tags nobody declares, and reused map characters.

## The vocabulary (code; adding a word means writing code)

| List | Words |
|---|---|
| Properties | nutrition, hydration, insulation, weatherproofing, comfort, security, fuel |
| Need drivers | constant, awake, exposure, from_bonds |
| Stage effects | mood (-100..0), capacity (0..1 multiplier), kills_after_hours, forced_sleep |
| Actions | defend_from_aggressor, pay_wage, provide_food, work_assigned_task, assign_task, help_with_task, teach_skill, ask_time_off |
| Place provides | shelter_access, belonging, succession_eligibility |
| Bond conditions | opinion_below, obligation_broken_count |
| Entity kinds | person, animal, group, place |
| Attributes | strength, dexterity, willpower |
| Seasons | spring, summer, autumn, winter |
| Process kinds | gather, craft |
| Targeting (stances) | most_dangerous, most_vulnerable, approaching, threat_to_ally, weakest, none |
| Injury effects | capacity (0..1 multiplier), walk (0..1), ranged (0..1), attribute ({strength\|dexterity\|willpower: delta}) |
| Disease effects | capacity (0..1), mood (-100..0), kills_after_days |
| Weapon kinds | melee, ranged, magic (no item's kind: a method needing it fights with the best bolt spell known) |
| Spell effects | bolt {damage}, warmth {c, hours}, mend {hp}, keep {hours} |
| Spell kinds | combat (a bolt, thrown in a fight), utility (cast from the Do sheet) |
| Crop work (processes) | `plants: <crop>` (sowing), `crop_work`: tend, harvest |
| Animal work (processes) | `animal_work: {animal, work}`, work: yield (the kind's product), feed (the inputs fill one), slaughter (its drops) |

Terrain `tags` aren't vocabulary (processes find tiles by them), but the placeholder art
draws a motif for `forest`, `berries`, `reeds` and `water`.

## needs

A need is a level from 0 to 100 (100 = fully met). `change` picks a driver:

| Driver | Fields | Meaning |
|---|---|---|
| constant | empty_after_hours | falls steadily from full to empty in that time |
| awake | empty_after_hours, sleep_restores_per_hour, boosted_by? | falls while awake, refills while asleep (faster with that property, e.g. a bed's comfort) |
| exposure | comfortable_c, loss_per_degree_hour, recover_per_hour, degrees_per_insulation | falls by how far the felt temperature is below comfortable; insulation (clothes, walls) raises the felt temperature |
| from_bonds | opinion_at_least, per_bond, per_place_bond, per_home, per_housemate, approach_per_hour | moves toward what the character's bonds provide |

`stages` go from mild to severe, each `at_or_below` a lower level, with `effects`.
`satisfied_by` names the property that refills it (food is satisfied by nutrition).
`ai_weight` and `break_weight` set how hard the need pulls on decisions and on mental breaks.
`died_of` is the phrase for obituaries ("thirst"). `boost_per_point` (awake driver) is how
much each point of `boosted_by` where you sleep speeds recovery (a hut's comfort 4 at
0.05 = 20% faster).

How the stages act: the screen shows each need's current stage; mood is
`person.base_mood` plus every current stage's `mood`; capacity (walking and, from M3,
work speed) is the lowest current `capacity`; each stage with `kills_after_hours` drains
health (0..100) at 100 / that many hours, and at 0 the person dies. A `forced_sleep` stage
makes them collapse asleep where they stand.

```json
{ "id": "food", "label": "Food", "tier": 1,
  "change": { "driver": "constant", "empty_after_hours": 192 },
  "satisfied_by": "nutrition",
  "stages": [
    { "id": "hungry",   "at_or_below": 87.5, "effects": { "mood": -6 } },
    { "id": "weak",     "at_or_below": 50,   "effects": { "mood": -12, "capacity": 0.7 } },
    { "id": "starving", "at_or_below": 0,    "effects": { "mood": -20, "capacity": 0.5, "kills_after_hours": 192 } } ],
  "ai_weight": 1.0, "break_weight": 1.0 }
```

Units: nutrition and hydration are need levels (one day of food is 12.5).

## bonds

`between` names the two kinds of entity; `roles` has two roles in the same order (one
for a symmetric bond, used at both ends). A role has `obligations` (actions it owes,
optionally `every_days`) and `requests` (actions it can ask for). A place's role has
`provides` instead, because places have no agency; so does a group's side of a
person–group bond (Slice 6), because a group acts only through its leader.
`on_broken_obligation` sets opinion changes for the wronged side, the side that failed and
witnesses. `breaks_when` lists conditions that end the bond.

## groups (data/groups/, Slice 6; design 4.6)

A kind of group: `succession` (`chosen`, `strongest` or `hereditary`: who leads when the
leader dies or is overthrown), `leader: {bond}` and `member: {bond}` (the bond types its
leader and members hold to the group entity, each `between ["person", "group"]`; the
obligations are on those bonds, and what membership gives is the bond's group-side
`provides`), `decisions` (what its leader decides: `raid`, `move_camp`, `disband` by a band's
AI; 0.79: the company's by-hand `assign`, `summon`, `expel`, `invite` went with the companies), `camp` (lives at a lean-to in
the wild and forms on its own from people starved out of a settlement; such a kind needs
`names`), and `names`. A group is an entity of kind `group` in the save, with its kind in
`ai.type` and its leader in `ai.leader`; `sim/systems/groups.gd` has the rest.

## items

`weight`, optional `stack` (max per stack), `tags`, `properties` (from the vocabulary),
`spoilage: {fresh_for_hours, rots_into?}`. Storage and conditions change how fast things
spoil (M3). `icon` names a file in `game/art/icons` (optional; the lists draw it). Gear (Slice 3): `weapon: {kind, damage, range}` (damage is dice, `"d6"`,
`"2d6"`; the best carried of a kind is the one used; unarmed is melee d4) and `armour`
on clothing (the best single piece worn is taken off every hit, Cairn-style).

## processes

`kind` (gather | craft), `skill`, `labour_minutes`, `inputs` and `outputs`
(`[{item, qty}]`), `requires: {terrain_tag?, station?, season?, tool?, taught?}`,
`depletes_source: {regrows_after_days}` for gathering that uses up the spot.
A station is a tag that a structure declares in `station_tags` (a campfire is a `fire`).
`tool` is an item the worker must carry (felling timber wants an `axe`); `taught: true`
(Slice 6) refuses anyone who hasn't been taught the process's skill, when that skill is
taught-gated (smelting and forging want `smithing`): the Do sheet says so.
Farming (Slice 4): a process with `plants: <crop id>` sows that crop in the `field` beside
the worker when it finishes (its inputs are the crop's seed; refused while a live crop
stands; the sowing season is this process's `requires.season`); `crop_work: "tend"` resets
the crop's tending clock (or clears a dead crop), `crop_work: "harvest"` needs the crop
ripe and brings in the crop's `yields` by skill. These three may have empty `outputs`, and
must require the `field` station.
Livestock (Slice 5): a process with `animal_work: {animal: <kind>, work}` acts on the kept
animals of that kind within reach of the worker (next to them, or in a pen they stand in or
beside; only their own place's). `work: "yield"` takes today's product (the kind's
`livestock.product`, by skill) from every fed animal that hasn't given yet; `"feed"` takes
the process's `inputs` and fills the hungriest (or the one tapped); `"slaughter"` kills one
for its `drops`. Yield and slaughter may have empty `outputs` (the animal is what's made).
No station is needed: the animal is the station.

## structures

`footprint: [w, h]`, `capacity`, `build: {inputs, labour_hours, skill?}`, `properties`,
`storage: {slots, spoilage_mult?}`, `station_tags`, `burns: {fuel_per_hour, warmth_c}`.
A structure with the `field` station tag holds one crop at a time (see crops); the crop's
state lives on the structure in the save (`crop`), not in the definition. A structure with
the `pen` station tag (and `security`) is where kept animals stay: they wander its tiles,
never stray from it, and wolves don't go in (Slice 5).

## crops

What grows in a field (Slice 4, `sim/systems/farming.gd`): `seed` (the item the sow
process takes), `grow_days` (days of full growth to ripe; a day the crop went untended
past `needs_tending_every_days` counts half and adds a day of neglect, which cuts the
harvest by up to half), `yields` (`[{item, qty}]` at yield 1.0, times the farming skill
yield), `frost_below_c` (a day whose coldest hour is below this kills it), `rots_after_days`
(a ripe crop left standing this long rots). Sowing seasons are on the sow process.

## skills

`attribute`, `taught_gated`, and `teaching_hours_to_unlock` (required when taught-gated).
Combat uses `melee` and `ranged` (skill/4 added to damage); `medicine` treats injuries;
`hunting` is the gathering skill for snaring small game (big game is combat).

## intents and methods (data/stances/)

A stance is an Intent × a Method (design 4.8). Intent: `target` (a targeting word),
`risk` (0..1: how far it closes in), `retreat_below_hp` (0..1 of max HP; 1 = flee at
once), `nonlethal`. Method: `range`, `needs_weapon_kind`, `fallback` (another method's id
or ""): without the gear for the method, the fallback is used.

## formations (data/formations/, 0.67)

How a side stands about its leader in a fight, built on stances (systems/formations.gd). `places`
maps a role (vocab `FORMATION_ROLES`: guard, attack, caster, ranged, weak; a fighter's role comes
from their stance) to `{row, spread, engage?, with_front?, drives?, fall_back? {within, row}}`: row
0 is the front, + ahead, - behind; `spread` (vocab `FORMATION_SPREADS`) lays the role's places out
along the row; a foe within `engage` tiles and they fight by their stance; `with_front`: once a foe
is at the front; `drives`: the wedge's point, at the other side's leader; `fall_back`: a foe within
`within` and their place is `row` instead. `anchor` (vocab `FORMATION_ANCHORS`: leader, point);
`wall`: the front at a palisade between them and the foe; `line` (0.79): holding their places is
holding the line (said as each first holds). `places` {} is Loose (as everyone fought before
formations). 0.79: the attack role holds its place only until a foe is near the side or nobody
comes; then it goes in (not behind a palisade); a `drives` point's frame goes in as one.

## spells (data/spells/, slice 4; design 4.2.2)

`kind` (combat | utility), `effect` (`{type, ...}` from the spell-effects vocabulary:
`bolt {damage}` dice, `warmth {c, hours}`, `mend {hp}`, `keep {hours}`), `range` (tiles; 0 =
the caster alone), `learn_cost: {need, rate_mult}` (knowing the spell, that need runs down
this much faster for good: an entry in the person's `modifiers`), `cast_cost: {need, drain}`
(taken off the need at once, every cast and every bolt; nothing stops a caster paying past
the weak stage, a collapse or a death, except that neighbours stop at the weak stage). A
bolt is a combat spell and a combat spell is a bolt; the `magic` method throws the best one
known, adding magic / 4 to the roll. Spells are learned only from someone who knows them
(a friend; eight hours beside them once the magic skill is unlocked), so one can die with
its last practitioner. A map person may list `spells` they know from the start.

## injuries

`effects` (from the injury-effects vocabulary), `treat_within_hours` (0 = can't be
treated), `heals_after_days` (0 = lasting). Treated in time with Medicine, it goes; left,
it stays for `heals_after_days` or for good.

## diseases (Slice 5)

`contagious`, `immune_after`, `treat_within_days`, `catch: {base_per_day, cold_per_day,
hungry_per_day, contact_per_day}` (daily chances, added up: cold = the warmth need in its first
stage, hungry = the food need in its first stage, contact = someone with it within 2 tiles or
sharing a settlement away from the player; contact only counts when contagious), `stages:
[{id, label, days, effects}]` with effects from the disease-effects vocabulary (`capacity`,
`mood`, `kills_after_days`: an untreated case in such a stage drains health to death over
that many days). Treated inside the window (Medicine, or a mend), the current stage is the
last and can't kill. A case is `conditions: [{id, since, stage, stage_since, treated}]` on
the entity; immunity is `ai.immune`.

## animals

`hp`, `strength`, `dexterity`, `willpower`, `damage` (dice), `armour`, `walk_seconds`
(a tile), `sight` (tiles), `hostile`, `pack: [min, max]`, `food_need_hours`,
`hunts_when_hungry_below`, `drops: [{item, qty}]` on a kill, `spawn: {terrain_tag,
seasons, chance_per_day, min_distance}` (never within `min_distance` of the player),
`colour`, `tags` (for the placeholder art: `bird`, `livestock`). A wild animal (one with
`spawn`) is an ephemeral entity (kind `animal`) in the bubble only.

A kept animal (Slice 5, `sim/systems/livestock.gd`) has `livestock` instead of `spawn`:
`grazes` (the seasons it feeds itself wherever it stands), `product: {item, qty}` (what a
fed one gives a day, taken by a `yield` process), `breeds: {seasons, chance_per_day,
max_herd}` (two fed ones may have young, until the place keeps that many), `starves_after_days`
(at no food for that long it dies; outside the grazing seasons its food drains at
100 / `food_need_hours` an hour, and at or below 50 it is hungry: it gives nothing and
wants its feed process's inputs), `price: [{item, qty}]` (what someone whose place keeps
more than one asks for it: the `buy_animal:<kind>` request). Kept animals are persistent
entities with an `owner` (the place entity that keeps them), tiered with their place.

## peoples (data/peoples/; design 3, world format 14)

Every person is of one people (`sim/systems/peoples.gd`). `plural`, `one` ("an elf", for
sentences), `adjective`; `default: true` on exactly one (the map's cast, and anyone a save
names no people for); `weight` (how common among those who come from elsewhere:
newcomers, migrants, passers-by, the people a far place is founded with); `names` (their
newcomers' names, else the config's). Traits, all optional, each through machinery that
was already there:

- `need_rates: {need: x}`: a lasting `modifiers` entry (source `people:<id>`), kept equal
  to the data on every load (never doubled);
- `aptitudes: {skill: x}`: the pace of that work (`Body.speed`) and of learning it by
  doing (`Work.grow_skill`);
- `skills: {skill: levels}`: added at creation (never a taught-gated skill);
- `attributes: {strength, dexterity, willpower}`: added to 10 at creation, and where use
  and disuse settle (`Body.day`);
- `hp`: added to `combat.base_hp`; `break_mult`: on the chance of a mental break;
  `lifespan`: age counts as age / this for old age and the body's decline;
- `walk: {pace, terrain: {tag: x}}`: how fast a step is taken (more is faster); the shared
  route grid doesn't change, so routes are the same for everyone;
- `tames`: on a stray's regard for each meal;
- `skin`, `hair: [colours]`, `beard`, `short` (rows fewer): the screen's drawing only.

## paths (data/paths/, 0.53)

A path is its own layer on the ground (systems/paths.gd), never a structure. `move_cost` (the
tile's cost when less than the ground's), `rank` (a higher kind is laid over a lower), `lay`
(`inputs`, `labour_minutes`, `skill`: laid by hand a tile at a time; without it a kind is only
worn), `wear` (desire lines: `on` the terrain it wears, `at` footsteps to wear a tile, `fade_below`,
`floor`, `keep_per_day` by season). The first kind with `wear` is the worn one; villagers lay the
plainest kind whose `lay` takes no inputs.

## terrain

`char` (the map character: unique), `walkable`, `move_cost` (1 = normal), `tags`
(what processes can find there: forest, water, berries...), `colour` (placeholder art),
`properties` (what the ground itself gives: a stream's `hydration: 100` means you can
drink your fill standing on or next to it).

## config

`calendar: {season_days, seasons, daylight}`: lower season_days to reach winter fast in
testing; `daylight` gives each season `[sunrise hour, sunset hour]` (an hour of twilight
is centred on each).
`clock: {game_minutes_per_real_second, tile_walk_seconds}`.
`climate: {temperature, day_to_day_c}`: each season's `[coldest, warmest]` air
temperature (C) on an average day, and how far a day may swing either way.
`succession: {min_days_at_home}`: how long someone's home bond to the homestead must have
stood for them to be able to take it on when the player character dies.
`newcomers: {names, age_years, kit, skills, colour?}`: the characters a new playthrough brings.
`chronicle: {work_hours_per_day, old_age, offspring_chance_per_year, parent_age_years,
come_of_age_years, migrant_chance_per_year, leave_after_hungry_days}`: the day step used
when skipping ahead (and, since 0.31, live: `parent_age_years` is also who can have children, 18 to 65 since 0.38).
`news: {price_items}` (0.38): the staples whose prices people tell each other (systems/news.gd).
`tiers: {bubble_radius, hysteresis, away_card_hours}`: full simulation within
bubble_radius tiles of the player; people with a home further than radius + hysteresis
are simulated an hour at a time; coming home after away_card_hours shows a summary.
Optional (0.46) `asleep_radius`: the bubble while the player sleeps. Optional (0.49) `far_radius`,
`far_hysteresis`: a village further than far_radius (to the nearest tile of its area) lives a
day at a time (tier 3, systems/tier3.gd) until the player comes within it again, and goes only
past radius + hysteresis; without far_radius there is no tier 3.
`person: {base_mood, health_recover_per_hour, max_sleep_hours, warm_radius, carry_weight,
break_below_mood, break_chance_per_hour, break_min_hours, relief_mood, relief_hours,
opinion_drift_per_day, chat_minutes, chat_opinion}` (carry_weight in kg at Strength 10).
`skills: {xp_per_hour, max_level, yield_at_zero, yield_per_level}`: learning by doing, and
how skill changes a process's output.
`spoilage: {outdoors_mult, by_temperature}`: `by_temperature` is `[C, multiplier]` points,
coldest first (below the first, its multiplier; 0 means frozen food keeps).
`start` also has `skills` (the first character's levels) and `fire_fuel_hours`.
`start: {map, hour, pc_name, pc_age_years, homestead_name, kit}`.

## maps

`data/maps/<id>/` holds two files:

- `terrain.txt`: one line per row of tiles, one character per tile: each terrain's `char`.
- `map.json`: `{"schema": 1, "map": {...}}` with `id` (the folder's name), `label`,
  `size: [width, height]`, `spawn: [x, y]` (where the first character arrives, walkable),
  `structures: [{type, pos: [x, y]}]` (standing when the world is founded; `pos` is the
  top-left of the footprint) and `places: [{id, label, area: [x, y, width, height]}]`.

`map.json` may also hold the map's cast (placed when the world is founded):
`people: [{id, name, pos, age_years, bed, skills?, kit?, colour?, offers_work?}]` (`bed` is
a tile inside a dwelling; `offers_work: {process, rounds, wage}` makes them a possible
employer), `bonds: [{type, a, b}]` and `opinions: [{from, to, value}]` (a and b, from and to
are person ids, `"pc"`, or place ids), and `stores: [{at, items}]` (what the store at that
tile holds at the start), `passers_by: {place, names, kit, colour?, skills?}` (a
stranger who is in that place while the player is there, and moves on when they leave
unless they've come to matter), and `livestock: [{place, animal, qty}]` (the kept animals
a place starts with, in its pen if one of the map's `structures` is a pen in its area; a
world saved before the map had the pen gains the pen and its animals on load, once).
`gates: [{id, pos: [x, y]}]` (Slice 7) names where roads leave the map: walkable tiles on
its edge, where travellers from the wider world arrive (`Map.gates`, `Map.gate_pos(id)`).

The map can grow, but only outwards: a tile that exists keeps its coordinates and its
terrain for ever (worlds stand on it). A place added later reaches existing worlds on load
(`World.populate_new_places`).

0.56: a map person may carry `people` (a data/peoples id; else the default). `grown`
(`{version, seed, from: [w, h], gates, avoid}`) records how a map grew round another
(`tools/make_map056.gd`): `grown_region` is `slice_region` (384 x 320, drawn by
`make_slice_map.py`) grown to 768 x 640, and every world saved before 0.56 moved to it. A new world's map is not data: it is made from the world's seed by
`sim/systems/mapgen.gd` (config `mapgen`, data/config/mapgen.json: the land's features, the
village kinds and what each gives its people, buildings, stores and animals) and kept in the save.

Validation checks the rows' count and width, that every character is a terrain's, that
the spawn and every structure stand on walkable ground inside the map, that places
fit, and that gates are walkable edge tiles. The slice map is drawn by `scripts/make_slice_map.py`; small changes can be made by
editing terrain.txt directly.

## Renaming a definition

Saves refer to definitions by id. To rename one, add the old id to `data/aliases.json`
so existing worlds keep what they had. A definition that is removed outright is dropped
from loaded worlds with an event saying so; nothing else breaks.
