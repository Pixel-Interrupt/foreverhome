extends SceneTree
## Drives the real game screen headless, as a player would: tap a destination, hold,
## let go, sleep, open the menu. Run with --fixed-fps 60 so each frame is 1/60 s.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Succession := preload("res://sim/systems/succession.gd")

var m
var n := 0
var failed := 0
var t0 := 0
var seq0 := 0
var start_pos := Vector2i.ZERO
var night_frames := 0
var night_drawn := false


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	var w = m.world
	if m._night_pic != null and m._sleeping and m._night_pic.visible and m._night_pic.modulate.a > 0.9 and m._night_pic.p > 0.0:
		night_drawn = true   # 0.46: the tent under the stars, with the night under way
	match n:
		3:
			check("screen built", m.hud != null and m.map_view != null)
			start_pos = w.pc_entity().pos
			t0 = w.time
			m._on_map_tapped(start_pos + Vector2i(12, -2))
			check("tapping open ground doesn't plan a route (the d-pad walks)", w.pc_entity().action == null, "a route was set")
			check("tap doesn't move time", w.time == t0, "time moved")
			check("there's no Centre button: the view stays on the character", not m.hud.has_signal("centre_pressed"))
			m._command({"type": "walk_to", "x": start_pos.x + 12, "y": start_pos.y - 2})  # routes still exist in the sim
			check("a route can still be set by command", w.pc_entity().action != null, "no route")
		5:
			# 0.37: with the fire no longer their whole day, Hale comes over with an offer two
			# seconds in, and its sheet stops the clock: this check is the clock's, so nobody offers.
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time
			seq0 = w.save_seq
			m._on_hold_started()
		185:  # held for 180 frames = 3 real seconds
			m._on_hold_ended()
			var held: int = w.time - t0
			var expect: int = int(3 * m.defs.config.clock.game_minutes_per_real_second * 60)
			check("holding runs the clock at the design's rate", absi(held - expect) <= Sim.TICK, "%d game s for 3 real s, expected %d" % [held, expect])
			check("holding walks the route", w.pc_entity().pos != start_pos, "didn't move")
			t0 = w.time
		200:
			check("letting go stops time", w.time == t0, "time moved after release")
			m.store.flush()
			check("saved when time stops", w.save_seq >= seq0 + 1, "save_seq %d -> %d" % [seq0, w.save_seq])
			t0 = w.time
			w.pc_entity().needs["rest"] = 30.0
			m._on_sleep()
		320:
			# 0.46: the night runs a slice a frame under the tent picture: wait for it (a while)
			if m._sleeping and night_frames < 3000:
				night_frames += 1
				n -= 1
				return false
			check("the night shows the tent under the stars while it runs", night_drawn, "never seen with the night under way")
			check("sleep jumps the clock until rested", w.time - t0 > 4 * Clock.HOUR and w.pc_entity().needs["rest"] >= 100.0, "slept %d s" % (w.time - t0))
			check("sleep ends the fade", not m._sleeping and m._fade.color.a < 0.05, "still fading")
			m._open_menu()
			m._on_hold_started()
			t0 = w.time
		340:
			check("menu shows over the map", m.menu.visible)
			m._on_hold_ended()
			m.menu.closed.emit()
			check("menu closes", not m.menu.visible)
			m.store.flush()
			var on_disk = JSON.parse_string(FileAccess.get_file_as_string(m.store.dir.path_join("world.json")))
			check("the newest state is on disk", int(on_disk.save_seq) == w.save_seq, "disk %s, world %d" % [on_disk.save_seq, w.save_seq])
			var pc = w.pc_entity()
			pc.needs["water"] = 30.0
			pc.needs["food"] = 80.0
			m.hud.drink_pressed.emit()
			m.hud.eat_pressed.emit()
			check("the Drink button drinks", pc.needs.water > 30.0, "water still %.1f" % pc.needs.water)
			check("the Eat button eats", pc.needs.food > 80.0, "food still %.1f" % pc.needs.food)
			pc.needs["rest"] = 100.0
			m.hud.sleep_pressed.emit()
			check("Sleep refuses when not tired", not m._sleeping, "started sleeping")
			check("the Sleep button opens Rest: relax, nap or sleep, each saying why not when rested", m.sheet._title.text == "Rest" and "isn't tired" in _sheet_text_ui(), m.sheet._title.text)   # 0.31+
			m.sheet.close()
			# The d-pad: hold east, then roll to north, then lift.
			start_pos = pc.pos
			t0 = w.time
			m.hud.pad_direction.emit(Vector2i(1, 0))
			check("the pad starts a walk and runs time", m.holding and pc.action != null and pc.action.has("dir"), "no d-pad walk")
		460:  # 1 real s east: 5 game min, a few tiles at the walking pace
			var pc = w.pc_entity()
			check("holding the pad walks east", pc.pos.x > start_pos.x and pc.pos.y == start_pos.y, "at %s from %s" % [pc.pos, start_pos])
			check("the sprite faces the way it walks", not m.map_view._pc.flip_h)
			start_pos = pc.pos
			m.hud.pad_direction.emit(Vector2i(-1, 0))
		520:
			var pc = w.pc_entity()
			check("rolling the thumb changes direction", pc.pos.x < start_pos.x, "at %s from %s" % [pc.pos, start_pos])
			check("the sprite turns", m.map_view._pc.flip_h)
			m.hud.pad_released.emit()
			check("lifting mid-step lets the step finish", m._finishing_step or pc.action == null, "neither finishing nor stopped")
		545:  # a step is at most 60 game s = 12 frames; by now it has finished
			var pc = w.pc_entity()
			check("the step finished and the walk stopped", not m.holding and pc.action == null and pc.pos.x < start_pos.x, "holding %s, action %s" % [m.holding, pc.action])
			t0 = w.time
		560:
			var pc = w.pc_entity()
			check("time stays still after the step", w.time == t0, "time moved")
			m.hud.need_tapped.emit("food")
			check("tapping a need opens its sheet", m.sheet.visible and m.sheet._title.text == "Food", m.sheet._title.text)
			m.sheet.close()
			pc.needs["water"] = 0.0
			pc.health = 0.05
			m._on_hold_started()
		600:
			# 0.94: a death brings the life pages, then the title, then Begin again (the heirs there)
			var pc = w.pc_entity()
			check("dying shows the life pages", not pc.alive and is_instance_valid(m._life_pages), "alive %s, pages %s" % [pc.alive, is_instance_valid(m._life_pages)])
			check("holding stops once dead", not m.holding and m.hud.hold_button.disabled, "still holding")
			t0 = w.time
		620:
			check("time stays still after death", w.time == t0, "time moved")
			if is_instance_valid(m._life_pages):
				for i in m._life_pages.pages.size():
					m._life_pages.next()
		660:
			check("the life looked back on, the title", is_instance_valid(m.title) and w.pc_entity().ai.has("mourned"), "")
			if is_instance_valid(m.title):
				m.title.dismiss()
		700:
			var heirs: Array = Succession.heirs(w, m.defs)
			var hb = null
			if not heirs.is_empty():
				for b in m.sheet.find_children("*", "Button", true, false):
					if b.is_visible_in_tree() and String(b.text) == String(heirs[0].name):
						hb = b
			check("Begin again offers an heir", m.sheet.visible and m.sheet._name == m.BEGIN_TITLE and hb != null, _sheet_text_ui().substr(0, 300))
			if hb != null:
				hb.pressed.emit()
		720:
			var pc = w.pc_entity()
			check("the heir is now the player character", pc.alive and pc.name != "Wren", "pc is %s, alive %s" % [pc.name, pc.alive])
			check("the death screen is gone and the controls are back", not m.hud._death.visible and not m.hud.hold_button.disabled and not m.sheet.visible)
			t0 = w.time
			m._on_hold_started()
		780:
			m._on_hold_ended()
			check("time runs again for the heir", w.time > t0, "time didn't move")
			check("the lineage records both", w.lineage.size() == 2 and int(w.lineage[0].until) > 0, "%s" % [w.lineage])
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


func _sheet_text_ui() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var n = stack.pop_back()
		if n is Label or n is Button:
			out.append(n.text)
		for c in n.get_children():
			stack.append(c)
	return " ".join(out)
