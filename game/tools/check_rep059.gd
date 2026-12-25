extends SceneTree
## 0.59: reputation (sim/systems/repute.gd; playtest: "if I go around other villages healing people,
## I should get a reputation for healing people... if I steal shit, I get a reputation for
## stealing"). tests/test_rep059.py.
##   godot --headless --path game --script res://tools/check_rep059.gd -- [--playtest /abs/world8.json] [--only name ...]
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const News := preload("res://sim/systems/news.gd")
const Repute := preload("res://sim/systems/repute.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Doors := preload("res://sim/systems/doors.gd")
const Theft := preload("res://sim/systems/theft.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Asks := preload("res://sim/systems/asks.gd")
const Sight := preload("res://sim/systems/sight.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Building := preload("res://sim/systems/building.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const ReputeText := preload("res://view/repute_text.gd")
const NewsText := preload("res://view/news_text.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var playtest := ""

const DEFAULT := [
	"the_data_maps_existing_events", "a_deed_becomes_a_name", "names_grow_and_fade",
	"hearsay_sets_a_strangers_first_regard", "who_knows_you_is_only_nudged", "the_village_weighs_it",
	"casting_seen_is_a_name", "word_of_a_name_travels", "names_dont_crowd_out_the_news",
	"strangers_shun_a_bad_name", "nobody_attacks_on_hearsay", "a_thief_heard_of_finds_no_home",
	"a_healer_heard_of_is_asked_from_afar", "the_sick_walk_to_a_healer_they_have_heard_of",
	"a_village_short_of_hands_sends_for_a_helper", "the_words", "a_reload_is_the_same", "a_teachers_name_is_hard_won",
	"playtest_world_has_its_names",
]


func _initialize() -> void:
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	Lazy.warm()
	var names: Array = DEFAULT.duplicate()
	var raw: Array = Array(OS.get_cmdline_user_args())
	var at := raw.find("--only")
	if at >= 0:
		names = raw.slice(at + 1).filter(func(x): return not String(x).begins_with("--"))
	var failed := 0
	for n in names:
		var t := Time.get_ticks_msec()
		var why: String = call(n)
		print("%s %s (%d ms)%s" % ["PASS" if why == "" else "FAIL", n, Time.get_ticks_msec() - t, "" if why == "" else ": " + why])
		if why != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time   # (no offers to wait on)
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.name == name:
			return e
	return null


## The saved form, less when it was saved.
func _form(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	d.erase("save_seq")
	return Codec.to_json(d)


## `name`, made a stranger to `x` (no regard either way: they've never met).
func _stranger(w: World, name: String, x):
	var o = _who(w, name)
	w.opinions.erase(Vector2i(o.id, x.id))
	return o


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _piece(w: World, by, kind: String, n: int) -> Dictionary:
	return {"k": "repute", "p": Places.home_id(w, by), "t": w.time, "a": by.id, "nm": by.name, "s": kind, "n": n}


func _set_bent(w: World, place: String, theme: String) -> void:
	var pe = w.entities[w.place_ids[place]]
	var b := {}
	for th in Bent.ids(defs):
		b[th] = 50
	b[theme] = 650
	pe.ai[Bent.KEY] = b
	Bent._rev += 1


## Every source names an event the game writes, and every deed has a source.
func the_data_maps_existing_events() -> String:
	var c := Repute.cfg(defs)
	var written := {}
	for f in _gd_files("res://sim"):
		var text := FileAccess.get_file_as_string(f)
		var re := RegEx.create_from_string("record\\(\"([a-z_]+)\"")
		for m in re.search_all(text):
			written[m.get_string(1)] = true
		var re2 := RegEx.create_from_string("record\\(\"([a-z_]+)\" if [^\"]* else \"([a-z_]+)\"")   # (0.85: record("a" if yes else "b", ...))
		for m in re2.search_all(text):
			written[m.get_string(2)] = true
	var used := {}
	for s in c.sources:
		used[String(s.deed)] = true
		if not written.has(String(s.event)) and String(s.event) != "served":   # (served: the services branch writes it)
			return "no system writes \"%s\"" % s.event
	for d in c.deeds:
		if not used.has(String(d.id)):
			return "deed %s has no source" % d.id
	return ""


func _gd_files(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_gd_files(dir.path_join(d)))
	return out


## A healing written to the log becomes the healer's name, learned by the patient and their village.
func a_deed_becomes_a_name() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var bree = _who(w, "Bree")
	w.record("treated", [bree.id, hale.id], {"injury": "deep_cut", "by": hale.id})
	News.hour(w, defs)
	var n := Repute.strength(w, defs, hale, "healer")
	if n <= 0.0:
		return "Hale should have a name for healing"
	for o in Places.members(w, "brackenford"):
		if Repute.heard_as(w, o, hale.id, "healer") <= 0.0:
			return "%s of Brackenford should have heard" % o.name
	if Repute.heard_as(w, _who(w, "Wynn"), hale.id, "healer") > 0.0:
		return "Eastmere hasn't heard yet"
	# seeing to yourself, or doing it at home where it's 'away' only, is no deed of that kind
	w.time += 60
	w.record("built", [hale.id], {"structure": 1, "type": "hut", "thanked": 1, "place": "homestead"})
	News.hour(w, defs)
	if Repute.strength(w, defs, hale, "helper") > 0.0:
		return "building at home is no help to another village"
	w.time += 60
	w.record("built", [hale.id], {"structure": 1, "type": "hut", "thanked": 1, "place": "brackenford"})
	News.hour(w, defs)
	if Repute.strength(w, defs, hale, "helper") <= 0.0:
		return "building for Brackenford makes Hale a helper"
	return _problems(w)


## 0.68 (playtest: "lots of news of different people teaching what they know... raise the bar"):
## teaching your own village earns nothing; teaching beyond it is told only from the deed's own
## `least` (40, many lessons); and an old world's teaching names are halved once on load.
func a_teachers_name_is_hard_won() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var bree = _who(w, "Bree")
	var home_mate = null
	for o in Places.members(w, Places.home_id(w, hale)):
		if o != hale:
			home_mate = o
			break
	if home_mate != null:
		for i in 5:
			w.time += 3600
			w.record("taught", [hale.id, home_mate.id], {"skill": "medicine"})
		News.hour(w, defs)
		if Repute.strength(w, defs, hale, "teacher") > 0.0:
			return "teaching your own household earned a name"
	var lessons := 0
	while Repute.strength(w, defs, hale, "teacher") < 40.0 and lessons < 60:
		w.time += 3600
		w.record("taught", [hale.id, bree.id], {"skill": "medicine"})
		News.hour(w, defs)
		lessons += 1
		if Repute.strength(w, defs, hale, "teacher") < 40.0 and Repute.heard_as(w, bree, hale.id, "teacher") > 0.0:
			return "told as a teacher at %.1f, under the bar of 40" % Repute.strength(w, defs, hale, "teacher")
	print("  lessons beyond the village to be known as a teacher: %d" % lessons)
	if lessons < 10:
		return "a teacher's name came after only %d lessons" % lessons
	if Repute.heard_as(w, bree, hale.id, "teacher") <= 0.0:
		return "past the bar, the one taught should have heard"
	# an old world's names are halved, once
	var home = w.entities[w.homestead]
	home.ai.erase(Repute.TEACH_STAMP)
	var before := float(hale.ai.deeds.teacher[0])
	Repute.rescale_teachers(w, defs)
	Repute.rescale_teachers(w, defs)
	if absf(float(hale.ai.deeds.teacher[0]) - roundf(before * Repute.TEACH_KEEP)) > 0.5:
		return "the old name should be halved once: %s -> %s" % [before, hale.ai.deeds.teacher[0]]
	return _problems(w)


## Repeated deeds make it stronger (never past full); unrenewed it fades over fade_days..fade_days_full.
func names_grow_and_fade() -> String:
	var w := _world()
	var c := Repute.cfg(defs)
	var hale = _who(w, "Hale")
	var bree = _who(w, "Bree")
	var last := 0.0
	for i in 30:
		Repute.deed(w, defs, hale, "healer", 9.0, "brackenford", bree, false, w.time, null)
		var n := Repute.strength(w, defs, hale, "healer")
		if n < last or n > float(c.full):
			return "grows and stays within full (%s after %s)" % [n, last]
		last = n
	if last < 90.0:
		return "thirty healings make a strong name (%s)" % last
	w.time += int(float(c.fade_days_full) * 0.5) * Clock.DAY
	var half := Repute.strength(w, defs, hale, "healer")
	if half <= 0.0 or half >= last:
		return "half faded after half its days (%s)" % half
	if not News.fresh(w, bree.ai.news.filter(func(it): return it.k == "repute")[0]):
		return "still told"
	w.time += int(float(c.fade_days_full) * 0.6) * Clock.DAY
	if Repute.strength(w, defs, hale, "healer") > 0.0:
		return "faded to nothing"
	if News.fresh(w, bree.ai.news.filter(func(it): return it.k == "repute")[0]):
		return "a faded name isn't told"
	# a weak name fades sooner
	var w2 := _world()
	var hale2 = _who(w2, "Hale")
	Repute.deed(w2, defs, hale2, "healer", 9.0, "", null, false, w2.time, null)
	var n1 := Repute.strength(w2, defs, hale2, "healer")
	var days := float(c.fade_days) + (float(c.fade_days_full) - float(c.fade_days)) * n1 / float(c.full)
	w2.time += (int(days) + 1) * Clock.DAY
	if Repute.strength(w2, defs, hale2, "healer") > 0.0 or days > float(c.fade_days) + 10.0:
		return "one healing is forgotten within about %d days (%.0f)" % [int(c.fade_days), days]
	return ""


## Someone who has never met the doer starts from what they've heard, within first_most, and works it
## out again as they hear more; after a chat they know them.
func hearsay_sets_a_strangers_first_regard() -> String:
	var w := _world()
	var c := Repute.cfg(defs)
	var pc := w.pc_entity()
	var wynn = _stranger(w, "Wynn", pc)
	News.learn(w, wynn, _piece(w, pc, "healer", 40), _who(w, "Aldith").id)
	var r1 := Social.opinion(w, wynn.id, pc.id)
	if r1 <= 0.0 or r1 > float(c.first_most):
		return "a healer heard of: %s" % r1
	if not Repute.by_hearsay(wynn, pc.id):
		return "known by hearsay"
	News.learn(w, wynn, _piece(w, pc, "giver", 60), -1)
	var r2 := Social.opinion(w, wynn.id, pc.id)
	if r2 <= r1:
		return "more good word warms them more (%s -> %s)" % [r1, r2]
	News.learn(w, wynn, _piece(w, pc, "thief", 100), -1)
	var r3 := Social.opinion(w, wynn.id, pc.id)
	if r3 >= r2:
		return "a thief's name cools them (%s -> %s)" % [r2, r3]
	for k in ["helper", "provider", "host", "protector", "true_to_word", "band_breaker"]:
		News.learn(w, wynn, _piece(w, pc, k, 100), -1)
	if Social.opinion(w, wynn.id, pc.id) > float(c.first_most) + 0.001:
		return "hearsay alone stops at %d (%s)" % [int(c.first_most), Social.opinion(w, wynn.id, pc.id)]
	Social.chatted(w, defs, wynn.id, pc.id)
	if Repute.by_hearsay(wynn, pc.id):
		return "after a chat they have met"
	return _problems(w)


func who_knows_you_is_only_nudged() -> String:
	var w := _world()
	var c := Repute.cfg(defs)
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var before := Social.opinion(w, hale.id, pc.id)
	News.learn(w, hale, _piece(w, pc, "healer", 100), -1)
	var after := Social.opinion(w, hale.id, pc.id)
	if after - before <= 0.0 or after - before > float(c.nudge_most) + 0.001:
		return "a point or two (%s -> %s)" % [before, after]
	var p := _piece(w, pc, "healer", 100)
	p.t = w.time + 60
	w.time += 60
	News.learn(w, hale, p, -1)   # fresher word of the same name: no second nudge
	if absf(Social.opinion(w, hale.id, pc.id) - after) > 0.001:
		return "once a piece"
	return ""


## The listener's village weighs it: a caster is welcome among casters and not among haters of magic.
func the_village_weighs_it() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_set_bent(w, "eastmere", "anti_magic")
	_set_bent(w, "brackenford", "magic")
	var wynn = _who(w, "Wynn")
	var orrin = _who(w, "Orrin")
	var cast := Repute.value(w, defs, wynn, "caster", 80.0)
	var warm := Repute.value(w, defs, orrin, "caster", 80.0)
	if cast >= 0.0 or warm <= 0.0:
		return "anti-magic %s, casters %s" % [cast, warm]
	_set_bent(w, "eastmere", "hunting")
	if Repute.value(w, defs, wynn, "hunter", 80.0) <= Repute.value(w, defs, orrin, "hunter", 80.0):
		return "a hunting village prizes a hunter"
	if Repute.value(w, defs, wynn, "dark", 80.0) >= 0.0 or Repute.value(w, defs, orrin, "dark", 80.0) >= 0.0:
		return "a dark name counts against you everywhere"
	return ""


## A cast seen by someone near is a caster's name; nobody near, no name.
func casting_seen_is_a_name() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	hale.pos = pc.pos + Vector2i(2, 0)
	hale.tier = 1
	hale.action = null
	for i in 5:   # (one cast is nothing to speak of: a name from `least`)
		w.time += 60
		w.record("cast", [pc.id], {"spell": "glimmer", "kind": "utility", "target": -1, "need": "rest", "drain": 5.0})
	News.hour(w, defs)
	if Repute.heard_as(w, hale, pc.id, "caster") <= 0.0:
		return "Hale saw it"
	if Repute.heard_as(w, _who(w, "Orrin"), pc.id, "caster") > 0.0:
		return "Orrin didn't"
	return ""


## A chat passes names besides the news; a household's evening shares them; a trader carries them.
func word_of_a_name_travels() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	var bree = _who(w, "Bree")
	var wynn = _who(w, "Wynn")
	News.learn(w, orrin, _piece(w, pc, "healer", 50), -1)
	Social.chatted(w, defs, orrin.id, wynn.id)
	if Repute.heard_as(w, wynn, pc.id, "healer") <= 0.0:
		return "told in a chat"
	var aldith = _who(w, "Aldith")
	w.time = (w.time / Clock.DAY) * Clock.DAY + News.EVENING_HOUR * Clock.HOUR
	News._evening(w, defs)
	if Repute.heard_as(w, aldith, pc.id, "healer") <= 0.0:
		return "shared of an evening at Eastmere"
	if Repute.heard_as(w, bree, pc.id, "healer") <= 0.0:
		return "shared at Brackenford"
	return ""


## Names are carried besides the news: a full head of news keeps its news, and of names its strongest.
func names_dont_crowd_out_the_news() -> String:
	var w := _world()
	var c := Repute.cfg(defs)
	var wynn = _who(w, "Wynn")
	wynn.ai["news"] = []
	for i in News.MAX_CARRIED:
		News.learn(w, wynn, {"k": "born", "p": "eastmere", "t": w.time - i * 60, "a": -1, "nm": "x%d" % i, "s": "y%d" % i}, -1)
	var people := w.living_people().filter(func(o): return o.kind == "person" and o.id != wynn.id)
	for i in mini(people.size(), int(c.carried) + 3):
		News.learn(w, wynn, _piece(w, people[i], "healer", 10 + i), -1)
	var news := 0
	var names := 0
	for it in wynn.ai.news:
		if it.k == "repute":
			names += 1
		else:
			news += 1
	if news != News.MAX_CARRIED or names > int(c.carried):
		return "news %d of %d, names %d (at most %d)" % [news, News.MAX_CARRIED, names, int(c.carried)]
	if names == int(c.carried) and Repute.heard_as(w, wynn, people[0].id, "healer") > 0.0 and people.size() > int(c.carried):
		return "the weakest name goes first"
	return ""


## A stranger who has heard ill of you: no talk, no trade, the door shut, the store watched.
func strangers_shun_a_bad_name() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var wynn = _stranger(w, "Wynn", pc)
	for o in Places.members(w, "eastmere"):
		_stranger(w, o.name, pc)
	Repute.deed(w, defs, pc, "thief", 100.0, "", null, false, w.time, null)
	for o in Places.members(w, "eastmere"):
		News.learn(w, o, _piece(w, pc, "thief", 90), -1)
	if not Repute.shuns(w, defs, wynn, pc):
		return "Wynn shuns a thief heard of (regard %s)" % Social.opinion(w, wynn.id, pc.id)
	pc.pos = wynn.pos + Vector2i(1, 0)
	var said := Requests.ask(w, defs, pc, wynn, "chat")
	if not said.contains("We've heard about you"):
		return "chat: %s" % said
	if not Trade.refusal(w, defs, pc, wynn).contains("get out of here"):
		return "trade: %s" % Trade.refusal(w, defs, pc, wynn)
	for row in Requests.options(w, defs, pc, wynn):
		if String(row[2]) == "":
			return "%s offered to someone who shuns you" % row[0]
	var hut = null
	for s in w.structures:
		if int(defs.get_def("structures", s.type).get("capacity", 0)) > 0 and Doors.household(w, defs, s) == "eastmere":
			hut = s
	if hut == null or String(Doors.door(w, defs, hut, pc).why) not in ["shunned", "shut"] or bool(Doors.door(w, defs, hut, pc).open):
		return "the door shut (%s)" % (Doors.door(w, defs, hut, pc) if hut != null else "no hut")
	var at: Vector2i = wynn.pos + Vector2i(10, 0)
	var seen: Array = Theft.watchers(w, "eastmere", at, pc.id)[0]
	if not seen.has(wynn):
		return "a thief they've heard of is seen from %d tiles" % Repute.watch_tiles(defs)
	# someone who has met you judges you as before
	var orrin = _who(w, "Orrin")
	if Repute.shuns(w, defs, orrin, pc):
		return "Orrin knows you and doesn't shun on hearsay"
	return _problems(w)


## Strangers only shun: no grudge, no fight on hearsay, however bad the name.
func nobody_attacks_on_hearsay() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Repute.deed(w, defs, pc, "killer", 100.0, "", null, false, w.time, null)
	for o in w.living_people():
		if o.id != pc.id:
			News.learn(w, o, _piece(w, pc, "killer", 100), -1)
	var bonds_before := w.bonds.size()
	for n in ["food", "water", "warmth", "rest"]:
		pc.needs[n] = 100.0
	Sim.run(w, defs, 6 * Clock.HOUR)
	for b in w.bonds:
		if String(b.type) == "grudge" and int(b.b) == pc.id:
			return "a grudge from hearsay"
	for ev in w.events:
		if String(ev.kind) in ["engaged", "set_upon", "assaulted"] and ev.who.size() > 1 and int(ev.who[1]) == pc.id:
			return "%s on hearsay" % ev.kind
	return _problems(w)


## PC parity: a villager thief heard of is shunned, and finds no village that would have them.
func a_thief_heard_of_finds_no_home() -> String:
	var w := _world()
	var bree = _who(w, "Bree")
	Repute.deed(w, defs, bree, "thief", 100.0, "", null, false, w.time, null)
	for o in Places.members(w, "eastmere"):
		News.learn(w, o, _piece(w, bree, "thief", 100), -1)
	if not Repute.shunned_at(w, defs, bree, "eastmere", Places.members(w, "eastmere")):
		return "Eastmere shuns Bree"
	var b := Moving.better_place(w, defs, bree, {})
	if String(b.get("to", "")) == "eastmere":
		return "Bree shouldn't move to Eastmere"
	return ""


func _case(cs: Array, k: String, who: int) -> Dictionary:
	for c in cs:
		if String(c.k) == k and int(c.who) == who:
			return c
	return {}


## A household asking for healing reaches a healer it has heard of from anywhere, and weighs them more.
func a_healer_heard_of_is_asked_from_afar() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.skills["medicine"] = 6.0
	var corbin = _who(w, "Corbin")
	var aldith = _who(w, "Aldith")
	Disease.fall_ill(w, defs, corbin, "fever")
	var c := _case(Sight.cases(w, defs, null), "sick", corbin.id)
	if c.is_empty():
		return "(Corbin should read sick)"
	var listed := func() -> float:
		for r in Asks.candidates(w, defs, aldith, c):
			if r[0] == pc:
				return float(r[1])
		return 0.0
	if listed.call() > 0.0:
		return "(the check wants the player beyond reach of Eastmere: %s)" % listed.call()
	News.learn(w, aldith, _piece(w, pc, "healer", 60), -1)
	var wt: float = listed.call()
	if wt <= 0.0:
		return "a healer heard of is asked from beyond reach"
	return ""


## Asked by name from beyond sight, the sick walk to the healer's home to ask in person.
func the_sick_walk_to_a_healer_they_have_heard_of() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.skills["medicine"] = 6.0
	var corbin = _who(w, "Corbin")
	var aldith = _who(w, "Aldith")
	Disease.fall_ill(w, defs, corbin, "fever")
	var c := _case(Sight.cases(w, defs, null), "sick", corbin.id)
	News.learn(w, aldith, _piece(w, pc, "healer", 60), -1)
	var s := Asks.state(w)
	s.b = 200
	s.at = -Clock.DAY
	Asks._ask_player(w, defs, s, aldith, c)
	if pc.ai.has("petition"):
		return "word isn't sent: they come"
	var seeker = corbin if corbin.ai.has("calling") else (aldith if aldith.ai.has("calling") else null)
	if seeker == null or not seeker.ai.calling.has("seek"):
		return "someone sets out to ask"
	for h in 16:
		for n in ["food", "water", "warmth", "rest"]:
			pc.needs[n] = 100.0
		Sim.run(w, defs, Clock.HOUR)
		if pc.ai.has("petition"):
			break
	if not pc.ai.has("petition"):
		return "%s should have arrived and asked (at %s, the player at %s)" % [seeker.name, seeker.pos, pc.pos]
	var came := w.events.filter(func(ev): return ev.kind == "sought_out" and int(ev.who[0]) == seeker.id)
	if came.is_empty():
		return "%s asked in person (the petition from %s)" % [seeker.name, pc.ai.petition.get("nm", "?")]
	return _problems(w)


## A village with a plan short of hands sends someone who has heard of the player as a helper.
func a_village_short_of_hands_sends_for_a_helper() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var area := Places.area(w, "brackenford")
	var placed := false
	for y in range(area.position.y + 2, area.end.y - 3):
		for x in range(area.position.x + 2, area.end.x - 3):
			if Building.place(w, defs, "hut", Vector2i(x, y)) == "":
				placed = true
				break
		if placed:
			break
	if not placed:
		return "(no room for a hut plan at Brackenford)"
	for o in Places.members(w, "brackenford"):
		News.learn(w, o, _piece(w, pc, "helper", 80), -1)
	var sent = null
	for d in 40:
		Repute.morning(w, defs)
		for o in Places.members(w, "brackenford"):
			if o.ai.has("calling") and o.ai.calling.has("seek"):
				sent = o
		if sent != null:
			break
	if sent == null:
		return "someone is sent within 40 mornings"
	for h in 12:
		for n in ["food", "water", "warmth", "rest"]:
			pc.needs[n] = 100.0
		Sim.run(w, defs, Clock.HOUR)
		if pc.ai.has("offer"):
			break
	if not pc.ai.has("offer") or String(pc.ai.offer.what) != "help_me":
		return "%s should have come to ask for a hand (%s)" % [sent.name, pc.ai.get("offer")]
	return _problems(w)


func the_words() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Repute.deed(w, defs, pc, "healer", 60.0, "", null, false, w.time, null)
	Repute.deed(w, defs, pc, "thief", 30.0, "", null, false, w.time, null)
	for o in Places.members(w, "brackenford"):
		News.learn(w, o, _piece(w, pc, "healer", 60), -1)
	News.learn(w, _stranger(w, "Wynn", pc), _piece(w, pc, "thief", 30), -1)
	var lines := ReputeText.known_lines(w, defs, pc)
	var all := " / ".join(PackedStringArray(lines.map(func(r): return String(r[0]))))
	if not all.contains("Brackenford") or not all.contains("as a healer") or not all.contains("Eastmere") or not all.contains("steal"):
		return "what people say: %s" % all
	var pl := ReputeText.place_lines(w, defs, "brackenford", pc)
	if pl.is_empty() or not String(pl[0][0]).contains("healer"):
		return "Brackenford's line: %s" % [pl]
	var g := ReputeText.greeting(w, defs, _who(w, "Wynn"), pc)
	if g.is_empty():
		return "Wynn says something of it"
	var piece: String = NewsText.words(w, defs, _piece(w, pc, "healer", 60), pc)
	if not piece.contains("heals the sick"):
		return "the piece: %s" % piece
	print("  ", all, " | ", pl[0][0], " | Wynn: ", g[0], " | ", piece)
	return ""


## A save and a load keep names, hearsay and what people carry; the log isn't read twice.
func a_reload_is_the_same() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var bree = _who(w, "Bree")
	w.record("treated", [bree.id, hale.id], {"injury": "deep_cut", "by": hale.id})
	News.hour(w, defs)
	News.learn(w, _who(w, "Wynn"), _piece(w, pc, "healer", 40), -1)
	var a := _form(w)
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if r.world == null:
		return "reload: %s" % [r]
	var b := _form(r.world)
	if a != b:
		return "the reloaded world saves the same"
	return ""


## The player's world (0.58.0, day 172): the log seeds Yara's names once on load.
func playtest_world_has_its_names() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no world given: --playtest)")
		return ""
	var r := Store.read_world_file(playtest, defs)
	var w: World = r.world
	if w == null:
		return "load: %s" % r.error
	w._defs = defs
	var pc := w.pc_entity()
	var named := []
	for k in Repute.kinds(defs):
		if Repute.strength(w, defs, pc, k) >= float(Repute.cfg(defs).least):
			named.append(k)
	for k in ["healer", "helper", "giver", "crafter"]:
		if not k in named:
			return "Yara should be known as %s (has %s)" % [k, named]
	var lines := ReputeText.known_lines(w, defs, pc)
	for l in lines:
		print("  · ", l[0])
	var a := _form(w)
	var r2 := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	var b := _form(r2.world)
	if b != a:
		var i := 0
		while i < mini(a.length(), b.length()) and a[i] == b[i]:
			i += 1
		return "the log is read once: a reload is the same (first difference at %d: ...%s... / ...%s...)" % [i, a.substr(maxi(0, i - 150), 220), b.substr(maxi(0, i - 150), 220)]
	for n in ["food", "water", "warmth", "rest"]:
		pc.needs[n] = 100.0
	Sim.run(w, defs, 12 * Clock.HOUR)
	return _problems(w)
