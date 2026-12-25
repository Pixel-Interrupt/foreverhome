extends SceneTree
## 1.1 hud_whitespace (the designer chose mockup B, "a great use of space"): the statuses (Drenched,
## a sickness, a ward) on the weather line after the weather, the zoom and menu buttons at about
## three-quarters, the clock beside them, and the needs rows straight under, so the map has more
## room. Nothing in the top bar ends past the screen's right edge, with several statuses or none.
## tests/test_ui_hud110.py runs it.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 --script res://tools/ui_hud110_check.gd -- --world-dir /abs/dir --no-new-world [--shots DIR]

const Drench := preload("res://sim/systems/drench.gd")

## The top bar's height with three statuses showing, before 1.1 (measured under xvfb at 411 x 888):
## B is to save the map most of a row and a half.
const OLD_TOP_H := 141.0
const SAVED_LEAST := 25.0

var m
var n := 0
var failed := 0
var started := false
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 60000:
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


func _shot(name: String) -> void:
	if shots == "":
		return
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _r(c: Control) -> Rect2:
	return c.get_global_rect()


## Every visible control in the top bar that ends past the right edge: their names.
func _past_edge(node: Node, edge: float, out: Array) -> Array:
	for c in node.get_children():
		if c is Control and c.is_visible_in_tree():
			if c.get_global_rect().end.x > edge + 0.5:
				out.append("%s %s" % [c.name, c.get_global_rect()])
			_past_edge(c, edge, out)
	return out


func _run() -> void:
	await _frames(10)
	var hud = m.hud
	var pc = m.world.pc_entity()
	var w: float = root.get_visible_rect().size.x
	# one status, the common case: Drenched (red), on the weather line
	pc.ai[Drench.KEY] = Drench.DRENCHED_AT + 10
	m._refresh_hud()
	await _frames(4)
	var place := _r(hud._place)
	var st := _r(hud._statuses)
	var needs := _r(hud._needs_grid)
	var time := _r(hud._time)
	var zoom := _r(hud.zoom_button)
	var menu := _r(hud.menu_button)
	var top := _r(hud.top_panel)
	print("rects: top %s place %s statuses %s needs %s time %s zoom %s menu %s" % [top, place, st, needs, time, zoom, menu])
	check("Drenched shows", hud._statuses.is_visible_in_tree() and hud.statuses_shown().size() == 1, str(hud.statuses_shown()))
	check("...on the weather line", absf(st.get_center().y - place.get_center().y) <= 4.0, "statuses %s weather %s" % [st, place])
	check("...after the weather", st.position.x >= place.end.x - 0.5 and st.position.x - place.end.x <= 24.0, "statuses %s weather %s" % [st, place])
	check("...and not in the weather's own words", not String(hud._place.text).contains("Drenched"), hud._place.text)
	check("zoom and menu at about three-quarters", absf(zoom.size.x - 44.0 * 0.72) <= 3.0 and absf(menu.size.x - 44.0 * 0.72) <= 3.0 and absf(zoom.size.y - 44.0 * 0.72) <= 3.0 and absf(menu.size.y - 44.0 * 0.72) <= 3.0,
			"zoom %s menu %s" % [zoom.size, menu.size])
	check("the clock beside them, right of the weather line", time.end.x <= zoom.position.x + 0.5 and time.position.x >= st.end.x - 0.5 and zoom.end.x <= menu.position.x + 0.5,
			"time %s zoom %s menu %s statuses %s" % [time, zoom, menu, st])
	check("the needs rows straight under the weather line", needs.position.y - maxf(place.end.y, st.end.y) <= 8.0 and needs.position.y >= maxf(place.end.y, st.end.y) - 0.5,
			"weather ends %f, needs start %f" % [maxf(place.end.y, st.end.y), needs.position.y])
	check("the map gains room: the top bar is shorter", top.size.y <= OLD_TOP_H - SAVED_LEAST, "top bar %.0f px tall (was %.0f)" % [top.size.y, OLD_TOP_H])
	var past := _past_edge(hud.top_panel, w, [])
	check("nothing in the top bar ends past the right edge", past.is_empty(), str(past))
	await _shot("hud110_drenched")
	# three at once (drenched, warded, a treated sickness): too many for beside the weather, so they
	# take the row under it, the bar's full width, all three shown
	pc.ai["ward"] = {"until": m.world.time + 3600}
	var dis: String = String(m.defs.ids("diseases")[0])
	pc.conditions.append({"id": dis, "stage": 0, "since": m.world.time, "stage_since": m.world.time, "treated": true})
	m._refresh_hud()
	await _frames(4)
	place = _r(hud._place)
	st = _r(hud._statuses)
	needs = _r(hud._needs_grid)
	print("three: place %s statuses %s needs %s" % [place, st, needs])
	check("three statuses all show", hud.statuses_shown().size() == 3, str(hud.statuses_shown()))
	check("...on a row of their own under the weather, before the needs", st.position.y >= place.end.y - 0.5 and st.end.y <= needs.position.y + 0.5, "weather %s statuses %s needs %s" % [place, st, needs])
	check("...the bar's full width", st.position.x <= place.position.x + 0.5 and hud._status_row.get_global_rect().end.x > _r(hud._time).position.x, str(hud._status_row.get_global_rect()))
	past = _past_edge(hud.top_panel, w, [])
	check("nothing in the top bar ends past the right edge (three statuses)", past.is_empty(), str(past))
	await _shot("hud110_three")
	# a long weather line and four statuses: nothing runs off
	hud.show_clock("Midwinter, day 44 · Year 116", "23:59", "-14°C · Snowstorm · Ancient forest floor")
	hud.show_statuses([["Drenched", "grave"], ["Warded", "good"], ["Feverish (treated)", "neutral"], ["Hungover", "bad"], ["Weak from hunger", "grave"]])
	await _frames(4)
	past = _past_edge(hud.top_panel, w, [])
	check("nothing ends past the right edge with a long line and five statuses", past.is_empty(), str(past))
	check("...and the weather still shows a start", hud._place.get_global_rect().size.x >= 40.0, str(hud._place.get_global_rect()))
	await _shot("hud110_crowded")
	pc.conditions.clear()
	pc.ai.erase(Drench.KEY)
	pc.ai.erase("ward")
	m._refresh_hud()
	await _frames(4)
	place = _r(hud._place)
	needs = _r(hud._needs_grid)
	check("no statuses: none shown", not hud._statuses.is_visible_in_tree() and not hud._status_row.is_visible_in_tree(), str(hud.statuses_shown()))
	check("...and the needs still straight under", needs.position.y - place.end.y <= 8.0, "weather ends %f, needs start %f" % [place.end.y, needs.position.y])
	await _shot("hud110_plain")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
