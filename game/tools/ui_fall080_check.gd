extends SceneTree
## 0.80 on the real screen: casting's warning, and a collapse in a fight.
##  - In a fight on Protect · Magic (ward known), rest at 50: the line over the log says the next Ward
##    leaves you exhausted; at 35 that you're too spent to cast; nothing with rest full; nothing off a
##    fight.
##  - The player collapses in the fight (rest run out): the night doesn't come while the fight goes on,
##    the fight's screen stays, the line says they've collapsed and can't act, the log says so, and the
##    player takes no turn; the clock runs the fight by itself.
##  - The fight over, the night comes.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 --script res://tools/ui_fall080_check.gd -- --world-dir /abs/dir --no-new-world
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Magic := preload("res://sim/systems/magic.gd")

var m
var n := 0
var failed := 0
var started := false


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 40000:
		print("FAIL timed out")
		quit(1)
	if m.world == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var hud = m.hud
	var pc = w.pc_entity()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time   # (no offer cards over the fight)
	pc.action = null
	for sp in ["ward"]:
		if not Magic.knows(pc, sp):
			Magic.learn(w, defs, pc, sp)
	pc.stance = {"intent": "protect", "method": "magic"}
	pc.ai.erase("card")
	for nd in defs.ids("needs"):
		pc.needs[nd] = 100.0
	pc.needs["rest"] = 50.0
	await _frames(5)
	check("off a fight: no warning line", hud.fight_warn_shown() == "", hud.fight_warn_shown())

	# --- a fight: a sturdy wolf, so it lasts ---------------------------------------------------
	pc.hp_max = 400
	pc.hp = 400
	pc.attributes["strength"] = 200
	var wolf = Animals.spawn_at(w, defs, "wolf", pc.pos + Vector2i(2, 0))
	wolf.hp_max = 9000
	wolf.hp = 9000
	Combat.engage(w, defs, wolf, pc)
	m._stop_time()
	m._fight_paused = true   # (held still while the words are read)
	pc.needs["rest"] = 50.0
	await _frames(12)
	check("a fight puts the screen in its fight mode", hud.in_fight_mode(), "combat %s" % [pc.combat])
	check("rest 50, Protect · Magic: the next Ward leaves you exhausted", hud.fight_warn_shown() == "One more Ward and you'll be exhausted.", hud.fight_warn_shown())
	var warn_r: Rect2 = hud._fight_warn.get_global_rect()
	var log_r: Rect2 = hud._log_box.get_global_rect()
	check("the line sits over the log", warn_r.end.y <= log_r.position.y + 1.0, "warn %s log %s" % [warn_r, log_r])
	check("the line fits the screen", warn_r.end.x <= root.get_visible_rect().size.x + 1.0, "%s" % warn_r)
	pc.needs["rest"] = 35.0
	await _frames(6)
	check("rest 35: too spent to cast", hud.fight_warn_shown() == "Exhausted: too spent to cast.", hud.fight_warn_shown())
	pc.needs["rest"] = 100.0
	await _frames(6)
	check("rest full: nothing to say", hud.fight_warn_shown() == "", hud.fight_warn_shown())

	# --- the collapse ---------------------------------------------------------------------------
	pc.needs["rest"] = 0.0
	var at = pc.pos
	m._fight_paused = false
	hud.hold_button.button_pressed = true
	var fell := -1
	for i in 1800:
		await process_frame
		pc.hp = maxi(pc.hp, 200)
		pc.needs["rest"] = 0.0
		if pc.action != null and String(pc.action.type) == "sleep":
			fell = w.time
			at = pc.pos
			break
	check("the player collapses in the fight", fell >= 0, "rest %.1f action %s" % [float(pc.needs.rest), pc.action])
	await _frames(90)
	for i in 60:
		await process_frame
		pc.hp = maxi(pc.hp, 200)
	check("no night while the fight goes on", not m._sleeping and m._night.is_empty(), "sleeping %s" % m._sleeping)
	check("the fight's screen stays", hud.in_fight_mode(), "")
	check("the line says they've collapsed", hud.fight_warn_shown() == "You've collapsed. You can't act until you wake.", hud.fight_warn_shown())
	var said: Array = hud.this_fight().map(func(l): return String(l.text))
	check("the log says so", said.any(func(t): return t.contains("collapses from exhaustion and can't fight on")), "%s" % [said])
	check("the fight runs on by itself", w.time > fell + 30, "time %d fell %d" % [w.time, fell])
	var deeds: Array = w.events.filter(func(ev): return int(ev.t) > fell and not ev.who.is_empty() and int(ev.who[0]) == pc.id \
			and String(ev.kind) in ["attacked", "cast", "took_up", "gave_ground", "fled"])
	check("the collapsed player takes no turn", deeds.is_empty() and pc.pos == at, "%s at %s (was %s)" % [deeds.map(func(ev): return ev.kind), pc.pos, at])
	check("still asleep", pc.action != null and String(pc.action.type) == "sleep", "%s" % [pc.action])

	# --- the fight over: the night comes --------------------------------------------------------
	wolf.combat = {}
	wolf.hostile = false
	wolf.ai["leaving"] = 1
	wolf.pos = pc.pos + Vector2i(30, 0) if w.map.walkable(pc.pos + Vector2i(30, 0)) else wolf.pos
	Combat.leave_combat(w, wolf)
	var night := false
	for i in 600:
		await process_frame
		if m._sleeping:
			night = true
			break
	check("the fight over, the night comes", night, "combat %s sleeping %s" % [pc.combat, m._sleeping])
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
