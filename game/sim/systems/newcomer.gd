extends RefCounted
## New playthroughs (design 4.11): at any time a new character can arrive at the village the
## player's line calls home (0.51: whichever it is), as a stranger with no bond to it. The
## character played until then goes on living there as one of its people (if alive), under the
## AI like everyone else. Strangers earn their place by asking a member to let them stay.

const Clock := preload("res://sim/core/clock.gd")
const Entity := preload("res://sim/state/entity.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Succession := preload("res://sim/systems/succession.gd")
const Peoples := preload("res://sim/systems/peoples.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")


## A new character arrives and becomes the player character. 0.70 (the designer: a new character
## picks the village they start in, any map village, and "arrive as a newcomer with a bed"):
## `place`, a map place (`start_refusal` says which may be chosen), makes them one of its people at
## once: a home bond from today (a newcomer: no years there, the share's grace, not yet an heir's
## settled home), a bed if one stands free, else a tent of their own carried in (made through the
## ledger), event `joined {place}` (or `settled {place, empty}` where nobody lives). Without
## `place`, as before: a stranger at the line's village, with no place there yet.
static func arrive(world, defs, place := "", name := "", pc := {}) -> Entity:
	var old = world.pc_entity()
	# 0.51: they come to the village the line has called home (the old character's, else an earlier
	# one's), wherever it is: the map's spawn only for the place that holds it.
	if place != "" and start_refusal(world, defs, place) != "":
		push_error("Newcomer.arrive: can't start at '%s'; the line's village instead" % place)
		place = ""
	var e := make(world, defs, name, true, pc)
	e.pos = Lazy.l("res://sim/systems/villages.gd").arrival_spot(world, place if place != "" else Lazy.l("res://sim/systems/villages.gd").line_home(world))
	world.add(e)
	# The old character steps back into the homestead's life.
	Succession._close_lineage(world)
	step_back(world, defs, old)
	world.pc = e.id
	world.lineage.append({"id": e.id, "from": world.time, "until": -1})
	Lazy.l("res://sim/systems/nature.gd").begin(world, e)   # 0.54.2: a nature to earn
	world.record("new_character", [e.id, old.id], {"old_alive": old.alive}, true)
	Lazy.l("res://sim/systems/explore.gd").new_eyes(world, defs, old.id)   # 0.93: their own explored map, not the one before's
	world.record("arrived", [e.id], {}, true)
	chose_aim(world, e)
	if place != "":
		_take_up_home(world, defs, e, place)
	return e


## The character played until now steps back into their village's life, under the AI like
## anyone (0.94: also when the new character begins on another land, systems/new_land.gd).
static func step_back(world, defs, old) -> void:
	var kept: Array = Lazy.l("res://sim/systems/nature.gd").held(old)   # 0.54.2: who they came to be stays with them
	Lazy.l("res://sim/systems/rafts.gd").land(world, defs, old)   # 0.62: off any raft first (it is carried on their ai)
	var knew: Dictionary = Lazy.l("res://sim/systems/knowledge.gd").held(old)   # 0.68: what they know how to make and build stays theirs
	var looked = old.ai.get("look")
	old.ai = {}
	if looked is Dictionary:
		old.ai["look"] = looked   # 0.94: the look the player gave them stays theirs
	Lazy.l("res://sim/systems/knowledge.gd").restore(old, knew)
	Lazy.l("res://sim/systems/nature.gd").step_back(old, kept)
	old.in_break = false if not old.alive else old.in_break
	if old.alive and old.bed == null:
		var bed := Places.free_bed(world, defs, Places.home_area(world, old), old)
		if bed.x >= 0:
			old.bed = bed
	if old.alive and old.action != null and old.action.type == "walk":
		old.action = null


## A new character as they come (not yet in the world, no place on the map): of a people by
## weight, a name of theirs (0.94: `name`, the player's own, cleaned as World.clean_name, in its
## place when given; the drawn one is drawn all the same, so the world's draws don't move), an age,
## the newcomers' skills and kit, a cloak in the cold half of the year. `ledger`: their kit made
## through this world's ledger (false: they are carried to another land, whose ledger takes their
## pack as they arrive: systems/new_land.gd).
static func make(world, defs, name := "", ledger := true, pc := {}) -> Entity:
	var cfg: Dictionary = defs.config.newcomers
	var e := Entity.new()
	e.id = world.new_id()
	e.kind = "person"
	var people: String = Peoples.pick(world, defs)   # format 14: a newcomer may be of any people, by weight
	e.name = Peoples.name_for(world, defs, people, cfg.names)
	var chosen := String(pc.get("people", ""))   # 0.94: the people the player chose (the draws above are made all the same)
	if chosen != "" and defs.has("peoples", chosen):
		people = chosen
	e.born = world.time - world.rng.randi_range(int(cfg.age_years[0]), int(cfg.age_years[1])) * Clock.year_seconds(defs.config.calendar)
	e.colour = cfg.get("colour", "")
	for n in defs.ids("needs"):
		e.needs[n] = 100.0
	for a in ["strength", "dexterity", "willpower"]:
		e.attributes[a] = 10
	for sk in cfg.get("skills", {}):
		e.skills[sk] = float(cfg.skills[sk])
	var extra: Array = defs.ids("skills").filter(func(s): return not defs.get_def("skills", s).get("taught_gated", false) and Lazy.l("res://sim/systems/skill_split.gd").taught_by_people(s) and not e.skills.has(s))
	if not extra.is_empty():
		e.skills[extra[world.rng.randi_range(0, extra.size() - 1)]] = float(world.rng.randi_range(2, 5))
	for s in cfg.get("kit", []):
		e.inventory.append({"item": s.item, "qty": int(s.qty), "spoil": 0.0})
		if ledger:
			world.ledger_change(s.item, int(s.qty))
	dress_for_season(world, defs, e, ledger)   # 0.45: a stranger who arrives in the autumn or winter has a cloak
	Peoples.become(defs, e, people)
	var own: String = load("res://sim/state/world.gd").clean_name(name if name != "" else String(pc.get("name", "")))
	if own != "":
		e.name = own
	_dress_as_chosen(world, defs, e, pc)
	return e


## 0.94 (the designer: "When I created Yara I picked name, appearance, race etc"): a newcomer the
## player made as the first character is made (view/new_world_screen.gd's character pages, the same
## keys as World._apply_pc_opts): the look (`colour`, a tunic as hex; `hair` "cut:shade"; `skin`) on
## `ai.look`, and the aim (`aim`, a goal id or {id, skill}) on `ai.aim`; its `goal_set` event is the
## arriving world's (`chose_aim`). Anything missing or unknown is left as drawn. No draws.
static func _dress_as_chosen(world, defs, e, pc: Dictionary) -> void:
	if pc.is_empty():
		return
	var look := {}
	var colour := String(pc.get("colour", "")).trim_prefix("#")
	if colour != "" and colour.is_valid_html_color():
		look["tunic"] = colour.to_lower()
		e.colour = "#" + colour.to_lower()
	var hair := String(pc.get("hair", ""))
	if hair != "":
		look["hair"] = hair.left(32)
	if pc.has("skin") and (pc.skin is int or pc.skin is float):
		look["skin"] = clampi(int(pc.skin), 0, 31)   # 0.99: the tones too (World._apply_pc_opts the same)
		if (pc.get("skin_over", 0) is int or pc.get("skin_over", 0) is float) and int(pc.get("skin_over", 0)) == 1:   # 1.2.1 (skin_all_peoples)
			look["skin_over"] = 1
	var eyes := String(pc.get("eyes", ""))   # 0.99 (npe_eye_colour)
	if eyes != "":
		look["eyes"] = eyes.left(16)
	if not look.is_empty():
		e.ai["look"] = look
	if pc.has("god"):   # 0.96: the god chosen at creation ("" none)
		Lazy.l("res://sim/systems/gods.gd").chosen(world, defs, e, String(pc.god))
	if pc.has("traits"):   # 1.6 (pick_your_traits)
		Lazy.l("res://sim/systems/nature.gd").choose(defs, e, pc.traits)
	var aim = pc.get("aim", "")
	var gid := String(aim.get("id", "")) if aim is Dictionary else String(aim)
	if gid != "" and defs.has("goals", gid):
		var skill := String(aim.get("skill", "")) if aim is Dictionary else ""
		if String(defs.get_def("goals", gid).kind) == "skill_level" and not defs.has("skills", skill):
			skill = Lazy.l("res://sim/systems/purpose.gd").best_skill(e)
		elif String(defs.get_def("goals", gid).kind) != "skill_level":
			skill = ""
		e.ai["aim"] = {"id": gid, "skill": skill, "since": world.time}


## The aim chosen for them, written in the world they arrive in.
static func chose_aim(world, e) -> void:
	if e.ai.get("aim") is Dictionary and String(e.ai.aim.get("id", "")) != "":
		world.record("goal_set", [e.id], {"goal": String(e.ai.aim.id), "skill": String(e.ai.aim.get("skill", ""))}, false)


## 0.70: the map places a new character may start in: every map place in the world but a
## founders' camp (Exodus: given up if it fails). "" when `place` may be chosen, else why not.
static func start_refusal(world, defs, place: String) -> String:
	if place == "" or not world.place_ids.has(place) or not world.map.places.any(func(p): return String(p.id) == place):
		return "There's no such village."
	if Lazy.l("res://sim/systems/exodus.gd").founding(world, place):
		return "A village still being founded: nowhere to start yet."
	if Lazy.l("res://sim/systems/salt.gd").barred(world, place):   # 0.77: razed and salted: nobody settles it
		return "It was razed, and its ground salted: nobody will live there."
	return ""


## The map places a new character may start in, the line's village first, then the map's order.
static func start_places(world, defs) -> Array:
	var out := []
	var first: String = Lazy.l("res://sim/systems/villages.gd").line_home(world)
	if first != "" and start_refusal(world, defs, first) == "":
		out.append(first)
	for p in world.map.places:
		var pid := String(p.id)
		if pid != first and start_refusal(world, defs, pid) == "":
			out.append(pid)
	return out


## What a bed there would be: "bed" (one stands free), "tent" (none free: they bring one), or ""
## (no tent in the data either).
static func bed_at(world, defs, place: String) -> String:
	if Places.free_bed(world, defs, Places.area(world, place)).x >= 0:
		return "bed"
	return "tent" if defs.has("items", TENT) else ""

const TENT := "tent"


static func _take_up_home(world, defs, e, place: String) -> void:
	var empty := not lives_there(world, place)
	for b in Social.bonds_of(world, e.id, "home"):
		Social.end(world, b, "moved")
	Social.form(world, "home", e.id, world.place_ids[place], {}, true)
	world._home_cache = {}
	var bed := Places.free_bed(world, defs, Places.area(world, place), e)
	e.bed = bed if bed.x >= 0 else null
	if e.bed == null and defs.has("items", TENT):   # nowhere free to sleep: they bring their own roof
		Inventory.add(e.inventory, TENT, 1)
		world.ledger_change(TENT, 1)
	e.persistent = true
	if empty:
		world.record("settled", [e.id], {"place": place, "empty": true}, true)
	else:
		world.record("joined", [e.id], {"place": place}, true)


## 0.45: someone who arrives from elsewhere with the cold coming and only summer clothes on
## (AI.wants_clothes: under `person.winter_insulation` from the season before winter until
## spring) brings `newcomers.cold_kit` as well, made through the ledger. Returns whether they did.
static func dress_for_season(world, defs, e, ledger := true) -> bool:
	var kit: Array = defs.config.newcomers.get("cold_kit", [])
	if kit.is_empty() or not Lazy.l("res://sim/systems/ai.gd").wants_clothes(world, defs, e):
		return false
	for s in kit:
		Inventory.add(e.inventory, String(s.item), int(s.qty))
		if ledger:
			world.ledger_change(String(s.item), int(s.qty))
	return true


## A name from `names` for someone new (0.45, playtest: "We already have two Wyn's at the
## homestead at the same time"). Best, one the world has never used; failing that, one no
## living person and no child still being raised away (`world.pending`: they were the two
## Wyns) carries; never one in `avoid` (a parent's). Names are compared by `name_key`, so
## Wyn and Wynn are one name, and "Corwen, a drover" is Corwen. With every name taken, the
## name is a second (third...) of it: "Elowen II". Always exactly one draw on `world.rng`.
static func _unused_name(world, names: Array, avoid := []) -> String:
	if names.is_empty():
		return "Stranger"
	var ever := {}
	var living := {}
	for id in world.entities:
		var e = world.entities[id]
		var k := name_key(String(e.name))
		ever[k] = true
		if (e.kind == "person" or e.kind == "child") and e.alive:   # 0.84: the children at home carry theirs too
			living[k] = int(living.get(k, 0)) + 1
	for c in world.pending:
		var k := name_key(String(c.get("name", "")))
		ever[k] = true
		living[k] = int(living.get(k, 0)) + 1
	var barred := {}
	for n in avoid:
		barred[name_key(String(n))] = true
	var free: Array = names.filter(func(n): return not ever.has(name_key(n)) and not barred.has(name_key(n)))
	if free.is_empty():
		free = names.filter(func(n): return not living.has(name_key(n)) and not barred.has(name_key(n)))
	if not free.is_empty():
		return free[world.rng.randi_range(0, free.size() - 1)]
	var pool: Array = names.filter(func(n): return not barred.has(name_key(n)))
	if pool.is_empty():
		pool = names
	var base := String(pool[world.rng.randi_range(0, pool.size() - 1)])
	var comma := base.find(",")
	var nth := _numeral(maxi(2, int(living.get(name_key(base), 0)) + 1))
	return "%s %s" % [base, nth] if comma < 0 else "%s %s%s" % [base.substr(0, comma), nth, base.substr(comma)]   # "Corwen II, a drover"


## What makes two names the same name: the part before a comma, in lower case, with doubled
## letters as one, and without a numeral after it ("Wynn II" -> "wyn").
static func name_key(n: String) -> String:
	var s := n.get_slice(",", 0).strip_edges().to_lower()
	var parts := s.split(" ", false)
	if parts.size() > 1 and parts[-1].lstrip("ivx").is_empty():
		parts.remove_at(parts.size() - 1)
		s = " ".join(parts)
	var out := ""
	for ch in s:
		if out.is_empty() or out[-1] != ch:
			out += ch
	return out


static func _numeral(n: int) -> String:
	var ROMAN := ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]
	return ROMAN[n] if n >= 1 and n < ROMAN.size() else str(n)


## A stranger asks a member of a place to let them stay. Agreed (by the member's opinion
## of them, from accept_opinion_at_least up), they get a home bond and a bed there.
static func ask_to_stay(world, defs, asker, member) -> Dictionary:
	var home := Places.home_id(world, member)
	if home == "":
		return {"ok": false, "text": "%s has no home to offer." % member.name}
	if Places.home_id(world, asker) == home:
		return {"ok": false, "text": "%s already lives here." % asker.name}
	if Places.is_group_home(home) or not world.place_ids.has(home):
		# 0.45: a band's camp (group:N) is no home to be taken into (it has no place entity: asking crashed)
		return {"ok": false, "text": "%s: \"You? With us? No.\"" % member.name}
	var place_id: int = world.place_ids[home]
	var opinion := Social.opinion(world, member.id, asker.id)
	var least: float = defs.config.succession.accept_opinion_at_least
	if opinion < least or world.rng.randf() >= Social.honour_chance(world, member.id, asker.id):
		return {"ok": false, "text": "%s isn't ready to have you stay." % member.name}
	for b in Social.bonds_of(world, asker.id, "home"):
		Social.end(world, b, "moved")
	Social.form(world, "home", asker.id, place_id)
	var bed := Places.free_bed(world, defs, Places.area(world, home), asker)
	asker.bed = bed if bed.x >= 0 else null
	world.record("taken_in", [asker.id, member.id], {"place": home}, true)
	var label := Places.label(world, home)   # 0.45
	return {"ok": true, "text": "%s: \"Stay, then. %s is your home now.\"%s" % [member.name, label, "" if bed.x >= 0 else " (There's no bed free yet.)"]}


# --- an empty village (0.38 playtest) ---------------------------------------------------------
# Playtest: "A stranger wandered through brackenford. If a stranger gets to a village and noone
# lives there, they should probably just move in rather than sleeping in the field." Asking a
# member to let you stay needs a member; a place nobody lives in is anyone's who reaches it
# with a bed standing free. One rule for everyone: the passer-by (Tiers._passer_by) settles at
# once, the player by the `settle` command (Do → "Settle here").

## True when nobody alive calls the map place `place_id` home and a bed stands free there.
static func stands_empty(world, defs, place_id: String) -> bool:
	if place_id == "" or not world.place_ids.has(place_id):
		return false
	if lives_there(world, place_id):
		return false
	if Lazy.l("res://sim/systems/salt.gd").barred(world, place_id):   # 0.77: razed and salted
		return false
	if Lazy.l("res://sim/systems/exodus.gd").founding(world, place_id):
		return false   # 0.53: a founders' camp left empty is given up, not settled
	return Places.free_bed(world, defs, Places.area(world, place_id)).x >= 0


static func lives_there(world, place_id: String) -> bool:
	return not Places.members(world, place_id).is_empty()   # 0.55 (speed): the roster's


## The map place `pos` is in, if it stands empty (`stands_empty`), else "".
static func empty_place_at(world, defs, pos) -> String:
	if pos == null:
		return ""
	var id := String(world.map.place_at(pos).get("id", ""))
	return id if stands_empty(world, defs, id) else ""


## Why `e` can't settle where they stand ("" if they can).
static func settle_refusal(world, defs, e) -> String:
	var here := String(world.map.place_at(e.pos).get("id", "")) if e.pos != null else ""
	if here == "" or not world.place_ids.has(here):
		return "There's no village here to settle in."
	if Places.home_id(world, e) == here:
		return "%s already lives here." % e.name
	if e.ai.has("trader"):
		return "A trader's home is down the road."
	if lives_there(world, here):
		return "People live here: ask one of them to let you stay."
	if Lazy.l("res://sim/systems/salt.gd").barred(world, here):   # 0.77
		return "It was razed, and its ground salted: nobody will live here."
	if Places.free_bed(world, defs, Places.area(world, here)).x < 0:
		return "Nobody lives here, but there's no bed standing: build a hut first."
	return ""


## `e` makes the empty place `place_id` their home: the home bond (so `Places.home_id` says
## so, and the AI keeps its store, its fire and its fields as any resident's does), a bed,
## and no longer a passer-by or a wanderer. What they carry stays theirs (the ledger is
## untouched). Event `settled {place, empty: true}`.
static func settle_empty(world, defs, e, place_id: String) -> void:
	for b in Social.bonds_of(world, e.id, "home"):
		Social.end(world, b, "moved")
	Social.form(world, "home", e.id, world.place_ids[place_id])
	world._home_cache = {}
	var area := Places.area(world, place_id)
	var bed := Places.free_bed(world, defs, area, e)
	e.bed = bed if bed.x >= 0 else null
	e.persistent = true
	for k in ["goal", "next_think", "idle_until", "visit", "wandering"]:
		e.ai.erase(k)
	if e.tier >= 2:
		e.pos = area.get_center()
		e.action = null
	if int(world.passer.get("id", -1)) == e.id:   # nobody else passes through this visit
		world.passer = {"place": String(world.passer.get("place", place_id)), "settled": e.id}
	world.record("settled", [e.id], {"place": place_id, "empty": true}, true)


## The `settle` command: the player (or anyone) settles the empty village they stand in.
static func settle_here(world, defs, e) -> String:
	var why := settle_refusal(world, defs, e)
	if why != "":
		return why
	settle_empty(world, defs, e, String(world.map.place_at(e.pos).id))
	return ""
