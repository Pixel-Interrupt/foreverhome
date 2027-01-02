extends RefCounted
## The shape of every definition kind, in a small type language read by validate.gd.
## docs/DATA_FORMAT.md describes the same thing for people.
##
## A spec is one of:
##   String      a type: "id", "string", "text", "bool", "colour", "char",
##               "number" / "int" with an optional range ("number:0..1", "int:1..", "number:>0"),
##               "enum:NAME" (a list in vocab.gd), "ref:KIND" (the id of a definition),
##               "tag:station" / "tag:terrain" (a tag some structure or terrain declares),
##               "props" (property -> number), "effects" (stage effect -> value),
##               "tool_mults" (0.54.2: item id -> a labour multiplier, more than 0),
##               "@name" (a named spec in SUB), "map:@name" (id -> named spec)
##   [spec]      a list of spec
##   {key: spec} an object; keys are required unless written "?key"; any other key is an error
## An object holding "@switch" picks its shape by one field's value: {"@switch": field, "cases": {...}}.

const KINDS := {
	"needs": {
		"id": "id", "label": "string", "?notes": "text",
		"tier": "int:1..5",
		"change": "@need_change",
		"?satisfied_by": "enum:PROPERTIES",
		"stages": ["@stage"],
		"?well": "@well",          # 0.88: well met, a lift to mood (Needs.well_of): above every stage
		"?ai_weight": "number:0..",
		"?break_weight": "number:0..",
		"?died_of": "string",      # for obituaries: "starvation", "thirst", "the cold"
		"?on_hud": "bool",         # false: not a chip on the screen's top bar (read in the Mood and Character sheets)
	},
	"bonds": {
		"id": "id", "label": "string", "?notes": "text",
		"symmetric": "bool",
		"between": ["enum:ENTITY_KINDS"],
		"roles": "map:@role",
		"?on_broken_obligation": {
			"?wronged_opinion": "number:-100..100",
			"?obligor_opinion": "number:-100..100",
			"?witness_opinion": "number:-100..100",
		},
		"?breaks_when": ["@bond_condition"],
	},
	"items": {
		"id": "id", "label": "string", "?notes": "text",
		"?one": "string", "?plural": "string", "?mass": "bool",   # 0.59 (Defs.item_words): one of it when the label is a plural; more than one; the same word for any number
		"?tags": ["id"],
		"weight": "number:0..",
		"?stack": "int:1..",   # (1.6, Quality.piece: under 10, a thing made one at a time; at 10 or more, a stuff made by the batch)
		"?properties": "props",
		"?spoilage": {"fresh_for_hours": "number:>0", "?rots_into": "ref:items"},
		"?weapon": {"kind": "enum:WEAPON_KINDS", "damage": "dice", "range": "int:1..",   # Cairn: the roll is for damage; a melee range over 1 is reach (0.42)
				"?hands": "int:1..2", "?traits": ["enum:WEAPON_TRAITS"],                  # 0.42 (systems/arms.gd): two hands leave none for a shield; stun, cleave
				"?bonus": "int:0..5", "?pierce": "int:1..5"},                             # 0.95: +n a blow; n points of the target's armour ignored; 0.97: crushing, on the heartwood mace and the maul
		"?must_cook": "bool",                                                          # 0.57: no good eaten as it is (raw meat): cooked or dried first (Places.food_value)
		"?block": "int:1..",                                                           # 0.42: a shield: armour while a hand is free for it (Arms.armour)
		"?block_shot": "number:0..0.5",                                                # 0.95: a shield: carried with a hand free, an arrow or sling-stone that would land is blocked with this chance (Combat.shot_block_of; 0.69.1's shot_cover folded in)
		"?encumbrance": "number:0..0.5",                                               # 0.66: worn armour, a shield in hand: this share off the wearer's pace (summed; Strength carries it better: Movement.burden)
		"?dressing": "number:0..",                                                     # 0.43: carried, a kill's or a slaughter's meat and hide come x(1 + this) (Work.dressed: a knife)
		"?dye": "enum:DYES",                                                           # 1.3 (sim/systems/dyes.gd): a dye plant's colour, or what a dyed cloth or garment was dyed (worn: shown on the figure, a little esteem)
		"?fine": "bool",                                                               # 0.57: better clothing: worn by whoever has it, but households don't set out to make it (systems/textiles.gd)
		"?slot": "text",                                                               # 0.28: where clothing is worn ("body", "cloak"): one thing a slot counts, the warmest
		"?icon": "text",                                                               # a file name in art/icons (the screen's business; unknown or missing draws none)
		"?finery": "int:0..",                                                          # 1.5 (sim/systems/finery.gd): how fine a piece of clothing is to look at
		"?armour": "int:0..",                                                          # taken off every hit
		"?light": {"radius": "int:1..", "hours": "number:>0", "?fuel": "ref:items", "?consumed": "bool"},   # lit by the light command (systems/light.gd)
		"?teaches_plan": "ref:structures",
		"?found_by_water": "bool",   # 0.98 (systems/plans.gd find): a written plan found only in a ruin by the water (the longship's)
		"?apart": ["@apart_part"],           # 0.72 (systems/unmake.gd): writing taken apart by its key: what comes back, each by its own chance (a plan: paper, rarely; ink never)
		"?teaches_lore": "enum:LORES",       # 0.46: reading it teaches that lore (systems/poison.gd), at Poison.LEARN_MEDICINE
		"?remedy": {                         # 0.46 (systems/remedies.gd): what one dose does, drunk or applied
			"use": "enum:REMEDY_USES",
			"?breaks": "number:>0",          # x the day's chance a sickness at its height breaks (Disease.break_chance), while it works
			"?pulls_through": "number:>0",   # x the day's chance of pulling through a deadly stage, while it works
			"?days": "number:>0",            # how long a dose works (sickness; a salve's keeping and mending)
			"?rest": "number:>0",            # rest given back at once (once in Remedies.TONIC_HOURS)
			"?mood": "number:>0", "?mood_hours": "number:>0",   # a lift, for so long
			"?ends_break": "bool",           # a bad spell ends with it
			"?treats_wounds": "bool",        # a wound that heals on its own, still fresh, is treated as a healer would
			"?keeps": "bool",                # an injury not yet set keeps twice as long for a healer to treat
			"?mends": "number:>0",           # each day it works counts this many more toward a wound healing on its own
			"?cures": ["ref:diseases"],      # these end at once (a charcoal draught purges a poison)
			"?hp": "number:>0",              # 0.89: HP given back at once, in a fight only (a healing draught: Remedies.drink_in_fight)
		},
		"?caster": {"mult": "number:0..1", "breaks": "number:0..1", "hands": "int:1..2",   # 0.58 (systems/casting.gd): a staff or an idol; held, an imbued one's spell costs x mult (less a grade's), and each such cast it breaks with chance `breaks`
				"?spell": "ref:spells", "?blank": "ref:items"},                     # imbued for this spell; made from this (unimbued) blank. A blank has neither
		"?breaks_in_use": "number:0..1",                                                # 0.91 (Tools.wear_out): a tool a process can't be done without breaks with this chance each round (a snare); 0.95: a shield, each shot it blocks (Combat._shield_wear)
		"?builds": "number:0.1..1",                                                     # 0.85 (systems/tools.gd): a hammer: held, labour on a building plan (raising, mending) takes x this
		"?carry_mult": "number:>0",                                                     # 0.35: carried, it multiplies what its carrier can carry (a handcart: the best one counts)                                            # 0.35: a written plan: reading it teaches that building's plan
		"?load_slows": "number:0..1",                                                   # 1.2 (Inventory.pace_mult): how much a full load slows its carrier, of a carry_mult item: 1 half pace (the handcart, and any without it), 0.25 a sumpter pack, 0.1 a pikau
		"?pouch": "int:1..",                                                            # 0.68 (systems/pouch.gd): a coin pouch (slot "pouch"): how much coin it holds, kept from putting away
		"?belt": "int:1..",                                                             # 0.92 (systems/belt.gd): a potion belt (slot "belt"): how many potions it holds, drunk in a fight without losing the round
		"?look": {"layer": "enum:LOOK_LAYERS", "?shape": "id", "?colour": "colour", "?trim": "colour"},   # 0.73 (view/gear_art.gd, view only): how it shows on whoever wears or holds it: where, an art shape (unknown: the layer's own), its colour and a trim (a staff's stone, a cloak's collar)
	},
	"intents": {
		"id": "id", "label": "string", "?notes": "text",
		"target": "enum:TARGETING", "risk": "number:0..1", "retreat_below_hp": "number:0..1", "?nonlethal": "bool",
		"?retreat": "enum:RETREATS",          # 0.43: how it leaves a fight below retreat_below_hp: "run" (turns and runs) or "step_back" (gives ground still striking)
		"?magic_casts": "enum:CELL_SPELLS",   # magic2: under method magic, cast this (a ward) on the ally under attack before throwing a bolt
		"?grip": {"?block": "number:0..", "?cleave": "number:0..", "?stun": "number:0..", "?reach": "number:0..", "?two_hands": "number:-5..5", "?caster": "number:0.."},   # 0.58: what a weapon in both hands is worth (the heft, the draw: against a hand free for a shield); what a held staff or idol saving a cast is worth (Casting.held)   # 0.42 (Arms.hand): what a shield, a cleave, a stun and reach are worth to someone fighting this way
		"?focus": "enum:FOCUS",               # 0.44 (Team): how it shares foes with allies about
		"?waits_for_ally": "bool",            # 0.44: doesn't close on more than one foe alone (waits for an ally on the move, or one hand to hand)
		"?covers": "bool",                    # 0.44: steps up to strike a foe pressing a friend close by (hurt or outnumbered; the caring further and for anyone)
		"?guards": "bool",                    # 0.44: stands between the foes and the most exposed ally, and goes for whoever is on them
	},
	"formations": {   # 0.67 (systems/formations.gd): how a side stands about its leader, built on stances (vocab FORMATION_ROLES)
		"id": "id", "label": "string", "?notes": "text",
		"?anchor": "enum:FORMATION_ANCHORS",   # default leader
		"?wall": "bool",                       # with a palisade between them and the foe, the front stands at it
		"?line": "bool",                       # 0.79: holding their places is "holding the line" (said as they first hold)
		"places": {"?guard": "@formation_place", "?attack": "@formation_place", "?caster": "@formation_place",
				"?ranged": "@formation_place", "?weak": "@formation_place"},   # {} is no formation (Loose: as everyone fought before)
	},
	"methods": {
		"id": "id", "label": "string", "?notes": "text",
		"range": "int:1..", "needs_weapon_kind": "enum:WEAPON_KINDS", "fallback": "text",   # "" or a method id (checked in defs.gd)
		"?in_melee": "bool",                 # 0.43: false: gives way to its fallback while a foe is at arm's length (Combat.blow_method)
		"?screened": "bool",                 # 0.44: keeps a friend between itself and a closing foe (Team: steps behind an ally)
	},
	"injuries": {
		"id": "id", "label": "string", "?notes": "text",
		"effects": "injury_effects", "treat_within_hours": "number:0..", "heals_after_days": "number:0..",
		"?medicine": "int:1..",               # 1.7 (healers_go_to): the Medicine it takes to treat (default 1)
	},
	"diseases": {
		"id": "id", "label": "string", "?notes": "text",
		"contagious": "bool", "immune_after": "bool", "treat_within_days": "number:0..",
		"?medicine": "int:1..",               # 1.7 (healers_go_to): the Medicine it takes to treat (default 1)
		"catch": {"base_per_day": "number:0..1", "cold_per_day": "number:0..1", "hungry_per_day": "number:0..1", "contact_per_day": "number:0..1",
			"?spark_per_day": "number:0..1",   # 0.50 (systems/contagion.gd): a person's daily chance of a first case, x how crowded their home and roof are
			"?outside_per_meeting": "number:0..1",   # 0.50: a first case's chance from each meeting with someone from beyond (a trader, a traveller, a band)
			"?animals_per_day": "number:0..1"},      # 0.50: a first case's daily chance from each kept animal at home a head (beasts kept close)
		"?resist_days": "number:>0",          # 0.50: once over it, a body resists it this long (immune_after: for life)
		"stages": [{"id": "id", "label": "string", "days": "number:>0", "effects": "disease_effects",
			"?spreads": "bool"}],             # 0.50: false: no longer passes on in this stage (default: it does)
	},
	"animals": {
		"id": "id", "label": "string", "?notes": "text",
		"?stray_name": "string",             # 1.6 (dog_not_stray): its name while it is nobody's ("Stray dog"); its label once somebody's
		"?plural": "string",                 # 0.54: more than one ("sheep"); else the label and an s
		"hp": "int:1..", "strength": "int:1..", "dexterity": "int:1..", "willpower": "int:1..",
		"damage": "dice", "armour": "int:0..", "walk_seconds": "number:>0", "sight": "int:1..", "hostile": "bool",
		"?roam_seconds": "number:>0",          # 0.50.3: seconds a tile going about out of a fight (bolting, prowling, wandering); walk_seconds is its pace in a fight. Default walk_seconds
		"pack": ["int:1.."], "food_need_hours": "number:>0", "hunts_when_hungry_below": "number:0..100",
		"drops": ["@stack"],
		"?spawn": {"terrain_tag": "tag:terrain", "seasons": ["enum:SEASONS"], "chance_per_day": "number:0..24", "min_distance": "int:0..",   # (0.48: a day's chance can be over 1: it is rolled hourly, a 24th of it)
			"?max_alive": "int:1.."},        # wild: how it comes; kept animals (livestock) have none. 0.48: at most this many of the kind about
		"?big_game": "bool",                 # 1.1 (hf_share_kill): a deer or a boar: its meat brought home warms the household toward the hunter (systems/kill_share.gd)
		"?at_bay": "bool",                   # 0.48: prey that turns on whoever attacks it from beside it (the boar); 0.50.3: and on whoever is after it when it's cornered
		"?evade": "number:-1..1",            # 0.54.2: how much harder it is to hit with a shot (Combat.hit_chance): small and quick prey high, big beasts low (default 0)
		"?charges_when_hurt": "bool",        # 0.50.3: hurt, it charges whoever hurt it (Combat._angry_at: a minute's anger, within 1.5x its sight, at a run)
		"?sleeps": "enum:ANIMAL_SLEEP",      # 0.70 (systems/slumber.gd): when it sleeps, wild or feral (default: a hunter by day when fed, the rest at night)
		"?colour": "colour",
		"?tames": {                          # 0.31 (systems/companion.gd): won over by food, then a companion
			"per_feed": "number:>0",         # regard gained for each meal tossed it
			"trusts_at": "number:0..100",    # it no longer bolts from the one who feeds it
			"follows_at": "number:0..100",   # it becomes their companion
			"leaves_below": "number:0..100", # a companion whose regard falls this low goes
			"drift_per_day": "number:0..",   # regard lost a day it isn't fed
			"eats": ["ref:items"],           # what it will take
		},
		"?tags": ["id"],                     # for the placeholder art (bird, livestock), like items' tags; 0.72: "pet" makes it a pet with the defaults
		"?pet": {                            # 0.72 (systems/pets.gd): kept or followed, it comes to its keeper when hungry and calls on them starving
			"?hungry_below": "number:0..100",    # food at or below: it goes to its keeper and round them (default 50)
			"?starving_below": "number:0..100",  # food at or below: beside them, it calls on them (default 10)
			"?leaves_after_days": "number:>0",   # 1.6 (starving_pets_leave): days at no food before it goes off to find its own, a stray again
			"?seeks_within": "int:1..",          # tiles: a keeper this near is near enough (default 16)
			"?round": "int:1..",                 # tiles: it goes round them this close (default 2)
			"?call_again_hours": "number:>0",    # a starving spell's call comes again after this (default 6)
			"?noun": "string",                   # what it is called in words ("dog"; default its label)
			"?call": "string",                   # "meows at you, over and over" (default "cries at you, over and over")
			"?hint": "string",                   # the line under it (default "Maybe it's hungry.")
			"?sound": "string",                  # over its head when it calls ("Meow!")
		},
		"?livestock": {                      # kept animals (Slice 5, systems/livestock.gd): owned by a place, bought, bred, fed
			"grazes": ["enum:SEASONS"],      # seasons it feeds itself wherever it stands; the rest it wants its feed process's inputs
			"?pen_step_minutes": "number:1..",   # 0.50.3 (playtest: penned hens and goats "kind of manic"): in its pen, a single step once in this many minutes on average (default 6)
			"?product": {"item": "ref:items", "qty": "int:1..",   # a fed animal's daily yield (a "yield" process collects it, by skill)
				"?yearly": "bool"},          # 0.54: once a year instead, in its yield process's seasons (a sheep's fleece, shorn in summer)
			"?breeds": {"seasons": ["enum:SEASONS"], "chance_per_day": "number:0..1", "max_herd": "int:1..",   # two fed ones may have young
				"?litter": ["int:1.."]},     # 0.70 (systems/cattle.gd): [least, most] young at a birth (a pig's litter; default one)
			"?hatches": {                    # 0.38 playtest: its young come from eggs set in a nest a fed one sits on (Livestock.brood)
				"item": "ref:items",         # the egg
				"nest": "ref:structures",    # what they are set in (a structure with storage and "nest": true)
				"seasons": ["enum:SEASONS"], # when one will go broody and begin to sit (a clutch begun is sat to the end)
				"days": "number:>0",         # days sat before they hatch
				"chance": "number:0..1",     # each egg's chance of a chick
				"clutch": "int:1..",         # eggs a hen will sit on at once
				"max_flock": "int:1..",      # no hen goes broody once the flock (and the eggs being sat) is this many
			},
			"?young_days": "number:>0",      # 0.38 playtest: one born or hatched is young this long: no product, doesn't breed, sit or sell
			"?young_label": "string",        # what one is called while young (Kid, Chick)
			"?starves_after_days": "number:>0",   # days at no food before it dies (a pet has `leaves_after_days` instead)
			"?stock_worth": "number:0..",   # 0.60 (Trade.animal_worth): what one grown is worth as stock besides its product and its meat (years of fleece, lambs)
			"?mouser": "number:0..1",        # 0.50 (systems/vermin.gd): each grown one kept at home takes this share off the mice's growth
			"?unpenned": "bool",             # 0.50: it keeps about the home, never a pen (a cat)
			"?room": "int:0..",              # 0.57 (systems/pens.gd), 1.5 (pasture_units): the pasture one takes in a pen (a hen 1, a goat 4, a cow 8; default 4)
			"?self_feeds": "bool",           # 0.57: hungry, it eats a round of its feed from the stores at home itself (a cat: fish or meat)
			"?forages": {"tag": "tag:terrain", "within": "int:1.."},   # 0.70 (systems/cattle.gd): it grazes in its seasons only within `within` tiles of this ground (a pig: the woods)
			"?eats_scraps": "bool",          # 0.70: food rotting in a store at home goes to the hungry of it instead of nowhere (a pig)
			"?feral": {                      # 0.48 (systems/feral.gd): herds gone wild, far from any village, nobody's
				"terrain_tag": "tag:terrain",   # where a herd is set down
				"?beside_tag": "tag:terrain",   # within 3 tiles of this, where the land allows
				"herds": "int:1..",          # herds of the kind the world keeps (a new one turns up while there are fewer)
				"herd": ["int:1.."],         # a new herd's size [least, most]
				"max_herd": "int:1..",       # no young once a herd is this many
				"range": "int:1..",          # tiles from its ground it wanders
				"appears_per_day": "number:0..1",       # a new herd's chance a day while there are fewer than `herds`
				"young_per_day": "number:0..1",         # a herd's chance of one young a day in its breeding seasons
				"winter_loss_per_day": "number:0..1",   # each one's chance of dying a day it can't graze (doubled in snow or storm)
				"wolf_loss_per_day": "number:0..1",     # a herd's chance of losing one a day while wolves are about, out of the player's sight
			},
		},
	},
	"processes": {
		"id": "id", "label": "string", "?notes": "text",
		"kind": "enum:PROCESS_KINDS",
		"?recipe": "enum:RECIPE_STATES",     # 0.68 (systems/knowledge.gd): a craft everyone knows ("default"), or one to be learned ("learned"; a craft without it is learned)
		"?known_as": "ref:processes",        # 1.6 (dyes_by_colour; Knowledge): not learned by itself: whoever knows that one can do this too (dyeing linen blue, by dyeing wool blue)
		"?known_label": "string",            # 1.6: what knowing it is called, where it isn't the thing it makes ("blue dye")
		"?plan_teaches": "ref:processes",    # 1.6: what an older world's writing or lesson of this one teaches now (else what `known_as` names)
		"?skill": "ref:skills",
		"labour_minutes": "number:>0",
		"?full_batch": "bool",               # 0.95 (playtest: salt wasted on one piece of meat): a batch process whose round is always the whole `batch` (Work.batch_units), never fewer; short of it, Work.check refuses (FULL_BATCH_WHY) and villagers don't start one (Preserve.job)
		"?batch": "int:1..",                 # 0.83.3 (Work.batch_units): a round takes up to this many of its first input, the rest and the time in proportion (inputs/outputs/labour are for inputs[0].qty of it)
		"?requires": {
			"?terrain_tag": "tag:terrain",
			"?terrain": "ref:terrain",       # 0.97: only on this very ground (the stump song: woods, not a berry thicket, which is tagged forest too)
			"?station": "tag:station",
			"?also_station": "tag:station",   # 1.3 (smelter_charcoal; Work.at_station): a station of this tag serves too (charcoal at a smelter as at any fire)
			"?season": ["enum:SEASONS"],
			"?tool": "ref:items",
			"?ranged": "bool",               # 0.96 (Tools.refusal): a sling or a bow in hand (Arms.weapon "ranged"; no arrows used): active hunting
			"?tool_any": "tool_mults",       # 0.54.2 (systems/tools.gd): one of these held is needed; the round takes x its number (stone pickaxe 2.0: half the pace)
			"?taught": "bool",               # smithing (Slice 6): the process's skill must be known (a taught-gated one: once taught)
			"?skill_level": "number:0..",    # 0.35: at least this level of the process's skill (learned by doing)
			"?lore": "enum:LORES",           # 0.46: only someone who knows it (systems/poison.gd)
			"?felled_also": ["ref:processes"],   # 0.85: and ground any of these left bare (a stump is a stump)
			"?felled": "ref:processes",      # 0.53: only on terrain_tag ground that process has left bare (grubbing stumps where a tree was felled)
			"?standing": ["ref:processes"],  # 0.54: only on terrain_tag ground none of these has left bare (a sapling from standing woods, cuttings from a bush not picked bare)
			"?wild_share": "number:0..1",    # 1.5 (systems/orchard.gd): only on this share of that ground, picked by a hash of the place: the wild fruit trees among the woods
			"?wild_as": "ref:processes",     # 1.6: the same trees as that work's (its hash)
		},
		"inputs": ["@stack"],
		"outputs": ["@stack"],
		"?ruins": "bool",                     # 1.5 (systems/stone.gd): worked beside a ruin with stone left in it too
		"?depletes_source": {"regrows_after_days": "number:>0",
			"?uses": "int:1..",                   # 1.5 (systems/stone.gd): the tile holds this many rounds, no rest between, then becomes its terrain's `worked_out_to`
			"?also": ["ref:processes"]},          # 0.57: the tile is left bare for these too, each for its own regrowth (cuttings take the berries with the canes)
		"?piles_when_full": "bool",          # 0.91.1: starts on a full pack; what won't fit goes on a pile at the worker's feet (Work.piles_anyway)
		"?clears_to": "ref:terrain",         # 0.53: the source tile becomes this terrain for good (Work.work_out: grubbed stumps are grass)
		"?breaks_ford": "bool",              # 0.72.1 (systems/fords.gd): the source is a ford tile beside the worker (the one underfoot last); whoever stands on it steps off when it goes
		"?plants": "ref:crops",              # farming: finishing it sows this crop in the field beside the worker (inputs: its seed)
		"?crop_work": "enum:CROP_WORK",      # farming: "tend" (resets the tending clock), "harvest" (yields the crop's yields) or "clear" (0.46: turns a dead crop under)
		"?searches": "bool",                 # 0.34: a search of the ruin beside the worker (systems/ruins.gd); outputs are what it finds
		"?mints": "bool",                    # 0.97 (systems/mint.gd): coin struck at the worker's own village's mint by its head, with a die (Mint.refusal); outputs exactly as listed, no yield, nothing saved
		"?trap": "ref:structures",           # 1.1 (hf_fish_traps, systems/snares.gd): the snare work is on this kind of trap (a fish trap); absent, a snare
		"?tracks": "bool",                   # 1.1 (hf_tracks, systems/tracks.gd): a look about for the tracks of game in reach; footprints toward the nearest on the map (no outputs)
		"?snare": "enum:SNARE_WORK",         # 0.96 (systems/snares.gd): "set" a carried snare on the ground underfoot; "collect" a snare of yours beside you (its catch and the snare into the pack); "reset" one sprung (its catch into the pack, set again)
		"?opens_cairn": "bool",              # 0.95: the cairn beside the worker is opened (systems/maps.gd: a hidden cache); outputs are what it holds
		"?buries": "bool",                   # 0.50.3 (Animals.bury): a dead animal beside the worker is buried and gone (no outputs)
		"?buries_body": "bool",              # 0.69.1 (Graves.bury_plain): a body beside the worker is buried where it lies, no marker (no outputs)
		"?sings_stump": "bool",              # 0.95 (systems/oaksong.gd): a felled tree's stump beside the worker sung into a young tree (no outputs)
		"?sings_tree": "bool",               # 0.95 (systems/oaksong.gd): sung beside a living tree (standing woods), which it takes: the tile forest floor with a young tree on it, the singer's
		"?tree_stands": "bool",              # 0.98 (oak_lantern): with sings_tree, the tree is left standing (not taken: nothing felled, no sapling)
		"?sings_wall": "ref:structures",     # 1.1 (thornwall, systems/oaksong.gd): the standing tree underfoot (a gate: or a thornwall beside the worker) sung into this structure, a wall or a gate (no outputs)
		"?wakes_lantern": {"hours": "number:>0"},   # 0.98 (oak_lantern, systems/oaksong.gd): a glow-lantern (burns.magic) beside the worker woken by song: it shines this many hours
		"?sung": {"rest": "number:0..100", "?need": "ref:needs"},  # 0.99 (oaksong_cost): `need` pays a tenth of the rest as well (Oaksong.SECOND_SHARE). 0.95 (systems/oaksong.gd): Oaksinging: each round costs this much rest and strains the land as a spell does
		"?tends_planting": "bool",           # 0.54.1 (systems/saplings.gd): the young tree or bush beside the worker that wants it most is tended (no outputs)
		"?drill": {"?weapon": "enum:WEAPON_KINDS", "costs": [{"need": "ref:needs", "drain": "number:0..100"}]},   # 0.52 (systems/training.gd): practice at a station, no outputs; a weapon of that kind in hand; each round drains these needs
		"?animal_work": {"animal": "ref:animals", "work": "enum:ANIMAL_WORK"},   # livestock: acts on kept animals of that kind within reach (outputs may be empty)
		"?tools": "tool_mults",              # 0.54.2 (systems/tools.gd): held, the round takes x its number (a hoe 0.6); never required
		"?aided_by": {"item": "ref:items", "?labour_mult": "number:>0", "?yield_mult": "number:>0"},
		"?tool_yield": "tool_mults",     # 1.3 (handaxe): x a round's yield when this tool is the one used (a handaxe fells badly)   # 0.43: goes better with this carried (Work.aided): quicker, or more from a round; never required
		"?finds": [{"item": "ref:items", "share": "number:0..1", "chance": "number:0..1", "qty": ["int:1.."],   # 0.46 (Work.finds): now and then something rarer with a round: only at `share` of the spots
				"?season": ["enum:SEASONS"],   # (fixed by the spot, no draw), `chance` a round there, qty [least, most]
				"?beside": {"tag": "tag:terrain", "share": "number:0..1"},   # 0.69.1 (Work.find_share): a spot touching ground with this tag bears at this share (deathcap on a stream's wooded bank)
				"?by_level": {"mid": "number:0..", "width": "number:>0"},   # 0.60: only with skill: chance x a logistic rise from none at level 0 to all of it at the top (Work.find_chance)
				"?told": "string"}],   # 1.3 (charcoal_seams): words after the find where it is told ("+3 charcoal from a seam of coal"): Work.find_told
		"?sward": {"within": "tag:station", "on": ["ref:terrain"], "sown": "ref:terrain", "into": "ref:terrain", "days": "int:1..",   # 0.68 (systems/sward.gd): sows a tile of `on` ground under a structure with station tag `within` (a pen) beside the worker: `sown` ground, `into` after `days` growing days (not winter's)
				"spreads": {"per_day": "number:0..1", "seasons": ["enum:SEASONS"]}},   # ...and in these seasons each open tile under such a structure beside `into` ground takes with this chance a day: never outside them
		"?villagers_keep": "int:1..",        # 0.61 (systems/home_crafts.gd): a household makes it from its stores while they hold its inputs and fewer than this many of its first output (four pelts into a hide)
		"?kept_for": "ref:skills",           # 0.68 (systems/home_crafts.gd): villagers_keep only in a household where one of them practises this skill (ink and paper: a scribe's)
		"?keep_a_head": "number:0..",        # 0.96 (systems/home_crafts.gd): the keep grows with the household: this many of the output a head, when more than villagers_keep (iron bars)
		"?stands_in_for": "ref:processes",   # 1.6 (pikau_pack; systems/home_crafts.gd): villagers_keep only while that craft can't be done for want of its makings, and what it makes counts as had
		"?kept_after_trips": "int:1..",      # 1.2 (systems/home_crafts.gd): villagers_keep only in a household that sent a band out within this many days (the sumpter pack; TripKit marks the place entity's `ai.trip_at`)
		"?keep_score": "number:0..1",        # 0.96 (systems/home_crafts.gd): the AI's score for it in place of HomeCrafts.SCORE (a smith's smelting: a trade, as a scribe's)
		"?not_pc_home": "bool",              # 0.96 (systems/home_crafts.gd): never in the player's household (its ore and charcoal are the player's to spend, as Smithing.arms_job's iron)
		"?wrecks": "bool",                   # 1.2 (ground_wreck, systems/spoil.gd): the ground dug out for good: the source tile is spoil (`clears_to`), never under a path, a plan, or a grave
		"?material": "bool",                 # 1.2 (steel, systems/home_crafts.gd): its output is a smith's material, not a kept-at-home thing (HomeCrafts.is_kept): carried to the forge, never sent to be put away
		"?feeds": "ref:processes",           # 0.96 (systems/home_crafts.gd): kept only for that home craft: while it would run but for this output (charcoal for a smelt)
	},
	"goals": {                               # 0.31+ life goals (systems/purpose.gd; design 4.3 tier 5)
		"id": "id", "label": "string", "?notes": "text",
		"kind": "enum:GOAL_KINDS",
		"?level": "number:1..100",           # skill_level, skill, skills_at: the level to reach (0.54.2: 50 for every skill aim, playtest: "level 8 is too easy")
		"?bond": "ref:bonds",                # bond: of this type
		"?count": "int:1..",                 # bond, child, built, spell: how many (0.54: wealth, coin; regard, people)
		"?skills": ["ref:skills"],           # 0.54: skill: the best of these to reach `level` in
		"?theme": "id",                      # 0.54: the theme it belongs to (config themes.list; systems/bent.gd)
		"weight": "number:0..",              # how often villagers take it up (0.76: of a fork's options, how often each is taken)
		"?tier": "int:1..3",                 # 0.76 (systems/aims.gd): its place on a life's path (1, or absent: a path's start, open to anyone)
		"?next": ["ref:goals"],              # 0.76: what follows it on the path (two or more: a fork)
		"?skill": "ref:skills",              # 0.76: the aim's skill when its kind doesn't name one (luck, omens, boons)
		"?spells": ["ref:spells"],           # 0.76: spells_of: these spells, `count` of them known
		"?dream": "texts",                   # 0.76: a dream of it (systems/omens.gd), when it is the next step (0.86: or a list of variants)
		"?reward": {"title": "string", "?regard": "number", "?boons": [{"kind": "enum:BOON_KINDS", "?skill": "ref:skills", "?all": "bool",
				"?need": "ref:needs", "?mult": "number:>0", "?tiles": "int:1.."}]},   # 0.76: a title ({skill}: the aim's), regard from their village, and boons for good
	},
	"crops": {                               # what grows in a field (Slice 4, systems/farming.gd); sowing seasons are on the sow process
		"id": "id", "label": "string", "?notes": "text",
		"seed": "ref:items",                 # the sow process takes this as its input
		"grow_days": "number:>0",            # days of full growth to ripe (a neglected day counts half)
		"yields": ["@stack"],                # what a harvest brings in at yield 1.0 (x skill yield, halved by neglect)
		"frost_below_c": "number",           # a day whose coldest hour is below this kills the crop
		"needs_tending_every_days": "number:>0",
		"rots_after_days": "number:>0",      # a ripe crop left this long rots in the field
		"?max_fields": "int:1..",            # 0.54 (systems/textiles.gd): a household grows it on at most this many fields at once (flax: not food)
		"?surplus_seed_as": "ref:items",     # 0.46: seed a household holds beyond its reserve is kept as this (barley: seed corn is grain); without it, the surplus isn't saved
		"?soil_draw": "int:0..1000",         # 0.70 (systems/soil.gd): per mille of the field's heart a harvest takes (x more for the same crop again)
		"?soil_hunger": "number:0..1",       # 0.70: how much of the ground's tiredness its yield feels (1: all of it; rye little)
		"?paddy": "bool",                    # 0.70: sown only on a field with water touching it (rice)
		"?hollow": "number:0..1",            # 0.86 (systems/hollow.gd): an ash crop: sown and grown only where the land is hollowed this far
	},
	"structures": {
		"id": "id", "label": "string", "?notes": "text",
		"footprint": ["int:1.."],
		"?capacity": "int:0..",
		"?build": {"inputs": ["@stack"], "labour_hours": "number:>0", "?skill": "ref:skills",
				"?plan": "bool",            # 0.35 (systems/plans.gd): only someone who knows its plan can place it
				"?min_level": "number:0..", # ...and only at this level of the build's skill
				"?study_level": "number:0..", "?study_hours": "number:>0", "?rare": "bool",   # 0.97: a plan meant to be hard to come by (ruins, traders, study): no map is made with a teacher of it   # ...or work its plan out beside one, at this level
				"?on": ["ref:terrain"],      # 0.54 (systems/saplings.gd): only on these grounds (a planting: grass or meadow)
				"?seasons": ["enum:SEASONS"],   # 0.54: laid out and worked on only in these seasons (planting: spring; 0.94, it was spring and autumn)
				"?clear_of": ["tag:terrain"]},   # 0.57: never on ground with these tags (a field: no trees, stumps or bushes: grub them out first)
		"?properties": "props",
		"?cover": "number:0..1",             # 0.66 (systems/cover.gd): in a live fight, a stretch of wall: shots from its outer side at someone on or behind it miss this much more; no blow in hand across it; not climbed from outside
		"?storage": {"slots": "int:1..", "?spoilage_mult": "number:0..",
				"?vermin": "number:0..",     # 0.50 (systems/vermin.gd): how open it is to mice and damp (1: a hut's store; a stone granary 0.1)
				"?only_tags": ["id"],       # 0.40 (systems/buildings.gd): it takes only items with one of these tags (a granary: "field")
				"?keeps": ["id"]},          # 0.58 (Places.keeps): what it keeps first, and only that (with its only_tags): item tags, or Vocab.STORE_KEEPS words ("work_forge", "weapon")
		"?station_tags": ["id"],
		"?pen_room": "int:1..",              # 0.57 (systems/pens.gd), 1.5 (pasture_units): the pasture a pen gives on plain grass (a 3 x 3 pen: 16); pens side by side add theirs
		"?effects": "building_effects",      # 0.40 (systems/buildings.gd): what it does for those beside it, in it, or at its home
		"?serves": ["ref:skills"],           # 0.40: the skills its craft effects are for (a workshop: crafting)
		"?works_on": ["id"],                 # 0.54 (systems/bent.gd): the terrain tags whose gatherings its `works` effect is for (a quarry: rock)
		"?burns": {"fuel_per_hour": "number:>0", "warmth_c": "number",
				"?fuel": "ref:items",       # 0.77 (systems/burning.gd): fed this item only (a standing lantern: charcoal)
				"?night_only": "bool",      # 1.5 (lanterns_out_by_day): out from sunrise to sunset by itself, its fuel kept
				"?magic": "bool",           # 0.77: never fed: a cast charges it (a glow-lantern: Hearthglow or Glimmer cast into the staff)
				# 1.5 (systems/smelter_heat.gd): lit it warms, cold to hot in `hours`, and out it cools in
				# `cool_hours`; hot, a round at it gives x `yield`, and it burns `hot_per_hour` with nobody at it
				"?heat": {"hours": "number:>0", "cool_hours": "number:>0", "hot_per_hour": "number:0..", "yield": "number:1.."},
				"?banked_per_hour": "number:0.."},   # 0.91.1 (systems/fire.gd): what it burns while nobody works at it (a forge banked down)
		"?chars": "ref:processes",           # 1.3 (charcoal_unattended, systems/charring.gd): loaded with this process's input and set going, it works the process's round by itself, its store giving and taking, until the input runs out (a smelter charring firewood); nothing else is worked at it meanwhile
		"?climb_rounds": "int:1..",          # 0.77 (systems/cover.gd): rounds of a fight to climb it from outside (a palisade short, a stone wall long): the climber can't fight and is easy to hit
		"?slows": "number:>1",               # 1.6 (systems/trench.gd): a step onto its tiles takes this many times open ground's pace
		"?light_scale": "number:>0",         # 0.77: how far its light reaches on the map at night (view only; a standing torch 2.6)
		"?makeshift": "bool",   # 1.1 (Places.makeshift): a camp thing (tent, campfire, lean-to, torch, nest...): grows no village's ground or influence, makes no name for raising it
		"?loose": "bool",   # a pile on the ground: made by dropping, gone when empty, never a home's store
		"?nest": "bool",    # 0.38 playtest: a nest (eggs set to hatch, Livestock.brood): never a home's store
		"?chest": "bool",   # 0.99 (systems/chest.gd): a personal chest: only its owner (`owner` on the structure) opens it; never a home's store; stands inside a dwelling or a roofed store
		"?soak": "bool",    # 0.68 (systems/hemp.gd): hemp laid in water to ret: never anyone's store, lifted whole (lift_hemp)
		"?lamp": "bool",    # 0.37: it burns for light alone (a standing torch): no warmth, not a home fire (0.72.1: kept lit after dark, a log a night: Places.lamps_to_keep)
		"?grave": "bool",   # 0.45 (systems/graves.gd): it marks a grave (`of` on the structure: who lies there); raised over the dead, never from the Build list
		"?movable": "bool", # 0.45: picked up whole and set down elsewhere (pick_up / set_down)
		"?posts_maps": "bool",               # 1.3 (sim/systems/cartography.gd): a village posts its written maps on it (a watchtower): read by anyone beside it, never taken down
		"?ground_mark": "bool",              # 0.96 (systems/graves.gd): a burial ground's marker, on its block's middle (`place` on the structure): not a grave, not a building; moved only with the ground (move_graves)
		"?god_shrine": "int:1..3",           # 0.81 (systems/gods.gd): a shrine to one of the gods (`god` on the structure): its level, sticks 1, shrine 2, temple 3; raised by its worshippers
		"?upgrades_to": "ref:structures",    # 0.46 (systems/upgrades.gd): raised in place to this better kind (a hut to a stone house)
		"?gate": "bool",                     # 0.95 (World.index_structures): a gate in a wall line: its tile is open to all but hostiles (built on a wall tile, or beside one)
		"?caps": "ref:structures",           # 1.5 (wall_end_caps): a post for that kind of wall: raised on a tile of it (Building.cap_problem) or on open ground, drawn over it (map_view), and no more than the wall is
		"?turned": "ref:structures",         # 0.62: this kind is that one turned a quarter (a palisade running north-south): the same thing, its footprint the other way
		"?searches": "int:1..",              # 0.34 ruins (systems/ruins.gd): how many searches before it's picked over
		"?glows": "colour",                  # 0.95 (view only): a soft light of this colour plays about it at night, a shimmer by day, while it holds something (a cairn: systems/maps.gd)
		"?finds": ["@ruin_find"],            # ...and what a search may turn up, by weight
		"?natural": "bool",                  # 1.7 (explore_tabs): a site nobody raised (a cave): a tab of its own where a band could explore
		"?told_as": "string",                # 0.40 sites (systems/explore.gd): how rumour names it ("an old mill by the stream")
		"?sight": "int:1..",                 # 0.40: tiles the player sees from beside it (a tower's top)
		"?tent": {"item": "ref:items", "pitch_minutes": "number:>0", "strike_minutes": "number:>0"},   # 0.62 (systems/tents.gd): pitched from that carried item where its owner stands, struck back into it; its pitcher's to sleep in (Doors)
		"?raft": {"move_cost": "number:>0", "reach": "int:1..", "?crew": "int:1..3", "?steers": "bool", "?draws": "ref:animals", "?carries": "number:>0"},   # 0.62 (systems/rafts.gd): boarded and taken over water (move_cost a tile, x tile_walk_seconds) and a tile onto land; built within `reach` tiles of water; 0.77: `crew` aboard at most (the helm and the rest), `steers` holds a heading (a longship)
		"?bridge": {"max_span": "int:1..", "move_cost": "number:>0"},   # 0.44 (systems/bridges.gd): raised over water, a tile a section, up to max_span tiles bank to bank; walkable at move_cost once built
		"?wear": {"years": "number:>0", "?ruin": "ref:structures"},   # 0.47 (systems/wear.gd): years from sound to fallen, untended; what it falls to (else nothing is left)
		"?fallen": "bool",                   # 0.47: what's left of a building nobody mended: searched for what it kept, cleared, never mended
		"?ruin_stone": "int:1..",            # 1.5 (systems/stone.gd): the stone one of the map's old ruins holds (a fallen building's is worked out from what it was)
		"?demolish_hours": "number:>0",      # 0.47: labour to clear it away (a fallen building, a plain ruin picked over): it gives nothing back
		"?grows": {"into": "ref:terrain", "days": "number:>0",   # 0.54 (systems/saplings.gd): a planting: after `days` it is that ground for good (Work.work_out) and the structure is gone
				"?frost": {"below_c": "number", "per_degree": "number:0..", "until_days": "number:>0"},   # while younger than until_days, each winter day it dies with chance per_degree x the degrees the night's low is below below_c
				"?bears": {"process": "ref:processes", "from": "enum:SEASONS"},   # grown, that gathering waits there until the next such season begins (a new thicket bears from the summer after)
				"?blossom": {"days": "int:1..", "below_c": "number", "per_degree": "number:0.."},   # 1.5 (systems/orchard.gd): what it grows into flowers for the last `days` of spring; each night then, a tree loses the year's crop with chance per_degree x the degrees the low is below below_c
				# 0.54.1: while younger than until_days it wants a hand every every_days (rain waters it, a summer drought shortens it: as a field's crop; not in winter); past that it grows at half pace,
				# and each day it dies with chance per_day x the days overdue + per_degree x the day's warmest above hot_c x how dry the spell is
				"?tending": {"every_days": "number:>0", "until_days": "number:>0", "wither": {"per_day": "number:0..", "hot_c": "number", "per_degree": "number:0.."}},
				# 0.54.1: how much of it a household wants about home (Saplings.target): `share` of its eating from what grows into it (a bush: its `bears` gathering),
				# `fuel` x the hearths' burning a year over what a tile gives back (chop_firewood), and `a_head` tiles for each mouth (poles, forage, game)
				"?want": {"?share": "number:0..", "?fuel": "number:0..", "?a_head": "number:0..", "?ways": "enum:THEME_EFFECTS"}},   # 1.5: `ways`: a village's themes weigh it by this effect too (fruit: `fields`)
	},
	"skills": {
		"id": "id", "label": "string", "?notes": "text",
		"attribute": "enum:ATTRIBUTES",
		"taught_gated": "bool",
		"?teaching_hours_to_unlock": "number:>0",
	},
	"spells": {   # magic (design 4.2.2, slice 4): learning costs for good, casting costs at once
		"id": "id", "label": "string", "?notes": "text",
		"kind": "enum:SPELL_KINDS",                                   # combat: a bolt thrown in a fight; utility: cast from the Do sheet; art: never cast (dark magic, slice 6)
		"effect": "@spell_effect",
		"range": "int:0..",                                           # tiles; 0 = the caster alone (an art: how far away someone can be made to pay)
		"learn_cost": {"?need": "ref:needs", "?rate_mult": "number:>0", "?also": [{"need": "ref:needs", "rate_mult": "number:>0"}],
				"?attribute": {"id": "enum:ATTRIBUTES", "by": "int:1..", "?chance": "number:0..1"}},   # 0.57: more than one lasting need; a price on the body (lost for good)  # a lasting modifier: the need runs down this much faster (a from_bonds need: its bonds give this much less)
		"?cast_cost": {"?need": "ref:needs", "?drain": "number:0..100", "?also": [{"need": "ref:needs", "drain": "number:0..100"}], "?hp": "int:1.."},   # 0.40: `also`: further needs drained with it (Keep: water and food)  # taken off the need at once, every cast (every bolt); an art has none (defs.gd checks)
		"?experiment": "bool",                                        # magic2: can be worked out alone by someone who knows magic (at the learn cost, win or lose); never an art
		"?requires_art": "bool",                                      # 0.31+ undead: only someone who knows the dark art can work it out
		"?learn_kills": "number:0..1",                                # 0.31+ undead: the chance an attempt to work it out kills them, won or lost
		"?requires_spells": ["ref:spells"],                           # 0.42: known first, to be taught, work out or read this one (the tree's shape; defs.gd checks)
		"?colour": "colour",                                          # 0.42: its sigil and its burst on the map (view only)
		"?trail": "enum:SPELL_TRAILS",                                # 0.68: a bolt's trail in flight (view only): embers, shards, flash, dust
		"glow": "colour",                                             # 0.68: the light its effects give off on the map, read at night (view/map_fx.gd; view only)
		"?min_magic": "int:0..",                                      # 0.64: the magic level a learner must have (taught, read or found)
		"?innate": "bool",                                            # 0.58: known to anyone with the magic skill: never taught, learned or worked out (no learn cost; defs.gd checks)
		"?mark": "string",                                            # 0.64: an enchantment's word on what it is laid on ("warded")
		"cooldown": "int:0..",                                        # 0.82: combat rounds before it can be cast again (Magic.cooling; an art's is 0)
		"modifiers": ["@spell_modifier"],                             # 0.82: 2-3, granted one at a time as the spell grows with use (Magic.grow); append only (`ai.sm` is a mask over this order)
	},
	"groups": {   # groups and leaders (Slice 6, design 4.6; systems/groups.gd)
		"id": "id", "label": "string", "?notes": "text",
		"succession": "enum:SUCCESSION",                              # who leads when the leader dies or is overthrown
		"leader": {"bond": "ref:bonds"},                              # the bond type the leader holds to the group (its obligations are the leader's)
		"member": {"bond": "ref:bonds"},                              # the bond type each member holds (its group role's provides is what membership gives)
		"decisions": ["enum:GROUP_DECISIONS"],                        # what its leader decides (bands by AI)
		"camp": "bool",                                               # lives at a camp in the wild (a lean-to); else members keep their own homes
		"?names": ["string"],                                         # what such groups are called when they form on their own
		"?trip": "bool",                                              # 0.67: gathered for one trip and over with it (systems/trip.gd); followers go with the leader (systems/sally.gd)
	},
	"peoples": {   # design 3: humans and their neighbours (systems/peoples.gd); every person is of one
		"id": "id", "label": "string", "?notes": "text",
		"plural": "string",                  # "elves": for the help and the screens
		"one": "string",                     # "an elf": a person of them, in a sentence
		"adjective": "string",               # "elven"
		"?default": "bool",                  # exactly one: the people of the map's cast, and of anyone a save didn't name
		"weight": "number:0..",              # how common among people who come from elsewhere (newcomers, migrants, passers-by, far places)
		"?names": ["string"],                # names their newcomers are given (else the config's newcomer names)
		"?need_rates": "map:number:>0",      # need id -> rate multiplier: a lasting `modifiers` entry (source "people:<id>")
		"?aptitudes": "map:number:>0",       # skill id -> pace of the work and of learning it by doing
		"?skills": "map:@skill_level",       # skill id -> levels added at creation (never a taught-gated skill: defs.gd checks)
		"?attributes": {"?strength": "int:-5..5", "?dexterity": "int:-5..5", "?willpower": "int:-5..5"},   # added to 10 at creation; where use and disuse settle
		"?hp": "int:-5..5",                  # added to combat.base_hp
		"?break_mult": "number:>0",          # the chance of a mental break, times this
		"?lifespan": "number:>0",            # age counts as age / this for old age and the body's decline
		"?walk": {"?pace": "number:>0", "?terrain": "map:number:>0"},   # walking pace everywhere, and on ground with a terrain tag (x, more is faster)
		"?tames": "number:>0",               # what feeding a stray wins of its regard, times this (companions)
		"?skin": "colour", "?hair": ["colour"], "?beard": "bool", "?short": "int:0..3",   # how the screen draws them (view/tile_art.gd; short: rows fewer); not read by the simulation
	},
	"paths": {   # 0.53 (systems/paths.gd): a path is its own layer on the ground, under any building; one kind a tile
		"id": "id", "label": "string", "?notes": "text",
		"move_cost": "number:>0",            # walking onto the tile costs this (or the ground's own, if that is less)
		"rank": "int:0..",                   # a better kind (higher) may be laid over a lesser; never the other way
		"?lay": {"inputs": ["@stack"], "labour_minutes": "number:>0", "?skill": "ref:skills"},   # laid by hand, a tile at a time; without it, only worn by feet
		"?sung": {"rest": "number:>0", "?need": "ref:needs"},      # 0.99: and a tenth of it from `need`. 0.97: an oaksinger singing the trees aside for a tile of it pays this rest, and strains the land as a song of that price (systems/paths.gd, Oaksong.paid)
		"?looks": ["id"],                    # 0.95: the village looks (mapgen kinds' `site.look`: "woods") whose villages lay this kind instead of the plain one, at their making and as they build
		"?smooths": {"at": ["number:>0"], "most": "number:>0", "keep_per_day": "number:0..1"},   # 1.6 (stone_path_worn): laid, it is worn smooth by feet: footfall (footsteps) each look of wear shows at, the most kept, and the share left at a day's turn
		"?not_to": ["ref:structures"],       # 0.87: stone that isn't a building: villagers don't pave the way to these (a root cellar, standing stones)
		"?wear": {"on": ["ref:terrain"],     # worn by feet (desire lines): only on this ground, never over a laid path
				"at": "number:>0",           # footfall (footsteps, fading) at which the tile is worn into this kind
				"fade_below": "number:>0",   # ...and below which a worn tile is grass again
				"floor": "number:>0",        # footfall below this is forgotten (and not saved)
				"keep_per_day": {"spring": "number:0..1", "summer": "number:0..1", "autumn": "number:0..1", "winter": "number:0..1"}},   # the share of footfall left at each day's turn, by season
	},
	"terrain": {
		"id": "id", "label": "string", "?notes": "text",
		"char": "char",
		"walkable": "bool",
		"?move_cost": "number:>0",
		"?edge_move_cost": "number:>0",   # 1.3 (pit_slow): a tile of it with any of its eight neighbours another terrain costs this instead (Map._edge): a pit's edge, climbed in and out of
		"?tags": ["id"],
		"colour": "colour",
		"?properties": "props",   # what the ground itself gives: a stream's hydration means you can drink there
		"?pasture": "int:100..",   # 1.5 (pasture_ground): what a tile of it gives the animals in a pen, in hundredths of plain grass (100 if not said)
		"?worked_out_to": "ref:terrain",   # 0.35: a depleting gather on this ground turns it into that terrain for good (rock -> rubble)
	},
}

const SUB := {
	"name_style": {"heads": ["string"], "tails": ["string"], "peoples": "map:number:0.."},
	"tongue": {"label": "string", "place_style": "string", "base": "number:0..", "kinds": "map:number:0..",   # 0.93: a naming culture (systems/tongues.gd)
			"peoples": "map:number:0..", "names": ["string"]},   # 0.84 (folk): Villages.pick_style
	"formation_place": {"row": "int:-6..3", "spread": "enum:FORMATION_SPREADS",   # 0.67: row 0 is the front, + ahead of it, - behind
			"?engage": "int:0..6",              # a foe this close and they fight by their stance (0: only hand to hand)
			"?with_front": "bool",              # ...or once a foe is at the front (the guards): a flank going in
			"?drives": "bool",                  # the wedge's point: goes for the other side's leader
			"?fall_back": {"within": "int:1..6", "row": "int:-6..3"},   # a foe this close to them: their place is this row instead (skirmishers)
			"?gear": ["ref:items"]},   # 0.69.1: what this place takes up from the armoury when threatened, in order (Formations.gear_for; Clothes.arm_up)
	"theme_said": {"more": ["string"], "less": ["string"]},   # 0.54 (systems/bent.gd): [one says, several say, the village's folk say] when they want more / less of it
	"land_said": {"more": ["string"], "less": ["string"], "love_more": ["string"], "love_less": ["string"],
			"theme_more": "text", "theme_less": "text"},   # 0.54: a land feature's grumbles and contentments; the theme a village's work leans to for each
	"need_change": {"@switch": "driver", "cases": {
		"constant": {"driver": "enum:NEED_DRIVERS", "empty_after_hours": "number:>0"},
		"awake": {
			"driver": "enum:NEED_DRIVERS", "empty_after_hours": "number:>0",
			"sleep_restores_per_hour": "number:>0", "?boosted_by": "enum:PROPERTIES",
			"?boost_per_point": "number:0..",        # each point of boosted_by where you sleep adds this fraction
			# 0.43: sleep cycles. Awake, it falls x mult from `from` to `until` o'clock (round
			# midnight), x day_mult the rest of the day (Needs.awake_mult)
			"?night": {"from": "int:0..23", "until": "int:0..23", "mult": "number:>0"},
			"?day_mult": "number:>0",
		},
		"exposure": {
			"driver": "enum:NEED_DRIVERS",
			"comfortable_c": "number",              # felt temperature at or above which warmth recovers
			"loss_per_degree_hour": "number:>0",    # level lost per hour per degree below comfortable
			"recover_per_hour": "number:>0",
			"degrees_per_insulation": "number:>0",  # how much one point of insulation warms
		},
		"from_bonds": {
			"driver": "enum:NEED_DRIVERS",
			"opinion_at_least": "number:-100..100", # bonds count only if the character likes the other side this much
			"per_bond": "number:0..100",
			"per_place_bond": "number:0..100",      # a band or a group that gives belonging (the solitary: a trait's `home`)
			"?per_home": "number:0..100",           # 1.6 (home_is_people; systems/company.gd): a home of their own, with nobody in it
			"?per_shared_view": "number:0..100",    # 0.54 (systems/bent.gd): x their fit to home, -1..1 (sharing its view, or at odds with it)
			"?per_worship": "number:0..100",        # 0.60 (systems/worship.gd): x their keeping of the day of prayer, 0..1 (needs no friends)
			"?per_shared_land": "number:0..100",    # 0.54: x how well the land about home suits them, -1..1
			"?per_pet": "number:0..100",            # 0.88 (systems/pets.gd): a living pet of their own, not starving: once, however many
			"?per_housemate": "number:0..100",      # 1.0 (belonging_lonely, Needs.together_parts): each other person living at home...
			"?housemates_most": "int:0..",          # ...counted to this many
			"?per_work": "number:0..100",           # 1.0: x their share of a day's work for the household (Share), living with others...
			"?work_full": "number:>0",              # ...a full share at this many hours a day
			"?per_chat": "number:0..100",           # 1.0: x talk lately t / (t + chat_half) (Social.talk_lately)
			"?chat_half": "number:>0",
			"?per_feast": "number:0..100",          # 1.0: a feast lately, fading to nothing over feast_days
			"?feast_days": "number:>0",
			"approach_per_hour": "number:>0",       # how fast the level moves toward what the bonds give
		},
		"from_safety": {                            # 0.31+ (systems/standing.gd): tier 2, what a person has around them
			"driver": "enum:NEED_DRIVERS",
			"base": "number:0..100", "shelter": "number:0..100", "fire": "number:0..100",
			"security_per_point": "number:0..", "security_max": "number:0..100", "health": "number:0..100",
			"threat": "number:0..100", "threat_within": "int:1..",
			"?word": "number:0..100",               # 0.38 (systems/news.gd): heard of a band, wolves or a raid near home
			"?ring": "number:0..100",               # 1.6 (systems/wary.gd): walls across every road out of home; less for some of them
			"?fear": "number:0..100", "?fear_days": "number:>0",   # 1.6: trouble that came to home or its own, fading over so many days
			"?light": "number:0..100",              # 0.87 (systems/light.gd): at night, lit lamps and campfires about home...
			"?light_full": "int:1..",               # ...in full with this many of them
			"rise_per_hour": "number:>0", "fall_per_hour": "number:>0",
		},
		"from_goal": {                              # 0.31+ (systems/purpose.gd): tier 5, a life goal
			"driver": "enum:NEED_DRIVERS",
			"base": "number:0..100", "per_progress": "number:0..100", "achieved": "number:0..100", "achieved_days": "number:0..",
			"?per_work": "number:0..100", "?work_full": "number:>0",   # 1.6 (systems/longing.gd): hours lately at what they live for
			"approach_per_hour": "number:>0",
		},
		"from_regard": {                            # 0.31+ (systems/standing.gd): tier 4, what others think of them
			"driver": "enum:NEED_DRIVERS",
			"base": "number:0..100", "per_regard": "number:0..", "respect_at": "number:-100..100",
			"per_admirer": "number:0..", "admirers_max": "number:0..100", "per_level": "number:0..", "mastery_max": "number:0..100",
			"?per_dyed": "number:0..", "?dyed_max": "number:0..100", "?per_finery": "number:0..", "?finery_max": "number:0..100",   # (1.5: systems/finery.gd)
			"?per_work": "number:0..100", "?work_full": "number:>0",   # 1.6 (systems/longing.gd): hours lately at making things
			   # 1.3 (sim/systems/dyes.gd): dyed clothes worn, a little respect each, to a most
			"approach_per_hour": "number:>0",
		},
		"from_comfort": {                           # 0.39 (systems/comfort.gd): tier 4, expectations by the home's prosperity band
			"driver": "enum:NEED_DRIVERS",
			"base": "number:0..100",
			"bed": ["number:0..100"], "roof": ["number:0..100"], "roof_proofing": ["number:0.."],   # each a list by band (0..4): what lacking it costs
			"clothes": ["number:0..100"], "clothes_insulation": ["number:0.."],
			"variety": ["number:0..100"], "variety_wanted": ["number:0.."], "variety_days": "int:1..", "?meal_counts": "number:0..",
			"feast": ["number:0..100"], "feast_days": "number:>0",
			"?hanging": "number:0..100",            # 1.3 (sim/systems/dyes.gd): a hanging on the wall of the dwelling they sleep in, had, never expected
			"?paths": "number:0..100",              # 0.88 (systems/paths.gd `roads`): added at home's paths laid in full (Culture.paved 100)
			"approach_per_hour": "number:>0",
		},
	}},
	"ruin_find": {"what": "enum:RUIN_FINDS", "weight": "number:0..", "?qty": ["int:0.."], "?items": ["ref:items"],
			"?plans": ["ref:structures"],   # 0.40: a `plan` find that teaches one of these buildings
			"?injuries": ["ref:injuries"],   # 0.40: a `hurt` find gives one of these
			"?spells": ["ref:spells"]},   # 0.42: a `spell` find written at this site: one of these, not any spell
	"stage": {"id": "id", "?label": "string", "at_or_below": "number:0..100", "?effects": "effects"},
	"well": {"id": "id", "label": "string", "at_or_above": "number:0..100", "mood": "number:0..30"},   # 0.88: a need well met (Needs.well_of)
	"spell_modifier": {                      # 0.82 (systems/magic.gd): what a spell grows with use; any of these, defs.gd checks they fit the spell
		"id": "id", "label": "string", "words": "string", "?notes": "text",
		"cost": "number:0..1",               # the spell's price, x 1 + this (summed over the modifiers had)
		"?add": "map:number",                # added to the effect's numbers (the effect's own keys; a bolt's "bonus": damage)
		"?range": "int:1..",                 # tiles added to the spell's range
		"?burn": {"rounds": "int:1..", "damage": "int:1.."},   # a bolt that strikes burns this much a round, this many rounds more (a spell's blow: through armour; a ward turns it)
		"?free_next": "bool",                # a cast that takes (a bolt that strikes) makes the next cast of it free to the caster (the land still pays)
		"?haste": "int:1..",                 # a bolt that strikes: the caster's step quickened this many rounds
		"?stun": "int:1..",                  # a bolt that strikes stuns the struck, an unweaving that takes the caster, this many rounds
		"?block": "int:1..",                 # an unweaving that takes: the spell unwoven can't be cast again by its caster for this many rounds
		"?hush": "int:1..",                  # the dark art: those who see a drawing must stand this many tiles closer
	},
	"spell_effect": {"@switch": "type", "cases": {
		"bolt": {"type": "enum:SPELL_EFFECTS", "damage": "dice", "?chill_rounds": "int:1.."},   # a ranged blow with the spell as the weapon; 0.42 chill: the struck loses this many rounds' closing (Magic.struck)
		"warmth": {"type": "enum:SPELL_EFFECTS", "c": "number:>0", "hours": "number:>0"},  # the caster feels this much warmer for that long
		"mend": {"type": "enum:SPELL_EFFECTS", "hp": "int:1.."},                        # HP back, and one injury still inside its window treated
		"keep": {"type": "enum:SPELL_EFFECTS", "hours": "number:>0"},                   # the caster's pack doesn't spoil for that long
		"art": {"type": "enum:SPELL_EFFECTS"},                                          # no effect of its own: knowing it, a spell's price can be paid by someone else (systems/dark.gd)
		"light": {"type": "enum:SPELL_EFFECTS", "radius": "int:1..", "hours": "number:>0"},   # a light about the caster (systems/light.gd)
		"knit": {"type": "enum:SPELL_EFFECTS", "days": "number:>0"},                    # magic2: one injury that has set is cured; the healer bears its effects this long
		"ward": {"type": "enum:SPELL_EFFECTS", "armour": "int:1..", "rounds": "int:1.."},   # magic2: blows on the warded do this much less damage for this many combat rounds
		"raise": {"type": "enum:SPELL_EFFECTS", "within_days": "number:>0", "drain_per_day": "number:0.."},   # 0.31+: a body dead this long rises as the caster's thrall (systems/undead.gd)
		"quicken": {"type": "enum:SPELL_EFFECTS", "days": "number:>0"},                 # 0.42: the crop in a field beside the caster grows this many days on, once a crop
		"calm": {"type": "enum:SPELL_EFFECTS", "radius": "int:1..", "hours": "number:>0"},   # 0.42: beasts within radius that mean harm are turned away (a nerve save); kept or straying ones soothed this long (taming)
		"sight": {"type": "enum:SPELL_EFFECTS", "radius": "int:1.."},                   # 0.42: the household's map fills in this far about the caster (systems/explore.gd)
		"tend": {"type": "enum:SPELL_EFFECTS", "minutes": "int:1..240"},
		"unweave": {"type": "enum:SPELL_EFFECTS", "radius": "int:1..", "base": "number:0..1", "per_level": "number:0..", "least": "number:0..1", "most": "number:0..1"},   # 0.64: a reaction: a hostile cast within radius turned (Magic.unweave_for), base + per_level x (magic - theirs), least..most
		"dispel": {"type": "enum:SPELL_EFFECTS"},                                        # 0.64: the spells standing on the target end (Magic.dispel_on); a thrall's binding breaks
		"lay_to_rest": {"type": "enum:SPELL_EFFECTS", "radius": "int:1..", "chance": "number:0..1", "restless": "number:0..1", "per_level": "number:0..", "eases": "number:0.."},   # 0.64: the undead within radius go down (restless: their chance); the land eases where any did
		"aura": {"type": "enum:SPELL_EFFECTS", "aura": "enum:AURAS", "radius": "int:1..", "per_hour": "number:>0", "?armour": "int:1..", "?willpower": "int:1.."},   # 0.64: held about the caster; its price per hour held (Magic.aura_tick)                # 0.58: this long standing still, then the land's strain where it is cast eases (systems/strain.gd; the price paid at the end)
		"fyre": {"type": "enum:SPELL_EFFECTS", "hours": "number:>0", "radius": "int:1..", "cook": "int:0..100", "burn": "int:1.."},   # 0.90 (Magic.fyre_*): for `hours` the caster cooks food with no fire (`cook` warmth a cooking), lights `radius` tiles, and a blow in hand on them burns its striker `burn`
		"enchant": {"type": "enum:SPELL_EFFECTS", "on": "enum:ENCHANT_ON", "minutes": "int:1..240", "days": "number:>0",   # 0.64 (systems/enchant.gd): worked this long into one thing carried, it lasts this many days
				"?lasting_strain": "number:0..",                                     # the land takes this much more of a cast's strain (a lasting working)
				"?blow": "dice", "?armour": "int:1..", "?insulation": "number:>0", "?work_pace": "number:0..0.9"},   # what it gives: a blow of magic, armour, warmth, quicker work with it held
	}},
	"role": {
		"?label": "string",
		"?obligations": ["@obligation"],
		"?requests": ["enum:ACTIONS"],
		"?provides": ["enum:PLACE_PROVIDES"],
	},
	"obligation": {"action": "enum:ACTIONS", "?every_days": "number:>0"},
	"bond_condition": {"@switch": "condition", "cases": {
		"opinion_below": {"condition": "enum:BOND_CONDITIONS", "value": "number:-100..100", "of": "enum:OPINION_OF"},
		"obligation_broken_count": {"condition": "enum:BOND_CONDITIONS", "at_least": "int:1..", "within_days": "number:>0"},
	}},
	"stack": {"item": "ref:items", "qty": "int:1.."},
	"apart_part": {"item": "ref:items", "chance": "number:0..1"},   # 0.72
	"yield_curve": {"least": "number:>0", "most": "number:>0", "mid": "number:0..", "width": "number:>0",   # 0.60 (Work.curve_at)
		"?learn_boost": "number:0..", "?learn_fade": "number:>0", "?learn_slow": "number:>0", "?notes": "text"},   # (Work.beginners_mult: learning x(1 + boost e^(-level/fade)) / (1 + (level/slow)^2))
	"learn_pace": {"?learn_boost": "number:0..", "?learn_fade": "number:>0", "?learn_slow": "number:>0", "?notes": "text"},   # 0.60
	"nature_deed": {"traits": "map:number:>0", "one": "string", "many": "string"},   # 0.54.2 (systems/nature.gd)
	"daylight": ["number:0..24"],
	"temp_range": ["number:-60..60"],
	"climate_band": {                        # 1.0 (systems/climate.gd)
		"?temp_c": "map:number:-30..30",     # season -> C added to both ends of its climate.temperature
		"?wet_mult": "map:number:0..3",      # season -> x the chance a day is wet
		"?drought_days": "int:1..",          # dry days in a row that make a drought (climate.weather's otherwise)
		"?drought_seasons": ["enum:SEASONS"],   # the seasons a drought can come in (summer otherwise)
	},
	"dead_game": {"from": "number:0..1", "share": "number:0..1", "most": "int:0..", "sours": "number:0..", "half_days": "number:>0", "?bonus": "int:-10..10"},   # 1.6 (systems/restless.gd)
	"wild_kind": {"tags": ["tag:terrain"], "per_tile": "number:0..", "grow_per_day": "number:0..1", "?drift_per_day": "number:0..1",   # 0.57 (systems/wildlife.gd)
		"hunted_by": ["ref:processes"], "per_round": "number:0..", "eats": "number:0.."},
	"temp_mult": ["number"],
	"skill_level": "number:0..",
	"worth": "number:0..",
	"placed": {"type": "ref:structures", "pos": ["int:0.."]},
	"map_place": {"id": "id", "label": "string", "area": ["int:0.."],
		"?tongue": "string",                 # 0.93: its naming culture (systems/tongues.gd), made maps
		"?unnamed": "bool"},                 # 0.51: the map gives it no name of its own: each world names it (`start.village_names`); `label` until then
	"map_person": {
		"id": "id", "name": "string", "pos": ["int:0.."], "age_years": "int:16..90",
		"bed": ["int:0.."],                  # where they sleep: a tile inside their home's hut
		"?skills": "map:@skill_level", "?kit": ["@stack"], "?colour": "colour",
		"?offers_work": {"process": "ref:processes", "rounds": "int:1..", "wage": ["@stack"]},
		"?spells": ["ref:spells"],           # spells they know from the start (the hermit)
		"?plans": ["ref:structures"],        # 0.35: building plans they know (systems/plans.gd)
		"?attributes": {"?strength": "int:6..16", "?dexterity": "int:6..16", "?willpower": "int:6..16"},   # 0.41: their build (else 10s); given to older worlds once
		"?traits": ["id"],                   # 0.41: their two traits (config `traits`); else drawn from their id
		"?lore": ["enum:LORES"],             # 0.46: knowledge few hold (the hermit: poison); given to older worlds once
		"?people": "ref:peoples",            # 0.56: their people (else the default: the map's first cast were all human)
	},
	"map_bond": {"type": "ref:bonds", "a": "id", "b": "id"},
	"map_opinion": {"from": "id", "to": "id", "value": "number:-100..100"},
	"map_store": {"at": ["int:0.."], "items": ["@stack"]},
	"map_gate": {"id": "id", "pos": ["int:0.."]},   # a road's end on the map's edge (Slice 7): where the wider world arrives
	"map_livestock": {"place": "id", "animal": "ref:animals", "qty": "int:1.."},   # kept animals a place starts with (in its pen, if the map gives it one)
	# The wider world (Slice 7, systems/far.gd): a hard season, and a kind of far settlement.
	"far_condition": {"label": "string", "season": "enum:SEASONS", "chance": "number:0..1", "harvest": "number:0..", "word": "string"},
	"far_kind": {"label": "string", "harvest": "number:0..", "coin": ["int:0.."], "makes": ["@stack"], "wants": ["ref:items"]},
}

## data/maps/<id>/map.json: {"schema": 1, "map": {...}}, beside terrain.txt (one character
## per tile, from terrain definitions' "char").
const MAP := {
	"id": "id", "label": "string", "?notes": "text",
	"size": ["int:1.."],                     # [width, height] in tiles
	"spawn": ["int:0.."],                    # where the first character arrives
	"structures": ["@placed"],               # standing when the world is founded
	"places": ["@map_place"],                # named areas: [x, y, width, height]
	"?people": ["@map_person"],              # who lives here when the world is founded
	"?bonds": ["@map_bond"],                 # their bonds: a and b are person ids, "pc", or place ids
	"?opinions": ["@map_opinion"],           # how they feel about each other (directed)
	"?stores": ["@map_store"],               # what the stores hold at the start
	"?livestock": ["@map_livestock"],        # the animals a place keeps from the start (Slice 5); they arrive with the place's pen
	"?gates": ["@map_gate"],                 # where roads leave the map: walkable tiles on its edge (Slice 7; travellers from beyond arrive here)
	"?grown": {                              # 0.56: how the map grew round its old block (tools/make_map056.gd, systems/mapgen.gd): what to grow it again from
		"version": "int:1..", "seed": "int:0..",
		"from": ["int:1.."],                 # the old block's [width, height]: kept tile for tile
		"gates": ["@map_gate"],              # where the gates stood before (inside the map now: the roads go on from them)
		"avoid": ["string"],                 # names given to nobody new (the people of the player's world)
	},
	"?passers_by": {                         # now and then a stranger is passing through (ephemeral, design 4.2.1)
		"place": "id", "names": ["string"], "kit": ["@stack"], "?colour": "colour", "?skills": "map:@skill_level",
		"?seasons": ["enum:SEASONS"],        # when travellers come by (they sleep rough, so not in the cold seasons)
	},
}

## data/config/*.json: one object of settings, not a list of definitions.
const CONFIG := {
	"calendar": {
		"season_days": "int:1..",            # 15 in the design; lower it to reach winter fast in testing
		"seasons": ["enum:SEASONS"],
		"daylight": "map:@daylight",         # season -> [sunrise hour, sunset hour]
	},
	"clock": {
		"game_minutes_per_real_second": "number:>0",
		"tile_walk_seconds": "number:>0",
	},
	"climate": {
		"temperature": "map:@temp_range",    # season -> [coldest, warmest] air temperature, C, on an average day
		"day_to_day_c": "number:0..",        # each day is up to this much warmer or colder than average
		"?weather": {                        # 0.31: rain, storms and snow (systems/weather.gd); without it every day is fair
			"wet_chance": "map:number:0..1", # season -> the chance a day is wet
			"persist": "number:0..",         # a wet day after a wet day is this many times likelier
			"storm_share": "number:0..1",    # of wet days, the share that are storms
			"snow_below_c": "number",        # a wet day whose coldest is below this falls as snow
			"wet_c": "number:0..",           # how much colder it feels out in the rain, unprotected
			"storm_c": "number:0..",         # ...in a storm
			"snow_c": "number:0..",          # ...in falling snow
			"cover_per_proofing": "number:0..1",  # each point of weatherproofing worn shelters this share of it
			"drought_days": "int:1..",       # dry days in a row, in summer, that make a drought
			"drought_tend_days": "number:0..",    # in a drought, a crop untended this long counts a day of neglect
		},
		"?bands": {                          # 1.0 (systems/climate.gd): a map's climate by its row of the world; temperate is the climate above, unchanged, and has no entry
			"?cold": "@climate_band",        # the top and bottom rows
			"?equatorial": "@climate_band",  # the middle row of a world of five
		},
	},
	"person": {
		"base_mood": "number:0..100",        # mood with no needs pressing; stage effects add to it (0.88: and needs well met: 60 is content)
		"?thriving_mood": "number:0..100",   # 0.88: at or above it, thriving: learning by doing x thriving_learn (Needs.thriving_mult)
		"?thriving_learn": "number:1..2",
		"health_recover_per_hour": "number:0..",  # while no need is doing damage
		"max_sleep_hours": "number:>0",      # sleep ends by then even if not rested
		"min_sleep_hours": "number:0..",     # nobody wakes "rested" sooner (a night is a night); a deadly need still wakes them
		"warm_radius": "int:0..",            # tiles from a fire that its warmth reaches
		"carry_weight": "number:>0",         # what someone of Strength 10 can carry, kg (scales with Strength)
		"winter_insulation": "number:0..",   # clothing insulation below which people make clothes for winter
		"break_below_mood": "number:0..100", # mental breaks become possible below this mood (design 4.3)
		"break_chance_per_hour": "number:0..1",  # at mood 0; scales down to 0 at break_below_mood
		"break_min_hours": "number:>0",      # the shortest break; worse moods add up to as much again
		"relief_mood": "number:0..",         # the mood boost after a break ends (catharsis)
		"relief_hours": "number:>0",
		"opinion_drift_per_day": "number:0..",   # opinions fade toward neutral without contact
		"chat_minutes": "int:1..",
		"chat_opinion": "number:0..",        # how much a chat warms each side to the other
	},
	"skills": {
		"xp_per_hour": "number:>0",          # skill levels gained per hour of work using it
		"max_level": "number:>0",
		"yield_at_zero": "number:>0",        # output multiplier at level 0...
		"yield_per_level": "number:0..",     # ...plus this for each level
		"?soft_cap": "number:>0",            # 0.35: past this level each level counts for less...
		"?half_life_levels": "number:>0",    # ...half as much again every this many levels
		"?curves": "map:@yield_curve",
		"?learning": "map:@learn_pace",      # 0.60 (Work.beginners_mult): a skill with no yield curve learned on the same pace rule       # 0.60 (Work.skill_mult): a skill's gatherings yield x this curve of the raw level instead
	},
	"succession": {
		"min_days_at_home": "number:0..",    # a home bond this old makes someone eligible to be the heir
		"?heir_bonds": ["ref:bonds"],        # 0.51: the households of those the player holds one of these with may give an heir too
		"accept_opinion_at_least": "number:-100..100",  # a member thinking this much of a stranger may let them stay
	},
	"chronicle": {                           # the day step (skipping ahead): a settlement's day at once
		"work_hours_per_day": "number:0..24",
		"old_age": ["int:1.."],              # [from, to] years: the daily chance of dying rises from 0 at `from` to certain-ish by `to`
		"offspring_chance_per_year": "number:0..1",  # per settlement with two adults of child-bearing age
		"parent_age_years": ["int:16.."],    # [youngest, oldest] parent
		"come_of_age_years": "int:1..",      # offspring arrive as adults at this age
		"migrant_chance_per_year": "number:0..1",    # per settlement whose store would feed one more
		"?settle_chance_per_year": "number:0..",     # 0.50.1: an empty village with a free bed draws settlers (spring and summer)
		"leave_after_hungry_days": "int:1..",  # days hungry (any stage) before someone gives up on a place
		"?children": {                       # 0.84: children at home (sim/systems/children.gd)
			"?notes": "text",
			"baby_years": "number:0..",          # a baby (carried) until this age
			"youth_years": "number:0..",         # a child until this age, then a youth until come_of_age_years
			"fertile_full_until": "number:0..",  # a couple's chance is whole while the elder is this young...
			"fertile_least": "number:0..1",      # ...falling straight to this share of it at the end of parent_age_years
			"spacing_years": "number:0..",       # no child within this long of a couple's last
			"?roof_one": "number:0..",           # 0.87: x (1 + this + roof_per x each other partner pair under the couple's roof), beds in one dwelling
			"?roof_per": "number:0..",           # 0.87: ...each further partner pair under that roof either of them is in
			"?roof_notes": "text",
		},
	},
	"hardening": {                           # a body gets used to what it lives with (design 4.3; Slice 6)
		"per_day": "number:0..1",            # the need's rate multiplier falls by this for a day spent in its first stage
		"floor": "number:0..1",              # and no lower than this
		"fade_per_day": "number:0..1",       # a day fully met lets it climb back
		"?belonging": {"?notes": "text", "full_days": "int:1..", "above": "number:0..", "fade_per_day": "int:0.."},   # 1.3 (belonging_hardens): a floor under belonging
	},
	"disease": {                             # sickness (Slice 5)
		"survive_chance_per_day": "number:0..1",   # each day in a deadly stage, untreated, the chance of pulling through anyway
	},
	# 0.50: the pressure of plenty (data/config/plague.json). Rates a day; see each system's header.
	"contagion": {                           # systems/contagion.gd: a sickness passes along real contact, once a day
		"dwelling": "number:0..",            # exposure from one sick person sleeping under the same roof
		"home": "number:0..",                # from one sick person of the same home, not under that roof...
		"mix": "number:>0",                  # ...spread over this many of the home a day (a big village isn't one room)
		"bond": "number:0..",                # from a sick partner, parent, child or friend at home: they sit with them, kept apart or not
		"met": "number:0..",                 # from each meeting today (a chat, a trade, a lesson, a feast) with a sick person of another home
		"tend": "number:0..",                # to whoever nurses or treats them
		"friend_away": "number:0..",         # from a sick friend of another home (calls back and forth: every tier and the skip)
		"season": "map:number:0..",          # x the roof and home exposure and first cases by season: winter is indoors
		"crowd": "number:>0",                # a first case's chance x (the home's people + those under that roof) / this
		"treated": "number:0..1",            # x what a treated case passes on
		"apart": "number:0..1",              # x what a case kept apart passes on (roof, home, meetings)
		"infirmary": "number:0..1",          # x the same for a case laid up in an infirmary at home
		"shun": "number:0..1",               # x the roof and home exposure of someone keeping away from the sick (the timid; anyone who chooses to)
		"hungry": "number:0..",              # x the chance of catching it for the hungry
		"cold": "number:0..",                # and for the cold
		"frailty": ["@temp_mult"],            # [age years, x] points: the very young and the old catch it more, sicken faster, pull through less
		"apart_medicine": "number:0..",      # a household keeps its contagious sick apart when its best healer has this much Medicine (or an infirmary)
		"apart_mood": "number:-100..0",      # what being kept apart does to mood
		"shun_mood": "number:-100..0",       # and keeping away from one's own sick
		"care_a_day": "number:0..",          # the sick one healer can see to in a day (an outbreak swamps a lone healer)...
		"care_per_level": "number:0..",      # ...and this many more a level of Medicine
	},
	"light": {                               # 0.87 (systems/light.gd): lit ground at night, which wolves and raiders shun
		"?notes": "text",
		"tiles": {"hearth": "int:0..", "fire": "int:0..", "lamp": "int:0.."},   # tiles a lit fire of each kind lights round it
		"per_scale": "number:0..",           # a lamp with a `light_scale` lights that x this many tiles
		"carried": "number:0..",             # x a carried light's own radius
		"near_home": "int:0..",              # tiles round a home's area whose lit lamps and campfires count to its people's safety at night
		"raid_lit": "number:0..1",           # a village whose every store stands on lit ground is worth this x as much to raiders
	},
	"wildlife": {                            # 0.57 (systems/wildlife.gd): rabbits and deer as a number on each square of the land
		"?notes": "text",
		"kinds": "map:@wild_kind",           # animal id -> how it lives on the land
		"forage": {"processes": ["ref:processes"], "most": "number:0.."},   # gatherings that yield more with fewer of them, up to x(1 + most)
		"crops": {"per_day": "number:0..1"},       # a growing crop's harvest lost a day at their full numbers
		"plantings": {"per_day": "number:0..1",   # a young planting's chance a day of being eaten, at full numbers
			"?browser": {"at_hour": "int:0..23", "?dusk_hour": "int:0..23", "over_hours": "int:0..12", "eats_hours": "number:0..24", "from_tiles": "int:2..20",
				"late_hours": "int:1..48", "gives_up_hours": "int:1..48"}},   # 0.94: near the player, a real rabbit or deer comes to eat it (Wildlife.browsers_hour)
		"settled": "number:0..1",            # x those inside a village's area (people and dogs about)
		"seasons": ["enum:SEASONS"],         # when they are at the crops
	},
	"vermin": {                              # systems/vermin.gd: big stores draw mice and damp
		"free_days": "number:0..",           # days of food a head a home keeps that draw no mice (what it needs)
		"half_at_days": "number:>0",         # days a head beyond those at which a store draws half the mice it could
		"rise": "number:0..1",               # the share of the way the mice go up a day toward what the store draws (1000 x the draw x its `vermin` x the season x the cats)
		"fall": "number:0..1",               # and down, when it draws fewer (the food eaten down, a cat come)
		"loss": "number:0..1",               # the share of its food a store loses a day at full mice, x its `vermin`
		"season": "map:number:0..",          # x what a store draws by season (mice come in for autumn and winter)
		"cat_comes": "number:0..1",          # a day's chance at full mice that a stray cat comes to a home that keeps none
		"cat_leaves_days": "int:1..",        # a stray cat nobody takes in goes after this many days
	},
	"soil": {                                # 0.70 (systems/soil.gd): a field's heart, per mille; worn by its crops, rested, rotated
		"?notes": "text",
		"recover_bare": "number:0..1",       # share of what it lacks of full heart that comes back a day while the field is bare (resting)
		"recover_growing": "number:0..1",    # ...and a day under a crop
		"same_mult": "number:0..",           # a harvest of the crop the field grew last takes this x more again for each such crop running
		"same_most": "int:0..",              # runs counted at most
		"least": "int:0..1000",              # the ground never wears below this
		"rest_below": "int:0..1000",         # villagers leave a field this tired to rest (when the household has others)
		"same_weight": "number:0..1",        # villagers weigh the crop grown last at this, choosing what to sow (x again a run)
		"before_weight": "number:0..1",      # and the one before it at this
		"lack_weight": "number:1..",         # and a crop whose food the household has none of at home at this
		"spread_weight": "number:0..1",      # and x this for each field at home already growing it
		"seed_line": {                       # 1.5 (systems/seeds.gd): plain, good, and fine seed; grades in thousandths
			"yield_per_grade": "number:0..",  # a crop from seed a grade better yields this much more
			"gain": "number:0..",             # the seed a tended crop gives back is this much better than what was sown
			"gain_per_level": "number:0..",   # and this more a level of the reaper's farming
			"slip": "number:0..",             # less this much a grade it already has (fine seed takes a skilled farmer to breed)
			"neglect_loss": "number:0..",     # and this much worse for a crop left to itself half its days
		},
		"seed": ["@stack"],                  # every village with a store is given these seeds once, an older world on load and a new one at founding; a paddy crop's only where water is near its fields
	},
	"blight": {                              # systems/blight.gd: fields of one crop together are open to blight
		"radius": "int:1..",                 # tiles about a field its neighbours count, and blight carries
		"spark_per_day": "number:0..1",      # a growing field's daily chance, x the share of same-crop fields about it, x its run
		"spread_per_day": "number:0..1",     # its chance a day from each blighted field of the same crop about it, x that one's blight
		"wet": "number:0..",                 # x on a wet day
		"grows": "int:0..",                  # a blighted crop's blight a day, per mille (at 1000 it fails; a harvest yields x(1 - blight))
		"tend": "int:0..",                   # a tending pulls this much out
		"reach": "number:>0",                # 1.5: a blight's hold on a field halves every this many tiles between them
		"reach_step": "number:0..",          # ...and reaches this much further each step its strain has adapted
		"pace_step": "number:0..",           # ...and grows and carries this much faster a step
		"cross": "number:0..1",              # what of its hold it has on a field of another crop (there it starts afresh)
		"line": "number:0..",                # x(1 + this) a grade the seed of both fields shares (systems/seeds.gd)
		"wake_per_day": "number:0..1",       # the daily chance a strain left in the ground wakes in its own crop, sown there again
		"fade_crop": "int:0..",              # steps a strain in the ground loses to a crop of another kind
		"most_steps": "int:1..",             # a strain adapts no further than this
		"run_mult": "number:0..",            # each crop of the same running on a field adds this x to its chance
	},
	"raids": {                               # hungry neighbours raid a store that has food (Slice 4)
		"after_hungry_days": "int:1..",      # the day step: days hungry before someone raids
		"take_days": "number:>0",            # days of food a raider takes
		"desperate_below": "number:0..100",  # live play: the food need below which an empty-handed person raids at night
	},
	"traits": [{"id": "id", "label": "string", "notes": "text", "?you": "text", "?opposite": "id", "?goals": "map:number:>0", "?skills": "map:number:>0",
			"?work": "number:0..2", "?draw_every": "int:2..",   # 1.3: drawn for one in this many, in the second's place (systems/traits.gd)
			"?belonging": {"?notes": "text", "harden": "number:>0", "start_days": "int:0..", "crowd_housemates": "int:0..", "crowd_chats": "number:0..", "crowd_mood": "number:0..", "crowd_most": "int:0..", "?home": "number:0..100"}}],   # 0.41: personality (systems/traits.gd); 0.50: `work`, the share of a day's work they offer (systems/share.gd); 1.3: `belonging` (solitary_trait; systems/hardening.gd)
	"nature": {                              # 0.54.2: the player's nature, earned (systems/nature.gd); data/config/nature.json says what each number does
		"?notes": "text",
		"hold": "number:>0",                 # points a trait is held from...
		"keep": "number:0..",                # ...and kept while it has this many
		"margin": "number:0..",              # held only this far ahead of its opposite
		"stick": "number:0..",               # a held trait counts this much more choosing the strongest
		"max_held": "int:0..",
		"cap": "number:>0",                  # points stop here
		"forming": "number:0..",             # on the Character sheet as "leaning" from here
		"decay_season": "number:0..1",       # the share of the points that fades in a season
		"idle": {"?notes": "text", "grace": "int:0..", "most_a_day": "int:0.."},
		"steady": {"?notes": "text", "hours": "number:>0", "from_days": "int:1..", "more_from": "int:1.."},
		"explore_cells": "int:1..",          # newly seen cells of the map a point of curious
		"discovered_most": "int:0..",        # new things seen at once that count
		"milestone_every": "int:1..",        # a skill milestone every this many levels
		"big_trade": "number:>0",            # a trade this worth (both sides' base worth) is big
		"built_hours": "number:>0",          # a building's points: its labour hours over this...
		"built_most": "number:0..",          # ...to this many
		"deeds": "map:@nature_deed",         # deed (vocab NATURE_DEEDS) -> what it adds to which traits
	},
	"mint": {                                # 0.97 (systems/mint.gd): silver veins, the mint, and coin's worth falling as it is struck; data/config/mint.json says what each number does
		"?notes": "text",
		"veins": ["int:0.."],                # weights of none, one, two (and more) veins on a map
		"vein_tiles": "int:1..",             # rock tiles a vein takes, along the hill's face
		"far": "int:0..",                    # tiles from every village's middle at the least
		"apart": "int:0..",                  # tiles between two veins at the least
		"supply": "number:>0",               # coin's worth x supply / (supply + coin struck on the land)
		"regard": "number:0..",              # a strike: off each angered head's regard of the striker
		"grudge": "number:0..100",           # ...and a grudge of this heat (a fresh one heats an old by half)
		"die_cracks": "number:0..1",         # a die's chance of cracking a strike
		"npc_chance": "number:0..1",         # an NPC head's chance a day of striking (a hash, no draw)
		"npc_margin": "number:0..",          # ...while ten coin are worth this many times the ingot or more
		"npc_reach": "int:0..",              # tiles from home an NPC village digs a vein
	},
	"surplus": {                             # 1.0 (systems/surplus.gd): a village past enough food; data/config/surplus.json says what each number does
		"?notes": "text",
		"enough_days": "number:>0",          # lasting food a head at home that is enough (x the lean-year and store-bent multipliers)
		"taper_days": "number:>0",           # ...and over these many days more the surplus grows to its full (gathering and laying by fall to nothing)
		"useful_skills": ["id"],             # skills a village with a surplus learns when nobody of it has them, in this order
		"has_level": "number:0..",           # a village has a skill from this level...
		"has_gated": "number:0..",           # ...and a skill that must be taught from this
		"lesson_chance": "number:0..1",      # a day's chance (a hash) x the surplus of a paid lesson
		"lesson_hours": "number:>0",         # hours a paid lesson gives
		"fee_per_hour": "number:0..",        # what a lesson costs, an hour, in the teacher's worth
		"reach": "number:>0",                # tiles between villages' middles: a teacher or a trade within it
		"seek_days": "int:1..",              # a seeker walking to their teacher has this long before it is settled at once
		"trade_chance": "number:0..1",       # a day's chance (a hash) x the surplus of a trade with a neighbour short of food
		"trade_share": "number:0..1",        # of the food beyond enough, a parcel at most
		"short_days": "number:>0",           # a neighbour under this many days of lasting food a head is short
		"least_worth": "number:0..",         # a trade worth less than this to either side isn't made
		"rest_days": "int:0..",              # a neighbour is traded with at most this often
		"warmth": "number:0..",              # regard each way between the two households' first people
		"?trade_goods": ["ref:processes"],   # laying by that makes a trade good (cheese), never tapered by the surplus (designer 2026-12-23)
	},
	"hollow": {                              # 0.86 Hollow (systems/hollow.gd): hollow magic's taint on the land, and the descent
		"?notes": "text",
		"full_at": "number:>0",              # taint at severity 1 (every *_at_full below is its effect there)
		"half_life_days": "number:>0",       # taint halves in this many days...
		"rest_per_day": "number:0..",        # ...and this much more goes each day
		"per_drain": "number:0..",           # a hollow cast's taint: per point of its price
		"raise_taint": "number:0..",         # ...and this much more for a raising
		"thrall_taint": "number:0..",        # a thrall's day, on its master's land
		"land_told_at": "number:0..1",       # severity at which a place's land is first told hollowed (history)
		"blight_at_full": "number:0..1",     # + a field's daily blight chance
		"yield_at_full": "number:0..1",      # harvests and wild gatherings x (1 - this)
		"game_at_full": "number:0..1",       # share of the game on its squares that leaves a day
		"feral_push": "number:0..",          # tiles a feral herd's ground moves off it a day
		"dim_at_full": "number:0..1",        # the view: lights x (1 - this)
		"view_fade": "number:>0",            # the view: a tainted place's grey eases to nothing this many tiles outside its land
		"live_hollow": "int:0..",            # a person's mark (0..10000): a day lived in it
		"cast_hollow": "int:0..",            # ...a hollow cast (the caster)
		"drained_hollow": "int:0..",         # ...drained by one (the payer; a tithe shares it)
		"thrall_hollow": "int:0..",          # ...a thrall's day (its master)
		"hollow_fade": "int:0..",            # ...a day out of it
		"less_at_full": "number:0..1",       # food, water and warmth run down x (1 - this x mark)
		"live_accept": "number:0..",         # coming round (0..10000): a day lived in it
		"pull_regard": "number",             # ...those at home thought this well of who have come round
		"pull_per": "number:0..",            # ...pull this much each
		"pull_most": "number:0..",           # ...to this
		"good_accept": "int:0..",            # ...hollow magic did them good (at once)
		"news_accept": "number:0..",         # ...a day carrying word of the old ways from someone trusted
		"news_trust": "int",                 # ...trusted: regard this much
		"covenant_accept": "number:0..",     # ...a day in a village keeping the hollow way
		"accept_fade": "int:0..",            # ...a day with none of it
		"trait_mult": "map:number:>0",       # ...x these traits'
		"faith_slow": "number:>0",           # ...x 1 / (1 + favour / this)
		"suspect_from": "int:0..",           # come round this far: no suspicion forms
		"tithe_at": "int:0..",               # the tithe: among those come round this far
		"tithe_most": "int:2..",             # ...spread over at most this many
		"teach_at": "int:0..",               # friends both this far round pass the art on
		"tell_at": "int:0..",                # this far round: they carry word of the old ways
		"taboo_from": "int:0..",             # this far round: their god's taboo costs favour daily...
		"taboo_daily": "number:0..",         # ...this x how far round
		"let_go_at": "int:0..",              # ...and with no favour left, this far round, they let the god go
		"head_at": "int:0..",                # a head this far round keeps the hollow way
		"move_push": "number:0..",           # Moving: x severity x (1 - accept) against a hollowed home
		"say_from": "number:0..1",           # severity from which people speak of the land
		"say_accept": "int:0..",             # ...as resting, not sick, this far round
		"ash_seed_most": "int:0..",          # ash seed a dead crop cleared from fully hollowed ground leaves
		"thrall_fields": "int:0..",          # fields a thrall weeds a day at its master's home
	},
	"balance": {                             # 0.50: magic's price falls on the land (systems/strain.gd; design 4.2.2 "magic requires balance")
		"?notes": "text",
		"per_drain": "number:0..",           # strain a cast leaves on the land: per point of its price (every need it drains)
		"reach": "int:0..",                  # tiles beyond a place's area that are its land (a cast further out strains nobody's)
		"half_life_days": "number:>0",       # left alone, the land's strain halves in this many days...
		"rest_per_day": "number:0..",        # ...and this much more goes each day (so a little casting never builds up)
		"felt_from": "number:0..",           # strain below this does nothing; severity rises from 0 here...
		"full_at": "number:>0",              # ...to 1 here (each effect below is its value at severity 1)
		"cost_at_full": "number:0..",        # a cast's price is x(1 + this x severity)
		"awry_at_full": "number:0..1",       # the chance a cast goes awry (price paid, nothing done), x severity
		"draws_from": "number:0..1",         # severity from which the land also draws on someone near the caster...
		"draw_at_full": "number:0..1",       # ...with this chance at severity 1 (rising from 0 at draws_from)...
		"draw_share": "number:0..1",         # ...taking this share of the cast's main price from them
		"crop_slow_at_full": "number:0..1",  # a growing crop loses this share of a day's growth each day, x severity
		"crop_fail_at_full": "number:0..1",  # and sours (fails) with this chance a day, x severity squared
		"animal_loss_at_full": "number:0..1",   # each kept animal sickens and dies with this chance a day, x severity squared
		"restless_from": "number:0..1",      # severity from which the dead are restless...
		"restless_at_full": "number:0..1",   # ...a night's chance they walk at severity 1 (rising from 0 at restless_from)...
		"restless_most": "int:1..",          # ...this many at most (one, more as it worsens), and only where the dead are buried
		"dead": {                            # 1.6: who walks, as what, and after whom (systems/restless.gd)
			"?notes": "text",
			"hp_from": "number:0..",         # their HP is x(this + severity) what they had in life
			"reach": "int:1..",              # tiles they go after someone
			"hated_from": "number:-100..0",  # regard at death at or below this: an enemy
			"loved_from": "number:0..100",   # ...at or above this: loved
			"hold_hours": "number:0..",      # a shut door holds this long a point of the building's security
			"one_in": "int:1..",             # the night ends once one in this many of the village is dead
			"scare": "number:0..100",        # rest and safety lost to a night with the dead at the door...
			"scare_mood": "number:-100..0",  # ...and mood
			"breeds_from": "number:0..1",   # share of a kind's full numbers below which taking more is past what breeds back
			"from_tiles": "int:4..",         # how far off dead game rises
			"game": "map:@dead_game",        # by kind (config wildlife's kinds)
		},
		"read_level": "number:0..",          # magic level at which someone reads the land's strain before it shows
		"cut_back_from": "number:0..1",      # a household that knows its land this strained casts only for need (a hurt, a fight)
		"rite_from": "number:0..1",          # ...and from this severity it tends the land (the tend_land spell, 0.58)
		"rite_restores": "number:0..",       # strain a tending (0.58: the tend_land spell) takes off, x(1 + rite_per_level x magic level)
		"rite_per_level": "number:0..",
		"shrine": "ref:structures",          # the standing stones: a place with them in its land heals faster...
		"shrine_recovery_mult": "number:1..",   # ...its half-life divided by this...
		"shrine_rite_mult": "number:1..",    # ...and a rite kept beside them counts this many times
		"shrine_from": "number:0..1",        # a household that knows its land this strained raises them
	},
	"bands": {                               # 0.77: bands grow teeth (systems/bands.gd)
		"?notes": "text",
		"cap": "int:2..",                    # a band this big splits (or takes nobody more)
		"most": "int:1..",                   # at most this many camping bands on the map
		"demand": {                          # tribute
			"?notes": "text",
			"least": "int:2..",              # a band this big or bigger asks
			"reach": "number:>0",            # of villages within this many tiles of its camp
			"outnumber": "number:>0",        # its strength this many times the village's forewarned night strength
			"chance": "number:0..1",         # a day
			"rest_days": "int:0..",          # before it asks the same village again
			"first_days": "int:0..",         # no demand before this day of a world
		},
		"recruit": {                         # growing
			"?notes": "text",
			"reach": "number:>0",            # the discontented within this many tiles of its camp
			"mood_below": "number:0..100",
			"belonging_below": "number:0..100",
			"chance": "number:0..1",         # a day, fed and winning...
			"renown": "number:0..",          # ...x(1 + this x the leader's renown)
		},
		"scatter": {                         # beaten
			"?notes": "text",
			"days": "int:1..",               # for this many days after a fight lost...
			"chance": "number:0..1",         # ...each but the leader leaves with this chance a day
		},
		"renown": {
			"?notes": "text",
			"won": "int:0..", "paid": "int:0..", "lost": "int:0..",   # the leader's renown up for a raid won or tribute paid, down for a fight lost
			"most": "int:1..",
			"awe": "number:0..",             # a head's will to fight a band less this x the leader's renown
		},
		"loot": {
			"?notes": "text",
			"coin": "int:0..",               # coin a raider takes, unwatched
		},
		"spend": {
			"?notes": "text",
			"food_days": "number:0..",       # a band with less food than this a head buys some
			"markup": "number:1..",          # x a far place's worth, in whole coin
			"most": "int:0..",               # coin a day at most
		},
		"regard": "number:0..",              # a head's will to fight less this x their regard of the band's leader
		"?revenge": {                        # 0.87: the survivors of a razed village, banded, come for the razer (systems/bands.gd)
			"?notes": "text",
			"grudge": "number:0..100",       # each holds a grudge this hot against the razer when the band forms
			"raid_days": "int:1..",          # every so many days its raid is turned on the razer's village, hungry or not
			"sight": "int:1..",              # tiles: one of it who sees the razer (near the player) sets on them
			"stalk_reach": "number:>0",      # the razer away from home within this many tiles of the camp is followed
			"stalk_tiles": "int:1..",        # tiles an hour one of it away from the player closes on them
			"raze": "bool",                  # a raid of theirs that gets through on the razer's village puts it to the torch
			"raze_grudge": "number:0..100",  # ...and a band's leader or a war party's head with a grudge this hot against someone living there...
			"?raze_chance": "number:0..1",   # ...this often
		},
	},
	"margin": {                              # 0.50: the margin (systems/land.gd, years.gd, share.gd)
		"?notes": "text",
		"land": {                            # wild yields fall with harvesting pressure per area
			"?notes": "text",
			"cell": "int:4..64",             # the side of a square of land, tiles
			"tags": ["string"],              # the terrain tags whose gathering is the living land's (not rock or ore)
			"recovery_days": "number:>0",    # how long the land remembers being worked (a fading memory)
			"?recovery": "map:number:>0",    # process -> its own
			"half_take_regrows": "number:>0",   # rounds a tile bears a day at half yield: this / the process's regrowth days...
			"?half_take": "map:number:>0",   # ...or, process -> its own
			"power": "number:>0",            # how sharply yields fall past it
			"floor": "number:0..1",          # the least share a worked-out square still gives
			"accept": "number:0..1",         # ground near at hand is taken while it gives this share of its best
			"range": "int:1..",              # how far, tiles, someone will go for better ground
			"free_tiles": "number:0..",      # the abstract tiers: ground this near home costs no extra time
			"travel_tiles": "number:>0",     # ...and each this many tiles beyond costs as much again
		},
		"years": {                           # lean and good years, shared across the region
			"?notes": "text",
			"persist": "number:0..1",        # a season's likeness to the one before
			"land": "number:0..",            # wild yields x (1 + this x z)
			"crops": "number:0..",           # harvests x (1 + this x z)
			"least": "number:0..1",          # the multipliers' bounds
			"most": "number:1..",
			"?ramp_days": "number:0..",      # a new world's luck grows to its full size over these first days
			"cold_c": "map:number",          # season -> degrees warmer per unit of z (colder in a lean one)
			"lean_at": "number",             # z at or below which a season is foretold lean
			"good_at": "number",             # and at or above which, good
			"store_more": "number:0..",      # a household puts this x |z| more by when a lean one is foretold
		},
		"share": {                           # pulling your weight (bonds)
			"?notes": "text",
			"days": "number:>0",             # the rolling figure's memory, days (and a newcomer's grace before it is judged)
			"age_from": "number:0..", "age_full": "number:0..", "old_from": "number:0..", "old_to": "number:0..",
			"idle_share": "number:0..1",     # below this x (n - 1) / n of their fair share they are idle
			"carry_share": "number:1..",     # above this x it they carry the house
			"grumble": "number:0..",         # regard a day each housemate thinks less of an idler, at most
			"praise": "number:0..",          # and more of one who carries the house
			"ask_after": "int:1..",          # idle days before someone asks them to do their share
			"turn_out_after": "int:1..",     # idle days before they may lose their place
			"turn_out_regard": "number:-100..100",   # if the household thinks less than this of them
			"asked_days": "int:0..",         # how long being asked makes someone try
			"fire_feed_hours": "number:0..", # work counted for each fuel fed to a fire at home
		},
	},
	"trouble": {                             # 0.50: trouble that keeps pace with what a place has (systems/trouble.gd, story.gd, grudges.gd)
		"?notes": "text",
		"budget": {"first_days": "int:0..", "base": "number:0..", "per_sqrt_thousand": "number:0..", "people": "number:0..",
				"per_year": "number:0..", "years_most": "number:0..", "most": "number:>0", "fire_chance": "number:0..1", "quiet_per_point": "number:0.."},
		"known_days": "number:>0",           # word of what a place holds spreads over about this many days
		"paid_known": "number:0..",          # a band paid off: word that they pay (known goods + this x the payment)
		"feared": "number:0..1",             # a band beaten off: word that they fight (known goods x (1 - this))
		"costs": "map:number:>0",            # incident -> points
		"weights": "map:number:0..",         # incident -> how likely, among those that could come
		"rest_days": "map:int:0..",          # incident -> days before the same comes to the same place again
		"greedy_goods_least": "number:0..",  # goods worth this much before a greedy band bothers
		"band": {"least": "int:1..", "most": "int:1..", "share": "number:0..", "greed": "number:0..", "greed_per_head": "number:>0",
				"share_most": "number:>0", "spears_from": "number:0.."},
		"demand_share": "number:0..1",       # a band asks this share of the goods
		"demand_least": "int:0..",
		"clash": {"roused": "number:0..1", "forewarned": "number:0..1", "lead": "number:0..", "ward_armour": "number:0..",
				"ward_covers": "int:0..", "def_death": "number:0..1", "def_hurt": "number:0..1", "raid_death": "number:0..1",
				"take_most": "number:0..1", "take_per_raider": "number:0..", "wall_most": "number:0..",
				"?aura_armour": "number:0..", "?aura_covers": "int:0..", "?aura_nerve": "number:0..", "?blows": "int:0.."},   # 0.64: auras the defenders could hold (Trouble._with_auras); 1.2: blows a fighter lands and takes in a clash by the numbers (Tools.wear_in_fight)
		"secure": {"from": "number:0..", "span": "number:>0", "most": "number:0..1"},   # a store's `security` keeps this share from a raider
		"watch": {"from_hour": "int:0..23", "until_hour": "int:0..23", "least": "int:0..", "per_people": "int:1..", "most": "int:0..",
				"catch": "number:0..1", "days": "int:1.."},
		"help": {"reach": "int:0..", "share": "number:0..1", "regard": "number:-100..100"},
		"decide": {"odds": "number:0..", "cost": "number:0..", "cost_at": "number:0..", "bold": "number", "timid": "number", "caring": "number",
				"ambitious": "number", "grudge": "number", "tribute": "number", "noise": "number:0..", "overthrow": "number:0.."},
		"grudge": {"kin_killed": "number:0..100", "band_killed": "number:0..100", "caught": "number:0..100", "robbed": "number:0..100",
				"driven_off": "number:0..100", "per_raider_lost": "number:0..", "fade_per_day": "number:0..", "act_at": "number:0..100",
				"act_chance": "number:0..1", "peace_chance": "number:0..1", "peace_worth": "number:0..", "recruit_per_day": "number:0..",
				"return_at": "number:0..100", "return_rest_days": "int:0..", "returns_most": "int:1..", "foes_most": "int:0..", "humbled": "number:0..100"},
	},
	"news": {                                # 0.38: word gets around (systems/news.gd; design 4.4)
		"price_items": ["ref:items"],        # the staples whose prices people tell each other
	},
	"trade": {                               # barter by need and scarcity (Slice 5, systems/trade.gd; design 4.4)
		"base_value": "number:0..",          # worth per kg of an item nothing else values (a pole's wood)
		"coin_value": "number:>0",           # what one of any item tagged "coin" is worth, to everyone
		"?fresh_floor": "number:0..1",       # 0.53 (Trade.fresh_mult): what a thing about to rot is worth against a fresh one
		"scarcity": "number:0..",            # k in 1 + k / (1 + days of the property in the place's stores, per person)
		"rumour_at": "number:1..",           # food's scarcity factor at which word of prices reaches the player
		"want": {"full_at": "number:0..100", "max": "number:1.."},   # a need at full_at or above wants 1×; at 0, max×
		"property_value": "props",           # worth per point of each property, at want 1 and nothing scarce
		"material_value": "map:@worth",      # item id -> worth: materials valued by what they build
		"gear_value": {"armour": "number:0..", "damage": "number:0.."},   # per point of armour; per point of average damage
		"seed_value": "number:0..",          # a seed's share of its crop's harvest (per seed sown)
		"daily_use": "props",                # units of a property one person uses a day, where no need says (fuel)
		"opinion_divisor": "number:>0",      # accepted when given >= asked × (1 − opinion / this): friends give a little
		"pleased_at": "number:1..",          # given this many times what's needed and they're pleased
		"trade_opinion": "number:0..",       # how much a trade warms each side to the other
		"?held": "number:0..",               # 0.50.3: k in 1 / (1 + k x (held - people) / people): gear, clothes, tools and kept animals beyond one a head are worth less
		"?animal_days": "number:0..",        # 0.50.3: a kept animal is worth this many days of its product (to whoever values it), and its drops
		"?mouser_worth": "number:0..",       # 0.50.3: and this a point of `mouser` (a cat's keep)
		"?plenty_days": "number:0..",        # 0.71 (systems/pricing.gd): days of a property a head past which a full larder wants more less (0: never)
		"?glut": "number:0..",               # 0.71: k in 1 / (1 + k x (days - plenty) / plenty) past plenty_days
		"?rot_floor": "number:0..1",         # 0.71: what food is worth that would rot before the household could eat it
		"?need": {"?build": "number:0..", "?feed": "number:0..", "?variety": "number:0..", "?round": "number:0.."},   # 0.71: x(1 + this x how short) on what makes up a household's shortfall
	},
	"mapgen": {                              # 0.56: a new world's map made from its seed, by systems/mapgen.gd; data/config/mapgen.json says what each number does
		"?notes": "text",
		"size": ["int:64.."],                # [width, height] of a made map
		"edge_band": "int:1..",              # tiles of deep forest at the map's edge
		"villages": "int:0..",               # villages besides the homestead and the hermitage
		"apart": "int:20..",                 # tiles between villages' middles at least (the spacing tried first)...
		"apart_least": "int:20..",           # ...and the least it is brought down to when the land won't take them all
		"hills": ["int:0.."], "meres": ["int:0.."], "rivers": ["int:0.."],   # [least, most] of each on a whole map
		"ford_every": ["int:4.."],           # [least, most] tiles of river between its natural fords
		"ruins": "map:int:0..",              # ruin structure -> how many
		"food": ["ref:items"],               # the kept foods a village's stores begin with...
		"food_each": "int:0..",              # ...this many a head, shared among them
		"fuel": ["int:0.."],                 # [least, most] firewood in a hut's store
		"hermitage": {"skills": "map:@skill_level", "spells": ["ref:spells"], "lore": ["enum:LORES"], "kit": ["@stack"], "stores": ["@stack"]},
		"kinds": [{"id": "id", "weight": "number:>0", "land": "map:number:0..",   # land: grass, meadow, forest, berries, reeds, water, rock, ore -> how much the kind looks for it
			# 0.93 (systems/siting.gd): what the kind wants of its site (lands: Siting.LANDS), how it is laid out, the Strike Out hint's words
			"?site": {"look": "enum:VILLAGE_LOOKS", "?wants": "map:number", "?near": "map:int:1..", "?least": "map:number:0..1", "?within": "int:4..",
				"words": "string", "why": "string"},
			"peoples": "map:number:>0", "folk": ["int:1.."], "huts": "int:1..",
			"build": ["ref:structures"], "?livestock": [{"animal": "ref:animals", "qty": "int:1.."}],
			"skills": "map:@skill_level", "?teaches": "map:@skill_level", "?attributes": {"?strength": "int:6..16", "?dexterity": "int:6..16", "?willpower": "int:6..16"},
			"traits": ["id"], "?plans": ["ref:structures"], "?spells": ["ref:spells"], "?kit": ["@stack"], "stores": ["@stack"]}],
		"passers_by": {"names": ["string"], "kit": ["@stack"], "?colour": "colour", "?skills": "map:@skill_level", "?seasons": ["enum:SEASONS"]},
	},
	"far": {                                 # the wider world beyond the map's edges (Slice 7, systems/far.gd; design 4.2.1 Tier 3)
		"?notes": "text",
		"count": ["int:1.."],                # [fewest, most] far settlements a world is founded with
		"gates": ["id"],                     # the map gates they lie beyond (map.json `gates`; a map without them gets its edges)
		"names": ["string"],                 # at least as many as the most there can be
		"distance_days": ["int:1.."],        # [nearest, furthest], in days' travel: the further, the fewer traders
		"people": ["int:1.."],               # [smallest, largest]: its people at the founding, and the land's capacity
		"start_food_days": ["int:0.."],      # [least, most] days of food per person in its store at the founding
		"store_days": "int:1..",             # the most its store holds, in days per person
		"harvest": "map:@worth",             # season -> days of food a working person brings in a day
		"harshness": ["number:-1..1"],       # [mildest, harshest]: a place's own climate, added to each hard season's chance
		"conditions": "map:@far_condition",  # hard seasons: one roll at each season's start; `harvest` multiplies that season's
		"kinds": "map:@far_kind",            # what a place makes more of than it needs (a trader's pack), and what it wants
		"plenty_days": "int:1..",            # days of food per person above which it grows (and sends more traders)
		"grow_chance_per_day": "number:0..1",
		"hungry_days_before_leaving": "int:1..",
		"leave_chance_per_day": "number:0..1",   # once hungry that long: one person a day gives up on it
		"migrant_share": "number:0..1",      # of those who leave, how many come down the road to the map
		"?migrant_place_cap": "int:1..",     # a map village with this many people takes no more from the road
		"?migrant_rest_days": "int:0..",     # and at most one far migrant per village in this many days
		"?band": {                           # 0.19: a place hungry this long may send a band up its road
			"hungry_days": "int:1..", "min_people": "int:3..", "chance_per_day": "number:0..1",
			"size": ["int:2.."],             # [fewest, most] who come together
			"rest_days": "int:0..",          # between bands from one place
			"arrive_food": "number:0..100",  # their food need as they step onto the map
		},
		"resettle_after_days": "int:1..",    # an abandoned place is settled again after this long
		"rumour_days": "int:1..",            # word from a far place is heard this long after a traveller from there arrived
		"trader": {
			"names": ["string"], "?colour": "colour", "skills": "map:@skill_level",
			"kit": ["@stack"],               # what they wear and eat on the road (not for sale in a village's dealings)
			"?remedies": ["@stack"],         # 0.89: doses every trader brings to sell, whatever their home makes (systems/remedies.gd)
			"chance_per_day": "number:0..1", # per far place, on an average day (x by_season, x surplus_mult in plenty, less with distance)
			"by_season": "map:@worth",
			"surplus_mult": "number:0..",
			"arrive_hour": "int:0..23",
			"stops": "int:1..",              # settlements nearest the gate they call at (then the player's home, then back)
			"stay_hours": "int:1..",
			"made_worth": "number:0..",      # what their home makes is worth this much of its plain worth to them
			"wanted_worth": "number:0..",    # and what it wants, this much
			"margin": "number:1..",          # a village deals when one side values a thing this many times the other's worth
			"keep_food_days": "number:0..",  # a village sells food only above this many days of it per person
		},
	},
	"tongues": {                             # 0.93: naming cultures (systems/tongues.gd; data/config/tongues.json)
		"?notes": "text",
		"order": ["string"],
		"default": "string",
		"list": "map:@tongue",
	},
	"newcomers": {                           # the characters a new playthrough sends to the homestead (design 4.11)
		"names": ["string"],
		"age_years": ["int:16..90"],         # [youngest, oldest]
		"kit": ["@stack"],
		"?cold_kit": ["@stack"],             # 0.45: also brought by anyone arriving in the cold still dressed for summer (Newcomer.dress_for_season)
		"skills": "map:@skill_level",        # each newcomer gets these, plus one more at random
		"?colour": "colour",
	},
	"tiers": {
		"bubble_radius": "int:5..",          # full detail within this many tiles of the player character
		"hysteresis": "int:0..",             # and out to radius + this before dropping back, so no flicker at the edge
		"away_card_hours": "number:0..",     # coming home after at least this long away shows "while you were away"
		"?asleep_radius": "int:0..",         # 0.46: while the player sleeps (nothing hostile near), the bubble is this small
		"?far_radius": "int:1..",            # 0.49: a village further than this lives a day at a time (tier 3: systems/tier3.gd)
		"?far_hysteresis": "int:0..",        # and goes only once past radius + this
	},
	"combat": {
		"round_seconds": "int:5..",          # how often a combatant acts (a multiple of Sim.TICK)
		"base_hp": "int:1..",                # Cairn HP for people: guard, back quickly with rest
		"rest_hp_per_hour": "number:0..",
		"strength_recover_per_day": "number:0..",
		"morale_check_losing_ratio": "number:0..1",   # a side at this fraction of its starting fighters checks morale
		"ally_joins_within": "int:0..",      # tiles
		"injury_chance_on_critical": "number:0..1",
		"?strike_seconds": "int:5..",        # 0.43: a blow at most this often (people and beasts); rounds (moving, deciding) stay round_seconds
		"?stun_chance": "number:0..1",       # 0.43.1: the chance a stunning weapon's critical dazes (the club)
		"?charge_mult": "number:1..",        # 0.43: people close on a foe this many times their walking pace (a run); backing off and fleeing stay at a walk
		"?beast_charge_mult": "number:1..",  # 0.66: a beast charging whoever hurt it (a boar) runs at this many times its walk (charge_mult when left out)
		"?flee_mult": "number:1..",          # 0.66: people running from a fight (Flee, a broken nerve) run at this many times their walking pace (1: a walk)
		"?let_the_broken_go": "bool",        # 0.66: with friends about, a foe running in panic is let go (not chased), and a fight of only such foes is over
		"?morale_at_no_hp": "bool",          # 0.66: a person brought to HP 0 checks their nerve once a fight (as a beast does at first blood)
		"?morale_first_loss": "bool",        # 0.66: a side checks its nerve at its first loss too (one fallen or broken away), not only at half
		"?shot_seconds": "int:5..",          # 0.66: a shot or a bolt at most this often (the reload, the draw); strike_seconds when left out
		"?elders": {                         # 0.72 (systems/elders.gd): past chronicle.old_age[0] (by the people's lifespan), a year at a time...
			"strike_per_year": "number:0..",  # ...the time between blows and shots x(1 + this a year)...
			"strike_most": "number:1..",      # ...to at most this
			"hp_years_a_point": "number:>0",  # a point off the most HP every this many years...
			"hp_least_share": "number:0..1",  # ...never below this share of it
		},
		"?tuning": {"?attack_speed": "number:>0", "?charge_speed": "number:>0"},   # 0.66: knobs over the above (Combat.tune; 1.0 as tuned): blows and shots sooner, charges further a round. The Arena's sliders set world.tuning over these
		"?team": {                           # 0.44: fighting together (systems/team.gd; its DEFAULTS for any left out)
			"?wait_rounds": "int:0..", "?alone_power": "number:0..", "?screen_within": "int:2..", "?exposure_min": "number:0..",
			"?cover_within": "int:1..", "?focus_hurt": "number:0..", "?focus_on_exposed": "number:0..", "?focus_shared": "number:0..", "?focus_stick": "number:0..",
		},
		"real_seconds_per_round": "number:0..",  # the screen slows the clock to this a round while the player is in a fight (0: no slowing)
	},
	"spoilage": {
		"outdoors_mult": "number:0..",       # damp: food out in the open (not under a roof) spoils this much faster
		"by_temperature": ["@temp_mult"],    # [C, multiplier] points, coldest first; in between is interpolated
	},
	"couples": {                             # 0.70: a couple in every village (systems/couples.gd); data/config/couples.json says what each number does
		"?notes": "text",
		"skip_places": ["string"],           # map place ids that are not villages for this (the hermitage)
		"regard": "number:0..100",           # a pair made thinks at least this of each other
		"settler_age_years": ["int:16.."],   # [youngest, oldest] of a couple come from away
	},
	"partners": {                            # 0.56: partners from far away (systems/settling.gd); data/config/partners.json says what each number does
		"?notes": "text",
		"known_days": "number:0..",          # days of road from home that are country they know
		"half_days": "number:>0",            # ...past which strangeness is d / (d + this)
		"walk_hours_a_day": "number:>0",     # a day's road on the map, at the clock's walking pace
		"regard_far": "number:0..",          # more regard to ask them to come, at strangeness 1
		"chance_far": "number:0..1",         # their yes x (1 - this x strangeness)
		"weigh": "number:0..",               # ...+ this x (what draws them here - what holds them there)
		"?wait_hours": "int:0..",            # 0.57: a trader calling at their partner's home waits this long for them to be home...
		"?stay_after_hours": "int:0..",      # ...then stays this long with them (or the trader's usual stay, if longer)
		"partner_pull": "number:0..",        # the draw of a partner who asks
		"friend_pull": "number:0..",         # ...of a friend
		"far_ties": "number:0..",            # what holds someone at a far place, beyond its store
		"far_bed_fire": "number:0..",        # a far home's bed and hearth, taken as read
		"settle_days": "number:>0",          # days of settling in, at strangeness 1
		"homesick_belonging": "number:0..",  # belonging lost a day, homesick in full
		"homesick_mood": "number:0..",       # mood lost, homesick in full
		"leave_rate": "number:0..1",         # a day's chance of going home, homesick in full and wholly unhappy
		"cool_days": "int:1..",              # partners apart this long cool
		"lapse_days": "int:1..",             # ...and this long, the partnership fades
		"cool_per_day": "number:0..",        # regard lost each way a day while cooling
		"visit_chance": "number:0..1",       # villagers apart see each other, a day
		"ask_per_day": "number:0..1",        # ...and one asks the other to come and live together, a day
		"abroad_trader_mult": "number:0..",  # a far place where someone's partner lives sends traders (1 + this) x as often
		"?more_traits": ["string"],          # 0.85: someone holding every one of these traits may have more than one partner...
		"?more_most": "int:1..",             # ...up to this many (one such household a village; the player: no bar)
	},
	"repute": {                              # 0.59: reputation (systems/repute.gd); data/config/repute.json says what each number does
		"?notes": "text",
		"full": "number:>0",                 # a name at its strongest
		"least": "number:0..",               # a name this strong or more is told as news
		"fade_days": "number:>0",            # a weak name fades to nothing in this many days from the last deed...
		"fade_days_full": "number:>0",       # ...one at full in this many
		"first_most": "number:0..100",       # what hearsay alone can set a stranger's regard to, either way
		"nudge_per": "number:>0",            # someone who knows them already: a point of regard for this much of a name's worth...
		"nudge_most": "number:0..100",       # ...at most this, once a piece
		"shun_at": "number:-100..100",       # a stranger whose hearsay regard is this low shuns them
		"watch_tiles": "int:1..",            # ...and sees a thief they have heard of from this far off
		"see_tiles": "int:1..",              # who saw a deed done: within this many tiles
		"near_tiles": "int:0..",             # a deed this near a village (its area) is that village's to tell of
		"carried": "int:1..",                # names one person carries, besides their news
		"chat_tells": "int:0..",             # names passed each way in a chat, besides the news
		"seek": {"from": "number:0..", "hours": "int:1..", "help_from": "number:0..", "help_chance": "number:0..1", "help_hours": "number:0.."},
		"deeds": [{"id": "id", "good": "bool", "regard": "number:-100..100", "?least": "number:0..", "?bents": "map:number", "as": "string", "verb": "string",
				"says": "string", "?greet": "string", "?notes": "text"}],
		"sources": [{"event": "id", "deed": "id", "by": "string", "?for": "string", "?at": "string", "points": "number:0..",
				"?away": "bool", "?seen": "bool", "?scale": "enum:REPUTE_SCALES", "?victim": "enum:REPUTE_VICTIMS", "?trade": "enum:REPUTE_TRADES",
				"?match": "map:string", "?gives": {"?items": ["ref:items"], "?tags": ["string"], "?graded": "bool"}, "?notes": "text"}],
	},
	"worship": {                             # 0.60: the day of prayer (systems/worship.gd); data/config/worship.json says what each number does
		"?notes": "text",
		"theme": "id",                       # the theme whose lean brings people (themes.list)
		"week_days": "int:1..",              # a village keeps one day in this many
		"from_hour": "int:6..16",            # the call goes out at this hour...
		"spread_minutes": "int:0..59",       # ...plus each village's own minute, up to this
		"minutes": "int:15..240",            # how long they stand at it
		"reach": "int:1..",                  # tiles from the house of prayer that count as there
		"attend_lean": "number:0..",         # the chance to come: this x one's own lean to the theme (0..2)...
		"attend_village": "number:0..",      # ...+ this x the village's worship effect
		"attend_most": "number:0..1",
		"?god_pull": "number:0..1",          # 1.7: a god's follower is called too, and the call is a goal of this much...
		"?god_pull_favour": "number:0..1",   # ...+ this x their favour (0..1)
		"?day_work": "number:0..1",          # where no hour is lived: they come when it pulls harder than this
		"open_air": "number:0..",            # a gathering with no house of prayer is worth this much
		"alone": "number:0..",               # a prayer alone at a house of prayer
		"company": "number:>0",              # others present at which company counts half
		"company_share": "number:0..1",      # the share of a gathering's worth that is the company
		"fresh_days": "int:0..",             # a keeping counts in full this long...
		"fade_days": "int:1..",              # ...then fades to nothing over this long
		"regard": "number:0..100",           # each way between those who kept it together
		"regard_people": "int:0..",          # the first this many present warm to each other
		"tie": "number:0..",                 # Moving: home holds this much more x one's keeping
		"hold": "number:0..1",               # Exodus: the wish to leave x 1 - this x one's keeping
		"view": "number:0..",                # a keeping counts this much toward the theme in a view's aims
		"pray_hours": "number:>0",           # the player's prayer alone takes this long
		"per_gathering": "int:0..",          # quarters toward the aim to keep the faith
		"per_prayer": "int:0..",
	},
	"spellcraft": {                          # 0.82: spells grow with use, and cool between casts (systems/magic.gd); data/config/spellcraft.json says what each number does
		"?notes": "text",
		"cast_xp": "int:1..",                # XP a cast earns in that spell
		"first": "int:1..",                  # the XP of a spell's first modifier...
		"ratio": "number:>1",                # ...and each next one's, x this
		"per_level": "number:0..",           # XP a level of magic in every spell known, given once to the casters of an older world
		"per_minute": "int:1..",             # cooldown rounds off a minute out of a fight
		"?failed_cost_days": "int:1..",      # 0.94: a failed experiment's lasting cost wears off after this many days
	},
	"gods": {                                # 0.81: the six gods and faith (systems/gods.gd); data/config/gods.json says what each number does
		"?notes": "text",
		"weigh_days": "int:1..",             # each person weighs their faith again on their own day in this many
		"turn_chance": "number:0..1",        # ...with this chance
		"hold": "number:0..",                # the god they follow counts this much more...
		"hold_per_favour": "number:0..",     # ...+ this x favour
		"godless": "number:0..",             # no god's weight, before traits and aims
		"pull_regard": "number:-100..100",   # people at home thought this well of or better pull toward their god
		"pull_per": "number:0..",            # x (1 + this) each...
		"pull_most": "number:1..",           # ...to at most this
		"favour_most": "int:1..",
		"fade": "number:0..1",               # favour falls this share of itself a day
		"per_offering": ["int:0.."],         # favour an offering gives, by the shrine's level (sticks, shrine, temple)
		"per_prayer": "int:0..",             # a day of prayer kept, or a prayer alone
		"spare_days": "number:0..",          # a household offers only with this many days of food a head
		"answer_chance": "number:0..1",      # a day, at full favour
		"answer_cost": "int:0..",
		"answer_days": "int:1..",
		"answer_mult": "number:1..",         # yield or pace in the god's skills while answered
		"answer_nerve": "int:0..",
		"answer_mood": "number:0..",
		"taboo_favour": "int:0..",
		"taboo_mood": "number",
		"taboo_hours": "number:>0",
		"taboo_regard": "number:0..",
		"bare_below": "number:0..1",         # gathering where the land gives less than this is working it bare
		"?rot_store_most": "int:1..",        # 0.95: portions rotting in a household's stores in one day that break the Sower's taboo
		"belonging_per": "number:0..",
		"belonging_company": "number:>0",
		"belonging_alone": "number:0..",
		"pact_lean": "number:0..",
		"levy_lean": "number:0..",
		"move_chance": "number:0..1",
		"build_at": "int:1..",
		"raise_at": ["int:0.."],             # followers at home to raise a shrine of each level to the next
		"shrines": ["ref:structures"],       # the stick shrine, the shrine, the temple
		"godless_traits": "map:number:>0",
		"godless_aims": "map:number:>0",
		"?every_taboo": "string",  # 0.85 (the designer: "make dark magic taboo for every god"): a taboo every god holds
		"?every_taboo_words": "string",
		"?godless_prayer_words": ["string"],  # 0.85: a prayer's line for one who follows no god
		"list": [{"id": "id", "label": "string", "of": "string", "?notes": "text",
				"taboo": "enum:GOD_TABOOS", "taboo_words": "string",
				"answer": {"kind": "enum:GOD_ANSWERS", "?skills": ["ref:skills"]}, "answer_words": "string",
				"?prayer_words": ["string"],       # 0.85: a prayer's line, one by a hash (Gods.prayer_line)
				"offerings": ["ref:items"], "traits": "map:number:>0", "aims": "map:number:>0"}],
	},
	"services": {                            # 0.59: services offered to a village (systems/services.gd); data/config/services.json says what each number does
		"?notes": "text",
		"skill_least": "number:0..",         # a skill at this level can be offered
		"npc_skill_least": "number:0..",     # ...and a villager offers it at this
		"hours_healer": "int:1..",           # a pledge is kept within this many hours, by kind
		"hours_hunter": "int:1..",
		"hours_builder": "int:1..",
		"hours_smith": "int:1..",
		"hours_caster": "int:1..",
		"hunt_days": "number:0..",           # food a head under this wants a hunter...
		"hunt_days_cold": "number:0..",      # ...in autumn and winter
		"bring_least": "int:1..",            # game asked for, at least...
		"bring_most": "int:1..",             # ...and at most
		"labour_most": "int:1..",            # hours on a plan asked of a builder, at most
		"forge_most": "int:1..",             # things asked of a smith, at most
		"guard_fighter": "number:0..",       # a hunter drives off what prowls near with this much fight (Threat.fighter)
		"regard_asked": "number:0..",        # kept: what the one it was agreed with thinks of you, x urgency x worth
		"regard_house": "number:0..",        # ...each of the household
		"worth_ref": "number:>0",            # goods worth this to them are worth 1
		"worth_least": "number:0..",
		"worth_most": "number:0..",
		"goods_chance": "number:0..1",       # the chance of goods as well, at full spare
		"goods_worth": "number:0..",         # ...worth this x urgency x worth
		"spare_from_days": "number:>0",      # food a head past this is to spare (full at twice it)
		"broken_asked": "number:0..",        # a pledge broken
		"broken_house": "number:0..",
		"npc_chance": "number:0..1",         # a villager's day's chance to serve a neighbour, x urgency
		"npc_reach": "int:1..",              # tiles between villages
		"serve_hour": "int:0..23",           # villagers' offers are made in this hour, a place at its minute
	},
	"exodus": {                              # 0.52: groups leave crowded villages (systems/exodus.gd); data/config/exodus.json says where the numbers come from
		"?notes": "text",
		"soft_cap": "int:1..",               # a village's people past which it is crowded (the biggest household the phone carries smoothly in full detail)
		"full_at": "int:2..",                # ...fully crowded at this many
		"world_ceiling": "int:1..",          # the world's living past which nobody founds anew: groups go to the city
		"?slow_from": "number:0..",          # 0.53: births and arrivals from beyond the map slow from this share of the ceiling...
		"?slow_least": "number:0..1",        # ...to this share of their chance...
		"?slow_least_at": "number:0..",      # ...at this share of the ceiling and past it (Exodus.slow)
		"max_villages": "int:1..",           # places on the map, the map's own and those founded, at most
		"min_people": "int:1..",             # a village smaller than this never sheds a group (it builds and makes do)
		"keep_at_least": "int:1..",          # a group never leaves fewer than this behind
		"beds": "number:0..",                # pressure from those without a bed (beyond the first), as a share of the village
		"food": "number:0..",                # ...from food short of food_days_ok days a head (0 at it, this at none)
		"food_days_ok": "number:>0",
		"work": "number:0..",                # ...from the land about it worked out: its yield under work_ok of untouched ground
		"work_ok": "number:>0",
		"work_processes": ["ref:processes"], # the gatherings whose yield is the village's prospects
		"strain": "number:0..",              # ...from magic's strain on its land (systems/strain.gd), at full severity
		"?world": "number:0..",              # ...and with the world past its ceiling (full a quarter of it further on), by the village's size
		"comfort_stage": "number:0..",       # each stage of Comfort's (wanting, discontent) adds this share to the pressure someone feels
		"ties_hold": "number:0..",           # what holds them (Moving.ties) takes this share off it, each point
		"decide_at": "number:>0",            # a wish to leave this strong (days of pressure) makes someone lead a group out
		"fade_per_day": "number:0..",        # the wish fades this much a day while the village isn't pressed
		"leave_chance": "number:0..1",       # a day, once someone has decided, in a season for setting out
		"rest_days": "int:0..",              # one group a village in this many days
		"seasons": ["string"],               # the seasons a group sets out in
		"group_most": "int:1..",             # adults in a group, at most (a household and its close bonds)
		"found_min": "int:1..",              # adults it takes to found a village (fewer go to an empty one, or the city)
		"?give_up_days": "int:1..",          # 0.53: founders whose first hut isn't standing after this many days give it up (the land goes back to empty)
		"young_adult_years": "int:0..",      # a grown child under this age, unpartnered, goes with their parents
		"friend_regard": "number:-100..100", # a friend of the leader's, held this high both ways, may come...
		"follow_share": "number:0..",        # ...if their own wish to leave is this share of decide_at
		"site": {                            # where a new village is founded
			"?notes": "text",
			"size": "int:5..40",             # the side of its area, tiles
			"grid": "int:2..",               # candidates every this many tiles
			"gap": "int:0..",                # tiles clear of every other place's area
			"reach": "int:1..",              # tiles from the village they leave, at most
			"water_within": "int:1..",       # drinking water within this many tiles of its middle
			"wood_within": "int:1..",        # woods within this many
			"open_share": "number:0..1",     # this share of its area walkable
			"home": "ref:structures",        # what the founders build first (a dwelling with a store and a hearth: 0.53, by the ordinary build)
			"?camp": "ref:structures",       # 0.53: where they sleep and keep their share while they build it (struck once it stands)
			"?materials_within": "int:1..",  # 0.53: each of the home's materials gathered from the land within this many tiles of the middle
		},
	},
	"themes": {                              # 0.54: themed villages (systems/bent.gd); data/config/themes.json says what each number does
		"?notes": "text",
		"leader": "number:0..1",             # a village's bent: this share its head's view (or the bent the head declared)...
		"land": "number:0..",                # ...plus this of what its land is (meadow, forest, rock, magic's strain)
		"half_life_days": "number:>0",       # a bent moves halfway to what its people make it in this many days
		"view": {"traits": "number:0..", "aims": "number:0..", "skills": "number:0.."},   # a person's view: these shares of each part
		"achieved_weight": "number:0..",     # an aim reached counts this much of one held
		"skill_floor": "number:0..",         # skills count in a view by their levels above this
		"distinct_person": "number:>0",      # a view this far from even counts in full for fit
		"distinct_village": "number:>0",     # a bent this far from even counts in full for fit
		"learn": "number:0..",               # a theme's skills wanted x 1 + this x its strength
		"aims": "number:0..",                # a theme's aims drawn x 1 + this x its strength
		"want_from": "number:0..",           # a theme this strong raises its buildings
		"against": "number:0..",             # a building is never raised where its theme's opposite is this much stronger
		"surplus": "number:0..1",            # a theme's goods worth this x its strength less to its people
		"welcome_regard": "number:0..",      # the welcome effect opens doors at this much less regard
		"land_radius": "int:1..",            # tiles round a place's middle read for its land
		"regard": {"?notes": "text", "rest": "number:0..100", "chat": "number:0..", "chat_least": "number:0..1"},
		"belonging": {"?notes": "text", "village": "number:0..", "roof": "number:0.."},
		"exodus": {"?notes": "text", "misfit": "number:0..", "join_fit": "number:-1..1", "join_by": "number:0..", "moving": "number:0.."},
		"hostile": {"?notes": "text", "cast_regard": "number:0..100", "leave_regard": "number:-100..100", "see_within": "int:1..", "leave_days": "int:0..",
				"banished_days": "int:1..", "holds_back_from": "number:0..", "no_spells_from": "number:0.."},
		"?clearing": {"?notes": "text", "process": "id", "fell": "id", "reach": "int:1..", "strip_regard": "number:0..100", "strip_full": "number:>0"},   # (process ids, not refs: a game without them simply never clears)
		"?env": {"?notes": "text", "full": "map:number:>0", "base": "map:number:0..", "stone_from": "int:1..", "stone_building": "number:0..",
				"per_field": "number:0..", "press": "number:0..", "words": "map:@land_said"},   # the land about home (Bent.env_of)
		"?sayings": {"?notes": "text", "from": "number:0..", "content_from": "number:0..", "push": "number:0..", "drift": "number:0..",
				"unanswered_days": "number:>0", "unanswered": "number:0..", "hold": "number:0..", "answer": "number:0..", "pull": "number:0..",
				"eased": "number:0..100", "eased_household": "number:0..100"},   # grumbles and contentments (Bent.sayings)
		"?frugal_needs": ["id"],               # 0.60: the needs the `frugal` effect slows (food, warmth: living off the land)
		"opposed": [{"a": "id", "b": "id", "w": "number:0.."}],
		"list": [{"id": "id", "label": "string", "folk": "string", "ways": "string", "?notes": "text", "?fields_lie": "enum:FIELDS_LIE",
				"traits": "map:number:0..", "?skills": "map:number:0..", "?land": "map:number:0..",
				"?effects": "map:number", "?buildings": ["ref:structures"], "?env": "map:number",
				"?grumble": "@theme_said", "?content": "@theme_said", "?crafts": ["ref:skills"],
				"?goods": {"?tags": ["string"], "?items": ["ref:items"]}}],
	},
	"start": {
		"map": "id",
		"hour": "int:0..23",
		"pc_name": "string",
		"pc_age_years": "int:16..70",
		"homestead_name": "string",          # the first place entity's name until 0.51 names it (an older world's "the homestead")
		"?village_names": {"heads": ["string"], "tails": ["string"],   # 0.51: a new place's name is a head and a tail (Bracken + ford)
				"?plain": "map:number:0..",            # 0.84 (folk): people -> weight of the English heads and tails
				"?styles": "map:@name_style"},         # 0.84 (folk): elvish, dwarvish, orcish: their own heads and tails
		"kit": ["@stack"],                   # what the first character arrives with
		"skills": "map:@skill_level",        # the first character's starting skill levels
		"fire_fuel_hours": "number:0..",     # fuel the fires the map starts with hold (firewood counts 1 each)
	},
}
