extends SceneTree
## 1.7 (moon_scene_hang; the designer: "For the last couple of releases, the last few frames of the
## overnight moon animation hang for a second or so"): a night on the real screen (view/night_tent.gd,
## main._night_tick), every frame of it looked at: the moon as drawn goes on moving until the picture has
## gone, for a sleep until rested and a sleep until morning, and no frame at the night's end holds it up.
## The moon is found in what the picture draws (a recorder in the canvas item's place), so the check knows
## nothing of how it is worked out.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_moon170_check.gd -- --world-dir /abs/dir --no-title --no-new-world \
##       [--save /abs/save.json] [--measure] [--shots /abs/dir]
## --save: a played world to sleep in (copied into --world-dir). --measure: prints the night's costliest
## frames and the last ones one by one, and holds that the frame you wake in is no hitch (not held in the
## suites: on a shared machine the wall clock says little).

const NightTent := preload("res://view/night_tent.gd")
const Clock := preload("res://sim/core/clock.gd")

const VIEW := Vector2(411, 888)
const STILL_MOST := 0.3     # seconds of the picture's own time the moon may stand still in the night's last part
const LAST := 0.6           # ...which begins once the moon is this far over
const SEEN := 0.15          # the picture counts as gone below this alpha
const WAKE_MOST := 12.0     # the costliest frame as you wake, at most this many ordinary frames of the night

var m
var n := 0
var failed := 0
var started := false
var measure := false
var shots := ""


## Stands where the picture's canvas item would: keeps the rects drawn.
class Recorder:
	var rects := []
	func draw_rect(r: Rect2, c: Color, _filled := true, _w := -1.0, _aa := false) -> void:
		rects.append([r, c])


func _arg(name: String) -> String:
	var args := OS.get_cmdline_user_args()
	var i := args.find(name)
	return String(args[i + 1]) if i >= 0 and i + 1 < args.size() else ""


func _initialize() -> void:
	measure = OS.get_cmdline_user_args().has("--measure")
	shots = _arg("--shots")
	var save := _arg("--save")
	if save != "":
		DirAccess.make_dir_recursive_absolute(_arg("--world-dir"))
		DirAccess.copy_absolute(save, _arg("--world-dir").path_join("world.json"))
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok and not measure:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 200000:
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


## The moon's middle as the picture draws it at this moment.
func _moon(t: float, p: float, scene: Dictionary) -> Vector2:
	var r := Recorder.new()
	NightTent.draw(r, VIEW, t, p, NightTent.CELL, scene)
	var sum := Vector2.ZERO
	var k := 0
	for row in r.rects:
		var c: Color = row[1]
		if Color(c, 1.0).is_equal_approx(NightTent.MOON) or Color(c, 1.0).is_equal_approx(NightTent.MOON_SHADOW):
			sum += (row[0] as Rect2).get_center()
			k += 1
	return sum / maxf(1.0, float(k))


func _run() -> void:
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(3)
	await _clear()
	for kind in [["until rested", {"type": "sleep"}], ["until morning", {"type": "sleep", "morning": true}]]:
		await _a_night(String(kind[0]), kind[1])
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _clear() -> void:
	if m.season_card.visible:
		m.season_card.hide()
	if m.sheet.visible:
		m.sheet.close()
	var pc = m.world.pc_entity()
	for k in ["offer", "petition"]:
		pc.ai.erase(k)
	m.store.flush()
	await _frames(3)


## The player laid down in the evening, tired and fed, and the night's every frame.
func _a_night(name: String, cmd: Dictionary) -> void:
	var w = m.world
	var pc = w.pc_entity()
	# on to the next evening, time passing as it does (a played world's own day, its villagers' places)
	var evening: int = Clock.day(w.time) * Clock.DAY + 20 * Clock.HOUR
	if evening <= w.time:
		evening += Clock.DAY
	preload("res://sim/sim.gd").run(w, m.defs, mini(evening - w.time, 6 * Clock.HOUR) if not measure else evening - w.time)
	for id in m.defs.ids("needs"):
		if pc.needs.has(id):
			pc.needs[id] = 100.0
		if m.defs.get_def("needs", id).change.driver == "awake":
			pc.needs[id] = 45.0
	pc.action = null
	pc.injuries.clear()
	pc.conditions.clear()
	await _clear()
	var slept_from: int = w.time
	m._on_sleep(cmd)
	if m._night.is_empty():
		check("%s: lies down" % name, false, m.hud.toast_text() if m.hud.has_method("toast_text") else "refused")
		return
	var rows := []   # [the picture's seconds, p, the moon, this frame's milliseconds, done, alpha]
	var last := Time.get_ticks_usec()
	var guard := 0
	while m._night_pic.visible and guard < 60000:
		guard += 1
		await process_frame
		var now := Time.get_ticks_usec()
		var pic = m._night_pic
		rows.append([float(pic.t), float(pic.p), _moon(float(pic.t), float(pic.p), pic.scene), (now - last) / 1000.0, bool(m._night.get("done", false)), pic.modulate.a if pic.visible else 0.0, w.time])
		if shots != "" and rows.size() % 30 == 0:
			root.get_texture().get_image().save_png(shots.path_join("moon_%s_%04d.png" % [name.replace(" ", "_"), rows.size()]))
		last = Time.get_ticks_usec()
	_judge(name, rows, slept_from)
	await _frames(5)


func _judge(name: String, rows: Array, slept_from: int) -> void:
	var first: Vector2 = rows[0][2]
	var far := 0.0
	for r in rows:
		far = maxf(far, first.x - (r[2] as Vector2).x)
	# the longest the moon stands still from LAST of its way over until the picture has gone
	var still := 0.0
	var still_from := ""
	var at: Vector2 = rows[0][2]
	var since: float = rows[0][0]
	var wall := 0.0        # ...and in real milliseconds
	var wall_still := 0.0
	var over := false
	for r in rows:
		var q: Vector2 = r[2]
		if float(r[5]) < SEEN and bool(r[4]):
			break
		wall += float(r[3])
		if first.x - q.x >= LAST * far:
			over = true
		if q.distance_to(at) > 0.01:
			at = q
			since = r[0]
			wall = 0.0
		elif over and float(r[0]) - since > still:
			still = float(r[0]) - since
			wall_still = maxf(wall_still, wall)
			still_from = "from %.2f s, p %.3f, the clock %s, %s" % [since, r[1], _clock(int(r[6])), "awake" if bool(r[4]) else "asleep"]
	var back := 0
	for i in range(1, rows.size()):
		if float(rows[i][5]) >= SEEN and (rows[i][2] as Vector2).x > (rows[i - 1][2] as Vector2).x + 0.01:
			back += 1
	var ms := rows.filter(func(r): return not bool(r[4])).map(func(r): return float(r[3]))
	ms.sort()
	var usual: float = ms[ms.size() / 2] if not ms.is_empty() else 0.0
	var wake := 0.0
	var k := -1
	for i in rows.size():
		if bool(rows[i][4]) and k < 0:
			k = i
		if k >= 0 and i <= k + 2:
			wake = maxf(wake, float(rows[i][3]))
	print("  %s: slept %.1f h, %d frames, %.1f s of picture, a usual frame %.0f ms, waking %.0f ms; the moon still at most %.2f s (%.0f ms real) %s" % [name,
			float(int(rows[-1][6]) - slept_from) / Clock.HOUR, rows.size(), float(rows[-1][0]), usual, wake, still, wall_still, still_from])
	if measure:
		var worst := range(rows.size())
		worst.sort_custom(func(a, b): return float(rows[a][3]) > float(rows[b][3]))
		for i in worst.slice(0, 8):
			print("    frame %d: %.0f ms, p %.3f, clock %s%s" % [i, rows[i][3], rows[i][1], _clock(int(rows[i][6])), ", awake" if bool(rows[i][4]) else ""])
		for i in range(maxi(0, k - 6), rows.size()):
			if i < k + 6 or i % 6 == 0:
				print("    last: frame %d t %.2f: %.0f ms, p %.3f, moon %s, alpha %.2f, clock %s%s" % [i, rows[i][0], rows[i][3], rows[i][1], rows[i][2], rows[i][5], _clock(int(rows[i][6])), ", awake" if bool(rows[i][4]) else ""])
	check("%s: the moon plays through to the end" % name, still <= STILL_MOST, "it stood still %.2f s %s" % [still, still_from])
	check("%s: the moon never goes back" % name, back == 0, "%d times" % back)
	if measure:
		check("%s: no frame holds the morning up" % name, wake <= maxf(60.0, usual * WAKE_MOST), "%.0f ms on waking, %.0f usual" % [wake, usual])


static func _clock(t: int) -> String:
	return "%02d:%02d" % [Clock.hour(t), Clock.minute(t)]
