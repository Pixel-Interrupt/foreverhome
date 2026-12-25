extends SceneTree
## 0.49: the title comes up while the game loads behind it (view/boot.gd). With a display (the
## title is never made headless), through the real start-up: the title is up before the game
## is; a tap on it then says the homestead is being got ready and nothing goes through to the
## game; once the game is up the title goes by itself (it was tapped), and the game under it
## was built whole (Lazy.WARM loaded, nothing left to compile mid-walk). Prints the timings.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --script res://tools/check_title049.gd -- --world-dir /abs/dir

const Lazy := preload("res://sim/core/lazy.gd")
const Sound := preload("res://view/sound.gd")   # 1.0 (title_music)

const WALL_LIMIT_MS := 300000

var boot
var t0 := 0
var title_at := -1
var tapped_at := -1
var up_at := -1
var failed := 0
var main = null     # 0.51: the game, to see the new-world flow follow the title
var gone_at := -1
var music_checked := false   # 1.0 (title_music)
# 1.1 (startup_bar): the title's loading bar, sampled every frame from the title appearing
var bar_seen: Array = []      # [ms, the bar's place (title.loading), drawn (title.bar_shown)] while the game loads
var bar_after: Array = []     # [ms, drawn, alpha] after the game is up
var bar_done := false
var prompt_loading: Array = []   # 1.1 (tap_to_continue): the prompt's [words, ready] while the game loads


func _initialize() -> void:
	t0 = Time.get_ticks_msec()
	boot = load("res://view/boot.tscn").instantiate()
	root.add_child(boot)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_d: float) -> bool:
	var now := Time.get_ticks_msec() - t0
	if Time.get_ticks_msec() - t0 > WALL_LIMIT_MS:
		check("started within the limit", false)
		return _finish()
	if title_at < 0 and is_instance_valid(boot) and boot.title != null:
		title_at = now
		check("the title is up before the game is", not boot.done, "the game was up first")
	if title_at >= 0 and is_instance_valid(boot) and boot.title != null and is_instance_valid(boot.title):
		var tt = boot.title
		if tt.has_method("prompt_state"):
			if not boot.done:
				prompt_loading.append(tt.prompt_state())
		if not boot.done:
			bar_seen.append([now, float(tt.get("loading") if tt.get("loading") != null else -1.0), tt.has_method("bar_visible") and tt.bar_visible()])
		elif not bar_done:
			bar_after.append([now, float(tt.get("bar_shown") if tt.get("bar_shown") != null else -1.0), tt.has_method("bar_visible") and tt.bar_visible()])
	# 1.0 (title_music; the designer: "the music should kick in as soon as the tap anywhere screen
	# loads, and the music should be credited down the bottom the same way the art is"): playing
	# within a few seconds of the title, before the game behind it is up, and credited on it
	if title_at >= 0 and not music_checked and is_instance_valid(boot) and boot.title != null \
			and (Sound.now_playing() != "" or now - title_at > 4000 or boot.done):
		music_checked = true
		var st := Sound.state()
		check("1.0: the title's music plays from the title, before the game is up", Sound.now_playing() != "" and String(st.get("mood", "")) == "title" and not boot.done,
				"%s, game up %s, %d ms after the title" % [st, boot.done, now - title_at])
		var line: String = boot.title.music_line()
		check("1.0: the song is credited at the bottom of the title", line.begins_with("Music: ") and Sound.now_playing() != "" and line.contains(String(Sound.TRACKS[Sound.now_playing()][0])), line)
	if title_at >= 0 and tapped_at < 0 and is_instance_valid(boot) and not boot.done:
		tapped_at = now
		var up := InputEventMouseButton.new()
		up.button_index = MOUSE_BUTTON_LEFT
		up.pressed = false
		boot.title._gui_input(up)
		check("a tap before the game is ready waits, and says so", boot.title.waiting and is_instance_valid(boot.title) and not boot.title._leaving)
	if up_at < 0 and is_instance_valid(boot) and boot.done:
		up_at = now
		_bar_checks()
		var m = boot.main
		main = m
		check("the game came up whole behind the title", m != null and m.world != null and m.hud != null and not m._booting)
		check("its scripts all loaded first (Lazy.WARM)", Lazy.warm() == 0)
		check("and made no title of its own", m.title == boot.title)
		check("1.0: and no music of its own (the title's plays on)", Sound._it != null and Sound._it.get_parent() == root and m.find_children("*", "", false, false).all(func(c): return c.get_script() != Sound))
	if up_at >= 0 and not is_instance_valid(boot) and gone_at < 0 and Sound.now_playing() != "":
		# 1.0 (the designer: "continue the title music when the main map loads, and credit it there
		# as well"): the map's day music doesn't cut in over the title's song, and the map credits it
		var tr := Sound.now_playing()
		Sound.mood("day")
		check("1.0: the title's song carries on unbroken into the map", Sound.now_playing() == tr and not bool(Sound.state().get("fading", true)), str(Sound.state()))
		main.hud._song_step()
		check("1.0: and the map credits it", String(main.hud.song.text).contains(String(Sound.TRACKS[tr][0])), String(main.hud.song.text))
		Sound.mood("title")
	if up_at >= 0 and not bar_done and (not is_instance_valid(boot) or now - up_at > 1500):
		bar_done = true
		var full: bool = bar_after.any(func(sm): return float(sm[1]) >= 1.0)
		var faded: bool = bar_after.is_empty() or not bool(bar_after[-1][2])
		check("1.1: once the game is up the bar fills and goes (not held full)", (full and faded) or not is_instance_valid(boot), "%s" % [bar_after.slice(maxi(0, bar_after.size() - 3))])
	if up_at >= 0 and not is_instance_valid(boot):
		if gone_at < 0:
			gone_at = now
			print("TIMES title %d ms, tapped %d ms, playable %d ms, title gone %d ms" % [title_at, tapped_at, up_at, now])
		# 0.51: no world was saved (an empty folder), so once the title has gone the new-world
		# flow comes up over the game, and nothing has been saved yet.
		if main.new_world != null or now - gone_at > 3000:
			check("then the new-world flow, over the game", main.new_world != null and main.new_world.visible and main._saves_held, "no flow %d ms after the title" % (now - gone_at))
			return _finish()
	return false


## 1.1 (startup_bar): while the game loaded the title showed a bar that only went forward, was never
## full before the game was, and moved through the real stages (it got past the scripts' share before
## the game was up, not stuck near the start).
func _bar_checks() -> void:
	# 1.1 (tap_to_continue; mockup D): no "tap" while it loads, only the faded loading line; the green
	# prompt once the game is up
	var tapish: Array = prompt_loading.filter(func(p): return bool(p[1]) or String(p[0]).contains("Tap"))
	check("1.1: while it loads the title says only that it is loading", prompt_loading.size() > 0 and tapish.is_empty(),
		"%d of %d frames showed the tap prompt (%s)" % [tapish.size(), prompt_loading.size(), str(tapish.slice(0, 1))])
	# (this run taps early, so the title goes the moment the game is up: the turn is checked on a title
	# of its own, held and then let go as the loading screen does)
	var t2 = load("res://view/title_screen.gd").new()
	t2.hold = true
	t2.loading = 0.5
	root.add_child(t2)
	t2._process(0.016)
	var held: Array = t2.prompt_state()
	t2.hold = false
	t2.loading = 1.0
	t2._process(0.016)
	var up: Array = t2.prompt_state()
	t2.queue_free()
	check("1.1: once the game is up the title asks for a tap, in green", not bool(held[1]) and bool(up[1]) and String(up[0]) == "Tap anywhere to continue",
		"held %s, then %s" % [str(held), str(up)])
	var shown: Array = bar_seen.filter(func(s): return bool(s[2]))
	check("1.1: a loading bar on the title while the game loads", bar_seen.size() > 0 and shown.size() >= bar_seen.size() - 1, "%d of %d frames showed it" % [shown.size(), bar_seen.size()])
	var back := 0
	for i in range(1, bar_seen.size()):
		if float(bar_seen[i][1]) < float(bar_seen[i - 1][1]):
			back += 1
	check("1.1: ...it never goes backwards", back == 0, "%d steps back" % back)
	var most := -1.0
	for sm in bar_seen:
		most = maxf(most, float(sm[1]))
	check("1.1: ...never full before the game is up", most < 1.0, "%.3f" % most)
	check("1.1: ...and it went through the stages (past the scripts' share before the game was up)", most >= 0.85, "it got to %.3f" % most)
	var quarter := -1.0
	if not bar_seen.is_empty():
		var by: int = title_at + (int(bar_seen[-1][0]) - title_at) / 4
		for sm in bar_seen:
			if int(sm[0]) <= by:
				quarter = float(sm[1])
	check("1.1: ...moving from the first quarter of the wait", quarter > 0.02, "%.3f a quarter of the way" % quarter)
	var every: int = maxi(1, bar_seen.size() / 12)
	var line := PackedStringArray()
	for i in range(0, bar_seen.size(), every):
		line.append("%d ms %.2f" % [int(bar_seen[i][0]), float(bar_seen[i][1])])
	print("BAR " + ", ".join(line))


func _finish() -> bool:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
	return true
