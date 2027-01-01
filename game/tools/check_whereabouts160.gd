extends SceneTree
## 1.6 (village_whereabouts): where the villages are is something people know and pass on (sim/systems/whereabouts.gd).
## Check names (`check_whereabouts160.gd::<name>`) are the asks ledger's proof. On worlds with made maps:
##  - who_knows_the_way: a grown villager knows the villages nearest theirs and not the furthest; whoever has been
##    somewhere knows it from then on, tells it in a chat, and all their household know it of an evening;
##  - asking_says_about_where: asked what's new, even a stranger says where one village is: about where (never
##    exactly, never further out than the most), which way and how long a walk in words, marked on the land map,
##    the count on the button right, kept in a save, and never news a second time;
##  - a_caravan_goes_where_somebody_knows: a band is offered only the places somebody at home or in the band knows
##    the way to; it is set, and they say where that is; the band's flag stands where they were told; once the
##    furthest has been told of, it is offered too; other villages' own trips are as they were;
##  - seen_it_is_known: once its middle has been in view the mark goes, and the flag stands at the place itself;
##  - it_gets_about: worlds left to themselves: housemates tell the player by the first evening, and within a season people have
##    learned the way to places on their own.
##   godot --headless --path game --script res://tools/check_whereabouts160.gd [-- --only NAME]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Args := preload("res://tools/args.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Places := preload("res://sim/systems/places.gd")
const Explore := preload("res://sim/systems/explore.gd")
const News := preload("res://sim/systems/news.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Social := preload("res://sim/systems/social.gd")
const Whereabouts := preload("res://sim/systems/whereabouts.gd")
const NewsText := preload("res://view/news_text.gd")

const UTC := "2026-12-31T00:00:00Z"
const NAMES := ["who_knows_the_way", "asking_says_about_where", "a_caravan_goes_where_somebody_knows", "seen_it_is_known", "it_gets_about"]
const SEEDS := [5, 11]
const LEFT_DAYS := 15

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in NAMES:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


var _kept := {}   # seed -> the world as made, saved: a new one from it each time (making the land is the slow part)

func _made(p_seed: int):
	if not _kept.has(p_seed):
		var m := World.new()
		m.found(defs, p_seed, UTC, true, {"map": "made"})
		m._defs = defs
		_kept[p_seed] = Codec.to_json(Codec.to_dict(m, defs, "t"))
	var w = Codec.from_dict(JSON.parse_string(_kept[p_seed]), defs).world
	w._defs = defs
	return w


## The other lived-in villages, nearest to the player's own first.
func _others(w) -> Array:
	var home := Places.home_id(w, w.pc_entity())
	var ids := []
	for p in w.map.places:
		if String(p.id) != home and w.place_ids.has(String(p.id)) and not Places.members(w, String(p.id)).is_empty():
			ids.append(String(p.id))
	return Whereabouts._by_distance(w, ids, Places.area(w, home).get_center())


func _grown(w, pid: String) -> Array:
	return Places.members(w, pid).filter(func(m): return m.kind == "person" and m.id != w.pc)


func who_knows_the_way() -> String:
	for s in SEEDS:
		var w = _made(s)
		var home := Places.home_id(w, w.pc_entity())
		var others := _others(w)
		if others.size() < 4:
			return "seed %d: only %d other villages" % [s, others.size()]
		var far: String = others[-1]
		var folk := _grown(w, home)
		for m in folk:
			if not Whereabouts.knows_way(w, m, others[0]) or not Whereabouts.knows_way(w, m, others[1]) or Whereabouts.knows_way(w, m, far):
				return "seed %d: %s knows %s, nearest first %s" % [s, m.name, Whereabouts.ways_of(w, m), others]
		var e = folk[0]
		Whereabouts.been(w, [e], far)
		if not Whereabouts.knows_way(w, e, far):
			return "been there, and doesn't know the way"
		var them = _grown(w, others[1])[0]
		if Whereabouts.knows_way(w, them, far):
			them = _grown(w, others[2])[0]
		if not Whereabouts.knows_way(w, them, far):
			var tries := 0
			while tries < others.size() and not Whereabouts.knows_way(w, them, far):
				News.chatted(w, defs, e, them)
				tries += 1
			if not Whereabouts.knows_way(w, them, far):
				return "seed %d: %d chats and never told of %s: knows %s" % [s, tries, far, them.ai.get("ways", [])]
		if folk.size() > 1:
			Whereabouts.shared(w, folk)
			if not folk.all(func(m): return Whereabouts.knows_way(w, m, far)):
				return "the household never heard of it of an evening"
	return ""


func _ask(w, who) -> int:
	who.action = null
	w.pc_entity().pos = who.pos + Vector2i(1, 0)
	return News.ask(w, defs, w.pc_entity(), who)


func asking_says_about_where() -> String:
	for s in SEEDS:
		var w = _made(s)
		var pc = w.pc_entity()
		var others := _others(w)
		var began: Array = others.filter(func(p): return Whereabouts.known(w, defs, p))
		if began.size() > 1 or not began.all(func(p): return Whereabouts.seen(w, defs, p)):   # (one next door may be in sight of home)
			return "seed %d: a new character knows where %s are" % [s, began]
		var who = _grown(w, others[2])[0]
		who.pos = Places.area(w, others[2]).get_center() if who.pos == null else who.pos
		w.opinions.erase(Vector2i(who.id, pc.id))
		var untold := Whereabouts.untold(w, defs, who)
		if untold.is_empty() or untold[0] != others[2]:
			return "first of all where they are from: %s, of %s" % [untold, others[2]]
		var counted := News.untold(w, who, pc).size()
		if counted < untold.size():
			return "the count on the button leaves them out: %d, %s" % [counted, untold]
		var n := _ask(w, who)
		var marks := Whereabouts.unseen(w, defs)
		if n < 1 or marks.is_empty():
			return "seed %d: a stranger asked says where one village is: told %d, marked %s" % [s, n, marks]
		var pid := String(marks[0].p)
		var at := Vector2i(int(marks[0].x), int(marks[0].y))
		var out: float = (at - Places.area(w, pid).get_center()).length()
		if out < 1.0 or out > Whereabouts.OUT_MOST + 1.0:
			return "seed %d: %s is marked %.1f tiles out" % [s, pid, out]
		if Whereabouts.spot(w, defs, pid) != at:
			return "taken to be where they were told"
		var it: Dictionary = pc.ai.news.filter(func(x): return String(x.k) == "way" and String(x.p) == pid)[0]
		var words := NewsText.words(w, defs, it, pc)
		print("  %s (%.0f tiles out)" % [words, out])
		if not Places.label(w, pid) in words or not (" hour" in words or "close by" in words):
			return "which way and how far: " + words
		var r = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs).world
		if Whereabouts.unseen(r, defs) != marks:
			return "kept in a save: %s, was %s" % [Whereabouts.unseen(r, defs), marks]
		var guard := 0
		while not Whereabouts.untold(w, defs, who).is_empty() and guard < 40:
			_ask(w, who)
			guard += 1
		if not Whereabouts.untold(w, defs, who).is_empty():
			return "asked until they had no more to say: still %s" % [Whereabouts.untold(w, defs, who)]
		if News.untold(w, who, pc).any(func(x): return String(x.k) == "way") or Whereabouts.tell(w, defs, who, 9) != 0:
			return "told, it is news again"
		w.time += (int(News.KEEP_DAYS.way) + 5) * Clock.DAY
		if Whereabouts.unseen(w, defs).size() < marks.size():
			return "the mark stays until the place is seen"
	return ""


func a_caravan_goes_where_somebody_knows() -> String:
	for s in SEEDS:
		var w = _made(s)
		var pc = w.pc_entity()
		var others := _others(w)
		var far: String = others[-1]
		var to := Trip.targets(w, defs, pc, "trade").filter(func(t): return not t.has("far")).map(func(t): return String(t.to))
		if far in to or to.is_empty():
			return "seed %d: offered %s, the furthest is %s" % [s, to, far]
		if not Trip.targets(w, defs, pc, "raid").all(func(t): return String(t.to) in to):
			return "a raid is offered places a caravan isn't"
		if Trip.set_refusal(w, defs, pc, "trade", far) == "":
			return "a caravan sent to a place nobody knows the way to"
		var pid := String(to[0])
		var msg: String = Commands.apply(w, defs, {"type": "trip_set", "k": "trade", "to": pid})
		if msg != "":
			return "set: " + msg
		var marks := Whereabouts.unseen(w, defs)
		if not Whereabouts.seen(w, defs, pid):
			if marks.size() != 1 or String(marks[0].p) != pid:
				return "seed %d: somebody at home says where %s is: %s" % [s, pid, marks]
			var fl: Dictionary = Trip.flags(w)[0]
			if Vector2i(int(fl.x), int(fl.y)) != Vector2i(int(marks[0].x), int(marks[0].y)):
				return "the flag gives away where it is: %s, told %s" % [fl, marks]
		Commands.apply(w, defs, {"type": "trip_cancel"})
		if Trip.band_of(w, pc) != null:
			return "called off"
		News.learn(w, pc, Whereabouts.piece(w, far), _grown(w, others[0])[0].id)
		if not Trip.targets(w, defs, pc, "trade").any(func(t): return String(t.to) == far):
			return "told of %s, it can be gone to" % far
		var head = _grown(w, others[0])[0]
		if head.pos == null:
			head.pos = Places.area(w, others[0]).get_center()
		if Whereabouts.reachable(w, defs, head).size() != w.map.places.size():
			return "another village's own trips are kept from places"
	return ""


func seen_it_is_known() -> String:
	var w = _made(SEEDS[0])
	var pc = w.pc_entity()
	var near: String = _others(w)[0]
	News.learn(w, pc, Whereabouts.piece(w, near), -1)
	if Whereabouts.unseen(w, defs).size() != 1:
		return "marked: %s" % [Whereabouts.unseen(w, defs)]
	var msg: String = Commands.apply(w, defs, {"type": "trip_set", "k": "trade", "to": near})
	if msg != "":
		return msg
	var c: Vector2i = Places.area(w, near).get_center()
	Explore.reveal(w, defs, c, 6)
	if not Whereabouts.unseen(w, defs).is_empty() or Whereabouts.spot(w, defs, near) != c:
		return "seen, and still a rumour: %s" % [Whereabouts.unseen(w, defs)]
	var tr: Dictionary = Trip.state(Trip.band_of(w, pc))
	var fl: Dictionary = Trip.flags(w)[0]
	if int(fl.x) != int(tr.x) or int(fl.y) != int(tr.y):
		return "the flag is at the place itself: %s, %s" % [fl, tr]
	return ""


## Nothing set up: a day lived with the player standing at home, and in another world a season gone by, day by day.
func it_gets_about() -> String:
	var w = _made(SEEDS[0])
	var from: int = w.time
	while w.time < from + Clock.DAY and Whereabouts.unseen(w, defs).is_empty():
		Sim.run(w, defs, Clock.HOUR)
		var pc = w.pc_entity()
		for id in pc.needs:
			pc.needs[id] = 100.0
		pc.hp = pc.hp_max
	var told := Whereabouts.unseen(w, defs)
	print("  after %.1f days the player has been told of %s" % [float(w.time - from) / Clock.DAY, told.map(func(t): return Places.label(w, String(t.p)))])
	if told.is_empty():
		return "nobody at home said where anywhere is"
	for s in SEEDS:
		w = _made(s)
		var most := 0
		for d in LEFT_DAYS:
			Chronicle.day(w, defs)
			most = maxi(most, _know_further(w))
		print("  seed %d: after %d days %d of %d people know the way somewhere further" % [s, LEFT_DAYS, most, w.living_people().size()])
		if most == 0:
			return "seed %d: nobody learned the way anywhere in %d days" % [s, LEFT_DAYS]
	return ""


func _know_further(w) -> int:
	return w.living_people().filter(func(e): return e.kind == "person" and e.ai.has("ways")).size()
