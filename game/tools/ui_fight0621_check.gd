extends SceneTree
## 0.62.1 on the real screen, headless (the player's day-235 raid: "I stood there and did nothing.
## The toggle was 'wait' not 'Fight'"). A housemate fighting a raider four tiles from the player,
## the player not in it yet. 0.70 ("I have to click wait sometimes to start fighting"): the fight
## runs itself: the clock goes on, slowed, with no tap, the player joins it (the raider, the
## stance's choice), the strip shows and a toast says who is fighting whom. A tap pauses it and it
## waits; a tap goes on. Once the fight near has been over a while the toggle turns off and the top
## bar is back.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_fight0621_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Combat := preload("res://sim/systems/combat.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Duel := preload("res://tools/duel_lib.gd")

var m
var n := 0
var failed := 0
var h = null
var r = null
var t0 := 0
var end_at := -1
var off_at := -1


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _free(w, p: Vector2i) -> bool:
	if not w.map.in_bounds(p) or not w.map.walkable(p) or w.structure_at(p) != null:
		return false
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.alive and o.pos == p and o.tier == 1:
			return false
	return true


func _near_free(w, p: Vector2i, rad: int) -> Vector2i:
	for d in rad + 1:
		for dy in range(-d, d + 1):
			for dx in range(-d, d + 1):
				if maxi(absi(dx), absi(dy)) == d and _free(w, p + Vector2i(dx, dy)):
					return p + Vector2i(dx, dy)
	return Vector2i(-1, -1)


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m._booting:
		return false
	var w = m.world
	var defs = m.defs
	var hud = m.hud
	var pc = w.pc_entity()
	match n:
		5:
			if is_instance_valid(m.title):
				m.title.queue_free()
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time
			pc.action = null
			pc.combat = {}
			pc.stance = {"intent": "defensive", "method": "ranged"}
			if Inventory.count(pc.inventory, "longbow") == 0:
				Inventory.add(pc.inventory, "longbow", 1)
				w.ledger_change("longbow", 1)
			var home_id := Places.home_id(w, pc)
			for mm in Places.members(w, home_id):
				if mm.id != w.pc and mm.alive:
					h = mm
					break
			if h == null:
				check("a housemate to fight beside", false, "none")
				_finish()
				return true
			h.pos = _near_free(w, pc.pos + Vector2i(2, 0), 3)
			h.tier = 1
			h.action = null
			h.combat = {}
			var store = Places.fullest_store(w, defs, Places.area(w, home_id))
			if store == null:
				store = Places.stores(w, defs, Places.area(w, home_id))[0]
			r = Duel.person(w, defs, "Redbank", _near_free(w, pc.pos + Vector2i(4, 0), 3), ["club"], "defensive", "melee")
			r.tier = 1
			Raids.start(w, defs, r, {"place": home_id, "store": store}, true)
			r.action = null
			r.hostile = true
			Combat.engage(w, defs, h, r)
			check("set: the player is not in the fight", pc.combat.is_empty() and not hud.hold_button.button_pressed, "%s" % pc.combat)
		9:
			# 0.70 (playtest: "I have to click wait sometimes to start fighting"): the fight runs itself
			check("the fight runs the clock by itself", hud.hold_button.button_pressed and m.holding, "pressed %s holding %s" % [hud.hold_button.button_pressed, m.holding])
			check("a toast says who fights whom", "is fighting" in hud._toast.text and h.name in hud._toast.text and not "Tap Fight" in hud._toast.text, hud._toast.text)
			check("the player joins it by itself, on the raider", int(pc.combat.get("target", -1)) == r.id, "%s" % pc.combat)
			check("the fight's screen shows, the toggle says Pause (0.80: Fight/Pause)", hud.in_fight_mode() and hud.hold_button.text == "Tap to pause", hud.hold_button.text)
			t0 = w.time
		19:
			var dt: int = w.time - t0
			var full: float = 10.0 / 60.0 * float(defs.config.clock.game_minutes_per_real_second) * 60.0
			var slow: float = 10.0 / 60.0 * float(defs.config.combat.round_seconds) / float(defs.config.combat.real_seconds_per_round)
			check("the clock is slowed while the household fights near you", dt > 0 and float(dt) <= slow * 2.0 + 10.0,
					"%d game s in 10 frames (full %.0f, slowed %.0f)" % [dt, full, slow])
			hud.hold_button.button_pressed = false   # the tap that pauses it (emits toggled: _on_hold_ended)
			t0 = w.time
		22:
			check("tapped off, the fight waits for the player", not hud.hold_button.button_pressed and w.time == t0 and m._fight_paused, "pressed %s, %d s on" % [hud.hold_button.button_pressed, w.time - t0])
			hud.hold_button.button_pressed = true   # the tap that goes on
		24:
			check("tapped on, it goes on", hud.hold_button.text == "Tap to pause" and m.holding, hud.hold_button.text)
			# the fight near ends: the raider gone off, out of it
			Combat.leave_combat(w, r)
			Combat.leave_combat(w, h)
			r.ai.erase("raid")
			r.hostile = false
			r.pos = _near_free(w, pc.pos + Vector2i(30, 0), 8)
			h.stance = {"intent": "defensive", "method": "melee"}
			end_at = n
		_:
			if end_at > 0 and n > end_at and off_at < 0 and (not hud.hold_button.button_pressed or n > end_at + 900):
				off_at = n
			if off_at > 0 and n == off_at + 4:   # (the words and chips are redrawn every third frame)
				check("the fight over a while, the toggle turns off", not hud.hold_button.button_pressed, "%s, %s" % [hud.hold_button.text, pc.combat])
				check("and the top bar is back", not hud.in_fight_mode() and hud._needs_grid.is_visible_in_tree() and hud._needs_grid.get_parent() == hud._top_box, "fight mode %s" % hud.in_fight_mode())
				check("the toggle says Wait again", hud.hold_button.text == "Wait", hud.hold_button.text)
				_finish()
				return true
	return false
