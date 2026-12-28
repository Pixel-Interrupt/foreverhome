extends SceneTree
## 1.3's newcomer fixes, sim side. tests/test_newcomer130.py runs it. Scenario names are
## the ledger's proof:
##  - sleep_until_morning: to bed at 18:47 with "until morning", you wake at first light, not at 00:47;
##    a plain night still wakes you rested in the dark;
##  - dream_time_words: the dream's "Night is coming" and "The night passes" follow its clock;
##  - aim_done_when_reached: the player's aim is marked done within ten game minutes of being reached,
##    not at the day's turn (personal_news_first);
##  - magic_says_its_price: every spell's lasting price is said in plain words (no "×1.15"); Experiment
##    says both outcomes before the tap; the apprentice's magic says its price; so do a teacher's offer
##    and the "teach me" ask (magic_price_shown);
##  - lists_take_the_serial_comma: "a, b, and 10 more" (and_more_oxford).
##   godot --headless --path game --script res://tools/check_newcomer130.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sleep := preload("res://sim/systems/sleep.gd")
const Dreaming := preload("res://sim/systems/dreaming.gd")
const Purpose := preload("res://sim/systems/purpose.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Apprentice := preload("res://sim/systems/apprentice.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Tutor := preload("res://sim/systems/tutor.gd")
const Words := preload("res://sim/core/words.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-24T00:00:00Z"

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in ["sleep_until_morning", "dream_time_words", "aim_done_when_reached", "magic_says_its_price",
			"lists_take_the_serial_comma"]:
		if only != "" and name != only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		print("newcomer130::%s %s" % [name, "ok" if msg == "" else "FAILED"])
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(with_people := true) -> World:
	var w := World.new()
	w.found(defs, 5, UTC, with_people)
	w._defs = defs
	return w


## Today's clock at `h` hours `mi` minutes (the next one ahead).
func _at(w: World, h: int, mi: int) -> int:
	var day0: int = w.time - w.time % Clock.DAY
	var t := day0 + h * Clock.HOUR + mi * 60
	return t if t > w.time else t + Clock.DAY


func _hm(t: int) -> String:
	return "%02d:%02d" % [Clock.hour(t), Clock.minute(t)]


## A night from 18:47, tired: plainly, then until morning (the same world, saved and put back between).
func sleep_until_morning() -> String:
	var out := []
	for morning in [false, true]:
		var w := _world(false)
		var pc = w.pc_entity()
		w.time = _at(w, 18, 47)
		for k in pc.needs:
			pc.needs[k] = 90.0
		pc.needs["rest"] = 45.0
		var sunrise: int = Sleep.next_morning(defs, w.time)
		var why := Commands.apply(w, defs, {"type": "sleep", "morning": morning} if morning else {"type": "sleep"})
		if why != "":
			return "the sleep was refused: " + why
		var guard := 0
		while pc.action != null and pc.action.type == "sleep" and guard < 20000:
			Sim.step(w, defs)
			guard += 1
		if pc.action != null and pc.action.type == "sleep":
			return "still asleep at %s" % _hm(w.time)
		out.append([w.time, sunrise])
	var plain: int = out[0][0]
	var until: int = out[1][0]
	var sunrise2: int = out[1][1]
	if plain >= int(out[0][1]):
		return "a plain night from 18:47 should wake rested before first light (%s, first light %s): nothing to fix" % [_hm(plain), _hm(int(out[0][1]))]
	if until < sunrise2:
		return "until morning woke at %s, before first light at %s" % [_hm(until), _hm(sunrise2)]
	if until > sunrise2 + Clock.HOUR:
		return "until morning woke at %s, long after first light at %s" % [_hm(until), _hm(sunrise2)]
	# the morning's time: tomorrow's first light from the evening, today's from the small hours
	var w2 := _world(false)
	w2.time = _at(w2, 2, 0)
	var nm: int = Sleep.next_morning(defs, w2.time)
	if Clock.day(nm) != Clock.day(w2.time) or nm <= w2.time:
		return "from 02:00 the morning should be today's first light: %s day %d (now day %d)" % [_hm(nm), Clock.day(nm), Clock.day(w2.time)]
	return ""


func dream_time_words() -> String:
	var w := _world(false)
	var cal: Dictionary = defs.config.calendar
	var dl: Array = Clock.daylight_hours(w.time, cal)
	var rise := float(dl[0])
	var dusk := float(dl[1])
	var cases := [
		[10.0 + 5.0 / 60.0, "Time for a sleep.", "The dream moves on"],   # (the playtest's 10:05)
		[16.0 + 20.0 / 60.0, "", "The dream moves on"],                    # (its 16:20: no night passed)
		[dusk - 1.0, "Night is coming.", ""],
		[minf(23.5, dusk + 1.0), "Night has fallen.", ""],
		[rise + 0.5, "", "The night passes"],
	]
	for c in cases:
		var h: float = c[0]
		w.time = (w.time - w.time % Clock.DAY) + int(h * Clock.HOUR)
		var op := Dreaming.sleep_opening(w, defs)
		var ps := Dreaming.passes_words(w, defs)
		if String(c[1]) != "" and op != String(c[1]):
			return "at %s the sleep step opens %s (wanted %s)" % [_hm(w.time), op, c[1]]
		if String(c[2]) != "" and ps != String(c[2]):
			return "at %s the night's card says %s (wanted %s)" % [_hm(w.time), ps, c[2]]
	# the step's own words go through it
	var step := {"id": "sleep", "words": "Night is coming. Lie down by the fire."}
	w.time = (w.time - w.time % Clock.DAY) + 10 * Clock.HOUR
	var said := Dreaming.words(w, defs, step)
	if said.begins_with("Night is coming") or not said.ends_with("Lie down by the fire."):
		return "the sleep step at 10:00 reads: " + said
	return ""


func aim_done_when_reached() -> String:
	var w := _world(true)
	var pc = w.pc_entity()
	w.time = _at(w, 10, 0)
	pc.ai.erase("achieved")
	var why := Purpose.take_up(w, defs, pc, "build")
	if why != "":
		return "couldn't take up the building aim: " + why
	var before := w.events.size()
	pc.ai["built_count"] = 1   # (a building raised, as Building.complete counts it)
	var start := w.time
	while w.time < start + 15 * 60:
		Sim.step(w, defs)
	var done_at := -1
	for i in range(before, w.events.size()):
		var ev: Dictionary = w.events[i]
		if String(ev.kind) == "achieved" and not ev.who.is_empty() and int(ev.who[0]) == pc.id:
			done_at = int(ev.t) if ev.has("t") else w.time
	if done_at < 0:
		return "the aim reached at %s was not done within a quarter of an hour" % _hm(start)
	if Clock.day(done_at) != Clock.day(start):
		return "done only at the day's turn"
	# not while skipping (the day's turn has it there), and only the player (villagers' at the day's turn)
	return ""


func magic_says_its_price() -> String:
	for sp in defs.ids("spells"):
		var lw := Magic.learn_words(defs, sp)
		if lw.contains("×") or lw.contains("x1") or lw.contains("%") or lw.contains("("):
			return "%s's price in numbers: %s" % [sp, lw]
		if lw != "nothing lasting" and not lw.ends_with(", for good"):
			return "%s's price doesn't say it lasts: %s" % [sp, lw]
	var want := {"glimmer": "you tire faster, for good", "firebolt": "the cold bites you much harder, for good",
			"keep": "you thirst faster and you hunger a little faster, for good", "knit": "you lose a point of Strength, for good",
			"far_sight": "you tire a little faster, for good", "dark_art": "company gives you much less belonging, for good"}
	for sp in want:
		if defs.has("spells", sp) and Magic.learn_words(defs, sp) != String(want[sp]):
			return "%s: %s (wanted %s)" % [sp, Magic.learn_words(defs, sp), want[sp]]
	var w := _world(true)
	var pc = w.pc_entity()
	pc.skills["magic"] = 1.0
	if not pc.spells.has("glimmer"):
		pc.spells.append("glimmer")
	var ew := Magic.experiment_open_words(defs, pc)
	for bit in ["If it works, ", "If it fails, ", "for a season", "for good"]:
		if not ew.contains(bit):
			return "Experiment's words don't say %s: %s" % [bit, ew]
	if ew.contains("%") or ew.contains("("):
		return "Experiment's words carry numbers: " + ew
	var likeliest := Magic.experiment_likeliest(defs, pc)
	if likeliest == "" or not ew.contains(Magic.learn_words(defs, likeliest)):
		return "Experiment's price isn't its likeliest spell's (%s): %s" % [likeliest, ew]
	if Magic.experiment_price_short(defs, pc) == "":
		return "Experiment's row has no price to show"
	var named := Magic.experiment_words(defs, pc, "firebolt")
	if not named.contains("If it works, the cold bites you much harder, for good") or not named.contains("If it fails, the cold bites you much harder, for a season"):
		return "a named attempt's words: " + named
	# the apprentice card's magic
	var fresh = _world(true).pc_entity()
	fresh.spells.clear()
	fresh.skills.erase("magic")
	var gw := Apprentice.gives_words(defs, fresh, "magic")
	if Apprentice.first(defs, fresh, "magic").begins_with("spell:") and not gw.contains("Its price: "):
		return "the apprentice card's magic doesn't say its price: " + gw
	# a teacher: the ask to learn, and the offer to teach
	var teacher = null
	for e in w.living_people():
		if e.id != pc.id:
			teacher = e
			break
	if teacher == null:
		return "nobody to teach"
	teacher.skills["magic"] = 3.0
	for sp in ["firebolt", "mend"]:
		if not teacher.spells.has(sp):
			teacher.spells.append(sp)
	var asked := ""
	for o in Requests.options(w, defs, pc, teacher):
		if String(o[0]).begins_with("teach_spell:"):
			asked = String(o[1])
	if asked == "" or not asked.contains("faster") and not asked.contains("harder") and not asked.contains("less"):
		return "the ask to learn a spell doesn't say its price: '%s'" % asked
	if asked.contains("×"):
		return "the ask to learn says its price in numbers: " + asked
	var offered := ""
	pc.skills["magic"] = 3.0
	pc.spells.append("firebolt")
	teacher.spells.erase("firebolt")
	teacher.skills["magic"] = 1.0
	for o in Tutor.options(w, defs, pc, teacher):
		if String(o[0]).begins_with("spell:"):
			offered = String(o[1])
	if offered != "" and (offered.contains("×") or not offered.contains("they ")):
		return "the offer to teach says its price wrongly: " + offered
	return ""


func lists_take_the_serial_comma() -> String:
	var cases := [
		[["Water", "Berries"], 10, "Water, Berries, and 10 more"],
		[["Peasant clothes", "Water", "Berries"], 10, "Peasant clothes, Water, Berries, and 10 more"],
		[["Hale"], 2, "Hale and 2 more"],
		[["a", "b"], 0, "a and b"],
		[["a", "b", "c"], 0, "a, b, and c"],
		[["a"], 0, "a"],
	]
	for c in cases:
		var got := Words.and_more(c[0], int(c[1]))
		if got != String(c[2]):
			return "%s and %d more: '%s' (wanted '%s')" % [c[0], c[1], got, c[2]]
	if Words.count_word(10) != "Ten" or Words.count_word(25) != "25":
		return "count words: %s, %s" % [Words.count_word(10), Words.count_word(25)]
	return ""
