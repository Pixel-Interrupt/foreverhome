extends RefCounted
## The code vocabularies: every word the simulation has code for.
##
## Definition files may only use these words. This file is the design's cost boundary:
## adding a need, bond type, item, process, structure, skill or terrain is data (cheap);
## adding a word here is code (expensive), because something must then implement it.
## The validator rejects any word that isn't listed, so a typo can't load as a new word.

## Definition kinds: one folder each under data/.
const KINDS := ["needs", "bonds", "items", "processes", "structures", "skills", "terrain", "intents", "methods", "injuries", "animals", "spells", "crops", "diseases", "groups", "goals", "peoples", "paths", "formations"]

## Groups (Slice 6, design 4.6; systems/groups.gd): how a group picks its next leader, and the
## decisions its leader can make (each word implemented there: bands decide by AI; 0.79: the
## company's by-hand decisions, assign, summon, expel and invite, went with the companies).
const SUCCESSION := ["chosen", "strongest", "hereditary"]
const GROUP_DECISIONS := ["raid", "move_camp", "disband"]

## Sickness (Slice 5): what a disease's stage does to the sick.
const DISEASE_EFFECTS := {"capacity": "number:0..1", "mood": "number:-100..0", "kills_after_days": "number:>0", "breaks_per_day": "number:0..1"}   # 0.39: the day's chance an untreated case breaks on its own (Disease.break_chance)

## Buildings (0.40, systems/buildings.gd): what a structure's `effects` do, and each value's type.
##  craft_levels: crafts of its `serves` skills done beside it count this many levels more for good and fine work (Quality.roll)
##  craft_pace:   ...and go this much faster (Work.labour_seconds)
##  recovery:     the sick and hurt lying in it: a fever breaks this much more often, an injury mends this much faster
##  treat_window: a case treated in or beside it can be this much later (Disease.treat, Injuries.treat)
##  sight:        tiles: the household at home sees bands, wolves and strangers this far from it (News)
##  watch:        safety it gives its household (Standing.safety)
##  warn_hours:   0.72: how many hours out a band on its way is sighted from it (Story: a tower's household is warned, and the band camps that much later)
const BUILDING_EFFECTS := {"craft_levels": "number:0..", "craft_pace": "number:>0", "recovery": "number:>0",
		"treat_window": "number:>0", "sight": "int:0..", "watch": "number:0..",
		"defence": "number:0..", "deter": "number:0..",   # 0.50: walls and towers (systems/trouble.gd)
		"trench": "number:0..",   # 1.6 (systems/trench.gd): what a ditch before the walls adds to them in a clash
		"lessons": "number:>0",   # 0.52 (systems/training.gd): a lesson in a skill it `serves` counts this much more beside it
		"works": "number:>0",     # 0.54 (systems/bent.gd): gatherings of its `works_on` tags by anyone of its home yield this much more
		"market": "number:0..1",  # 0.54: its home deals at this share better prices (Trade.appraise)
		"muster": "number:0..",   # 0.53 (systems/training.gd): in a clash, each defender who fights the way it `serves` counts this share more
		"worship": "number:0..",  # 0.60 (systems/worship.gd): a day of prayer kept at it counts this much (the hearth or the green: worship.open_air)
		"warn_hours": "int:1.."}  # 0.72 (systems/story.gd): a band on its way is sighted this many hours out (the timber watchtower 24, the stone 36)

## Farming (Slice 4): what a process does to the field beside the worker, besides `plants: <crop>` (sowing).
const SNARE_WORK := ["set", "collect", "reset"]   # 0.96 (systems/snares.gd): a snare set on the map, taken up with its catch, or emptied and set again
const CROP_WORK := ["tend", "harvest", "clear"]   # 0.46: "clear" turns a dead crop under (0.79: 0.70's "manure" is gone)

## Livestock (Slice 5): what a process does to the kept animals within reach (systems/livestock.gd):
## yield (milk, eggs: the animal's product), feed (what it eats from the stores by itself: 0.79,
## no longer work), slaughter (its drops).
## 0.38 (playtest): tame (an animal whose keepers are gone is won over and led away: it becomes
## the tamer's household's; Livestock.tame_chance, systems/livestock.gd).
const ANIMAL_WORK := ["yield", "feed", "slaughter", "tame"]   # 0.79: "feed" is what a kind eats from the stores by itself, never work; 0.30's "nurture" is gone

## Combat (design 4.8): how a stance picks its target; what a lasting injury does; a weapon's reach.
const TARGETING := ["most_dangerous", "most_vulnerable", "approaching", "threat_to_ally", "weakest", "none"]
## 0.43: how an intent leaves a fight once hurt below its retreat_below_hp: "run" (turns its
## back and runs: a Dexterity check to break from melee) or "step_back" (gives ground a step at
## a time, still striking whatever is in reach; Combat._give_ground).
const RETREATS := ["run", "step_back"]
## 0.44 (fighting together, systems/team.gd): how an intent shares the foes with its allies:
## "hurt" (the foe already hurt who still fights, the one on the most exposed of them, the one
## the side is on), "shared" (the same less the hurt: Aggressive's measure is the danger a foe
## still is), "spread" (each takes a foe of their own: Subdue beats each in turn), "charge"
## (whoever threatens the one they protect).
const FOCUS := ["hurt", "shared", "spread", "charge"]
## 0.67 (systems/formations.gd): how a side stands about its leader. A fighter's ROLE comes from
## their stance (guard: Defensive or Protect, hand to hand; attack: Aggressive or Subdue, hand to
## hand; caster: the Magic method; ranged: a bow or a sling; weak: a child, the old, the frail and
## unarmed). A role's SPREAD lays its places out along its row: centre (the middle outward),
## flanks (either side of the centre, beyond what stands there), flank (one side only), wedge (a
## point and two arms behind it), ring (round the middle of the side), inside (the middle of the
## ring). ANCHORS: where the formation stands: `leader` (where the leader stood when it formed: it
## holds there; a palisade near by, the front at it), `point` (the first of the wedge, who goes for
## the other side's leader: the rest keep their places about them).
const FORMATION_ROLES := ["guard", "attack", "caster", "ranged", "weak"]
const FORMATION_SPREADS := ["centre", "flanks", "flank", "wedge", "ring", "inside"]
const FORMATION_ANCHORS := ["leader", "point"]
const INJURY_EFFECTS := {"capacity": "number:0..1", "walk": "number:0..1", "ranged": "number:0..1", "attribute": "attr_delta"}
## "magic" is no item's kind: a method that needs it fights with the best bolt spell known (systems/magic.gd).
const WEAPON_KINDS := ["melee", "ranged", "magic"]
## 0.42 (systems/arms.gd): what a weapon does besides its blow: `stun` (a blow into Strength
## dazes the struck: they lose their next round), `cleave` (every blow carries on into a
## second foe within reach, for half). Each implemented in Combat._strike.
const WEAPON_TRAITS := ["stun", "cleave"]

## Magic (design 4.2.2, slice 4): what a spell does (each word implemented in systems/magic.gd),
## and whether it is thrown in a fight (a bolt) or cast from the Do sheet. An "art" (slice 6,
## systems/dark.gd) is never cast and does nothing of its own: knowing it lets the knower pay any
## spell's price from someone within its range (dark magic). magic2: "knit" cures an injury that
## has set and the healer bears it for a while; "ward" turns blows from someone for a few rounds.
const SPELL_EFFECTS := ["bolt", "warmth", "mend", "keep", "art", "light", "knit", "ward", "raise", "quicken", "calm", "sight", "tend", "unweave", "dispel", "lay_to_rest", "aura", "enchant", "fyre"]   # 0.90: fyre (witchfyre: cooking with no fire, a burn back on blows in hand, a little light: Magic.fyre_*); 0.64: enchant (laid on a carried thing for days: systems/enchant.gd);   # 0.58: tend (the land's strain eased where it is cast, after a channel: systems/strain.gd); 0.42: quicken (a field grows on), calm (beasts turned away or soothed), sight (the map fills in about the caster)
## magic2 (design 4.8, the Protect + Magic cell): a spell effect an intent casts in a fight under
## method magic before it throws a bolt (`magic_casts` on an intent; systems/combat.gd).
const CELL_SPELLS := ["ward", "calm"]   # 0.42: calm (Subdue + Magic: a beast turned away before any blow; Magic.fight_cast)
const SPELL_TRAILS := ["embers", "shards", "flash", "dust"]   # 0.68 (view/map_fx.gd): what a bolt leaves behind in flight: rising embers, hanging ice, a white stroke, dust
## 0.73 (view/gear_art.gd): where a piece worn or held is drawn on a person: in the hand (a weapon, a
## focus, a tool at work), on the arm (a shield), on the head, the body, the back (a cloak), the feet,
## the hands (mittens), the belt (a pouch). View only: the simulation never reads an item's `look`.
const LOOK_LAYERS := ["hand", "arm", "head", "body", "back", "feet", "hands", "belt"]
const SPELL_KINDS := ["combat", "utility", "art", "enchant"]   # 0.64: enchant, laid on a thing carried (Do → Magic, Enchant)
const AURAS := ["bulwark", "steadfast", "dread"]   # 0.64 (systems/magic.gd): what an aura held does (Bulwark armour, Steadfast nerve and no breaks, Dread foes' nerve and beasts kept off)
const ENCHANT_ON := ["weapon", "armour", "clothing", "tool"]   # 0.64 (systems/enchant.gd): what an enchantment takes to: a weapon; armour, a cloak or a shield; something worn in a place; a work tool

## Properties carried by items and structures; needs are satisfied by properties (design 4.10a).
## 0.58 (Places.keeps): the words a store's `storage.keeps` may use besides an item tag, each
## worked out from the data: "work_<station tag>" (the inputs of the work done at that
## station), "weapon" (a weapon, not a work tool or a light), "armour" (0.68.1: anything with
## an armour value, whatever its warmth), "shield" (a block), "farm_tools" (the tools the fields' work wants in hand).
const STORE_KEEPS := ["weapon", "armour", "shield", "farm_tools"]
const STORE_KEEPS_WORK := "work_"

const PROPERTIES := ["nutrition", "hydration", "insulation", "weatherproofing", "comfort", "security", "fuel",
		"lamp_fuel"]   # 1.3 (charcoal_unattended): hours a unit gives a lamp that names it as its one fuel (a standing lantern's charcoal), and no other fire (Places.fuel_per)

## How a need's level changes over time. Each driver has its own parameters (validate.gd).
const NEED_DRIVERS := ["constant", "awake", "exposure", "from_bonds", "from_safety", "from_regard", "from_goal", "from_comfort"]   # 0.39: from_comfort (systems/comfort.gd)

## What a ruin's search may turn up (0.34, systems/ruins.gd).
const RUIN_FINDS := ["nothing", "coin", "gear", "spell", "guardian", "plan", "goods", "hurt"]   # 0.40: goods (plain things, a few), hurt (an injury: falling stone, a rotten floor)

## Life goals (0.31+, systems/purpose.gd): how a goal's progress is read.
const GOAL_KINDS := ["skill_level", "bond", "child", "built", "spell",
		"skill", "wealth", "regard", "no_magic",   # 0.54: a theme's aims (systems/purpose.gd)
		"worship",   # 0.60: days of prayer kept (systems/worship.gd)
		"skills_at", "spells_of",   # 0.76: skills at a level (`count` of them); spells of a list known
		"explored", "almanac", "villages", "caches"]   # 0.76 (systems/maps.gd): the Explorer's path, `count` a percent (caches: a number)

## 0.76 (systems/aims.gd): what a tier of a life's path gives for good once reached (goals' reward.boons).
const BOON_KINDS := ["learn", "yield", "pace", "need", "sight"]

## 0.54 (systems/bent.gd): what a village's themes do, summed over its themes by strength
## (config themes.list[].effects; data/config/themes.json says what each does). Checked by
## Bent.check_data (from check_themes054).
const FIELDS_LIE := ["rows", "outside", "plots"]   # 1.5 (plant_style): how a way of life lays out its fields (systems/layout.gd)
const THEME_EFFECTS := ["store", "fields", "arms", "watch", "trade", "spells", "hostile", "strain_guard",
		"ward", "care", "welcome", "hunt", "keep", "clear", "plant",
		"worship",   # 0.60 (systems/worship.gd): the village's day of prayer: how many come, a god's shrine raised (0.87: was a chapel).
		"frugal", "craft_levels", "craft_pace",
		"trench",   # 1.6 (systems/trench.gd): how readily it digs a ditch before its walls (below nothing: never)
		"host"]   # 0.88 (systems/hospitality.gd head_day): how open its head keeps the village's beds, store and well to travellers   # 0.60 (systems/bent.gd): its people's food and warmth run down this share slower (themes.frugal_needs); its crafts (a theme's `crafts`) made as this many levels better, this share faster. 0.54.1: plant (systems/saplings.gd: berry bushes and woods planted about home x 1 + it, none at -1)
## 0.54.2: the deeds that earn the player their nature (systems/nature.gd; config nature.deeds).
const NATURE_DEEDS := ["fight_stood", "fight_started", "hunted_danger", "raid_foiled", "robbed", "stood_firm", "rallied",
		"fled", "morale_broke", "gave_ground", "paid_tribute", "handed_over",
		"treated", "dosed", "mended_theirs", "gave_food", "gift", "hosted", "fostered", "took_in", "pledge_kept", "kept_word", "lent_a_hand", "plea_given",
		"explored", "discovered", "searched_ruin", "learned_plan", "learned_spell", "learned_lore", "learned_skill", "lesson", "experimented",
		"built", "aim_achieved", "skill_milestone", "big_trade",
		"idle_hour", "asked_share", "let_down", "refused_ask", "ask_lapsed",
		"steady_day",
		"worshipped", "prayed",
		"lonely_day"]   # 0.60 (systems/worship.gd): the day of prayer kept with others, a prayer alone
## 0.59: reputation (systems/repute.gd; config repute.sources): how a deed's points are scaled, who the
## victim of a killing or a burial was, and what makes a trade fair or a squeeze.
const REPUTE_SCALES := ["labour"]
const REPUTE_VICTIMS := ["beast", "foe", "murdered", "peaceful"]
const REPUTE_TRADES := ["fair", "squeeze"]
## 0.54: what a theme's land term reads: a terrain tag's share round a place, or magic's strain on it.
const THEME_LAND := ["meadow", "forest", "rock", "ore", "water", "reeds", "berries", "strain"]
## 0.54: what the land about home is, for how well it suits someone (Bent.env_of; config themes.env, a theme's `env`).
const THEME_ENV := ["woods", "open", "water", "stone", "cleared"]

## What a deprivation stage can do to the character who reaches it, and each value's type.
const STAGE_EFFECTS := {
	"mood": "number:-100..0",            # added to mood while in the stage
	"capacity": "number:0..1",           # multiplier on work speed and walking (the weak stage)
	"work_pace": "number:0..1",          # 0.50.3: the pace of work (not walking) at the stage's floor, eased in from its top (Needs.work_pace)
	"kills_after_hours": "number:>0",    # health runs out after this long in the stage
	"forced_sleep": "bool",              # collapse: the character falls asleep where they are
}

## Actions the AI understands. Obligations and requests are drawn from these (design 4.6).
const ACTIONS := [
	"defend_from_aggressor", "pay_wage", "provide_food", "work_assigned_task",
	"assign_task", "help_with_task", "teach_skill", "ask_time_off",
]

## What a place gives the people bonded to it (places have no agency, so no obligations).
## A group's side of a group bond provides the same way (belonging from membership).
const PLACE_PROVIDES := ["shelter_access", "belonging", "succession_eligibility"]

## Conditions that end a bond.
const BOND_CONDITIONS := ["opinion_below", "obligation_broken_count"]

## Whose opinion a bond condition reads.
const OPINION_OF := ["either", "both"]

const ENTITY_KINDS := ["person", "animal", "group", "place"]
const ATTRIBUTES := ["strength", "dexterity", "willpower"]
const SEASONS := ["spring", "summer", "autumn", "winter"]

## 0.70 (systems/slumber.gd): when a wild or feral beast sleeps: "night" (from dusk to dawn), "day"
## (lies up through the middle of the day when fed: a wolf), "never". Absent: hunters "day", the rest "night".
const ANIMAL_SLEEP := ["night", "day", "never"]
const RECIPE_STATES := ["default", "learned"]   # 0.68 (systems/knowledge.gd): a process's `recipe`: known to everyone, or learned (taught, a written plan, taken apart)
const PROCESS_KINDS := ["gather", "craft", "clear", "take"]   # 0.53: "clear" (grubbing stumps) changes the ground, so nothing that seeks a gathering (for an item, a skill, the day step's supply) takes it. 0.54: "take" (a sapling, berry cuttings) is taken from the living land for planting: likewise nothing that seeks a gathering takes it (systems/saplings.gd asks for it by name)
const REMEDY_USES := ["drink", "apply"]   # 0.46 (systems/remedies.gd): drunk, or put on a wound
const DYES := ["blue", "red", "yellow"]   # 1.3 (sim/systems/dyes.gd): woad, madder, and weld
const LORES := ["poison", "staffcraft", "idolcraft"]   # 0.46 (systems/poison.gd): knowledge few hold, kept on `ai.lore`; 0.58 (systems/casting.gd): how a staff and an idol are made, from writing alone

## 0.81 (systems/gods.gd): what breaks each god's taboo (an event that happens anyway), and what
## an answered prayer does.
const GOD_TABOOS := ["rot", "bare", "flee", "dark", "word", "sick"]
const GOD_ANSWERS := ["yield", "pace", "nerve", "mood", "heal"]

## 0.93 (systems/siting.gd): how a made map lays a village out by its kind (Mapgen `_lay_village`).
const VILLAGE_LOOKS := ["yard", "paths", "woods", "bank", "shore", "fort", "herbs"]   # 0.94: shore (fishers), fort (guards), herbs (healers)
