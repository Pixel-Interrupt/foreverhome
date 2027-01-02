extends SceneTree
## 1.1 (vision_village_mockups): pictures of the Vision's scenes for the designer's notes, on the real
## screen. For each scene asked for (all by default): the opening as the phone shows it, then the
## whole land at once (the camera pulled out to fit it). Not a check: nothing passes or fails.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 1080x2334 --fixed-fps 60 \
##       --script res://tools/shots_vision110.gd -- --world-dir /abs/dir --no-new-world --shots /abs/out \
##       [--only hunters,smiths] [--prefix before] [--wait 90]
## 1.7: --at 3,8,15: instead, the phone's view at each of those seconds into the scene (60 frames a second).

const Vision := preload("res://sim/systems/vision.gd")

var m
var n := 0
var started := false
var shots := ""
var only: Array = []
var prefix := "vision"
var at: Array = []
var wait := 90   # frames into a scene before the pictures (the folk at their work, the lamps lit)


func _arg(name: String, fallback: String) -> String:
	var args := OS.get_cmdline_user_args()
	var i := args.find(name)
	return String(args[i + 1]) if i >= 0 and i + 1 < args.size() else fallback


func _initialize() -> void:
	shots = _arg("--shots", "")
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	var o := _arg("--only", "")
	if o != "":
		only = Array(o.split(","))
	prefix = _arg("--prefix", prefix)
	wait = int(_arg("--wait", str(wait)))
	var a := _arg("--at", "")
	if a != "":
		at = Array(a.split(",")).map(func(t): return float(t))
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _process(_delta: float) -> bool:
	n += 1
	if n > 200000:
		print("timed out")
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
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	var path := shots.path_join(name + ".png")
	root.get_texture().get_image().save_png(path)
	print("shot ", path)


func _button(words: String):
	if not m.sheet.visible:
		return null
	for b in m.sheet.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion() and b.is_visible_in_tree() and String(b.text).to_lower().contains(words.to_lower()):
			return b
	return null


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
	m._dream().offer()
	await _frames(3)
	var yes = _button("Dream first")
	if yes == null:
		print("no dream offered")
		quit(1)
		return
	yes.pressed.emit()
	if m.between_ui != null and m.between_ui.visible:
		m.between_ui.finish()
	await _frames(6)
	var dv = m._dream()
	if m.sheet.visible:
		m.sheet.close()
	dv._start_vision()
	await _frames(3)
	var vp = dv.vision
	var ids: Array = Vision.ids(m.defs)
	for i in ids.size():
		var id := String(ids[i])
		await _frames(1)
		if not at.is_empty() and (only.is_empty() or id in only):
			var gone := 0
			for t in at:
				await _frames(int(t * 60.0) - gone)
				gone = int(t * 60.0)
				_shot("%s_%02d_%s_at%04.1f" % [prefix, i + 1, id, t])
				print("  %s at %.1f s: game minute %.1f, zoom %.2f" % [id, t, (m.world.time - dv._t0) / 60.0, m.map_view._camera.zoom.x])
		elif only.is_empty() or id in only:
			await _frames(wait)
			_shot("%s_%02d_%s_phone" % [prefix, i + 1, id])
			var mv = m.map_view
			var w = m.world
			mv.framing = false
			mv.following = false
			var size: Vector2 = mv.get_viewport_rect().size
			var z := minf(size.x / float(w.map.width * mv.T), size.y / float(w.map.height * mv.T))
			for k in 3:
				mv._camera.zoom = Vector2.ONE * z
				mv._camera.position = Vector2(w.map.width, w.map.height) * mv.T * 0.5
				mv._camera.reset_smoothing()
				mv.paint_more()
				await process_frame
			vp.hide()
			await _frames(2)
			_shot("%s_%02d_%s_whole" % [prefix, i + 1, id])
			vp.show()
		vp.go_button.pressed.emit()
	print("done")
	quit(0)
