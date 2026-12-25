extends SceneTree
## 0.99 (start099): apprenticeships (`apprentice`), the Oaksinging tree game (`oak_minigame`), and a
## card's own picture (`spade_icon`), the sim's side and the game's moves. The screens are
## tools/ui_start099_check.gd. tests/test_start099.py runs it.
## PASS/FAIL per scenario, then "ALL PASS" or "FAILED n". `-- --only <name> ...` runs just those.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Apprentice := preload("res://sim/systems/apprentice.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Gods := preload("res://sim/systems/gods.gd")
const Work := preload("res://sim/systems/work.gd")
const Places := preload("res://sim/systems/places.gd")
const Dreaming := preload("res://sim/systems/dreaming.gd")
const Children := preload("res://sim/systems/children.gd")
const Cards := preload("res://sim/systems/cards.gd")
const NewsText := preload("res://view/news_text.gd")
const EventText := preload("res://view/event_text.gd")
const Minigames := preload("res://view/minigames.gd")
const Sheet := preload("res://view/sheet.gd")
const Pictures := preload("res://view/pictures.gd")

const UTC := "2026-12-22T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only: Array = Array(OS.get_cmdline_user_args()).filter(func(a): return a != "--only")
	for name in ["apprentice_choices_are_new_skills_and_the_art", "apprentice_gives_level_one_and_a_first_use",
			"apprentice_word_of_a_master", "apprentice_hollow_art_drops_the_god", "apprentice_once_only",
			"apprentice_title_shows", "apprentice_dream_carries_nothing", "apprentice_children_coming_of_age",
			"apprentice_reload_goes_on_the_same", "oak_game_is_a_tree_with_a_rising_line", "oak_game_played_well_and_badly",
			"spade_card_keeps_its_picture", "spade_rows_no_longer_fall_to_the_spade"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true, {})
	w._defs = defs
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 30 * Clock.DAY
	return w


func _last(w: World, kind: String) -> Dictionary:
	for i in range(w.events.size() - 1, -1, -1):
		if String(w.events[i].kind) == kind:
			return w.events[i]
	return {}


# --- apprentice ---------------------------------------------------------------------------------

func apprentice_choices_are_new_skills_and_the_art() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var opts: Array = Apprentice.choices(defs, pc)
	for sk in defs.listed("skills"):
		var has := float(pc.skills.get(String(sk), 0.0)) >= Apprentice.LEVEL
		if has == (String(sk) in opts):
			return "%s (level %s) should %s offered: %s" % [sk, pc.skills.get(String(sk), 0.0), "not be" if has else "be", opts]
	if not "oaksinging" in opts or not "smithing" in opts or not "magic" in opts:
		return "the taught skills are offered: %s" % [opts]
	if opts[-1] != Apprentice.ART:
		return "the hollow art is offered, last: %s" % [opts]
	if "foraging" in opts:
		return "a skill they start with is not offered: %s" % [opts]
	return ""


func apprentice_gives_level_one_and_a_first_use() -> String:
	for case in [["crafting", "process:make_shield"], ["smithing", "process:forge_knife"], ["medicine", "process:make_woundwort_poultice"],
			["construction", "structure:storehouse"], ["magic", "spell:glimmer"], ["oaksinging", ""], ["hunting", ""]]:
		var sk: String = case[0]
		var w := _world()
		var pc = w.pc_entity()
		var before := float(pc.skills.get(sk, 0.0))
		if before >= Apprentice.LEVEL:
			continue   # (the start's skills already have it: not offered)
		var want: String = case[1]
		if Apprentice.first(defs, pc, sk) != want:
			return "%s's first use should be %s, is %s" % [sk, want, Apprentice.first(defs, pc, sk)]
		var why := Commands.apply(w, defs, {"type": "apprentice", "skill": sk})
		if why != "":
			return "%s refused: %s" % [sk, why]
		if float(pc.skills.get(sk, 0.0)) < Apprentice.LEVEL - 0.0001:
			return "%s is at level 1 after: %s" % [sk, pc.skills.get(sk)]
		if not Work.knows_skill(defs, pc, sk):
			return "%s is known (a taught skill unlocked) after the apprenticeship" % sk
		if want.begins_with("spell:") and not Magic.knows(pc, want.get_slice(":", 1)):
			return "%s's first spell learned" % sk
		if want.begins_with("process:") and not Knowledge.can_make(defs, pc, want.get_slice(":", 1)):
			return "%s's first recipe learned" % sk
		if want.begins_with("structure:") and not Knowledge.knows(w, defs, pc, want):
			return "%s's first plan learned" % sk
		var ev := _last(w, "apprenticed")
		if ev.is_empty() or String(ev.data.skill) != sk or String(ev.data.first) != want:
			return "the event says the skill and the first use: %s" % [ev]
		if Apprentice.gives_words(defs, pc, sk, true, want).find("You can now") < 0:
			return "the words after: %s" % Apprentice.gives_words(defs, pc, sk, true, want)
	# a skill with nothing to learn says what it lets you do
	var w2 := _world()
	if Apprentice.gives_words(defs, w2.pc_entity(), "oaksinging").find("sing a felled tree's stump") < 0:
		return "oaksinging's first use is its song: %s" % Apprentice.gives_words(defs, w2.pc_entity(), "oaksinging")
	return ""


func apprentice_word_of_a_master() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var m := Apprentice.master(w, defs, pc, "smithing")
	if m.is_empty():
		return "the slice's smith is found as the master of smithing"
	var o = w.entities[int(m.id)]
	for p in w.living_people():
		if p != pc and float(p.skills.get("smithing", 0.0)) > float(o.skills.smithing) + 0.0001 and Places.home_id(w, p) != "":
			return "%s knows smithing better than %s" % [p.name, o.name]
	Commands.apply(w, defs, {"type": "apprentice", "skill": "smithing"})
	var piece := {}
	for it in pc.ai.get("news", []):
		if String(it.k) == "master":
			piece = it
	if piece.is_empty() or int(piece.a) != int(m.id) or String(piece.s) != "smithing" or String(piece.p) != String(m.place):
		return "the master's word is carried as news: %s" % [piece]
	var words := NewsText.words(w, defs, piece, pc)
	if words.find(String(o.name)) < 0 or words.find("smithing") < 0:
		return "the news names them and the skill: %s" % words
	var ev := _last(w, "apprenticed")
	var said := EventText.line(ev, w, defs)
	if said.find(String(o.name)) < 0 or said.find("apprenticed") < 0:
		return "the event names the master: %s" % said
	# nobody who knows it: no word, and the card says so
	var w2 := _world()
	for p in w2.living_people():
		p.spells.erase(Apprentice.ART)
	if not Apprentice.master(w2, defs, w2.pc_entity(), Apprentice.ART).is_empty():
		return "no master of the art when nobody knows it"
	return ""


func apprentice_hollow_art_drops_the_god() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var g := String(Gods.ids(defs)[0])
	Gods.chosen(w, defs, pc, g)
	if Gods.of(pc) != g:
		return "set up: a god"
	var why := Commands.apply(w, defs, {"type": "apprentice", "skill": Apprentice.ART})
	if why != "":
		return "refused: %s" % why
	if not Magic.knows(pc, Apprentice.ART) or float(pc.skills.get("magic", 0.0)) < 1.0:
		return "the art and magic 1: %s %s" % [pc.spells, pc.skills]
	if not Magic.knows(pc, "glimmer"):
		return "a first spell to draw for: %s" % [pc.spells]
	if Gods.of(pc) != "":
		return "their god leaves them: %s" % Gods.of(pc)
	if Commands.apply(w, defs, {"type": "set_god", "god": g}) == "":
		return "no god will have them after"
	if Apprentice.title(defs, pc) != "apprentice of the hollow art":
		return "the title: %s" % Apprentice.title(defs, pc)
	return ""


func apprentice_once_only() -> String:
	var w := _world()
	var pc = w.pc_entity()
	if Commands.apply(w, defs, {"type": "apprentice", "skill": "foraging"}) == "":
		return "a skill they already have isn't an apprenticeship"
	if Commands.apply(w, defs, {"type": "apprentice", "skill": "no_such"}) == "":
		return "an unknown skill is refused"
	Apprentice.mark_due(pc)
	if not Apprentice.due(pc):
		return "due once marked"
	if Commands.apply(w, defs, {"type": "apprentice", "skill": "farming"}) != "":
		return "farming taken"
	if Apprentice.due(pc) or pc.ai.has(Apprentice.DUE):
		return "no longer due once taken"
	if Commands.apply(w, defs, {"type": "apprentice", "skill": "smithing"}) == "":
		return "a second apprenticeship is refused"
	if not Apprentice.choices(defs, pc).is_empty():
		return "nothing to choose after"
	Apprentice.mark_due(pc)
	if Apprentice.due(pc):
		return "never due again once one is taken"
	return ""


func apprentice_title_shows() -> String:
	var w := _world()
	var pc = w.pc_entity()
	if Apprentice.title(defs, pc) != "":
		return "no title before"
	Commands.apply(w, defs, {"type": "apprentice", "skill": "oaksinging"})
	if Apprentice.title(defs, pc) != "apprentice oaksinger":
		return "the title: %s" % Apprentice.title(defs, pc)
	var main := FileAccess.get_file_as_string("res://view/main.gd")
	if main.count("Apprentice.title(defs, ") < 2:
		return "the title shows where titles show (the person's sheet and the Character sheet)"
	return ""


func apprentice_dream_carries_nothing() -> String:
	var w := _world()
	var rp = w.pc_entity()
	var before: Dictionary = rp.skills.duplicate()
	var form := JSON.stringify(Codec.to_dict(w, defs, "check"))
	var d := Dreaming.build(defs, w, UTC)
	var dp = d.pc_entity()
	dp.skills["foraging"] = float(dp.skills.get("foraging", 0.0)) + 2.0
	dp.skills["medicine"] = 1.5
	var got := Dreaming.wake(d, w)
	if not got.is_empty():
		return "waking carries nothing: %s" % [got]
	if rp.skills != before:
		return "the real character's skills are as they were: %s against %s" % [rp.skills, before]
	if JSON.stringify(Codec.to_dict(w, defs, "check")) != form:
		return "the real world is unchanged by a dream"
	var dv := FileAccess.get_file_as_string("res://view/dream_view.gd")
	if dv.count("m._after_dream()") < 2:
		return "the apprenticeship follows waking and No, wake now"
	return ""


func apprentice_children_coming_of_age() -> String:
	var w := _world()
	var home := "homestead"
	var grown := Places.members(w, home).filter(func(p): return p.id != w.pc)
	if grown.size() < 2:
		return "set up: two of the homestead"
	var picks := {}
	for i in 12:
		var ch = Children.bear(w, defs, grown[0], grown[1], home)
		if ch == null:
			return "set up: a child"
		Children.grow_up(w, defs, ch)
		var id := Apprentice.taken(ch)
		if id == "":
			return "%s came of age with no apprenticeship" % ch.name
		if Apprentice.is_art(id):
			return "a child who hasn't come round to the hollow art took it"
		if float(ch.skills.get(id, 0.0)) < Apprentice.LEVEL - 0.0001:
			return "%s's apprenticeship gave level 1: %s" % [ch.name, ch.skills]
		picks[id] = int(picks.get(id, 0)) + 1
	if picks.size() < 2:
		return "children choose by their own leanings, not all the same: %s" % [picks]
	# the same child, the same choice (a hash, no draw on world.rng)
	var a = Children.bear(w, defs, grown[0], grown[1], home)
	var opts := Apprentice.choices(defs, a)
	if Apprentice.choose(w, defs, a, opts) != Apprentice.choose(w, defs, a, opts):
		return "the choice is the same asked twice"
	var chron := FileAccess.get_file_as_string("res://sim/systems/chronicle.gd")
	if chron.find("apprentice.gd\").come_of_age") < 0:
		return "Chronicle's grown arrivals take one too"
	return ""


func apprentice_reload_goes_on_the_same() -> String:
	var w := _world()
	var pc = w.pc_entity()
	Apprentice.mark_due(pc)
	var lr := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "check"))), defs)
	if lr.world == null or not Apprentice.due(lr.world.pc_entity()):
		return "still due after a reload"
	Commands.apply(w, defs, {"type": "apprentice", "skill": "medicine"})
	lr = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "check"))), defs)
	var p2 = lr.world.pc_entity()
	if Apprentice.taken(p2) != "medicine" or Apprentice.due(p2) or not p2.skills.has("medicine"):
		return "the apprenticeship comes back: %s %s" % [p2.ai.get(Apprentice.KEY), p2.skills]
	return ""


# --- oak_minigame -------------------------------------------------------------------------------

func _board(skill: String) -> Minigames.Board:
	var b := Minigames.Board.new()
	root.add_child(b)
	b.size = Vector2(360, 420)
	b.start(String(Minigames.GAMES[skill].game), Minigames.GAMES[skill], 0)
	return b


func oak_game_is_a_tree_with_a_rising_line() -> String:
	var g: Dictionary = Minigames.GAMES["oaksinging"]
	if String(g.game) != "grow" or String(g.get("scene", "")) != "oak":
		return "Oaksinging has its own game: %s" % [g]
	if String(Minigames.GAMES["farming"].game) != "beat":
		return "the beat game stays the farmers'"
	var b := _board("oaksinging")
	var a: Array = b.line_ends()
	b._mark = 0.6
	var c: Array = b.line_ends()
	b.queue_free()
	if not (is_equal_approx(a[0].y, a[1].y) and a[0].x < a[1].x):
		return "the line lies across the trunk: %s" % [a]
	if not (c[0].y < a[0].y - 50.0 and is_equal_approx(c[0].x, a[0].x)):
		return "the line climbs the trunk as the song goes (runs vertically): %s then %s" % [a, c]
	var src := FileAccess.get_file_as_string("res://view/minigames.gd")
	var body := src.substr(src.find("func _draw_grow"), src.find("func _shoot") - src.find("func _draw_grow"))
	for tool in ["hammer", "saw", "chisel", "mallet", "pouch", "bench"]:
		if body.find(tool) >= 0:
			return "no tools behind the tree: %s" % tool
	return ""


func oak_game_played_well_and_badly() -> String:
	for well in [true, false]:
		var b := _board("oaksinging")
		var score := [-1.0]
		b.finished.connect(func(s): score[0] = s)
		var guard := 0
		while b.playing and guard < 100:
			guard += 1
			if well:
				for mk in b._marks:
					b._mark = float(mk)
					b._beat()
			b._mark = 1.0
			b.step(0.001)
		var shoots: int = b._shoots.size()
		var marks: int = b._marks.size()
		b.queue_free()
		if b.playing:
			return "the round never ended"
		if well and (score[0] < 0.85 or shoots != marks * int(Minigames.GAMES["oaksinging"].passes)):
			return "sung well: a high score and a shoot at every bud (%.2f, %d shoots)" % [score[0], shoots]
		if not well and (score[0] > 0.25 or shoots != 0):
			return "not sung: a low score and no shoots (%.2f, %d)" % [score[0], shoots]
	return ""


# --- spade_icon ---------------------------------------------------------------------------------

func spade_card_keeps_its_picture() -> String:
	var c := Cards.sanitize(defs, {"name": "Mine", "icon": "ranged"})
	if String(c.get("icon", "")) != "ranged" or Cards.icon_of(c) != "ranged":
		return "a chosen picture is kept: %s" % [c]
	var bad := Cards.sanitize(defs, {"name": "Mine", "icon": "do"})
	if bad.has("icon"):
		return "the spade is not a card's picture"
	if Cards.icon_of(Cards.sanitize(defs, {"close": "flee"})) != "intent_flee" or Cards.icon_of(Cards.sanitize(defs, {"close": "charge"})) != "intent_aggressive":
		return "a card with none shows how it fights"
	for ic in Cards.ICONS:
		if Pictures.stat(String(ic)) == null:
			return "every picture offered exists: %s" % ic
		if String(ic) == "do":
			return "the spade is not offered"
	var w := _world()
	var pc = w.pc_entity()
	if Commands.apply(w, defs, {"type": "card_save", "slot": -1, "card": {"name": "Archer", "icon": "range"}}) != "":
		return "saved"
	var lr := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "check"))), defs)
	if String(Cards.cards(lr.world.pc_entity())[0].get("icon", "")) != "range":
		return "the picture is saved with the card"
	return ""


func spade_rows_no_longer_fall_to_the_spade() -> String:
	var spade := Pictures.stat("do")
	for words in ["Back", "Their story", "Wake Bree", "Rouse the house (2 asleep)", "Bury it", "Family", "Injuries and sickness",
			"Map", "Steal it", "Pick it up", "Hand over what you promised", "Not now", "Never mind", "Settle here", "Place flag",
			"Burn the hut", "Poison it", "Apprentice oaksinger"]:
		if Sheet.verb_icon(words) == spade:
			return "%s still wears the spade" % words
	return ""
