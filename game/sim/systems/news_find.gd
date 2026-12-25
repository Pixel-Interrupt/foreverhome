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
