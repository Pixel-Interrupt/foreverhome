extends SceneTree
## 0.97: every place is a village (the designer, 2026-12-11: "Drop the 'Homestead' concept: every
## place is a village, interchangeable... Title screen line: 'The village will outlive you'").
## No shown text says "homestead": the title and credits, every Help page, the event sentences,
## the life stories, the news, what you see of who needs you, the away card and the history's
## title, on a fresh world, a made one, and the designer's (`FH_PLAYTEST_WORLD`). A starting place
## with no name of its own is named once (in its culture's style, by a hash: no draw on world.rng)
## and keeps it across a reload; a placeholder name ("the homestead") is named on load, once.
##   godot --headless --path game --script res://tools/check_village097.gd [-- --only <scenario>]
const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Villages := preload("res://sim/systems/villages.gd")
const Places := preload("res://sim/systems/places.gd")
const Tongues := preload("res://sim/systems/tongues.gd")
const Sight := preload("res://sim/systems/sight.gd")
const Help := preload("res://view/help.gd")
const EventText := preload("res://view/event_text.gd")
const LifeStory := preload("res://view/life_story.gd")
const NewsText := preload("res://view/news_text.gd")
const SightText := preload("res://view/sight_text.gd")
const AwaySummary := preload("res://view/away_summary.gd")
const Args := preload("res://tools/args.gd")

var defs
var failed := 0

const SCENARIOS := ["the_title_and_credits_say_village", "help_never_says_homestead", "a_fresh_world_never_says_homestead",
		"a_made_world_never_says_homestead", "the_start_place_is_named_once", "a_placeholder_is_named_on_load_once",
		"naming_moves_no_draw_and_follows_culture", "the_scribes_skip_only_the_players_home", "the_designers_world"]


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(args.get("only", ""))
	for n in SCENARIOS:
		if only != "" and n != only:
			continue
		var msg: String = call(n)
		if msg != "":
			failed += 1
		print(("PASS " if msg == "" else "FAIL ") + n + ("" if msg == "" else ": " + msg))
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(s := 7, opts := {}) -> World:
	var w := World.new()
	w.found(defs, s, "2026-01-01T00:00:00Z", true, opts)
	return w


## The first piece of text in `texts` that says homestead, or "".
func _says_homestead(texts) -> String:
	for t in texts:
		if String(t).to_lower().contains("homestead"):
			return String(t)
	return ""


## Everything a player reads of this world that names places: event and history sentences, life
## stories (the player's and up to `stories` others), the player's news, the cases they see, the
## away card at home, every place's label and name, and the history's title.
func _shown(w, stories := 40, last_events := 4000) -> Array:
	var out := []
	for ev in w.homestead_history:
		out.append(EventText.sentence(ev, w, defs))
	var evs: Array = w.events
	for i in range(maxi(0, evs.size() - last_events), evs.size()):
		out.append(EventText.sentence(evs[i], w, defs))
	var ids := [w.pc]
	for id in w.entity_ids():
		if ids.size() > stories:
			break
		var e = w.entities[id]
		if e.kind == "person" and id != w.pc:
			ids.append(id)
	for id in ids:
		out.append_array(Array(LifeStory.story(w, defs, int(id))))
	var pc = w.pc_entity()
	if pc != null:
		for it in pc.ai.get("news", []):
			if it is Dictionary:
				out.append(NewsText.words(w, defs, it, pc))
		for c in Sight.cases(w, defs, pc):
			out.append(SightText.case_line(w, defs, c))
	var home := Villages.line_home(w)
	out.append_array(Array(AwaySummary.lines(w, defs, w.time - 3 * Clock.DAY, home)))
	out.append("History · %s" % Villages.name_of(w, home))
	for p in w.map.places:
		out.append(Places.label(w, String(p.id)))
		out.append(Villages.name_of(w, String(p.id)))
	return out


func the_title_and_credits_say_village() -> String:
	for f in ["res://view/title_screen.gd", "res://view/credits_screen.gd"]:
		var src := FileAccess.get_file_as_string(f)
		if not src.contains("The village will outlive you."):
			return "%s lacks the line" % f
		if src.to_lower().contains("homestead will outlive"):
			return "%s still says the homestead will outlive you" % f
	return ""


func help_never_says_homestead() -> String:
	var n := 0
	for g in Help.GROUPS:
		for k in g[1]:
			n += 1
			var t := Help.text(String(k), defs)
			if t.to_lower().contains("homestead"):
				var at := t.to_lower().find("homestead")
				return "Help %s: ...%s..." % [k, t.substr(maxi(0, at - 60), 120)]
	for k in Help.TITLES:
		if String(Help.TITLES[k]).to_lower().contains("homestead"):
			return "a Help title: %s" % Help.TITLES[k]
	print("  %d Help pages read" % n)
	return ""


func a_fresh_world_never_says_homestead() -> String:
	var w := _world(7)
	for i in 6:
		var err := Commands.apply(w, defs, {"type": "advance", "seconds": Clock.HOUR})
		if err != "":
			return "advance: %s" % err
	var shown := _shown(w)
	var bad := _says_homestead(shown)
	if bad != "":
		return "a fresh world says: %s" % bad
	var into := _world(7, {"start_place": "brackenford"})   # (begun elsewhere: the first clearing named too)
	bad = _says_homestead(_shown(into))
	if bad != "":
		return "a world begun in Brackenford says: %s" % bad
	print("  %d lines read; the first place is %s" % [shown.size(), w.entities[w.homestead].name])
	return ""


func a_made_world_never_says_homestead() -> String:
	var w := _world(11, {"map": "made"})
	var pe = w.entities[w.homestead]
	if Villages.placeholder(defs, String(pe.name)):
		return "a made world's first clearing has no name: %s" % pe.name
	var bad := _says_homestead(_shown(w))
	if bad != "":
		return "a made world says: %s" % bad
	print("  seed 11 (made): the first clearing is %s (%s)" % [pe.name, Tongues.of_place(w, defs, "homestead")])
	return ""


func the_start_place_is_named_once() -> String:
	var w := _world(7)
	var pe = w.entities[w.homestead]
	var n := String(pe.name)
	if Villages.placeholder(defs, n) or int(pe.ai.get(Villages.NAMED, 0)) != 1:
		return "a new world's first place should be named and stamped: '%s'" % n
	if not w.homestead_history.any(func(ev): return (ev.kind == "founded" or ev.kind == "joined") and EventText.sentence(ev, w, defs).contains(n)):   # (0.97: taken in where people live, founded where nobody does)
		return "the start (founded or joined) should say %s" % n
	var h = Places.head_of(w, defs, "homestead")
	if h == null or int(h.id) == int(w.pc) or not w.homestead_history.any(func(ev): return ev.kind == "joined"):
		return "starting where people live is joining them: one of them heads it (%s)" % (h.name if h != null else "nobody")
	var wf := _world(7, {"founds": true})
	var hf = Places.head_of(wf, defs, "homestead")
	if hf == null or int(hf.id) != int(wf.pc):
		return "with `founds` (the old start) the player founds and heads it (%s; founded %s)" % [hf.name if hf != null else "nobody", wf.homestead_history.filter(func(ev): return ev.kind == "founded" or ev.kind == "joined").map(func(ev): return ev.kind)]
	if Villages.pick_name(w, defs, "homestead", Tongues.of_place(w, defs, "homestead")) == "":
		return "no name to pick"
	if _world(7).entities[w.homestead].name != n:
		return "the same seed should give the same name"
	var r := Codec.from_dict(Codec.to_dict(w, defs, "0.97.0"), defs)
	if r.error != "":
		return r.error
	var w2 = r.world
	if String(w2.entities[w2.homestead].name) != n or Places.label(w2, "homestead") != n:
		return "a reload should keep %s: %s" % [n, w2.entities[w2.homestead].name]
	if w2.events.any(func(ev): return ev.kind == "place_named"):
		return "a named world is named again on load"
	return ""


func a_placeholder_is_named_on_load_once() -> String:
	var w := _world(7)
	var pe = w.entities[w.homestead]
	pe.name = "the homestead"   # (a world whose first place kept the placeholder, stamped named or not)
	var d := Codec.to_dict(w, defs, "0.96.0")
	var rng_before = d.rng_state
	var r := Codec.from_dict(d, defs)
	if r.error != "":
		return r.error
	var w2 = r.world
	var n := String(w2.entities[w2.homestead].name)
	if Villages.placeholder(defs, n):
		return "a placeholder should be named on load: '%s'" % n
	var named: Array = w2.events.filter(func(ev): return ev.kind == "place_named")
	if named.size() != 1:
		return "one naming event: %d" % named.size()
	var said := EventText.sentence(named[0], w2, defs)
	if not said.contains(n) or said.to_lower().contains("homestead"):
		return "the naming's words: %s" % said
	if str(Codec.to_dict(w2, defs, "0.97.0").rng_state) != str(rng_before):
		return "naming on load moved the world's rng"
	var w3 = Codec.from_dict(Codec.to_dict(w2, defs, "0.97.0"), defs).world
	if String(w3.entities[w3.homestead].name) != n or w3.events.filter(func(ev): return ev.kind == "place_named").size() != 1:
		return "named once: a second reload keeps %s and says nothing more" % n
	var again = Codec.from_dict(d, defs).world
	if String(again.entities[again.homestead].name) != n:
		return "the same old world should get the same name"
	print("  \"%s\"" % said)
	return ""


func naming_moves_no_draw_and_follows_culture() -> String:
	var w := _world(7)
	var pe = w.entities[w.homestead]
	var before = w.rng.state
	pe.name = "the homestead"
	pe.ai.erase(Villages.NAMED)
	var got := Villages.name_places(w, defs)
	if got.size() != 1 or w.rng.state != before:
		return "naming should move no draw (%d named)" % got.size()
	var n := String(pe.name)
	var style: String = Tongues.place_style(defs, "norse")
	var norse: Array = Villages.style_names(defs, style)
	if norse.is_empty():
		return "no Norse place names to check against"
	for p in w.map.places:
		if String(p.id) == "homestead":
			p["tongue"] = "norse"
	pe.name = ""
	pe.ai.erase(Villages.NAMED)
	Villages.name_places(w, defs)
	if not String(pe.name) in norse:
		return "a Norse place should get a Norse name: %s" % pe.name
	if w.rng.state != before:
		return "the rng moved"
	print("  plain: %s; Norse: %s" % [n, pe.name])
	return ""


func the_scribes_skip_only_the_players_home() -> String:
	var src := FileAccess.get_file_as_string("res://sim/systems/calligraphy.gd")
	if src.contains("hid == \"homestead\""):
		return "the scribes still skip the first clearing by its id"
	return ""


func the_designers_world() -> String:
	var path := OS.get_environment("FH_PLAYTEST_WORLD")
	if path == "" or not FileAccess.file_exists(path):
		print("  (no FH_PLAYTEST_WORLD: skipped)")
		return ""
	var r = Store.read_world_file(path, defs)
	var w = r.world
	if w == null:
		return "didn't load: %s" % r.get("error", "")
	w._defs = defs
	for p in w.map.places:
		var nm := Villages.name_of(w, String(p.id))
		if Villages.placeholder(defs, nm):
			return "%s has no name" % p.id
	var shown := _shown(w, 400, 1 << 30)   # (every event, and everyone's story)
	var bad := _says_homestead(shown)
	if bad != "":
		return "the designer's world says: %s" % bad
	var home := Places.home_id(w, w.pc_entity())
	var before := Invariants.check(w, defs).size()
	var names := {}
	for p in w.map.places:
		names[String(p.id)] = Villages.name_of(w, String(p.id))
	var w2 = Codec.from_dict(Codec.to_dict(w, defs, "0.97.0"), defs).world
	for pid in names:
		if Villages.name_of(w2, pid) != names[pid]:
			return "a reload renamed %s: %s -> %s" % [pid, names[pid], Villages.name_of(w2, pid)]
	if w2.events.filter(func(ev): return ev.kind == "place_named").size() != w.events.filter(func(ev): return ev.kind == "place_named").size():
		return "a reload named something again"
	var after := Invariants.check(w2, defs).size()
	if after > before:
		return "invariant notes grew on a reload: %d -> %d" % [before, after]
	print("  %d lines read; the first place: %s; home: %s (%s); %d invariant notes" % [shown.size(), w.entities[w.homestead].name, Villages.name_of(w, home), home, before])
	return ""
