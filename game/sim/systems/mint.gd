extends RefCounted
## Minting (0.97; the designer, 2026-12-12: "minting in 0.97 exactly as proposed"; earlier, of
## minting: "possible but REALLY difficult"). Every number is data/config/mint.json's.
##
##  - **Silver** (systems/silver.gd `sites`): one or two veins a map, none on some (`veins` weights, a hash of the map's
##    seed: never a draw), each `vein_tiles` tiles of rock along a hill's face (a tile of rock with open
##    ground beside it, inside a hill: `DEEP` rock in the 5 x 5 about it), as far from every village as
##    the rock allows (`far` at the least, `apart` between two). Terrain `silver_vein`: not walked,
##    mined from beside with an iron pickaxe only (Mine silver, four hours, two ore; the face spent a
##    month). A made map gets its veins when it is made (Mapgen's last step, after everything else, so
##    nothing else on it moves) and keeps the list in its meta (`silver`, tile pairs); an older made map
##    is given them once on load (`stamp_made`, before the world is attached to it), by the same rule
##    from the same terrain and seed, so it gets what a map made today from that seed would. The
##    hand-made maps (the checks' slice region, the grown region) have none.
##  - **Smelting**: three ore and two charcoal at a lit forge, smithing taught and 10, one ingot. A home
##    craft for villagers (systems/home_crafts.gd), as iron is, never in the player's household.
##  - **The die** (`forge_die`): two iron at a forge, smithing 25 (raw), six hours. Cracks on
##    `die_cracks` of strikes.
##  - **The mint**: a plan-gated building (ruins and a market town's trader carry the plan, as any
##    other), station `mint`, keeping the ingots and the die.
##  - **Striking** (`strike_coin`, `mints`): only the head of a village (Places.head_of), at their own
##    village's mint, with a die in the pack or the mint's store: a silver ingot to exactly ten coin
##    (no yield, nothing saved).
##  - **What a strike costs** (`after_strike`): the coin struck on the land (`minted`, on the homestead
##    entity) lowers every coin's worth (Trade.coin_worth: coin_value x supply / (supply + minted)), so
##    prices in coin rise for everyone; the heads of villages within a pact's reach that have no pact
##    with the striker's village think `regard` less of the striker and hold a grudge (`grudge` heat, a
##    fresh strike heating it by half that: Grudges acts on a hot one, a raid); event `coin_struck`, the
##    `coiner` deed (Repute: word of it travels as news, and strangers think less of a coiner).
##  - **NPC heads** (`day`, from Bands.day, live and in a skip; never the player's home): on `npc_chance`
##    of days (a hash of the place and the day: no draw), a head who knows the mint plan does one thing:
##    strikes an ingot (a mint, a die, and an ingot at home, while ten coin are worth `npc_margin` times
##    the ingot or more), else has the die cut (silver at home, a smith of 25 with a forge and two iron),
##    else has silver dug (a vein within `npc_reach`, an iron pickaxe at home: a round by the numbers).
##    The mint itself is raised through Buildings.want (`wants_mint`); the ore is smelted as a home
##    craft. By the same rules as the player's, one step a lucky day: rare.
##
## Ties and cost: terrain and Work (gathering, the forge, the station, the `mints` refusal and
## completion), Plans (the plan, ruins, far `makes`), Home crafts (the smelt), Buildings.want (the
## mint), Trade (coin's worth: Far's and Trip's prices follow), Pacts (reach, between), Social (regard),
## Grudges, Repute and News (the coiner's name), Bands.day (the NPC day). Cost: nothing a tick; a strike
## is a pass over the map's places; the NPC day is a hash a place, the rest only for the few it passes
## and whose head knows the plan; the veins are worked out once a map (a strided pass over its rock).
## New state, whole numbers only: the homestead's `ai.minted`, the made map's `meta.silver`.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Social := preload("res://sim/systems/social.gd")
const Silver := preload("res://sim/systems/silver.gd")

const PLAN := "mint"
const STATION := "mint"
const STRIKE := "strike_coin"
const SMELT := "smelt_silver"
const DIG := "mine_silver"
const CUT := "forge_die"
const DIE := "coin_die"
const INGOT := "silver_ingot"
const ORE := "silver_ore"
const COIN := "coin"
const VEIN := "silver_vein"
const PICK := "pickaxe"
const SILVER_ENOUGH := 9   # ore (an ingot counted as its three) a village digs up to, for the NPC day
const NONE := {}
const NO_LIST := []

const PACTS := "res://sim/systems/pacts.gd"
const GRUDGES := "res://sim/systems/grudges.gd"
const PLANS := "res://sim/systems/plans.gd"
const TRADE := "res://sim/systems/trade.gd"
const WORK := "res://sim/systems/work.gd"
const FIRE := "res://sim/systems/fire.gd"
const KNOWLEDGE := "res://sim/systems/knowledge.gd"


static func cfg(defs) -> Dictionary:
	return defs.config.get("mint", NONE)


# --- silver on the map -------------------------------------------------------------------------

## An older made map (Mapgen.from_save's {src, made}, its meta with no `silver`): its veins laid by the
## same rule, its rows and its save form's terrain written again, and the list kept in the meta (the
## same dictionary in both), so the next save carries them and the next load does nothing. Before the
## world attaches to it: nothing else has seen the map yet. The tiles laid.
static func stamp_made(defs, got: Dictionary) -> Array:
	var src: Dictionary = got.src
	var meta: Dictionary = src.meta
	var rows: PackedStringArray = src.rows
	var w := int(meta.size[0])
	var h := int(meta.size[1])
	var g := PackedByteArray()
	for r in rows:
		g.append_array(r.to_ascii_buffer())
	var made: Dictionary = got.made
	var list := Silver.sites(defs, g, w, h, meta.get("places", NO_LIST), int(String(made.get("seed", "0")).to_int()))
	meta["silver"] = list
	made.meta["silver"] = list   # (the same dictionary as src's: Mapgen.from_save; said twice so it can't drift)
	if list.is_empty():
		return list
	Silver.lay(g, w, list)
	var out := PackedStringArray()
	for y in h:
		out.append(g.slice(y * w, (y + 1) * w).get_string_from_ascii())
	src["rows"] = out
	made["terrain"] = Lazy.l("res://sim/systems/mapgen.gd").terrain_form(out)
	return list


## The veins of the world's map ([[x, y], ...]): its meta's (a made map), else none.
static func veins(world) -> Array:
	var more: Array = Lazy.l("res://sim/systems/seams.gd").silver(world)   # 1.2 (new_seams): silver struck since
	if world.map_src == null or world.map_src.is_empty():
		return more
	var base: Array = world.map_meta().get("silver", NO_LIST)
	return base if more.is_empty() else base + more


# --- coin's worth --------------------------------------------------------------------------------

## The coin struck on this land so far.
static func minted(world) -> int:
	var h = world.entities.get(world.homestead) if world != null else null
	return int(h.ai.get("minted", 0)) if h != null else 0


## Coin's worth now against what it was before any was struck (1.0, falling).
static func debase(world, defs) -> float:
	var m := minted(world)
	if m <= 0:
		return 1.0
	var s := float(cfg(defs).get("supply", 400))
	return s / (s + float(m))


# --- the player's (and anyone's) striking ------------------------------------------------------

static func _at(world, s: Dictionary) -> String:
	return Lazy.l("res://sim/systems/hospitality.gd").place_of(world, s)   # (the designer, 2026-12-21: a mint on the village's outskirts is its own too)


static func _is_mint(defs, s: Dictionary) -> bool:
	return STATION in defs.get_def("structures", String(s.type)).get("station_tags", NO_LIST)


## The mint of `e`'s own village they stand beside, or null.
static func mint_beside(world, defs, e):
	if e.pos == null:
		return null
	var home := Places.home_id(world, e)
	var Fire = Lazy.l(FIRE)
	for s in world.structures:
		if _is_mint(defs, s) and Fire.touches(defs, s, e.pos) and home != "" and _at(world, s) == home:
			return s
	return null


## A mint standing at the village or on its outskirts (`_at`), or null.
static func mint_at(world, defs, home: Rect2i, pid := ""):
	for s in Places.in_area(world, home):
		if _is_mint(defs, s):
			return s
	if pid != "":
		for s in world.structures:
			if _is_mint(defs, s) and _at(world, s) == pid:
				return s
	return null


## Why `e` can't strike coin here ("" if they can). Work.check asks it for a `mints` process, after the
## station (a mint beside them) is found.
static func refusal(world, defs, e) -> String:
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return "Coin is struck by a village's head, at its own mint."
	if Places.head_of(world, defs, home) != e:
		return "Only the head of %s strikes coin." % Places.label(world, home)
	var m = mint_beside(world, defs, e)
	if m == null:
		return "Only at %s's own mint." % Places.label(world, home)
	if Inventory.count(e.inventory, DIE) <= 0 and Inventory.count(m.get("storage", NO_LIST), DIE) <= 0:
		return "Needs a coin die, in your pack or the mint's store (a smith of 25 cuts one at a forge)."
	return ""


## Work._complete for a `mints` round (the ingot already spent): exactly the outputs into the pack,
## then what a strike costs. The made dictionary.
static func struck(world, defs, e, d: Dictionary) -> Dictionary:
	var made := {}
	for o in d.get("outputs", NO_LIST):
		Inventory.add(e.inventory, String(o.item), int(o.qty))
		world.ledger_change(String(o.item), int(o.qty))
		made[String(o.item)] = int(made.get(String(o.item), 0)) + int(o.qty)
	var die_in: Array = e.inventory
	if Inventory.count(e.inventory, DIE) <= 0:
		var m = mint_beside(world, defs, e)
		die_in = m.storage if m != null else e.inventory
	after_strike(world, defs, e, Places.home_id(world, e), int(made.get(COIN, 0)), die_in)
	return made


## What a strike of `n` coin by `e` (their village `home`) costs: coin's worth on the land, the
## neighbours' regard and grudges, the coiner's name, and perhaps the die (`die_in`: where it is).
## The heads angered (ids).
static func after_strike(world, defs, e, home: String, n: int, die_in: Array) -> Array:
	var c := cfg(defs)
	var hs = world.entities.get(world.homestead)
	if hs != null and n > 0:
		hs.ai["minted"] = int(hs.ai.get("minted", 0)) + n
	var angered := neighbours(world, defs, home)
	var Grudges = Lazy.l(GRUDGES)
	var heads := []
	for pid in angered:
		var head = Places.head_of(world, defs, String(pid))
		if head == null or head == e or not head.alive or head.kind != "person" or head.id == world.pc:
			continue   # (the player, heading a village, decides what they think of it themselves)
		Social.shift(world, head.id, e.id, -float(c.get("regard", 3)))
		Grudges.hold(world, defs, head, e, "minted", float(c.get("grudge", 6)))
		heads.append(head.id)
	var mine: bool = world.entities.has(world.pc) and Places.home_id(world, world.pc_entity()) == home
	var pe = world.entities.get(int(world.place_ids.get(home, -1)))
	var first := true
	if pe != null:
		first = int(pe.ai.get("struck", 0)) <= 0
		pe.ai["struck"] = int(pe.ai.get("struck", 0)) + n   # (the coin struck at this village: its history keeps the first strike)
	world.record("coin_struck", [e.id], {"place": home, "n": n, "angered": heads.size()}, mine and first)
	if Inventory.count(die_in, DIE) > 0 and world.rng.randf() < float(c.get("die_cracks", 0.04)):
		Inventory.take(die_in, DIE, 1)
		world.ledger_change(DIE, -1)
		world.record("die_cracked", [e.id], {"place": home}, mine)
	return heads


## The villages a strike at `home` angers: lived in, within a pact's reach, with no pact with it.
static func neighbours(world, defs, home: String) -> Array:
	var out := []
	if home == "" or Places.is_group_home(home) or not world.place_ids.has(home):
		return out
	var Pacts = Lazy.l(PACTS)
	for p in world.map.places:
		var pid := String(p.id)
		if pid == home or not world.place_ids.has(pid) or Places.is_group_home(pid) or Places.members(world, pid).is_empty():
			continue
		if not Pacts.in_reach(world, defs, home, pid) or not Pacts.between(world, home, pid).is_empty():
			continue
		out.append(pid)
	return out


# --- NPC heads ---------------------------------------------------------------------------------

## Once a day (Bands.day, live and in a skip).
static func day(world, defs) -> void:
	var c := cfg(defs)
	if c.is_empty() or not defs.has("processes", STRIKE):
		return
	var chance := roundi(float(c.get("npc_chance", 0.2)) * 1000.0)
	var d := Clock.day(world.time)
	var pc_home := Places.home_id(world, world.pc_entity()) if world.entities.has(int(world.pc)) else ""
	for p in world.map.places:
		var pid := String(p.id)
		if pid == pc_home or not world.place_ids.has(pid) or Places.is_group_home(pid):
			continue
		if absi(hash([pid, d, "mint"])) % 1000 >= chance:
			continue   # (not today: the cheap test first)
		npc_turn(world, defs, pid)


## One village's turn (the day passed its hash): what its head does toward coin, "" for nothing, else
## "struck", "die", or "dug".
static func npc_turn(world, defs, pid: String) -> String:
	var head = Places.head_of(world, defs, pid)
	if head == null or head.id == world.pc or not head.alive or not Lazy.l(PLANS).knows(head, PLAN):
		return ""
	var home := Places.area(world, pid)
	var folk: Array = Places.members(world, pid).filter(func(m): return m.kind == "person" and m.alive and m.id != world.pc and not m.ai.has("trader"))
	if npc_strike(world, defs, head, pid, home):
		return "struck"
	var silver := _held(world, defs, home, folk, INGOT) + _held(world, defs, home, folk, ORE)
	if silver > 0 and _held(world, defs, home, folk, DIE) <= 0:
		return "die" if npc_cut(world, defs, pid, home, folk) else ""
	if _held(world, defs, home, folk, INGOT) * 3 + _held(world, defs, home, folk, ORE) >= SILVER_ENOUGH or not worth_striking(world, defs):
		return ""   # (silver enough at home for now, or coin no longer worth the striking: no more dug)
	return "dug" if npc_dig(world, defs, pid, home, folk) else ""


static func _held(world, defs, home: Rect2i, folk: Array, item: String) -> int:
	var n := Places.count_at(world, defs, home, item)
	for m in folk:
		n += Inventory.count(m.inventory, item)
	return n


## Takes one `item` from the stores at home, else a pack of the folk: where it came from, or null.
static func _take_one(world, defs, home: Rect2i, folk: Array, item: String):
	var s = Places.store_with(world, defs, home, item)
	if s != null:
		Inventory.take(s.storage, item, 1)
		return s.storage
	for m in folk:
		if Inventory.count(m.inventory, item) > 0:
			Inventory.take(m.inventory, item, 1)
			return m.inventory
	return null


## Whether ten coin are worth the striking to an NPC head: `npc_margin` times the ingot's worth.
static func worth_striking(world, defs) -> bool:
	var Trade = Lazy.l(TRADE)
	var ten: float = 10.0 * Trade.coin_worth(world, defs)
	return ten >= float(cfg(defs).get("npc_margin", 2.0)) * Trade.base_worth(defs, INGOT)


## The head strikes an ingot at their mint: true if they did.
static func npc_strike(world, defs, head, pid: String, home: Rect2i) -> bool:
	var m = mint_at(world, defs, home, pid)
	if m == null or not worth_striking(world, defs):
		return false
	var die_in: Array = NO_LIST
	if Inventory.count(head.inventory, DIE) > 0:
		die_in = head.inventory
	else:
		var s = Places.store_with(world, defs, home, DIE)
		if s == null:
			return false
		die_in = s.storage
	var ingots := Places.count_at(world, defs, home, INGOT) + Inventory.count(head.inventory, INGOT)
	if ingots <= 0:
		return false
	var d: Dictionary = defs.get_def("processes", STRIKE)
	if Inventory.count(head.inventory, INGOT) > 0:
		Inventory.take(head.inventory, INGOT, 1)
	else:
		Places.take_at(world, defs, home, INGOT, 1, m)
	world.ledger_change(INGOT, -1)
	var n := 0
	for o in d.outputs:
		if String(o.item) == COIN:
			n += int(o.qty)
	if not Places.put_at(world, defs, head, home, COIN, n):
		Inventory.add(m.storage, COIN, n)   # (the mint's own store, if the house has no room)
	world.ledger_change(COIN, n)
	Lazy.l(WORK).grow_skill(defs, head, String(d.get("skill", "")), float(d.labour_minutes) / 60.0)
	world.record("made", [head.id], Lazy.l(WORK).made_data(STRIKE, {COIN: n}, {}, ""))
	after_strike(world, defs, head, pid, n, die_in)
	return true


## A smith of the village cuts a die at its forge: true if they did.
static func npc_cut(world, defs, pid: String, home: Rect2i, folk: Array) -> bool:
	var d: Dictionary = defs.get_def("processes", CUT)
	if d.is_empty() or _station_at(world, defs, home, "forge") == null:
		return false
	var need := int(d.requires.get("skill_level", 25))
	var Knowledge = Lazy.l(KNOWLEDGE)
	var Work = Lazy.l(WORK)
	var smith = null
	for m in folk:
		if float(m.skills.get("smithing", 0.0)) >= need and Work.knows_skill(defs, m, "smithing") and Knowledge.can_make(defs, m, CUT):
			smith = m
			break
	if smith == null:
		return false
	for inp in d.inputs:
		if _held(world, defs, home, folk, String(inp.item)) < int(inp.qty):
			return false
	for inp in d.inputs:
		for k in int(inp.qty):
			_take_one(world, defs, home, folk, String(inp.item))
		world.ledger_change(String(inp.item), -int(inp.qty))
	for o in d.outputs:
		if not Places.put_at(world, defs, smith, home, String(o.item), int(o.qty)):
			Inventory.add(smith.inventory, String(o.item), int(o.qty))
		world.ledger_change(String(o.item), int(o.qty))
	Work.grow_skill(defs, smith, "smithing", float(d.labour_minutes) / 60.0)
	world.record("made", [smith.id], Work.made_data(CUT, {DIE: 1}, {}, ""))
	return true


static func _station_at(world, defs, home: Rect2i, tag: String):
	for s in Places.in_area(world, home):
		if tag in defs.get_def("structures", String(s.type)).get("station_tags", NO_LIST):
			return s
	return null


## One of the village digs silver at the nearest unspent face of a vein within `npc_reach`, with the
## household's iron pickaxe: a round by the numbers (Work.yield_of), into the stores. True if they did.
static func npc_dig(world, defs, pid: String, home: Rect2i, folk: Array) -> bool:
	var list := veins(world)
	if list.is_empty():
		return false
	var d: Dictionary = defs.get_def("processes", DIG)
	var reach := int(cfg(defs).get("npc_reach", 120))
	var mid := home.get_center()
	var spent: Dictionary = world.depleted.get(DIG, NONE)
	var best := Vector2i(-1, -1)
	var bd := 1 << 30
	for t in list:
		var p := Vector2i(int(t[0]), int(t[1]))
		var dd := roundi(Vector2(p - mid).length())
		if dd > reach or dd >= bd or world.time < int(spent.get(p, 0)):
			continue
		best = p
		bd = dd
	if best.x < 0:
		return false
	var digger = null
	for m in folk:
		if Inventory.count(m.inventory, PICK) > 0:
			digger = m
			break
	if digger == null:
		if Places.count_at(world, defs, home, PICK) <= 0:
			return false
		var best_s := -1.0
		for m in folk:
			if m.alive and float(m.skills.get("smithing", 0.0)) > best_s:
				best_s = float(m.skills.get("smithing", 0.0))
				digger = m
	if digger == null:
		return false
	var Work = Lazy.l(WORK)
	var n := 0
	for o in d.outputs:
		n += Work.yield_of(world, defs, digger, d, float(o.qty))
	if not Places.put_at(world, defs, digger, home, ORE, n):
		Inventory.add(digger.inventory, ORE, n)
	world.ledger_change(ORE, n)
	if not world.depleted.has(DIG):
		world.depleted[DIG] = {}
	world.depleted[DIG][best] = world.time + int(float(d.depletes_source.regrows_after_days) * Clock.DAY)
	Work.grow_skill(defs, digger, String(d.skill), float(d.labour_minutes) / 60.0)
	world.record("made", [digger.id], Work.made_data(DIG, {ORE: n}, {}, ""))
	return true


## Buildings.want: a mint is worth raising at a village whose head knows its plan, with silver at home
## and a die there (or a smith who could cut one). Never the player's home (theirs to build).
static func wants_mint(world, defs, home_id: String, home: Rect2i, people: Array) -> bool:
	if home_id == "" or (world.entities.has(int(world.pc)) and Places.home_id(world, world.pc_entity()) == home_id):
		return false
	var head = Places.head_of(world, defs, home_id)
	if head == null or not Lazy.l(PLANS).knows(head, PLAN) or mint_at(world, defs, home, home_id) != null:
		return false
	var folk: Array = people.filter(func(m): return m.kind == "person" and m.alive)
	if _held(world, defs, home, folk, INGOT) + _held(world, defs, home, folk, ORE) <= 0:
		return false
	if _held(world, defs, home, folk, DIE) > 0:
		return true
	var need := int(defs.get_def("processes", CUT).get("requires", NONE).get("skill_level", 25))
	return folk.any(func(m): return float(m.skills.get("smithing", 0.0)) >= need)
