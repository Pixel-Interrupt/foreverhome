extends RefCounted
## Grudges (0.50; the bonds pillar): enmity as a bond anyone can hold, and a band can carry off
## the map. Not a scripted nemesis: the same rules hold between villagers as between a raider
## and the player.
##
## **The bond** (`grudge`, data/bonds/enmity.json): holder (a) against target (b), state {why,
## h (heat in hundredths, 0..10000), t, place (the target's home then)}. It forms when:
##  - someone kills a person: their partner, parents and children hold it against the killer
##    (`kin_killed`), and their band's leader (`band_killed`); a killer who held one against
##    the dead has had their revenge (ended "avenged");
##  - a thief is caught (Theft seen, a raider turned back by a watcher): the thief against whoever
##    caught them (`caught`), and the robbed household's decider against the thief (`robbed`);
##  - a band of the storyteller's comes back: its leader against the one who refused it.
## A fresh wrong against the same person heats an old grudge rather than making a second.
##
## **Its day** (`day`, live and in the day step): heat fades (`fade_per_day`); while it is hot
## the holder can't think better of the target than -heat/2. A hot grudge (`act_at`) in a
## holder with nerve (bold, or Stances.nerve) may be acted on (`act_chance` a day): a band's
## leader turns the band's next raid on the target's home (`grudge_place` on the group);
## someone of another place goes after the target's household store at night with the friends
## who'll come (Raids: bold with three; in a skip, a Trouble.clash at once); someone of the same
## household squares up to them (a brawl, by Threat.fighter: the loser hurt; a holder who
## loses is humbled). A cooler grudge may simply be let go (`peace_chance`).
##
## **Ending one** (anyone can): it cools; peace is made (`make_peace`: goods worth heat x
## `peace_worth` handed to the holder, taken by their regard for the one asking: the player's
## Talk sheet, and villagers through their own days' peace); the holder is humbled in a fight
## with the target (Combat's subdue: `on_subdued`); either dies.
##
## **Foes** (`foes` on a place's storyteller state): a band that left the map with a grudge.
## {id, nm (the band), lead (the one who swore to come back), folk, far, n (how many), r
## (recruits, hundredths), h (heat, hundredths), why, at (whom they hold it against), t, back
## (not before)}. Heat fades and recruits gather by the day (`foes_day`); a hot one comes back
## (Story's `revenge`) as many as it has, for a blood price. Paid, it's over; beaten with its
## leader slain, it's over; beaten otherwise, it goes away hotter and fewer.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Threat := preload("res://sim/systems/threat.gd")

const TYPE := "grudge"
const NONE := {}


static func _g(defs) -> Dictionary:
	return defs.config.trouble.grudge


static func heat(b: Dictionary) -> float:
	return float(b.get("state", NONE).get("h", 0)) / 100.0


## The grudge `a` holds against `b`, or {}.
static func between(world, a: int, b: int) -> Dictionary:
	for bd in Social.bonds_between(world, a, b, TYPE):
		if int(bd.a) == a:
			return bd
	return NONE


## The grudges `e` holds (hottest first).
static func held_by(world, e) -> Array:
	var out := Social.bonds_of(world, e.id, TYPE).filter(func(b): return int(b.a) == e.id)
	out.sort_custom(func(x, y): return heat(x) > heat(y) if heat(x) != heat(y) else int(x.b) < int(y.b))
	return out


## The grudges held against `e` (hottest first).
static func against(world, e) -> Array:
	var out := Social.bonds_of(world, e.id, TYPE).filter(func(b): return int(b.b) == e.id)
	out.sort_custom(func(x, y): return heat(x) > heat(y) if heat(x) != heat(y) else int(x.a) < int(y.a))
	return out


## `holder` holds it against `target` (or more hotly than before).
static func hold(world, defs, holder, target, why: String, h: float) -> void:
	if holder == null or target == null or holder == target or holder.kind != "person" or target.kind != "person" \
			or not holder.alive or not target.alive or h <= 0.0:
		return
	var b := between(world, holder.id, target.id)
	if not b.is_empty():
		b.state["h"] = mini(10000, maxi(int(b.state.get("h", 0)), roundi(h * 100.0)) + roundi(h * 50.0))
		b.state["why"] = why
		b.state["t"] = world.time
		return
	Social.form(world, TYPE, holder.id, target.id, {"why": why, "h": roundi(minf(100.0, h) * 100.0), "t": world.time,
			"place": Places.home_id(world, target)})


static func end(world, b: Dictionary, why: String) -> void:
	if world.bonds.has(b):
		Social.end(world, b, why)


# --- what forms one -------------------------------------------------------------------------------

## Combat._kill: a person killed by a person.
static func on_killed(world, defs, killer, victim) -> void:
	if killer == null or victim == null or killer.kind != "person" or victim.kind != "person":
		return
	var gc := _g(defs)
	var b := between(world, killer.id, victim.id)
	if not b.is_empty():
		end(world, b, "avenged")
	for bd in Social.bonds_of(world, victim.id, "partner") + Social.bonds_of(world, victim.id, "parent"):
		var kin = world.entities.get(Social.other(bd, victim.id))
		if kin != null and kin.alive and kin != killer:
			hold(world, defs, kin, killer, "kin", float(gc.kin_killed))
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	var g = Groups.group_of(world, victim)
	if g != null:
		var lead = Groups.leader(world, g)
		if lead != null and lead.alive and lead != victim and lead != killer:
			hold(world, defs, lead, killer, "band", float(gc.band_killed))


## A thief caught (Theft seen; a raider turned back by someone of the place awake by the store).
static func on_caught(world, defs, thief, watcher, place: String) -> void:
	var gc := _g(defs)
	hold(world, defs, thief, watcher, "caught", float(gc.caught))
	var d = Lazy.l("res://sim/systems/trouble.gd").decider(world, defs, place) if place != "" else null
	if d != null and d != thief:
		hold(world, defs, d, thief, "robbed", float(gc.robbed))


## Combat._subdue: someone beaten in a fight by the one they hold it against is humbled.
static func on_subdued(world, defs, winner, loser) -> void:
	if winner == null or loser == null:
		return
	var b := between(world, loser.id, winner.id)
	if b.is_empty():
		return
	b.state["h"] = int(b.state.get("h", 0)) - roundi(float(_g(defs).humbled) * 100.0)
	if int(b.state.h) <= 0:
		end(world, b, "humbled")


# --- the day ----------------------------------------------------------------------------------------

## Once a game day (Sim's life day; Chronicle.day in a skip).
static func day(world, defs) -> void:
	var gc := _g(defs)
	var fade: int = roundi(float(gc.fade_per_day) * 100.0)
	var list := []
	for b in world.bonds:
		if String(b.type) == TYPE:
			list.append(b)
	for b in list:
		if not world.bonds.has(b):
			continue
		var a = world.entities.get(int(b.a))
		var t = world.entities.get(int(b.b))
		if a == null or t == null:
			end(world, b, "gone")
			continue
		if not a.alive or not t.alive:
			end(world, b, "died")
			continue
		b.state["h"] = int(b.state.get("h", 0)) - fade
		if int(b.state.h) <= 0:
			end(world, b, "faded")
			continue
		var h := heat(b)
		var floor_op := -h / 2.0
		var op: float = Social.opinion(world, a.id, t.id)
		if op > floor_op:
			Social.shift(world, a.id, t.id, floor_op - op)
		if a.id == world.pc:
			continue   # (the player acts on their own grudges, or not)
		if h >= float(gc.act_at):
			if _has_nerve(defs, a) and world.rng.randf() < float(gc.act_chance):
				_go_after(world, defs, a, t, b)
		elif world.rng.randf() < float(gc.peace_chance) * (2.0 if Lazy.l("res://sim/systems/traits.gd").has(defs, a, "caring") else 1.0):
			Social.shift(world, a.id, t.id, 5.0)
			end(world, b, "let_go")


static func _has_nerve(defs, e) -> bool:
	return Lazy.l("res://sim/systems/traits.gd").has(defs, e, "bold") or Lazy.l("res://sim/systems/stances.gd").nerve(e)


## A hot grudge acted on (see the header).
static func _go_after(world, defs, a, t, b: Dictionary) -> void:
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	var Raids = Lazy.l("res://sim/systems/raids.gd")
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	var tp := Places.home_id(world, t)
	var ap := Places.home_id(world, a)
	if tp == "" or Places.is_group_home(tp) or not world.place_ids.has(tp):
		return
	if a.in_break or not a.combat.is_empty() or a.ai.has("raid") or a.ai.has("undead"):
		return
	var g = Groups.group_of(world, a)
	if g != null and Groups.leads(world, a):
		g.ai["grudge_place"] = tp
		world.record("went_after", [a.id, t.id], {"place": tp, "band": g.id}, Trouble._mine(world, tp))
		return
	if ap == tp:
		_brawl(world, defs, a, t, b)
		return
	if ap == "" or Places.is_group_home(ap):
		return
	var party := [a]
	for fb in Social.bonds_of(world, a.id, "friend") + Social.bonds_of(world, a.id, "partner"):
		if party.size() >= 3:
			break
		var f = world.entities.get(Social.other(fb, a.id))
		if f == null or not f.alive or f.id == world.pc or f in party or Places.home_id(world, f) != ap or f.in_break or f.ai.has("raid") \
				or Social.opinion(world, f.id, t.id) >= 10.0 or Threat.fighter(world, defs, f) <= 0.0:
			continue
		party.append(f)
	var store = Places.fullest_store(world, defs, Places.area(world, tp))
	if store == null:
		return
	world.record("went_after", party.map(func(e): return e.id) + [t.id], {"place": tp, "from": ap}, Trouble._mine(world, tp) or Trouble._mine(world, ap))
	var bold: bool = party.size() >= 3
	if not world.skipping:
		for e in party:
			Raids.start(world, defs, e, {"place": tp, "store": store}, bold)
			e.ai.raid["grudge"] = t.id
		return
	# A skip: at once, by the numbers.
	if bold:
		var rows := party.map(func(e): return {"worth": Threat.fighter(world, defs, e), "e": e})
		var res: Dictionary = Trouble.clash(world, defs, tp, rows, {"by": a.name})
		for r in rows:
			if r.has("dead"):
				Needs.die(world, defs, r.e, "wounds", String(r.get("by", "")))
		if bool(res.held):
			return
	elif Trouble.keeps_watch(world, tp) and world.rng.randf() < float(defs.config.trouble.watch.catch):
		world.record("raid_foiled", [a.id], {"place": tp})
		return
	var taken := {}
	for e in party:
		if not e.alive:
			continue
		var got: Dictionary = Trouble.plunder(world, defs, tp, Raids.per_day_food(defs) * 2.0, e.inventory, e)
		for k in got:
			taken[k] = int(taken.get(k, 0)) + int(got[k])
	if not taken.is_empty():
		world.record("raided", [a.id], {"place": ap, "from": tp, "taken": taken, "grudge": true}, Trouble._mine(world, tp))
		for o in ([] if Lazy.l("res://sim/systems/culture.gd").feuding(world, ap, tp) else Places.members(world, tp)):   # 0.78: no regard lost in a rebellion's feud
			for e in party:
				Social.shift(world, o.id, e.id, -Raids.RESENTMENT)


## Two of one household with a grudge between them have it out: by their fighting worth and a
## draw; the loser is knocked about. A holder who wins has had their say; one who loses is humbled.
static func _brawl(world, defs, a, t, b: Dictionary) -> void:
	var wa := maxf(0.5, Threat.fighter(world, defs, a))
	var wt := maxf(0.5, Threat.fighter(world, defs, t))
	var a_wins: bool = world.rng.randf() < wa / (wa + wt)
	var loser = t if a_wins else a
	loser.hp = maxi(0, int(loser.hp) - 3)
	world.record("brawl", [a.id, t.id], {"won": a.id if a_wins else t.id, "place": Places.home_id(world, a)}, Lazy.l("res://sim/systems/trouble.gd")._mine(world, Places.home_id(world, a)))
	b.state["h"] = int(b.state.get("h", 0)) - roundi(float(_g(defs).humbled) * (50.0 if a_wins else 100.0))
	if int(b.state.h) <= 0:
		end(world, b, "had_it_out" if a_wins else "humbled")


# --- making peace ----------------------------------------------------------------------------------

## The grudge `holder` holds against `asker` or anyone of `asker`'s household, hottest first; {}.
static func to_settle(world, asker, holder) -> Dictionary:
	var home := Places.home_id(world, asker)
	for b in held_by(world, holder):
		var t = world.entities.get(int(b.b))
		if t == null:
			continue
		if t == asker or (home != "" and not Places.is_group_home(home) and Places.home_id(world, t) == home):
			return b
	return NONE


## What making peace would cost (goods worth).
static func peace_price(defs, b: Dictionary) -> int:
	return maxi(5, roundi(heat(b) * float(_g(defs).peace_worth)))


## Why `asker` can't make peace with `holder` now ("" if they can try).
static func peace_refusal(world, defs, asker, holder) -> String:
	var b := to_settle(world, asker, holder)
	if b.is_empty():
		return "%s holds nothing against you or yours." % holder.name
	if world.time - int(holder.ai.get("peace_asked", -(1 << 40))) < Clock.DAY:
		return "%s won't hear of it again so soon." % holder.name
	var price := peace_price(defs, b)
	if _can_pay(world, defs, asker, price).is_empty():
		return "Making it right with %s would take goods worth %d: you haven't that to give." % [holder.name, price]
	return ""


## Goods worth `price` from `e`'s pack, then their home's stores: [[stacks, item, qty], ...] or [].
static func _can_pay(world, defs, e, price: int) -> Array:
	var Prosperity = Lazy.l("res://sim/systems/prosperity.gd")
	var rows := []
	var sources := [e.inventory]
	var home := Places.home_id(world, e)
	if home != "" and not Places.is_group_home(home):
		for st in Places.stores(world, defs, Places.area(world, home)):
			sources.append(st.storage)
	for si in sources.size():
		for sk in sources[si]:
			var item := String(sk.item)
			var d: Dictionary = defs.get_def("items", item)
			if "seed" in d.get("tags", []) or int(sk.qty) <= 0 or d.has("weapon") or d.has("slot"):
				continue
			var w: float = Prosperity.worth(defs, item)
			if w < 1.0:
				continue
			rows.append([0 if "coin" in d.get("tags", []) else 1, si, -w, item, sources[si], int(sk.qty)])
	rows.sort_custom(func(x, y): return x[0] < y[0] if x[0] != y[0] else (x[1] < y[1] if x[1] != y[1] else (x[2] < y[2] if x[2] != y[2] else x[3] < y[3])))
	var left := float(price)
	var plan := []
	for r in rows:
		if left <= 0.0:
			break
		var w: float = -float(r[2])
		var n: int = mini(int(r[5]), ceili(left / w))
		plan.append([r[4], r[3], n])
		left -= n * w
	return [] if left > 0.0 else plan


## `asker` (the player, or anyone) offers to make it right: goods worth the price handed to the
## holder, accepted by their regard for the asker (Social.honour_chance, + a quarter). {ok, text}.
static func make_peace(world, defs, asker, holder) -> Dictionary:
	var why := peace_refusal(world, defs, asker, holder)
	if why != "":
		return {"ok": false, "text": why}
	var b := to_settle(world, asker, holder)
	holder.ai["peace_asked"] = world.time
	var chance: float = clampf(Social.honour_chance(world, holder.id, asker.id) + 0.25, 0.05, 0.95)
	if world.rng.randf() >= chance:
		b.state["h"] = maxi(100, int(b.state.get("h", 0)) - 1000)
		world.record("peace_refused", [asker.id, holder.id], {"heat": roundi(heat(b))}, asker.id == world.pc)
		return {"ok": false, "text": "%s won't take it, not yet. It cooled a little, hearing you out." % holder.name}
	var price := peace_price(defs, b)
	var given := {}
	for row in _can_pay(world, defs, asker, price):
		var got := Inventory.take(row[0], String(row[1]), int(row[2]))
		Inventory.give(holder.inventory, String(row[1]), got)
		given[String(row[1])] = int(given.get(String(row[1]), 0)) + int(got.qty)
	Social.shift(world, holder.id, asker.id, 10.0)
	world.record("made_peace", [asker.id, holder.id], {"items": given, "with": int(b.b)}, asker.id == world.pc)
	end(world, b, "peace")
	return {"ok": true, "text": "%s takes it, and the grudge is laid down." % holder.name}


# --- foes: bands that left with a grudge -------------------------------------------------------------

static func foe_by_id(s: Dictionary, id: int) -> Dictionary:
	for f in s.get("foes", []):
		if int(f.id) == id:
			return f
	return NONE


## A band leaves the map holding it against a place (Story._end_band, _told_end). `on`: the
## band's record; `alive`/`lost`: how many walk away, how many fell.
static func foe_from(world, defs, place: String, on: Dictionary, alive: int, lost: int, lead: String, folk: String, hottest: float, slain: bool) -> void:
	var Story = Lazy.l("res://sim/systems/story.gd")
	var s: Dictionary = Story.state(world, place)
	if s.is_empty() or alive <= 0:
		return
	var gc := _g(defs)
	if on.has("foe"):
		var f := foe_by_id(s, int(on.foe))
		if not f.is_empty():
			if slain:
				foe_end(world, place, int(f.id), "slain")
				return
			# Beaten again: fewer of them, angrier; too few to make a band, or back too often for
			# nothing, and they give it up.
			f["returns"] = int(f.get("returns", 0)) + 1
			if alive < int(defs.config.trouble.band.least):
				foe_end(world, place, int(f.id), "broken")
				return
			if int(f.returns) >= int(gc.get("returns_most", 3)):
				foe_end(world, place, int(f.id), "tired")
				return
			f["h"] = mini(10000, int(f.get("h", 0)) + roundi((float(gc.driven_off) + float(gc.per_raider_lost) * lost) * 50.0))
			f["n"] = alive
			f["back"] = world.time + int(gc.return_rest_days) * Clock.DAY
			return
	var h := clampf(maxf(hottest, float(gc.driven_off) + float(gc.per_raider_lost) * lost), 0.0, 100.0)
	var at := int(on.get("refused_by", -1))
	if at < 0:
		var d = Lazy.l("res://sim/systems/trouble.gd").decider(world, defs, place)
		at = d.id if d != null else -1
	if not s.has("foes"):
		s["foes"] = []
	s.n = int(s.get("n", 0)) + 1
	var f := {"id": int(s.n), "nm": String(on.get("nm", "%s's band" % lead)), "lead": lead, "folk": folk, "far": int(on.get("far", -1)),
			"n": alive, "r": 0, "h": roundi(h * 100.0), "why": String(on.k), "at": at, "t": world.time,
			"back": world.time + int(gc.return_rest_days) * Clock.DAY}
	s.foes.append(f)
	while s.foes.size() > int(gc.foes_most):
		var coolest: Dictionary = s.foes[0]
		for x in s.foes:
			if int(x.h) < int(coolest.h):
				coolest = x
		s.foes.erase(coolest)
	world.record("grudge_formed", [at] if at >= 0 else [], {"place": place, "foe": true, "nm": String(f.nm), "lead": lead, "n": alive,
			"heat": roundi(h)}, Lazy.l("res://sim/systems/trouble.gd")._mine(world, place))


static func foe_end(world, place: String, id: int, why: String) -> void:
	var s: Dictionary = Lazy.l("res://sim/systems/story.gd").state(world, place)
	var f := foe_by_id(s, id)
	if f.is_empty():
		return
	s.foes.erase(f)
	world.record("grudge_ended", [], {"place": place, "foe": true, "nm": String(f.nm), "lead": String(f.lead), "why": why},
			Lazy.l("res://sim/systems/trouble.gd")._mine(world, place))


## Daily (Story's place day): heat fades, recruits gather; a cold foe is forgotten.
static func foes_day(world, defs, place: String, s: Dictionary) -> void:
	if not s.has("foes") or s.foes.is_empty():
		return
	var gc := _g(defs)
	var most: int = int(defs.config.trouble.band.most)
	for f in s.foes.duplicate():
		f["h"] = int(f.h) - roundi(float(gc.fade_per_day) * 100.0)
		if int(f.h) <= 0:
			foe_end(world, place, int(f.id), "faded")
			continue
		f["r"] = int(f.get("r", 0)) + roundi(100.0 * float(gc.recruit_per_day) * float(f.h) / 5000.0)
		while int(f.r) >= 100:
			f["r"] = int(f.r) - 100
			f["n"] = mini(most, int(f.n) + 1)


## The hottest foe ready to come back (heat at `return_at`, rested), or {}.
static func foe_ready(world, defs, s: Dictionary) -> Dictionary:
	var best := {}
	for f in s.get("foes", []):
		if float(f.h) / 100.0 >= float(_g(defs).return_at) and world.time >= int(f.get("back", 0)) and int(f.n) >= 1:
			if best.is_empty() or int(f.h) > int(best.h):
				best = f
	return best
