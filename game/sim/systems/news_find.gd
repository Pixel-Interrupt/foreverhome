extends RefCounted
## 0.96 (the designer: "News more useful: filter buttons (find a healer: news about who is known for
## healing; smiths, teachers, traders...)"): who the household has word of for a need, read when the
## News sheet's filter asks, never in a tick.
##
## Word of someone gets about where the household has word of their village: the player's own home,
## and every village the household's book has anything of (Known.of: heard of, or visited). Out of
## those villages' people (Places.members, living, not the player):
##   healers   medicine at HEAL_AT or more, or a healing spell known (Mend, Knit)
##   smiths    smithing at SMITH_AT or more
##   teachers  any taught-only skill (skills' `taught_gated`: medicine, smithing, magic...) the player
##             hasn't got, that they could teach (Requests' rule: they know it at all)
##   traders   a trader on a round (Far.is_trader) standing in one of those villages, or anywhere the
##             player carries word of a trader (a `trader` news piece)
## Each {id, name, place (its words), what (why they're listed: "medicine 12", "teaches magic"),
## at (where they stand, for the distance)}, nearest the player first, at most MOST.
## Nothing here draws on the rng or changes what anyone does. Cost: a pass over each known village's
## members (a roster lookup) when the filter is open.

const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Known := preload("res://sim/systems/known.gd")

const KINDS := ["healers", "smiths", "teachers", "traders"]
const HEAL_AT := 6.0
const SMITH_AT := 6.0
const HEAL_SPELLS := ["mend", "knit"]
const MOST := 12
## The news pieces (News kinds) that go with each filter, under its people.
const NEWS_KINDS := {"healers": ["fell_ill", "outbreak"], "smiths": [], "teachers": ["master"], "traders": ["trader", "prices"]}


## The villages whose people the household has word of: home first, then the book's, in map order.
static func places_known(world, pc) -> Array:
	var out := []
	var home: String = Places.home_id(world, pc)
	if home != "" and world.place_ids.has(home):
		out.append(home)
	for pl in world.map.places:
		var id := String(pl.id)
		if id != home and world.place_ids.has(id) and not Known.of(world, id).is_empty():
			out.append(id)
	return out


static func find(world, defs, pc, kind: String) -> Array:
	var out := []
	var seen := {}
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	var gated := []
	if kind == "teachers":
		for sk in defs.ids("skills"):
			if bool(defs.get_def("skills", sk).get("taught_gated", false)) and not pc.skills.has(sk):
				gated.append(String(sk))
	for pid in places_known(world, pc):
		for m in Places.members(world, pid):
			if m == null or m.kind != "person" or not m.alive or m.id == world.pc or seen.has(m.id) or m.ai.has("undead"):
				continue
			var what := ""
			match kind:
				"healers":
					var med := float(m.skills.get("medicine", 0.0))
					var spells := HEAL_SPELLS.filter(func(sp): return Magic.knows(m, sp))
					if med >= HEAL_AT:
						what = "medicine %d" % int(med)
					elif not spells.is_empty():
						what = "knows %s" % String(defs.get_def("spells", String(spells[0])).get("label", spells[0])).to_lower()
				"smiths":
					var sm := float(m.skills.get("smithing", 0.0))
					if sm >= SMITH_AT:
						what = "smithing %d" % int(sm)
				"teachers":
					var can := PackedStringArray()
					for sk in gated:
						if float(m.skills.get(sk, -1.0)) >= 1.0:
							can.append(String(defs.get_def("skills", sk).get("label", sk)).to_lower())
					if not can.is_empty():
						what = "teaches " + Lazy.l("res://sim/core/words.gd").and_list(can)
				"traders":
					pass
			if what == "":
				continue
			seen[m.id] = true
			out.append({"id": int(m.id), "name": String(m.name), "place": Places.label(world, pid), "what": what, "at": m.pos})
	if kind == "traders":
		var Far = Lazy.l("res://sim/systems/far.gd")
		var News = Lazy.l("res://sim/systems/news.gd")
		var heard: bool = News.carried(world, pc).any(func(it): return String(it.get("k", "")) == "trader")
		var known := places_known(world, pc)
		for id in world.entity_ids():
			var e = world.entities[id]
			if not e.alive or not Far.is_trader(e) or e.pos == null:
				continue
			var here := String(world.map.place_at(e.pos).get("id", ""))
			if not heard and not here in known:
				continue
			out.append({"id": int(e.id), "name": String(e.name), "place": Places.label(world, here) if here != "" else "on the road", "what": "a trader", "at": e.pos})
	if pc.pos != null:
		out.sort_custom(func(a, b):
			var da: int = 1 << 30 if a.at == null else maxi(absi(a.at.x - pc.pos.x), absi(a.at.y - pc.pos.y))
			var db: int = 1 << 30 if b.at == null else maxi(absi(b.at.x - pc.pos.x), absi(b.at.y - pc.pos.y))
			return da < db if da != db else int(a.id) < int(b.id))
	return out.slice(0, MOST)


# --- 1.3: more teachers ------------------------------------------------------------------------

## 1.3 (teachers_more; the designer: "News > Teachers adds sections for teachers of recipes and plans the
## player doesn't know, and of skills they could improve (melee, smithing recipes)"). Of the people the
## household has word of (as `find`): {recipes, plans, skills}, each a list of rows as `find`'s, nearest
## first, at most MOST:
##   recipes  someone who could teach the player a recipe they don't know (Knowledge.teachable: never one
##            of a taught art the player hasn't been taught), "knows how to make a longbow and charcoal"
##   plans    likewise a building's plan, "knows how to build a forge"
##   skills   someone who could give the player a lesson that betters a skill they have, an art not
##            taught first (Requests._can_teach: a good way better than the player), "better at melee"
## Read when the filter is open, as `find`. Nothing changes.
const TEACH_NAMES := 2   # things named in a row before "and more"

static func teachers_more(world, defs, pc) -> Dictionary:
	var out := {"recipes": [], "plans": [], "skills": []}
	var Knowledge = Lazy.l("res://sim/systems/knowledge.gd")
	var Requests = Lazy.l("res://sim/systems/requests.gd")
	var Words = Lazy.l("res://sim/core/words.gd")
	var seen := {}
	for pid in places_known(world, pc):
		for m in Places.members(world, pid):
			if m == null or m.kind != "person" or not m.alive or m.id == world.pc or seen.has(m.id) or m.ai.has("undead"):
				continue
			seen[m.id] = true
			var row := {"id": int(m.id), "name": String(m.name), "place": Places.label(world, pid), "at": m.pos}
			var recipes := PackedStringArray()
			var plans := PackedStringArray()
			for k in Knowledge.teachable(defs, m, pc):
				(plans if String(k).begins_with(Knowledge.STRUCTURE) else recipes).append(Knowledge.thing_words(defs, String(k)))
			if not recipes.is_empty():
				out.recipes.append(_with_what(row, "knows how to make " + _some(Words, recipes)))
			if not plans.is_empty():
				out.plans.append(_with_what(row, "knows how to build " + _some(Words, plans)))
			var better := PackedStringArray()
			for sk in defs.ids("skills"):
				var sd: Dictionary = defs.get_def("skills", sk)
				if bool(sd.get("taught_gated", false)) or float(pc.skills.get(sk, 0.0)) <= 0.0:
					continue
				if Requests._can_teach(defs, m, pc, sk):
					better.append(String(sd.get("label", sk)).to_lower())
			if not better.is_empty():
				out.skills.append(_with_what(row, "better at " + _some(Words, better)))
	for k in out:
		out[k] = _nearest(pc, out[k]).slice(0, MOST)
	return out


## 1.5 (recipe_teachers; the designer: "is there a way ... for me to find out who knows how to make lanterns on my
## current map?"): of the people the household has word of (as `find`), who knows each recipe and plan the
## player doesn't: {key: [{id, name, place, at, home}]}, nearest first. Read once as the Recipes tab
## opens: a look at what each of them has learned. Nothing changes.
static func who_knows(world, defs, pc) -> Dictionary:
	var out := {}
	var Knowledge = Lazy.l("res://sim/systems/knowledge.gd")
	var home: String = Places.home_id(world, pc)
	var seen := {}
	var folk := []
	for pid in places_known(world, pc):
		for m in Places.members(world, pid):
			if m == null or m.kind != "person" or not m.alive or m.id == world.pc or seen.has(m.id) or m.ai.has("undead"):
				continue
			seen[m.id] = true
			folk.append({"id": int(m.id), "name": String(m.name), "place": Places.label(world, pid), "at": m.pos, "home": pid == home, "e": m})
	for row in _nearest(pc, folk):
		var m = row.e
		row.erase("e")
		for lists in [[Knowledge.PROCESS, m.ai.get(Knowledge.RECIPES, [])], [Knowledge.STRUCTURE, m.ai.get(Knowledge.PLANS, [])]]:
			for id in lists[1]:
				var key: String = String(lists[0]) + String(id)
				if Knowledge.knows(world, defs, pc, key):
					continue
				if not out.has(key):
					out[key] = []
				out[key].append(row)
	return out


static func _with_what(row: Dictionary, what: String) -> Dictionary:
	var r := row.duplicate()
	r["what"] = what
	return r


## The first TEACH_NAMES of `names`, and "more" after them when there are others.
static func _some(Words, names: PackedStringArray) -> String:
	if names.size() <= TEACH_NAMES:
		return Words.and_list(names)
	var first := names.slice(0, TEACH_NAMES)
	first.append("more")
	return Words.and_list(first)


static func _nearest(pc, rows: Array) -> Array:
	if pc.pos != null:
		rows.sort_custom(func(a, b):
			var da: int = 1 << 30 if a.at == null else maxi(absi(a.at.x - pc.pos.x), absi(a.at.y - pc.pos.y))
			var db: int = 1 << 30 if b.at == null else maxi(absi(b.at.x - pc.pos.x), absi(b.at.y - pc.pos.y))
			return da < db if da != db else int(a.id) < int(b.id))
	return rows


# --- 1.2: Trading, finding goods ---------------------------------------------------------------

## 1.2 (trading_search; the designer: "News, Traders: renamed Trading, with a way to search or filter for
## particular goods: 'if I need linen (which I do) where can I find it, and where is it cheap'"). The
## goods whose name holds `query`, in the stores of the villages the household has word of (not home:
## those are yours) and in the packs of the traders `find` lists. Each {item, place (its label), where
## ("at the hermitage", "on the road"), qty,
## price (coin each to the people there: Trade.value over Trade.coin_worth, as the Prices tab does), at,
## trader (an id, or -1)}; an item's places cheapest first, the items by their cheapest, at most
## GOODS_ITEMS items and GOODS_MOST rows. A look at the stores as they stand when the filter asks
## (descoped from heard prices: the Prices tab keeps to word heard, for its few staples). Nothing here
## draws on the rng or changes anything. Cost: a pass over the known villages' stores, on a keystroke.
const GOODS_MOST := 12
const GOODS_ITEMS := 4
const QUERY_LEAST := 2   # letters before anything is looked for

## The item ids whose name (label, one, plural) holds `query` (lower case), in the data's order; not coin.
static func matching(defs, query: String) -> Array:
	var q := query.strip_edges().to_lower()
	var out := []
	if q.length() < QUERY_LEAST:
		return out
	for id in defs.ids("items"):
		if String(id) == "coin":
			continue
		var d: Dictionary = defs.get_def("items", id)
		for k in ["label", "one", "plural"]:
			if String(d.get(k, "")).to_lower().contains(q):
				out.append(String(id))
				break
	return out


static func goods(world, defs, pc, query: String) -> Array:
	var items := matching(defs, query)
	if items.is_empty():
		return []
	var Trade = Lazy.l("res://sim/systems/trade.gd")
	var Inventory = Lazy.l("res://sim/systems/inventory.gd")
	var coin: float = maxf(0.01, Trade.coin_worth(world, defs))
	var home: String = Places.home_id(world, pc)
	var by_item := {}
	for pid in places_known(world, pc):
		if pid == home:
			continue
		var people := Places.members(world, pid).filter(func(m): return m != null and m.alive and m.id != world.pc)
		if people.is_empty():
			continue
		var stock: Array = Places.stock(world, defs, Places.area(world, pid))
		for item in items:
			var n: int = Inventory.count(stock, item)
			if n > 0:
				_add_good(by_item, item, {"place": Places.label(world, pid), "where": "at " + Places.mid(world, pid), "qty": n, "price": Trade.value(world, defs, people[0], item) / coin,
						"at": Places.area(world, pid).get_center(), "trader": -1})
	for r in find(world, defs, pc, "traders"):
		var t = world.entities.get(int(r.id))
		if t == null or not t.alive or String(r.what) != "a trader":
			continue
		var here := String(world.map.place_at(t.pos).get("id", "")) if t.pos != null else ""
		for item in items:
			var n: int = Inventory.count(t.inventory, item)
			if n > 0:
				_add_good(by_item, item, {"place": String(r.place), "where": ("at " + Places.mid(world, here)) if here != "" else "on the road", "qty": n, "price": Trade.value(world, defs, t, item) / coin, "at": t.pos,
						"trader": int(t.id), "name": String(t.name)})
	var order := []
	for item in by_item:
		var rows: Array = by_item[item]
		rows.sort_custom(func(a, b): return float(a.price) < float(b.price) if not is_equal_approx(float(a.price), float(b.price)) else String(a.place) < String(b.place))
		order.append([float(rows[0].price), String(item)])
	order.sort_custom(func(a, b): return a[0] < b[0] if not is_equal_approx(a[0], b[0]) else a[1] < b[1])
	var out := []
	for o in order.slice(0, GOODS_ITEMS):
		for r in by_item[o[1]]:
			if out.size() >= GOODS_MOST:
				return out
			out.append(r)
	return out


static func _add_good(by_item: Dictionary, item: String, row: Dictionary) -> void:
	row["item"] = item
	if not by_item.has(item):
		by_item[item] = []
	by_item[item].append(row)
