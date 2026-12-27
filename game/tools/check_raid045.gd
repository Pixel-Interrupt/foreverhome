extends SceneTree
## 0.45, raids (the player's day-130 notes, 0.43.0):
##  1. "two bandits show up. I incinerated the first one. The second one closes with me and starts
##     beating me up. My housemates do nothing... despite being armed with a spear I don't think I
##     switched to it". Found in the export (exported mid-fight): Idony came to Cole's side and went
##     for Wren, but (a) her `hostile` flag was stale (set only when a raider's AI thinks, half-hourly
##     on a walk), (b) an ally joining doesn't `engage`, so Wren's household was never called, (c) a
##     fighter's foes were hostiles and whoever went for *them*, so with Cole dead the household's
##     fight was over while Idony beat Wren, and (d) Wren's side shrank to her and Idony (counted on
##     her side, not being hostile): her nerve broke, and a panic lasted the whole fight (no blow struck
##     for 25 minutes, the iron spear in hand). Fixed: hostility at once, the call passed on, foes
##     include whoever is on one of yours, the side excludes your foe, and a panic can steady (a
##     Willpower save a minute: `rallied`).
##  2. "Need a button to wake people up if they're asleep, for bandit raids": Wake, Rouse the house,
##     woken folk face it by their stance, and a villager who sees raiders wakes the house.
##  3. "Talking to bandits 'ask to stay at group:270'": Places.label; no staying with a band.
##  4. "I can talk to bandits to see how they fight": only of a friend or partner (Stances.known).
##  5. "In the news, the bandits are listed as 'of the homestead'": a band's dead by the band's name.
## tests/test_raid045.py runs it. With the player's export to hand (or -- --export /abs/x.json) the
## fight is also played on from where he left it.
##   godot --headless --path game --script res://tools/check_raid045.gd [-- --export /abs/x.json]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Commands := preload("res://sim/core/commands.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Stances := preload("res://sim/systems/stances.gd")
const Rouse := preload("res://sim/systems/rouse.gd")
const Raids := preload("res://sim/systems/raids.gd")
const News := preload("res://sim/systems/news.gd")
const AI := preload("res://sim/systems/ai.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Store := preload("res://sim/save/store.gd")
const EventText := preload("res://view/event_text.gd")
const NewsText := preload("res://view/news_text.gd")
const FightText := preload("res://view/fight_text.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Args := preload("res://tools/args.gd")

const EXPORT_130 := "user://playtest/ex044/foreverhome-2026-11-18-day130.json"
const PLAIN := ["steady", "curious"]

var defs: Defs
var export_path := EXPORT_130


func _initialize() -> void:
	var args := Args.parse()
	export_path = String(args.get("export", EXPORT_130))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["a_raider_near_the_store_is_hostile_at_once", "an_ally_of_a_raider_calls_the_household_in",
			"the_fight_goes_on_while_one_of_yours_is_beaten", "your_foe_is_not_of_your_side",
			"a_panic_steadies_and_the_spear_comes_out", "the_player_can_try_to_steady",
			"the_export_fight_played_on", "the_export_household_comes_when_she_cannot_steady",
			"wake_a_sleeper", "wake_refusals", "rouse_the_house_and_they_face_it",
			"a_villager_who_sees_raiders_wakes_the_house", "group_homes_in_words",
			"no_staying_with_a_band", "how_they_fight_is_a_friends_knowledge",
			"the_news_names_the_band", "the_export_news_reads_rightly", "the_one_you_attack_never_comes_to_your_side"]:
		if OS.get_cmdline_user_args().has("--only") and not name in OS.get_cmdline_user_args():
			continue   # (-- --only <name> ...: just those)
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------

## A world with the player (Wren) and two housemates in the open, and a band of two (Cole,
## hostile; Idony, of the same band, not yet flagged: as in the player's raid) a few tiles off.
func _scene(p_seed := 11) -> Dictionary:
	var w := Duel.world(defs, p_seed)
	var at := Duel.wild_tile(w, w.pc_entity().pos, 14, 7)
	var pc = w.pc_entity()
	pc.pos = at
	pc.stance = {"intent": "aggressive", "method": "ranged"}
	for item in ["bow", "iron_spear"]:
		Inventory.add(pc.inventory, item, 1)
		w.ledger_change(item, 1)
	var home: int = int(w.place_ids["homestead"])
	var hale = _person(w, "Halla", at + Vector2i(-3, 3), ["spear"], "protect", "melee")
	var tam = _person(w, "Tam", at + Vector2i(-4, 3), ["spear"], "defensive", "melee")
	for e in [hale, tam]:
		Social.form(w, "home", e.id, home, {}, true)
	var cole = _person(w, "Cole", at + Vector2i(1, -1), [], "defensive", "melee")
	var idony = _person(w, "Idony", at + Vector2i(2, -1), [], "aggressive", "melee")
	Groups.found_band(w, defs, [cole, idony])
	for e in [cole, idony]:
		e.tier = 1
		e.ai["raid"] = {"stage": "going", "place": "homestead", "store": -1, "spot": [at.x + 40, at.y], "since": w.time, "stance": e.stance.duplicate(), "bold": true}
	cole.pos = at + Vector2i(1, -1)
	idony.pos = at + Vector2i(2, -1)
	cole.hostile = true
	idony.hostile = false
	w._home_cache.clear()
	w.touch_bonds()
	return {"w": w, "at": at, "pc": pc, "hale": hale, "tam": tam, "cole": cole, "idony": idony}


func _person(w: World, name: String, pos: Vector2i, kit: Array, intent: String, method: String):
	var e = Duel.person(w, defs, name, pos, kit, intent, method)
	e.ai["traits"] = PLAIN.duplicate()
	return e


func _run(w: World, seconds: int) -> void:
	for i in seconds / 10:
		Sim.run(w, defs, 10)
		for id in w.entity_ids():
			var o = w.entities[id]
			if o.kind == "person" and o.alive:
				for n in defs.ids("needs"):
					if String(defs.get_def("needs", n).change.driver) != "awake":
						o.needs[n] = 100.0


func _events(w: World, kind: String, who := -1, since := 0) -> Array:
	var out := []
	for i in range(since, w.events.size()):
		var ev = w.events[i]
		if ev.kind == kind and (who < 0 or (not ev.who.is_empty() and int(ev.who[0]) == who)):
			out.append(ev)
	return out


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _asleep(w: World, e) -> void:
	e.action = {"type": "sleep", "since": w.time - 3600, "forced": false}


func _export_world():
	if not FileAccess.file_exists(export_path):
		return null
	var r := Store.read_world_file(export_path, defs)
	return r.world


# --- 1. the fight ----------------------------------------------------------------------

func a_raider_near_the_store_is_hostile_at_once() -> String:
	var s := _scene()
	var w: World = s.w
	var idony = s.idony
	idony.ai.raid.spot = [idony.pos.x + 5, idony.pos.y]   # the store five tiles off: inside HOSTILE_WITHIN
	idony.ai["next_think"] = w.time + 3600   # her AI not due for an hour (on a walk)
	idony.action = {"type": "walk", "path": [], "progress": 0}
	Raids.refresh_hostile(w)
	if not idony.hostile:
		return "within %d tiles of the store she is hostile without waiting for a think" % Raids.HOSTILE_WITHIN
	var t := _scene()
	t.idony.ai.raid.spot = [t.idony.pos.x + 30, t.idony.pos.y]
	t.cole.hostile = false   # (0.62: beside a hostile fellow she would be too: a party turns hostile together)
	Raids.refresh_hostile(t.w)
	if t.idony.hostile:
		return "on the road (30 tiles off) still not hostile"
	return ""


func an_ally_of_a_raider_calls_the_household_in() -> String:
	var called := 0
	var came := 0
	var runs := 12
	for sd in runs:
		var s := _scene(20 + sd)
		var w: World = s.w
		for h in [s.hale, s.tam]:
			Social.shift(w, h.id, s.pc.id, 90.0)
			Social.form(w, "friend", h.id, s.pc.id, {}, true)
		w.touch_bonds()
		var start := w.events.size()
		Combat.engage(w, defs, s.pc, s.cole)
		var idony_on_wren: bool = int(s.idony.combat.get("target", -1)) == s.pc.id
		if not idony_on_wren:
			continue   # (her own word to her band: she doesn't always come)
		came += 1
		var joined := _events(w, "ally_joined", -1, start).filter(func(ev): return int(ev.who[1]) == s.pc.id)
		var on_idony: int = [s.hale, s.tam].filter(func(h): return int(h.combat.get("target", -1)) == s.idony.id).size()
		if joined.size() >= 1 and on_idony >= 1:
			called += 1
	if came < 4:
		return "Idony comes to Cole's side most times: %d of %d" % [came, runs]
	if called < came - 1:
		return "Idony's coming to Cole's side calls Wren's household against her: %d of %d" % [called, came]
	return ""


## 1.2 (tools_wear): world 12. Each blow now draws once for the weapon's wear, and on world 11 Wren
## parried Idony's first blow and her riposte broke Idony's nerve: Idony fled at once and the fight was
## rightly over (worlds 12 to 16: it goes on, as it did on world 11 before the draw).
func the_fight_goes_on_while_one_of_yours_is_beaten() -> String:
	var s := _scene(12)
	var w: World = s.w
	var hale = s.hale
	var idony = s.idony
	var pc = s.pc
	# Cole is dead; Idony (not flagged hostile) is on Wren; Halla was in the fight beside her.
	s.cole.alive = false
	s.cole.pos = null
	idony.pos = pc.pos + Vector2i(1, 0)
	Combat.engage(w, defs, idony, pc)
	hale.combat = {"next": w.time, "move": 0, "hold": true, "fought": true}
	hale.ai["no_fight_until"] = w.time + 3600   # (turned the call down: still in the fight they were in)
	if not Combat.on_mine(w, hale).has(idony):
		return "Idony on Wren is one of Halla's foes"
	_run(w, 20)
	if hale.combat.is_empty():
		return "Halla's fight is over while Idony beats Wren"
	_run(w, 180)
	if idony.alive and int(idony.hp) >= int(idony.hp_max) and int(idony.attributes.strength) >= 10:
		return "Halla went for Idony: Idony untouched (%s)" % [hale.combat]
	return _problems(w)


func your_foe_is_not_of_your_side() -> String:
	var s := _scene()
	var w: World = s.w
	s.idony.pos = s.pc.pos + Vector2i(1, 0)
	Combat.engage(w, defs, s.idony, s.pc)
	if Combat._side(w, s.pc).has(s.idony):
		return "Idony, going for Wren (and not flagged hostile), is not on Wren's side"
	return ""


## Wren panicked (as in the export), Idony at arm's length: within a few minutes she steadies,
## and the bow at arm's length gives way to the iron spear.
func a_panic_steadies_and_the_spear_comes_out() -> String:
	var steadied := 0
	var speared := 0
	var runs := 12
	for sd in runs:
		var s := _scene(40 + sd)
		var w: World = s.w
		var pc = s.pc
		s.cole.alive = false
		s.cole.pos = null
		s.idony.pos = pc.pos + Vector2i(1, 0)
		s.hale.pos = pc.pos + Vector2i(-30, 0)   # alone with her: it's her nerve that's tested
		s.tam.pos = pc.pos + Vector2i(-30, 1)
		Combat.engage(w, defs, s.idony, pc)
		pc.combat["was"] = "aggressive"
		pc.combat["panic"] = true
		pc.combat["morale_checked"] = true
		pc.combat["rally_at"] = w.time + Combat.RALLY_SECONDS
		pc.stance.intent = "flee"
		var start := w.events.size()
		_run(w, 300)
		if not _events(w, "rallied", pc.id, start).is_empty():
			steadied += 1
		for ev in _events(w, "attacked", pc.id, start):
			if String(ev.data.get("item", "")) == "iron_spear":
				speared += 1
				break
	if steadied < runs * 2 / 3:
		return "a panic steadies within five minutes most times (Willpower %d): %d of %d" % [10, steadied, runs]
	if speared < steadied - 1:
		return "steadied at arm's length, she fights with the iron spear: %d of %d" % [speared, steadied]
	var t := _scene()
	t.pc.combat = {"next": t.w.time, "panic": true, "was": "aggressive", "rally_at": t.w.time + 60}
	t.pc.stance.intent = "flee"
	Combat.set_stance(t.w, defs, t.pc, "flee", "melee")   # a method changed while running keeps the panic's `was`
	if String(t.pc.combat.get("was", "")) != "aggressive":
		return "a method chosen while panicking keeps the intent to steady back to"
	return ""


func the_player_can_try_to_steady() -> String:
	var s := _scene()
	var w: World = s.w
	var pc = s.pc
	pc.combat = {"next": w.time, "panic": true, "was": "defensive", "rally_at": w.time + 60}
	pc.stance.intent = "flee"
	var why := Combat.set_stance(w, defs, pc, "aggressive", "melee")
	if why.find("can't think straight") < 0:
		return "before its minute: refused (%s)" % why
	var ok := 0
	for i in 20:
		pc.combat = {"next": w.time, "panic": true, "was": "defensive", "rally_at": w.time}
		pc.stance.intent = "flee"
		if Combat.set_stance(w, defs, pc, "aggressive", "melee") == "":
			ok += 1
			if String(pc.stance.intent) != "aggressive" or pc.combat.get("panic", false):
				return "steadied to what was chosen: %s %s" % [pc.stance, pc.combat]
	if ok < 6 or ok > 19:
		return "a try at steadying is a Willpower save: %d of 20" % ok
	return ""


## The player's world as exported (02:34, Wren panicked and held by Idony): played on.
func the_export_fight_played_on() -> String:
	var w = _export_world()
	if w == null:
		print("  (no export at %s: skipped)" % export_path)
		return ""
	var wren = w.entities[2]
	var idony = w.entities[269]
	if not wren.combat.get("panic", false) or int(idony.combat.get("target", -1)) != 2 or idony.hostile:
		return "the export is as the player left it: Wren panicked, Idony (not hostile) on her"
	var start: int = w.events.size()
	for m in 10:
		Sim.run(w, defs, 60)
	if _events(w, "rallied", 2, start).is_empty():
		return "Wren steadies"
	if not wren.alive:
		return "Wren lives (0.44 played on: she died at 02:38)"
	if _events(w, "attacked", 2, start).is_empty():
		return "Wren strikes back"
	return _problems(w)


func the_export_household_comes_when_she_cannot_steady() -> String:
	var w = _export_world()
	if w == null:
		return ""
	var wren = w.entities[2]
	var start: int = w.events.size()
	for m in 4:
		wren.combat["rally_at"] = w.time + 3600   # her nerve doesn't come back: who comes for her?
		Sim.run(w, defs, 60)
	if not w.entities[269].hostile:
		return "Idony, by the store, is hostile within the minute"
	var came := []
	for id in [13, 15, 16, 33, 264]:
		var e = w.entities[id]
		if int(e.combat.get("target", -1)) == 269 or not _events(w, "engaged", id, start).filter(func(ev): return int(ev.data.target) == 269).is_empty():
			came.append(e.name)
	if came.is_empty():
		return "someone of the household within %d tiles comes for Idony" % Combat.NEAR
	print("  export: with Wren unable to steady, %s went for Idony" % ", ".join(PackedStringArray(came)))
	return ""


# --- 2. waking -------------------------------------------------------------------------

func wake_a_sleeper() -> String:
	var s := _scene()
	var w: World = s.w
	var hale = s.hale
	var pc = s.pc
	hale.pos = pc.pos + Vector2i(1, 0)
	s.cole.pos = pc.pos + Vector2i(40, 0)   # nothing amiss
	s.idony.pos = pc.pos + Vector2i(40, 1)
	s.cole.hostile = false
	_asleep(w, hale)
	hale.needs["rest"] = 60.0
	var before := Social.opinion(w, hale.id, pc.id)
	var why := Commands.apply(w, defs, {"type": "wake", "of": hale.id})
	if why != "":
		return why
	if Rouse.asleep(hale):
		return "Halla is awake"
	var ev = w.events[-1] if w.events[-1].kind == "woke" else null
	for e2 in _events(w, "woke", hale.id):
		ev = e2
	if ev == null or String(ev.data.reason) != "woken" or int(ev.data.by) != pc.id:
		return "woke {reason: woken, by: Wren}: %s" % [ev]
	if absf(float(hale.needs.rest) - (60.0 - Rouse.GROGGY_REST)) > 0.01:
		return "a little groggy: rest %s" % hale.needs.rest
	if hale.moodlets.filter(func(m): return m.why == Rouse.WOKEN_WHY).is_empty():
		return "put out (a moodlet)"
	if Social.opinion(w, hale.id, pc.id) > before - 3.0:
		return "woken for nothing, she thinks less of Wren"
	# night, tired: not straight back to bed
	w.time = (w.time / 86400) * 86400 + 86400 + 1 * 3600
	hale.ai["roused_until"] = w.time + Rouse.STAY_UP
	if String(AI.choose(w, defs, hale).name) == "sleep":
		return "just woken, not straight back to bed"
	hale.ai["roused_until"] = 0
	if String(AI.choose(w, defs, hale).name) != "sleep":
		return "(at night, tired, she would sleep: %s)" % AI.choose(w, defs, hale).name
	if EventText.sentence(ev, w, defs).find("woken by") < 0:
		return "the words: %s" % EventText.sentence(ev, w, defs)
	return _problems(w)


func wake_refusals() -> String:
	var s := _scene()
	var w: World = s.w
	var hale = s.hale
	if Commands.apply(w, defs, {"type": "wake", "of": hale.id}).find("awake") < 0:
		return "awake already: said"
	_asleep(w, hale)
	hale.pos = s.pc.pos + Vector2i(4, 0)
	if Commands.apply(w, defs, {"type": "wake", "of": hale.id}).find("Walk over") < 0:
		return "not beside: walk over first"
	if not Rouse.asleep(hale):
		return "a refused wake leaves her asleep"
	_asleep(w, s.tam)
	s.tam.pos = s.pc.pos + Vector2i(30, 0)
	var list := Rouse.sleepers(w, defs, s.pc)
	if not list.has(hale) or list.has(s.tam) or list.has(s.cole):
		return "sleepers within earshot of the household: %s" % [list.map(func(o): return o.name)]
	return ""


func rouse_the_house_and_they_face_it() -> String:
	var s := _scene()
	var w: World = s.w
	var pc = s.pc
	s.idony.hostile = true
	for h in [s.hale, s.tam]:
		_asleep(w, h)
	var before := Social.opinion(w, s.hale.id, pc.id)
	var why := Commands.apply(w, defs, {"type": "rouse"})
	if why != "":
		return why
	if Rouse.asleep(s.hale) or Rouse.asleep(s.tam):
		return "both awake"
	if _events(w, "roused", pc.id).size() != 1 or not bool(_events(w, "roused", pc.id)[0].data.danger):
		return "roused {n, danger}"
	if Social.opinion(w, s.hale.id, pc.id) < before - 0.01:
		return "woken with raiders about, they don't mind"
	# by their stance: Halla (Protect) goes in, Tam (Defensive) stands to: both in the fight now
	if s.hale.combat.is_empty() or s.tam.combat.is_empty():
		return "woken with raiders about, they face it at once: %s / %s" % [s.hale.combat, s.tam.combat]
	if not s.hale.combat.has("target"):
		return "Protect goes in: %s" % [s.hale.combat]
	if Commands.apply(w, defs, {"type": "rouse"}).find("Nobody") < 0:
		return "nobody left asleep: said"
	return _problems(w)


## Parity: Tam, awake, sees raiders near and shouts the house awake, the player among them:
## the player's night (a sleep command, which runs the clock) ends.
func a_villager_who_sees_raiders_wakes_the_house() -> String:
	var s := _scene()
	var w: World = s.w
	var pc = s.pc
	s.cole.pos = pc.pos + Vector2i(10, 0)
	s.idony.pos = pc.pos + Vector2i(11, 0)
	s.cole.hostile = false
	s.tam.pos = pc.pos + Vector2i(-1, 0)
	s.hale.pos = pc.pos + Vector2i(-1, 1)
	pc.needs["rest"] = 40.0
	w.time = (w.time / 86400) * 86400 + 86400 + 23 * 3600 + 30 * 60
	_asleep(w, s.hale)
	s.hale.needs["rest"] = 40.0
	var start := w.events.size()
	# the raiders come on; Cole turns hostile in a few minutes (within the store's reach)
	s.cole.ai.raid.spot = [pc.pos.x, pc.pos.y]
	s.idony.ai.raid.spot = [pc.pos.x, pc.pos.y]
	var why := Commands.apply(w, defs, {"type": "sleep"})
	if why != "":
		return "sleep: " + why
	if Rouse.asleep(pc):
		return "the player's sleep ended"
	var roused := _events(w, "roused", s.tam.id, start)
	if roused.is_empty():
		return "Tam roused the house"
	if Rouse.asleep(s.hale):
		return "Halla woken too"
	var woke := _events(w, "woke", pc.id, start)
	if woke.is_empty() or String(woke[-1].data.reason) != "woken" or int(woke[-1].data.by) != s.tam.id:
		return "Wren woken by Tam: %s" % [woke]
	return _problems(w)


# --- 3-5. words ------------------------------------------------------------------------

func group_homes_in_words() -> String:
	var s := _scene()
	var w: World = s.w
	var home := Places.home_id(w, s.cole)
	if not Places.is_group_home(home):
		return "Cole's home is the band's camp (%s)" % home
	var band = Groups.group_of(w, s.cole)
	if Places.label(w, home) != String(band.name):
		return "the camp in words is the band: %s" % Places.label(w, home)
	if Places.label(w, "homestead").to_lower() != String(w.entities[w.homestead].name).to_lower():   # 0.51: its name in this world
		return "a map place by its label: %s" % Places.label(w, "homestead")
	if Places.label(w, "group:99999") != "a band long gone":
		return "a band gone: %s" % Places.label(w, "group:99999")
	if EventText._place(w, home) != String(band.name) or FightText._place_label(w, home) != String(band.name):
		return "every place-namer goes through Places.label"
	for row in Requests.options(w, defs, s.pc, s.cole):
		if String(row[1]).find("group:") >= 0 or String(row[2]).find("group:") >= 0:
			return "a talk row names the camp by id: %s" % [row]
	return ""


func no_staying_with_a_band() -> String:
	var s := _scene()
	var w: World = s.w
	for row in Requests.options(w, defs, s.pc, s.cole):
		if String(row[0]) == "stay":
			return "staying with a band is not offered: %s" % [row]
	var r := Newcomer.ask_to_stay(w, defs, s.pc, s.cole)   # asked anyway (it crashed: no place entity)
	if bool(r.ok):
		return "a band's camp takes nobody in"
	return ""


func how_they_fight_is_a_friends_knowledge() -> String:
	var s := _scene()
	var w: World = s.w
	if Stances.known(w, s.pc, s.cole):
		return "a bandit's ways aren't known to Wren"
	if Stances.known(w, s.pc, s.hale):
		return "a housemate who isn't a friend: not known either"
	Social.form(w, "friend", s.pc.id, s.hale.id, {}, true)
	w.touch_bonds()
	if not Stances.known(w, s.pc, s.hale):
		return "a friend's are"
	return ""


func the_news_names_the_band() -> String:
	var s := _scene()
	var w: World = s.w
	var band_name := String(Groups.group_of(w, s.cole).name)
	Needs.die(w, defs, s.cole, "wounds")
	var died := _events(w, "died", s.cole.id)
	if died.is_empty() or String(died[-1].data.get("band", "")) != band_name:
		return "the death names the band: %s" % [died]
	News._from_event(w, defs, died[-1])
	var piece := {}
	for it in s.pc.ai.get("news", []):
		if String(it.k) == "died" and int(it.a) == s.cole.id:
			piece = it
	if piece.is_empty():
		return "Wren, beside him, knows of it"
	var said := NewsText.words(w, defs, piece, s.pc)
	if said.find(band_name) < 0 or said.to_lower().find("of " + Places.label(w, "homestead").to_lower()) >= 0:   # (0.51: the homestead by its name)
		return "the words: %s" % said
	return ""


## The player's own pieces (told before 0.45, by the nearest place): read rightly now.
func the_export_news_reads_rightly() -> String:
	var w = _export_world()
	if w == null:
		return ""
	var wren = w.entities[2]
	var n := 0
	for it in wren.ai.get("news", []):
		if String(it.k) == "died" and int(it.a) in [233, 234, 235]:
			var said := NewsText.words(w, defs, it, wren)
			if said.to_lower().find("of " + Places.label(w, "homestead").to_lower()) >= 0 or said.to_lower().find("of the homestead") >= 0:
				return "a bandit of the homestead: %s" % said
			n += 1
			if n == 1:
				print("  export: \"%s\"" % said)
	if n == 0:
		return "Wren's news of the Greyfell band's dead is there"
	return ""


## 1.0 (the designer's hollow-art test, 2026-12-23: Skuli firebolted Odo, a housemate; Thurstan, the
## other housemate, came to Odo's side, and that called Skuli's household to Skuli's: Odo, still under
## Skuli's bolts, was called to defend Skuli from Thurstan, went for him, and Thurstan cut Odo down).
## Whoever you are attacking is never called to your side.
func the_one_you_attack_never_comes_to_your_side() -> String:
	for sd in 6:
		var s := _scene(40 + sd)
		var w: World = s.w
		for e in [s.cole, s.idony]:
			e.alive = false
			e.pos = null
		var pc = s.pc
		var home: int = int(w.place_ids["homestead"])
		if Places.home_id(w, pc) != "homestead":
			Social.form(w, "home", pc.id, home, {}, true)
			w._home_cache.clear()
			w.touch_bonds()
		s.tam.pos = pc.pos + Vector2i(1, 0)
		var start := w.events.size()
		Combat.engage(w, defs, pc, s.tam)
		if int(s.hale.combat.get("target", -1)) != pc.id:
			return "Halla comes to Tam's side, against Wren (%s)" % [s.hale.combat]
		var wrong := _events(w, "ally_joined", s.tam.id, start).filter(func(ev): return int(ev.who[1]) == pc.id)
		if not wrong.is_empty() or int(s.tam.combat.get("target", -1)) == s.hale.id:
			return "Tam, under Wren's attack, is called to Wren's side against Halla (seed %d: %s)" % [40 + sd, s.tam.combat]
		_run(w, 60)
		if w.events.slice(start).any(func(ev): return ev.kind == "attacked" and int(ev.who[0]) == s.hale.id and int(ev.who[1]) == s.tam.id):
			return "Halla, come to Tam's side, struck Tam (seed %d)" % (40 + sd)
	return ""
