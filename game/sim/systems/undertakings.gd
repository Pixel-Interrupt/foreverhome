extends RefCounted
## 1.6 (trade_projects; docs/PROJECTS_160_PLAN.md): the projects a village has of its own trade. The designer,
## 2026-12-28: "we're a mining village and the current project is "dig another field", why's it that and not
## "mine for ore" or something"; "make sure each village kind has at least a couple of projects that fit their
## post-subsistence activities. Don't be afraid to make the project list quite long."
##
## **The table** (`ROWS`): a row is a project of one way of life (`theme`, config themes), of one of these kinds:
##   `store`: so many of a thing put by (`by`, the processes that make or gather it, `a_head` for each who lives
##      there): each hand works at whichever of them it can, what a round lacks made or gathered first. `best`: the
##      thing its people make that sells best, whichever it is;
##   `build`: the first of `types` the village lacks and somebody can lay out (systems/projects.gd's own `build`);
##   `raise`: one more of `types` (a hut for newcomers, a pen, a torch), or something that stands made better
##      (`up`, by its kind: Upgrades), a shrine by those who follow its god;
##   `pave`: so many tiles of home's ways in stone; `mend`: what is worn made sound; `trees`: young trees and
##      bushes about home; `drill`: hours at the yard or the butts; `feast`: dishes cooked, and then the feast.
## The four there were (food, a field, a new kind of building, wealth) are open to every village, and weighed with these.
##
## **Picking** (`offers`): how short the village is of what a project gives (0 to 1) x (EVEN + how far it leans that
## way, Bent.strengths). One that nobody there could begin now (the season, the ground about, the stores, the craft)
## isn't offered. The head takes the best, and changes only for one better by SWITCH. The player, heading their
## village, has the same list to choose from.
##
## **When** (`at_ease`): fed (Longing.fed, and a small home `stocked`), with fires enough and nobody to nurse. It was
## "nothing at all left to do", and there is always water to draw: in skipped years no village ever took anything up.
## Chores come first by the order of the day, and by their scores in the bubble.
##
## **Ends.** What is put by is counted as it comes in, day by day (`m` of `n`), whoever uses or sells it after. A project
## that gets nowhere for STALL_DAYS (the season turned, the ore gave out) is let go, and not taken up again for REST_DAYS.
## Event `project_done` {place, k, x}.
##
## Driven by: Purpose, Esteem, and Comfort, once food, water, warmth, and safety are seen to: whoever's own trade it is
## works at it before anything else of theirs, the rest when they have little they want more (`JOIN`).
## Over-optimised: a village that works only its own trade spends what it is made of: ore projects run the pits dry
## and scar the ground, hides empty the woods of game, hay sours the turf, and goods made past what the neighbours want
## sell for less and less. Each has its cost already.
## Ties and cost: Selling's steps and rounds, Longing's look at the stores, Building, Upgrades, Wear, Paths, Saplings,
## Training, Comfort's feasts, and Bent. One look a village a day while it has none, and every LOOK_DAYS after. State, on the
## place's `ai.proj` as before: `id` the row, `m` how much of `n` is done, `l` the count it was last seen at, `s` the
## day it last moved, `by` the processes of a `best`; and `ai.proj_no` {row: the day until which it rests}. On a
## person, `ai.proj_b`, the day step's hours saved toward a round.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

const PROJECTS := "res://sim/systems/projects.gd"
const LONGING := "res://sim/systems/longing.gd"
const SELLING := "res://sim/systems/selling.gd"
const PRIORITIES := "res://sim/systems/priorities.gd"
const BUILDING := "res://sim/systems/building.gd"
const UPGRADES := "res://sim/systems/upgrades.gd"
const BENT := "res://sim/systems/bent.gd"
const WISHES := "res://sim/systems/wishes.gd"
const SAPLINGS := "res://sim/systems/saplings.gd"
const HOME_CRAFTS := "res://sim/systems/home_crafts.gd"
const TRAINING := "res://sim/systems/training.gd"
const COMFORT := "res://sim/systems/comfort.gd"
const CHRONICLE := "res://sim/systems/chronicle.gd"
const GODS := "res://sim/systems/gods.gd"
const PLANS := "res://sim/systems/plans.gd"
const WEAR := "res://sim/systems/wear.gd"

const REMEDIES := ["make_woundwort_poultice", "make_wound_salve", "brew_healing_draught", "brew_fever_draught", "brew_calming_draught", "brew_berry_cordial", "brew_egg_posset"]

## `words`: what the village is at, for the player; `icon`: the item or building that stands for it.
const ROWS := [
	{"id": "field_tools", "theme": "farming", "k": "store", "by": ["forge_hoe", "forge_sickle", "make_stone_hoe", "make_stone_sickle"], "a_head": 1.0, "words": "Tools for the fields", "icon": "sickle"},
	{"id": "orchard", "theme": "farming", "k": "trees", "kinds": ["young_apple_tree", "young_plum_tree"], "n": 4, "words": "An orchard", "icon": "apples"},
	{"id": "grain_store", "theme": "farming", "k": "build", "types": ["granary", "root_cellar", "stone_granary"], "words": "A store for the harvest", "icon": "granary"},
	{"id": "bread", "theme": "farming", "k": "store", "by": ["bake_rye_bread", "cook_porridge", "cook_oat_porridge", "cook_pottage"], "a_head": 3.0, "words": "Bread and porridge", "icon": "rye_bread"},

	{"id": "goods", "theme": "mercantile", "k": "store", "best": true, "by": [], "n": 8, "words": "Goods to sell", "icon": "coin"},
	{"id": "carrying", "theme": "mercantile", "k": "store", "by": ["make_handcart", "make_sumpter_pack", "make_pikau"], "a_head": 0.5, "words": "Packs and carts for the road", "icon": "sumpter_pack"},
	{"id": "coin", "theme": "mercantile", "k": "store", "by": ["strike_coin"], "n": 40, "words": "Coin struck", "icon": "coin"},
	{"id": "trade_road", "theme": "mercantile", "k": "pave", "n": 12, "words": "Paved ways", "icon": "stone"},
	{"id": "trade_house", "theme": "mercantile", "k": "build", "types": ["market_stall", "storehouse", "warehouse"], "words": "Room for trade", "icon": "market_stall"},

	{"id": "arms", "theme": "warlike", "k": "store", "by": ["forge_spear", "make_longbow", "make_bow", "make_shield", "make_spear"], "a_head": 1.0, "words": "Good arms for everyone", "icon": "iron_spear"},
	{"id": "armour", "theme": "warlike", "k": "store", "by": ["stud_leather_jerkin", "forge_iron_cap", "sew_quilted_jerkin", "sew_leather_jerkin"], "a_head": 0.5, "words": "Armour", "icon": "leather_jerkin"},
	{"id": "drill", "theme": "warlike", "k": "drill", "a_head": 10.0, "words": "A season of drill", "icon": "training_yard"},
	{"id": "war_house", "theme": "warlike", "k": "build", "types": ["training_yard", "archery_butts", "armoury", "watchtower", "stone_watchtower"], "words": "A place for arms", "icon": "armoury"},

	{"id": "ink_paper", "theme": "magic", "k": "store", "by": ["make_ink", "form_paper"], "a_head": 1.0, "words": "Ink and paper", "icon": "ink"},
	{"id": "staffs", "theme": "magic", "k": "store", "by": ["carve_staff", "carve_idol"], "a_head": 0.5, "words": "Staffs and idols", "icon": "staff"},
	{"id": "writings", "theme": "magic", "k": "store", "by": ["copy_staff_writing", "copy_idol_writing"], "a_head": 0.5, "words": "Writings copied", "icon": "staff_writing"},
	{"id": "stones", "theme": "magic", "k": "build", "types": ["shrine"], "words": "Standing stones", "icon": "shrine"},
	{"id": "glow", "theme": "magic", "k": "raise", "types": ["glow_lantern"], "most": 2, "words": "A glow-lantern", "icon": "glow_lantern"},

	{"id": "plain_remedies", "theme": "anti_magic", "k": "store", "by": REMEDIES, "a_head": 1.0, "words": "Remedies that need no spell", "icon": "woundwort_poultice"},
	{"id": "herbs", "theme": "anti_magic", "k": "store", "by": ["gather_woundwort"], "a_head": 3.0, "words": "Woundwort gathered", "icon": "woundwort"},
	{"id": "night_lights", "theme": "anti_magic", "k": "raise", "types": ["standing_torch"], "most": 4, "words": "Light against what walks at night", "icon": "standing_torch"},
	{"id": "land_mended", "theme": "anti_magic", "k": "trees", "kinds": ["young_tree"], "n": 4, "words": "Young trees, for the land's sake", "icon": "sapling"},

	{"id": "remedies", "theme": "hearth", "k": "store", "by": REMEDIES, "a_head": 1.0, "words": "Remedies for the sick", "icon": "healing_draught"},
	{"id": "village_feast", "theme": "hearth", "k": "feast", "words": "A feast", "icon": "pottage"},
	{"id": "newcomers", "theme": "hearth", "k": "raise", "types": ["stone_house", "hut"], "beds": true, "words": "A home for newcomers", "icon": "hut"},
	{"id": "green_huts", "theme": "hearth", "k": "trees", "kinds": ["young_bush", "young_tree"], "n": 4, "words": "Young trees among the huts", "icon": "sapling"},
	{"id": "warm_clothes", "theme": "hearth", "k": "store", "by": ["sew_wool_cloak", "sew_hide_cloak", "knit_mittens", "weave_reed_cape"], "a_head": 0.5, "words": "Warm clothes", "icon": "wool_cloak"},

	{"id": "ore", "theme": "mining", "k": "store", "by": ["mine_ore"], "a_head": 5.0, "words": "Ore for the forge", "icon": "iron_ore"},
	{"id": "iron", "theme": "mining", "k": "store", "by": ["smelt_blooms", "smelt_iron"], "a_head": 2.0, "words": "Iron smelted", "icon": "iron"},
	{"id": "steel", "theme": "mining", "k": "store", "by": ["make_steel"], "a_head": 0.5, "words": "Steel made", "icon": "steel"},
	{"id": "forged", "theme": "mining", "k": "store", "by": ["forge_axe", "forge_pickaxe", "forge_hammer", "forge_knife", "forge_spear"], "a_head": 1.5, "words": "Forged goods", "icon": "axe"},
	{"id": "stone", "theme": "mining", "k": "store", "by": ["quarry_stone", "pick_rubble"], "a_head": 8.0, "words": "Stone cut", "icon": "stone"},
	{"id": "in_stone", "theme": "mining", "k": "raise", "up": ["hut", "storehouse", "granary", "watchtower", "wooden_gate"], "words": "Built again in stone", "icon": "stone_house"},
	{"id": "stone_ways", "theme": "mining", "k": "pave", "n": 12, "words": "Paved ways", "icon": "stone"},
	{"id": "works", "theme": "mining", "k": "build", "types": ["forge", "quarry", "smelter"], "words": "Works for stone and iron", "icon": "forge"},

	{"id": "hides", "theme": "hunting", "k": "store", "by": ["tan_hide", "stitch_pelts"], "a_head": 1.0, "words": "Hides and leather", "icon": "leather"},
	{"id": "winter_meat", "theme": "hunting", "k": "store", "by": ["smoke_meat", "dry_meat", "salt_meat"], "a_head": 6.0, "words": "Meat for the winter", "icon": "smoked_meat"},
	{"id": "bows", "theme": "hunting", "k": "store", "by": ["make_longbow", "make_bow", "make_sling"], "a_head": 1.0, "words": "Bows and slings", "icon": "bow"},
	{"id": "snares", "theme": "hunting", "k": "store", "by": ["make_snare"], "a_head": 1.0, "words": "Snares", "icon": "snare"},
	{"id": "woods", "theme": "hunting", "k": "trees", "kinds": ["young_tree"], "n": 4, "words": "Young trees where the woods were cut", "icon": "sapling"},

	{"id": "shrine_raised", "theme": "pious", "k": "raise", "up": ["god_sticks", "god_shrine"], "words": "A finer shrine", "icon": "god_shrine"},
	{"id": "first_shrine", "theme": "pious", "k": "build", "types": ["god_sticks"], "words": "A shrine", "icon": "god_sticks"},
	{"id": "holy_day", "theme": "pious", "k": "feast", "words": "A holy day's feast", "icon": "pottage"},
	{"id": "hangings", "theme": "pious", "k": "store", "by": ["weave_hanging", "carve_idol"], "a_head": 0.5, "words": "Hangings and idols", "icon": "wall_hanging"},
	{"id": "shrine_lights", "theme": "pious", "k": "raise", "types": ["standing_torch"], "most": 4, "words": "Lights for the night", "icon": "standing_torch"},

	{"id": "fish", "theme": "fishing", "k": "store", "by": ["smoke_fish", "dry_fish", "salt_fish"], "a_head": 6.0, "words": "Dried and smoked fish", "icon": "smoked_fish"},
	{"id": "nets", "theme": "fishing", "k": "store", "by": ["knot_net", "knot_reed_net", "make_fish_trap", "make_stone_rod"], "a_head": 1.0, "words": "Nets, traps, and rods", "icon": "net"},
	{"id": "salt", "theme": "fishing", "k": "store", "by": ["boil_salt"], "a_head": 1.0, "words": "Salt", "icon": "salt"},
	{"id": "fish_house", "theme": "fishing", "k": "build", "types": ["drying_rack", "smokehouse"], "words": "A place to dry the catch", "icon": "drying_rack"},

	{"id": "hay", "theme": "herding", "k": "store", "by": ["cut_hay"], "a_head": 12.0, "words": "Hay for the winter", "icon": "hay"},
	{"id": "cheese", "theme": "herding", "k": "store", "by": ["make_cheese", "churn_butter"], "a_head": 3.0, "words": "Cheese and butter", "icon": "cheese"},
	{"id": "leather", "theme": "herding", "k": "store", "by": ["tan_hide", "sew_leather_boots", "sew_leather_gloves", "sew_leather_belt"], "a_head": 1.0, "words": "Leather", "icon": "leather"},
	{"id": "yarn", "theme": "herding", "k": "store", "by": ["spin_wool"], "a_head": 2.0, "words": "Yarn spun", "icon": "yarn"},
	{"id": "pen", "theme": "herding", "k": "raise", "types": ["pen"], "most": 3, "words": "Another pen", "icon": "pen"},

	{"id": "cloth", "theme": "weaving", "k": "store", "by": ["weave_wool_cloth", "weave_linen"], "a_head": 1.0, "words": "Cloth to sell", "icon": "wool_cloth"},
	{"id": "thread", "theme": "weaving", "k": "store", "by": ["spin_wool", "spin_flax"], "a_head": 2.0, "words": "Yarn and thread", "icon": "yarn"},
	{"id": "clothes", "theme": "weaving", "k": "store", "by": ["sew_wool_cloak", "sew_wool_tunic", "sew_peasant_clothes", "knit_mittens", "sew_linen_pouch", "weave_reed_cape"], "a_head": 1.0, "words": "Clothes for everyone", "icon": "wool_tunic"},
	{"id": "colours", "theme": "weaving", "k": "store", "by": ["weave_hanging", "dye_peasant_clothes_blue", "dye_peasant_clothes_red", "dye_peasant_clothes_yellow", "dye_wool_tunic_blue", "dye_wool_tunic_red", "dye_wool_tunic_yellow", "dye_wool_cloak_blue", "dye_wool_cloak_red", "dye_wool_cloak_yellow"], "a_head": 0.5, "words": "Dyed clothes and hangings", "icon": "blue_wool_tunic"},
	{"id": "dye_plants", "theme": "weaving", "k": "store", "by": ["gather_woad", "dig_madder", "gather_weld"], "a_head": 2.0, "words": "Plants for dye", "icon": "woad"},
	{"id": "loom_house", "theme": "weaving", "k": "build", "types": ["loom", "dye_vat", "workshop"], "words": "A place for the loom", "icon": "loom"},

	{"id": "mended", "theme": "", "k": "mend", "words": "Worn buildings mended", "icon": "hammer"},
]

## The four there were (Projects.make), by their part of the draw, and the way of life each leans to.
const OLD := {1: "", 2: "mercantile", 3: "", 4: "farming"}

const EVEN := 0.5           # how much any village wants what it is short of, whatever its ways
const SWITCH := 0.35        # a project standing is left only for one this much better
const SWITCH_OLD := 0.1    # ...or, of the four there were, this much
const LOOK_DAYS := 5        # how often one that stands is weighed against the rest
const STALL_DAYS := 8       # a project that gets nowhere for so long is let go
const REST_DAYS := 15       # ...and not taken up again for so long; nor is one just done
const LEAST := 3            # nothing smaller than this many is worth calling a project
const FUEL_PRESSED := 0.5   # the fires come first
const JOIN := 0.16          # the bubble: the score for whoever's trade it isn't (Longing's own runs 0.125 to 0.207)
const JOIN_HOURS := 0.5     # the day step: ...and the share of their spare hours
const BEGUN := "proj_b"
const SAVED_MOST := 12.0
const MAKE_DAYS := 3
const MAKE_TRIES := 4
const STEP_MOST := 12      # so many of what a round lacks, at a time
const FOR_ALL := "for_all"  # on a person: the work in hand is the village's (Longing.gave: work others value, for Esteem)
const HUNGRY := 0.99        # of Longing.fed (six days of food a head): with less, nobody works at one
const PAVE_HOURS := 3.0
const FOLLOWERS := {"god_sticks": 2, "god_shrine": 3}   # so many of a god's followers raise its shrine, when the village is about it
const FEAST_DISHES := 2     # dishes cooked for each who sits down
const MEND_BELOW := 700     # a building worn past this (thousandths) is worth a project
const WAYS_REACH := 6        # tiles past home its ways are counted in
const BAND_KINDS := ["wealth", "seek"]
const REST := "proj_no"
const NONE := {}
const NO_LIST := []

static var off := false     # tools: a world without them (tools/census_village160.gd)


static func row(id: String) -> Dictionary:
	for r in ROWS:
		if String(r.id) == id:
			return r
	return NONE


## The row a project came from ({} for one of the four there were).
static func row_of(p: Dictionary) -> Dictionary:
	return row(String(p.id)) if p.has("id") else NONE


## Whether `pid`'s project `p` is of its own trade.
static func is_own(world, defs, pid: String, p: Dictionary) -> bool:
	var th := String(row_of(p).get("theme", ""))
	return th != "" and float(Lazy.l(BENT).strengths(world, defs, pid).get(th, 0.0)) >= float(Lazy.l(BENT).SHOWN_FROM)


# --- when ----------------------------------------------------------------------------------------

## Whether `pid` has food enough for anybody to work at more than the day's needs.
static func fed(world, defs, pid: String) -> bool:
	var L = Lazy.l(LONGING)
	return float(L.fed(world, defs, pid)) >= HUNGRY and L.stocked(world, defs, pid)


static func at_ease(world, defs, pid: String, head) -> bool:
	return fed(world, defs, pid) and float(Lazy.l(PRIORITIES).of(world, defs, head).get("fuel", NONE).get("u", 0.0)) < FUEL_PRESSED \
			and Lazy.l("res://sim/systems/tend.gd").patients(world, defs, pid).is_empty()


# --- what could be taken up ----------------------------------------------------------------------

## What `pid` could take up now, the best first: [{score, p (the project), id}]. `by`: whose look at the stores it is.
static func offers(world, defs, pid: String, by) -> Array:
	var out := []
	if by == null:
		return out
	var st: Dictionary = Lazy.l(BENT).strengths(world, defs, pid)
	var c := look(world, defs, by, pid)
	var no: Dictionary = _pe(world, pid).ai.get(REST, NONE)
	var today: int = Clock.day(world.time)
	for r in ROWS:
		var lean := float(st.get(String(r.theme), 0.0))
		if (lean <= 0.0 and String(r.theme) != "") or int(no.get(String(r.id), -1)) > today:
			continue
		var got := _offer(world, defs, pid, r, c)
		if not got.is_empty():
			got.p["id"] = String(r.id)
			out.append({"id": String(r.id), "p": got.p, "score": float(got.short) * (EVEN + lean)})
	var P = Lazy.l(PROJECTS)
	for part in P.weakest(world, pid):
		var k := String(P.PARTS[int(part[0])])
		if int(no.get(k, -1)) > today:
			continue
		var p: Dictionary = P.make(world, defs, pid, by, int(part[0]))
		if not p.is_empty():
			out.append({"id": k, "p": p, "score": (1.0 - float(part[1])) * (EVEN + float(st.get(String(OLD[int(part[0])]), 0.0)))})
	out.sort_custom(func(a, b): return a.score > b.score or (a.score == b.score and String(a.id) < String(b.id)))
	return out


## What somebody of `pid` sees of its stores and its land (Longing._look).
static func look(world, defs, by, pid: String, light := true, supply = null) -> Dictionary:
	var c: Dictionary = Lazy.l(LONGING)._look(world, defs, by, pid, light, supply)
	var land := {}
	for pr in c.supply:   # (what the ground is out of is no source of anything: Selling.source asks only whether it is listed)
		if int(c.supply[pr]) > 0:
			land[pr] = c.supply[pr]
	c["supply"] = land
	return c


## Row `r` as a project for `pid` now: {p, short}, or {}.
static func _offer(world, defs, pid: String, r: Dictionary, c: Dictionary) -> Dictionary:
	var today: int = Clock.day(world.time)
	var folk: Array = _hands(world, pid)
	var heads: int = Places.members(world, pid).size()
	match String(r.k):
		"store":
			var by: Array = r.by
			var want := int(r.get("n", 0)) if r.has("n") else maxi(LEAST, ceili(float(r.a_head) * heads))
			if r.get("best", false):
				by = _best_goods(world, defs, pid, folk, c)
				if by.is_empty():
					return NONE
			var have := count(world, defs, pid, by)
			if r.get("best", false):
				have = 0   # (goods are made to go)
			if want - have < mini(LEAST, want) or not folk.any(func(m): return not step(world, defs, m, by, c).is_empty()):
				return NONE
			var p := {"k": "store", "x": String(r.id), "n": want - have, "m": 0, "l": count(world, defs, pid, by), "s": today}
			if r.get("best", false):
				p["by"] = by
			return {"p": p, "short": 1.0 - float(have) / float(want)}
		"build":
			var P = Lazy.l(PROJECTS)
			for type in r.types:
				if defs.has("structures", type) and not P._has_kind(world, defs, pid, type) and not Lazy.l(BENT).against(world, defs, pid, type) and not _better_stands(world, defs, pid, type) \
						and _maker(world, defs, pid, type) and Lazy.l(PRIORITIES).site_for(world, defs, c.home, type).x >= 0 and _materials(world, defs, folk, _inputs(defs, type), c):
					return {"p": {"k": "build", "x": String(type)}, "short": 0.8}
		"raise":
			return _offer_raise(world, defs, pid, r, c, folk, heads)
		"pave":
			if float(Lazy.l(WISHES)._paved(world, pid)) < 100.0 and Lazy.l(WISHES).stone_tile(world, defs, pid).x >= 0 and folk.any(func(m): return not stone_step(world, defs, m, c).is_empty()):
				return {"p": {"k": "pave", "x": "stone_path", "n": int(r.n), "m": 0, "l": stone_laid(world, pid), "s": today}, "short": 1.0 - float(Lazy.l(WISHES)._paved(world, pid)) / 100.0}
		"mend":
			var worn: Array = _worn(world, defs, c.home, folk)
			if not worn.is_empty():
				return {"p": {"k": "mend", "x": String(worn[0].type), "n": worn.size(), "m": 0, "l": -worn.size(), "s": today}, "short": clampf(1.0 - float(Lazy.l(WEAR).condition(worn[0])) / 1000.0, 0.0, 1.0)}
		"trees":
			for type in r.kinds:
				var kind: String = _tree_kind(defs, type)
				if kind != "" and Lazy.l(SAPLINGS).take_in_season(world, defs, _tree_item(defs, type)) and Lazy.l(BUILDING).season_refusal(world, defs, type) == "" \
						and folk.any(func(m): return Lazy.l(SAPLINGS).can_have(world, defs, m, _tree_item(defs, type))) and Lazy.l(SAPLINGS).site(world, defs, pid, kind).x >= 0:
					var n: int = _trees(world, defs, pid, type)
					return {"p": {"k": "trees", "x": String(type), "n": int(r.n), "m": 0, "l": n, "s": today}, "short": 1.0 / (1.0 + float(n) / float(r.n))}
		"drill":
			var T = Lazy.l(TRAINING)
			var best := 0.0
			for m in folk:
				best += maxf(float(m.skills.get("melee", 0.0)), float(m.skills.get("ranged", 0.0)))
			if folk.any(func(m): return _drill_of(world, defs, m) != ""):
				return {"p": {"k": "drill", "x": "drill", "n": roundi(float(r.a_head) * folk.size()), "m": 0, "l": 0, "s": today}, "short": clampf(1.0 - best / maxf(1.0, folk.size()) / 30.0, 0.0, 1.0)}
		"feast":
			var F = Lazy.l(COMFORT)
			if heads >= int(F.FEAST_MIN_GUESTS) and not F.feasted_lately(world, pid) and F.could_hold(world, defs, pid, Lazy.l(PRIORITIES).members(world, pid)):
				var by: Array = _dishes(defs)
				if folk.any(func(m): return not step(world, defs, m, by, c).is_empty()):
					return {"p": {"k": "feast", "x": String(r.id), "n": FEAST_DISHES * heads, "m": 0, "l": count(world, defs, pid, by), "s": today}, "short": 0.7}
	return NONE


static func _offer_raise(world, defs, pid: String, r: Dictionary, c: Dictionary, folk: Array, heads: int) -> Dictionary:
	if r.has("up"):
		var U = Lazy.l(UPGRADES)
		for s in Places.in_area(world, c.home):
			if not String(s.type) in r.up:
				continue
			var to: String = U.target(defs, String(s.type))
			if to == "" or Lazy.l(BENT).against(world, defs, pid, to):
				continue
			if s.has("god") and folk.filter(func(m): return Lazy.l(GODS).of(m) == String(s.god)).size() < int(FOLLOWERS.get(String(s.type), 99)):
				continue
			for m in folk:
				if U.refusal(world, defs, m, s) == "":
					if _materials(world, defs, folk, U.inputs(defs, String(s.type), to), c):
						return {"p": {"k": "raise", "x": to, "on": int(s.id)}, "short": 0.7}
					break
		return NONE
	if r.get("beds", false) and Lazy.l(BENT).free_beds(world, defs, c.home) > 0:
		return NONE
	for type in r.types:
		if not defs.has("structures", type) or Lazy.l(BENT).against(world, defs, pid, type):
			continue
		var n: int = Places.in_area(world, c.home).filter(func(s): return String(s.type) == type).size()
		if (r.has("most") and n >= int(r.most)) or not _maker(world, defs, pid, type) or _site(world, defs, c.home, type).x < 0 \
				or not _materials(world, defs, folk, _inputs(defs, type), c):
			continue
		return {"p": {"k": "raise", "x": String(type)}, "short": 0.8 / (1.0 + n) if r.has("most") else 0.5}
	return NONE


## What a building of `type` takes, {item: n}.
static func _inputs(defs, type: String) -> Dictionary:
	return Lazy.l(BUILDING).inputs_of(defs, {"type": type})


## Whether what a building takes ({item: n}) is in the stores, or the land about home has it.
static func _materials(world, defs, folk: Array, inputs: Dictionary, c: Dictionary) -> bool:
	for i in inputs:
		var item := String(i)
		var n := int(inputs[i])
		if int(c.home_has.get(item, 0)) < n and not folk.any(func(m): return not Lazy.l(SELLING).source(world, defs, m, item, c.have, c.supply, c.home, 1).is_empty()):
			return false
	return true


static func _better_stands(world, defs, pid: String, type: String) -> bool:
	var have := {}
	for s in Places.in_area(world, Places.area(world, pid)):
		have[String(s.type)] = true
	var to: String = Lazy.l(UPGRADES).target(defs, type)
	return to != "" and have.has(to)


## Who of `pid` works at its projects.
static func _hands(world, pid: String) -> Array:
	return Lazy.l(PRIORITIES).members(world, pid).filter(func(m): return m.kind == "person" and m.alive)


## Whether anyone of `pid` can lay out `type`, the player too.
static func _maker(world, defs, pid: String, type: String) -> bool:
	return Lazy.l(PROJECTS).maker(world, defs, pid, type) != null or (pid == Lazy.l(PROJECTS)._pc_home(world) and Lazy.l(PLANS).place_refusal(defs, world.pc_entity(), type) == "")


static func _pe(world, pid: String):
	return Lazy.l(PROJECTS)._pe(world, pid)


static var _out_defs = null
static var _outs := {}   # process -> what it makes

static func made_by(defs, pid: String) -> String:
	if not is_same(_out_defs, defs):
		_out_defs = defs
		_outs = {}
	if not _outs.has(pid):
		var d: Dictionary = defs.get_def("processes", pid) if defs.has("processes", pid) else NONE
		_outs[pid] = String(d.outputs[0].item) if not d.get("outputs", NO_LIST).is_empty() else ""
	return _outs[pid]


## How many of what `by` make are at `pid`, in its stores and on its people.
static func count(world, defs, pid: String, by: Array) -> int:
	var items := {}
	for pr in by:
		items[made_by(defs, String(pr))] = true
	var n := 0
	for item in items:
		n += Places.count_at(world, defs, Places.area(world, pid), String(item))
		for m in Places.members(world, pid):
			n += Inventory.count(m.inventory, String(item))
	return n


## Whether every one of the makings of `d` is in the stores or can be come by. (The first thing short was looked at alone: poles
## were cut for packs with no hide to be had, burnt for want of a use, and cut again, till the project was let go.)
static func _all_to_be_had(world, defs, e, d: Dictionary, c: Dictionary) -> bool:
	for i in d.get("inputs", NO_LIST):
		if int(c.have.get(String(i.item), 0)) < int(i.qty) and (c.supply == null or Lazy.l(SELLING).source(world, defs, e, String(i.item), c.have, c.supply, c.home).is_empty()):
			return false
	return true


## 1.7 (back_to_targets): whether anybody of the village could do the last of it: knows the way of it, has the skill, and has
## the forge, the loom, or the vat standing. One may gather what another works, but somebody has to. (Dyed cloth was begun 456
## times in 20 made worlds of two years and done 5: they picked woad, madder, and weld, and nobody there could dye.)
static func _somebody_can(world, defs, pid: String, c: Dictionary) -> bool:
	if not c.has("any"):
		c["any"] = {}
	if not c.any.has(pid):
		var req: Dictionary = defs.get_def("processes", pid).get("requires", NONE)
		var sk := _skill(defs, pid)
		c.any[pid] = (not req.has("station") or Places.station_in(world, defs, c.home, String(req.station)) != null) \
				and _hands(world, String(c.hid)).any(func(m): return float(m.skills.get(sk, 0.0)) >= float(req.get("skill_level", 0.0)) and Lazy.l("res://sim/systems/knowledge.gd").can_make(defs, m, pid))
	return c.any[pid]


## What `e` would do now toward one more of what `by` make: [the process begun on, whether that is a gathering, the
## process aimed at], or []. Of those they can, the thing there are fewest of.
static func step(world, defs, e, by: Array, c: Dictionary) -> Array:
	var S = Lazy.l(SELLING)
	var best := NO_LIST
	var bn := 1 << 30
	for pr in by:
		var pid := String(pr)
		if not defs.has("processes", pid) or c.get("not_now", NONE).has(pid):
			continue
		var n := int(c.home_has.get(made_by(defs, pid), 0))
		if n >= bn:
			continue
		var d: Dictionary = defs.get_def("processes", pid)
		var got: Array = NO_LIST
		if String(d.get("kind", "")) == "gather":
			if c.light and int(c.supply.get(pid, 0)) > 0 and S.Smithing._in_season(world, defs, pid) and S._tool_to_hand(defs, e, d, c.have):
				got = [pid, true]
		elif _somebody_can(world, defs, pid, c) and (c.fire or not S._wants_fire(defs, d, Lazy.l(HOME_CRAFTS))) and _all_to_be_had(world, defs, e, d, c):
			got = S.step_toward(world, defs, e, pid, c.have, c.supply, c.home)
		if not got.is_empty():
			best = [String(got[0]), bool(got[1]), pid]
			bn = n
	return best


## The thing somebody of `pid` makes that sells best now (Selling's own appraisal), as a list of one.
static func _best_goods(world, defs, pid: String, folk: Array, c: Dictionary) -> Array:
	var best: Dictionary = NONE
	for m in folk:
		var b: Dictionary = Lazy.l(SELLING).best_for(world, defs, m, c.home, pid, c.supply)
		if not b.is_empty() and (best.is_empty() or float(b.r) > float(best.r)):
			best = b
	return [String(best.p)] if not best.is_empty() else NO_LIST


static var _dish_defs = null
static var _dish := []

static func _dishes(defs) -> Array:
	if not is_same(_dish_defs, defs):
		_dish_defs = defs
		_dish = Lazy.l(LONGING).dishes(defs).filter(func(r): return bool(r[2])).map(func(r): return r[0])
	return _dish


static func _worn(world, defs, home: Rect2i, folk: Array) -> Array:
	var W = Lazy.l(WEAR)
	var out := []
	for s in Places.in_area(world, home):
		if s.has("condition") and W.wears(defs, String(s.type)) and W.condition(s) < MEND_BELOW and folk.any(func(m): return W.mend_refusal(world, defs, m, s) == ""):
			out.append(s)
	out.sort_custom(func(a, b): return W.condition(a) < W.condition(b) or (W.condition(a) == W.condition(b) and int(a.id) < int(b.id)))
	return out


# --- stone underfoot, trees, and drill --------------------------------------------------------------

static func stone_laid(world, pid: String) -> int:
	var a := Places.area(world, pid).grow(WAYS_REACH)
	var n := 0
	for i in world.paths:
		if String(world.paths[i]) == "stone_path" and a.has_point(Vector2i(int(i) % world.map.width, int(i) / world.map.width)):
			n += 1
	return n


## A tile of home's ways laid, or a round at the rock for it: Wishes' own, for anybody.
static func stone_step(world, defs, e, c: Dictionary) -> Dictionary:
	var W = Lazy.l(WISHES)
	var inp: Dictionary = defs.get_def("paths", W.STONE_PATH).lay.inputs[0]
	var p: Vector2i = W.stone_tile(world, defs, c.hid)
	if p.x < 0:
		return NONE
	if int(c.home_has.get(String(inp.item), 0)) >= int(inp.qty) + int(W._promised(world, defs, c.home, String(inp.item))):
		return {"goal": "lay_paths", "at": [p.x, p.y], "kind": W.STONE_PATH, "own": 1}
	var got := step(world, defs, e, Lazy.l(SELLING)._gatherers(defs, String(inp.item)), c)
	return {"goal": "pursue_aim", "process": got[0]} if not got.is_empty() else NONE


static func _tree_kind(defs, type: String) -> String:
	return String(Lazy.l(SAPLINGS).cfg(defs).of.get(type, ""))


static func _tree_item(defs, type: String) -> String:
	return String(_inputs(defs, type).keys()[0])


static func _trees(world, defs, pid: String, type: String) -> int:
	return Lazy.l(SAPLINGS).of_home(world, defs, pid).filter(func(s): return String(s.type) == type).size()


## What the village's project would have planted: [the kind of planting, how many more] (Saplings._want), or [].
static func trees_wanted(world, defs, pid: String) -> Array:
	if off or not world.place_ids.has(pid):
		return NO_LIST
	var p: Dictionary = Lazy.l(PROJECTS).of(world, pid)
	return [_tree_kind(defs, String(p.x)), int(p.n) - int(p.m)] if String(p.get("k", "")) == "trees" and left(p) else NO_LIST


static func _drill_of(world, defs, e) -> String:
	var T = Lazy.l(TRAINING)
	for sk in (["ranged", "melee"] if float(e.skills.get("ranged", 0.0)) > float(e.skills.get("melee", 0.0)) else ["melee", "ranged"]):
		for pr in T.drills_for(defs, sk):
			if T.station_at_home(world, defs, e, pr) != null and T.refusal(world, defs, e, defs.get_def("processes", pr)) == "":
				return String(pr)
	return ""


# --- the head's day ------------------------------------------------------------------------------

## The head's look, once a day (Projects.day): what was done since yesterday counted; done or let go; and another
## taken up, or a much better one instead.
static func pick(world, defs, pid: String, head) -> void:
	var P = Lazy.l(PROJECTS)
	var pe = _pe(world, pid)
	var cur: Dictionary = keep(world, defs, pid, head)
	var today: int = Clock.day(world.time)
	if (not cur.is_empty() and (today - int(cur.get("t", today)) < P.HOLD_DAYS or (today + absi(pid.hash())) % LOOK_DAYS != 0)) or not at_ease(world, defs, pid, head):
		return
	var choice: Dictionary = Lazy.l("res://sim/systems/backing.gd").choose(world, defs, pid, head, cur)   # (projects_by_backing: `choose` below, with that off)
	if choice.is_empty():
		return
	var p: Dictionary = choice.p
	p["t"] = today
	p["w"] = roundi(100.0 * float(choice.score))
	if cur.has("b"):
		p["b"] = int(cur.b)
	if not cur.is_empty():
		drop(world, defs, pid, head)
	P._assign(world, pid, head, p)


## The best of what is offered, or {} when what stands is good enough.
static func choose(world, defs, pid: String, head, cur: Dictionary) -> Dictionary:
	var all := offers(world, defs, pid, head)
	if all.is_empty():
		return NONE
	if cur.is_empty():
		return all[0]
	if same(all[0].p, cur):
		return NONE
	var stands := float(cur.get("w", 0)) / 100.0 + SWITCH
	for o in all:   # (one of the four there were has nothing to lose by a change but the plan: weighed as it is now)
		if not cur.has("id") and same(o.p, cur):
			stands = float(o.score) + SWITCH_OLD
	return all[0] if float(all[0].score) > stands else NONE


## Whether a project of the kinds this file adds is done (Projects.done asks).
static func done(world, pid: String, p: Dictionary) -> bool:
	match String(p.k):
		"store", "feast", "pave", "trees", "mend", "drill":
			return int(p.m) >= int(p.n)
		"raise":
			return int(p.get("laid", 0)) == 1 and Lazy.l(PROJECTS).plan_of(world, pid) == null
	return false


static func same(a: Dictionary, b: Dictionary) -> bool:
	return String(a.get("id", a.get("k", ""))) == String(b.get("id", b.get("k", ""))) and String(a.get("x", "")) == String(b.get("x", ""))


## What stands, brought up to today: {} once it is done or let go.
static func keep(world, defs, pid: String, head) -> Dictionary:
	var P = Lazy.l(PROJECTS)
	var pe = _pe(world, pid)
	var cur: Dictionary = pe.ai.get(P.KEY, NONE)
	if cur.is_empty():
		return NONE
	var today: int = Clock.day(world.time)
	var now := seen(world, defs, pid, cur)
	if not cur.has("s"):
		cur["s"] = today
		cur["l"] = now
	if now > int(cur.l):
		cur["s"] = today
		if cur.has("m"):
			cur["m"] = int(cur.m) + now - int(cur.l)
	cur["l"] = now
	var finished: bool = P.done(world, defs, pid, cur)
	var mine: bool = head != null and head.id == world.pc   # (what the player chose stands until it's done, or they drop it)
	if not finished and (mine or (today - int(cur.s) < STALL_DAYS and (not String(cur.k) in BAND_KINDS or today - int(cur.get("t", today)) < P.BAND_REST_DAYS))):
		return cur
	if finished:
		if String(cur.k) == "feast":
			hold_feast(world, defs, pid)
		world.record("project_done", [], {"place": pid, "k": String(cur.k), "x": String(cur.get("id", cur.get("x", "")))}, pid == P._pc_home(world))
	var no := {}
	for k in pe.ai.get(REST, NONE):
		if int(pe.ai[REST][k]) > today:
			no[k] = int(pe.ai[REST][k])
	no[String(cur.get("id", cur.k))] = today + REST_DAYS
	pe.ai[REST] = no
	drop(world, defs, pid, head)
	return NONE


## The project let go of, and its plan with it: what was brought for it goes home with the head.
static func drop(world, defs, pid: String, head) -> void:
	var P = Lazy.l(PROJECTS)
	var pl = P.plan_of(world, pid)
	if pl != null and head != null:
		Lazy.l(BUILDING).cancel(world, defs, head, int(pl.id))
	_pe(world, pid).ai.erase(P.KEY)


## A project's own measure today, only ever compared with itself: what is in the stores, laid, planted, or brought.
static func seen(world, defs, pid: String, p: Dictionary) -> int:
	match String(p.get("k", "")):
		"store", "feast":
			return count(world, defs, pid, works_at(defs, p))
		"pave":
			return stone_laid(world, pid)
		"trees":
			return _trees(world, defs, pid, String(p.x))
		"mend":
			return -_worn(world, defs, Places.area(world, pid), _hands(world, pid)).size()
		"drill":
			return int(p.get("h", 0))
		"food":
			return roundi(Lazy.l(PROJECTS)._food_days(world, defs, pid))
		"build", "plant", "raise":
			var pl = Lazy.l(PROJECTS).plan_of(world, pid)
			if pl == null:
				return 0
			var n := roundi(float(pl.get("labour", 0.0)) / 60.0)
			for item in pl.get("delivered", NONE):
				n += int(pl.delivered[item])
			return n
	return Clock.day(world.time)   # (a band out, a teacher sought: judged by Projects)


## The processes a project's hands work at.
static func works_at(defs, p: Dictionary) -> Array:
	return p.by if p.has("by") else (_dishes(defs) if String(p.k) == "feast" else row_of(p).get("by", NO_LIST))


## How far along a project is: [done, of how many], or [] when there is no telling.
static func progress(world, defs, pid: String, p: Dictionary) -> Array:
	match String(p.get("k", "")):
		"store", "feast", "pave", "trees", "mend", "drill":
			return [clampi(int(p.m) + maxi(0, seen(world, defs, pid, p) - int(p.l)), 0, int(p.n)), int(p.n)]
		"food":
			return [roundi(Lazy.l(PROJECTS)._food_days(world, defs, pid)), int(p.get("n", 0))]
		"build", "plant", "raise":
			var pl = Lazy.l(PROJECTS).plan_of(world, pid)
			if pl == null:
				return NO_LIST
			var B = Lazy.l(BUILDING)
			var all: Dictionary = B.inputs_of(defs, pl)
			var short: Dictionary = B.missing(defs, pl)
			var n := 0
			var got := 0
			for item in all:
				n += int(all[item])
				got += int(all[item]) - int(short.get(item, 0))
			return [got + int(float(pl.get("labour", 0.0)) / Clock.HOUR), n + ceili(float(B.labour_of(defs, pl)))]
	return NO_LIST


## A feast got ready for is held, by whoever heads the village, by the hearth.
static func hold_feast(world, defs, pid: String) -> void:
	var F = Lazy.l(COMFORT)
	var folk: Array = Places.members(world, pid).filter(func(m): return m.kind == "person" and m.alive and m.id != world.pc and not m.in_break)
	if folk.size() >= int(F.FEAST_MIN_GUESTS) and F.could_hold(world, defs, pid, folk):
		F.hold(world, defs, folk[0], folk)


# --- laying out ----------------------------------------------------------------------------------

static func _site(world, defs, home: Rect2i, type: String) -> Vector2i:
	if bool(defs.get_def("structures", type).get("lamp", false)):
		return Lazy.l("res://sim/systems/village_lights.gd").site(world, defs, home, type)
	return Lazy.l(PRIORITIES).site_for(world, defs, home, type)


## A `raise`'s plan laid (Projects.lay): over what stands, or on a site of its own. "" or why not.
static func lay(world, defs, pid: String, p: Dictionary) -> String:
	if p.has("on"):
		var U = Lazy.l(UPGRADES)
		var s = U.structure(world, int(p.on))
		for m in _hands(world, pid):
			if s != null and U.place(world, defs, m, s) == "":
				world.plans[-1][Lazy.l(PROJECTS).KEY] = 1
				p["laid"] = 1
				return ""
		return "nobody can"
	var type := String(p.x)
	var by = Lazy.l(PROJECTS).maker(world, defs, pid, type)
	if by == null and _maker(world, defs, pid, type):
		by = world.pc_entity()
	var at := _site(world, defs, Places.area(world, pid), type) if by != null else Vector2i(-1, -1)
	if at.x < 0:
		return "no room"
	var why: String = Lazy.l(BUILDING).place(world, defs, type, at, by.id)
	if why == "":
		world.plans[-1][Lazy.l(PROJECTS).KEY] = 1
		p["laid"] = 1
	return why


# --- working it ----------------------------------------------------------------------------------

## Whether the work is `e`'s own trade: their best craft, the one they live for, or one they lean to.
static func own_trade(defs, e, skill: String) -> bool:
	return skill != "" and (skill == Lazy.l("res://sim/systems/purpose.gd").best_skill(e) or skill == Lazy.l(LONGING).goal_skill(defs, e) \
			or float(Lazy.l("res://sim/systems/leanings.gd").mult(e, skill)) > 1.2)


static func _skill(defs, pid: String) -> String:
	return String(defs.get_def("processes", pid).get("skill", "")) if defs.has("processes", pid) else ""


static func left(p: Dictionary) -> bool:
	return int(p.m) < int(p.n)


## `e` takes up `goal` (the bubble and the hourly tier): whether it is the village's work or only their own.
static func whose(e, goal: Dictionary) -> void:
	if goal.has("project"):
		e.ai[FOR_ALL] = 1
	else:
		e.ai.erase(FOR_ALL)


## The bubble's option for `e`, for the kinds this file adds (Projects.option asks).
static func option(world, defs, e, pid: String, p: Dictionary, score: float) -> Dictionary:
	if not fed(world, defs, pid):
		return NONE
	var o: Dictionary = NONE
	match String(p.k):
		"store", "feast":
			if not left(p):
				return NONE
			var got := step(world, defs, e, works_at(defs, p), look(world, defs, e, pid))
			if got.is_empty():
				return NONE
			if bool(got[1]) and String(got[0]) == String(got[2]):
				o = {"name": "pursue_aim", "process": String(got[0])}
			else:
				o = {"name": "longing", "src": "project", "lift": 0, "job": {"pid": String(got[0]), "gather": bool(got[1]), "p": String(got[2])}}
			o["score"] = score if own_trade(defs, e, _skill(defs, String(got[2]))) else JOIN
		"pave":
			if left(p):
				o = stone_step(world, defs, e, look(world, defs, e, pid))
				if not o.is_empty():
					o["name"] = String(o.goal)
					o.erase("goal")
					o["score"] = score if own_trade(defs, e, "construction") or own_trade(defs, e, "mining") else JOIN
		"mend":
			var worn: Array = _worn(world, defs, Places.area(world, pid), [e])
			if not worn.is_empty() and Lazy.l(PRIORITIES).home_plan(world, defs, Places.area(world, pid)) == null:
				o = {"name": "plan_build", "type": String(worn[0].type), "on": int(worn[0].id), "mend": true, "score": score}
		"trees":
			if left(p):
				o = Lazy.l(SAPLINGS).chore(world, defs, e).duplicate()
				if not o.is_empty():
					o["score"] = score
		"drill":
			var pr := _drill_of(world, defs, e)
			if left(p) and pr != "":
				o = {"name": "drill", "process": pr, "structure": int(Lazy.l(TRAINING).station_at_home(world, defs, e, pr).id), "score": score}
	if not o.is_empty():
		o["project"] = 1
	return o


## An hour's drill, counted (Training.drilled, every live round; the day step's own).
static func drilled(world, e, minutes: float) -> void:
	if off or e.id == world.pc:
		return
	var p: Dictionary = Lazy.l(PROJECTS).of_e(world, e)
	if String(p.get("k", "")) == "drill":
		p["h"] = int(p.get("h", 0)) + roundi(minutes / 60.0)


## The day step's and tier 3's share of it (Projects.member_day asks). The hours used.
static func member_day(world, defs, e, pid: String, p: Dictionary, hours: float, d) -> float:
	if not fed(world, defs, pid):
		return 0.0
	match String(p.k):
		"store", "feast":
			return _make_day(world, defs, e, pid, p, hours, d) if left(p) and d.store != null else 0.0
		"pave":
			var c := look(world, defs, e, pid, true, d.supply)
			var way := stone_step(world, defs, e, c)
			if way.is_empty() or not left(p):
				return 0.0
			return Lazy.l(WISHES)._stone_day(world, defs, d, way, minf(hours, PAVE_HOURS))
		"mend":
			var W = Lazy.l(WEAR)
			for s in _worn(world, defs, d.home, [e]):
				if W.plan_on(world, int(s.id)) != null or W.lay_mend(world, defs, e, s) == "":
					var pl = W.plan_on(world, int(s.id))
					if pl != null:
						return Lazy.l(CHRONICLE)._build(world, defs, e, pl, hours, d.supply, d.taken)
		"trees":
			return Lazy.l(SAPLINGS).member_day(world, defs, e, hours, {}) if left(p) else 0.0
		"drill":
			var pr := _drill_of(world, defs, e)
			if pr == "" or not left(p):
				return 0.0
			var h := minf(hours, 2.0)
			var sk := _skill(defs, pr)
			Lazy.l("res://sim/systems/work.gd").grow_skill(defs, e, sk, h * maxf(1.0, float(Lazy.l(TRAINING).home_rate(world, defs, e, sk))))
			drilled(world, e, h * 60.0)
			return h
	return 0.0


## A share of the day at what is to be put by. What is left of it, too short for a round, is kept for the next day
## (`ai.proj_b`, hundredths of an hour, SAVED_MOST at most), and the hours of MAKE_DAYS are worked together.
static func _make_day(world, defs, e, pid: String, p: Dictionary, hours: float, d) -> float:
	var by := works_at(defs, p)
	var give: float = hours if by.any(func(pr): return own_trade(defs, e, _skill(defs, String(pr)))) else hours * JOIN_HOURS
	var had := float(e.ai.get(BEGUN, 0)) / 100.0
	if (Clock.day(world.time) + e.id) % MAKE_DAYS != 0 and had + give <= SAVED_MOST:
		e.ai[BEGUN] = roundi((had + give) * 100.0)
		return give
	var c := look(world, defs, e, pid, true, Lazy.l(LONGING)._left_in_land(world, defs, d))
	c["not_now"] = {}
	var used := 0.0
	var can := false
	for i in MAKE_TRIES:
		var got := step(world, defs, e, by, c)
		if got.is_empty() or used >= had + give - 0.05:
			break
		can = true
		var u := 0.0
		var left_h := had + give - used
		if bool(got[1]):   # (what a round lacks goes to the stores, so that one can cut the poles and another make the staff)
			u = Lazy.l(CHRONICLE)._work(world, defs, e, String(got[0]), left_h, d.store.storage, d.slots, d.supply, d.taken, d.home, 1 << 30 if String(got[0]) == String(got[2]) else STEP_MOST)
		else:
			u = Lazy.l(SELLING).make(world, defs, d, String(got[0]), left_h, 1 << 29 if String(got[0]) == String(got[2]) else STEP_MOST)   # (as many as the project asks, not what a buyer would take)
		used += u
		if u <= 0.0:
			c.not_now[String(got[2])] = true
		else:
			var no: Dictionary = c.not_now
			c = look(world, defs, e, pid, true, Lazy.l(LONGING)._left_in_land(world, defs, d))
			c["not_now"] = no
	var kept := minf(maxf(0.0, had + give - used), SAVED_MOST) if can else 0.0
	if kept > 0.05:
		e.ai[BEGUN] = roundi(kept * 100.0)
	else:
		e.ai.erase(BEGUN)
	return clampf(used + kept - had, 0.0, hours)


# --- words ---------------------------------------------------------------------------------------

## "Ore for the forge: 14 of 40." The sheet has the icon and the number instead.
static func words(world, defs, pid: String, p: Dictionary) -> String:
	var how := progress(world, defs, pid, p)
	return "%s%s." % [String(row_of(p).words), (": %d of %d" % how) if not how.is_empty() else ""]


## What a head may choose from now: [{k, words, how (what it comes to: "0/40", or the building), icon, behind (how many want it most)}], the best first.
static func menu(world, defs, pid: String, e) -> Array:
	var out := []
	var all := offers(world, defs, pid, e)
	var want: Dictionary = Lazy.l("res://sim/systems/backing.gd").behind(world, defs, pid, all)
	for o in all:
		var p: Dictionary = o.p
		if not p.has("id"):
			continue
		var how := ("0/%d" % int(p.n)) if p.has("m") else String(defs.get_def("structures", String(p.x)).label)
		out.append({"k": String(o.id), "words": String(row_of(p).words), "how": how, "icon": String(p.x) if String(p.k) in ["build", "raise"] else icon(p), "behind": int(want.get(String(o.id), 0))})
	return out


static func icon(p: Dictionary) -> String:
	return String(row_of(p).get("icon", ""))
