extends Node
## The loading screen (0.40, piece U; playtest: "The home icon flashes up, black screen for
## longer than a second, then the scrolling tap to continue... keep the home icon on the
## screen, maybe a little animation so I know it's not frozen").
##
## This is the main scene: small, so its first frame comes at once. The engine's boot splash
## (application/boot_splash/image = icons/splash.png, drawn from view/hearth.gd) is the same
## picture, so the hand-over from splash to this is seamless. Then, while the hearth smokes:
##   1. the game's scripts compile and load on a thread (ResourceLoader.load_threaded_request
##      of view/main.tscn: on the dev PC that is most of the wait);
##   2. main.gd is added with `boot` set: it loads the data and the world on a worker thread
##      and builds the screen a few steps a frame (main._boot_tick);
##   3. main calls `finished()`: the picture fades away over the title, and this node goes.
## 0.49 (the phone: 6.3 s behind the loading picture, half of it compiling scripts): the title
## (view/title_screen.gd, small and quick to load) comes up as soon as it has loaded, and the
## game goes on loading behind it while it shows. A tap on it before the game is ready says
## so and the title waits; once the game is up (`finished`) the title goes at the tap, or at
## once if the tap came first. Everything loads before play as before (Lazy.WARM, main's
## building steps): only the wait is behind the title now. Headless, no title, as before.
## The headless checks and test_boot still instantiate view/main.tscn directly: without `boot`
## main loads in its _ready exactly as before.

const _SoundScript := preload("res://view/sound.gd")   # 1.0 (title_music)
const Hearth := preload("res://view/hearth.gd")
const MAIN := "res://view/main.tscn"
## 1.0 (startup_8s): the data and the world load on a worker thread while the game's scripts compile
## (8.2 s of the phone's 13: they used to wait for them). This small script is compiled first.
const EARLY := "res://view/early_load.gd"
const TITLE := "res://view/title_screen.gd"
const FADE_SECONDS := 0.35
## The picture is redrawn about 15 times a second, not every frame: plenty for pixel smoke,
## and the frames not drawn leave the cores to the loading (on the dev PC's software GL, drawing
## every frame made the scripts load 30% slower).
const REDRAW_SECONDS := 1.0 / 15.0

## The picture, redrawn every frame.
class Picture extends Control:
	var t := 0.0
	var drawn := 0   # times drawn (tools: the picture was there from the first frame)
	func _draw() -> void:
		drawn += 1
		Hearth.draw(self, size, t)

var picture: Picture
var main: Node            # the game, once its scene has loaded
var done := false         # the game is up (the title showing); for tools
var frames := 0           # frames drawn while loading (tools: the animation ran)
var longest_frame_ms := 0 # the longest gap between two loading frames
var _layer: CanvasLayer
var _t0 := 0
var _last := 0
var _leaving := false
var _said := false
var _since_draw := 0.0
var title = null   # 0.49: the title, up while the game loads behind it
var _title_wanted := false
var _tapped := false
var _main_asked := false
var early = null          # 1.0: view/early_load.gd, loading the world on a worker thread
var _early_task := -1
var _early_asked := false
var _main_scene: PackedScene = null   # compiled, waiting for the early load to finish

## 1.1 (startup_bar; the designer: "A progress bar on the title while the game loads behind it, so
## the player expects the wait"): the title's bar from the title appearing to the game being ready,
## read from the real stages: the early loader compiling (its threaded load's progress), the game's
## scripts compiling (main.tscn's), the world finishing on its worker if the scripts beat it, then
## main's building steps (main.boot_progress). Each stage owns a span of the bar (STAGES, sized from
## the start-up log under xvfb: the early loader's compile is half the wait, the game's the most of
## the rest, the screen's steps the last tenth); within a stage the loader's own progress moves it, or
## failing that a slow creep toward nine-tenths of the span, so it never sits still. Never backwards,
## and never full before the game is: it reaches the end only at `finished`, then the title hides it.
## Ties and cost: the threaded loads' own status (asked every frame already), main's step list; the
## title draws the bar in its own redraw. Start-up time unchanged (measured; see CLAUDE.md 1.1).
const STAGES := [0.0, 0.42, 0.86, 0.89, 0.97]   # the bar at the start of: the early loader, the game's scripts, the world's wait, the screen's steps; and the most before ready
const CREEP_S := [20.0, 15.0, 3.0]              # seconds to about two-thirds of a stage's span with nothing else to go on
var bar := 0.0            # the bar's place, 0..1 (what the title shows)
var _stage := -1
var _stage_at := 0


func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	_last = _t0
	_layer = CanvasLayer.new()
	_layer.layer = 100       # over the game while it builds itself underneath
	add_child(_layer)
	picture = Picture.new()
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.mouse_filter = Control.MOUSE_FILTER_STOP   # nothing underneath takes a tap yet
	_layer.add_child(picture)
	# 0.49: the title first (it is small), then the game's scripts: asked for together, the
	# title waited on the game's (they share the theme), and came up only once they had loaded.
	if DisplayServer.get_name() != "headless" and not "--no-title" in OS.get_cmdline_user_args():
		_title_wanted = ResourceLoader.load_threaded_request(TITLE) == OK
	# 1.0 (title_music; the designer: "the music kicks in about 30 seconds later... it should kick in
	# as soon as the tap anywhere screen loads"): the one Sound is made here, on the root so it
	# outlives this screen, and plays the title's music while the game loads behind it (main makes
	# none of its own when there is one).
	if DisplayServer.get_name() != "headless" and _SoundScript._it == null:
		var snd: Node = _SoundScript.new()
		get_tree().root.add_child.call_deferred(snd)
		snd.call_deferred("_set_mood", "title")
	if not _title_wanted:
		_request_main()
	print("startup: loading screen at %d ms" % _t0)


func _request_main() -> void:
	# 1.0: the early loader first (small: it needs only the data, the save, and the route grid), so
	# the world loads while the rest compiles
	if not _early_asked and ResourceLoader.load_threaded_request(EARLY) == OK:
		_early_asked = true
		return
	var err := ResourceLoader.load_threaded_request(MAIN)
	_main_asked = true
	if err != OK:
		push_warning("loading %s on a thread failed (%s): loading it here" % [MAIN, error_string(err)])
		_start(load(MAIN))


## Whether the title is this screen's to show (main makes none of its own then).
func shows_title() -> bool:
	return _title_wanted


func _show_title(script: Script) -> void:
	title = script.new()
	title.hold = not done
	title.loading = 1.0 if done else bar   # 1.1 (startup_bar)
	title.tapped.connect(func(): _tapped = true)
	title.dismissed.connect(queue_free)
	_layer.add_child(title)
	_layer.move_child(title, 0)   # under the picture, which fades away from over it
	if main != null:
		main.title = title   # (main's music follows the title while it is up)
	var tw := create_tween()
	tw.tween_property(picture, "modulate:a", 0.0, FADE_SECONDS)
	tw.tween_callback(picture.hide)
	print("startup: title on screen at %d ms, the game loading behind it" % Time.get_ticks_msec())
	if not _main_asked:
		_request_main()


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec()
	if done and not _said:   # the first frame after: the title (and the map under it) has been drawn
		_said = true
		print(("startup: the game ready behind the title at %d ms" if _title_wanted else "startup: title on screen at %d ms") % now)
	if not done:
		frames += 1
		longest_frame_ms = maxi(longest_frame_ms, now - _last)
	_last = now
	picture.t += delta
	_since_draw += delta
	if _since_draw >= REDRAW_SECONDS:   # (the project is low-processor: no redraw asked, no frame drawn)
		_since_draw = 0.0
		picture.queue_redraw()
	if _title_wanted and title == null:
		match ResourceLoader.load_threaded_get_status(TITLE):
			ResourceLoader.THREAD_LOAD_LOADED:
				_show_title(ResourceLoader.load_threaded_get(TITLE))
			ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				push_warning("loading %s on a thread failed: loading it here" % TITLE)
				_show_title(load(TITLE))
	if _early_asked and not _main_asked:
		match ResourceLoader.load_threaded_get_status(EARLY):
			ResourceLoader.THREAD_LOAD_LOADED:
				var script: Script = ResourceLoader.load_threaded_get(EARLY)
				print("startup: the early loader compiled at %d ms" % (Time.get_ticks_msec() - _t0))
				early = script.new()
				_early_task = WorkerThreadPool.add_task(early.run, false, "load the world early")
				_request_main()
			ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				push_warning("loading %s on a thread failed: main loads the world itself" % EARLY)
				_request_main()
	if main == null and _main_asked and _main_scene == null:
		match ResourceLoader.load_threaded_get_status(MAIN):
			ResourceLoader.THREAD_LOAD_LOADED:
				print("startup: scripts %d ms" % (Time.get_ticks_msec() - _t0))
				_main_scene = ResourceLoader.load_threaded_get(MAIN)
			ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				push_warning("loading %s on a thread failed: loading it here" % MAIN)
				_main_scene = load(MAIN)
	_track_bar()
	if main == null and _main_scene != null:
		if _early_task >= 0:
			if not WorkerThreadPool.is_task_completed(_early_task):
				return   # (the world is still loading: main takes it when it has)
			WorkerThreadPool.wait_for_task_completion(_early_task)
			_early_task = -1
		_start(_main_scene)


## The bar's stage now and how far through it, as the loads stand (see STAGES).
func _track_bar() -> void:
	if done:
		return
	var stage := 0
	var got := 0.0
	var prog := []
	if main != null:
		stage = 3
		got = float(main.boot_progress()) if main.has_method("boot_progress") else 0.0
	elif _main_scene != null:
		stage = 2
	elif _main_asked:
		stage = 1
		ResourceLoader.load_threaded_get_status(MAIN, prog)
	elif _early_asked:
		ResourceLoader.load_threaded_get_status(EARLY, prog)
	if not prog.is_empty():
		got = clampf(float(prog[0]), 0.0, 1.0)
	var now := Time.get_ticks_msec()
	if stage != _stage:
		_stage = stage
		_stage_at = now
	if stage < CREEP_S.size():
		got = maxf(got, 0.9 * (1.0 - exp(-float(now - _stage_at) / 1000.0 / float(CREEP_S[stage]))))
	var at: float = lerpf(float(STAGES[stage]), float(STAGES[stage + 1]), clampf(got, 0.0, 1.0))
	bar = maxf(bar, minf(at, float(STAGES[STAGES.size() - 1])))
	if title != null:
		title.loading = bar


func _start(scene: PackedScene) -> void:
	main = scene.instantiate()
	main.boot = self
	if early != null and early.done:
		main.early = early
	early = null
	if title != null:
		main.title = title
	get_tree().root.add_child.call_deferred(main)   # (deferred: this may be called from _ready)


## From main once the screen is built: the picture fades and the title is there beneath it.
func finished() -> void:
	if _leaving:
		return
	_leaving = true
	done = true
	bar = 1.0
	if title != null:
		title.loading = 1.0   # 1.1: full, and the title lets it go
	if _title_wanted:
		# 0.49: the title has been up while the game loaded: it goes at the player's tap (now,
		# if they have tapped already), and this node with it.
		print("startup: playable %d ms after the loading screen came up (%d frames, the longest %d ms)" % [Time.get_ticks_msec() - _t0, frames, longest_frame_ms])
		if title == null:   # (it hasn't loaded yet: it comes as before, from main's own)
			_title_wanted = false
		else:
			title.hold = false
			if _tapped:
				title.dismiss()
			return
	print("startup: title after %d ms behind the loading screen (%d frames, the longest %d ms)" % [Time.get_ticks_msec() - _t0, frames, longest_frame_ms])
	var tw := create_tween()
	tw.tween_property(picture, "modulate:a", 0.0, FADE_SECONDS)
	tw.tween_callback(queue_free)
