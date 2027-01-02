extends SceneTree
## 1.0 (vision_no_black, vision_scenes_more, vision_villages_flavour) on the real screen (411 x 888;
## view/dream_view.gd, view/map_view.gd's `keep_in`, sim/systems/vision.gd):
##   1. Straight into the Vision (past the in-between screens and the first two nights): every scene
##      is run to its end on its own clock (DreamView.speed, a few times quicker), and on every frame
##      of every scene no frame past the land's edge: the camera's view lies inside the scene's land.
##   2. The new beats seen on the screen: the raiders' houses alight (a fire caught, in view), the
##      traders trading at the market (a trade made, the traders in view), the wolf hunters sitting by
##      their campfire (both sat, the fire in view); each village's homes in view at the opening.
##      1.7: the caravan's hurt mended by its healers, the fire and a tent in view; the explorer's snow
##      falling; Stonebarrow's smelter drawn aglow. And on no frame of any scene is there a walking
##      line or a ring at its end (npe_vision_no_line).
##   3. The camera on each scene's folk at its end; the last Go on: "The dream fades".
## Screenshots to --shots (one a new beat and one a village).
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_vision100_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Vision := preload("res://sim/systems/vision.gd")
const Clock := preload("res://sim/core/clock.gd")
const Apprentice := preload("res://sim/systems/apprentice.gd")

const PHONE_W := 411.0
const PHONE_H := 888.0
const SPEED := 3.0      # the scenes' clock x this here (every frame still looked at)
const EDGE := 0.51      # pixels of slack (the camera's own rounding)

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
		DirAccess.make_dir_recursive_absolute(shots)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 120000:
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


## The frame last drawn, saved (no frames waited: every frame of a scene is looked at).
func _shot(name: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _title() -> String:
	return String(m.sheet._title.text) if m.sheet.visible else "(closed)"


func _button(words: String):
	if not m.sheet.visible:
		return null
	for b in m.sheet.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion() and b.is_visible_in_tree() and String(b.text).to_lower().contains(words.to_lower()):
			return b
	return null


## Where tile `p` (its middle) is drawn on the screen.
func _tile_on_screen(p: Vector2i) -> Vector2:
	var mv = m.map_view
	return mv.get_global_transform_with_canvas() * ((Vector2(p) + Vector2(0.5, 0.5)) * mv.T)


func _in_view(p: Vector2i, vp) -> bool:
	var s := _tile_on_screen(p)
	return s.x >= 0.0 and s.x <= PHONE_W and s.y >= vp.top.get_global_rect().end.y - 8.0 and s.y <= vp.foot.get_global_rect().position.y + 8.0


## How far past the land the screen shows now (0 when it shows only land), in pixels, and where.
func _past_edge() -> Array:
	var mv = m.map_view
	var v: Rect2 = mv.view_rect()
	var land := Rect2(Vector2.ZERO, Vector2(m.world.map.width, m.world.map.height) * mv.T)
	var past := maxf(maxf(land.position.x - v.position.x, land.position.y - v.position.y), maxf(v.end.x - land.end.x, v.end.y - land.end.y))
	return [past, "view %s, land %s" % [v, land]]


func _run() -> void:
	m._new_world_due = false
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m.new_world.queue_free()
		m.new_world = null
	await _frames(3)
	if m.season_card.visible:
		m.season_card.hide()
	if m.sheet.visible:
		m.sheet.close()
	var real = m.world
	var rpc = real.pc_entity()
	rpc.ai.erase("offer")
	rpc.ai.erase("petition")
	m.dirty = true
	m._save_now()
	m.store.flush()

	# --- into the dream, then straight to the Vision ---
	m._dream().offer()
	await _frames(3)
	var yes = _button("Dream first")
	check("into the dream", yes != null, _title())
	if yes == null:
		_end()
		return
	yes.pressed.emit()
	if m.between_ui != null and m.between_ui.visible:
		m.between_ui.finish()
	await _frames(6)
	var dv = m._dream()
	if m.sheet.visible:
		m.sheet.close()
	dv.speed = SPEED
	dv._start_vision()
	await _frames(3)
	var vp = dv.vision
	check("the Vision", dv.night == "vision" and vp != null and vp.is_visible_in_tree(), dv.night)
	if vp == null:
		_end()
		return
	var defs = m.defs
	var ids: Array = Vision.ids(defs)
	var worst_all := 0.0
	for i in ids.size():
		var id := String(ids[i])
		await _frames(1)
		var sc: Dictionary = dv._scene
		var w = sc.get("world")
		check("%s on screen" % id, String(sc.get("id", "")) == id and w == m.world, String(sc.get("id", "")))
		if w == null:
			continue
		var t0: int = dv._t0
		var frames := 0
		var worst := 0.0
		var worst_at := ""
		var shot_beat := false
		var beat := ""
		var opening_homes := -1
		var lines := 0   # 1.7 (npe_vision_no_line): frames a walking line or its ring was drawn
		var held := 0
		while held < 10 and frames < 6000:
			await process_frame
			frames += 1
			if m.map_view._route.visible or m.map_view._goal.visible:
				lines += 1
				if lines == 1:
					_shot("vision100_%02d_%s_line" % [i + 1, id])
			var pe := _past_edge()
			if float(pe[0]) > worst:
				worst = float(pe[0])
				worst_at = "frame %d: %s" % [frames, pe[1]]
			if frames == 3 and not id in Vision.LEAD or (frames == 3 and id == "longships"):
				opening_homes = _homes_in_view(w, defs, vp)
				_shot("vision100_%02d_%s" % [i + 1, id])
			if not shot_beat:
				beat = _beat(id, w, sc, vp)
				if beat != "":
					shot_beat = true
					_shot("vision100_%02d_%s_beat" % [i + 1, id])
			if w.time >= Vision.end_of(sc, t0):
				held += 1
		worst_all = maxf(worst_all, worst)
		check("%s: no frame past the land's edge (%d frames, %dx%d land)" % [id, frames, w.map.width, w.map.height], worst <= EDGE, "%.1f px past at %s" % [worst, worst_at])
		check("%s: no walking line or ring" % id, lines == 0, "%d frames of %d" % [lines, frames])
		check("%s: ran to its end" % id, w.time >= Vision.end_of(sc, t0), "%d of %d" % [w.time - t0, Vision.end_of(sc, t0) - t0])
		if id in ["longships", "traders", "wizard", "shieldwall", "explorer", "smiths"]:
			check("%s: the new beat seen on the screen (%s)" % [id, beat], beat != "", "never in view")
		if opening_homes >= 0:
			check("%s: three homes or more in view as it opens (%d)" % [id, opening_homes], opening_homes >= 3, "")
		var focus: Array = dv._focus()
		var shown := 0
		for e in focus:
			if _in_view(e.pos, vp):
				shown += 1
		check("%s: the camera on its folk at the end (%d of %d in view)" % [id, shown, focus.size()], focus.size() > 0 and shown * 2 >= focus.size(), "")
		vp.go_button.pressed.emit()
	print("  the furthest past the land's edge on any frame of any scene: %.2f px" % worst_all)
	await _frames(4)
	check("the dream fades", _title() == "The dream fades", _title())
	m.sheet.dismiss()
	await _frames(6)
	check("woken: the real world back", m.world == real and not m._in_dream(), _title())
	_end()


## The homes (a structure with beds) whose middle is in view.
func _homes_in_view(w, defs, vp) -> int:
	var k := 0
	for st in w.structures:
		var d: Dictionary = defs.get_def("structures", String(st.type))
		if int(d.get("capacity", 0)) > 0:
			var fp: Array = d.footprint
			if _in_view(Vector2i(int(st.pos[0]) + int(fp[0]) / 2, int(st.pos[1]) + int(fp[1]) / 2), vp):
				k += 1
	return k


## The scene's new beat, once it shows: words for it, else "".
func _beat(id: String, w, sc: Dictionary, vp) -> String:
	match id:
		"longships":
			for st in w.structures:
				if st.has("fire") and int(st.fire.get("c", 0)) == 1 and _in_view(Vector2i(int(st.pos[0]) + 1, int(st.pos[1]) + 1), vp):
					return "a house of the far village alight, in view"
		"shieldwall":
			if not sc.has("over_at"):
				return ""
			var camp := 0
			for st in w.structures:
				if String(st.type) in ["campfire", "tent", "oxcart"] and _in_view(Vector2i(int(st.pos[0]), int(st.pos[1])), vp):
					camp += 1
			for ev in w.events:
				if int(ev.t) >= int(sc.over_at) and String(ev.kind) == "mended" and int(ev.data.hp) > 0:
					var a = w.entities[int(ev.who[0])]
					var b = w.entities[int(ev.who[1])]
					if _in_view(a.pos, vp) and _in_view(b.pos, vp) and camp >= 3:
						return "%s mending %s by the camp, in view" % [a.name, b.name]
		"explorer":
			if String(w.weather.get("sky", "")) == "snow" and Clock.season(w.time, m.defs.config.calendar) == "winter":
				return "the explorer's camp under falling snow"
		"smiths":
			for st in w.structures:
				if String(st.type) == "smelter" and String(m.map_view._fx.smelters_drawn.get(int(st.id), "")) == "glow" and _in_view(Vector2i(int(st.pos[0]), int(st.pos[1]) + 1), vp):
					return "the smelter aglow, in view"
		"traders":
			for ev in w.events:
				if String(ev.kind) == "traded":
					var a = w.entities.get(int(ev.who[0]))
					if a != null and _in_view(a.pos, vp):
						return "%s trading at the market, in view" % a.name
		"wizard":
			if not sc.has("camp"):
				return ""
			var fire = null
			for st in w.structures:
				if String(st.type) == "campfire" and float(st.get("fuel", 0.0)) > 0.0:
					fire = st
			if fire == null or not _in_view(Vector2i(int(fire.pos[0]), int(fire.pos[1])), vp):
				return ""
			var sat := 0
			for fid in w.arena.sides.you:
				var e = w.entities[int(fid)]
				if e.ai.has(Vision.SIT) and e.action != null and String(e.action.get("process", "")) == "cook_meat":
					sat += 1
			if sat == 2:
				return "the pair sat cooking by their lit campfire, in view"
	return ""


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
