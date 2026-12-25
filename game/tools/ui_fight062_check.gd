extends SceneTree
## 0.62 on the real screen, headless (playtest: "Can't see my HP in fights, or my needs that go down
## with spells... re-add them up the top next to Menu, but maybe a minimalist version of the normal
## UI that only has combat-related stuff"; and "I'm at HP 0 but not dead... make it a second bar
## under HP when HP gets to 0"). 0.80 (the designer: "the stats bar, full screen width. It is the
## map's needs bar with HP/STR added, two rows high"): in a fight the map's own needs bar comes down
## over Fight/Pause, every need with its bar, its last chip HP (number and bar) with STR beside it;
## at HP 0 that chip is Strength's (its number and what is left of it, in danger red), the blows
## taking Strength now. Nothing runs past the screen's right edge, even with every need in a bad
## way. Out of the fight the bar goes back up top; with a hostile only near, the last chip is HP.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_fight062_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Palette := preload("res://view/palette.gd")

var m
var n := 0
var failed := 0
var wolf = null


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


## `-- --shots /abs/dir` (under xvfb-run, not headless): the strip in pictures.
func _shot(name: String) -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i < 0 or i + 1 >= args.size() or DisplayServer.get_name() == "headless":
		return
	if is_instance_valid(m.title):
		m.title.queue_free()
	root.get_texture().get_image().save_png(String(args[i + 1]).path_join(name + ".png"))


func _over_right() -> String:
	var width: float = root.get_visible_rect().size.x
	for c in m.hud.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and c.get_global_rect().end.x > width + 1.0:
			return "%s '%s' ends at %.0f of %.0f" % [c.get_class(), c.get("text") if c.get("text") != null else "", c.get_global_rect().end.x, width]
	return ""


func _chip(id: String) -> Dictionary:
	return m.hud._chips.get(id, {})


## The needs shown on the stats bar: [label, bar value] for each chip in sight.
func _bar_needs() -> Array:
	var out := []
	for id in m.hud._chips:
		var c: Dictionary = m.hud._chips[id]
		if id != "_body" and c.bar.is_visible_in_tree():
			out.append([String(c.name.text), roundi(c.bar.value)])
	return out


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m._booting:
		return false
	var w = m.world
	var hud = m.hud
	var pc = w.pc_entity()
	match n:
		5:
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time
			check("no stats bar out of a fight", not hud.stats_panel.visible and hud._needs_grid.get_parent() == hud._top_box, "")
			pc.spells = ["firebolt", "mend"]
			pc.skills["magic"] = maxf(1.0, float(pc.skills.get("magic", 0.0)))
			pc.needs["warmth"] = 64.0
			pc.needs["rest"] = 33.0
			wolf = Animals.spawn_at(w, m.defs, "wolf", pc.pos + Vector2i(3, 0))
			Combat.engage(w, m.defs, wolf, pc)
		9:
			check("a fight shows the needs bar, down over Fight/Pause", hud.in_fight_mode() and hud.stats_panel.is_visible_in_tree() and hud._needs_grid.get_parent() == hud.stats_panel
					and hud.stats_panel.get_global_rect().end.y <= hud.hold_button.get_global_rect().position.y + 1.0, "fight mode %s" % hud.in_fight_mode())
			var body := _chip("_body")
			check("HP as a number, STR beside it", String(body.name.text).begins_with("HP %d/%d" % [pc.hp, pc.hp_max]) and String(body.state.text).begins_with("STR"), "%s / %s" % [body.name.text, body.state.text])
			check("HP as a bar", body.bar.is_visible_in_tree() and absf(body.bar.value - 100.0 * pc.hp / maxi(1, pc.hp_max)) < 0.5, "%s" % body.bar.value)
			var needs := _bar_needs()
			check("every need on the bar, the spells' among them, at their levels", needs.size() == 5 and needs.has(["Warmth", 64]) and needs.has(["Rest", 33]), "%s" % [needs])
			var over := _over_right()
			check("nothing runs past the right edge", over == "", over)
			# every need in a bad way, at HP 0
			for id in ["food", "water", "rest", "warmth", "belonging"]:
				pc.needs[id] = 4.0
			pc.hp = 0
		8, 11:
			if is_instance_valid(m.title):
				m.title.queue_free()   # (pictures only: the title stands over the screen under xvfb)
		10:
			_shot("fight062_strip")
		13:
			_shot("fight062_strength")
		12:
			var body := _chip("_body")
			var s := int(pc.attributes.get("strength", 10))
			var full := maxi(1, s + int(pc.wounds))
			check("at HP 0 the last chip is Strength's: its number", String(body.name.text) == "STR %d/%d" % [s, full] and String(body.state.text) == "HP 0", "%s / %s" % [body.name.text, body.state.text])
			check("in danger red", body.state.get_theme_color("font_color") == Palette.DANGER
					and (body.bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color == Palette.DANGER, "")
			check("its bar is what's left of Strength", absf(body.bar.value - 100.0 * s / float(full)) < 0.5, "%s" % body.bar.value)
			var over := _over_right()
			check("still nothing past the right edge", over == "", over)
			check("Menu still shows (the fight's row)", hud.fight_menu_button.is_visible_in_tree(), "")
			pc.hp = pc.hp_max
			m._stop_time()   # (0.70: the fight ran the clock itself: stopped, the wolf beside them doesn't start it again)
			Combat.leave_combat(w, pc)
			Combat.leave_combat(w, wolf)
		16:
			check("the stats bar goes when the fight is over", not hud.in_fight_mode() and not hud.stats_panel.is_visible_in_tree(), "")
			check("the top bar is back, the needs in it", hud._needs_grid.is_visible_in_tree() and hud._needs_grid.get_parent() == hud._top_box and hud._time.is_visible_in_tree(), "")
			# a hostile only near: the last chip is HP
			pc.combat = {}
			wolf.combat = {}
			wolf.pos = pc.pos + Vector2i(6, 0)
		19:
			var body: String = hud._chips["_body"].name.text if hud._chips.has("_body") else ""
			check("a hostile near: the last chip is HP", body.begins_with("HP"), body)
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false
