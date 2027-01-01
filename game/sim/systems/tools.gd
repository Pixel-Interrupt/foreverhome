extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## 0.54.2: work tools in tiers, and the tool slot (playtest: "Stone pickaxe lets you mine iron,
## but slowly. Iron pickaxe lets you mine iron at normal speed... without a stone pickaxe you
## can't mine iron at all"; "a tool slot in the inventory to indicate what's equipped, only
## equip one tool at a time, make sure the villagers go and grab tools if it can make their
## jobs faster, add creating tools to the chore board").
##
## The rule is data, one shape for both kinds (the number is the labour multiplier while held):
##  - `requires.tool_any` {item: mult}: one of them is needed (a pickaxe to mine ore: iron 1.0,
##    stone 2.0, half the pace). The old `requires.tool` "item" is the same at 1.0.
##  - `tools` {item: mult}: they speed it, never required (a hoe at sowing: iron 0.6, stone 0.8).
##  - `aided_by` (0.43: the knife) counts as a tool too, for the slot.
## One tool is held at a time: `ai.tool` (an item id; "" = put away; absent = the first tool
## carried, so a world from before 0.54.2 has its axe or knife held). Starting work, or a round
## of it, takes up the best tool carried for it (`take_up`), for the player and everyone else:
## what a round goes at is the tool held. A tool someone holds is in their pack; a household's
## spare tools are in its stores, and villagers take one from there before work it helps
## (`fetch`; the bubble walks for it, `fetch_step`), putting back the one they held.
## A household whose work wants a tool it hasn't got makes one (`want`, `job`): the stone one
## from the land, or the iron one at a forge with iron to hand.

const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

## 0.85 (playtest: "Add Hammer as a tool to speed up construction. Stone and iron like everything
## else"): building labour isn't a process, so it has a name of its own here: `BUILD`, worked as
## `BUILD_D`. An item's `builds` (a hammer: iron 0.7, stone 0.85) is its labour multiplier on a plan;
## the hammers are a family like the sickles (a speed-up, never needed), so everything above and
## below works for them as it stands: the best carried is taken up (`take_up`, Building.add_labour,
## the player's too), villagers fetch the household's from a store (`fetch_step` in the bubble,
## `fetch` away), and a household that builds and has none makes one (`_works`: a plan at home, or a
## builder of CONSTRUCTION_LEVEL), the stone one by hand, the iron one at a forge.
## Ties and cost: Tools' families, slot, fetch and making; Building.add_labour's one multiplier;
## two items and two recipes in data. No new state.
const BUILD := "build"
const BUILD_D := {"id": "build", "skill": "construction", "kind": "build"}
const CONSTRUCTION_LEVEL := 5.0

const NONE := {}
const NO_LIST := []
const SLOT := "tool"
const FETCH_REACH := 24        # tiles: a speed-up is worth a walk to a store this near (a needed tool: any store at home)
const FETCH_REST := 2 * 3600   # a fetch walk for the same tool isn't begun again inside this
const U_NEEDED := 0.4          # the household's want: a tool its work can't be done without
const U_QUICKER := 0.3         # ...one that would make its work quicker
const U_BETTER := 0.2          # ...an iron one where it has only stone, and a smith who could forge it
const SCORE_NEEDED := 0.33     # AI: as the settlement's axe was (0.37)
const SCORE_QUICKER := 0.25    # below gathering food (0.3) and the store's wants
const SCORE_UPGRADE := 0.3     # an iron axe or pickaxe for the stone one: with the household's iron gear (0.42's 0.3)
const SCORE_BETTER := 0.2      # with nothing pressing
const SCORE_FORGE := 0.3       # 0.96 (the designer: "If villagers aren't crafting tools like hammers and hoes, they should"): any tool forged at the forge from iron at home is the smith's trade, as the iron axe or pickaxe (SCORE_UPGRADE), the smelting, and a scribe's writing are


# --- what a process wants ------------------------------------------------------------------

static var _defs = null
static var _by := {}         # pid -> [needed {item: mult}, helps {item: mult}, aid item, aid yield]
static var _items := {}      # item -> true: anything held in the tool slot
static var _families := []   # [{id, items (best first), pids, needed}], in the data's order
static var _family_of := {}  # item -> index in _families


static func _ix(defs) -> void:
	if is_same(_defs, defs):
		return
	_defs = defs
	_by = {}
	_items = {}
	_families = []
	_family_of = {}
	var links := []   # [items, pid, needed] per process with a tiered map
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = d.get("requires", NONE)
		var need := {}
		var tiered := {}
		if req.has("tool_any"):
			for k in req.tool_any:
				need[String(k)] = float(req.tool_any[k])
				tiered[String(k)] = float(req.tool_any[k])
		elif req.has("tool"):
			need[String(req.tool)] = 1.0
		var help := need.duplicate()
		for k in d.get("tools", NONE):
			help[String(k)] = minf(float(help.get(String(k), 1e9)), float(d.tools[k]))
			tiered[String(k)] = float(d.tools[k])
		var a: Dictionary = d.get("aided_by", NONE)
		var aid := String(a.get("item", ""))
		if aid != "":
			help[aid] = minf(float(help.get(aid, 1e9)), float(a.get("labour_mult", 1.0)))
			# 1.1 (hf_nets): an aid that is no weapon, on work with tools in tiers (the net, with the
			# rods at fishing), is one of their family, ranked by a catch's time (labour / yield):
			# held one at a time, fetched, and made by the household like the rods. The knife (a
			# weapon) stays outside every family, as before.
			if not tiered.is_empty() and not defs.get_def("items", aid).has("weapon"):
				tiered[aid] = float(a.get("labour_mult", 1.0)) / maxf(float(a.get("yield_mult", 1.0)), 0.01)
		var ty: Dictionary = d.get("tool_yield", NONE)   # 1.3 (handaxe): ranked by a round's time over what it brings
		for k in ty:
			if tiered.has(String(k)):
				tiered[String(k)] = float(tiered[String(k)]) / maxf(float(ty[k]), 0.01)
		_by[pid] = [need, help, aid, float(a.get("yield_mult", 1.0)), ty]
		for k in help:
			_items[k] = true
		if not tiered.is_empty():
			links.append([tiered, String(pid), not need.is_empty()])
	var hammers := {}
	for id in defs.listed("items"):
		if float(defs.get_def("items", id).get("dressing", 0.0)) > 0.0:
			_items[String(id)] = true
		if defs.get_def("items", id).has("builds"):   # 0.85: the hammers, on building labour
			hammers[String(id)] = float(defs.get_def("items", id).builds)
	if not hammers.is_empty():
		_by[BUILD] = [NONE, hammers, "", 1.0]
		for k in hammers:
			_items[k] = true
		links.append([hammers, BUILD, false])
	# Families: the items tiered maps name together (the axes; the pickaxes, from mining and quarrying).
	for ln in links:
		var fam := -1
		for k in ln[0]:
			if _family_of.has(k):
				fam = int(_family_of[k])
				break
		if fam < 0:
			fam = _families.size()
			_families.append({"items": {}, "pids": [], "needed": false})
		var f: Dictionary = _families[fam]
		for k in ln[0]:
			f.items[k] = minf(float(f.items.get(k, 1e9)), float(ln[0][k]))
			_family_of[k] = fam
		f.pids.append(ln[1])
		f.needed = bool(f.needed) or bool(ln[2])
	for f in _families:
		f["food"] = f.pids.any(func(p): return defs.has("processes", p) and String(defs.get_def("processes", p).kind) == "gather" and defs.get_def("processes", p).outputs.any(func(o): return float(defs.get_def("items", o.item).get("properties", NONE).get("nutrition", 0.0)) > 0.0))   # 1.6 (hungry_fishers): it brings food in
		var order: Array = f.items.keys()
		order.sort_custom(func(x, y): return float(f.items[x]) < float(f.items[y]) or (float(f.items[x]) == float(f.items[y]) and String(x) < String(y)))
		f["order"] = order
		f["id"] = String(order[0])
	# The families whose work can't be done without them come first (the settlement's axe did).
	var needed := _families.filter(func(f): return bool(f.needed))
	var rest := _families.filter(func(f): return not bool(f.needed))
	_families = needed + rest
	_family_of = {}
	for i in _families.size():
		for k in _families[i].order:
			_family_of[k] = i


static func _of(defs, d: Dictionary) -> Array:
	_ix(defs)
	return _by.get(String(d.get("id", "")), [NONE, NONE, "", 1.0])


## {item: labour multiplier} of the tools `d` can't be done without ({} none).
static func needed(defs, d: Dictionary) -> Dictionary:
	return _of(defs, d)[0]


static func needs_tool(defs, d: Dictionary) -> bool:
	return not needed(defs, d).is_empty() or ranged(d)


## 0.96 (the designer: "active hunting needs a ranged weapon in hand, sling or bow alike, no arrows
## used; no ranged weapon = snares only"): a process with `requires.ranged` (hunt_small_game) is
## worked with a sling or a bow in hand (Arms.weapon "ranged": the one chosen, else the best
## carried; nothing is used up). Everyone's rule, through the one refusal and `available` (the AI's
## gathering picks, the day step's, a band's hunt): a villager unarmed at range snares instead.
## Ties and cost: Arms' hand (memoised); the needed-tool paths. No new state.
const RANGED_WHY := "Needs a sling or a bow in hand to hunt (without one, set snares)."

static func ranged(d: Dictionary) -> bool:
	return bool(d.get("requires", NONE).get("ranged", false))


static func armed(defs, e) -> bool:
	return not Lazy.l("res://sim/systems/arms.gd").weapon(defs, e, "ranged").is_empty()


## {item: labour multiplier} of every tool that changes `d`'s pace (the needed ones too).
static func helping(defs, d: Dictionary) -> Dictionary:
	return _of(defs, d)[1]


## Whether an item goes in the tool slot: some process needs it, goes better with it, or it dresses game.
static func takes_slot(defs, item: String) -> bool:
	_ix(defs)
	return _items.has(item)


## The tiered families, needed ones first: [{id (the best item), order (best first), items {item: mult}, pids, needed}].
static func families(defs) -> Array:
	_ix(defs)
	return _families


static func family_of(defs, item: String) -> Dictionary:
	_ix(defs)
	return _families[int(_family_of[item])] if _family_of.has(item) else NONE


# --- what someone holds --------------------------------------------------------------------

## The tool in their slot: `ai.tool` while carried; "" put away; else (never chosen, or gone
## from the pack) the first tool they carry.
static func held(defs, e) -> String:
	var t = e.ai.get(SLOT)
	if t is String:
		if t == "":
			return ""
		if Inventory.count(e.inventory, t) > 0:
			return t
	for s in e.inventory:
		if takes_slot(defs, String(s.item)):
			return String(s.item)
	return ""


## The tool working `d` would use: the best they carry for it (the one held wins a tie), or "".
## Ranked by the time a round takes, then by what a round brings (a knife at the snares).
static func used(defs, e, d: Dictionary) -> String:
	var info := _of(defs, d)
	var help: Dictionary = info[1]
	if help.is_empty() and String(info[2]) == "":
		return ""
	var h := held(defs, e)
	var best := ""
	var best_v := INF
	if h != "" and (help.has(h) or h == String(info[2])):
		best = h
		best_v = _rank(info, h)
	for s in e.inventory:
		var it := String(s.item)
		if it == best or not (help.has(it) or it == String(info[2])):
			continue
		var v := _rank(info, it)
		if v < best_v or (v == best_v and best != h and it < best):
			best = it
			best_v = v
	return best


static func _rank(info: Array, item: String) -> float:
	var m := float(info[1].get(item, 1.0))
	var y := float(info[3]) if item == String(info[2]) else 1.0
	if info.size() > 4:
		y *= float(info[4].get(item, 1.0))
	return m / maxf(y, 0.01)


## 1.1 (hf_nets): a catch's time with `item` held at `d` against none (labour / yield): a rod's pace,
## a net's bigger catch, the knife's more meat. The one order tools are chosen, fetched, and packed by.
static func rank(defs, d: Dictionary, item: String) -> float:
	return _rank(_of(defs, d), item)


## The labour multiplier `e` works `d` at: the tool used's number, 1 with none (a needed tool
## missing: 1, as the work is refused anyway).
static func mult(defs, e, d: Dictionary) -> float:
	var t := used(defs, e, d)
	if t == "":
		return 1.0
	var m := float(helping(defs, d).get(t, 1.0))
	for s in e.inventory:   # 0.64: a Tireless tool (systems/enchant.gd) works quicker
		if s.has("en") and String(s.item) == t:
			return m * Lazy.l("res://sim/systems/enchant.gd").tool_mult(defs, e, t)
	return m


## The aid's yield multiplier (0.43: the knife at the snares) when the tool used is that item.
## 1.3 (handaxe; the designer: "works cutting down trees, just slowly and badly compared to the normal
## axe"): and a process's `tool_yield` {item: x} for the tool used: a handaxe at felling brings less.
static func yield_mult(defs, e, d: Dictionary) -> float:
	var info := _of(defs, d)
	var by: Dictionary = info[4] if info.size() > 4 else NONE
	if String(info[2]) == "" and by.is_empty():
		return 1.0
	var t := used(defs, e, d)
	var m := float(by.get(t, 1.0)) if t != "" else 1.0
	if String(info[2]) != "" and t == String(info[2]):
		m *= float(info[3])
	return m


## "" when `d` needs no tool or one is carried (starting the work takes it up); else why not.
static func refusal(defs, e, d: Dictionary) -> String:
	if ranged(d) and not armed(defs, e):
		return RANGED_WHY   # 0.96
	var need := needed(defs, d)
	if need.is_empty():
		return ""
	for k in need:
		if Inventory.count(e.inventory, String(k)) > 0:
			return ""
	return "Needs %s." % words(defs, need)


## "an axe or a stone axe": the tools of a map, the quickest first.
static func words(defs, m: Dictionary) -> String:
	var order: Array = m.keys()
	order.sort_custom(func(x, y): return float(m[x]) < float(m[y]) or (float(m[x]) == float(m[y]) and String(x) < String(y)))
	var bits := PackedStringArray()
	for k in order:
		bits.append(an(defs, String(k)))
	return Words.or_list(bits)


static func an(defs, item: String) -> String:
	var l := String(defs.get_def("items", item).get("label", item)).to_lower()
	return ("an " if l.length() > 0 and l[0] in "aeiou" else "a ") + l


## Takes up the tool working `d` would use (a round of it, or starting it). Returns it.
static func take_up(defs, e, d: Dictionary) -> String:
	var t := used(defs, e, d)
	if t != "" and held(defs, e) != t:
		e.ai[SLOT] = t
	if t != "" and String(e.ai.get(MADE, "")) == t:
		e.ai.erase(MADE)   # (made for the household, and put to work by its maker: theirs to hold)
	return t


## The equip_tool command: `item` into the slot ("" puts it away).
static func equip(defs, e, item: String) -> String:
	if item == "":
		e.ai[SLOT] = ""
		return ""
	if not takes_slot(defs, item):
		return "That isn't a tool."
	if Inventory.count(e.inventory, item) <= 0:
		return "%s isn't carrying %s." % [e.name, an(defs, item)]
	e.ai[SLOT] = item
	return ""


# --- the household's tools -------------------------------------------------------------------

## Whether `e` has a tool for `d` carried or free in a store at home (one a housemate holds is not free).
static func available(world, defs, e, d: Dictionary) -> bool:
	if ranged(d) and not armed(defs, e):
		return false   # 0.96: in hand, never fetched for the work (arming is Stances' and Arms')
	var need := needed(defs, d)
	if need.is_empty():
		return true
	for k in need:
		if Inventory.count(e.inventory, String(k)) > 0:
			return true
	return not _in_stores(world, defs, e, d, INF).is_empty()


## [store, item] of the best tool for `d` free in a store at `e`'s home that is quicker than
## `than` (a multiplier), or [].
static func _in_stores(world, defs, e, d: Dictionary, than: float) -> Array:
	var help := helping(defs, d)
	if help.is_empty():
		return NO_LIST
	var Places = Lazy.l("res://sim/systems/places.gd")
	var hid: String = Places.home_id(world, e)
	if hid == "" or Places.is_group_home(hid):
		return NO_LIST
	var Arms = Lazy.l("res://sim/systems/arms.gd")
	var best := []
	var best_m := than
	var info := _of(defs, d)
	for s in Places.stores(world, defs, Places.area(world, hid)):
		for k in help:
			var r := _rank(info, String(k))   # (1.1: by a catch's time, so a net counts for its catch: the same order as the pace for every other tool)
			if r > best_m or (r == best_m and (best.is_empty() or String(best[1]) != String(k))) or Inventory.count(s.storage, String(k)) <= 0:
				continue
			if r == best_m and Arms.finest(s.storage, String(k)) <= Arms.finest(best[0].storage, String(k)):
				continue   # 1.3 (fetch_best): the same tool in two stores, the finer one
			best = [s, String(k)]
			best_m = r
	return best


## A villager away from the player (tiers 2 and 3, the day step) takes the best free tool for
## `d` from a store at home when it's better than what they carry: what they held goes back
## (not the weapon in their hand: an axe used as one stays). True if they took one.
static func fetch(world, defs, e, d: Dictionary) -> bool:
	if e.id == world.pc or e.ai.has("trader"):
		return false
	if helping(defs, d).is_empty():
		return false
	var have := mult(defs, e, d) / maxf(yield_mult(defs, e, d), 0.01) if used(defs, e, d) != "" else INF   # (1.1: a catch's time, as `_in_stores` ranks them)
	var got := _in_stores(world, defs, e, d, have)
	if got.is_empty():
		return false
	_swap(world, defs, e, got[0], String(got[1]))
	return true


static func _swap(world, defs, e, store, item: String) -> void:
	var old := held(defs, e)
	Inventory.move(store.storage, e.inventory, item, 1, Inventory.BEST)
	if old != "" and old != item and not _in_hand(defs, e, old):
		var Places = Lazy.l("res://sim/systems/places.gd")
		var into = Places.store_for(world, defs, e, Places.home_area(world, e), old)
		if into == null and Places.accepts(defs, store, old):
			into = store
		if into != null:   # 1.5 (found by check_decay047: a hammer left in the granary the hoe came from): nowhere takes it, it stays in the pack
			Inventory.move(e.inventory, into.storage, old, 1)
	e.ai[SLOT] = item


static func _in_hand(defs, e, item: String) -> bool:
	if not defs.get_def("items", item).has("weapon"):
		return false
	var Arms = Lazy.l("res://sim/systems/arms.gd")
	for kind in ["melee", "ranged"]:
		if String(Arms.hand(defs, e, kind).get("item", "")) == item:
			return true
	return false


## 0.96 (playtest: "Villagers don't seem to be using hammers"): someone who set out for a tool
## (`tool_fetch`, fetch_step's walk) takes it up when they stand beside a store at home that has
## it, whatever they do next (AI._do). Before, the tool was only taken at the work itself: they
## reached the store, their next think walked them back to the work, and the fetch's rest had
## them work without it. True if they took it.
static func collect(world, defs, e) -> bool:
	var fr = e.ai.get("tool_fetch")
	if not (fr is Dictionary) or e.pos == null or world.time - int(fr.get("t", 0)) >= FETCH_REST:
		return false
	var item := String(fr.get("item", ""))
	var Places = Lazy.l("res://sim/systems/places.gd")
	var hid: String = Places.home_id(world, e)
	if hid == "" or Places.is_group_home(hid):
		return false
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	for s in Places.stores(world, defs, Places.area(world, hid)):
		if Inventory.count(s.storage, item) > 0 and Fire.touches(defs, s, e.pos):
			_swap(world, defs, e, s, item)
			e.ai.erase("tool_fetch")
			return true
	return false


## The bubble (AI._do, before work starts): beside the store, the tool is taken at once; else
## a walk there when it's near (a needed tool: any store at home). True when the turn went on
## the walk (the work waits).
static func fetch_step(world, defs, e, pid: String) -> bool:
	if e.id == world.pc or e.pos == null or e.ai.has("trader") or e.in_break:
		return false
	var d: Dictionary = BUILD_D if pid == BUILD else defs.get_def("processes", pid)
	if helping(defs, d).is_empty():
		return false
	var have := mult(defs, e, d) / maxf(yield_mult(defs, e, d), 0.01) if used(defs, e, d) != "" else INF   # (1.1: a catch's time, as `_in_stores` ranks them)
	var got := _in_stores(world, defs, e, d, have)
	if got.is_empty():
		return false
	var store = got[0]
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	if Fire.touches(defs, store, e.pos):
		_swap(world, defs, e, store, String(got[1]))
		e.ai.erase("tool_fetch")
		return false
	var fr = e.ai.get("tool_fetch")
	if fr is Dictionary and String(fr.get("item", "")) == String(got[1]) and world.time - int(fr.get("t", 0)) < FETCH_REST:
		return false   # (set out for it lately and never got there: work without it)
	var reach := INF if needs_tool(defs, d) else float(FETCH_REACH)
	if (Vector2(store.pos[0], store.pos[1]) - Vector2(e.pos)).length() > reach:
		return false
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var Places = Lazy.l("res://sim/systems/places.gd")
	var spot: Vector2i = Places.beside(world, defs, store, e.pos)
	if spot.x < 0:
		return false
	e.ai["tool_fetch"] = {"item": String(got[1]), "t": world.time}
	AI._walk(world, defs, e, spot)
	return true


# --- making them -----------------------------------------------------------------------------

## Whether the household works at a family's processes: a field at home (sowing, tending,
## harvesting), someone who knows a taught skill a gathering of it is of (the smith mines), or,
## for felling, a forge at home (the settlement's axe, as since slice 6) or woods it clears (0.54).
static func _works(world, defs, home_id: String, people: Array, home: Rect2i, fam: Dictionary, cache: Dictionary) -> bool:
	for pid in fam.pids:
		if pid == BUILD:   # 0.85: the hammers: a household that builds (a plan at home, or a practised builder)
			for pl in world.plans:
				if home.has_point(Vector2i(int(pl.pos[0]), int(pl.pos[1]))):
					return true
			for o in people:
				if o.id != world.pc and float(o.skills.get("construction", 0.0)) >= CONSTRUCTION_LEVEL:
					return true
			continue
		var d: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = d.get("requires", NONE)
		if String(req.get("station", "")) == "field":
			if not cache.has("fields"):
				cache["fields"] = not Lazy.l("res://sim/systems/farming.gd").fields_in(world, defs, home).is_empty()
			if cache.fields:
				return true
		var sk := String(d.get("skill", ""))
		var known := "smithing" if pid == "mine_ore" else sk   # 1.6 (skills_split): everyone can dig, so it is still a smith at home who wants the ore, and the pickaxe
		if String(d.kind) == "gather" and known != "" and defs.get_def("skills", known).get("taught_gated", false):
			var Work = Lazy.l("res://sim/systems/work.gd")
			for o in people:
				if o.id != world.pc and Work.knows_skill(defs, o, known):
					return true
		if not bool(fam.needed) and String(d.kind) == "gather" and _all_gathered(defs, fam) and _gathers(world, defs, home_id, people, d, cache):
			return true   # 0.64: the fishing rod: a household that fishes
		if bool(fam.needed) and pid != "fell_timber" and String(d.kind) == "gather" and _all_gathered(defs, fam) and _gathers(world, defs, home_id, people, d, cache, NEEDED_LEVEL):
			return true   # 0.91: the snare: a household that hunts small game at all
		if pid == "fell_timber":
			if not cache.has("forge"):
				cache["forge"] = Lazy.l("res://sim/systems/places.gd").station_in(world, defs, home, "forge") != null
			if cache.forge or Lazy.l("res://sim/systems/bent.gd").clears(world, defs, home_id) > 0.0:
				return true
	return false


## 0.64 (playtest: "add fishing rods to speed up fishing"): a household works at a gathering a
## speed-up-only family is for (fishing, for the rods) where the land about home gives it and
## someone of it, not the player, is practised at its skill (`GATHER_LEVEL`). The gatherings of the
## other families (thatch, stone) have other reasons in `_works` and never reach here: a family
## counts this way only when every one of its processes is a gathering (`_all_gathered`).
const GATHER_LEVEL := 5.0
## 0.91: a gathering that can't be done without its tool (snaring: `hunt_small_game` needs a snare)
## is worked by anyone who has done it at all, so a household with someone of this much at its
## skill keeps one (makes it, and makes another when it breaks). 1.6: "has done it" is 2 now, since
## everyone starts at 1 (skill_split.gd): at 1 every household by rock wanted a pickaxe, and everybody a snare.
const NEEDED_LEVEL := 2.0

static func _gathers(world, defs, home_id: String, people: Array, d: Dictionary, cache: Dictionary, level := GATHER_LEVEL) -> bool:
	var pid := String(d.get("id", ""))
	var key := "gathers:%s:%s" % [pid, level]
	if cache.has(key):
		return cache[key]
	var ok := false
	var sk := String(d.get("skill", ""))
	for o in people:
		if o.id != world.pc and float(o.skills.get(sk, 0.0)) >= level:
			ok = true
			break
	if ok:
		if not cache.has("supply"):
			cache["supply"] = _supply(world, defs, home_id)
		ok = int(cache.supply.get(pid, 0)) > 0
	cache[key] = ok
	return ok


static func _all_gathered(defs, fam: Dictionary) -> bool:
	if fam.is_empty():
		return false
	for pid in fam.pids:
		if String(defs.get_def("processes", pid).get("kind", "")) != "gather":
			return false
	return true


## The household's tool wants, most pressing first: [{fam, kind "missing" | "better", u}].
static func wants(world, defs, home_id: String, people: Array) -> Array:
	var out := []
	if people.is_empty() or home_id == "":
		return out
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: Rect2i = Places.area(world, home_id)
	var cache := {}
	var stacks: Array = Places.stock(world, defs, home)
	var pc_home: bool = world.pc_entity() != null and Places.home_id(world, world.pc_entity()) == home_id
	var have = null   # 0.79 (the phone: a think's tools 15-22 ms): every item's count at home and on the household, once (was each family's items counted through every stack and pack)
	for fam in families(defs):
		if not _works(world, defs, home_id, people, home, fam, cache):
			continue
		if have == null:
			have = {}
			for st in stacks:
				have[st.item] = int(have.get(st.item, 0)) + int(st.qty)
			for o in people:
				for st in o.inventory:
					have[st.item] = int(have.get(st.item, 0)) + int(st.qty)
		var best := INF
		var best_k := ""
		for k in fam.order:
			var n: int = have.get(String(k), 0)
			if n > 0 and float(fam.items[k]) < best:
				best = float(fam.items[k])
				best_k = String(k)
		if best == INF:
			out.append({"fam": fam, "kind": "missing", "u": U_NEEDED if fam.needed else U_QUICKER})
		elif best > float(fam.items[fam.id]) and not pc_home:
			out.append({"fam": fam, "kind": "better", "u": U_BETTER, "best": best, "has": best_k})
	return out


## Priorities' `tools` want ({u, tool, kind}) or {}: the most pressing one.
static func want(world, defs, home_id: String, people: Array) -> Dictionary:
	var w := wants(world, defs, home_id, people)
	for x in w:
		if String(x.kind) == "missing":   # (1.2: named by the best of it the household's smith can forge now, else the plain head below steel: it had named a steel hoe where no steel was to be had)
			var can := _someone_forges(world, defs, home_id, people, x.fam)
			return {"u": float(x.u), "tool": can if can != "" else plain_head(x.fam), "kind": String(x.kind)}
		var forged := _someone_forges(world, defs, home_id, people, x.fam, float(x.get("best", INF)))
		if forged != "":   # (1.2: the best of the family the smith can forge, steel where they can, else iron)
			return {"u": float(x.u), "tool": forged, "kind": String(x.kind), "has": String(x.get("has", ""))}
		var hand := _hand_better(world, defs, home_id, people, x)
		if hand != "":
			return {"u": float(x.u), "tool": hand, "kind": "better"}
	return {}


## 1.1 (hf_nets): a better tool of the family than the household's best that one of them could make
## by hand now (a net where it fishes with a stone rod), or "". The iron tools are forged, never by
## hand, so the other families never find one here.
static func _hand_better(world, defs, home_id: String, people: Array, x: Dictionary) -> String:
	var fam: Dictionary = x.fam
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: Rect2i = Places.area(world, home_id)
	var store = Places.store(world, defs, people[0], home)
	for k in fam.order:
		if float(fam.items[k]) >= float(x.get("best", 0.0)):
			break
		for o in people:
			if o.id != world.pc and _hand_pid(world, defs, o, home, store, String(k), home_id) != "":
				return String(k)
	return ""


## The best item of `fam` better than `than` (a labour multiplier) that one of `people` could forge
## now, or "". 1.2 (steel): the family's best is steel, which only a smith of 30 forges (1.3 steel_level_30; 20 in 1.2); an iron one is
## the next best, as before.
static func _someone_forges(world, defs, home_id: String, people: Array, fam: Dictionary, than := INF) -> String:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: Rect2i = Places.area(world, home_id)
	var store = Places.store(world, defs, people[0], home)
	for o in people:
		if o.id != world.pc:
			var fp := _forge_best(world, defs, o, home, store, fam, than)
			if fp != "":
				return String(defs.get_def("processes", fp).outputs[0].item)
	return ""


## 1.2 (steel): the forge craft of the best item of `fam` better than `than` that `e` could do now
## (steel before iron), or "".
static func _forge_best(world, defs, e, home: Rect2i, store, fam: Dictionary, than := INF, leave := true) -> String:
	for k in fam.order:
		if float(fam.items[k]) >= than - 1e-9:
			break
		var fp := _forge_pid(world, defs, e, home, store, String(k), leave)
		if fp != "":
			return fp
	return ""


## The craft `e` should do for the household's tools now, or "": `stage` "need" (one it lacks:
## the iron one where it's forged and the work needs it, else the stone one; "needed" only those
## the work can't be done without, "quicker" only the speed-ups, "food" only those that
## bring food in), "upgrade" (an iron
## one for a stone one, where the work can't be done without one: the axe, the pickaxe) or
## "better" (any iron one for a stone one). Iron ones at a forge, never with the player's iron.
static func job(world, defs, e, home: Rect2i, store, stage := "need", household = null, known = null) -> String:
	if e == null or e.id == world.pc or store == null:
		return ""
	var Places = Lazy.l("res://sim/systems/places.gd")
	var hid: String = Places.home_id(world, e)
	if hid == "" or Places.is_group_home(hid):
		return ""
	var people: Array = household if household != null else Lazy.l("res://sim/systems/priorities.gd").members(world, hid)
	for x in (known if known != null else wants(world, defs, hid, people)):   # (`known`: the wants, worked out once for a think's three asks)
		var fam: Dictionary = x.fam
		var lacking: bool = String(x.kind) == "missing" and (stage == "need" or (stage == "needed" and bool(fam.needed)) or (stage == "quicker" and not bool(fam.needed)) or (stage == "food" and bool(fam.food)))
		if lacking:
			# (0.96, the designer: "If villagers aren't crafting tools like hammers and hoes, they should":
			# a speed-up too is forged in iron where it can be, not made in stone first and iron after)
			var fp := _forge_best(world, defs, e, home, store, fam, INF, not bool(fam.needed))   # (1.2: steel where they can, else iron; 1.5: one the work can't be done without is forged of iron a building waits for)
			if fp != "":
				return fp
			for k in fam.order:
				var sp := _hand_pid(world, defs, e, home, store, String(k), hid)
				if sp != "":
					return sp
		elif (stage == "better" or (stage == "upgrade" and bool(fam.needed))) and String(x.kind) == "better":
			var fp2 := _forge_best(world, defs, e, home, store, fam, float(x.get("best", INF)))   # (1.2: steel for iron, or iron for stone)
			if fp2 != "":
				return fp2
			if stage == "better":   # 1.1 (hf_nets): or one made by hand that beats the best they have (a net for a stone rod)
				for k in fam.order:
					if float(fam.items[k]) >= float(x.get("best", 0.0)):
						break
					var hp := _hand_pid(world, defs, e, home, store, String(k), hid)
					if hp != "":
						return hp
	return ""


## The forge craft of `item` that `e` could do now (a forge at home, taught, iron to hand), or "".
## 1.5: `leave`, the iron the household's buildings wait for is left for them (Smithing.kept_for_plans).
static func _forge_pid(world, defs, e, home: Rect2i, store, item: String, leave := true) -> String:
	var Smithing = Lazy.l("res://sim/systems/smithing.gd")
	var pid: String = Smithing.tool_process(defs, item)
	if pid == "":
		return ""
	var d: Dictionary = defs.get_def("processes", pid)
	if String(d.get("requires", NONE).get("station", "")) != Smithing.STATION:
		return ""
	if Smithing.forge_at(world, defs, home) == null or not Lazy.l("res://sim/systems/work.gd").knows_skill(defs, e, String(d.get("skill", ""))):
		return ""
	if float(e.skills.get(String(d.get("skill", "")), 0.0)) < float(d.get("requires", NONE).get("skill_level", 0.0)):
		return ""   # 1.2 (steel): a steel tool is a master smith's (level 30; 1.3 steel_level_30); below it, the iron one is the best they forge
	if not Lazy.l("res://sim/systems/knowledge.gd").can_make(defs, e, pid):   # 0.68: a recipe they know
		return ""
	return pid if Smithing._inputs_to_hand(defs, e, Lazy.l("res://sim/systems/places.gd").stock_from(world, defs, home, store), pid, Smithing.kept_for_plans(world, defs, home) if leave else NONE) else ""   # 0.58: every store at home


## The craft of `item` by hand (no station) `e` could do now: the skill's level, and every input
## in the pack or the store or from the land about home with no tool. Else "".
static func _hand_pid(world, defs, e, home: Rect2i, store, item: String, hid: String) -> String:
	var Smithing = Lazy.l("res://sim/systems/smithing.gd")
	var pid: String = Smithing.tool_process(defs, item)
	if pid == "":
		return ""
	var d: Dictionary = defs.get_def("processes", pid)
	var req: Dictionary = d.get("requires", NONE)
	if req.has("station") or req.get("taught", false):
		return ""
	if not Lazy.l("res://sim/systems/knowledge.gd").can_make(defs, e, pid):   # 0.68: a recipe they know
		return ""
	if req.has("skill_level") and float(e.skills.get(String(d.get("skill", "")), 0.0)) < float(req.skill_level):
		return ""
	var supply := {}
	for i in d.inputs:
		if Inventory.count(e.inventory, String(i.item)) + Lazy.l("res://sim/systems/places.gd").count_at(world, defs, home, String(i.item)) >= int(i.qty):   # 0.58: every store at home
			continue
		var gpid: String = Smithing.gather_for(defs, String(i.item))
		if gpid == "":
			return ""
		if supply.is_empty():
			supply = _supply(world, defs, hid)
		if int(supply.get(gpid, 0)) <= 0:
			return ""   # (none of it about home: Eastmere has no rock within reach)
	return pid


static func _supply(world, defs, hid: String) -> Dictionary:
	for p in world.map.places:
		if String(p.id) == hid:
			return Lazy.l("res://sim/systems/chronicle.gd")._supply_for(world, defs, p)
	return {"-": 0}


## What a made tool does next: into a store at home, for whoever's work wants it (it isn't the
## maker's to keep: the household's tools are shared). Not a forge's arms (Arms.spare has those).
static func put_by(world, defs, e, item: String) -> void:
	if e.id == world.pc or not shared(defs, item) or Inventory.count(e.inventory, item) <= 0:
		return
	var Places = Lazy.l("res://sim/systems/places.gd")
	var into = Places.store_for(world, defs, e, Places.home_area(world, e), item)
	if into == null:
		return
	if held(defs, e) == item:
		e.ai.erase(SLOT)
	e.ai.erase(MADE)
	Inventory.move(e.inventory, into.storage, item, 1, Inventory.BEST)


## Tools a villager carries that belong in the store: [[item, qty], ...]: any of the tiered
## tools beyond the one held, and one they've just made for the household (`ai.tool_made`).
## A weapon is Arms.spare's business (an axe in hand stays).
const MADE := "tool_made"

## Whether a made tool is the household's to share from the store: a tiered tool, not a weapon
## (an axe stays with the one who carries it, as since slice 6: it is in their hand in a fight).
static func shared(defs, item: String) -> bool:
	return not family_of(defs, item).is_empty() and not defs.get_def("items", item).has("weapon")


static func spares(defs, e) -> Array:
	var out := []
	var h := held(defs, e)
	var made := String(e.ai.get(MADE, ""))
	if made != "" and Inventory.count(e.inventory, made) <= 0:
		e.ai.erase(MADE)
		made = ""
	for s in e.inventory:
		var it := String(s.item)
		if not shared(defs, it):
			continue
		var keep := 1 if it == h and it != made else 0
		if int(s.qty) > keep:
			out.append([it, int(s.qty) - keep])
	return out


## 1.2 (steel): the item a family is named by when one is wanted and none had: its head, but below
## steel, which heads the families it was forged for (the iron pickaxe, as before steel came). Steel
## is a master smith's work, never what a missing tool waits on.
static func plain_head(fam: Dictionary) -> String:
	var head := String(fam.get("id", ""))
	if head.begins_with("steel_") and fam.get("order", []).size() > 1:
		return String(fam.order[1])
	return head


## The chore board's words for the household's tool want: "A pickaxe to make: Mine ore needs
## one (a stone one will do)", "A hoe to make: quicker at sowing...", "Forge a hoe for the stone one".
static func want_words(defs, w: Dictionary) -> String:
	var fam := family_of(defs, String(w.get("tool", "")))
	if fam.is_empty():
		return "A tool to make"
	var best := plain_head(fam)
	var a_label := an(defs, best)   # 0.64: "An iron fishing rod", not "A iron..."
	a_label = a_label.substr(0, 1).to_upper() + a_label.substr(1)
	var forged: bool = String(defs.get_def("processes", Lazy.l("res://sim/systems/smithing.gd").tool_process(defs, String(w.get("tool", best)))).get("requires", NONE).get("station", "")) == "forge"
	if String(w.get("kind", "")) == "better" and not forged:   # 1.1 (hf_nets): one made by hand, better than what they have
		var mine := an(defs, String(w.tool))
		return "%s to make: better at %s" % [mine.substr(0, 1).to_upper() + mine.substr(1), _works_words(defs, fam)]
	if String(w.get("kind", "")) == "better":   # (1.2: steel for the iron one, or iron for the stone one)
		var had := String(w.get("has", ""))
		if had == "" or not defs.has("items", had):
			return "Forge %s for the stone one" % an(defs, String(w.get("tool", best)))
		return "Forge %s for the %s" % [an(defs, String(w.get("tool", best))), String(defs.get_def("items", had).get("label", had)).to_lower()]
	var need := []
	var quick := []
	for pid in fam.pids:
		if pid == BUILD:   # 0.85: the hammers' work is building, not a process
			if not "building" in quick:
				quick.append("building")
			continue
		var d: Dictionary = defs.get_def("processes", pid)
		var l := String(d.label).to_lower()
		var into: Array = need if needed(defs, d).has(best) else quick
		if not l in into and into.size() < 3:
			into.append(l)
	var W = Lazy.l("res://sim/systems/work.gd")
	if not need.is_empty():
		return "%s to make: %s %s one (a stone one will do)" % [a_label, W.list_words(need), "needs" if need.size() == 1 else "need"]
	return "%s to make: quicker at %s" % [a_label, W.list_words(quick)]


## "catch fish": the family's work, in words (the chore board).
static func _works_words(defs, fam: Dictionary) -> String:
	var bits := []
	for pid in fam.pids:
		var l := "building" if pid == BUILD else String(defs.get_def("processes", pid).label).to_lower()
		if not l in bits and bits.size() < 3:
			bits.append(l)
	return Lazy.l("res://sim/systems/work.gd").list_words(bits)


## 0.96: the AI's score for a tool job `pid` the household's want `w` scores at `base`: a forge
## craft (iron at the forge) at least SCORE_FORGE. Busy villages had smiths with iron who never got
## to an iron hoe (0.25) or hammer (0.2): a stone one was made instead, or nothing.
static func job_score(defs, pid: String, base: float) -> float:
	if pid != "" and String(defs.get_def("processes", pid).get("requires", NONE).get("station", "")) == "forge":
		return maxf(base, SCORE_FORGE)
	return base


static func score(w: Dictionary) -> float:
	match String(w.get("kind", "")):
		"better":
			return SCORE_BETTER
	return SCORE_NEEDED if float(w.get("u", 0.0)) >= U_NEEDED else SCORE_QUICKER


# --- older worlds ----------------------------------------------------------------------------

## On load (Codec.from_dict), once a world: a household with a forge or someone who knows
## smithing, and no pickaxe of any kind, is given a stone pickaxe (into the smith's pack, else
## its store), through the ledger, so whoever mined before 0.54.2 isn't stranded. Stamped on the
## homestead entity (`ai.tools_given`); at founding the stamp is all there is (a new world's
## smith has the map's pickaxe).
const GIVEN := "tools_given"
const OLD_PICK := "stone_pickaxe"
const PICK := "pickaxe"

static func populate(world, defs, founding: bool) -> void:
	var hs = world.entities.get(world.homestead)
	if hs == null:
		return
	if hs.ai.has(GIVEN):
		return
	hs.ai[GIVEN] = 1
	if founding or not defs.has("items", OLD_PICK):
		return
	var Places = Lazy.l("res://sim/systems/places.gd")
	var Work = Lazy.l("res://sim/systems/work.gd")
	var P = Lazy.l("res://sim/systems/priorities.gd")
	var given := []
	for p in world.map.places:
		var hid := String(p.id)
		var people: Array = P.members(world, hid)
		if people.is_empty():
			continue
		var home: Rect2i = Places.area(world, hid)
		var smith = null
		for o in people:
			if o.id != world.pc and Work.knows_skill(defs, o, "smithing"):
				smith = o
				break
		if smith == null and Places.station_in(world, defs, home, "forge") == null:
			continue
		var stacks: Array = Places.stock(world, defs, home)
		var has := false
		for k in family_of(defs, OLD_PICK).get("order", [OLD_PICK, PICK]):
			if Inventory.count(stacks, String(k)) > 0 or people.any(func(o): return Inventory.count(o.inventory, String(k)) > 0):
				has = true
		if has:
			continue
		var into: Array = smith.inventory if smith != null else []
		if smith == null:
			var st = Places.store(world, defs, people[0], home)
			if st == null:
				continue
			into = st.storage
		Inventory.add(into, OLD_PICK, 1)
		world.ledger_change(OLD_PICK, 1)
		given.append(hid)
	if not given.is_empty():
		world.record("tools_came", [], {"places": given, "item": OLD_PICK})


# --- 0.91: tools that break in use ----------------------------------------------------------------

## 0.91 (the designer: "a craftable snare item, required to hunt small game. Not used up: each use
## has a small chance to break, like tool wear"): a tool whose item has `breaks_in_use` may break at
## the end of a round of `d` (`rounds` of them at once: the day step), the chance 1 - (1 - p)^rounds,
## one draw from world.rng; it leaves the ledger, event `tool_broke`. Only an item with
## `breaks_in_use` draws.
## 1.2 (tools_wear; the designer: "tools wear out: stone soonest, then iron, steel last, so smiths
## always have buyers"): the tool that wears is the one the round was worked with (`used`: the best
## carried for it, needed or a speed-up), so axes, pickaxes, hoes, sickles, hammers (`hammer_wear`,
## on building labour), and knives wear as the snare does, each by its own `breaks_in_use` (stone
## 0.01, iron 0.003, steel 0.001 a round). Weapons wear on the blows they land (Combat._weapon_wear).
## A household without its tool works at the bare pace and wants another (Tools.wants "missing"),
## which the smith makes: the buyers.
## Ties and cost: Tools' needed families (the household makes another); the ledger. A dictionary
## lookup a round; a draw only for a tool that wears.
static func wear_out(world, defs, e, d: Dictionary, rounds := 1) -> String:
	if rounds <= 0:
		return ""
	var item := used(defs, e, d)
	if item == "":
		return ""
	return wear(world, defs, e, item, rounds, String(d.get("id", "")))


## 1.2: `item` carried by `e` worn by `rounds` uses. Returns the item when one broke, else "".
## 1.3 (wear_on_card; the designer: "If I long press an equipped axe it doesn't tell me how worn it
## is", and picked real wear over words): a tool is worn through after `life` uses (1 / its
## `breaks_in_use`, the uses it lasted on average when it broke by chance), counted on its stack's
## `spoil` (uses worn, a unit's average: what doesn't rot has no other spoil, and it carries through
## every take, give, and merge as spoil does). It breaks when worn through, never by a draw. The
## stack worn is the best of the item carried (the one in use).
static var tally = null   # tools only (the industry census): {item: uses} worn, when a Dictionary

static func wear(world, defs, e, item: String, rounds := 1, process := "", data := {}) -> String:
	var whole := life(defs, item)
	if whole <= 0 or rounds <= 0 or Inventory.count(e.inventory, item) <= 0:
		return ""
	if tally != null:
		tally[item] = int(tally.get(item, 0)) + rounds
		tally["u:%s:%d" % [item, int(e.id)]] = true
	var s := in_use(e.inventory, item)
	var worn := float(s.get("spoil", 0.0)) * int(s.qty) + float(rounds)
	var broke := 0
	while worn >= float(whole) - 1e-6 and broke < int(s.qty):
		worn -= float(whole)
		broke += 1
	if broke == 0:
		s.spoil = worn / float(s.qty)
		return ""
	s.qty = int(s.qty) - broke
	if int(s.qty) <= 0:
		e.inventory.erase(s)
	else:
		s.spoil = maxf(0.0, worn) / float(s.qty)
	world.ledger_change(item, -broke)
	if String(e.ai.get(SLOT, "")) == item and Inventory.count(e.inventory, item) <= 0:
		e.ai.erase(SLOT)
	var ev := {"item": item, "process": process}
	ev.merge(data)
	world.record("tool_broke", [e.id], ev)
	return item


## 1.3 (wear_on_card): the uses `item` lasts before it is worn through (0 for one that never wears).
static func life(defs, item: String) -> int:
	var p := float(defs.get_def("items", item).get("breaks_in_use", 0.0))
	return 0 if p <= 0.0 else maxi(1, roundi(1.0 / p))


## 1.3 (wear_on_card): the stack of `item` in use among `stacks`: the best grade, the first of it.
static func in_use(stacks: Array, item: String) -> Dictionary:
	var best: Dictionary = {}
	for st in stacks:
		if String(st.item) == item and int(st.qty) > 0 and (best.is_empty() or int(st.get("q", 0)) > int(best.get("q", 0))):
			best = st
	return best


## 1.3 (wear_on_card): how worn one of `item` is, for its card: "" for a thing that doesn't wear;
## with `st` (the stack carried), how worn it is and the uses left in it, else how long one lasts.
## Written to docs/WRITING.md (1.3, the small screen fixes): the word first ("Well worn"), then the
## one number the player goes by, in the sentence: no "50 of 125", nothing in brackets.
static func wear_words(defs, item: String, st = null) -> String:
	var whole := life(defs, item)
	if whole <= 0:
		return ""
	if not st is Dictionary or (st as Dictionary).is_empty():
		return "Wears out after about %d uses." % whole
	var used := float(st.get("spoil", 0.0))
	var left := maxi(1, roundi(float(whole) - used))
	var each := " in each" if int(st.get("qty", 1)) > 1 else ""
	if used < 0.5:
		return "Unused: about %d uses%s." % [whole, each]
	return "%s: about %d uses left%s." % [wear_word(left, whole), left, each]


## 1.3 (wear_on_card): how worn, in a word, by the share of its life left.
static func wear_word(left: int, whole: int) -> String:
	var f := float(left) / float(maxi(1, whole))
	return "Barely worn" if f > 0.75 else ("Worn" if f > 0.5 else ("Well worn" if f > 0.25 else ("Badly worn" if f > 0.1 else "Nearly worn through")))


## 1.2 (tools_wear; the coordinator: "weapons and shields wear in fights, so bands want arms too"): a
## fight decided by the numbers (Trouble.clash) wears the melee weapon in `e`'s hand and the shield
## they hold by `blows` uses each, one draw apiece, as a live fight's blows would (Combat._weapon_wear,
## _shield_wear). Never in the Arena.
static func wear_in_fight(world, defs, e, blows: int) -> void:
	if e == null or not e.alive or e.kind != "person" or blows <= 0 or not world.arena.is_empty():
		return
	var Arms = Lazy.l("res://sim/systems/arms.gd")
	var held := String(Arms.hand(defs, e, "melee").get("item", ""))
	if held != "":
		wear(world, defs, e, held, blows, "fight")
	var sh := String(Arms.shield_held(defs, e).get("item", ""))
	if sh != "":
		wear(world, defs, e, sh, blows, "fight")


## 1.2 (tools_wear): building labour wears the hammer held, as a round wears a tool: the seconds
## worked with it are kept on `ai.hw` (whole seconds), and each whole hour of them is a use.
const HAMMER_WEAR := "hw"

static func hammer_wear(world, defs, e, seconds: int) -> void:
	var t := used(defs, e, BUILD_D)
	if t == "" or float(defs.get_def("items", t).get("breaks_in_use", 0.0)) <= 0.0:
		return
	var s := int(e.ai.get(HAMMER_WEAR, 0)) + maxi(0, seconds)
	var hours := s / 3600
	s -= hours * 3600
	if s > 0:
		e.ai[HAMMER_WEAR] = s
	else:
		e.ai.erase(HAMMER_WEAR)
	if hours > 0:
		wear(world, defs, e, t, hours, BUILD)


## 0.91: a world from before snares: everyone who has hunted small game (hunting at NEEDED_LEVEL)
## is given a snare, once, so the villagers who snared don't all stop (they would make one, but
## not before a day's hunting was lost). The player too, if they hunt. Called from Codec.from_dict
## for a save older than 0.91 (stamp `snare091` on every save since). Returns how many.
static func give_snares(world, defs) -> int:
	if not defs.has("items", "snare"):
		return 0
	var n := 0
	for id in world.entities:
		var o = world.entities[id]
		if o.kind != "person" or not o.alive or bool(o.ai.get("undead", false)):
			continue
		if float(o.skills.get("hunting", 0.0)) < NEEDED_LEVEL or Inventory.count(o.inventory, "snare") > 0:
			continue
		Inventory.add(o.inventory, "snare", 1)
		world.ledger_change("snare", 1)
		n += 1
	return n
