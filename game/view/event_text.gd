extends RefCounted
const ChoreFlags := preload("res://sim/systems/chore_list.gd")
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## Turns stored events (structured records) into words. Text lives here, not in the save,
## so wording can change without touching anyone's history.

const Clock := preload("res://sim/core/clock.gd")
const WaysText := preload("res://view/ways_text.gd")
const Dark := preload("res://sim/systems/dark.gd")   # slice 6: what being drained feels like
const Fire := preload("res://sim/systems/fire.gd")   # 1.5: a lantern's light in nights
const Places := preload("res://sim/systems/places.gd")   # 0.45: a home in words
const Lazy := preload("res://sim/core/lazy.gd")   # 0.64: the enchantments' words (systems/enchant.gd)
const Gods := preload("res://sim/systems/gods.gd")   # 0.81: the gods' names
const Magic := preload("res://sim/systems/magic.gd")   # 0.82: a spell's growth in words
const Covenant := preload("res://sim/systems/covenant.gd")   # 0.84: a village's covenant in words
const Expel := preload("res://sim/systems/expel.gd")   # 1.6: what a stranger was seen at, in words



## 0.79: a band order as it is said (sim/systems/orders.gd).
const ORDER_SAID := {"follow": "follow me", "feed": "feed yourselves", "camp": "make camp here", "break": "break camp",
		"wait": "wait here", "free": "free time until called", "board": "take to the boats", "raze": "raze the village"}   # (1.3: raze)

static func line(ev: Dictionary, world, defs) -> String:
	var when := Clock.describe(int(ev.t), defs.config.calendar)
	return "%s  %s" % [when, sentence(ev, world, defs)]


## ", an orc," after the name of someone who isn't of the default people (the peoples).
static func _folk(world, defs, who: Array) -> String:
	var e = world.entities.get(int(who[0])) if who.size() > 0 else null
	if e == null or e.kind != "person" or String(e.people) == "":
		return ""
	var Peoples = load("res://sim/systems/peoples.gd")
	return "" if String(e.people) == Peoples.default_id(defs) else ", %s," % Peoples.one(defs, e)


## 0.79: a land of the world by name (the atlas's), else "another land".
## 0.83.3: "the south road", or "the land's south edge" where no road runs to that gate (NewsText.road).
static func _road(world, defs, gate: String) -> String:
	return String(load("res://view/news_text.gd").road(world, defs, gate))


static func _land(world, k: String) -> String:
	if world != null and "atlas" in world and not world.atlas.is_empty():
		var n := String(world.atlas.get("maps", {}).get(k, {}).get("name", ""))
		if n != "":
			return n
	return "another land"


static func _from_dir(d: String) -> String:
	return {"east": "the west", "west": "the east", "north": "the south", "south": "the north"}.get(d, "beyond the edge")


static func sentence(ev: Dictionary, world, defs) -> String:
	var who: Array = ev.get("who", [])
	var a := _name(world, who[0]) if who.size() > 0 else "Someone"
	match ev.kind:
		"arrived":
			return "%s arrived in a strange land with almost nothing." % a
		"founded":
			# 0.51: by the place's name now (it may have been named or renamed since)
			return "%s founded %s." % [a, _founded_name(world, ev)]
		"renamed":   # 0.51: a village given a new name by one of its people
			return "%s gave %s a new name: %s." % [a, _mid(String(ev.data.get("from", "the place"))), String(ev.data.get("to", ""))]
		"place_named":   # 0.51: a village the map left unnamed, named (0.97: by its new name alone: the old one was never a name)
			return "%s got its name." % _cap(String(ev.data.get("to", "")))
		"imported":
			return "The world was restored from an export."
		"slept":
			return "%s slept for %s hours." % [a, str(ev.data.get("hours", 8))]
		"fell_asleep":
			return "%s went to sleep." % a
		"collapsed":
			return "%s collapsed from exhaustion." % a
		"woke":
			var h := float(ev.data.get("slept", 0)) / 3600.0
			match ev.data.get("reason", ""):
				"rested":
					return "%s woke rested after %.1f hours." % [a, h]
				"slept_long":
					return "%s woke after %.1f hours, still tired." % [a, h]
				"woken":   # 0.45 (systems/rouse.gd)
					var by_id := int(ev.data.get("by", -1))
					return "%s was woken by %s after %.1f hours%s." % [a, _name(world, by_id) if by_id >= 0 else "someone", h, ": danger about" if bool(ev.data.get("danger", false)) else ""]
				"fight":
					return "%s woke to a fight after %.1f hours." % [a, h]
				"nap":   # 0.59: a nap that ran its time
					return "%s woke from a nap after %.1f hours." % [a, h]
				"raid":
					return "%s woke to raiders after %.1f hours." % [a, h]
			return "%s woke after %.1f hours, %s." % [a, h, stage_label(defs, ev.data.get("reason", ""), ev.data.get("stage", "")).to_lower()]
		"need_stage":
			var st := stage_label(defs, ev.data.get("need", ""), ev.data.get("stage", "")).to_lower()
			return ("%s became %s." if ev.data.get("worse", true) else "%s eased: %s now.") % [a, st]
		"need_met":
			return "%s's %s was seen to." % [a, defs.get_def("needs", ev.data.get("need", "")).get("label", "need").to_lower()]
		"satisfied":
			var used: Dictionary = ev.data.get("used", {})
			if used.is_empty():
				return "%s drank from the %s." % [a, drank_from(defs, String(ev.data.get("from", "")))]
			var bits := PackedStringArray()
			for k in used:
				bits.append(defs.count_words(String(k), int(used[k])))
			return "%s had %s." % [a, _join(bits)]
		"died":
			var dw := ""
			if String(ev.data.get("cause", "")) == "wounds" and not who.is_empty():   # 1.2 (wounds_by): who dealt them
				dw = wounds_by(defs, obituary_of(world, int(who[0])))
			return "%s died of %s%s." % [a, died_of(defs, ev.data.get("cause", "")), dw]
		"reply":
			return String(ev.data.get("text", ""))
		"favour":  # 0.16
			var what := String(ev.data.get("what", ""))
			var other := _name(world, who[1]) if who.size() > 1 else "someone"
			if what == "fuel":
				return "%s gave %s wood for the fire." % [a, other]
			if what.begins_with("work:"):
				return "%s gave %s what they were short of for their work." % [a, other]
			if what.begins_with("plan:"):
				return "%s gave %s materials for their building." % [a, other]
			return "%s gave %s something to %s%s." % [a, other, "drink" if what == "water" else "eat", " when they were going short" if ev.data.get("short", false) else ""]
		"hosted":  # 0.45: a guest given a bed, a meal or a drink (systems/hospitality.gd)
			var gname := String(ev.data.get("name", a))
			var at := _place(world, ev.data.get("place", ""))
			match String(ev.data.get("what", "")):
				"bed":
					return "%s slept under the roof at %s." % [gname, at]
				"food":
					return "%s ate from the store left open at %s." % [gname, at]
			return "%s drew water at %s." % [gname, at]
		"opened", "closed":  # 0.45: a building's door to travellers
			var sname := String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "building")).to_lower()
			var how: String = {"guests": "beds", "share_food": "store", "share_water": "water"}.get(String(ev.data.get("key", "")), "door")
			return "%s %s the %s's %s to travellers." % [a, "opened" if ev.kind == "opened" else "shut", sname, how]
		"hosting":  # 0.88: a village's head opened or shut its beds, store or well to travellers (systems/hospitality.gd head_day)
			var what: String = {"guests": "beds", "share_food": "store", "share_water": "water"}.get(String(ev.data.get("key", "")), "doors")
			return "%s %s %s's %s to travellers." % [a, "opened" if int(ev.data.get("on", 0)) > 0 else "shut", _place(world, String(ev.data.get("place", ""))), what]
		"visit":  # 0.17: a friend called
			var brought: Dictionary = ev.data.get("brought", {})
			return "%s came to see %s%s." % [a, _name(world, who[1]) if who.size() > 1 else "a friend", "" if brought.is_empty() else ", and brought %s" % _items(defs, brought)]
		"sought_out":  # 0.59 (systems/repute.gd): someone who had heard of the player came to ask in person
			var from_at := _place(world, ev.data.get("place", ""))
			var why: String = "for a hand with their building" if String(ev.data.get("what", "")) == "help_me" else ("for something to eat" if String(ev.data.get("need", "")) in ["hungry", "thirsty", "short_food"] else "to be healed")
			return "%s came from %s to ask %s %s, having heard of them%s." % [a, from_at, _name(world, who[1]) if who.size() > 1 else "someone", why, ", but they were taken up with something else" if int(ev.data.get("missed", 0)) == 1 else (", but by then it had passed" if int(ev.data.get("passed", 0)) == 1 else "")]
		"set_out_to_ask":  # 0.59: ...and set out to (not in the history: the player doesn't know yet)
			return "%s set out to ask %s for help." % [a, _name(world, who[1]) if who.size() > 1 else "someone"]
		"call_given_up":  # 0.45: a friend who meant to call found the player away from home
			return "%s meant to call on %s, who was away from home." % [a, _name(world, who[1]) if who.size() > 1 else "a friend"]
		"lent_a_hand":  # 0.20: work on another household's field
			# 0.99 (chores_regard): their chores, unasked
			var did: String = {"harvest": "brought in a harvest for them", "water": "brought water for their store", "firewood": "brought firewood for their store",
					"food": "brought food for their store", "fodder": "brought feed for their animals", "fire": "fed their fire"}.get(String(ev.data.get("work", "")), "worked a field for them")
			return "%s %s at %s." % [a, did, _place(world, ev.data.get("place", ""))]
		"farming_came":  # 0.21: an older world gains the fields and seed the map gives its places
			var seed: Dictionary = ev.data.get("seed", {})
			var n: int = int(ev.data.get("fields", 0))
			var bits := PackedStringArray()
			if n > 0:
				bits.append("%d field%s dug at the village" % [n, "" if n == 1 else "s"])
			if not seed.is_empty():
				bits.append("seed in the stores (%s)" % _items(defs, seed))
			return "Farming has come to the valley: %s." % Words.and_list(bits)
		"theft":  # 0.22
			var seen_by := PackedStringArray()
			for i in range(1, who.size()):
				seen_by.append(_name(world, who[i]))
			if ev.data.has("chest"):   # 0.99 (sim/systems/chest.gd): from someone's chest
				var cw := "%s's chest" % _name(world, int(ev.data.chest)) if int(ev.data.chest) >= 0 else "a chest"
				return "%s stole %s from %s%s." % [a, _items(defs, ev.data.get("items", {})), cw,
						(", and " + _join(seen_by) + " knew it") if not seen_by.is_empty() else (", and is suspected of it" if bool(ev.data.get("suspected", false)) else "")]
			return "%s stole %s from %s%s." % [a, _items(defs, ev.data.get("items", {})), _place(world, ev.data.get("place", "")),
					(", and " + _join(seen_by) + " saw it") if not seen_by.is_empty() else ""]
		"chest_made":   # 0.99
			return "%s made a chest to keep their good things in." % a
		"chest_set_down":   # 0.99
			return "%s set a chest down indoors." % a
		"chest_carried":   # 0.99
			var co := int(ev.data.get("owner", -1))
			if bool(ev.data.get("stolen", false)):
				return "%s carried off %s." % [a, "%s's chest" % _name(world, co) if co >= 0 else "a chest"]
			return "%s took up their chest." % a
		"chest_forced":   # 0.99
			var fo := int(ev.data.get("owner", -1))
			return "%s broke open %s%s." % [a, "%s's chest" % _name(world, fo) if fo >= 0 else "a chest",
					(" and took " + _items(defs, ev.data.get("items", {}))) if not (ev.data.get("items", {}) as Dictionary).is_empty() else ""]
		"chest_passed":   # 0.99
			var fr := int(ev.data.get("from", -1))
			return "%s's chest passed to %s." % [_name(world, fr) if fr >= 0 else "Someone", a]
		"boat_taken":  # 0.88 (sim/systems/theft.gd boat_taken)
			var bname := String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "boat")).to_lower()
			var whose := String(ev.data.get("place", ""))
			var owner_w: String = Lazy.l("res://sim/systems/rafts.gd").owner_words(world, whose) if whose != "" else "someone"
			var seen_by := PackedStringArray()
			for i in range(1, who.size()):
				seen_by.append(_name(world, who[i]))
			var tail := ""
			if not seen_by.is_empty():
				tail = ", and %s saw it" % _join(seen_by)
				if not (ev.data.get("fought", []) as Array).is_empty():
					tail += ": %s came at them" % _join(PackedStringArray((ev.data.fought as Array).map(func(id): return _name(world, id))))
			elif bool(ev.data.get("suspected", false)):
				tail = ", and is suspected of it"
			return "%s took %s's %s%s." % [a, owner_w, bname, tail]
		"theft_found":
			if bool(ev.data.get("suspected", false)):
				return "%s found its store short (%s) and suspects %s." % [_cap(_place(world, ev.data.get("place", ""))), _items(defs, ev.data.get("items", {})), a]
			return "%s found its store short (%s). Nobody knows who took it." % [_cap(_place(world, ev.data.get("place", ""))), _items(defs, ev.data.get("items", {}))]
		"took_apart":  # 0.46 (systems/unmake.gd)
			var got: Dictionary = ev.data.get("got", {})
			if String(ev.data.get("plan", "")) != "":   # 0.72: a written plan or scroll
				var C = load("res://sim/systems/calligraphy.gd")
				var pk := String(ev.data.plan)
				return "%s took apart %s%s." % [a, C.written(defs, pk), (": " + _items(defs, got) + " came back") if not got.is_empty() else ", and nothing came of it worth keeping"]
			return "%s took %s apart%s." % [a, _a_thing(defs, String(ev.data.get("item", ""))), (": " + _items(defs, got) + " came back") if not got.is_empty() else ", and nothing came of it worth keeping"]
		"dosed":  # 0.46 (systems/remedies.gd)
			var giver: int = int(ev.data.get("by", who[0] if who.size() > 0 else -1))
			var r_item := String(ev.data.get("item", ""))
			var use := String(defs.get_def("items", r_item).get("remedy", {}).get("use", "drink"))
			if giver == int(who[0] if who.size() > 0 else -1):
				return "%s %s %s." % [a, "drank" if use == "drink" else "put on", _a_thing(defs, r_item)]
			return "%s gave %s %s." % [_cap(who_words(world, giver)), who_words(world, who[0] if who.size() > 0 else -1), _a_thing(defs, r_item)]
		"coated":  # 0.46 (systems/poison.gd)
			return "%s coated %s %s with poison." % [a, "their", String(defs.get_def("items", String(ev.data.get("item", ""))).get("label", "weapon")).to_lower()]
		"poison_struck":
			return "%s was struck by %s poisoned blade." % [a, ("%s's" % _name(world, who[1])) if who.size() > 1 else "a"]
		"tainted":
			var seen_by := PackedStringArray()
			for i in range(1, who.size()):
				seen_by.append(_name(world, who[i]))
			return "%s poisoned %s's %s%s." % [a, _place(world, ev.data.get("place", "")), String(defs.get_def("structures", String(ev.data.get("structure", ""))).get("label", "store")).to_lower(),
					(", and " + _join(seen_by) + " saw it") if not seen_by.is_empty() else ""]
		"poison_spotted":  # 0.94 (systems/parity.gd): the player saw a villager poison a store or well
			return "%s saw %s poison %s's %s." % [_cap(_name(world, who[1] if who.size() > 1 else -1)), _name(world, who[0] if who.size() > 0 else -1), _place(world, ev.data.get("place", "")),
					String(defs.get_def("structures", String(ev.data.get("structure", ""))).get("label", "store")).to_lower()]
		"poison_told":
			return "%s told %s who poisoned %s: it was %s." % [_cap(_name(world, who[0])), _name(world, who[1] if who.size() > 1 else -1), _place(world, ev.data.get("place", "")), _name(world, who[2] if who.size() > 2 else -1)]
		"poison_confronted":
			return "%s confronted %s over the poison%s." % [_cap(_name(world, who[0])), _name(world, who[1] if who.size() > 1 else -1), ", and they came at them" if bool(ev.data.get("fights", false)) else ""]
		"poison_found":
			var sl := String(defs.get_def("structures", String(ev.data.get("structure", ""))).get("label", "store")).to_lower()
			if bool(ev.data.get("suspected", false)):
				return "%s's %s was poisoned: people fell ill. They suspect %s." % [_cap(_place(world, ev.data.get("place", ""))), sl, _name(world, ev.data.get("by", -1))]
			return "%s's %s was poisoned: people fell ill. Nobody knows who did it." % [_cap(_place(world, ev.data.get("place", ""))), sl]
		"learned_lore":   # 0.68 (playtest: a staff maker's notes said "poisoning"): each lore by its own name
			return "%s learned %s%s." % [a, lore_words(String(ev.data.get("lore", ""))), (" from " + _name(world, who[1])) if who.size() > 1 else (" from written notes" if String(ev.data.get("how", "")) == "read" else "")]
		"dismantled":  # 0.23
			var back: Dictionary = ev.data.get("back", {})
			return "%s took down the %s%s." % [a, String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "thing")).to_lower(), "" if back.is_empty() else ", and got back %s" % _items(defs, back)]
		"paid_lesson_over":   # 1.7
			return "%s: %s" % [a, lesson_came_to(defs, ev.data)]
		"paid_lesson":  # 1.0: a village past enough pays for a lesson in what it lacks (systems/surplus.gd)
			var pk := String(ev.data.get("k", ""))
			var pwhat := ""
			if pk.begins_with("skill:"):
				pwhat = "a lesson in %s" % String(defs.get_def("skills", pk.trim_prefix("skill:")).get("label", pk.trim_prefix("skill:"))).to_lower()
			else:
				pwhat = "a lesson in how a %s is built" % Lazy.l("res://sim/systems/knowledge.gd").label(defs, pk)
			return "%s paid %s %s for %s." % [a, _name(world, who[1]) if who.size() > 1 else "a teacher", _items_and(defs, ev.data.get("pay", {})), pwhat]
		"surplus_trade":  # 1.0: food a village has to spare, traded to a neighbour short of it (systems/surplus.gd)
			return "%s traded %s to %s, which was short of food, for %s." % [_cap(_place(world, ev.data.get("from", ""))), _items_and(defs, ev.data.get("gave", {})),
					_place(world, ev.data.get("to", "")), _items_and(defs, ev.data.get("got", {}))]
		"project_set":  # 1.0: a village's head turns it to a project (sim/systems/projects.gd)
			var px := String(ev.data.get("x", ""))
			var own: Dictionary = Lazy.l("res://sim/systems/undertakings.gd").row(px)   # 1.6: one of the village's own trade
			if not own.is_empty():
				return "%s turned %s to a project: %s." % [a, _place(world, ev.data.get("place", "")), String(own.words).left(1).to_lower() + String(own.words).substr(1)]
			var pwork: String = {"food": "laying more food by", "plant": "digging another field", "wealth": "building up its wealth",
					"build": "raising a %s" % String(defs.get_def("structures", px).get("label", "new building")).to_lower(),
					"seek": "sending someone to learn %s" % _skill(defs, px)}.get(String(ev.data.get("k", "")), "a new task")
			return "%s turned %s to %s." % [a, _place(world, ev.data.get("place", "")), pwork]
		"project_done":  # 1.6 (systems/undertakings.gd)
			var dx := String(ev.data.get("x", ""))
			var did: Dictionary = Lazy.l("res://sim/systems/undertakings.gd").row(dx)
			return "%s finished its project: %s." % [_cap(_place(world, ev.data.get("place", ""))), String(did.words).left(1).to_lower() + String(did.words).substr(1) if not did.is_empty() \
					else {"food": "more food laid by", "plant": "another field", "wealth": "a trip to bring home wealth", "build": "a %s" % String(defs.get_def("structures", dx).get("label", "new building")).to_lower()}.get(String(ev.data.get("k", "")), "a craft learned")]
		"alms":  # 0.24: one village sends food to another
			return "%s sent food to %s, which was going short: %s." % [_cap(_place(world, ev.data.get("from", ""))), _place(world, ev.data.get("to", "")), _items(defs, ev.data.get("items", {}))]
		"let_in":  # 0.49: "Could I stay the night?", and yes (systems/doors.gd)
			return ("%s took %s in out of the cold at %s." if bool(ev.data.get("cold", false)) else "%s took %s in for the night at %s.") % [a, _name(world, who[1]) if who.size() > 1 else "a traveller", _place(world, ev.data.get("place", ""))]
		"moved_in":  # 0.28: asked, and came
			if String(ev.data.get("far", "")) != "":   # 0.56: a trader, or someone from beyond the map (systems/settling.gd)
				return "%s stayed to live at %s, a long way from %s." % [a, _place(world, ev.data.get("to", "")), String(ev.data.far)]
			return "%s came to live at %s%s." % [a, _place(world, ev.data.get("to", "")), (", leaving " + _place(world, ev.data.get("from", ""))) if String(ev.data.get("from", "")) != "" else ""]
		"moved_beds":  # 0.74: a couple at home under one roof (Places._together)
			var where := String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "house")).to_lower()
			var mate := _name(world, who[1]) if who.size() > 1 else "their partner"
			if int(ev.data.get("both", 0)) == 1:
				return "%s and %s moved into a %s together." % [a, mate, where]
			return "%s moved into the %s to sleep beside %s." % [a, where, mate]
		"made_room":  # 0.74: swapped beds so a couple could sleep under one roof (Places._together)
			return "%s moved to the other %s to make room." % [a, String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "house")).to_lower()]
		"settled_in":  # 0.56: homesick no longer
			return "%s feels at home at %s now." % [a, _place(world, ev.data.get("to", ""))]
		"went_home":  # 0.56: couldn't settle, and went back beyond the map
			return "%s couldn't settle at %s and has gone home to %s." % [a, _place(world, ev.data.get("from", "")), String(ev.data.get("to", "far away"))]
		"partner_away":  # 0.56: a partner gone home beyond the map, still a partner (systems/settling.gd)
			var away := _name(world, who[1]) if who.size() > 1 else "Someone"
			return "%s has gone home to %s, %d days' road beyond the %s gate, and is still %s's partner." % [away, String(ev.data.get("home", "far away")), int(ev.data.get("days", 0)),
					String(ev.data.get("gate", "")), a]
		"partner_back":  # 0.56: ...and has come back, on their place's trading round
			return "%s has come back by %s from %s, to see %s." % [_name(world, who[1]) if who.size() > 1 else "Someone", _road(world, defs, String(ev.data.get("gate", ""))), String(ev.data.get("home", "far away")), a]
		"bond_cooling":  # 0.56: partners too long apart
			return "%s and %s haven't seen each other in %d days, and it is cooling between them. Apart %d days, a partnership fades." % [a, _name(world, who[1]) if who.size() > 1 else "someone",
					int(ev.data.get("days", 0)), int(ev.data.get("lapse", 0))]
		"made_for":  # 0.74 (systems/tailoring.gd): a garment made for a housemate, theirs now
			return "%s made %s %s." % [a, _name(world, who[1]) if who.size() > 1 else "someone", _a_thing(defs, String(ev.data.get("item", "")))]
		"dressed":  # 0.28
			var things := PackedStringArray()
			for it in ev.data.get("items", []):
				things.append(_a_thing(defs, String(it)))
			return "%s put on %s from the store." % [a, _join(things)]
		"asked_share":  # 0.50: pulling your weight (systems/share.gd)
			var by := _name(world, who[1]) if who.size() > 1 else "Someone"
			return "%s asked %s to do their share at %s%s." % [by, a, _place(world, ev.data.get("place", "")), ": last time of asking" if ev.data.get("last", false) else ""]
		"cast_seen":  # 0.54 (systems/bent.gd): a cast seen in a village against magic
			return "%s was seen casting at %s, where they want no magic." % [a, _place(world, ev.data.get("place", ""))]
		"covenant_broken":  # 0.84 (sim/systems/covenant.gd): seen breaking a village's covenant
			var cw := String(Covenant.LIST.get(String(ev.data.get("cov", "")), {}).get("words", "its covenant"))
			return "%s was seen breaking %s's covenant (%s)." % [a, _place(world, ev.data.get("place", "")), cw]
		"covenant_set":  # 0.84: a head set what the village keeps
			var cs := String(Covenant.LIST.get(String(ev.data.get("cov", "")), {}).get("words", ""))
			if cs == "":
				return "%s let %s keep no covenant." % [a, _place(world, ev.data.get("place", ""))]
			return "%s gave %s its covenant: here, %s." % [a, _place(world, ev.data.get("place", "")), cs]
		"challenged":  # 0.84: a head challenged for the headship
			var hd := _name(world, who[1]) if who.size() > 1 else "its head"
			var tw: String = {"wisdom": "a test of wisdom", "fight": "a fight to the death"}.get(String(ev.data.get("test", "")), "a test of skill")
			if ev.data.has("skill"):
				tw = "a test of %s" % String(defs.get_def("skills", String(ev.data.skill)).get("label", ev.data.skill)).to_lower()
			var how := ""
			if ev.data.has("for"):
				how = " (%d stood with them, %d with %s)" % [int(ev.data.get("for", 0)), int(ev.data.get("against", 0)), hd]
			elif ev.data.has("mine"):
				how = " (%d against %d)" % [int(ev.data.get("mine", 0)), int(ev.data.get("theirs", 0))]
			elif ev.data.has("yielded"):
				how = ", the worse hurt yielding"
			return "%s challenged %s for the headship of %s by %s%s, and %s." % [a, hd, _place(world, ev.data.get("place", "")), tw, how,
					"won: %s heads it now" % a if bool(ev.data.get("won", false)) else "lost"]
		"duel_begun":  # 0.84
			return "%s and %s fought for the headship of %s, to the death." % [a, _name(world, who[1]) if who.size() > 1 else "its head", _place(world, ev.data.get("place", ""))]
		"asked_business":  # 1.6 (sim/systems/unease.gd): a stranger seen prying, asked what they want
			return "%s asked %s their business at %s: they had been seen %s." % [a, _name(world, who[1]) if who.size() > 1 else "a stranger", _place(world, ev.data.get("place", "")),
					String(Expel.PRY_WORDS.get(String(ev.data.get("why", "")), "prying"))]
		"camp_warned":  # 1.6 (sim/systems/scouts.gd)
			return "%s saw %s watching their camp, and warned them off." % [a, _name(world, who[1])]
		"camp_set_on":
			return "%s set on %s for watching their camp." % [a, _name(world, who[1])]
		"told_to_leave":  # 0.54
			var tl := _name(world, who[1]) if who.size() > 1 else "someone"
			if ev.data.has("pry"):   # 1.6
				return "%s told %s to leave %s: people there are uneasy about them." % [a, tl, _place(world, ev.data.get("place", ""))]
			if ev.data.has("hd"):   # 0.96: the head sent them away (sim/systems/expel.gd)
				if ev.data.has("disliked"):   # 0.97: most of the village thought ill of them
					return "%s, who heads %s, told %s to leave it: most there think ill of them." % [a, _place(world, ev.data.get("place", "")), tl]
				return "%s, who heads %s, told %s to leave it." % [a, _place(world, ev.data.get("place", "")), tl]
			if ev.data.has("cov"):   # 0.84: a covenant broken once too often
				if bool(ev.data.get("lives", false)):
					return "%s told %s to leave %s: they will not keep its covenant." % [a, tl, _place(world, ev.data.get("place", ""))]
				return "%s told %s to be gone from %s: they will not keep its covenant." % [a, tl, _place(world, ev.data.get("place", ""))]
			if bool(ev.data.get("lives", false)):
				return "%s told %s to leave %s: they'll have no caster living among them." % [a, tl, _place(world, ev.data.get("place", ""))]
			return "%s told %s to be gone from %s and take their magic with them." % [a, tl, _place(world, ev.data.get("place", ""))]
		"driven_out":  # 0.54
			var dv := _name(world, who[1]) if who.size() > 1 else "Someone"
			if ev.data.has("hd") and not ev.data.has("cov"):   # 0.96: told to go by the head, and gone
				return "%s left %s, as its head had told them to%s." % [dv, _place(world, ev.data.get("place", "")), (", seen off by " + a) if who.size() > 0 and int(who[0]) >= 0 else ""]
			return "%s was driven out of %s for %s%s." % [dv, _place(world, ev.data.get("place", "")), "breaking its covenant" if ev.data.has("cov") else "casting there", (" by " + a) if who.size() > 0 and int(who[0]) >= 0 else ""]
		"stray_stole":  # 0.96: a fed stray raided a store (sim/systems/strays.gd)
			return "%s stole %s from a store%s." % [a, defs.count_words(String(ev.data.get("item", "")), 1) if defs != null else String(ev.data.get("item", "")), (" in " + _place(world, String(ev.data.get("place", "")))) if String(ev.data.get("place", "")) != "" else ""]
		"turned_away_settler":  # 0.96: the head wouldn't have them move in (sim/systems/welcome.gd)
			return "%s turned %s away from %s: they'll look elsewhere for a home." % [a, _name(world, who[1]) if who.size() > 1 else "someone", _place(world, ev.data.get("place", ""))]
		"let_go":  # 0.96: the head let a breaker off (sim/systems/expel.gd)
			var lg := _name(world, who[1]) if who.size() > 1 else "someone"
			if String(ev.data.get("cov", "")) != "":
				return "%s let %s off for breaking %s's covenant: their count starts again." % [a, lg, _place(world, ev.data.get("place", ""))]
			return "%s let %s stay in %s, casting and all." % [a, lg, _place(world, ev.data.get("place", ""))]
		"set_upon":  # 0.54
			return "%s set on %s, found at %s after being driven out." % [a, _name(world, who[1]) if who.size() > 1 else "someone", _place(world, ev.data.get("place", ""))]
		"nature":  # 0.54.2: the player's nature, earned (sim/systems/nature.gd)
			var tid := String(ev.data.get("trait", ""))
			var tl := String(load("res://sim/systems/traits.gd").def_of(defs, tid).get("label", tid)).to_lower()
			if int(ev.data.get("held", 0)) > 0:
				return "%s became known as %s." % [a, tl]
			return "%s was no longer thought %s." % [a, tl]
		"declared_bent":  # 0.54
			var tn := String(ev.data.get("theme", ""))
			if tn == "":
				return "%s left it to %s's people to say what it is about." % [a, _place(world, ev.data.get("place", ""))]
			return "%s said %s is for %s." % [a, _place(world, ev.data.get("place", "")), String(preload("res://sim/systems/bent.gd").theme(defs, tn).get("ways", tn))]
		"turned_out":  # 0.50
			return "%s lost their place at %s: the household had carried them long enough." % [a, _place(world, ev.data.get("place", ""))]
		"exodus":  # 0.52: a group left a crowded village (systems/exodus.gd)
			return exodus_words(world, ev)
		"founded_home":  # 0.53: the founders' first hut stands (systems/exodus.gd)
			var dd := int(ev.data.get("days", 0))
			return "%s raised the first hut at %s%s, and struck the camp they had lived in since they came." % [
					_join(PackedStringArray(who.map(func(i): return _name(world, i)))) if not who.is_empty() else "Its founders",
					String(ev.data.get("name", "")) if String(ev.data.get("name", "")) != "" else _place(world, String(ev.data.get("place", ""))),
					(" after %d days" % dd) if dd > 1 else ""]
		"founding_failed":  # 0.53: a founding given up, or nobody left at it (systems/exodus.gd)
			var nm := String(ev.data.get("name", "")) if String(ev.data.get("name", "")) != "" else _place(world, String(ev.data.get("place", "")))
			if String(ev.data.get("why", "")) == "gave_up":
				var gd := int(ev.data.get("days", 0))
				return "%s gave up on %s with no roof over them after %s, and went back to %s; the land there is empty again." % [
						_join(PackedStringArray(who.map(func(i): return _name(world, i)))) if not who.is_empty() else "Its founders", nm,
						"a day" if gd <= 1 else "%d days" % gd, _place(world, String(ev.data.get("back", ""))) if String(ev.data.get("back", "")) != "" else "where they came from"]
			return "Nobody is left at %s, the village that never raised its first hut; the land there is empty again." % nm
		"founded_village":  # 0.83: the player struck out on their own (sim/systems/strikeout.gd)
			var fv := String(ev.data.get("name", "")) if String(ev.data.get("name", "")) != "" else _place(world, String(ev.data.get("place", "")))
			var left := String(ev.data.get("from", ""))
			var with_them := PackedStringArray(who.slice(1).map(func(i): return _name(world, i)))   # (whoever already slept there joined)
			if String(ev.data.get("band", "")) != "":   # 0.85: founded together with a band camped beside (sim/systems/strikeout.gd); the first is its head
				return "%s founded a village, %s, together with %s, and leads it: the end of the road for %s." % [a, fv, _join(with_them) if not with_them.is_empty() else "the rest", String(ev.data.band)]
			if int(ev.data.get("cart", 0)) == 1:   # 1.7: with an oxcart and whoever would come (sim/systems/settlers.gd)
				with_them.append_array(PackedStringArray((ev.data.get("kids", []) as Array).map(func(i): return _name(world, int(i)))))
				return "%s struck out with an oxcart and founded a village, %s%s%s." % [a, fv, (", leaving " + _place(world, left)) if left != "" else "", (", with " + _join(with_them)) if not with_them.is_empty() else ""]
			return "%s struck out on their own and founded a village, %s%s%s." % [a, fv,
					(", leaving " + _place(world, left)) if left != "" else "", (" (%s, who slept there too, came in with them)" % _join(with_them)) if not with_them.is_empty() else ""]
		"joined_village":  # 0.90: the player joined a village founded on ground they built (sim/systems/strikeout.gd `join`)
			var jv := String(ev.data.get("name", "")) if String(ev.data.get("name", "")) != "" else _place(world, String(ev.data.get("place", "")))
			return "%s joined %s, the village founded on ground they built%s." % [a, jv, (", leaving " + _place(world, String(ev.data.from))) if String(ev.data.get("from", "")) != "" else ""]
		"moved":  # 0.28: of their own accord
			var why: String = {"food": "there was too little to eat", "bed": "there was no bed for them", "fire": "the hearth was cold", "people": "they'd rather be among those people",
					"comfort": "they wanted more than home gave them", "turned_out": "turned out of their old home for idling",
					"view": "people there think as they do", "driven_out": "driven out of their old home for casting",
					"homesick": "they couldn't settle, and were homesick", "faith": "nobody at home followed their god, and many there do",
					"hollow": "the land about home was going grey, and they wanted none of it",
					"company": "they were lonely at home, and have people they like there"}.get(String(ev.data.get("why", "")), "life looked better there")   # (0.39: comfort; 0.50: turned out; 0.54: view, driven out)
			if ev.data.has("with"):
				why = "they went with %s, their partner" % _name(world, int(ev.data.with))   # 1.5
			elif ev.data.has("by"):
				why = "%s asked them to come and live there" % _name(world, int(ev.data.by))   # 1.6
			return "%s left %s for %s: %s." % [a, _place(world, ev.data.get("from", "")), _place(world, ev.data.get("to", "")), why]
		"worshipped":  # 0.60: the day of prayer kept together (systems/worship.gd)
			var names := PackedStringArray()
			for id in who.slice(0, 4):
				names.append(_name(world, id))
			var more: int = who.size() - names.size()
			if more > 0:
				names.append("%d more" % more)
			return "%s kept the day of prayer at %s%s." % [_join(names), _place(world, ev.data.get("place", "")), "" if int(ev.data.get("house", 0)) == 1 else ", out on the green"]
		"hollow_land":  # 0.86 (sim/systems/hollow.gd): a place's land first greyed by hollow magic
			return "The land about %s has gone grey: hollow magic has been worked there." % _place(world, ev.data.get("place", ""))
		"ash_sown":  # 0.86: the first ash crop a place sows
			return "%s sowed the first %s at %s, in the hollow ground." % [a, String(defs.get_def("crops", String(ev.data.get("crop", ""))).get("label", "ash crop")).to_lower(), _place(world, ev.data.get("place", ""))]
		"apprenticed":  # 0.99: the apprenticeship a new character (or a child come of age) served (sim/systems/apprentice.gd)
			var Appr = preload("res://sim/systems/apprentice.gd")
			var sk := String(ev.data.get("skill", ""))
			var heard := ""
			if who.size() > 1:
				heard = ", and heard that %s of %s knows it well" % [_name(world, int(who[1])), _place(world, ev.data.get("place", ""))]
			return "%s was apprenticed in %s%s." % [a, Appr.label(defs, sk).to_lower(), heard]
		"let_god_go":  # 0.86: come round to the hollow art, their god's favour spent
			return "%s let %s go: the hollow art asks what the god forbids." % [a, Gods.name_of(defs, String(ev.data.get("g", "")))]
		"tithed":  # 0.86: a hollow cast spread over the willing
			return "%s worked %s, and %d of the willing gave a little each." % [a, spell_label(defs, String(ev.data.get("spell", ""))).to_lower(), int(ev.data.get("n", 0))]
		"turned_to":  # 0.81: a faith taken up, changed or left (systems/gods.gd)
			var g := String(ev.data.get("g", ""))
			var was := String(ev.data.get("from", ""))
			if g == "" and ev.data.has("hollow") and was != "":   # 0.88: the hollow art learned
				return "%s learned the hollow art, and %s turned from them." % [a, Gods.name_of(defs, was)]
			if g == "":
				return "%s gave up following %s." % [a, Gods.name_of(defs, was)] if was != "" else "%s follows no god." % a
			return "%s turned from %s to %s." % [a, Gods.name_of(defs, was), Gods.name_of(defs, g)] if was != "" else "%s now follows %s." % [a, Gods.name_of(defs, g)]
		"offering":  # 0.81: an offering by hand at a shrine
			return "%s offered %s to %s." % [a, _items(defs, {String(ev.data.get("item", "")): 1}), Gods.name_of(defs, String(ev.data.get("g", "")))]
		"prayer_answered":  # 0.81: an answered prayer
			var gw := Gods.name_of(defs, String(ev.data.get("g", "")))
			if String(ev.data.get("k", "")) == "heal":
				var hid := int(ev.data.get("who", -1))
				return ("%s prayed to %s, and was made well." % [a, gw]) if hid == int(who[0]) else "%s prayed to %s, and %s was made well." % [a, gw, _name(world, hid)]   # 0.91: never "they was"
			return "%s's prayer to %s was answered: %s." % [a, gw, String(Gods.god(defs, String(ev.data.get("g", ""))).get("answer_words", "a blessing"))]
		"shrine_wronged":  # 0.86: a god's shrine taken down or burned (Gods.shrine_wronged)
			var gn := Gods.name_of(defs, String(ev.data.get("g", "")))
			var sl := String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "shrine")).to_lower()
			var line := "%s %s %s's %s%s" % [a, "burned down" if String(ev.data.get("how", "")) == "burn" else "took down", gn, sl,
					(" at " + _place(world, ev.data.get("place", ""))) if String(ev.data.get("place", "")) != "" else ""]
			if String(ev.data.get("how", "")) == "burn":
				line += ", and %s is angry" % gn
			var n := int(ev.data.get("n", 0))
			return line + (": %d who follow %s think less of them." % [n, gn] if n > 1 else (": one who follows %s thinks less of them." % gn if n == 1 else "."))
		"taboo_broken":  # 0.81: a god's taboo broken
			return "%s broke %s's taboo: %s." % [a, Gods.name_of(defs, String(ev.data.get("g", ""))), Gods.taboo_words(defs, String(ev.data.get("g", "")), String(ev.data.get("why", "")))]
		"prayer_called":  # 1.3 (prayer_call): the call to prayer, heard at home
			return "%s heard the call to prayer at %s." % [a, _place(world, ev.data.get("place", ""))]
		"prayed":  # 0.60: a prayer alone (0.87: at a shrine of their god, `g`; older ones at a chapel since taken down)
			var pg := String(ev.data.get("g", ""))
			return "%s prayed%s%s." % [a, (" at %s's shrine" % Gods.name_of(defs, pg)) if pg != "" else "",
					(" at " + _place(world, ev.data.get("place", ""))) if String(ev.data.get("place", "")) != "" else ""]
		"feast":  # 0.39: a feast at home (systems/comfort.gd); who[0] held it
			var others := PackedStringArray()
			for id in who.slice(1):
				others.append(_name(world, id))
			return "%s held a feast at %s%s: %s." % [a, _place(world, ev.data.get("place", "")), (" for " + _join(others)) if not others.is_empty() else "", _items(defs, ev.data.get("used", {}))]
		"gift":
			return "%s gave %s %s." % [a, _name(world, who[1]) if who.size() > 1 else "someone", _a_thing(defs, String(ev.data.get("item", "")))]
		"asked_to_teach":   # 0.99 (asked_to_teach): a villager asked one of their circle for a lesson
			var sk_l := String(defs.get_def("skills", String(ev.data.get("skill", ""))).get("label", "a skill")).to_lower()
			var t_n: String = _name(world, who[1]) if who.size() > 1 else "someone"
			var for_w: String = {"sick": ", with sick at home and no healer", "none": ", with no smith at home"}.get(String(ev.data.get("why", "")), "")
			return "%s asked %s to teach them %s%s; %s." % [a, t_n, sk_l, for_w, ("%s said yes" % t_n) if int(ev.data.get("yes", 0)) == 1 else ("%s said not now" % t_n)]
		"chatted":
			# 0.99 (chat_wears): the third of a day says they've talked enough (the next would do nothing)
			var tired := ""
			if int(ev.data.get("n", 1)) >= 3 and who.size() > 1:
				var pc_at: int = who.find(int(world.pc))
				tired = (" %s is getting a bit tired of talking to you." % _name(world, who[1 - pc_at])) if pc_at >= 0 else " They've talked enough for one day."
			return "%s and %s talked a while.%s" % [a, _name(world, who[1]) if who.size() > 1 else "someone", tired]
		"break_started":
			return "%s broke down: %s." % [a, ev.data.get("why", "")]
		"break_ended":
			return "%s came back to themselves." % a
		"cast_failed":   # 1.5 (systems/spoil.gd): the same, a spell's
			return "%s's %s failed: the ground there has been dug up." % [a, spell_label(defs, String(ev.data.get("spell", ""))).to_lower()]
		"song_failed":   # 1.5 (systems/spoil.gd): dug-out ground close by
			return "%s's Oaksinging failed: the ground there has been dug up." % a
		"sang_stump":   # 0.95: Oaksinging's basic song (systems/oaksong.gd)
			return "%s sang a stump green: a young tree grows there now." % a
		"sang_wall":   # 1.1 (thornwall, systems/oaksong.gd): a standing tree sung into a thornwall or a thorn gate
			return "%s sang %s from a standing tree." % [a, "a thorn gate" if int(ev.data.get("gate", 0)) == 1 else "a thornwall"]
		"singing_stopped":   # 1.1: singing a thornwall as they walk stopped
			return "%s stopped singing a thornwall: %s" % [a, ev.data.get("why", "")]
		"learned":
			if String(ev.data.get("how", "")) == "map":   # 0.95: the one who keeps an art on a map (Oaksong.populate)
				return "%s has always known %s, taught it long ago." % [a, defs.get_def("skills", ev.data.get("skill", "")).get("label", "a skill").to_lower()]
			return "%s learned %s from %s." % [a, defs.get_def("skills", ev.data.get("skill", "")).get("label", "a skill").to_lower(), _name(world, who[1]) if who.size() > 1 else "someone"]
		# Magic (slice 4): a spell learned carries its price for good; a cast pays at once.
		"learned_spell":
			if ev.data.get("experiment", false):  # magic2: worked out alone
				return "%s worked out %s alone." % [a, spell_phrase(defs, String(ev.data.get("spell", "")))]
			return "%s learned %s%s." % [a, spell_phrase(defs, String(ev.data.get("spell", ""))), (" from %s" % _name(world, who[1])) if who.size() > 1 else ""]
		"wrote_plan":  # 0.68: a plan written in ink (systems/calligraphy.gd); 0.69.1: or a spell scroll
			if String(ev.data.get("plan", "")).begins_with("map:"):   # 0.76
				return "%s drew a map of %s." % [a, _plan_thing(defs, ev)]
			return "%s wrote %s." % [a, _written(defs, ev)]
		"plan_ruined":  # 0.68: the writing spoiled: the paper and ink lost
			if String(ev.data.get("plan", "")).begins_with("map:"):   # 0.76
				return "%s spoiled a map as it was drawn: the paper and ink are wasted." % a
			return "%s spoiled %s as it was written: the paper and ink are wasted." % [a, _written(defs, ev)]
		"read_plan":  # 0.68: a plan read, and used up
			return "%s read %s, and used it up." % [a, _written(defs, ev)]
		"hemp_laid":  # 0.68: hemp laid in water to ret (systems/hemp.gd)
			return "%s laid %d hemp stalks in the water to ret." % [a, int(ev.data.get("n", 0))]
		"hemp_lifted":
			return "%s lifted the hemp out of the water." % a
		"tidied":  # 0.72: a pile left lying carried into a place's stores (systems/piles.gd)
			var tat := _place(world, ev.data.get("place", ""))
			if int(ev.data.get("guest", 0)) > 0:
				var tn := int(ev.data.get("n", 0))
				return "%s carried %d %s left lying into the stores at %s." % [a, tn, "thing" if tn == 1 else "things", tat]
			return "The piles lying about %s were tidied into its stores." % tat
		"hemp_rotted":
			return "Hemp left too long in the water rotted away (%d)." % int(ev.data.get("n", 0))
		"scribe_came":  # 0.68: a village's scribe (systems/calligraphy.gd populate)
			return "%s of %s took up the pen: plans written in ink." % [a, _place(world, ev.data.get("place", ""))]
		"learned_plan":  # 0.35: a building's plan (systems/plans.gd)
			var what := String(defs.get_def("structures", String(ev.data.get("plan", ""))).get("label", "building")).to_lower()
			match String(ev.data.get("how", "")):
				"taught":
					return "%s learned how a %s is built from %s." % [a, what, _name(world, who[1]) if who.size() > 1 else "someone"]
				"studied":
					return "%s worked out how a %s is built by studying one." % [a, what]
				"read", "plan":
					return "%s read a written plan for a %s." % [a, what]
			return "%s learned how a %s is built." % [a, what]
		"learned_recipe":   # 0.68: a recipe or a building's plan (systems/knowledge.gd)
			var key := String(ev.data.get("key", ""))
			var Knowledge = load("res://sim/systems/knowledge.gd")
			var thing: String = Knowledge.label(defs, key) if key != "" else "something"
			var building: bool = key.begins_with(Knowledge.STRUCTURE)
			var how_made := ("how a %s is built" % thing) if building else ("how to make %s" % Knowledge.thing_words(defs, key))
			match String(ev.data.get("how", "")):
				"taught":
					if who.size() > 1:
						return "%s learned %s from %s." % [a, how_made, _name(world, who[1])]
					return "%s was taught %s." % [a, how_made]   # (no teacher on the event: nobody to name)
				"studied":
					return "%s worked out how a %s is built by studying one." % [a, thing]
				"took_apart":
					return "%s took one apart and saw %s." % [a, how_made]
				"plan", "read":
					return "%s read a written plan: %s." % [a, how_made]
				"found":
					return "%s found a written plan: %s." % [a, how_made]
			return "%s learned %s." % [a, how_made]
		"experiment_failed":  # magic2: the learn cost, and nothing for it
			return "%s tried to work out %s alone, and failed; the price was paid all the same, for a season." % [a, spell_phrase(defs, String(ev.data.get("spell", "")))]
		"experiment_eased":  # 0.94: a failed attempt's price worn off, its attribute point back
			return "%s's price for failing to work out %s wore off: %d %s back." % [a, spell_phrase(defs, String(ev.data.get("spell", ""))), int(ev.data.get("by", 1)), String(ev.data.get("attribute", "")).capitalize()]
		"knitted":  # magic2: who[0] the one healed, who[1] the healer, who bears it a while
			var healer := _name(world, who[1]) if who.size() > 1 else "Someone"
			return "%s knitted %s's %s, and bore it for a few days." % [healer, a, injury_label(defs, String(ev.data.get("injury", ""))).to_lower()]
		"quickened":  # 0.42
			return "%s quickened a field of %s: %d days' growth at once." % [a, String(defs.get_def("crops", String(ev.data.get("crop", ""))).get("label", "crops")).to_lower(), roundi(float(ev.data.get("days", 0)))]
		"calmed":  # 0.42
			var turned: int = ev.data.get("turned", []).size()
			var held: int = ev.data.get("held", []).size()
			var soothed: int = ev.data.get("soothed", []).size()
			var bits := PackedStringArray()
			if turned > 0:
				bits.append("%s turned away" % ("one beast" if turned == 1 else "%d beasts" % turned))
			if held > 0:
				bits.append("%s held its nerve" % ("one" if held == 1 else "%d" % held))
			if soothed > 0:
				bits.append("%s soothed" % ("one animal" if soothed == 1 else "%d animals" % soothed))
			for pid in ev.data.get("eased", []):   # 0.80: someone in a break
				bits.append("%s eased" % _name(world, int(pid)))
			return "%s cast a calming%s." % [a, (": " + ", ".join(bits)) if not bits.is_empty() else ""]
		"far_sight":  # 0.42
			return "%s cast far sight and saw the land for miles about." % a
		"sympathy_eased":
			return "The %s %s bore for %s eased." % [injury_label(defs, String(ev.data.get("injury", ""))).to_lower(), a, who_words(world, ev.data.get("for", -1))]
		"cast":
			var at := ""
			var target: int = int(ev.data.get("target", -1))
			if who.size() > 1 and target != int(who[0]):
				at = (" at %s" if ev.data.get("kind", "") == "combat" else " on %s") % who_words(world, target)
			var cost: String = ""
			if ev.data.has("need"):
				var need_label: String = defs.get_def("needs", ev.data.need).get("label", "").to_lower()
				if ev.data.has("tithe"):  # 0.86: spread over the willing (sim/systems/hollow.gd)
					cost = " (given by %d of the willing)" % int(ev.data.tithe)
				elif ev.data.has("from"):  # hollow magic (slice 6): someone else paid
					cost = " (%s's %s −%d)" % [_name(world, ev.data.from), need_label, int(ev.data.get("drain", 0))]
				else:
					cost = " (%s −%d)" % [need_label, int(ev.data.get("drain", 0))]
			return "%s cast %s%s%s." % [a, spell_label(defs, String(ev.data.get("spell", ""))).to_lower(), at, cost]
		# Hollow magic (slice 6). A drained event names no caster: the victim felt only the symptom.
		"drained":
			return "%s felt suddenly %s, and didn't know why." % [a, Dark.symptom_words(defs, String(ev.data.get("need", "")))]
		"witnessed_dark":
			return "%s saw %s draw on %s's %s." % [a, _name(world, who[1]) if who.size() > 1 else "someone", _name(world, ev.data.get("victim", -1)),
					defs.get_def("needs", String(ev.data.get("need", ""))).get("label", "strength").to_lower()]
		"suspects":
			return "%s came to suspect %s: drained %d times with them near." % [a, _name(world, who[1]) if who.size() > 1 else "someone", int(ev.data.get("drains", 2))]
		"kept_word":
			return "%s kept their word to %s." % [a, _name(world, who[1]) if who.size() > 1 else "someone"]
		"obligation_broken":
			return "%s let %s down." % [a, _name(world, who[1]) if who.size() > 1 else "someone"]
		"bond_formed":
			return "%s and %s: %s." % [a, _name(world, who[1]), defs.get_def("bonds", ev.data.get("type", "")).get("label", "a bond").to_lower()]
		"tale_false":   # 0.96 (sim/systems/tales.gd): the spot of a tale seen, and nothing there
			if String(ev.data.get("what", "")) == "ore":
				return "No ore here after all: the rumour was only a tale."
			return "No sign of %s here: the rumour was only a tale." % String(ev.data.get("what", "an old ruin"))
		"herd_gone":   # 1.6 (sim/systems/herd_tales.gd): the ground a herd was told of on, seen, and no beast in sight
			var fb: String = load("res://sim/systems/livestock.gd").plural(defs, String(ev.data.get("animal", "")))
			return ("Fresh tracks: the feral %s are close by." if int(ev.data.get("near", 0)) == 1 else "No sign of the feral %s here: they've moved on.") % fb
		"tale_seen_through":   # 1.3 (social_information; sim/systems/tales.gd): a false tale, seen through as it was told
			var tw := Vector2i(int(ev.data.get("x", -1)), int(ev.data.get("y", -1)))
			var twhere: String = load("res://view/news_text.gd").way_to(world, defs, world.pc_entity(), tw)
			var tof := ("ore" if String(ev.data.get("what", "")) == "ore" else String(ev.data.get("what", "an old ruin"))) + ((", " + twhere + ",") if twhere != "" and twhere != "close by" else (" close by" if twhere == "close by" else ""))
			if who.size() > 1:
				return "What %s says of %s doesn't ring true." % [_name(world, who[1]), tof]
			return "Talk of %s doesn't ring true." % tof
		"searched_ruin":   # 0.34
			match String(ev.data.get("what", "")):
				"coin":
					return "%s found old coin in a ruin." % a
				"gear":
					return "%s found %s in a ruin, finely made." % [a, _an_item(defs, String(ev.data.get("item", "")))]
				"spell":
					return "%s found a spell in a ruin and learned it: %s." % [a, String(defs.get_def("spells", String(ev.data.get("spell", ""))).get("label", "a spell")).to_lower()]
				"scroll":   # 0.69.1: a spell in writing, found and kept
					return "%s found a scroll of %s in a ruin." % [a, String(defs.get_def("spells", String(ev.data.get("spell", ""))).get("label", "a spell")).to_lower()]
				"writing":
					if ev.data.has("spell"):   # 0.42: a site's spell, beyond them yet
						return "%s found %s written in a ruin, and couldn't yet make it out." % [a, spell_phrase(defs, String(ev.data.spell))]
					return "%s found writing in a ruin they couldn't read." % a
				"guardian":
					return "%s woke something in a ruin." % a
				"plan":   # 0.36 a written plan; 0.40 a site's own
					var site := _site(defs, ev)
					if ev.data.has("plan"):
						return "%s worked out how a %s is built, from %s." % [a, String(defs.get_def("structures", String(ev.data.plan)).get("label", "building")).to_lower(), site]
					if ev.data.has("plan_key"):   # 0.68: a plan in ink, by what it teaches
						return "%s found %s in %s." % [a, Lazy.l("res://sim/systems/calligraphy.gd").written(defs, String(ev.data.plan_key)), site]
					return "%s found %s in %s." % [a, _an_item(defs, String(ev.data.get("item", ""))), site]
				"goods":   # 0.40
					return "%s found %s in %s." % [a, defs.count_words(String(ev.data.get("item", "")), int(ev.data.get("qty", 1))), _site(defs, ev)]
				"hurt":   # 0.40
					return "%s was hurt searching %s: %s." % [a, _site(defs, ev), String(defs.get_def("injuries", String(ev.data.get("injury", ""))).get("label", "an injury")).to_lower()]
			return "%s searched a ruin and found nothing." % a
		"raised":   # 0.31+: the undead
			return "%s raised %s from the dead, bound to them." % [a, _name(world, who[1]) if who.size() > 1 else "someone"]
		"thrall_turned":
			if int(ev.data.get("dispelled", 0)) > 0:   # 0.64: its binding dispelled
				return "%s's binding was broken, and the risen thing turned on the living." % a
			return "%s, risen and masterless, turned on the living." % a
		# 0.64: unweaving, dispelling, laying to rest, auras (systems/magic.gd)
		"unwove":
			var foe := _name(world, who[1]) if who.size() > 1 else "someone"
			var sp := spell_label(defs, String(ev.data.get("spell", ""))).to_lower()
			if int(ev.data.get("took", 0)) > 0:
				return "%s unwove %s's %s as it formed." % [a, foe, sp]
			return "%s tried to unweave %s's %s, and it held." % [a, foe, sp]
		"dispelled":
			var on: int = int(ev.data.get("target", -1))
			var ended: Array = ev.data.get("ended", [])
			var whom := "themself" if who.size() < 2 else who_words(world, on)
			return "%s dispelled %s on %s." % [a, _and_words(ended) if not ended.is_empty() else "what was laid", whom]
		"laid_to_rest":
			var laid: Array = ev.data.get("laid", [])
			var held_up: Array = ev.data.get("held", [])
			if laid.is_empty():
				return "%s tried to lay the dead to rest, and %s would not go." % [a, _and_words(held_up)]
			return "%s laid %s to rest%s." % [a, _and_words(laid), (", but %s would not go" % _and_words(held_up)) if not held_up.is_empty() else ""]
		"aura_raised":
			return "%s raised %s about them." % [a, spell_label(defs, String(ev.data.get("spell", ""))).to_lower()]
		"aura_dropped":
			var sp2 := spell_label(defs, String(ev.data.get("spell", ""))).to_lower()
			match String(ev.data.get("why", "")):
				"slept":
					return "%s let %s go as they slept." % [a, sp2]
				"spent":
					return "%s was too spent to hold %s any longer." % [a, sp2]
				"dispelled":
					return "%s's %s was dispelled." % [a, sp2]
			return "%s let %s go." % [a, sp2]
		"dreaded":
			return "%s, in the dread about it, turned away." % a
		"seeking_killed":
			return "%s sought what should not be known, and it killed them." % a
		"witnessed_raising":
			return "%s saw %s raise the dead." % [a, _name(world, who[1]) if who.size() > 1 else "someone"]
		"achieved":   # 0.31+: life goals
			var gl := String(defs.get_def("goals", String(ev.data.get("goal", ""))).get("label", "their purpose")).to_lower()
			if String(ev.data.get("skill", "")) != "" and String(ev.data.get("goal", "")) == "master_craft":
				gl = "mastered %s" % String(defs.get_def("skills", String(ev.data.skill)).get("label", ev.data.skill)).to_lower()
			return "%s reached what they lived for: %s." % [a, gl]
		"omen":   # 0.76: a sign on the land (systems/omens.gd)
			return "%s saw an omen: %s." % [a, {"stag": "a white stag", "glint": "a glint on the ground", "hawk": "a hawk circling"}.get(String(ev.data.get("sign", "")), "a sign")]
		"dream":   # 0.76
			return "%s dreamt of the road ahead." % a
		"cache_found":   # 0.76: a hidden cache (systems/maps.gd)
			if int(ev.data.get("empty", 0)) != 0:
				return "%s found a hidden cache, already emptied." % a
			return "%s opened a glowing cairn and took what it held." % a
		"cache_marked":
			return "%s learned of a hidden cache from a map." % a
		"read_map":
			return "%s read a map: %d squares of land new to them." % [a, int(ev.data.get("squares", 0))]
		"tower_known":   # 1.7 (systems/cartography.gd)
			return "%s learned of new land from the maps on the watchtower at %s." % [a, _place(world, String(ev.data.get("place", "")))]
		"posted_map":   # 1.3 (systems/cartography.gd)
			return "%s posted a map on the watchtower at %s." % [a, _place(world, String(ev.data.get("place", "")))]
		"hung":   # 1.3 (systems/dyes.gd)
			return "%s hung a wall hanging at home." % a
		"goal_set":
			return "%s set their heart on: %s." % [a, String(defs.get_def("goals", String(ev.data.get("goal", ""))).get("label", "something")).to_lower()]
		"fed_stray":   # 0.31: companions
			return "%s tossed the %s some food." % [a, String(defs.get_def("animals", String(world.entities[who[1]].animal if world.entities.has(who[1]) else "dog")).get("label", "stray")).to_lower()]
		"companion":
			return "The %s follows %s now." % [String(defs.get_def("animals", String(ev.data.get("animal", "dog"))).get("label", "stray")).to_lower(), _name(world, who[1]) if who.size() > 1 else "someone"]
		"companion_left":
			return "Unfed, %s has gone off to find food, a stray again." % _beast(world, defs, ev, _who_at(ev, 0), "the")
		"taught":   # 0.31: a lesson between villagers
			if ev.data.has("key") or ev.data.has("plan"):   # 0.37: a plan; 0.68: or a recipe
				var Kn = load("res://sim/systems/knowledge.gd")
				var k := String(ev.data.get("key", ev.data.get("plan", "")))
				var b: bool = Kn.normal(k).begins_with(Kn.STRUCTURE)
				return "%s showed %s %s." % [a, _name(world, who[1]) if who.size() > 1 else "someone", ("how a %s is built" % Kn.label(defs, k)) if b else ("how to make %s" % Kn.thing_words(defs, k))]
			var what := String(ev.data.get("spell", ev.data.get("skill", "")))
			var label := String(defs.get_def("spells", what).get("label", what)) if ev.data.has("spell") else String(defs.get_def("skills", what).get("label", what))
			return "%s gave %s a lesson in %s." % [a, _name(world, who[1]) if who.size() > 1 else "someone", label.to_lower()]
		"bond_ended":
			match String(ev.data.get("why", "")):   # 0.56 (systems/settling.gd): without blame
				"faded":
					return "%s and %s were apart too long: they are no longer partners, and nobody is to blame." % [a, _name(world, who[1])]
				"parted":
					return "%s and %s let each other go: they are no longer partners, and no hard feelings." % [a, _name(world, who[1])]
			return "%s and %s are no longer %s." % [a, _name(world, who[1]), defs.get_def("bonds", ev.data.get("type", "")).get("label", "bound").to_lower()]
		"born":
			if ev.data.has("child"):   # 0.84: born at home, and raised there
				return "%s was born to %s and %s." % [String(ev.data.get("name", "A child")), a, _name(world, who[1]) if who.size() > 1 else "?"]
			return "A child was born to %s and %s; they'll be raised away and come home grown." % [a, _name(world, who[1]) if who.size() > 1 else "?"]
		"came_of_age":
			if int(ev.data.get("home", 0)) == 1:   # 0.84: grew up at home
				return "%s came of age at %d." % [a, int(ev.data.get("age", 18))]
			return "%s, raised away, came home at %d." % [a, int(ev.data.get("age", 18))]
		"joined":
			if ev.data.has("from_name"):  # the wider world (slice 7): someone who gave up on a hungry far place
				return "%s came in by %s from %s, hungry, and was taken in at %s." % [a + _folk(world, defs, who), _road(world, defs, String(ev.data.get("gate", ""))), String(ev.data.from_name), _place(world, ev.data.get("place", ""))]
			return "%s came looking for a place and was taken in at %s." % [a + _folk(world, defs, who), _place(world, ev.data.get("place", ""))]
		"partner_waits":   # 0.57: a trader calling at their partner's home waits for them
			var mate = world.entities.get(int(ev.who[1])) if ev.who.size() > 1 else null
			var days := maxf(0.5, float(int(ev.data.get("until", 0)) - int(ev.t)) / 86400.0)
			return "%s has come to %s and will wait there for %s, up to %s." % [a, _place(world, ev.data.get("place", "")), mate.name if mate != null else "them",
					("%d days" % roundi(days)) if days >= 1.5 else "a day"]
		"partner_met":
			var mate2 = world.entities.get(int(ev.who[1])) if ev.who.size() > 1 else null
			return "%s waited at %s and is glad to see %s." % [a, _place(world, ev.data.get("place", "")), mate2.name if mate2 != null else "them"]
		# The wider world (slice 7): traders from beyond the map. The names are in the data: the trader is soon gone.
		"trader_came":
			if ev.data.get("passed", false):  # the day step: the whole visit at once
				var calls := PackedStringArray()
				for d in ev.data.get("dealt", []):
					calls.append(_place(world, String(d.get("place", ""))))
				return "A trader from %s came in by %s%s and went home." % [String(ev.data.get("home", "far away")), _road(world, defs, String(ev.data.get("gate", ""))), (", dealt at " + _join(calls)) if not calls.is_empty() else ""]
			var met := int(ev.data.get("standing", 0))  # 0.30: what their place thinks of the player's village
			var heard := ""
			if met >= 30:
				heard = " %s thinks well of you: they will deal kindly." % String(ev.data.get("home", "Their place"))
			elif met >= 10:
				heard = " They have heard of you at %s." % String(ev.data.get("home", "home"))
			return "A trader from %s has come in by %s: %s.%s" % [String(ev.data.get("home", "far away")), _road(world, defs, String(ev.data.get("gate", ""))), String(ev.data.get("name", a)), heard]
		"trader_at":
			return "%s, the trader from %s, reached %s." % [a, String(ev.data.get("home", "far away")), _place(world, String(ev.data.get("place", "")))]
		"trader_dealt":
			var sold: Dictionary = ev.data.get("sold", {})
			var bought: Dictionary = ev.data.get("bought", {})
			var did := PackedStringArray()
			if not sold.is_empty():
				did.append("sold %s" % _items(defs, sold))
			if not bought.is_empty():
				did.append("bought %s" % _items(defs, bought))
			return "The trader from %s %s at %s." % [String(ev.data.get("home", "far away")), Words.and_list(did) if not did.is_empty() else "dealt", _place(world, String(ev.data.get("place", "")))]
		"trader_left":
			return "%s, the trader from %s, went home by %s." % [String(ev.data.get("name", "Someone")), String(ev.data.get("home", "far away")), _road(world, defs, String(ev.data.get("gate", "")))]
		"left":
			return "%s left %s, hungry and hopeless." % [ev.data.get("name", "Someone"), _place(world, ev.data.get("place", ""))]
		"offered":
			return "%s came over with an offer." % a
		"offer_accepted":
			return "%s took %s up on an offer." % [a, who_words(world, who[1] if who.size() > 1 else -1)]
		"offer_declined":
			if int(ev.data.get("rest", 0)) == 1:   # 0.62 (systems/offers.gd): the third time running, and they let it be
				return "%s turned down %s's offer again; they won't make it again for a while." % [a, who_words(world, who[1] if who.size() > 1 else -1)]
			return "%s turned down %s's offer." % [a, who_words(world, who[1] if who.size() > 1 else -1)]
		"offer_lapsed":
			if int(ev.data.get("passed", 0)) == 1:   # 0.72: the work was done before it was answered
				return "%s's offer to %s had passed: nothing owed." % [_cap(who_words(world, who[1] if who.size() > 1 else -1)), a]
			return "%s let %s's offer pass." % [a, who_words(world, who[1] if who.size() > 1 else -1)]
		"promise_broken":
			return "%s let %s down: a promised hand never came." % [a, who_words(world, who[1] if who.size() > 1 else -1)]
		"promise_lapsed":   # 0.63: the work promised a hand with was done by others first
			if String(ev.data.get("short", "")) != "":   # 0.99.1: the plan stuck, short of what nobody can bring
				var items := PackedStringArray()
				for it in String(ev.data.short).split(","):
					items.append(String(defs.get_def("items", it).get("label", it)).to_lower())
				var what := String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "plan")).to_lower() if String(ev.data.get("type", "")) != "" else "plan"
				return "The %s %s wanted a hand with is short of %s, and there's none to be had for now: %s's promised hand isn't owed." % [what, who_words(world, who[1] if who.size() > 1 else -1), Words.and_list(items), a]
			return "The work %s wanted a hand with was done before %s got to it: nothing owed." % [who_words(world, who[1] if who.size() > 1 else -1), a]
		"heard":  # 0.38: news someone told the player (sim/systems/news.gd)
			var NT = load("res://view/news_text.gd")
			return "%s: %s" % [_name(world, who[1]) if who.size() > 1 else "Word", NT.words(world, defs, ev.data, world.entities.get(int(who[0])) if not who.is_empty() else null)]
		"went_to_see":  # 1.6 (sim/systems/company.gd): a call on somebody who lives elsewhere
			var gave: Dictionary = ev.data.get("brought", {})
			return "%s went to see %s%s." % [a, _name(world, who[1]) if who.size() > 1 else "a friend", "" if gave.is_empty() else ", and brought %s" % _items(defs, gave)]
		"sought_teacher":  # 0.41: someone out to learn a spell, talking with the caster
			return "%s went to see %s, hoping to learn a spell." % [a, _name(world, who[1]) if who.size() > 1 else "a caster"]
		"stance_changed":  # 0.41: someone fights differently now (asked by who[1])
			return "%s will fight %s, %s%s." % [a, String(defs.get_def("intents", String(ev.data.get("intent", ""))).get("label", "")).to_lower(),
					String(defs.get_def("methods", String(ev.data.get("method", ""))).get("label", "")).to_lower(), (" at %s's asking" % _name(world, who[1])) if who.size() > 1 else ""]
		"too_spent":  # 0.40: the Magic stance stops short of a deadly stage
			return "%s is too spent to cast %s again and fights on with what's in hand." % [a, String(defs.get_def("spells", String(ev.data.get("spell", ""))).get("label", "the spell")).to_lower()]
		"healer_thanked":  # 0.40: the travelling healer (who[0] the patient, who[1] the healer)
			var g: Dictionary = ev.data.get("gift", {})
			return "%s thanked %s for the treatment%s." % [a, _name(world, who[1]) if who.size() > 1 else "the healer", "" if g.is_empty() else ", and %s's household gave %s" % [a, _items(defs, g)]]
		"asked_news":
			return "%s asked %s what's new%s." % [_name(world, who[0]), _name(world, who[1]), "" if int(ev.data.get("told", 0)) > 0 else ": nothing you hadn't heard"]
		"rumour":  # (before 0.38: word reached the player as a message of its own)
			if ev.data.has("far"):  # the wider world (slice 7): word a traveller brought from beyond the map
				return "Word from %s, beyond %s: %s." % [String(ev.data.get("place", "far away")), _road(world, defs, String(ev.data.get("gate", ""))), far_word(defs, String(ev.data.get("what", "")))]
			if ev.data.get("what", "") == "prices":  # trade (slice 5): dear food before an empty store
				return "Word from %s: food is dear there; the store is running low." % _place(world, ev.data.get("place", ""))
			return "Word from %s: the store is nearly empty." % _place(world, ev.data.get("place", ""))
		"traded":  # trade (slice 5): who[0] offered, who[1] accepted
			var b := _name(world, who[1]) if who.size() > 1 else "someone"
			var gave: Dictionary = ev.data.get("give", {})
			var got: Dictionary = ev.data.get("take", {})
			if got.is_empty():
				return "%s gave %s %s." % [a, b, _items(defs, gave)]
			if gave.is_empty():
				return "%s was given %s by %s." % [a, _items(defs, got), b]
			return "%s traded %s to %s for %s." % [a, _items(defs, gave), b, _items(defs, got)]
		"raid_set_out":
			if bool(ev.data.get("bold", false)):   # 0.39: a band (the storyteller's, or a big hungry one) going in together
				var when := " in the night" if Clock.daylight(int(ev.t), defs.config.calendar) <= 0.0 else ""   # 0.67: most bands strike by day
				return "%s set out%s with the band for %s." % [a, when, _place(world, ev.data.get("target", ""))]
			return "%s set out hungry in the night for %s." % [a, _place(world, ev.data.get("target", ""))]
		"raiders_near":   # 0.79: raiders for home come into sight, told once a raid (Raids.came_in)
			return raiders_near(world, ev)
		"raided":
			if String(ev.data.get("nm", "")) != "":   # 0.50: a band only told of (story.gd), or one long gone
				return "%s, %d strong, raided the stores at %s and took %s." % [_cap(String(ev.data.nm)), int(ev.data.get("band", 2)), _place(world, ev.data.get("from", "")), _items(defs, ev.data.get("taken", {}))]
			if bool(ev.data.get("grudge", false)):   # 0.50: a grudge acted on (grudges.gd)
				return "%s of %s went after a grudge at %s and took %s." % [a, _place(world, ev.data.get("place", "")), _place(world, ev.data.get("from", "")), _items(defs, ev.data.get("taken", {}))]
			if int(ev.data.get("band", 0)) > 1:  # a band's raid (slice 6): the leader's name stands for all of them
				return "%s, %d strong, raided the store at %s and took %s." % [_cap(_place(world, ev.data.get("place", ""))), int(ev.data.band), _place(world, ev.data.get("from", "")), _items(defs, ev.data.get("taken", {}))]
			return "%s of %s raided the store at %s and took %s." % [a, _place(world, ev.data.get("place", "")), _place(world, ev.data.get("from", "")), _items(defs, ev.data.get("taken", {}))]
		"went_to_heal":   # 1.7 (sim/systems/cure.gd)
			if String(ev.data.get("why", "")) == "owes":
				return "%s set out for %s to pay %s what was owed for healing." % [a, _place(world, ev.data.get("place", "")), _name(world, who[1])]
			return "%s set out for %s, to be %s by %s." % [a, _place(world, ev.data.get("place", "")), "knitted" if String(ev.data.get("why", "")) == "set" else "treated", _name(world, who[1])]
		"came_to_heal":
			return "%s came to %s %s." % [a, _place(world, ev.data.get("place", "")), "to pay what was owed for healing" if String(ev.data.get("why", "")) == "owes" else "to be healed"]
		"healed_visitor":
			return "%s healed %s, who had come to %s for it%s." % [_cap(_name(world, who[1])), a, _place(world, ev.data.get("place", "")), " and owes for it" if int(ev.data.get("owes", 0)) > 0 else ""]
		"went_home_well":
			return "%s left %s for home, well again." % [a, _place(world, ev.data.get("place", ""))]
		"healer_wanted_pay":
			return "%s had nothing to pay with, and %s wouldn't treat them." % [a, _name(world, who[1])]
		"healer_paid":
			return "%s paid %s what was owed for healing: %s." % [a, _name(world, who[1]), _items(defs, ev.data.get("items", {}))]
		"healer_unpaid":
			return "%s never paid %s for healing them." % [_cap(_name(world, who[1])), a]
		"hired_guards":   # 1.6 (sim/systems/escort.gd)
			var hired := []
			for i in range(1, who.size()):
				hired.append(_name(world, who[i]))
			var soon := ""
			if int(ev.data.get("h", 0)) > 0:   # 1.7 (guard_when_here)
				soon = " They'll be here in about %s." % ("an hour" if int(ev.data.h) == 1 else "%d hours" % int(ev.data.h))
			return "%s hired %s of %s to guard a load to %s.%s" % [_cap(_place(world, ev.data.get("from", ""))), _and_words(hired), _place(world, ev.data.get("place", "")), _place(world, ev.data.get("to", "")), soon]
		"guard_paid":
			if int(ev.data.get("half", 0)) == 1:
				return "%s gave %s %s, half the pay for guarding a load to %s." % [_cap(_name(world, who[1])), a, _items(defs, ev.data.get("items", {})), _place(world, ev.data.get("to", ""))]
			return "%s got the load home, and paid %s the rest: %s." % [_cap(_name(world, who[1])), a, _items(defs, ev.data.get("items", {}))]
		"guard_left":
			return "%s %s." % [_cap(a), ("left %s's load on the road" if int(ev.data.get("came", 0)) == 1 else "never came, and %s's load went without a guard") % _name(world, who[1])]
		"guards_paid_kind":   # 1.7
			return "%s had no %s left to pay %s, and gave %s instead." % [_cap(_place(world, ev.data.get("place", ""))), _and_words(ev.data.get("gone", {}).keys().map(func(i): return String(defs.get_def("items", String(i)).label).to_lower())), a, _items(defs, ev.data.get("items", {}))]
		"guards_unpaid":
			return "%s couldn't pay %s the rest of what was promised for guarding a load: %s." % [_cap(_place(world, ev.data.get("place", ""))), a, _items(defs, ev.data.get("items", {}))]
		"waylaid":   # 1.6 (sim/systems/waylay.gd)
			var b := _name(world, who[1]) if who.size() > 1 else "someone"
			var got := _haul(defs, ev.data)
			var band := String(ev.data.get("nm", "A band"))
			var at := _place(world, ev.data.get("near", ""))
			if bool(ev.data.get("dead", 0)):
				return "%s stopped %s on the road near %s. %s fought and was killed." % [_cap(band), b, at, b]
			if got == "":
				return "%s stopped %s on the road near %s. %s %s with everything." % [_cap(band), b, at, b, "outran them, and got away" if String(ev.data.get("how", "")) == "ran" else "fought them off, and went on"]
			return "%s robbed %s on the road near %s and took %s." % [_cap(band), b, at, got]
		# Groups and leaders (slice 6). A group is an entity: its name is in the data too, for when it's long gone.
		"far_band":  # 0.19: hunger drove several out of a far place together
			if String(ev.data.get("why", "")) == "greed":   # 1.5 (sim/systems/outlaws.gd)
				return "%d people from %s have come onto the land by %s together, armed: they've heard there are riches here." % [int(ev.data.get("count", who.size())), String(ev.data.get("from_name", "far away")), _road(world, defs, String(ev.data.get("gate", "")))]
			return "%d people from %s have come onto the land by %s together: hunger drove them out." % [int(ev.data.get("count", who.size())), String(ev.data.get("from_name", "far away")), _road(world, defs, String(ev.data.get("gate", "")))]
		"band_formed":
			if bool(ev.data.get("story", false)):   # 0.39: the storyteller's band (sim/systems/story.gd)
				return story_band(world, ev)
			var rest := PackedStringArray()
			for i in range(1, who.size()):
				rest.append(_name(world, who[i]))
			return "%s banded together%s under %s: %s." % [_cap(_group(world, ev.data)), (" with " + _join(rest)) if not rest.is_empty() else "", a, "hungry and homeless, they camp in the wild"]
		"founded_group":   # (0.79: companies are gone; older logs still have their founding)
			return "%s founded %s." % [a, _group(world, ev.data)]
		"joined_group":
			return "%s joined %s." % [a, _group(world, ev.data)]
		# 0.67: bands for a trip (sim/systems/trip.gd)
		"trip_set":
			if String(ev.data.get("k", "")) == "seek":   # 0.96: a teacher sought (sim/systems/seek.gd)
				return "%s set out to gather a band to seek a teacher of %s, %s first." % [a, _skill(defs, String(ev.data.get("to", ""))), _place_or(world, ev.data.get("nm", ""))]
			if String(ev.data.get("k", "")) == "prospect":   # 0.96: an ore tale looked into (sim/systems/prospect.gd)
				return "%s set out to gather a band to look for the ore told of %s." % [a, String(ev.data.get("nm", "out in the wilds"))]
			if String(ev.data.get("k", "")) == "settle":   # 1.7 (sim/systems/settlers.gd)
				return "%s set out to gather a band to found a village on new land." % a
			return "%s set out to gather a band for %s: %s." % [a, _trip_kind(ev.data), String(ev.data.get("nm", "somewhere"))]
		"trip_asked":
			var asked := _name(world, who[1]) if who.size() > 1 else "someone"
			return ("%s asked %s to come on %s: yes (%s)." if int(ev.data.get("yes", 0)) == 1 else "%s asked %s to come on %s: no (%s).") \
					% [a, asked, _trip_kind(ev.data), String(ev.data.get("why", ""))]
		"trip_out":
			var n := int(ev.data.get("n", 0))
			if String(ev.data.get("k", "")) == "defend":   # 0.69: sent to stand with a pact partner
				return "%s set out%s to stand with %s." % [a, (" with %d" % n) if n > 0 else "", String(ev.data.get("nm", "them"))]
			if String(ev.data.get("k", "")) == "seek":   # 0.96: "Brackenford sent Hale to learn medicine"
				var skw := _skill(defs, String(ev.data.get("to", "")))
				var lead = world.entities.get(int(who[0])) if not who.is_empty() else null
				if lead != null and int(lead.id) != world.pc and String(ev.data.get("place", "")) != "":
					return "%s sent %s to learn %s, at %s first%s." % [_cap(_place(world, String(ev.data.place))), a, skw, _place_or(world, ev.data.get("nm", "")), (", with %d" % n) if n > 0 else ""]
				return "%s set out to learn %s, at %s first%s." % [a, skw, _place_or(world, ev.data.get("nm", "")), (" with %d" % n) if n > 0 else ", alone"]
			if String(ev.data.get("k", "")) == "prospect":   # 0.96: "Brackenford sent Hale to look for the ore told of near Ashby"
				var prl = world.entities.get(int(who[0])) if not who.is_empty() else null
				if prl != null and int(prl.id) != world.pc and String(ev.data.get("place", "")) != "":
					return "%s sent %s to look for the ore told of %s." % [_cap(_place(world, String(ev.data.place))), a, String(ev.data.get("nm", "out in the wilds"))]
				return "%s set out to look for the ore told of %s%s." % [a, String(ev.data.get("nm", "out in the wilds")), (", with %d" % n) if n > 0 else ", alone"]
			if String(ev.data.get("k", "")) == "settle":
				return "%s set out to found a village on new land%s." % [a, (", with %d" % n) if n > 0 else ", alone"]
			return "%s set out on %s to %s%s." % [a, _trip_kind(ev.data), String(ev.data.get("nm", "somewhere")), (" with %d" % n) if n > 0 else ", alone"]
		"trip_there":
			if String(ev.data.get("k", "")) == "seek":   # 0.96: at a teacher's village
				return "%s's band reached %s: %s teaches %s there." % [a, _place_or(world, ev.data.get("nm", "")), _name(world, int(ev.data.get("tch", -1))), _skill(defs, String(ev.data.get("sk", "")))]
			if String(ev.data.get("k", "")) == "trade":   # 1.7 (caravan_waits_for_you)
				return "%s's caravan reached %s. Trade as you like: whoever carries for you trades as you leave." % [a, _place_or(world, ev.data.get("nm", ""))]
			return "%s's band reached %s." % [a, String(ev.data.get("nm", "the place"))]
		"band_order":   # 0.79: band orders (sim/systems/orders.gd)
			return "%s told the band: %s." % [a, String(ORDER_SAID.get(String(ev.data.get("o", "")), "follow me"))]
		"camp_roused":
			var n_r := int(ev.data.get("n", 0))
			return "%s, on watch, saw something coming and roused the camp%s." % [a, (" (%d woken)" % n_r) if n_r > 0 else ""]
		"camp_broken":
			return "%s's band broke camp and went on." % a
		"trip_left":
			return "%s left %s: %s." % [a, _group(world, ev.data), String(ev.data.get("why", ""))]
		"seek_on":   # 0.96: a seeking band asked at a village with no teacher (sim/systems/seek.gd)
			if String(ev.data.get("how", "")) == "sent":
				return "%s's band went on to %s: %s's people sent them on." % [a, _place_or(world, ev.data.get("nm", "")), _place(world, String(ev.data.get("from", "")))]
			return "Nobody at %s knew of a teacher of %s: %s's band went on to %s." % [_place(world, String(ev.data.get("from", ""))), _skill(defs, String(ev.data.get("sk", ""))), a, _place_or(world, ev.data.get("nm", ""))]
		"seek_far":   # 0.96: a far village's seeker, settled by the numbers
			return "%s sent %s to learn %s." % [_cap(_place(world, String(ev.data.get("place", "")))), a, _skill(defs, String(ev.data.get("sk", "")))]
		"trip_over":
			var lost := int(ev.data.get("lost", 0))
			if String(ev.data.get("k", "")) == "prospect" and String(ev.data.get("outcome", "")) in ["found", "nothing"]:   # 0.96 (sim/systems/prospect.gd)
				return prospect_words(world, defs, ev.data, a, int(who[0]) if not who.is_empty() else -1)
			if String(ev.data.get("outcome", "")) == "nothing" and String(ev.data.get("k", "")) in ["explore", "patrol"]:   # 1.7 (explore_rumours): a ruin only told of
				return "%s's band found no %s there%s: the tale was only a tale." % [a, String(ev.data.get("nm", "ruin")), (" (%d lost)" % lost) if lost > 0 else ""]
			if String(ev.data.get("k", "")) == "seek":   # 0.96
				return "%s's search for a teacher of %s is over%s: %s%s." % [a, _skill(defs, String(ev.data.get("sk", ""))),
						(" at " + _place_or(world, ev.data.get("nm", ""))) if String(ev.data.get("nm", "")) != "" else "", trip_outcome_words(String(ev.data.get("outcome", "")), "seek"),
						(" (%d lost)" % lost) if lost > 0 else ""]
			if String(ev.data.get("outcome", "")) in ["searched", "explored_far"]:   # 0.92: what an exploring band found
				var found: Dictionary = (ev.data.get("got", {}) as Dictionary).duplicate()
				var hurt := int(found.get("hurt", 0))
				found.erase("hurt")
				return "%s's exploring trip to %s is over: %s, found %s%s%s." % [a, String(ev.data.get("nm", "somewhere")), trip_outcome_words(String(ev.data.outcome), "explore"),
						_items_or(defs, found), (", %d hurt" % hurt) if hurt > 0 else "", (" (%d lost)" % lost) if lost > 0 else ""]
			if String(ev.data.get("outcome", "")) == "arrived":   # 1.3.2 (caravan_alone): with no carriers, there is nobody but them to trade
				return "%s's caravan has reached %s." % [a, _place_or(world, ev.data.get("nm", ""))]
			if String(ev.data.get("k", "")) == "settle":   # 1.7
				return "%s's search for new land is over: %s%s." % [a, trip_outcome_words(String(ev.data.get("outcome", ""))), (" (%d lost)" % lost) if lost > 0 else ""]
			return "%s's %s to %s is over: %s%s." % [a, _trip_kind(ev.data).trim_prefix("a ").trim_prefix("an "), String(ev.data.get("nm", "somewhere")), trip_outcome_words(String(ev.data.get("outcome", "")), String(ev.data.get("k", ""))),
					(" (%d lost)" % lost) if lost > 0 else ""]
		"trip_on":   # 1.2 (sim/systems/trip_end.gd): the player chose to stay on or go on
			if String(ev.data.get("how", "")) == "on":
				return "%s's band went on to %s." % [a, String(ev.data.get("nm", "somewhere"))]
			if String(ev.data.get("how", "")) == "home":   # 1.7
				return "%s's caravan turned for home." % a
			return "%s's band stayed on at %s." % [a, String(ev.data.get("nm", "the place"))]
		"stand_in":
			return "%s minds %s for %s." % [a, _place(world, ev.data.get("place", "")), _name(world, who[1]) if who.size() > 1 else "the head"]
		"stand_in_over":
			return "%s hands %s back to %s." % [a, _place(world, ev.data.get("place", "")), _name(world, who[1]) if who.size() > 1 else "the head"]
		"caravan_dealt":
			return "%s's caravan traded at %s: sold %s; bought %s." % [a, String(ev.data.get("nm", "")), _items_or(defs, ev.data.get("sold", {})), _items_or(defs, ev.data.get("bought", {}))]
		"caravan_abroad":
			if String(ev.data.get("k", "")) == "explore":   # 0.92: an exploring band (sim/systems/explore_trip.gd)
				return "%s took the band on through the gate to explore %s." % [a, String(ev.data.get("nm", "a far land"))]
			return "%s took the caravan on through the gate to %s." % [a, String(ev.data.get("nm", "a far place"))]
		"caravan_back":
			if String(ev.data.get("k", "")) == "explore":   # 0.92
				var got: Dictionary = (ev.data.get("got", {}) as Dictionary).duplicate()
				got.erase("hurt")
				return "%s came back through the gate from exploring %s: %d %s, %d people; found %s." % [a, String(ev.data.get("nm", "a far land")),
						int(ev.data.get("villages", 0)), "village" if int(ev.data.get("villages", 0)) == 1 else "villages", int(ev.data.get("people", 0)), _items_or(defs, got)]
			return "%s came back through the gate from %s: sold %s; bought %s." % [a, String(ev.data.get("nm", "a far place")), _items_or(defs, ev.data.get("sold", {})), _items_or(defs, ev.data.get("bought", {}))]
		"left_group":
			return "%s left %s." % [a, _group(world, ev.data)]
		"took_road":   # 1.5 (systems/outlaws.gd)
			return ("%s left %s for the road, wanting what others have." if String(ev.data.get("why", "")) == "greed" else "%s, sent out of %s, took to the road with a band.") % [a, _place(world, ev.data.get("place", ""))]
		"resents":
			return "People in %s grumble that %s has plenty and shares none of it." % [_place(world, ev.data.get("place", "")), _place(world, ev.data.get("of", ""))]
		"took_refuge":   # 0.63: a lean band's hungriest taken in by a village
			if String(ev.data.get("name", "")) == "":   # a lone wanderer
				return "%s, starving and alone, was taken in at %s." % [a, _place(world, ev.data.get("place", ""))]
			return "%s left %s, starving, and was taken in at %s." % [a, _group(world, ev.data), _place(world, ev.data.get("place", ""))]
		"expelled":
			return "%s expelled %s from %s." % [a, _name(world, who[1]) if who.size() > 1 else "someone", _group(world, ev.data)]
		"overthrown":
			return "%s was overthrown as leader of %s by %s." % [a, _group(world, ev.data), _name(world, who[1]) if who.size() > 1 else "someone"]
		"new_leader":
			return "%s became leader of %s%s." % [a, _group(world, ev.data), (" after %s" % _name(world, who[1])) if who.size() > 1 and int(who[1]) >= 0 else ""]
		"summoned":   # (0.79: a company leader's summons; older logs only)
			return "%s summoned %s." % [a, _name(world, who[1]) if who.size() > 1 else "someone"]
		# 0.79 Here Be Dragons (sim/systems/atlas.gd): going between the lands of the world
		"crossed":
			var n := int(ev.data.get("n", 1)) - 1
			return "%s went on %s into %s%s." % [a, String(ev.data.get("dir", "")), _land(world, String(ev.data.get("to", ""))), (" with %d more" % n) if n > 0 else ""]
		"arrived_from":
			return "%s came in from %s, out of %s." % [a, _from_dir(String(ev.data.get("dir", ""))), _land(world, String(ev.data.get("from", "")))]
		"caught_up":
			var d := int(ev.data.get("days", 0))
			return "%d day%s went by here." % [d, "" if d == 1 else "s"] if d > 0 else "Life went on here."
		"sent_home":
			var n := int(ev.data.get("n", 1))
			return "%s sent %s back home to %s." % [a, "one of the band" if n == 1 else "%d of the band" % n, _land(world, String(ev.data.get("to", "")))]
		"went_home_away":   # 0.83.3 (sim/systems/atlas.gd cross_home): over the land's edge, home to another land
			return "%s went on home over the edge of the land, to %s." % [a, _land(world, String(ev.data.get("to", "")))]
		"came_home":
			return "%s came home from %s." % [_and_words(who.map(func(i): return _name(world, i))), _land(world, String(ev.data.get("from", "")))]
		"left_home":
			if int(ev.data.get("band", 0)) == 1:   # 0.92: for the permanent band's camp
				return "%s left %s for the band's camp." % [a, _place(world, ev.data.get("place", ""))]
			return "%s left home to wander." % a
		# 0.92: the permanent band (sim/systems/camp_band.gd)
		"band_permanent":
			return "%s made the band permanent: %s, %d strong, camps in the wild now." % [a, String(ev.data.get("name", "the band")), int(ev.data.get("n", 1))]
		"band_kin":
			var kin_of := _name(world, who[1]) if who.size() > 1 else "them"
			if int(ev.data.get("yes", 0)) == 1:
				return "%s came along with %s to the band's camp." % [a, kin_of]
			return "%s stayed home when %s left for the band: %s." % [a, kin_of, String(ev.data.get("why", ""))]
		"band_asked":
			var asked_b := _name(world, who[1]) if who.size() > 1 else "someone"
			return ("%s asked %s to join %s: yes (%s)." if int(ev.data.get("yes", 0)) == 1 else "%s asked %s to join %s: no (%s).") % [a, asked_b, String(ev.data.get("name", "the band")), String(ev.data.get("why", ""))]
		"band_grumbled":
			return "%s grumbled at %s: %s." % [_cap(String(ev.data.get("name", "the band"))), a, "the land here is bare" if String(ev.data.get("why", "")) == "bare" else "they're going hungry"]
		"band_challenged":
			var won_b: bool = bool(ev.data.get("won", false))
			return "%s challenged %s for the lead of %s and %s (%d for, %d against)." % [a, _name(world, who[1]) if who.size() > 1 else "the leader", String(ev.data.get("name", "the band")),
					"won" if won_b else "lost", int(ev.data.get("for", 0)), int(ev.data.get("against", 0))]
		"band_joined":
			return "%s gave up the road and joined %s." % [_cap(String(ev.data.get("band", "the band"))), _place(world, ev.data.get("place", ""))]
		"patrol_sent":
			return "%s led a patrol out of %s at %s's camp." % [a, _place(world, ev.data.get("place", "")), String(ev.data.get("name", "a band"))]
		"disbanded":
			if String(ev.data.get("why", "")) == "settled":   # 0.85: into a village of their own (band_settled tells it)
				return "%s broke camp for good: they've settled." % _cap(_group(world, ev.data))
			return "%s broke up%s." % [_cap(_group(world, ev.data)), (": " + String(ev.data.why)) if ev.data.get("why", "") != "" else ""]
		"camp_moved":
			return "%s moved camp." % _cap(_group(world, ev.data))
		"band_settled":   # 0.85: a band camped in the wilds founded a village (sim/systems/strikeout.gd)
			return "%s gave up the road and settled where they camped: the village of %s." % [_cap(String(ev.data.get("band", "a band"))), String(ev.data.get("name", ""))]
		# 0.77: bands grow teeth (sim/systems/bands.gd)
		"band_demand":
			var bn := String(ev.data.get("name", "the band"))
			if String(ev.data.get("choice", "")) == "paid":
				return "%s paid %s %s to be let be at %s." % [a, bn, _items(defs, ev.data.get("items", {})), _place(world, ev.data.get("place", ""))]
			return "%s refused %s's demand at %s." % [a, bn, _place(world, ev.data.get("place", ""))]
		"band_recruited":
			return "%s left %s to join %s." % [a, _place(world, ev.data.get("place", "")), String(ev.data.get("name", "a band"))]
		"band_scattered":
			return "%s left %s after it was beaten." % [a, String(ev.data.get("name", "the band"))]
		"band_split":
			return "%s broke away from %s with %d others: %s." % [a, String(ev.data.get("name", "the band")), int(ev.data.get("n", 2)) - 1, String(ev.data.get("new", "a new band"))]
		"band_bought":
			return "%s bought %s from the traders beyond the map." % [_cap(String(ev.data.get("name", "the band"))), _items(defs, ev.data.get("items", {}))]
		"band_stays":
			return "%s did not leave after their business at %s: they made camp in the wild." % [_cap(String(ev.data.get("name", "the band"))), _place(world, ev.data.get("place", ""))]
		# 0.39: the storyteller and petitions (sim/systems/story.gd, petitions.gd)
		"story":
			return "The storyteller turned a page."
		"petitioned":
			return petition_arrived(world, ev)
		"petition_answered":
			return "%s answered a petition." % a
		"petition_lapsed":
			return "%s let %s's petition go unanswered: that is an answer too." % [a, String(ev.data.get("nm", "someone"))]
		"petition_passed":   # 0.72 (systems/asks.gd `stale`): the need behind an ask passed before it was answered
			if String(ev.data.get("kind", "")) == "round":   # 0.88 (systems/rounds.gd): home no longer lacks it
				return "%s no longer asks to go trading: %s" % [String(ev.data.get("nm", "Someone")), String(ev.data.get("why", "it isn't wanted now.")).to_lower()]
			return "%s no longer needs %s's help: %s Nothing owed either way." % [String(ev.data.get("nm", "Someone")), a, String(ev.data.get("why", "it has passed."))]
		# 0.50: asking for help (sim/systems/asks.gd)
		"asked_help":
			var hk := String(ev.data.get("k", ""))
			var with_w: String = {"sick": " with someone sick", "hurt": " with someone hurt", "wounded": " with someone wounded", "hungry": " with someone hungry", "thirsty": " with someone thirsty", "short_food": " with food"}.get(hk, "")
			return "%s asked %s for help%s: %s." % [a, _name(world, who[1]) if who.size() > 1 else "someone", with_w, "yes" if int(ev.data.get("yes", 0)) == 1 else "no"]
		"help_answered":
			var ch := String(ev.data.get("choice", ""))
			var to := _name(world, who[1]) if who.size() > 1 and int(who[1]) >= 0 else "them"
			if ch == "go":
				return "%s told %s they'd come." % [a, to]
			if ch in ["give", "little"]:
				return "%s sent %s food: %s." % [a, to, _items(defs, ev.data.get("items", {}))]
			if ch == "take":
				return "%s's household took the orphan in." % a
			if ch.begins_with("send:"):
				return "%s sent a remedy back with %s." % [a, to]
			if ch == "passed":   # 0.72: the ask had passed by the time it was answered
				return "%s's ask of %s had passed: nothing owed either way." % [to, a]
			return ("%s gave %s no answer." if ch == "lapse" else "%s told %s no.") % [a, to]
		"pledge_kept":
			if ev.data.has("svc"):   # 0.59: a service kept (sim/systems/services.gd)
				var gift: Dictionary = ev.data.get("gift", {})
				return "%s kept their word to %s as %s.%s" % [a, _cap(_place(world, String(ev.data.get("place", "")))), String(ev.data.svc), (" They pressed %s on %s." % [_items(defs, gift), a]) if not gift.is_empty() else ""]
			return "%s kept their word to %s." % [a, _name(world, who[1]) if who.size() > 1 and int(who[1]) >= 0 else "them"]
		"pledge_broken":
			if ev.data.has("svc"):
				return "%s offered %s their help as %s, and didn't keep their word: %s won't forget it." % [a, _cap(_place(world, String(ev.data.get("place", "")))), String(ev.data.svc), _name(world, who[1]) if who.size() > 1 and int(who[1]) >= 0 else "they"]
			return "%s said they'd come, and didn't: %s won't forget it." % [a, _name(world, who[1]) if who.size() > 1 and int(who[1]) >= 0 else "they"]
		"service_agreed":   # 0.59 (sim/systems/services.gd)
			return "%s offered %s their services as %s, and %s took them up on it." % [a, _cap(_place(world, String(ev.data.get("place", "")))), String(ev.data.get("kind", "help")), _name(world, who[1]) if who.size() > 1 else "they"]
		"service_handed":
			return "%s handed %s over to %s, as promised." % [a, _items(defs, ev.data.get("items", {})), _name(world, who[1]) if who.size() > 1 else "them"]
		"service_paid":
			return "%s pressed %s on %s for the help." % [_cap(_place(world, String(ev.data.get("place", "")))), _items(defs, ev.data.get("items", {})), a]
		"served":
			return "%s served %s as %s." % [a, _cap(_place(world, String(ev.data.get("place", "")))), {"healer": "a healer", "hunter": "a hunter", "builder": "a builder", "smith": "a smith", "caster": "a caster"}.get(String(ev.data.get("kind", "")), "a helper")]
		"pledge_released":
			return "%s came through before %s got there." % [_name(world, ev.data.get("for", -1)), a]
		"let_down_died":
			return "%s died after %s let them down: %s remembers." % [_name(world, who[1]) if who.size() > 1 else "Someone", a, _cap(_place(world, String(ev.data.get("place", ""))))]
		"let_down_lost":
			return "%s, short of food and turned away by %s, has lost one of its own: it remembers." % [_cap(_place(world, String(ev.data.get("place", "")))), a]
		"mediated":
			return ("%s settled the quarrel between %s and %s." if int(ev.data.get("yes", 0)) == 1 else "%s wouldn't step into the quarrel between %s and %s.") % [a, _name(world, who[1]) if who.size() > 1 else "someone", _name(world, who[2]) if who.size() > 2 else "someone"]
		"orphans":   # 0.84 (sim/systems/children.gd): an emptied village's children
			var kids: Array = ev.data.get("children", [])
			var nms := _join(PackedStringArray(kids.map(func(x): return String(x))))
			var was := "was" if kids.size() == 1 else "were"
			if int(ev.data.get("far", 0)) == 1:
				return "%s, left alone at %s, %s taken in by kin beyond the hills." % [nms, _place(world, String(ev.data.get("from", ""))), was]
			return "%s, left alone at %s, %s taken in at %s, %s's household." % [nms, _place(world, String(ev.data.get("from", ""))), was, _place(world, String(ev.data.get("place", ""))), a]
		"fostered":
			return ("%s's household took in %s, an orphan." if int(ev.data.get("yes", 0)) == 1 else "%s's household couldn't take in %s.") % [a, String(ev.data.get("child", "a child"))]
		"sent_food":
			return "%s sent food to %s: %s." % [a, _place(world, String(ev.data.get("to", ""))), _items(defs, ev.data.get("items", {}))]
		"paid_off":
			var to := _name(world, who[1]) if who.size() > 1 and int(who[1]) >= 0 else "the band"
			return "%s paid %s off with %s." % [a, to, _items(defs, ev.data.get("items", {}))]
		"demand_refused":
			return ("%s gave the band no answer: an implicit refusal. The village will post a watch." if bool(ev.data.get("lapsed", false)) else "%s refused the band's demand: the village will post a watch.") % a
		"handed_over":
			return "%s handed %s over to those hunting them." % [a, _name(world, who[1]) if who.size() > 1 else "someone"]
		"chased_off":   # 0.58 (Raids._chase_off): a beaten raider still hanging about
			return "%s chased %s off from %s." % [a, _name(world, who[1]) if who.size() > 1 else "a raider", _place(world, ev.data.get("place", ""))]
		# 0.50: trouble that keeps pace, and grudges (sim/systems/trouble.gd, grudges.gd)
		"clash":
			var at := _place(world, ev.data.get("place", ""))
			var by := String(ev.data.get("by", "")) if String(ev.data.get("by", "")) != "" else "raiders"
			var cost := PackedStringArray()
			if int(ev.data.get("def_dead", 0)) > 0:
				cost.append("%d of %s's dead" % [int(ev.data.def_dead), at])
			if int(ev.data.get("def_hurt", 0)) > 0:
				cost.append("%d hurt" % int(ev.data.def_hurt))
			if int(ev.data.get("raid_dead", 0)) > 0:
				cost.append("%d of theirs left on the ground" % int(ev.data.raid_dead))
			var help := (" with %d come from the neighbours" % int(ev.data.help)) if int(ev.data.get("help", 0)) > 0 else ""
			return "%s came for the stores at %s, %d of them against %d%s: %s%s." % [_cap(by), at, int(ev.data.get("raiders", 0)), int(ev.data.get("defenders", 0)), help,
					"they were driven off" if bool(ev.data.get("held", false)) else "they broke through", (" (" + ", ".join(cost) + ")") if not cost.is_empty() else ""]
		"sally":   # 0.66 (sim/systems/sally.gd): out against a band whose demand was refused
			var with := (" with %d of %s" % [int(ev.data.get("n", 0)), _place(world, ev.data.get("place", ""))]) if int(ev.data.get("n", 0)) > 0 else " alone"
			return "%s went out%s against %s." % [a, with, _band_words(ev)]
		"sally_invite":   # 0.98: a housemate's sally asks the player along
			return "%s asked %s to come out against %s." % [a, _name(world, who[1]) if who.size() > 1 else "someone", _band_words(ev)]
		"sally_joined":
			return "%s went out with %s." % [a, _name(world, who[1]) if who.size() > 1 else "them"]
		"sally_over":
			var band := _band_words(ev)
			var cost := PackedStringArray()
			if int(ev.data.get("dead", 0)) > 0:
				cost.append("%d of theirs dead" % int(ev.data.dead))
			if int(ev.data.get("lost", 0)) > 0:
				cost.append("%d of ours" % int(ev.data.lost))
			var tail := (", " + _join(cost)) if not cost.is_empty() else ""
			match String(ev.data.get("outcome", "")):
				"beaten":
					return "%s's sally beat %s%s: they won't come now." % [a, band, tail]
				"scattered":
					return "%s's sally scattered %s%s: they won't come now." % [a, band, tail]
				"bloodied":
					return "%s's sally bloodied %s%s, but they hold: they may still come." % [a, band, tail]
				"called_off":
					return "%s called the sally off before any fighting." % a
				_:
					return "%s's sally against %s came home%s; the band holds." % [a, band, tail]
		# 0.69: pacts between villages (sim/systems/pacts.gd)
		"pact_made":
			var pa := _cap(_place(world, ev.data.get("a", "")))
			var pb := _place(world, ev.data.get("b", ""))
			if String(ev.data.get("kind", "")) == "alliance":
				return "%s and %s made an alliance: each to stand by the other." % [pa, pb]
			return "%s took %s under its protection, for %d%% of its stores a week%s." % [pa, pb, int(ev.data.get("tithe", 0)),
					{"demanded": ", by threat", "grateful": ", in thanks", "poached": ", on better terms", "asked": ", asked to"}.get(String(ev.data.get("how", "")), "")]
		"pact_answered":
			var did: String = {"offer": "offered %s protection", "ask": "asked %s for protection", "ally": "offered %s an alliance", "demand": "demanded a tithe of %s"}.get(String(ev.data.get("do", "")), "asked %s") % _place(world, ev.data.get("to", ""))
			return "%s %s: %s%s." % [_cap(_place(world, ev.data.get("from", ""))), did, "yes" if int(ev.data.get("yes", 0)) == 1 else "no",
					(" (%s)" % String(ev.data.why)) if String(ev.data.get("why", "")) != "" else ""]
		"reeve_paid":   # 0.85: a head's reeve sent for dues (Pacts.send_reeve)
			return "%s's reeve came back from %s with its dues: %s." % [_cap(_place(world, ev.data.get("from", ""))), _place(world, ev.data.get("to", "")), _items(defs, ev.data.get("goods", {}))]
		"reeve_refused":
			return "%s refused %s's reeve its dues%s." % [_cap(_place(world, ev.data.get("to", ""))), _place(world, ev.data.get("from", "")),
					(" (%s)" % String(ev.data.why)) if String(ev.data.get("why", "")) != "" else ""]
		"pact_ended":
			var pa2 := _place(world, ev.data.get("a", ""))
			var pb2 := _place(world, ev.data.get("b", ""))
			var by2 := String(ev.data.get("by", ""))
			var which: String = ("the alliance of %s and %s" if String(ev.data.get("kind", "")) == "alliance" else "%s's protection of %s") % [pa2, pb2]
			match String(ev.data.get("why", "")):
				"revolt":
					return "%s threw off %s." % [_cap(_place(world, by2)), which]
				"poached":
					return "%s's protection of %s ended: another protects them now." % [_cap(pa2), pb2]
				"broken":
					return "%s is over: word was broken." % _cap(which)
				"under_threat":
					return "%s ended %s, with trouble at the door." % [_cap(_place(world, by2)), which]
			return ("%s ended %s." % [_cap(_place(world, by2)), which]) if by2 != "" else "%s is over." % _cap(which)
		"word_broken":
			return "%s broke its word to %s: %s." % [_cap(_place(world, ev.data.get("by", ""))), _place(world, ev.data.get("to", "")),
					{"tithe": "the tithe withheld", "defend": "no help came", "levy": "no fighters sent"}.get(String(ev.data.get("why", "")), "a pact not kept")]
		"word_kept":
			return "%s kept its word to %s." % [_cap(_place(world, ev.data.get("by", ""))), _place(world, ev.data.get("to", ""))]
		"round_set":   # 0.85: a village's own trader (systems/rounds.gd); 0.88: what for, when it is a lack
			var wf := _round_for(defs, ev.data)
			if String(ev.data.get("drove", "")) != "":   # 1.5 (systems/droving.gd)
				return "%s set out from %s to sell a %s at %s." % [a, _place(world, ev.data.get("from", "")), _animal(defs, {"animal": ev.data.drove}), _place(world, ev.data.get("to", ""))]
			return "%s set out from %s %sto %s at %s." % [a, _place(world, ev.data.get("from", "")), "by oxcart " if int(ev.data.get("cart", 0)) == 1 else "",
					("buy " + wf) if wf != "" else "trade", _place(world, ev.data.get("to", ""))]
		"cart_fetched":   # 1.5: an oxcart left on the road (systems/haulage.gd)
			return "%s went and brought home %s's oxcart, left standing on the road." % [a, _place(world, ev.data.get("place", ""))]
		"round_asked_head":   # 1.3 (trade_errand_to_head): the head of the player's village asked, not the player
			var wh := _round_for(defs, ev.data)
			var hd := _name(world, who[1]) if who.size() > 1 else "the head"
			return "%s asked %s to let them go and trade for %s at %s. %s" % [a, hd, wh if wh != "" else "what home lacks", _place(world, ev.data.get("to", "")),
					("%s said yes." % hd) if int(ev.data.get("yes", 0)) == 1 else ("%s said not now." % hd)]
		"round_called":
			var wc := _round_for(defs, ev.data)
			if String(ev.data.get("drove", "")) != "":
				return "%s of %s has come to %s with a %s to sell." % [a, _place(world, ev.data.get("from", "")), _place(world, ev.data.get("to", "")), _animal(defs, {"animal": ev.data.drove})]
			return "%s of %s has come to %s at %s." % [a, _place(world, ev.data.get("from", "")), ("buy " + wc) if wc != "" else "trade", _place(world, ev.data.get("to", ""))] + (" They came for the good road." if int(ev.data.get("road", 0)) == 1 else "")
		"way_quicker":   # 1.5 (travel_time_shown): sim/systems/ways.gd
			var wto := _place(world, ev.data.get("to", ""))
			var wn := WaysText.hours(defs, float(ev.data.get("now", 0)) / 10.0)
			var wb := WaysText.hours(defs, float(ev.data.get("was", 0)) / 10.0)
			var wq := "The walk to %s is quicker now: %s, down from %s." % [wto, wn, wb] if wn != wb else ""
			var wc2 := "An oxcart can get through to %s now." % wto if int(ev.data.get("cart", 0)) == 1 else ""
			return wq + (" " if wq != "" and wc2 != "" else "") + (wc2 if wq == "" else ("An oxcart can get through now, too." if wc2 != "" else ""))
		"round_dealt":
			var sold: Dictionary = ev.data.get("sold", {})
			var bought: Dictionary = ev.data.get("bought", {})
			return "%s of %s traded at %s%s%s." % [a, _place(world, ev.data.get("from", "")), _place(world, ev.data.get("to", "")),
					(": sold " + _items_or(defs, sold)) if not sold.is_empty() else "", ("; bought " if not sold.is_empty() else ": bought ") + _items_or(defs, bought) if not bought.is_empty() else ""]
		"round_back":
			var got: Dictionary = ev.data.get("items", {})   # 0.88: with what they brought, for the player's own
			return "%s came home to %s from trading at %s%s." % [a, _place(world, ev.data.get("from", "")), _place(world, ev.data.get("to", "")),
					(" with " + _items_or(defs, got)) if not got.is_empty() and int(ev.data.get("asked", 0)) == 1 else ""]
		"partners_made":   # 1.3: two places that deal often (sim/systems/mercantile.gd)
			return "%s and %s trade so often they've become trading partners." % [_cap(_tie_end(world, ev.data, "a")), _tie_end(world, ev.data, "b")]
		"partners_broken":
			return "%s and %s are trading partners no longer, after %s." % [_cap(_tie_end(world, ev.data, "a")), _tie_end(world, ev.data, "b"),
					"a raid" if String(ev.data.get("why", "")) == "raided" else "a theft"]
		"left_to_sell":   # 1.3: goods left with a market's stall keeper (sim/systems/consign.gd)
			return "%s left %s with the stall keeper at %s to sell." % [a, _items_or(defs, {String(ev.data.get("item", "")): int(ev.data.get("n", 1))}), _place(world, String(ev.data.get("place", "")))]
		"left_sold":
			return "The stall keeper at %s sold %s of %s's%s." % [_place(world, String(ev.data.get("place", ""))), _items_or(defs, {String(ev.data.get("item", "")): int(ev.data.get("n", 1))}),
					a, (", and holds %d coin for them" % int(ev.data.get("coin", 0))) if int(ev.data.get("coin", 0)) > 0 else ""]
		"sales_collected":
			var got: Dictionary = ev.data.get("items", {})
			var bits := []
			if int(ev.data.get("coin", 0)) > 0:
				bits.append("%d coin" % int(ev.data.get("coin", 0)))
			if not got.is_empty():
				bits.append("the unsold " + _items_or(defs, got))
			return "%s took back %s from the stall keeper at %s." % [a, Words.and_list(bits), _place(world, String(ev.data.get("place", "")))]
		"tithe_sent":
			return "%s set out with %s's tithe for %s." % [a, _place(world, ev.data.get("from", "")), _place(world, ev.data.get("to", ""))]
		"tithe_paid":
			var items: Dictionary = ev.data.get("items", {})
			return "%s paid its tithe to %s%s." % [_cap(_place(world, ev.data.get("from", ""))), _place(world, ev.data.get("to", "")), (": " + _items_or(defs, items)) if not items.is_empty() else " (nothing to spare)"]
		"tithe_missed":
			return "%s's tithe to %s %s." % [_cap(_place(world, ev.data.get("from", ""))), _place(world, ev.data.get("to", "")), "never came: the carrier was lost" if String(ev.data.get("why", "")) == "lost" else "was withheld"]
		"grateful":
			return "%s is grateful to %s for standing by it." % [_cap(_place(world, ev.data.get("place", ""))), _place(world, ev.data.get("to", ""))]
		"help_asked":
			return "%s sent for help: a band is camped against it." % _cap(_place(world, ev.data.get("place", "")))
		# 0.69: pact partners called to stand with a place a band comes for (sim/systems/defend.gd)
		"defend_called":
			return "%s called on %s %s: %s is coming for them." % [_cap(_place(world, ev.data.get("p", ""))), _place(world, ev.data.get("d", "")),
					defend_duty(String(ev.data.get("k", ""))), String(ev.data.get("nm", "a band"))]
		"defend_answered":
			match String(ev.data.get("choice", "")):
				"send":
					return "%s sent %d to stand with %s, about %dh's walk." % [a, int(ev.data.get("n", 0)), _place(world, ev.data.get("p", "")), int(ev.data.get("h", 1))]
				"come":
					return "%s set out to stand with %s%s." % [a, _place(world, ev.data.get("p", "")), (" with %d" % int(ev.data.get("n", 0))) if int(ev.data.get("n", 0)) > 1 else ""]
				_:
					return "%s refused %s's call to arms." % [a, _place(world, ev.data.get("p", ""))]
		"aid_order":   # 0.80: orders to a band sent to help (sim/systems/defend.gd)
			var from: String = _place(world, ev.data.get("d", ""))
			match String(ev.data.get("o", "")):
				"follow":
					return "Those sent from %s follow %s now." % [from, a]
				"home":
					return "%s sent those from %s home%s." % [a, from, " before the band came" if int(ev.data.get("past", 1)) == 0 else " with thanks"]
			return "%s told those sent from %s to defend %s." % [a, from, _place(world, ev.data.get("p", ""))]
		"defend_there":
			return "%s reached %s to stand with them." % [a, _place(world, ev.data.get("p", ""))]
		"defend_kept":
			return "%s stood with %s when %s came: word kept." % [_cap(_place(world, ev.data.get("d", ""))), _place(world, ev.data.get("p", "")), String(ev.data.get("nm", "the band"))]
		"defend_failed":
			var why: String = {"refused": "refused", "late": "came too late", "absent": "never came"}.get(String(ev.data.get("why", "")), "failed them")
			return "%s %s when %s called %s: word broken." % [_cap(_place(world, ev.data.get("d", ""))), why, _place(world, ev.data.get("p", "")),
					"the levy" if String(ev.data.get("k", "")) == "levy" else "for help"]
		"defend_stood":
			return "%s's call to arms passed: %s didn't come for them after all." % [_cap(_place(world, ev.data.get("p", ""))), String(ev.data.get("nm", "the band"))]
		"help_sent":
			return "%s sent %d to stand with %s." % [_cap(_place(world, ev.data.get("place", ""))), int(ev.data.get("n", 1)), _place(world, ev.data.get("to", ""))]
		"decided":
			if int(ev.data.get("si", -1)) >= 0:   # 0.67: a stand-in's answer (sim/systems/trip.gd)
				var c2 := String(ev.data.get("choice", ""))
				var said2: String = {"pay": "to pay", "refuse": "to refuse", "lapse": "nothing", "hand_over": "to hand them over", "give": "to give",
						"little": "to give a little", "take_in": "to take them in"}.get(c2, c2)
				return "%s, minding %s for %s, decided %s (asked by %s)." % [a, _place(world, ev.data.get("place", "")), _name(world, int(ev.data.si)), said2, String(ev.data.get("nm", "someone"))]
			var choice := String(ev.data.get("choice", ""))
			var said: String = {"pay": "to pay", "refuse": "to refuse", "lapse": "nothing", "hand_over": "to hand them over", "give": "to give",
					"little": "to give a little", "take_in": "to take them in"}.get(choice, choice)
			return "%s decided for %s, asked by %s: %s." % [a, _place(world, ev.data.get("place", "")), String(ev.data.get("nm", "someone")), said]
		"watch_kept":
			return "%s kept watch by the stores at %s." % [a if who.size() < 2 else "%s and %d more" % [a, who.size() - 1], _place(world, ev.data.get("place", ""))]
		"went_after":
			if int(ev.data.get("revenge", 0)) == 1:   # 0.87: a revenge band turns its raid on the razer's village
				return "%s's band set out for %s, who burned their village." % [a, _name(world, who[who.size() - 1]) if who.size() > 1 else "the razer"]
			return "%s went after %s, over a grudge." % [a, _name(world, who[who.size() - 1]) if who.size() > 1 else "someone"]
		"brawl":
			return "%s and %s had it out over a grudge; %s came off better." % [a, _name(world, who[1]) if who.size() > 1 else "someone", _name(world, int(ev.data.get("won", who[0])))]
		"made_peace":
			return "%s made it right with %s: %s." % [a, _name(world, who[1]) if who.size() > 1 else "someone", _items(defs, ev.data.get("items", {}))]
		"peace_refused":
			return "%s offered to make it right with %s, and was turned down." % [a, _name(world, who[1]) if who.size() > 1 else "someone"]
		"grudge_formed":
			return "%s left %s swearing to come back: %s holds it against %s." % [_cap(String(ev.data.get("nm", "a band"))), _place(world, ev.data.get("place", "")),
					String(ev.data.get("lead", "their leader")), _name(world, who[0]) if who.size() > 0 else "the place"]
		"grudge_ended":
			var why: String = {"paid": "paid its blood price", "slain": "saw %s slain" % String(ev.data.get("lead", "their leader")), "faded": "let it go",
					"broken": "broke up, too few to try again", "tired": "gave it up", "took_it": "took their price out of it"}.get(String(ev.data.get("why", "")), "let it go")
			return "%s's grudge against %s is over: they %s." % [_cap(String(ev.data.get("nm", "a band"))), _place(world, ev.data.get("place", "")), why]
		"stepped_down":   # 0.85: a head stood down of their own accord (sim/systems/trouble.gd)
			return "%s stood down as head of %s; %s heads it now." % [a, _place(world, ev.data.get("place", "")), _name(world, who[1]) if who.size() > 1 else "another"]
		"new_head":
			return "%s now speaks for %s, in %s's place." % [a, _place(world, ev.data.get("place", "")), _name(world, who[1]) if who.size() > 1 else "another"]
		"paid_tribute":
			if ev.data.has("place"):
				return "%s paid %s's reeve its dues: %s." % [_cap(_place(world, String(ev.data.place))), String(ev.data.get("name", "a far place")), _items(defs, ev.data.get("items", {}))]
			return "%s paid %s's reeve its dues: %s." % [a, String(ev.data.get("name", "a far place")), _items(defs, ev.data.get("items", {}))]
		"tribute_refused":
			return "%s %s %s's reeve: %s will think less of %s." % [a, "gave no answer to" if bool(ev.data.get("lapsed", false)) else "turned away", String(ev.data.get("name", "")), String(ev.data.get("name", "they")),
					_place(world, String(ev.data.place)) if String(ev.data.get("place", "")) != "" else "home"]
		"plea_given":
			if ev.data.has("place"):
				return "%s sent food to %s: %s." % [_cap(_place(world, String(ev.data.place))), String(ev.data.get("name", "a far place")), _items(defs, ev.data.get("items", {}))]
			return "%s gave %sfood to take home to %s: %s." % [a, "a little " if bool(ev.data.get("little", false)) else "", String(ev.data.get("name", "")), _items(defs, ev.data.get("items", {}))]
		"plea_refused":
			return "%s turned away the plea from %s." % [a, String(ev.data.get("name", "a far place"))]
		"took_in":
			return "%s took %s in: someone is hunting them." % [a, _name(world, who[1]) if who.size() > 1 else "someone"]
		"turned_away":
			return "%s turned %s away, and they moved on." % [a, String(ev.data.get("name", "a stranger"))]
		"gift_came":
			return "A gift came from %s for the food you gave: %s." % [String(ev.data.get("name", "far away")), _items(defs, ev.data.get("items", {}))]
		"outbreak_over":
			return "%s at %s has run its course: %d fell ill, %d died." % [disease_label(defs, String(ev.data.get("disease", ""))), _place(world, String(ev.data.get("place", ""))), int(ev.data.get("ill", 0)), int(ev.data.get("died", 0))]
		"skip_began":
			return "%s went on with their life, and the years began to pass." % a
		"skipped":
			return "The years passed: %d of them." % int(ev.data.get("years", 0))
		"new_character":
			var o := _name(world, who[1]) if who.size() > 1 else String(ev.data.get("after", "")) if String(ev.data.get("after", "")) != "" else "the last"   # 0.94: the one before on another land: named
			if who.size() <= 1 and String(ev.data.get("land", "")) != "":
				return "%s came from %s to make a life here, after %s." % [a, String(ev.data.land), o]
			return "%s arrived to make a life here%s." % [a, ("; %s went on with their own" % o) if ev.data.get("old_alive", false) else (", after %s" % o)]
		"taken_in":
			return "%s was taken in at %s by %s." % [a, _place(world, ev.data.get("place", "")), _name(world, who[1]) if who.size() > 1 else "someone"]
		"succeeded":
			return "%s took up where %s left off." % [a, _name(world, who[1]) if who.size() > 1 else "the last"]
		"task_given":
			return "%s set %s to %s." % [a, _name(world, who[1]) if who.size() > 1 else "someone", defs.get_def("processes", ev.data.get("process", "")).get("label", "work").to_lower()]
		"passing_through":
			return "%s was passing through." % (a + _folk(world, defs, who))
		"passed_on":
			return "%s moved on." % ev.data.get("name", "A stranger")
		"couple_settled":   # 0.70: a couple for a village that had none (systems/couples.gd)
			var b := _name(world, who[1]) if who.size() > 1 else "a partner"
			if int(ev.data.get("came", 2)) == 1:
				return "%s came from away to make a home with %s at %s." % [a, b, _place(world, ev.data.get("place", ""))]
			return "%s and %s came from away to make a home together at %s%s." % [a, b, _place(world, ev.data.get("place", "")), ", which stood empty" if int(ev.data.get("empty", 0)) == 1 else ""]
		"settled":
			if ev.data.get("empty", false):  # 0.38 playtest: a village nobody lived in
				return "%s has settled at %s, which stood empty." % [a, _place(world, ev.data.get("place", ""))]
			return "%s decided to stay." % a
		"left_place":
			# 0.45 (playtest: "Perrin joined and immediately left the homestead in his story but I don't
			# think he actually left"): someone stepping out of their own home's ground is going out,
			# not leaving it.
			if _is_home(world, who, String(ev.data.get("place", ""))):
				return "%s went out from %s." % [a, _place(world, ev.data.get("place", ""))]
			return "%s left %s." % [a, _place(world, ev.data.get("place", ""))]
		"invariant_failed":
			return "Something went wrong in the world (%s)." % ev.data.get("while", "")
		"neighbours":
			return "Neighbours: %d people live nearby." % int(ev.data.get("count", 0))
		"made":
			if ev.data.get("process", "") == "folded":  # the log's old work, folded into one line (World.purge_events)
				return "Over the season, %s made %s." % [a, _items(defs, ev.data.get("made", {}))]
			if ev.data.has("tree"):   # 0.95: a sung work takes the living tree it was sung beside (systems/oaksong.gd)
				return "%s sang %s from a living tree: it is a sapling now, to tend." % [a, _items(defs, ev.data.get("made", {}))]
			if ev.data.has("for"):   # 1.5 (Orchard.picked): off another village's tree, so into their store
				return "%s picked %s for %s." % [a, _items(defs, ev.data.get("made", {})), Places.label(world, String(ev.data["for"]))]
			return "%s: %s made %s." % [defs.get_def("processes", ev.data.get("process", "")).get("label", "work"), a, _items_told(defs, String(ev.data.get("process", "")), ev.data.get("made", {}))]
		"made_nothing":   # 1.3 (zero_harvest): a round of worked land that gave nothing (Work._complete)
			return "%s: %s got nothing; the land there is worked hard." % [defs.get_def("processes", String(ev.data.get("process", ""))).get("label", "Work"), a]
		"laid_path":   # 0.53 (systems/paths.gd)
			return "%s laid %s." % [a, _a_path(defs, String(ev.data.get("path", "")))]
		"took_up_path":
			return "%s took up %s." % [a, _a_path(defs, String(ev.data.get("path", ""))) if String(ev.data.get("path", "")) != "" else "a piece of the old road"]
		"paving_stopped":
			return "%s stopped %s %s: %s" % [a, "planning" if ev.data.has("plan") else "laying", _a_path(defs, String(ev.data.get("path", ""))), ev.data.get("why", "")]
		"work_stopped":
			return "%s stopped %s after %d: %s" % [a, defs.get_def("processes", ev.data.get("process", "")).get("label", "work").to_lower(), int(ev.data.get("done", 0)), ev.data.get("why", "")]
		"dropped_for_fight":   # 0.94: Carts.drop_for_fight
			return "%s let go of the %s to fight, and piled the load where they stood." % [a, _carrier_word(defs, String(Lazy.l("res://sim/systems/carts.gd").carrier_of(defs, ev.data.get("items", {}))))]
		"took_back":   # 0.95: the player's things taken back up after a fight (Carts.player_minute)
			return "%s took %s back up." % [a, ("the " + _carrier_word(defs, String(Lazy.l("res://sim/systems/carts.gd").carrier_of(defs, ev.data.get("items", {}))))) if int(ev.data.get("cart", 0)) == 1 else "the load"]
		"dropped_where":   # 0.95
			return "%s's %s lies on a pile %d tiles %s." % [a, _carrier_word(defs, String(ev.data.get("c", ""))) if int(ev.data.get("cart", 0)) == 1 else "load", int(ev.data.get("d", 0)), String(ev.data.get("way", ""))]
		"spilled":   # 0.72.1: a full pack mid-work (Work._spill_over)
			return "%s's pack was full: the rest of the %s went on a pile." % [a, String(defs.get_def("processes", String(ev.data.get("process", ""))).get("label", "work")).to_lower()]
		"rotted":
			var rd: Dictionary = defs.get_def("items", ev.data.get("item", ""))
			if "planting" in rd.get("tags", []):   # 0.54: a sapling or a cutting nobody planted
				return "%d %s wilted, never planted." % [int(ev.data.get("qty", 0)), String(rd.get("label", "sapling")).to_lower() + ("s" if int(ev.data.get("qty", 0)) != 1 else "")]
			return "%d %s rotted." % [int(ev.data.get("qty", 0)), rd.get("label", "food").to_lower()]
		"planting_grew":   # 0.54 (systems/saplings.gd)
			var into := String(ev.data.get("into", ""))
			if into == "forest":
				return "The young tree%s has grown into woods." % _at_words(world, ev.data)
			if "fruit" in defs.get_def("terrain", into).get("tags", []):   # 1.5
				var label := String(defs.get_def("terrain", into).label).to_lower()
				return "The young %s%s is grown. It is picked in %s." % [label, _at_words(world, ev.data),
						Words.or_list(PackedStringArray(defs.get_def("processes", String(Lazy.l("res://sim/systems/orchard.gd").cfg(defs).kinds[Lazy.l("res://sim/systems/saplings.gd").cfg(defs).of[String(ev.data.type)]].pick)).requires.season))]
			return "The young berry bush%s is a thicket now." % _at_words(world, ev.data) if into == "berry_thicket" \
					else "The %s has taken." % String(defs.get_def("structures", ev.data.get("type", "")).get("label", "planting")).to_lower()
		"blossom_lost":   # 1.5 (systems/orchard.gd): a late frost
			var trees := int(ev.data.get("n", 1))
			var fruit := String(defs.get_def("items", String(ev.data.get("kind", "apples"))).get("label", "fruit")).to_lower()
			return "A night's frost (%d°C) took the blossom of %s%s: no %s from %s this year." % [int(ev.data.get("c", 0)),
					"one tree" if trees == 1 else "%d trees" % trees, (" at " + Places.label(world, String(ev.data.place))) if String(ev.data.get("place", "")) != "" else "", fruit, "it" if trees == 1 else "them"]
		"planting_died":
			var pl_label := String(defs.get_def("structures", ev.data.get("type", "")).get("label", "planting")).to_lower()
			match String(ev.data.get("why", "frost")):   # 0.54.1: withered untended, or in the heat of a dry spell
				"salt":   # 0.77
					return "The %s%s died in the salted ground." % [pl_label, _at_words(world, ev.data)]
				"built_over":   # 0.99 (Building.clear_plantings)
					return "The %s%s was cleared to build there." % [pl_label, _at_words(world, ev.data)]
				"neglect":
					return "The %s%s withered and died, untended for %d days." % [pl_label, _at_words(world, ev.data), int(ev.data.get("days", 0))]
				"dry":
					return "The %s%s withered in the dry heat (%d°C), untended." % [pl_label, _at_words(world, ev.data), int(ev.data.get("c", 0))]
				"eaten":   # 0.57 (Saplings.lose: wildlife)
					return "%s ate the %s%s." % [_cap(String(ev.data.get("animal", "something")).replace("_", " ")) if ev.data.has("animal") else "Something", pl_label, _at_words(world, ev.data)]
				"browsed":   # 0.57 (systems/wildlife.gd). 0.94: the beast seen at it (Wildlife.browsers_hour)
					if ev.data.has("animal"):
						return "A %s ate the %s%s to the ground." % [animal_label(defs, String(ev.data.animal)).to_lower(), pl_label, _at_words(world, ev.data)]
					return "Wild animals ate the %s%s to the ground." % [pl_label, _at_words(world, ev.data)]
			return "A hard frost (%d°C) killed the %s%s." % [int(ev.data.get("c", 0)), pl_label, _at_words(world, ev.data)]
		"named_animal":   # 0.57
			return "%s named the %s %s." % [a, String(defs.get_def("animals", String(ev.data.get("animal", ""))).get("label", "animal")).to_lower(), String(ev.data.get("to", ""))]
		"fed_itself":   # 0.57: a cat at the stores
			return "%s ate from the stores." % _cap(_beast(world, defs, ev, _who_at(ev, 0), "the"))
		"sowed_sward":   # 0.68 (systems/sward.gd): a tile of a pen sown with fescue
			return "%s sowed fescue in the pen." % a
		"tended_planting":   # 0.54.1 (systems/saplings.gd): the player's
			return "%s tended the %s. It is due again in %d days." % [a, String(defs.get_def("structures", ev.data.get("type", "")).get("label", "planting")).to_lower(), int(ev.data.get("days", 5))]
		"char_begun":   # 1.3 (charcoal_unattended): a smelter set charring its firewood
			return "%s set the %s charring %s." % [a, String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "smelter")).to_lower(), defs.count_words("firewood", int(ev.data.get("logs", 0)))]
		"charred":   # 1.3: a smelter's charring done (its firewood burned through, or no room), or stopped
			return char_words(defs, ev.data)
		"fire_out":
			return "%s went out." % preload("res://sim/systems/fire.gd").out_words(defs, String(ev.data.get("type", "")), true)   # 0.86: "The fire in the infirmary"
		"burned":   # 0.57: writing put in the fire
			return "%s burned %s in the fire." % [a, ("%d of %s" % [int(ev.data.get("qty", 1)), String(defs.get_def("items", ev.data.get("item", "")).get("label", "writing")).to_lower()]) if int(ev.data.get("qty", 1)) > 1 else String(defs.get_def("items", ev.data.get("item", "")).get("label", "writing")).to_lower()]
		"fed_fire":
			return "%s %s the fire, enough for %d hours." % [a, "relit" if ev.data.get("lit", false) else "fed", roundi(float(ev.data.get("hours", 0)))]
		"stored":
			return "%s stored %s." % [a, defs.count_words(String(ev.data.get("item", "")), int(ev.data.get("qty", 0)))]
		"took":
			return "%s took %s." % [a, defs.count_words(String(ev.data.get("item", "")), int(ev.data.get("qty", 0)))]
		# 0.77 (systems/burning.gd, salt.gd): fire-raising and razing
		"set_alight":
			var sa_what := String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "building")).to_lower()
			var sa_at := (" at " + _place(world, String(ev.data.place))) if String(ev.data.get("place", "")) != "" else ""
			var sa_seen: Array = ev.get("who", []).slice(1).map(func(id): return world.entities[int(id)].name if world.entities.has(int(id)) else "someone")
			return "%s set the %s%s alight%s." % [a, sa_what, sa_at, (", and %s saw it" % Words.and_list(sa_seen)) if not sa_seen.is_empty() else ""]
		"fire_caught":
			return "The fire in the %s%s has caught: everyone near is running to put it out." % [String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "building")).to_lower(),
					(" at " + _place(world, String(ev.data.place))) if String(ev.data.get("place", "")) != "" else ""]
		"fire_put_out":
			return "The fire in the %s%s is out%s." % [String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "building")).to_lower(),
					(" at " + _place(world, String(ev.data.place))) if String(ev.data.get("place", "")) != "" else "",
					": it stands, scorched" if int(ev.data.get("burnt", 0)) >= 10 else " before it did much harm"]
		# 0.78: borders, and a village taken in (sim/systems/culture.gd)
		"border_grew":
			return "%s's border has expanded." % _cap(_place(world, String(ev.data.get("place", ""))))
		"border_near":
			return "%s's border will close around %s within %d days." % [_cap(_place(world, String(ev.data.get("by", "")))), _place(world, String(ev.data.get("place", ""))), int(ev.data.get("days", 0))]
		"let_be":
			return "%s let %s be: it stays its own village inside their border, as an enclave." % [_cap(_place(world, String(ev.data.get("by", "")))), _place(world, String(ev.data.get("place", "")))]
		"eat_chosen":
			return "%s means to make %s part of %s." % [_cap(_place(world, String(ev.data.get("by", "")))), _place(world, String(ev.data.get("place", ""))), _place(world, String(ev.data.get("by", "")))]
		"rebelled":
			return "%s rose against %s rather than be annexed." % [_cap(_place(world, String(ev.data.get("place", "")))), _place(world, String(ev.data.get("against", "")))]
		"rebellion_over":
			var rv_b := _cap(_place(world, String(ev.data.get("place", ""))))
			var rv_a := _place(world, String(ev.data.get("against", "")))
			match String(ev.data.get("why", "")):
				"pact":
					return "%s and %s made terms: the rising is over." % [rv_b, rv_a]
				"draw":
					return "%s's border fell back: %s's rising is over." % [_cap(rv_a), _place(world, String(ev.data.get("place", "")))]
				"won":
					return "%s won its fight with %s: the rising is over." % [_cap(rv_a), _place(world, String(ev.data.get("place", "")))]
			return "%s's rising against %s is over." % [rv_b, rv_a]
		"absorbed":
			return "%s took %s in: it is part of %s now." % [_cap(_place(world, String(ev.data.get("into", "")))), _place(world, String(ev.data.get("place", ""))), _place(world, String(ev.data.get("into", "")))]
		"left_quarter":
			return "%s left %s for %s rather than live under %s." % [a, _place(world, String(ev.data.get("place", ""))), _place(world, String(ev.data.get("to", ""))), _place(world, String(ev.data.get("into", "")))]
		"stayed_quarter":
			return "%s stayed on in %s, a part of %s now." % [a, _place(world, String(ev.data.get("place", ""))), _place(world, String(ev.data.get("into", "")))]
		"broke_away":
			var bk_b := _cap(_place(world, String(ev.data.get("place", ""))))
			var bk_a := _place(world, String(ev.data.get("from", "")))
			var bk_why: String = {"draw": ": its own draw had come to outweigh theirs", "turned": ": its people had turned against their head", "empty": ": nobody was left there to hold it"}.get(String(ev.data.get("why", "")), "")
			return "%s broke away from %s%s%s." % [bk_b, bk_a, (", led by " + a) if who.size() > 0 else "", bk_why]
		"burned_down":
			var bd_was := String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "building")).to_lower()
			var bd_at := (" at " + _place(world, String(ev.data.place))) if String(ev.data.get("place", "")) != "" else ""
			return "The %s%s burned down%s." % [bd_was, bd_at, ", and most of what was in it with it" if not (ev.data.get("lost", {}) as Dictionary).is_empty() else ""]
		"raze_begun":
			return "%s put %s to the torch." % [a, _place(world, String(ev.data.get("place", "")))]
		"razed":
			var rz := _place(world, String(ev.data.get("place", "")))
			var rz_bits := PackedStringArray()
			if int(ev.data.get("fled", 0)) > 0:
				rz_bits.append("%d fled" % int(ev.data.fled))
			if int(ev.data.get("yielded", 0)) > 0:
				rz_bits.append("%d yielded" % int(ev.data.yielded))
			return "%s razed %s to the ground%s." % [a, rz, (": " + ", ".join(rz_bits)) if not rz_bits.is_empty() else ""] + (" Some who fled have sworn revenge." if ev.data.has("revenge") else "")
		"salted":
			return "%s salted the ground of %s: nothing will grow there for a generation." % [a, _place(world, String(ev.data.get("place", "")))]
		"rebuilt":
			return "%s raised the %s again where it was burned." % [a, String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "building")).to_lower()]
		"lantern_charged":
			if ev.data.has("awry"):
				return "%s's cast into the glow-lantern went awry." % a
			if ev.data.has("song"):   # 0.98 (oak_lantern): woken by Oaksinging
				return "%s sang the glow-lantern awake: it has about %d nights of light." % [a, Fire.as_nights(float(ev.data.get("hours", 0)))]
			return "%s cast %s into the glow-lantern: it has about %d nights of light." % [a, spell_label(defs, String(ev.data.get("spell", ""))), Fire.as_nights(float(ev.data.get("hours", 0)))]
		"climbing":
			return "%s is climbing the wall." % a
		"climbed":
			return "%s is over the wall." % a
		"fell":   # 0.47 (systems/wear.gd): a building nobody mended
			var was := String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "building")).to_lower()
			var at := (" at " + _place(world, String(ev.data.place))) if String(ev.data.get("place", "")) != "" else ""
			return ("The %s%s fell to ruin, nobody mended it." % [was, at]) if String(ev.data.get("ruin", "")) != "" else ("The %s%s rotted away, nobody mended it." % [was, at])
		"mended":   # 0.47
			return "%s mended the %s%s." % [a, String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "building")).to_lower(),
					(" at " + _place(world, String(ev.data.place))) if String(ev.data.get("place", "")) != "" else ""]
		"cleared":   # 0.47: a ruin cleared away
			return "%s cleared away the %s." % [a, String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "ruin")).to_lower()]
		"planned":
			if ev.data.has("regrave"):   # 0.97: a burial ground's move laid out (sim/systems/graves.gd)
				var gn := int(ev.data.get("graves", 0))
				return "%s planned to move %s burial ground: %d grave%s, about %d hours of work." % [a, _whose(_place(world, String(ev.data.regrave))), gn, "" if gn == 1 else "s", int(ev.data.get("hours", 0))]
			if ev.data.has("mend"):   # 0.47: a mend laid over what stands (systems/wear.gd)
				return "The %s was to be mended." % defs.get_def("structures", ev.data.get("type", "")).get("label", "building").to_lower()
			if ev.data.has("clear"):
				return "The %s was to be cleared away." % defs.get_def("structures", ev.data.get("type", "")).get("label", "ruin").to_lower()
			if ev.data.has("from"):   # 0.46: an upgrade laid over what stands
				return "A %s was planned over the %s." % [defs.get_def("structures", ev.data.get("type", "")).get("label", "building").to_lower(), defs.get_def("structures", String(ev.data.from)).get("label", "building").to_lower()]
			return "A %s was planned." % defs.get_def("structures", ev.data.get("type", "")).get("label", "building").to_lower()
		"delivered":
			return "%s brought %s to the plan." % [a, _items(defs, ev.data.get("items", {}))]
		"chore_taken":   # 0.95: the player took a chore on from the board
			return "%s took a chore on: %s." % [a, ChoreFlags.chore_flag_words(world, defs, {"id": ev.data.get("chore", ""), "p": ev.data.get("place", "")})]
		"chore_dropped":
			match String(ev.data.get("why", "")):
				"done":
					return "%s saw to the chore they took on." % a
				"stale":
					return "%s never got round to the chore they took on." % a
			return "%s gave up the chore they took on." % a
		"asked_lapsed":   # 0.43: a chore asked of them (the chore board) that never got done
			return "%s didn't get round to what %s asked." % [a, _name(world, who[1]) if who.size() > 1 else "someone"]
		"handed":   # 0.43: a helper's gathering handed over
			return "%s handed over %s." % [a, defs.count_words(String(ev.data.get("item", "")), int(ev.data.get("qty", 0)))]
		"built":
			if ev.data.has("from"):   # 0.46: raised in place
				return "%s raised the %s to a %s." % [a, defs.get_def("structures", String(ev.data.from)).get("label", "building").to_lower(), defs.get_def("structures", ev.data.get("type", "")).get("label", "building").to_lower()]
			if defs.get_def("structures", ev.data.get("type", "")).has("grows"):   # 0.54: a sapling or a cutting set in the ground
				return "%s planted a %s." % [a, String(defs.get_def("structures", ev.data.get("type", "")).label).to_lower()]
			return "%s finished building a %s." % [a, defs.get_def("structures", ev.data.get("type", "")).get("label", "building").to_lower()]
		"plan_cancelled":
			if ev.data.has("regrave"):   # 0.97: a burial ground's move called off
				return "%s called off moving %s burial ground." % [a, _whose(_place(world, String(ev.data.regrave)))]
			if String(ev.data.get("why", "")) == "buried":   # 0.83.3 (sim/systems/graves.gd): buried where they lay first
				return "The %s begun elsewhere was given up: %s buried them where they lay." % [defs.get_def("structures", ev.data.get("type", "")).get("label", "grave").to_lower(), a]
			if String(ev.data.get("why", "")) == "nobody":   # 0.83.3: nobody left to raise it
				return "A %s was given up: nobody was left to raise it." % defs.get_def("structures", ev.data.get("type", "")).get("label", "grave").to_lower()
			return "%s gave up on a %s." % [a, defs.get_def("structures", ev.data.get("type", "")).get("label", "building").to_lower()]
		"plan_dropped":   # 0.86 (sim/systems/supply.gd): its materials not to be had for days on end
			return "The %s planned at %s was given up: what it wanted couldn't be had." % [
					String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "building")).to_lower(), _place(world, String(ev.data.get("place", "")))]
		"grave_moved":   # 0.83.3 (sim/systems/graves.gd): the grave begun elsewhere raised where they lie instead
			return "%s moved the grave begun for %s to where they lie." % [a, _name(world, who[1]) if who.size() > 1 else "them"]
		"entered_place":
			if _is_home(world, who, String(ev.data.get("place", ""))):
				return "%s came home to %s." % [a, _place(world, ev.data.get("place", ""))]
			return "%s came to %s." % [a, _place(world, ev.data.get("place", ""))]
		"buried":   # 0.45 (sim/systems/graves.gd): who[0] laid who[1] to rest (who[0] alone: nobody we know)
			var dead := _name(world, who[1]) if who.size() > 1 else a
			var marker := String(defs.get_def("structures", String(ev.data.get("marker", ""))).get("label", "grave")).to_lower()
			var where := _place(world, String(ev.data.get("place", ""))) if String(ev.data.get("place", "")) != "" else ""
			if who.size() > 1:
				return "%s laid %s to rest under a %s%s." % [a, dead, marker, (" at " + where) if where != "" else ""]
			return "%s was laid to rest under a %s%s." % [dead, marker, (" at " + where) if where != "" else ""]
		"graves_moved":   # 0.48 (sim/systems/graves.gd resite): a burial ground that had run into its village
			var pl := String(ev.data.get("place", ""))
			var name := _place(world, pl)
			var n := int(ev.data.get("graves", 0))
			if int(ev.data.get("east", 0)) == 1:   # 0.72.1: one world's ground, a tile east to leave the palisade line clear
				var whose := (name + "'") if name.ends_with("s") else (name + "'s")
				var line := "%s newest graves were moved a step east, the dead with them, to leave room along the palisade: %d grave%s." % [whose, n, "" if n == 1 else "s"]
				return line.substr(0, 1).to_upper() + line.substr(1)
			if ev.data.has("old"):   # 0.97: moved by labour, every block of it (Graves.finish_move)
				var mv := "%s burial ground was moved as %s planned, every grave and the dead under them with it: %d grave%s." % [_whose(name), a, n, "" if n == 1 else "s"]
				return mv.substr(0, 1).to_upper() + mv.substr(1)
			if ev.data.has("by"):   # 0.96: its head moved the burial ground (Graves.move_ground)
				var whose_g := (name + "'") if name.ends_with("s") else (name + "'s")
				var moved := "%s moved %s burial ground, the marker and the dead with it: %d grave%s." % [a, whose_g, n, "" if n == 1 else "s"]
				return moved.substr(0, 1).to_upper() + moved.substr(1)
			var said := "%s dead were moved to new ground outside the village: %d grave%s." % [(name + "'") if name.ends_with("s") else (name + "'s"), n, "" if n == 1 else "s"]
			return said.substr(0, 1).to_upper() + said.substr(1)   # "The homestead's dead..."
		"graves_move_failed":   # 0.97 (sim/systems/graves.gd): something came to stand on the new ground before the work was done
			var fl := "the move of %s burial ground came to nothing: %s" % [_whose(_place(world, String(ev.data.get("place", "")))), String(ev.data.get("why", ""))]
			return fl.substr(0, 1).to_upper() + fl.substr(1)
		"buried_plain":   # 0.69.1 (sim/systems/graves.gd): buried where they lay, no marker
			if who.size() > 1:
				return "%s buried %s where they lay, with no marker." % [a, _name(world, who[1])]
			return "%s was buried where they lay, with no marker." % a
		"lost_to_wild":   # 0.45: a body nobody came for
			return "Nobody came for %s's body; the wild took it." % a
		"picked_up":   # 0.45: a grave carried
			return "%s picked up the %s." % [a, String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "thing")).to_lower()]
		"set_down":
			return "%s set down the %s." % [a, String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "thing")).to_lower()]
		"data_changed":
			return "The world's lore shifted: %s" % "; ".join(ev.data.get("problems", []))
		# Farming (slice 4). crop_ripe and crop_failed are about a field: who[0] is the structure.
		"sowed":
			return "%s sowed %s in the field." % [a, _crop(defs, ev.data)]
		"tended":
			return "%s tended the %s." % [a, _crop(defs, ev.data)]
		"field_cleared":
			return "%s cleared the dead %s from the field." % [a, _crop(defs, ev.data)]
		"manured":   # 0.70 (systems/soil.gd)
			return "%s spread manure on a field: its ground is richer for it." % a
		"harvested":
			return "%s harvested the %s: %s." % [a, _crop(defs, ev.data), _items(defs, ev.data.get("made", {}))]
		"crop_ripe":
			return "The %s in the field was ripe." % _crop(defs, ev.data)
		"crop_failed":
			if ev.data.get("why", "") == "soured":   # 0.50 (systems/strain.gd)
				return "The %s soured in the ground: the land is worn thin by magic." % _crop(defs, ev.data)
			if ev.data.get("why", "") == "blight":   # 0.50 (systems/blight.gd)
				return "Blight took the %s in the field." % _crop(defs, ev.data)
			if ev.data.get("why", "") == "salt":   # 0.77 (systems/salt.gd)
				return "The %s died in the salted ground." % _crop(defs, ev.data)
			return ("Frost killed the %s in the field." if ev.data.get("why", "") == "frost" else "The %s rotted in the field, unharvested.") % _crop(defs, ev.data)
		# 0.50: magic's price on the land (sim/systems/strain.gd)
		"spell_grew":   # 0.82: a spell grown by use (Magic._grow)
			return "%s's %s grew: %s." % [a, spell_label(defs, String(ev.data.get("spell", ""))).to_lower(), Magic.mod_text(defs, String(ev.data.get("spell", "")), String(ev.data.get("mod", "")))]
		"spell_stun":   # 0.82: a modifier's stun
			return "%s's %s left %s reeling." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), spell_label(defs, String(ev.data.get("spell", ""))).to_lower(), who_words(world, who[1] if who.size() > 1 else -1)]
		"spell_haste":   # 0.82: a modifier's quick feet after a hit
			return "%s is quick on their feet after the %s." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), spell_label(defs, String(ev.data.get("spell", ""))).to_lower()]
		"spurned_dark":   # 0.82: an offer of hollow magic refused
			return "%s recoiled from %s's offer of hollow magic, and will not forget it." % [a, _name(world, who[1]) if who.size() > 1 else "someone"]
		"word_due":   # 0.95: the Anvil's warning (Gods.warn_word): a promise or a pledge lapses in a few hours
			if String(ev.data.get("kind", "")) == "task":   # (0.95: an employer's task, due)
				return "%s's task for %s is due in %d hour%s: a broken word is %s's taboo." % [a, _name(world, who[1]) if who.size() > 1 and int(who[1]) >= 0 else "someone",
						int(ev.data.get("h", 4)), "" if int(ev.data.get("h", 4)) == 1 else "s", Lazy.l("res://sim/systems/gods.gd").name_of(defs, "anvil")]
			return "%s's %s to %s lapses in %d hour%s: a broken word is %s's taboo." % [a, "promise" if String(ev.data.get("kind", "")) == "promise" else "word", _name(world, who[1]) if who.size() > 1 and int(who[1]) >= 0 else "someone",
					int(ev.data.get("h", 4)), "" if int(ev.data.get("h", 4)) == 1 else "s", Lazy.l("res://sim/systems/gods.gd").name_of(defs, "anvil")]
		"snare_set":   # 0.96 (systems/snares.gd; 1.1: `trap` a fish trap)
			return "%s set a %s%s." % [a, trap_word(ev.data), _at_words(world, ev.data)]
		"snare_collected", "snare_reset":   # 0.96: its catch into the pack; the snare taken up, or set again
			var took := snare_catch_words(defs, ev.data.get("got", {}), String(ev.data.get("was", "")), String(ev.data.get("trap", "")))
			if String(ev.data.get("trap", "")) == "fish_trap":   # 1.1
				return ("%s took up a fish trap: %s." if String(ev.kind) == "snare_collected" else "%s emptied a fish trap: %s.") % [a, took]
			return ("%s took up a snare: %s." if String(ev.kind) == "snare_collected" else "%s set a snare again: %s.") % [a, took]
		"snare_seen_to":   # 1.0.1: a housemate saw to the player's sprung snare (1.1: or fish trap)
			return "%s saw to %s's %s: %s." % [a, _name(world, int(ev.who[1])) if ev.who.size() > 1 else "a neighbour", trap_word(ev.data), snare_catch_words(defs, ev.data.get("got", {}), String(ev.data.get("was", "")), String(ev.data.get("trap", "")))]
		"tracks_found":   # 1.1 (systems/tracks.gd)
			return "%s found %s." % [a, Lazy.l("res://sim/systems/tracks.gd").phrase(defs, ev.data)]
		"tracks_none":   # 1.1
			return "%s looked for tracks and found none worth following." % a
		"snare_caught":   # 0.96: a live rabbit walked into one
			return "A rabbit walked into a snare%s%s." % [_at_words(world, ev.data), " and tore it" if bool(ev.data.get("broke", false)) else ""]
		"tool_broke":   # 0.91: a snare broke in use (Tools.wear_out)
			return "%s's %s broke." % [a, String(defs.get_def("items", String(ev.data.get("item", ""))).get("label", "tool")).to_lower() if defs.has("items", String(ev.data.get("item", ""))) else "tool"]
		"browser_came":   # 0.94: a rabbit or deer come to eat a young planting (Wildlife.browsers_hour)
			var bc_label := String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "planting")).to_lower()
			return "A %s is at the %s%s, eating it: walk near to chase it off." % [animal_label(defs, String(ev.data.get("animal", "rabbit"))).to_lower(), bc_label, _at_words(world, ev.data)]
		"focus_broke":   # 0.94: a staff or an idol cracked under a cast (Casting.used); it had no words of its own
			return "%s's %s cracked and is gone." % [a, String(defs.get_def("items", String(ev.data.get("item", ""))).get("label", "focus")).to_lower() if defs.has("items", String(ev.data.get("item", ""))) else "focus"]
		"cast_awry":
			return "%s's %s went awry: the land there is worn thin." % [a, spell_label(defs, String(ev.data.get("spell", ""))).to_lower()]
		"livestock_soured":
			return "A %s of %s's sickened and died: the land is worn thin by magic." % [_animal(defs, ev.data), _place(world, ev.data.get("place", ""))]
		"tended_land":
			return "%s tended the land about %s." % [a, _place(world, ev.data.get("place", ""))]
		"enchanted":   # 0.64 (systems/enchant.gd)
			var thing := _ench_thing(defs, ev.data)
			var for_whom := ""
			if ev.data.has("holder") and who.size() > 1:
				for_whom = " for %s" % _name(world, who[1])
			return "%s laid %s on the %s%s: %s, for %d days." % [a, spell_label(defs, String(ev.data.get("spell", ""))).to_lower(), thing, for_whom,
					Lazy.l("res://sim/systems/enchant.gd").gives_words(defs, String(ev.data.get("spell", ""))), maxi(1, roundi(float(int(ev.data.get("until", ev.t)) - int(ev.t)) / 86400.0))]
		"enchant_faded":   # 0.64: its time up, or undone by a dispelling
			var mk: String = Lazy.l("res://sim/systems/enchant.gd").mark(defs, String(ev.data.get("spell", "")))
			if String(ev.data.get("why", "")) == "dispelled":
				var by := (" by %s" % _name(world, int(ev.data.by))) if ev.data.has("by") and int(ev.data.by) != (int(who[0]) if who.size() > 0 else -1) else ""
				return "The %s on %s's %s was undone%s." % [spell_label(defs, String(ev.data.get("spell", ""))).to_lower(), a, _ench_thing(defs, ev.data), by]
			return "%s's %s is no longer %s: the enchantment faded." % [a, _ench_thing(defs, ev.data), mk]
		"cast_stopped":   # 0.58: a channel that couldn't take at its end
			return "%s's %s came to nothing: %s" % [a, spell_label(defs, String(ev.data.get("spell", ""))).to_lower(), String(ev.data.get("why", ""))]
		"restless_dead":
			var place := _place(world, ev.data.get("place", ""))
			var game: Dictionary = ev.data.get("game", {})
			var who_rose := "The dead"
			if not game.is_empty():   # 1.6 (dead_game)
				var kinds := game.keys().map(func(k): return _beasts(defs, String(k)))
				who_rose = ("The dead, and %s, " if int(ev.data.get("dead", 0)) > 0 else "Dead %s ") % _and_words(kinds)
				who_rose = who_rose.strip_edges()
			if bool(ev.data.get("risen", false)):
				if game.is_empty():
					return "The dead rose from their graves at %s in the night." % place
				return "%s rose against %s in the night." % [who_rose, place]
			var bits := []
			var killed: Array = ev.data.get("killed", [])
			var hurt: Array = ev.data.get("hurt", [])
			var scared: Array = ev.data.get("scared", [])
			for id in killed:
				bits.append("%s was killed" % _name(world, id))
			for id in hurt:
				bits.append("%s was hurt" % _name(world, id))
			if bits.is_empty():
				if scared.is_empty():
					return "%s walked at %s in the night, and got to nobody." % [who_rose, place]
				return "%s walked at %s in the night, and stood at %s's door." % [who_rose, place, _name(world, scared[0])]
			return "%s walked at %s in the night: %s." % [who_rose, place, _and_words(bits)]
		"dead_at_door":   # 1.6 (systems/restless.gd)
			var beast := String(ev.data.get("beast", ""))
			var inside := _and_words(who.slice(1).map(func(id): return _name(world, id)))
			if bool(ev.data.get("loved", false)):
				return "%s stood at the door of %s in the night." % [a, inside if inside != "" else "an empty house"]
			return "%s beat at the door of %s." % ["Dead %s" % _beasts(defs, beast) if beast != "" else a, inside if inside != "" else "an empty house"]
		"door_broken":
			return "The %s gave way, and the dead are inside." % ("gate" if int(ev.data.get("gate", 0)) == 1 else "door")
		"restless_felled":
			return "%s put %s back in the ground for good." % [a, _name(world, int(who[1])) if who.size() > 1 else "one of the dead"]
		"blighted":   # 0.50
			var bj := int(ev.data.get("strain", 0))
			return "Blight got into a field of %s%s%s." % [_crop(defs, ev.data), " from another near it" if bool(ev.data.get("spread", false)) else "",
					(", a strain that can jump %d tile%s" % [bj, "" if bj == 1 else "s"]) if bj > 0 else ""]
		"vermin":   # 0.50 (systems/vermin.gd): mice in the stores
			return "Mice and damp got into %s's stores: %s lost." % [_place(world, ev.data.get("place", "")), _items(defs, ev.data.get("lost", {}))]
		"cat_came":
			return "A stray cat came to %s for the mice." % _place(world, ev.data.get("place", ""))
		"cat_left":
			return "The stray cat at %s went its way: nobody took it in." % _place(world, ev.data.get("place", ""))
		"kept_apart":   # 0.50 (systems/contagion.gd)
			return "%s was kept apart from the others till well." % a
		"apart_refused":
			return "%s wouldn't be kept apart." % a
		# Livestock (slice 5). The animal may be long gone: its kind is in the data.
		"livestock_came":
			return "The neighbours keep animals: %d of them." % int(ev.data.get("count", 0))
		"flock_came":   # 0.54: an older world's village gains the animals the map now gives it (Eastmere's sheep)
			var fk := String(ev.data.get("animal", ""))
			var fn := int(ev.data.get("count", 0))
			var fd: Dictionary = defs.get_def("animals", fk)
			var fl := String(fd.get("plural", "")) if fn != 1 and String(fd.get("plural", "")) != "" else (String(fd.get("label", fk)) + ("" if fn == 1 else "s"))
			return "%s took in a small flock: %d %s." % [_place(world, String(ev.data.get("place", ""))), fn, fl.to_lower()]
		"born_animal":
			if bool(ev.data.get("hatched", false)):   # 0.38 playtest: from an egg in the nest
				var young := String(defs.get_def("animals", String(ev.data.get("animal", ""))).get("livestock", {}).get("young_label", "chick")).to_lower()
				return "A %s hatched in %s's nest." % [young, _place(world, ev.data.get("place", ""))]
			return "A %s was born to %s's herd." % [_animal(defs, ev.data), _place(world, ev.data.get("place", ""))]
		"clutch_failed":
			return "None of the eggs in %s's nest hatched." % _place(world, ev.data.get("place", ""))
		"strayed":
			if ev.data.has("way"):   # 1.6 (stray_walks_off): gone off, not gone
				var off: String = "" if String(ev.data.way) == "middle" else " " + String(ev.data.way)
				var again: String = " Tame it again to bring it home." if String(ev.data.get("place", "")) == Places.home_id(world, world.pc_entity()) else ""
				var whose := _place(world, ev.data.get("place", ""))
				if ev.data.has("unfed"):   # 1.6 (starving_pets_leave)
					return "Unfed, %s has gone off%s to find food, a stray again.%s" % [String(ev.data.nm) if String(ev.data.get("nm", "")) != "" else "%s's %s" % [whose, _animal(defs, ev.data)], off, again]
				if String(ev.data.get("nm", "")) != "":
					return "%s, %s's %s, has strayed%s.%s" % [String(ev.data.nm), whose, _animal(defs, ev.data), off, again]
				return "A %s of %s's has strayed%s.%s" % [_animal(defs, ev.data), whose, off, again]
			if String(ev.data.get("nm", "")) != "":   # 0.64: one with a name of its own
				return "%s, %s's %s, strayed and was lost." % [String(ev.data.nm), _place(world, ev.data.get("place", "")), _animal(defs, ev.data)]
			return "A %s of %s's strayed and was lost." % [_animal(defs, ev.data), _place(world, ev.data.get("place", ""))]
		"livestock_killed":
			var kb := _beast(world, defs, ev, _who_at(ev, 1))
			if kb != _an(_animal(defs, ev.data)):   # 0.64: one with a name of its own
				return "%s killed %s, %s's %s." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), kb, _place(world, ev.data.get("place", "")), _animal(defs, ev.data)]
			return "%s killed %s's %s." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), _place(world, ev.data.get("place", "")), _animal(defs, ev.data)]
		"livestock_starved":
			var sb := _beast(world, defs, ev, _who_at(ev, 0))
			if sb != _an(_animal(defs, ev.data)):   # 0.64: one with a name of its own
				return "%s, %s's %s, starved for want of feed." % [sb, _place(world, ev.data.get("place", "")), _animal(defs, ev.data)]
			return "A %s of %s's starved for want of feed." % [_animal(defs, ev.data), _place(world, ev.data.get("place", ""))]
		"bought_animal":
			return "%s bought a %s from %s for %s." % [a, _animal(defs, ev.data), _name(world, who[1]) if who.size() > 1 else "someone", _items(defs, ev.data.get("price", {}))]
		"buried_animal":   # 0.50.3
			return "%s buried a dead %s." % [a, _animal(defs, ev.data)]
		"slaughtered":
			var drops := _drops(defs, ev.data.get("drops", {}))
			var why := " the stores wouldn't feed through the winter" if ev.data.has("winter") else (" they'd taken on the road" if ev.data.has("band") else "")   # 1.6 (cull_for_winter)
			return "%s slaughtered a %s%s%s%s." % [a, "starving " if ev.data.has("starving") else "", _animal(defs, ev.data), why, (": " + drops) if drops != "" else ""]
		"fed_animal":
			return "%s fed %s." % [a, _beast(world, defs, ev, _who_at(ev, 1))]   # (0.64: by its name, if it has one)
		"pet_called":   # 0.72 (sim/systems/pets.gd): a starving pet at its keeper
			var pb := _beast(world, defs, ev, _who_at(ev, 0), "the")
			var kn := _name(world, _who_at(ev, 1))
			if ev.data.has("fed"):
				return ("%s, starving, came crying to %s, who fed it." if int(ev.data.fed) == 1 else "%s, starving, came crying to %s, who had nothing to give it.") % [_cap(pb), kn]
			return "%s, starving, came crying to %s." % [_cap(pb), kn]
		"cared_animal":  # 0.30
			return "%s cared for %s." % [a, _beast(world, defs, ev, _who_at(ev, 1))]
		"coin_struck":  # 0.97: a village's head struck coin at its mint (sim/systems/mint.gd)
			var n := int(ev.data.get("n", 0))
			var angry := int(ev.data.get("angered", 0))
			return "%s struck %d coin at %s's mint%s." % [a, n, _place(world, String(ev.data.get("place", ""))),
					"" if angry <= 0 else ": %s without a pact took it ill" % ("a neighbour" if angry == 1 else "%d neighbours" % angry)]
		"die_cracked":  # 0.97: a coin die split under the hammer
			return "%s's coin die cracked at %s's mint: a smith of 25 must cut another." % [a, _place(world, String(ev.data.get("place", "")))]
		"tamed_animal":  # 0.38: an animal whose keepers were gone, won over and led home
			var from := String(ev.data.get("from", ""))
			var to := String(ev.data.get("place", ""))
			return "%s tamed a %s%s and led it home%s." % [a, _animal(defs, ev.data),
					(" left at %s" % _place(world, from)) if from != "" else " nobody kept", "" if to == "" or _is_home(world, who, to) else " to %s" % _place(world, to)]
		"tame_failed":
			return "%s tried to tame a %s; it shied off." % [a, _animal(defs, ev.data)]
		# Combat (slice 3, docs/COMBAT_PLAN.md). Animals read as "the wolf"; who[0] is the actor.
		"attacked":
			if bool(ev.data.get("parried", false)):   # 0.95: a blow in hand parried
				return "%s parried %s's blow." % [_cap(who_words(world, ev.data.get("target", -1))), who_words(world, who[0] if who.size() > 0 else -1)]
			if bool(ev.data.get("blocked", false)):   # 0.95: a shot taken on a shield
				return "%s took %s's shot on their shield." % [_cap(who_words(world, ev.data.get("target", -1))), who_words(world, who[0] if who.size() > 0 else -1)]
			if bool(ev.data.get("missed", false)):   # 0.54.2: a shot (a bow's, a bolt) that missed
				if String(ev.data.get("spell", "")) != "":
					return "%s's %s missed %s." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), spell_label(defs, String(ev.data.spell)).to_lower(), who_words(world, ev.data.get("target", -1))]
				return "%s shot at %s and missed." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), who_words(world, ev.data.get("target", -1))]
			var tail := ""
			if ev.data.get("critical", false):
				tail += ", a critical blow"
			if String(ev.data.get("injury", "")) != "":
				tail += ": %s" % _an(injury_label(defs, String(ev.data.injury)).to_lower())
			if bool(ev.data.get("burn", false)):   # 0.82: a bolt's burning, rounds after
				return "%s burned for %d (%s's %s)." % [_cap(who_words(world, ev.data.get("target", -1))), int(ev.data.get("damage", 0)), who_words(world, who[0] if who.size() > 0 else -1), spell_label(defs, String(ev.data.get("spell", ""))).to_lower()]
			if String(ev.data.get("spell", "")) != "":  # a bolt (magic, slice 4)
				return "%s's %s hit %s for %d%s." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), spell_label(defs, String(ev.data.spell)).to_lower(), who_words(world, ev.data.get("target", -1)), int(ev.data.get("damage", 0)), tail]
			if bool(ev.data.get("riposte", false)):   # 0.95: the free blow after a parry
				return "%s struck back at %s for %d%s." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), who_words(world, ev.data.get("target", -1)), int(ev.data.get("damage", 0)), tail]
			return "%s hit %s for %d%s." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), who_words(world, ev.data.get("target", -1)), int(ev.data.get("damage", 0)), tail]
		"killed":   # 0.67.1 (playtest: "a '<name> slain by <name>' notification"): the victim first, the one whose blow it was after
			return "%s was slain by %s." % [_cap(_victim(world, defs, ev.data)), slayer_words(world, who[0] if who.size() > 0 else -1)]
		"injured":
			return "%s was hurt: %s." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), _an(injury_label(defs, String(ev.data.get("injury", ""))).to_lower())]
		"morale_broke":
			return "%s's nerve broke." % _cap(who_words(world, who[0] if who.size() > 0 else -1))
		"fled":
			return "%s fled." % _cap(who_words(world, who[0] if who.size() > 0 else -1))
		"rallied":   # 0.45: a panic steadied (Combat.rally)
			return "%s steadied, and stands to fight again." % _cap(who_words(world, who[0] if who.size() > 0 else -1))
		"roused":   # 0.45: a shout wakes the household (systems/rouse.gd)
			var woken := PackedStringArray()
			for i in range(1, who.size()):
				woken.append(_name(world, who[i]))
			return "%s roused the house%s: %s." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), " (danger about)" if bool(ev.data.get("danger", false)) else "", ", ".join(woken)]
		"took_up":   # 0.43: the blow's method changed (Combat._note_method)
			return took_up_words(world, defs, ev)
		"covered":   # 0.44: fighting together (systems/team.gd)
			return "%s stepped in front of %s." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), who_words(world, ev.data.get("for", -1))]
		"holds_line":   # 0.79: someone takes and holds their place in a shield wall or a ring (systems/formations.gd)
			return "%s holds the line." % _cap(who_words(world, who[0] if who.size() > 0 else -1))
		"went_in":   # 0.79: someone who goes in hard, let go from their place in the formation
			return "%s charges in." % _cap(who_words(world, who[0] if who.size() > 0 else -1))
		"held_back":   # 0.44: Aggressive against a group waits for an ally
			return "%s waits for the others before going in." % _cap(who_words(world, who[0] if who.size() > 0 else -1))
		"gave_ground":   # 0.43: Defensive, hurt, steps back still striking
			return "%s gives ground a step at a time, still striking." % _cap(who_words(world, who[0] if who.size() > 0 else -1))
		"fight_over":
			return "%s's fight was over." % _cap(who_words(world, who[0] if who.size() > 0 else -1))
		"got_away":   # 0.61: the player's quarry ran out of reach (Combat._prune)
			return "%s got away." % _cap(who_words(world, who[1]) if who.size() > 1 and world.entities.has(int(who[1])) else "the " + _animal(defs, ev.data))
		"charged":   # 0.50.3: a hurt beast goes for whoever hurt it (Combat, `charges_when_hurt`)
			return "%s charged %s." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), who_words(world, who[1] if who.size() > 1 else -1)]
		"assaulted":   # 0.50.3: someone set on another who hadn't raised a hand to them (Combat._assault)
			var seen := int(ev.data.get("seen", 0))
			return "%s attacked %s%s, unprovoked%s." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), who_words(world, who[1] if who.size() > 1 else -1),
					(" at %s" % _place(world, String(ev.data.place))) if String(ev.data.get("place", "")) != "" else "",
					(", and %d saw it" % seen) if seen > 0 else ""]
		"ally_joined":
			return "%s came to %s's side." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), who_words(world, ev.data.get("for", -1))]
		"treated":
			var healer: int = int(ev.data.get("by", who[0] if who.size() > 0 else -1))
			var patient: int = healer
			for id in who:
				if int(id) != healer:
					patient = int(id)
			# 0.62.1 (playtest: "Yara treated Yara's limp"): one's own (the game gives nobody pronouns)
			var whose := "their own" if patient == healer else "%s's" % who_words(world, patient)
			if ev.data.has("disease"):  # slice 5
				return "%s treated %s %s." % [_cap(who_words(world, healer)), whose, disease_label(defs, String(ev.data.disease)).to_lower()]
			return "%s treated %s %s." % [_cap(who_words(world, healer)), whose, injury_label(defs, String(ev.data.get("injury", ""))).to_lower()]
		"fell_ill":
			var from = ev.data.get("from", null)   # 0.50: who passed it on, or how it came
			var how := ""
			if from is int or from is float:
				how = ", caught from %s" % who_words(world, int(from))
			elif str(from) == "outside":
				how = ", brought in from outside"
			elif str(from) == "animals":
				how = ", from the beasts kept close"
			return "%s fell ill: %s%s." % [a, disease_label(defs, String(ev.data.get("disease", ""))).to_lower(), how]
		"worsened":
			return "%s is %s with %s." % [a, String(ev.data.get("stage", "worse")), disease_label(defs, String(ev.data.get("disease", ""))).to_lower()]
		"recovered":
			return "%s got over %s." % [a, disease_label(defs, String(ev.data.get("disease", ""))).to_lower()]
		"injury_healed":
			return "%s's %s healed." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), injury_label(defs, String(ev.data.get("injury", ""))).to_lower()]
		"shared_kill":   # 1.1 (hf_share_kill): big game brought home to the household's store (systems/kill_share.gd)
			return "%s brought %s home for the household." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), _an(_animal(defs, ev.data))]
		"hunted":
			var drops := _drops(defs, ev.data.get("drops", {}))
			var ground := _drops(defs, ev.data.get("ground", {}))   # 1.1 (kill_meat_ground): what the pack couldn't hold
			return "%s hunted %s%s%s." % [_cap(who_words(world, who[0] if who.size() > 0 else -1)), _an(animal_label(defs, String(ev.data.get("animal", ""))).to_lower()), (": " + drops) if drops != "" else "",
					("%s %s left on the ground" % ["," if drops != "" else ":", ground]) if ground != "" else ""]
	return "%s (%s)" % [ev.kind, a]


## 0.39: a band of the storyteller's has made camp.
static func story_band(world, ev: Dictionary) -> String:
	var n: int = ev.get("who", []).size()
	var g := _cap(_group(world, ev.data))
	match String(ev.data.get("kind", "")):
		"pursuers":
			return "%s, %d strong, made camp near home: they are hunting someone." % [g, n]
	if String(ev.data.get("far_name", "")) != "":
		return "%s, %d strong and sent by %s, made camp near home." % [g, n, String(ev.data.far_name)]
	return "%s, %d strong and well fed, made camp near home: they want something." % [g, n]


## 0.39: someone has come with a petition.
static func petition_arrived(world, ev: Dictionary) -> String:
	var nm := String(ev.data.get("nm", "Someone"))
	match String(ev.data.get("kind", "")):
		"greedy":
			return "%s came from the camp near home with a demand." % nm
		"pursuers":
			return "%s came from the camp near home: they want someone handed over." % nm
		"tribute":
			return "%s, reeve of %s, came for %s." % [nm, String(ev.data.get("far_name", "far away")), ("%s's dues" % _place(world, String(ev.data.place))) if String(ev.data.get("place", "")) != "" else "the dues owed"]
		"plea":
			return "%s came from %s to beg food." % [nm, String(ev.data.get("far_name", "far away"))]
		"fugitive":
			return "%s, a stranger on the run, came asking for shelter." % nm
		"trip_end":   # 1.2 (sim/systems/trip_end.gd): the band's errand is done
			return "%s asks what the band does now." % nm
		"round":   # 0.88 (sim/systems/rounds.gd): home lacks something a neighbour has
			return "%s came asking to go and trade for %s." % [nm, _after(String(ev.data.get("need", "")), "what home lacks")]
		"help":   # 0.50 (sim/systems/asks.gd)
			match String(ev.data.get("need", "")):
				"quarrel":
					return "%s came asking you to settle a quarrel." % nm
				"orphan":
					return "%s came asking your household to raise an orphan." % nm
				"short_food":
					return "%s came asking for food for their household." % nm
			return "%s came asking for your help." % nm
		"headship":   # 0.93 (sim/systems/trouble.gd): a head stepping down would hand you the headship
			return "%s would hand you the headship of %s." % [nm, String(ev.data.get("far_name", "the village"))]
		"join":   # 0.90 (sim/systems/strikeout.gd): a village founded on ground you built, someone else at its head
			return "%s has founded %s on the ground you built: join it, or stay?" % [nm, String(ev.data.get("far_name", "a village"))]
		"culture":   # 0.78 (sim/systems/culture.gd)
			var fn := String(ev.data.get("far_name", "another village"))
			if fn.begins_with("The "):   # (mid-sentence: "a quarter of the hermitage")
				fn = "the " + fn.substr(4)
			match String(ev.data.get("need", "")):
				"eat":
					return "Home's border has closed round %s: take it in, or let it be?" % fn
				"yield":
					return "%s came from %s: yield and be a quarter of it, or rebel?" % [nm, fn]
				"stay":
					return "Home is a quarter of %s now: stay, or leave?" % fn
	return "%s came with a petition." % nm


## 0.88: what a village's round is after, in words ("food", "barley seed"), "" for a plain round.
## 1.3: one end of a trading tie: a village, or a far place by its name.
static func _tie_end(world, d: Dictionary, k: String) -> String:
	var id := String(d.get(k, ""))
	if id.begins_with("far:"):
		var nm := String(d.get("nm", ""))
		return nm if nm != "" else "a far place"
	return _place(world, id)


static func _round_for(defs, d: Dictionary) -> String:
	return Lazy.l("res://sim/systems/rounds.gd").want_words(defs, String(d.get("why", "")), String(d.get("item", "")))


static func _after(why: String, otherwise: String) -> String:
	return {"buy": "food", "fuel": "firewood", "seed": "seed", "arms": "weapons", "plan": "what the building lacks", "stone": "stone", "remedy": "remedies"}.get(why, otherwise)


## Someone as a sentence names them: a person by name, an animal as "the wolf".
## 0.62 (playtest: "'Noll refuses the bands demand' - is that the name of a person or the name of
## a village? Make that more obvious, and maybe say 'Noll of <village>'"): an event's sentence as
## it is told to `reader` (the player, when null) in a toast or the away card: each person it is
## about from another home is named with it the first time, "Noll of Brackenford", "Ash of the
## Hollowoak band". Not the reader's own household, not where the sentence already names their
## home, not twice. The stories and the history keep `sentence` as it is.
static func told(ev: Dictionary, world, defs, reader = null) -> String:
	return with_homes(sentence(ev, world, defs), world, ev.get("who", []), reader if reader != null else world.pc_entity())


## `s` with " of <their home>" after the first mention of each of `ids` the reader may not place.
static func with_homes(s: String, world, ids: Array, reader) -> String:
	var mine := Places.home_id(world, reader) if reader != null else ""
	var done := {}
	for id in ids:
		var e = world.entities.get(int(id))
		if e == null or e.kind != "person" or e == reader or done.has(e.id) or String(e.name) == "":
			continue
		done[e.id] = true
		var home := Places.home_id(world, e)
		if home == "" or home == mine:
			continue
		var where := _place(world, home)
		if where == "" or where == "a band long gone" or s.contains(where) or s.contains(where.substr(0, 1).to_upper() + where.substr(1)):
			continue
		var at := _name_at(s, String(e.name))
		if at < 0:
			continue
		var end: int = at + String(e.name).length()
		if s.substr(end).begins_with(" of ") or s.substr(end).begins_with(", "):   # (already placed, or said who they are)
			continue
		s = s.substr(0, end) + " of " + where + s.substr(end)
	return s


## Where `name` first stands in `s` as a whole word, or -1.
static func _name_at(s: String, name: String) -> int:
	var from := 0
	while true:
		var at := s.find(name, from)
		if at < 0:
			return -1
		var before := s.substr(at - 1, 1) if at > 0 else " "
		var after := s.substr(at + name.length(), 1)
		if not _letter(before) and not _letter(after):
			return at
		from = at + 1
	return -1


static func _letter(ch: String) -> bool:
	return ch != "" and ch.to_lower() != ch.to_upper()


static func who_words(world, id) -> String:
	var e = world.entities.get(int(id))
	if e == null:
		return "someone long gone"
	return ("the %s" % e.name.to_lower()) if e.kind == "animal" else mid_name(e.name)


## 0.62.1 (playtest: "Yara is fighting An old guardian"): a name that is a description, "An old
## guardian", read mid-sentence: its article lower-cased ("an old guardian"); a proper name as it
## is. (A sentence that begins with one capitalises it again: `_cap`.)
## 0.67.1: who struck the last blow, in "slain by ...": a person by name, a beast by its kind ("a wolf").
static func slayer_words(world, id) -> String:
	var e = world.entities.get(int(id))
	if e == null:
		return "someone long gone"
	return _an(e.name.to_lower()) if e.kind == "animal" else mid_name(e.name)


static func mid_name(name: String) -> String:
	for art in ["A ", "An ", "The "]:
		if name.begins_with(art) and name.length() > art.length():
			return art.to_lower() + name.substr(art.length())
	return name


## A killed event's victim: the animal's kind if the carcass is long cleared away.
static func _victim(world, defs, data: Dictionary) -> String:
	if world.entities.has(int(data.get("victim", -1))):
		return who_words(world, data.victim)
	if String(data.get("animal", "")) != "":
		return _an(animal_label(defs, String(data.animal)).to_lower())
	return "someone long gone"


## An animal's kind in a sentence ("goat"), from an event's data.
static func _animal(defs, data: Dictionary) -> String:
	return animal_label(defs, String(data.get("animal", ""))).to_lower()


## 0.64 (playtest: "named cats are still 'Stray cat' on the map"): the animal an event is about,
## by the name it was given if it has one (`ai.named`; or the event's `nm`, for one gone since),
## else "a cat" (`art` "a") or "the cat" ("the"). `id` is its entity id (-1 if not known).
static func _beast(world, defs, ev: Dictionary, id: int, art := "a") -> String:
	var e = world.entities.get(id) if id >= 0 else null
	if e != null and e.kind == "animal" and e.ai.has("named"):
		return String(e.name)
	if String(ev.get("data", {}).get("nm", "")) != "":
		return String(ev.data.nm)
	var kind := _animal(defs, ev.get("data", {}))
	return ("the " + kind) if art == "the" else _an(kind)


## The id at `i` of an event's who, or -1.
static func _who_at(ev: Dictionary, i: int) -> int:
	var who: Array = ev.get("who", [])
	return int(who[i]) if who.size() > i else -1


## A crop's name in a sentence ("barley"), from an event's data.
## 0.68: what a written plan's event is of ("stone bridge").
static func _written(defs, ev: Dictionary) -> String:
	return Lazy.l("res://sim/systems/calligraphy.gd").written(defs, String(ev.data.get("plan", "")))


static func _plan_thing(defs, ev: Dictionary) -> String:
	return Lazy.l("res://sim/systems/calligraphy.gd").thing_words(defs, String(ev.data.get("plan", "")))


static func _crop(defs, data: Dictionary) -> String:
	var id := String(data.get("crop", ""))
	return String(defs.get_def("crops", id).get("label", id.replace("_", " ") if id != "" else "crop")).to_lower()


static func injury_label(defs, id: String) -> String:
	return defs.get_def("injuries", id).get("label", id.replace("_", " ").capitalize())


static func animal_label(defs, id: String) -> String:
	return defs.get_def("animals", id).get("label", id.replace("_", " ").capitalize())


static func spell_label(defs, id: String) -> String:
	return defs.get_def("spells", id).get("label", id.replace("_", " ").capitalize())


## A spell in a sentence: "the spell hearthglow"; an art by its label alone ("the hollow art").
static func spell_phrase(defs, id: String) -> String:
	var label := spell_label(defs, id).to_lower()
	return label if defs.get_def("spells", id).get("kind", "") == "art" else "the spell %s" % label


## An injury as a line for the health sheet and the stories: what, since when, treated or not.
static func injury_words(world, defs, inj: Dictionary) -> String:
	return "%s, since %s: %s." % [injury_label(defs, String(inj.get("id", ""))), Clock.describe(int(inj.get("since", world.time)), defs.config.calendar),
			"seen to too late, it has set" if inj.get("treated", false) else "not treated"]


## "a broken arm", "an open wound".
static func _an(s: String) -> String:
	return ("an " if s.length() > 0 and s[0] in "aeiou" else "a ") + s


## The toast for a try at taming (0.38): won ("The goat eats from your hand and is yours now:
## it follows you home.") or not.
static func tame_toast(ev: Dictionary, defs) -> String:
	var kind := _animal(defs, ev.data)
	var lure := String(ev.data.get("lure", ""))
	var ate: String = ("eats the %s from your hand" % String(defs.get_def("items", lure).get("label", lure)).to_lower()) if lure != "" else ""
	if ev.kind == "tamed_animal":
		# 0.98 (the designer: "still get 'A pen keeps it' when taming cats"): a kind no pen holds (the cat,
		# `unpenned`) roams about the home, and is a pet, so "they"; livestock stays "it" and is penned
		var lv: Dictionary = defs.get_def("animals", String(ev.data.get("animal", ""))).get("livestock", {}) if defs.has("animals", String(ev.data.get("animal", ""))) else {}
		if bool(lv.get("unpenned", false)):
			return "The %s %s and is yours now: they follow you home and keep about it, no pen needed." % [kind, ate if ate != "" else "comes to your hand"]
		return "The %s %s and follows you home. Lead it to a pen to keep it." % [kind, ate if ate != "" else "comes to your hand"]
	return "The %s %s, then shies off. Try again%s." % [kind, ate if ate != "" else "won't come yet", "" if lure != "" else ": its feed in the pack helps"]


static func _cap(s: String) -> String:
	return s if s.is_empty() else s.substr(0, 1).to_upper() + s.substr(1)


## 0.43: what someone fights with now, as a verb phrase: "takes up the sling", "draws the
## club", "fights with bare hands", "turns to firebolt".
static func _takes_up(defs, d: Dictionary) -> String:
	var item := String(d.get("item", ""))
	var label := String(defs.get_def("items", item).get("label", item)).to_lower()
	match String(d.get("method", "melee")):
		"magic":
			return "turns to %s" % spell_label(defs, String(d.get("spell", ""))).to_lower()
		"ranged":
			return "takes up the %s" % label
	return ("draws the %s" % label) if item != "" else "fights with bare hands"


## 0.43: a change of weapon mid-fight in a sentence: "Too spent for a bolt: Wren takes up the
## sling."; "With the wolf at arm's length, Bree draws the spear."; "Clear again, Bree takes
## up the sling."
static func took_up_words(world, defs, ev: Dictionary) -> String:
	var d: Dictionary = ev.data
	var who: Array = ev.get("who", [])
	var a := who_words(world, who[0] if who.size() > 0 else -1)
	var act := _takes_up(defs, d)
	match String(d.get("why", "")):
		"spent":
			return "Too spent for a bolt: %s %s." % [a, act]
		"pressed":
			var foe := int(d.get("foe", -1))
			return "With %s at arm's length, %s %s." % [who_words(world, foe) if world.entities.has(foe) else "a foe", a, act]
		"none":
			var from := String(d.get("from", ""))
			return "%s: %s %s." % ["No bolt known" if from == "magic" else "Nothing to throw or shoot", a, act]
		"cooling":   # 0.82: every bolt still gathering (a spell's cooldown)
			return "Bolts still gathering: %s %s." % [a, act]
		"beyond":   # 0.58: the foe past the bolt's reach and within the bow's
			return "Out of a bolt's reach: %s %s." % [a, act]
		"no_foe":   # 0.99: Foes only, and no foe near enough to draw on
			return "No foe near enough to draw on: %s %s." % [a, act]
		"clear":
			if String(d.get("method", "")) == "magic":
				return "%s %s again." % [_cap(a), act]
			return "Clear again, %s %s." % [a, act]
	return "%s %s." % [_cap(a), act]


## The same over their head: "Draws the club", "Takes up the sling".
static func took_up_short(defs, d: Dictionary) -> String:
	return _cap(_takes_up(defs, d))


## Drops as words, whether recorded as {item: qty} or as stacks [{item, qty}].
static func _drops(defs, drops) -> String:
	if drops is Dictionary:
		return _items(defs, drops)
	var as_dict := {}
	if drops is Array:
		for s in drops:
			if s is Dictionary and s.has("item"):
				as_dict[s.item] = int(as_dict.get(s.item, 0)) + int(s.get("qty", 1))
	return _items(defs, as_dict)


## 0.66: the band a sally went against ("the Hollowoak band", else "the band").
static func _band_words(ev: Dictionary) -> String:
	var nm := String(ev.data.get("nm", ""))
	if nm == "":
		return "the band"
	return nm if nm.begins_with("the ") or nm.ends_with("'s band") else "the %s" % nm


## 0.99 (playtest: "I was like wtf why did I attack that person"): why a fight began, in a line
## (Combat.why_engaged), "" when there's nothing to say. "You" for the player.
static func fight_why(ev: Dictionary, world, defs) -> String:
	var d: Dictionary = ev.data
	var who: Array = ev.get("who", [])
	if who.size() < 2 or not d.has("why"):
		return ""
	var pc_id: int = world.pc
	var a := "You" if int(who[0]) == pc_id else _name(world, who[0])
	var t := "you" if int(who[1]) == pc_id else _name(world, who[1])
	var you := int(who[0]) == pc_id
	match String(d.why):
		"drive_out":
			if int(who[1]) == pc_id:
				return "%s %s you out of %s." % [a, "drive" if you else "drives", _place(world, String(d.get("place", "")))]
			return "%s %s %s out of %s." % [a, "drive" if you else "drives", t, _place(world, String(d.get("place", "")))]
		"raid":
			if int(who[1]) == pc_id:
				return "%s %s you: you're raiding %s." % [a, "attack" if you else "attacks", _place(world, String(d.get("place", "")))]
			return "%s %s %s, who is raiding %s." % [a, "attack" if you else "attacks", t, _place(world, String(d.get("place", "")))]
		"defend":
			var ally := "you" if int(d.get("ally", -1)) == pc_id else _name(world, int(d.get("ally", -1)))
			return "%s %s %s, and %s %s." % [a, "protect" if you else "protects", ally, "attack" if you else "attacks", t]
	return ""


## 0.99: someone their village drove out, taken back in (Settling's `banned`): "" otherwise.
static func taken_back(ev: Dictionary, world, defs) -> String:
	var who: Array = ev.get("who", [])
	if who.size() < 2 or int(ev.data.get("banned", 0)) != 1:
		return ""
	var pc_id: int = world.pc
	var by := "You have" if int(who[1]) == pc_id else "%s has" % _name(world, who[1])
	var them := "you" if int(who[0]) == pc_id else _name(world, who[0])
	return "%s taken %s back into %s, though the village drove %s out." % [by, them, _place(world, String(ev.data.get("to", ""))),
			"you" if int(who[0]) == pc_id else "them"]


static func _name(world, id) -> String:
	var e = world.entities.get(int(id))
	return e.name if e != null else "someone long gone"


## 0.45: whether the place an event names is the home of the one it's about (now).
static func _is_home(world, who: Array, place: String) -> bool:
	if who.is_empty() or place == "":
		return false
	var e = world.entities.get(int(who[0]))
	return e != null and load("res://sim/systems/places.gd").home_id(world, e) == place


## 0.51: the name of the place a `founded` event founded: its place entity's now, else the
## name it was founded under.
static func _founded_name(world, ev: Dictionary) -> String:
	var who: Array = ev.get("who", [])
	var pe = world.entities.get(int(who[1])) if who.size() > 1 else null
	if pe != null and pe.kind == "place" and String(pe.name) != "":
		return _mid(String(pe.name))
	return _mid(String(ev.data.get("name", "home")))


## A name mid-sentence: "The Mere" -> "the Mere"; others as they are.
static func _mid(n: String) -> String:
	return ("the" + n.substr(3)) if n.begins_with("The ") else n


## 0.54: " near Brackenford" for a tile within reach of a place (the nearest whose area grown by
## 20 holds it), else "".
static func _at_words(world, data: Dictionary) -> String:
	var at := Vector2i(int(data.get("x", -1)), int(data.get("y", -1)))
	for pl in world.map.places:
		if Places.area(world, String(pl.id)).grow(20).has_point(at):
			return " near %s" % _place(world, String(pl.id))
	return ""


## 0.79: "Raiders from Zug's band, coming from the east: four of them." The way is from where the
## player stood as they came in (the bearing words, `Places.bearing`), the place named when it
## isn't the player's home.
const _COUNT := ["", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]

static func raiders_near(world, ev: Dictionary) -> String:
	var d: Dictionary = ev.data
	var n := int(d.get("n", ev.get("who", []).size()))
	var way := Places.bearing(Rect2i(Vector2i(int(d.get("cx", 0)), int(d.get("cy", 0))), Vector2i.ONE), Vector2i(int(d.get("x", 0)), int(d.get("y", 0))))
	var by := String(d.get("by", ""))
	if by.begins_with("The "):
		by = "the " + by.substr(4)
	var pc = world.pc_entity()
	var place := String(d.get("place", ""))
	var s := ("A raider" if n == 1 else "Raiders") + (" from " + by if by != "" else "")
	s += ", close by" if way == "middle" else ", coming from the " + way
	if pc != null and place != "" and place != Places.home_id(world, pc):
		s += " for " + _place(world, place)
	if n > 1:
		s += ": %s of them" % (_COUNT[n] if n < _COUNT.size() else str(n))
	return s + "."


## 0.96: what a snare gave up when it was seen to: "2 raw meat and 1 rabbit pelt", else why nothing.
## 1.1: `trap` "fish_trap" for a fish trap's.
static func snare_catch_words(defs, got: Dictionary, was: String, trap := "") -> String:
	if not got.is_empty():
		var bits := PackedStringArray()
		for it in got:
			bits.append(defs.count_words(String(it), int(got[it])))
		return Words.and_list(bits)
	match was:
		"fox":
			return "a fox had had the catch"
		"otter":
			return "an otter had had the catch"
		"spoiled":
			return "the catch had spoiled"
		"broke":
			return "it was broken, the fish got free" if trap == "fish_trap" else "it was broken, a rabbit torn free"
	return "nothing in it yet"


## 1.1: "snare", or "fish trap" for an event with `trap` fish_trap.
static func trap_word(data: Dictionary) -> String:
	return "fish trap" if String(data.get("trap", "")) == "fish_trap" else "snare"


## "Southworth's", "Hollins'" (0.97).
static func _whose(name: String) -> String:
	return name + ("'" if name.ends_with("s") else "'s")


static func _place(world, id: String) -> String:
	var l: String = Places.label(world, id)   # a band's camp (slice 6) named for the band (0.45: one function for it)
	return ("the " + l.substr(4)) if l.begins_with("The ") else l   # mid-sentence: "a feast at the Mere"


## What is said of a far place (slice 7): a hard season's words are in the data.
static func far_word(defs, what: String) -> String:
	match what:
		"store_empty":
			return "the stores are empty and people are leaving"
		"abandoned":
			return "the place stands empty"
	return String(defs.config.far.conditions.get(what, {}).get("word", "hard times"))


## A trader from beyond the map (slice 7), for the inspector and the talk sheet: where
## they're from and what their round has them doing.
static func trader_words(world, defs, e) -> String:
	var tr: Dictionary = e.ai.get("trader", {})
	if tr.is_empty():
		return ""
	var out := "A trader from %s, beyond %s" % [String(tr.get("home", "far away")), _road(world, defs, String(tr.get("gate", "")))]
	var stops: Array = tr.get("stops", [])
	var at: int = int(tr.get("at", 0))
	var place: String = _place(world, String(stops[at])) if at >= 0 and at < stops.size() else ""
	match String(tr.get("stage", "")):
		"going":
			out += ": on the way to %s" % place
		"staying":
			out += ": at %s until %s" % [place, Clock.describe(int(tr.get("until", 0)), defs.config.calendar)]
		"leaving", "gone":
			out += ": on the way home"
	# 0.30: what their place thinks of the player's village is what they arrived thinking of you;
	# what they go home thinking (chats, favours, gifts, fair dealing) is what the next will.
	var Far = load("res://sim/systems/far.gd")
	var home = Far.place_by_id(world, int(tr.get("from", -1)))
	var known: int = Far.standing(world, home) if home != null else 0
	return out + "." + ((" %s thinks well of your home." % String(tr.get("home", "Their place"))) if known >= 30 else "") \
			+ " How you treat them, %s will hear of." % String(tr.get("home", "their place"))


## A group's name from an event's data (its `name`, else the entity's), for sentences.
static func _group(world, data: Dictionary) -> String:
	var name := String(data.get("name", ""))
	if name != "":
		return name
	var g = world.entities.get(int(data.get("group", -1)))
	return g.name if g != null else "a group long gone"


## "a, b and c"
## 0.52: "Hale, Tamsin and their child left Brackenford to found a village of their own,
## Ashby, to the north-east: it had grown too crowded." (to the city, or to settle where
## nobody lived, likewise). Names from the event, so it reads the same once they're gone.
## 0.68: each lore (vocab LORES) in words: the poisoner's craft (systems/poison.gd), a staff's and an
## idol's making (systems/casting.gd). One not listed is its id's words.
const LORE_WORDS := {"poison": "the poisoner's craft", "staffcraft": "staffcraft", "idolcraft": "idolcraft"}
## What knowing it lets you do, for the toast.
const LORE_DOES := {"poison": "Few do, and nobody need know you do.", "staffcraft": "You can make a staff.", "idolcraft": "You can carve an idol."}

static func lore_words(lore: String) -> String:
	return String(LORE_WORDS.get(lore, lore.replace("_", " ")))


## The player's toast on learning `lore`.
static func lore_toast(lore: String) -> String:
	var does := String(LORE_DOES.get(lore, ""))
	return ("You know %s now." % lore_words(lore)) + ((" " + does) if does != "" else "")


const EXODUS_WHY := {"crowded": "it had grown too crowded", "beds": "there weren't beds for so many",
		"food": "there wasn't food enough for so many", "work": "the land about it was worked out",
		"land": "magic had worn its land thin", "world": "the land could hold no more",
		"view": "they did not share its ways"}   # 0.54 (systems/bent.gd)

static func exodus_words(world, ev: Dictionary) -> String:
	var d: Dictionary = ev.get("data", {})
	var names := PackedStringArray()
	for n in d.get("names", []):
		names.append(String(n))
	var kids: int = (d.get("children", []) as Array).size()
	var who := _join(names) if not names.is_empty() else "A household"
	if kids > 0:
		who += " and their %s" % ("child" if kids == 1 else "%d children" % kids)
	var from := _place(world, String(d.get("place", "")))
	var why: String = EXODUS_WHY.get(String(d.get("why", "")), "there was no room for them")
	var to := String(d.get("to", ""))
	if to == "city" or to == "":
		var city := String(d.get("city", ""))
		return "%s left %s for the city%s, for good: %s." % [who, from, (" (%s)" % city) if city != "" else "", why]
	var where := ""
	var fa := Places.area(world, String(d.get("place", "")))
	var ta := Places.area(world, to)
	if fa.size != Vector2i.ZERO and ta.size != Vector2i.ZERO:
		var b := Places.bearing(fa, ta.get_center())
		if b != "middle":
			where = ", to the %s" % b
	if bool(d.get("founded", false)):
		var nm := String(d.get("name", "")) if String(d.get("name", "")) != "" else _place(world, to)
		return "%s left %s to found a village of their own, %s%s: %s.%s" % [who, from, nm, where, why,
				" They camp there while they build their first hut." if bool(d.get("camp", false)) else ""]
	if bool(d.get("joined", false)):   # 0.54: to a village that thinks as they do
		return "%s left %s for %s%s, where people think as they do: %s." % [who, from, _place(world, to), where, why]
	return "%s left %s to settle at %s%s, which stood empty: %s." % [who, from, _place(world, to), where, why]


static func _join(parts: PackedStringArray) -> String:
	if parts.size() <= 1:
		return "".join(parts)
	return Words.and_list(parts)


## A need's stage label ("Freezing"), falling back to the stage id.
static func stage_label(defs, need: String, stage: String) -> String:
	for st in defs.get_def("needs", need).get("stages", []):
		if st.id == stage:
			return st.get("label", stage)
	return stage.replace("_", " ")


## "rabbits", "deer", "wild boars".
static func _beasts(defs, kind: String) -> String:
	return load("res://sim/systems/livestock.gd").plural(defs, kind)


## What a death was "of", from the need's died_of ("thirst"), else its label.
static func died_of(defs, need: String) -> String:
	if need == "old_age":
		return "old age"
	if need == "wounds":  # killed in a fight (slice 3)
		return "wounds"
	if need == "laid_to_rest":  # 0.64: an undead thing laid to rest by a spell (systems/magic.gd)
		return "being laid to rest"
	if need == "the dark":  # killed by seeking the hollow art's spell (Magic.experiment; the id kept for older saves)
		return "seeking the hollow art"
	if need == "restless_dead":  # 0.50: the dead walked where the land was worn by magic (systems/strain.gd)
		return "the restless dead"
	if defs.has("diseases", need):  # sickness (slice 5)
		return disease_label(defs, need).to_lower()
	var d: Dictionary = defs.get_def("needs", need)
	return d.get("died_of", d.get("label", "unknown causes").to_lower())


## 0.46: how someone met their end, from their obituary: "slain by Wren's firebolt", "slain by
## Bree's axe", "killed by a wolf"; else "died of <cause>" as before.
static func end_words(defs, ob: Dictionary) -> String:
	var by_name := String(ob.get("by_name", ""))
	var by_animal := String(ob.get("by_animal", ""))
	if String(ob.get("cause", "")) != "wounds" or (by_name == "" and by_animal == ""):
		return "died of %s" % died_of(defs, String(ob.get("cause", "")))
	if by_animal != "":
		return "killed by %s" % _an(animal_label(defs, by_animal).to_lower())
	var with := String(ob.get("with", ""))
	if with.begins_with("spell:"):
		return "slain by %s's %s" % [by_name, spell_label(defs, with.substr(6)).to_lower()]
	if with != "" and defs.has("items", with):
		return "slain by %s's %s" % [by_name, String(defs.get_def("items", with).get("label", with)).to_lower()]
	return "slain by %s" % by_name


## The obituary of someone, if the world keeps one.
static func obituary_of(world, id: int) -> Dictionary:
	for i in range(world.obituaries.size() - 1, -1, -1):
		if int(world.obituaries[i].get("id", -1)) == id:
			return world.obituaries[i]
	return {}


## A sentence for the death screen. 1.2 (wounds_by): with the obituary, wounds say who dealt them.
static func death_cause(cause: String, defs, ob := {}) -> String:
	return "Died of %s%s" % [died_of(defs, cause), wounds_by(defs, ob) if cause == "wounds" else ""]


## 1.2 (wounds_by; the designer: "'Died of wounds' says who or what dealt them: 'Died of wounds inflicted
## by a wolf' (a person, a boar, and so on)"): " inflicted by a wolf", " inflicted by Bree", from the
## obituary's slayer (Combat._note_slayer, or a fight decided by the numbers: Needs.die's `by_name`);
## "" when nobody is known, or it wasn't wounds.
static func wounds_by(defs, ob: Dictionary) -> String:
	if ob.is_empty() or String(ob.get("cause", "")) != "wounds":
		return ""
	var by_animal := String(ob.get("by_animal", ""))
	if by_animal != "":
		return " inflicted by %s" % _an(animal_label(defs, by_animal).to_lower())
	var by_name := String(ob.get("by_name", ""))
	return " inflicted by %s" % by_name if by_name != "" else ""


## 1.2 (wounds_by): "wounds inflicted by a wolf" or the plain cause, for a dead entity from the world.
static func died_of_who(world, defs, e) -> String:
	var c := String(e.cause)
	return died_of(defs, c) + (wounds_by(defs, obituary_of(world, int(e.id))) if c == "wounds" else "")


## 1.0: `_items`' words as one list with the serial comma ("12 dried berries, 3 iron, and 4 coin").
static func _items_and(defs, items: Dictionary) -> String:
	var bits := []
	var keys: Array = items.keys()
	keys.sort()
	for k in keys:
		bits.append(_items(defs, {k: items[k]}))
	return Words.and_list(bits) if not bits.is_empty() else "nothing"


## 1.3 (charcoal_seams): `_items` with a find's own words after it ("14 stone, 3 charcoal from a seam
## of coal": Work.find_told).
## Without a told find, `_items` as it was.
static func _items_told(defs, pid: String, items: Dictionary) -> String:
	var bits := []
	var any := false
	for k in items:
		var told: String = Lazy.l("res://sim/systems/work.gd").find_told(defs, pid, String(k))
		any = any or told != ""
		bits.append(_items(defs, {k: items[k]}) + ((" " + told) if told != "" else ""))
	return Words.and_list(bits) if any else _items(defs, items)


## 1.7 (bandits_take_animals): what robbers went off with, goods and animals: "20 cheese, and 1 cow". "" for nothing.
static func _haul(defs, data: Dictionary) -> String:
	var bits := []
	for kind in data.get("beasts", {}):
		var n := int(data.beasts[kind])
		bits.append("%d %s" % [n, animal_label(defs, String(kind)).to_lower() if n == 1 else Lazy.l("res://sim/systems/livestock.gd").plural(defs, String(kind))])
	var goods: Dictionary = data.get("taken", {})
	return ("%s%s" % [_items(defs, goods), ", and " if not goods.is_empty() and not bits.is_empty() else ""] if not goods.is_empty() else "") + Words.and_list(bits)


static func _items(defs, items: Dictionary) -> String:
	var bits := PackedStringArray()
	for k in items:
		if String(k).begins_with("animal:"):   # 0.50.3: an animal on the table ("animal:goat")
			bits.append("%d %s" % [int(items[k]), animal_label(defs, String(k).substr(7)).to_lower()])
			continue
		if String(k).contains("#"):   # 0.68: a written plan, by what it teaches ("1 plan: stone bridge")
			bits.append("%d %s" % [int(items[k]), Lazy.l("res://sim/systems/calligraphy.gd").label(defs, String(k).substr(String(k).find("#") + 1), int(items[k])).to_lower()])
			continue
		# 0.30: a trade's table names a grade as "spear+2" (Inventory.key): "1 fine spear".
		var id := String(k).get_slice("+", 0)
		var q := int(String(k).get_slice("+", 1)) if String(k).contains("+") else 0
		bits.append("%d %s%s" % [int(items[k]), ["", "good ", "fine "][clampi(q, 0, 2)], defs.item_words(id, int(items[k]))])
	return ", ".join(bits)


## 0.94 (the designer: "drinks from the well", not "from the water"): what a `satisfied` event's
## `from` names, in words: the ground's label (a stream, the reeds) or, for a well, the
## structure's ("well"); "water" when it is neither.
static func drank_from(defs, from: String) -> String:
	if from != "" and defs.has("terrain", from):
		return String(defs.get_def("terrain", from).get("label", "water")).to_lower()
	if from != "" and defs.has("structures", from):
		return String(defs.get_def("structures", from).get("label", "water")).to_lower()
	return "water"


static func disease_label(defs, id: String) -> String:
	return defs.get_def("diseases", id).get("label", id.replace("_", " ").capitalize())


## "a spear", "an iron axe": one of an item, in words.
static func _a_thing(defs, item: String) -> String:
	var label := String(defs.get_def("items", item).get("label", "something")).to_lower()
	return ("an " if label.left(1) in "aeiou" else "a ") + label


## 0.40: the site a search was made in, as said mid-sentence ("an old mill on the stream").
static func _site(defs, ev: Dictionary) -> String:
	var d: Dictionary = defs.get_def("structures", String(ev.data.get("site", "ruin")))
	return String(d.get("told_as", "a ruin"))


static func _an_item(defs, item: String) -> String:
	var label := String(defs.get_def("items", item).get("label", item)).to_lower()
	return ("an " if label.left(1) in ["a", "e", "i", "o", "u"] else "a ") + label


## 0.53: "an earth path", "a stone path".
static func _a_path(defs, kind: String) -> String:
	var w := String(defs.get_def("paths", kind).get("label", "path")).to_lower()
	return ("an " if w.substr(0, 1) in ["a", "e", "i", "o", "u"] else "a ") + w


## 0.64: "a ward, bulwark and a calming".
static func _and_words(parts: Array) -> String:
	var ls: Array = parts.map(func(p): return String(p))
	if ls.size() <= 1:
		return "".join(ls)
	return Words.and_list(ls)


## 0.64: "wool cloak", "fine spear" for an enchantment's event.
static func _ench_thing(defs, data: Dictionary) -> String:
	var item := String(data.get("item", ""))
	if not defs.has("items", item):
		return "thing"
	return Lazy.l("res://sim/systems/quality.gd").words(defs, item, int(data.get("q", 0)))


# --- 0.67: bands for a trip (sim/systems/trip.gd) ---------------------------------------------------

## 0.96: a skill's name mid-sentence ("oaksinging").
static func _skill(defs, sk: String) -> String:
	if sk.begins_with("plan:"):   # 1.0: a band sent for a building's plan (sim/systems/seek.gd)
		var b := sk.substr(5)
		return "how to build a %s" % String(defs.get_def("structures", b).get("label", b)).to_lower() if defs.has("structures", b) else "how to build something"
	return String(defs.get_def("skills", sk).get("label", sk)).to_lower() if sk != "" and defs.has("skills", sk) else "a skill"


## 0.96: a place's label as a trip carries it ("The hermitage" mid-sentence: "the hermitage").
static func _place_or(world, nm) -> String:
	var l := String(nm)
	return ("the " + l.substr(4)) if l.begins_with("The ") else (l if l != "" else "somewhere")


static func _trip_kind(d: Dictionary) -> String:
	return preload("res://sim/systems/trip.gd").kind_words(String(d.get("k", "")))


## 1.2: a load-carrier in words, "handcart" or "sumpter pack" (none named: "handcart", as before).
static func _carrier_word(defs, item: String) -> String:
	if item == "" or not defs.has("items", item):
		return "handcart"
	return String(defs.get_def("items", item).get("label", "handcart")).to_lower()


static func _items_or(defs, items) -> String:
	return "nothing" if not (items is Dictionary) or items.is_empty() else _items(defs, items)


## Why a place owed help (0.69): "for its protection", "for the levy", "as its ally".
static func defend_duty(k: String) -> String:
	return {"protector": "for its protection", "levy": "for the levy", "ally": "as its ally"}.get(k, "for help")


## 0.96: what a prospector found: "Hale of Brackenford found ore near Ashby, and brought 4 iron ore
## home." / "Brackenford's prospector, Hale, found nothing near Ashby: the tale was only a tale."
static func prospect_words(world, defs, d: Dictionary, a: String, who_id: int) -> String:
	var nm := String(d.get("nm", "out in the wilds"))
	var pl := String(d.get("place", ""))
	var npc: bool = who_id != world.pc and pl != ""
	if String(d.get("outcome", "")) == "found":
		var got := int(d.get("ore", 0))
		var dug := (", and brought %s home" % _items(defs, {"iron_ore": got})) if got > 0 else ""
		if npc:
			return "%s of %s found ore %s%s. The tale was true." % [a, _place(world, pl), nm, dug]
		return "%s found ore %s%s. The tale was true." % [a, nm, dug]
	if npc:
		return "%s's prospector, %s, found nothing %s: the tale was only a tale." % [_cap(_place(world, pl)), a, nm]
	return "%s found nothing %s: the tale was only a tale." % [a, nm]


## What came of a trip, in a few words.
static func trip_outcome_words(outcome: String, k := "") -> String:
	if outcome == "searched":   # 0.92: an exploring band (sim/systems/explore_trip.gd)
		return "the place searched"
	if outcome == "explored_far":
		return "back from scouting the land beyond the gate"
	if outcome == "hunted" and k in ["forage", "fish"]:   # 0.91: a foraging or fishing band's day out
		return "the foraging is in" if k == "forage" else "the catch is in"
	if outcome == "bridged":   # 1.5 (sim/systems/crossings.gd)
		return "a bridge stands there now"
	if outcome == "unbridged":
		return "the bridge isn't finished"
	if outcome == "hunted" and k == "quarry":   # 1.2: a work party home laden (sim/systems/parties.gd)
		return "home laden"
	return {"raided": "they came away with goods", "beaten_off": "driven off, nothing taken", "nothing_there": "nothing there to take",
			"traded": "goods traded", "no_deal": "nothing was traded", "traded_far": "back from beyond the gate with what was traded", "turned_back": "turned back at the gate", "at_gate": "at the gate, the land beyond a walk on",
			"hunted": "the hunt is in", "explored": "the place seen", "quiet": "nobody about", "beaten": "the band beaten",
			"scattered": "the band scattered", "bloodied": "the band bloodied, but it holds", "held": "the band holds",
			"called_off": "called off", "never_out": "never set out", "fell": "its leader fell", "long": "out too long, home they came",
			"gone": "nothing to go to", "away": "settled away", "done": "done",
			"tended": "the sick there seen to", "untended": "nobody there they could help",
			"found": "ore found, the tale true", "nothing": "nothing there, only a tale",   # 0.96: an ore tale looked into
			"learned": "learned it", "refused": "the teacher would not teach", "not_found": "nobody could point the way",   # 0.96: a teacher sought
			"kept": "they stood with them", "broken": "too late", "stood": "the band never came", "released": "sent home with thanks"}.get(outcome, outcome)


## 1.3 (zero_harvest): the toast for a round of the land that gave nothing.
static func made_nothing_words(_defs, _data: Dictionary) -> String:
	return "Nothing this time: the land here is worked hard. Better ground lies further off."


## 1.3 (charcoal_unattended): "The smelter has charred its firewood: 6 charcoal." / "...stopped
## charring: 2 charcoal made." / "...is full: 4 charcoal made, and it stopped charring."
static func char_words(defs, d: Dictionary) -> String:
	var what := "The %s" % String(defs.get_def("structures", String(d.get("type", ""))).get("label", "smelter")).to_lower()
	var made: String = defs.count_words("charcoal", int(d.get("n", 0))) if int(d.get("n", 0)) > 0 else "no charcoal"
	match String(d.get("why", "done")):
		"stopped":
			return "%s stopped charring: %s made." % [what, made]
		"full":
			return "%s's store is full: it stopped charring, %s made." % [what, made]
	return "%s has charred its firewood: %s." % [what, made]


## 1.7 (paid_lesson_says): what a paid lesson came to: "Medicine: 4 of 20 hours learned."
static func lesson_came_to(defs, d: Dictionary) -> String:
	var label := String(defs.get_def("skills", String(d.get("skill", ""))).get("label", "The lesson"))
	if int(d.get("need", 0)) > 0:
		return "%s: %d of %d hours learned." % [label, int(d.get("hours", 0)), int(d.need)]
	if int(d.get("now", 0)) > int(d.get("was", 0)):
		return "Lesson over. %s is now %d." % [label, int(d.now)]
	return "Lesson over. You're a little better at %s, still %d." % [label.to_lower(), int(d.get("now", 0))]
