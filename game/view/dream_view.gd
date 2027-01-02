extends RefCounted
## 0.84 (dream): the tutorial dream on the screen (sim/systems/dreaming.gd). When a new character is
## made (the new-world flow's Begin, or "A new character arrives") `offer` asks "Dream first?";
## "No, wake now" leaves everything as it was. "Dream first" puts the real world aside whole, as the
## Arena does (saved first, its map view hidden and not processing, the screen's memory of it kept),
## and swaps in the dream's world. While dreaming: a banner under the top bar says the step in plain
## words with "Wake up" beside it, a pulsing outline marks the real control to press (hud.gd `tutor`),
## and the Menu is the dream's own (back to it, or wake).
## 0.99 (npe_three_isles): three nights, an isle each. The first (the Shore: needs) done, a card says
## the night passes, and the apprenticeship is chosen (view/apprentice_card.gd, on the real world, saved
## there and then); the second (the Hearth: people, and a try of every skill the character comes with)
## is built from the real character as they now are. The third is the Vision (sim/systems/vision.gd):
## the HUD put away, a scene at a time, each a small world of its own with the camera on what happens
## in it, a line or two under it, "Go on" and "Wake up". Its last card says the dream fades; "Wake"
## (or "Wake up" at any time, confirmed) brings the real world back exactly as it was, but for the
## apprenticeship: nothing of the dream crosses (Dreaming.wake). Woken before the apprenticeship was
## chosen, it is asked next (`main._after_dream`), as after "No, wake now". Each night's world is let
## go at the next; none is ever saved.
## 1.0 (inbetween_screens): "Dream first" shows the five points of how the game works first
## (view/between_screens.gd, `between`); the last one's button begins the dream.

const Dreaming := preload("res://sim/systems/dreaming.gd")
const Vision := preload("res://sim/systems/vision.gd")
const Apprentice := preload("res://sim/systems/apprentice.gd")
const Arena := preload("res://sim/systems/arena.gd")
const Sim := preload("res://sim/sim.gd")
const ArenaView := preload("res://view/arena_view.gd")
const MapView := preload("res://view/map_view.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const Dress := preload("res://view/dress.gd")
const Pictures := preload("res://view/pictures.gd")   # 0.99: Wake up wears the moon, not the spade
const AimText := preload("res://view/aim_text.gd")
const ApprenticeCard := preload("res://view/apprentice_card.gd")

const NIGHT_WORDS := {
	"shore": "You dream of a quiet isle. You are alone, in the woods.",
	"hearth": "You dream of a village by the sea.",
	"vision": "You dream of the wide world.",
}

var m                     # main.gd
var real = null           # the real world while dreaming (null otherwise)
var night := ""           # 0.99: shore, hearth or vision
var _stash := {}          # main's memory of the real world, and its map view
var guide: Guide = null
var vision: VisionPanel = null   # 0.99: the Vision's caption, Go on and Wake up
var _ending := false      # a night's last card is up
var _last_step := ""      # the step the banner last showed (a new one is toasted done)
var _scenes: Array = []   # 0.99: the Vision's scene ids, in order
var _scene_i := -1
var _scene := {}          # the scene on screen (Vision.build)
var _acc := 0.0           # game seconds owed to the scene's clock
var _t0 := 0              # the scene's start (game time)
var speed := 1.0          # 1.0: the scenes' clock x this (the screen checks run them quicker; never changed in play)


func _init(p_main) -> void:
	m = p_main


func active() -> bool:
	return real != null


func _utc() -> String:
	return Time.get_datetime_string_from_system(true) + "Z"


# --- the offer ---------------------------------------------------------------------------------

## "Dream first?": modal (a tap outside does nothing); the answer closes it.
func offer() -> void:
	if m.world == null or active():
		return
	var pc = m.world.pc_entity()
	if pc == null or not pc.alive:
		m._after_dream.call_deferred()   # 0.99: the apprenticeship still waits
		return
	m._stop_time()
	m.sheet.open("Dream first?")
	m.sheet.half()   # 1.5 (sheet_two_sizes)
	m.sheet.note("Before you wake in the world, three short dreams, a night each: a quiet isle where you learn to look after yourself and find other people, a village of kind folk, and a vision of the wide world. Nothing there can hurt you.", Palette.TEXT)
	m.sheet.note("Only your apprenticeship, chosen after the first night, comes back with you. Wake up whenever you like.", Palette.MUTED)
	m.sheet.action("Dream first", "Needs, people, your skills, and a vision", true, func():
		m.sheet.close()
		between())
	m.sheet.back_to("No, wake now", func():
		m.sheet.close()
		m._after_dream(), false)
	m.sheet.fit()


## 1.0 (inbetween_screens): "Dream first" leads through the five points of how the game works
## (view/between_screens.gd) and the last of them into the dream. Time stays stopped (the offer
## stopped it); nothing is saved for them.
func between() -> void:
	if active():
		return
	m._stop_time()
	var pc = m.world.pc_entity() if m.world != null else null
	m._between().open(m.defs, Pictures.figure(m.world, m.defs, pc) if pc != null else null, func(): begin())


## Into the dream: the real world aside (saved first), the first night's swapped in.
func begin() -> void:
	if active():
		return
	m._finish_step()
	m._hold_world()
	m._stop_time()
	m._drop_run()
	var w = m.world
	if m.dirty:
		m._save_now()
	m.store.flush()
	real = w
	var vars := {}
	for k in ArenaView.KEEP:
		var v = m.get(k)
		vars[k] = v.duplicate(true) if (v is Array or v is Dictionary) else v
	var old_view = m.map_view
	_stash = {"map_view": old_view, "vars": vars}
	old_view.hide()
	old_view.process_mode = Node.PROCESS_MODE_DISABLED
	_night("shore")


## A night's world on screen (`shore`, `hearth`), its banner, and a word.
func _night(n: String) -> void:
	night = n
	_ending = false
	_last_step = ""
	var d = Dreaming.build(m.defs, real, _utc(), n)
	_swap(d)
	_show_guide()
	m._refresh_menu()
	m._refresh_hud()
	m.map_view.centre()
	m.hud.toast(String(NIGHT_WORDS.get(n, "")), Palette.GOOD, 4.0)


## `d` on screen in a map view of its own; the last dream's view let go.
func _swap(d, framed := false, onlooker := true) -> MapView:
	m._finish_step()
	m._stop_time()
	m._drop_run()
	var old_view = m.map_view
	m.world = d
	var mv := MapView.new()
	if framed:
		mv.fight_view = true   # (the Arena's framing: the camera on the scene's folk, not the dreamer)
		mv.framing = true
		mv.hide_pc = onlooker   # (in a bout the player's copy is one of the fighters: drawn)
		mv.keep_in = true       # 1.0 (vision_no_black): never past the land's edge
	m.add_child(mv)
	m.move_child(mv, 0)
	mv.setup(d, m.defs)
	if not framed:
		mv.tapped.connect(m._on_map_tapped)
		mv.inspected.connect(m._open_inspect)
	m.map_view = mv
	if mv._camera != null:
		mv._camera.make_current()
	if is_instance_valid(old_view) and old_view != _stash.get("map_view"):
		old_view.queue_free()
	m.minimap.set_world(d)
	Explore._memo = {}
	_reset_memory(d)
	m.hud.clear_history()
	return mv


## main's memory of a world, set afresh for the dream's (as a new world's).
func _reset_memory(d) -> void:
	m._seen_events = d.events.size()
	m._purged_seen = 0
	m._skills_of = -1
	m._season_seen = ""
	m._season_due = ""
	m._sky_seen = ""
	m._sight_cache = []
	m._sight_marked = {}
	m._last_morning = ""
	m._kept_seen = {}
	m._trend_hist = {}
	m._trend_pc = -1
	m._fight_seen_at = -1
	m._my_things = {}
	m._last_step_pos = null
	m._reach_key = ""
	m.dirty = false
	m.hud._death.hide()
	m.hud.hold_button.disabled = false


# --- while dreaming ----------------------------------------------------------------------------

## From the HUD's refresh: the banner's step, and the night's last card once every step is done.
func watch() -> void:
	if not active() or night == "vision":
		return
	Dreaming.look(m.world, m.defs)
	var s: Dictionary = Dreaming.current(m.world)
	if String(s.get("id", "")) == "worn" and m.sheet.fold_open("pack:equipped"):   # 1.7 (npe_hood_worn): seen on the sheet, which only the screen knows
		Dreaming.mark(m.world, "worn")
		s = Dreaming.current(m.world)
	if guide != null:
		guide.set_step(s, Dreaming.words(m.world, m.defs, s) if not s.is_empty() else "", Dreaming.progress(m.world), Dreaming.tally(m.world, s),
				UI.icon(m.defs, String(s.count)) if s.has("count") else null)
	var id := String(s.get("id", ""))
	if id != _last_step:
		if _last_step != "":
			m.hud.toast("Done.", Palette.GOOD, 2.0)
		_last_step = id
		m.map_view.refresh_flags()   # 1.7 (npe_arrow_to_things): the new step's flag at once
	if s.is_empty() and not _ending and not m._sleeping and m._night.is_empty() and not m.sheet.visible:
		_ending = true
		_night_over.call_deferred()


## A night's every step done: the card that says it passes, and on to the next.
func _night_over() -> void:
	if not active():
		return
	m._stop_time()
	if night == "shore":
		m.sheet.open(Dreaming.passes_words(m.world, m.defs))   # 1.3 (dream_time_words): by the hour
		m.sheet.half()
		m.sheet.note("You've gathered, drawn water, built a fire, hunted, and eaten what you caught. You've found people, and slept among them. The isle fades.", Palette.TEXT)   # 1.3 (and_more_oxford)
		m.sheet.note("Before the next dream: what were you apprenticed in?", Palette.MUTED)
		m.sheet.back_to("Go on", func():
			m.sheet.close()
			_apprenticeship(), false)
		m.sheet.fit()
	elif night == "hearth":
		m.sheet.open(Dreaming.passes_words(m.world, m.defs))
		m.sheet.half()
		m.sheet.note("You've done a good turn, answered someone, had a lesson, %sand tried what you know. The village fades." % (
				"" if int(m.world.dreaming.get("aimed", 0)) == 1 else "chosen what you live for, "), Palette.TEXT)
		m.sheet.note("One more dream, only to watch: what the wide world holds.", Palette.MUTED)
		m.sheet.back_to("Go on", func():
			m.sheet.close()
			_start_vision(), false)
		m.sheet.fit()


## Between the first night and the second: the apprenticeship, on the real character (saved), then
## the second night built from them as they now are. Already chosen: straight on.
func _apprenticeship() -> void:
	var pc = real.pc_entity()
	if pc == null or not Apprentice.due(pc):
		_night("hearth")
		return
	if m.appr_ui == null:
		m.appr_ui = ApprenticeCard.new(m)
	m.appr_ui.open(real, func():
		if active() and night == "shore":
			_night("hearth"))


## The second night's "Choose" (the banner's button on the purpose step): the first step of each
## path open to the dreamer.
## 0.99.1: the banner's own button: "Got it" for the first step (waking), else Choose (a purpose).
func _step_pressed() -> void:
	if String(Dreaming.current(m.world).get("id", "")) == "wake":
		Dreaming.mark(m.world, "wake")
		watch()
		return
	open_aims()


func open_aims() -> void:
	var pc = m.world.pc_entity()
	var Purpose = load("res://sim/systems/purpose.gd")
	m._stop_time()
	m.sheet.open("What you live for")
	m.sheet.note("A purpose in life is a need too: having one, and getting closer to it, keeps you going. Pick one to start on; you can change it later.", Palette.TEXT)
	for gid in Purpose.choices(m.world, m.defs, pc):
		var goal_id: String = gid
		var gd: Dictionary = m.defs.get_def("goals", gid)
		var preview := {"id": gid, "skill": Purpose.best_skill(pc) if String(gd.kind) == "skill_level" else ""}
		m._purpose_action(m._cap(m._goal_words(preview)), AimText.asks(m.world, m.defs, pc, preview), true, func():
			m._command({"type": "set_goal", "goal": goal_id})
			m.sheet.close(), goal_id, String(preview.skill))
	m.sheet.back_to("Not yet", func(): m.sheet.close())
	m.sheet.fit()


## Menu while dreaming: back to it, or wake.
func open_pause() -> void:
	m._stop_time()
	if Dreaming.active(m.world) and not m.world.dreaming.get("seen", {}).has("wake"):
		Dreaming.mark(m.world, "wake")   # 0.99.1: the first step (where waking is) done by finding it
	m.sheet.open("Dreaming")
	m.sheet.half()
	m.sheet.note("Nothing here is real, and nothing here can hurt you, or comes back with you.", Palette.MUTED)
	m.sheet.action("Wake up", "Into the world", true, func(): wake(), "", Pictures.stat("rest"))
	m.sheet.back_to("Back to the dream", func(): m.sheet.close())
	m.sheet.fit()


func confirm_wake() -> void:
	m._confirm("Wake up?", "The dream fades and you wake in the world.", "Wake up", func(): wake())


# --- the Vision ----------------------------------------------------------------------------------

## The third night: the HUD put away, the scenes one at a time.
func _start_vision() -> void:
	night = "vision"
	if guide != null:
		guide.queue_free()
		guide = null
	m.hud.visible = false
	_scenes = Vision.ids(m.defs)
	vision = VisionPanel.new()
	vision.owner_view = self
	vision.go_on.connect(next_scene)
	vision.wake_pressed.connect(confirm_wake)
	m._ui.add_child(vision)
	m._ui.move_child(vision, m.hud.get_index() + 1)
	vision.build()
	_scene_i = -1
	next_scene()


## The next scene, or the dream's last card after the last.
func next_scene() -> void:
	if not active() or night != "vision" or m.sheet.visible:
		return
	_scene_i += 1
	if _scene_i >= _scenes.size():
		_open_end()
		return
	show_scene(_scene_i)


func show_scene(i: int) -> void:
	_scene_i = i
	_scene = Vision.build(m.defs, real, String(_scenes[i]), _utc())
	if _scene.is_empty():
		next_scene()
		return
	var mv := _swap(_scene.world, true, not _scene.has("fight"))
	_acc = 0.0
	_t0 = int(_scene.world.time)
	mv.frame_fight(_opening(), true)   # (the opening view fitted to the scene's frame: then it follows its focus)
	mv.frame_fight(_focus(), true)
	vision.set_scene(String(_scene.caption), i + 1, _scenes.size(), i + 1 >= _scenes.size())


## The folk the camera is on: the scene's, still about. In a fight (0.99.1, the designer: "the wolves
## panicked and fled and most of the vision was just one of them chasing after a blank screen
## because the wolves were off screen"): the dreamer's side and the foes still fighting; one that
## breaks and runs leaves the frame rather than pulling it off the fight.
func _focus() -> Array:
	var out := []
	var w = m.world
	var fight := _scene.has("fight")
	var foes: Array = w.arena.get("sides", {}).get("foe", []) if fight and not w.arena.is_empty() else []
	for id in _scene.get("focus", []):
		var e = w.entities.get(int(id))
		if e == null or e.pos == null or not (e.alive or not fight):
			continue
		if fight and foes.has(int(id)) and not Arena.standing(w, e):
			continue
		out.append(e)
	return out


## 1.0: the folk the opening view is fitted to (a scene's `frame`: in a scene that travels, its whole
## village as it starts out, though the camera follows only the travellers after).
func _opening() -> Array:
	var out := []
	for id in _scene.get("frame", []):
		var e = m.world.entities.get(int(id))
		if e != null and e.pos != null:
			out.append(e)
	return out if not out.is_empty() else _focus()


## Each frame (the panel's): the scene's clock, and the camera on its folk. The scene is run by
## Vision.advance, as the checks run it (a fight's after-beat begins there).
func vision_tick(delta: float) -> void:
	if _scene.is_empty() or m.world != _scene.world or m.sheet.visible:
		return
	var w = m.world
	var end: int = Vision.end_of(_scene, _t0)
	if w.time < end:
		_acc += delta * Vision.rate_of(_scene, w.time, _t0) * speed
		var n := int(_acc / Sim.TICK)
		if n > 0:
			n = mini(n, Vision.TICKS_A_FRAME)
			_acc -= n * Sim.TICK
			Vision.advance(m.defs, _scene, mini(n * Sim.TICK, end - w.time))
	var f := _focus()
	if not f.is_empty():
		m.map_view.frame_fight(f)


## The dream's last card: Wake.
func _open_end() -> void:
	if not active():
		return
	m._stop_time()
	m.sheet.open("The dream fades")
	m.sheet.note(Vision.LAST_WORDS, Palette.TEXT)
	m.sheet.note(_learned_words(), Palette.MUTED)
	_portrait()
	m.sheet.back_to("Wake", func(): wake(), false)   # (modal: waking is the only way on)
	m.sheet.fit()


## 1.7 (npe_arrow_to_things): where the banner ends, down the screen (0 when it isn't up): arrows and names keep under it.
func banner_end() -> float:
	return guide.banner.get_global_rect().end.y if guide != null and guide.is_visible_in_tree() else 0.0


## 1.7 (npe_fades_portrait; the designer: "on that sheet, we have lots of whitespace. Show a picture of the
## character they've created"): the real character as the map draws them, in what they have on, large with
## crisp pixels and their name under it, in the middle of the room between the words and Wake.
const PORTRAIT_K := 12   # screen pixels to one of the figure's

func _portrait() -> void:
	var pc = real.pc_entity()
	if pc == null:
		return
	var tex: Texture2D = Pictures.dressed(real, m.defs, pc, Dress.of(real, m.defs, pc))
	if tex == null:
		return
	var box := VBoxContainer.new()
	box.name = "DreamPortrait"
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tr := TextureRect.new()
	tr.texture = tex
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(tex.get_size()) * PORTRAIT_K
	tr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(tr)
	var who := UI.label(String(pc.name), 20, Palette.HEARTH)
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(who)
	m.sheet.add_filling(box)


func _learned_words() -> String:
	return "You wake as you were, with your apprenticeship: what more you'll learn in the world, you'll learn from those who know it."


# --- waking ------------------------------------------------------------------------------------

## Back to the real world exactly as it was put aside (but for the apprenticeship, if chosen); then
## the apprenticeship, if it wasn't (main._after_dream).
func wake() -> void:
	if not active():
		return
	if m.sheet.visible:
		m.sheet.close()
	m._finish_step()
	m._stop_time()
	m._drop_run()
	var d = m.world
	var w = real
	var got: Dictionary = Dreaming.wake(d, w)
	var dream_view = m.map_view
	m.world = w
	m.map_view = _stash.map_view
	m.map_view.process_mode = Node.PROCESS_MODE_INHERIT
	m.map_view.show()
	if m.map_view._camera != null:
		m.map_view._camera.make_current()
	if is_instance_valid(dream_view) and dream_view != m.map_view:
		dream_view.queue_free()
	for k in _stash.vars:
		m.set(k, _stash.vars[k])
	m.minimap.set_world(w)
	Explore._memo = {}
	real = null
	night = ""
	_stash = {}
	_scene = {}
	_scenes = []
	_ending = false
	_last_step = ""
	if guide != null:
		guide.queue_free()
		guide = null
	if vision != null:
		vision.queue_free()
		vision = null
	m.hud.visible = true
	m.hud.clear_history()
	m.hud.hold_button.set_pressed_no_signal(false)
	m._skills_of = -1   # (the skills carried aren't whispered as gains)
	m.dirty = not got.is_empty() or bool(m.get_meta("save_on_wake", false))
	m.remove_meta("save_on_wake")
	if m.dirty:
		m._save_now()
	m._refresh_menu()
	m._refresh_hud()
	m.map_view.centre()
	m.hud.toast("You wake.", Palette.GOOD, 5.0)   # (0.84: not ember: HEARTH stays rare, test_toast_colours074)
	m._after_dream()   # 0.99: the apprenticeship, if it wasn't chosen in the dream


# --- the banner and the outline ----------------------------------------------------------------

func _show_guide() -> void:
	if guide != null:
		guide.queue_free()
	guide = Guide.new()
	guide.hud = m.hud
	guide.sheet = m.sheet
	guide.wake_pressed.connect(confirm_wake)
	guide.step_pressed.connect(_step_pressed)
	m._ui.add_child(guide)
	m._ui.move_child(guide, m.hud.get_index() + 1)   # over the HUD, under the sheets and cards
	guide.build()


## Over the HUD: the step's banner under the top bar (with Wake up, and a step's own button), and a
## pulsing outline round the control it names. Taps pass through everything but the banner.
class Guide extends Control:
	signal wake_pressed
	signal step_pressed
	const Palette := preload("res://view/palette.gd")
	const UI := preload("res://view/ui_theme.gd")
	var hud = null
	var sheet = null
	var banner: PanelContainer
	var words: Label
	var count: Label
	var wake_button: Button
	var step_button: Button
	var tally_row: HBoxContainer   # 1.7 (npe_second_rabbit): a step's count, its picture and "1/3"
	var tally_pic: TextureRect
	var tally_words: Label
	var _over: Control             # 1.7: what is drawn over the banner: its button's glow
	var target := ""
	var _t := 0.0

	func build() -> void:
		theme = UI.make()   # 1.7 (npe_step_buttons_glow): the game's own type and buttons (a panel straight on the layer has the engine's)
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner = PanelContainer.new()
		banner.name = "DreamBanner"
		banner.mouse_filter = Control.MOUSE_FILTER_STOP
		var style := UI.frame(Palette.PANEL)
		style.border_color = Palette.GOOD
		style.set_border_width_all(2)
		style.set_content_margin_all(8)
		banner.add_theme_stylebox_override("panel", style)
		add_child(banner)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		banner.add_child(row)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 2)
		row.add_child(col)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		col.add_child(head)
		count = UI.label("", 12, Palette.MUTED)
		count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(count)
		tally_row = HBoxContainer.new()
		tally_row.name = "DreamTally"
		tally_row.add_theme_constant_override("separation", 4)
		tally_row.visible = false
		head.add_child(tally_row)
		tally_pic = TextureRect.new()
		tally_pic.custom_minimum_size = Vector2(24, 24)
		tally_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tally_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tally_row.add_child(tally_pic)
		tally_words = UI.label("", 15, Palette.TEXT)
		tally_words.autowrap_mode = TextServer.AUTOWRAP_OFF
		tally_row.add_child(tally_words)
		words = UI.label("", 14, Palette.TEXT)
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(words)
		var buttons := VBoxContainer.new()
		buttons.add_theme_constant_override("separation", 4)
		buttons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(buttons)
		step_button = UI.button("Choose", func(): step_pressed.emit())
		step_button.name = "DreamStep"
		step_button.visible = false
		_blue(step_button)
		buttons.add_child(step_button)
		# 0.99.1 (the designer, NPE notes: it squashed the words): no Wake up here; it is the Menu's,
		# and the first step says so
		wake_button = UI.button("Wake up", func(): wake_pressed.emit())
		wake_button.name = "WakeUp"
		wake_button.visible = false
		_over = Control.new()
		_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_over.draw.connect(_draw_button_glow)
		add_child(_over)

	## 1.7 (npe_step_buttons_glow; the designer: "Make those panel buttons a glowy blue to attract attention,
	## not grey"): the banner's button in the blue of the outline round what to tap, in the game's button shape.
	func _blue(b: Button) -> void:
		b.custom_minimum_size.x = 76.0
		for state in ["normal", "hover", "pressed", "focus"]:
			var sb: StyleBoxFlat = theme.get_stylebox(state, "Button").duplicate()
			sb.bg_color = HIGHLIGHT if state == "pressed" else BUTTON_BLUE
			sb.border_color = BUTTON_EDGE
			b.add_theme_stylebox_override(state, sb)

	func set_step(s: Dictionary, text: String, progress: Array, tally := [], tally_icon: Texture2D = null) -> void:
		target = String(s.get("target", ""))
		words.text = text if text != "" else "That's everything. The dream moves on..."   # 1.3 (dream_time_words): whatever the hour
		count.text = "Dreaming · step %d of %d" % [mini(int(progress[0]) + 1, int(progress[1])), int(progress[1])] if not s.is_empty() else "Dreaming"
		step_button.visible = s.has("button")
		if s.has("button"):
			step_button.text = String(s.button)
		tally_row.visible = tally.size() == 2
		if tally.size() == 2:
			tally_pic.texture = tally_icon
			tally_words.text = "%d/%d" % tally

	func _process(delta: float) -> void:
		_t += delta
		var top := 8.0
		if hud != null and hud.top_panel != null and is_instance_valid(hud.top_panel) and hud.top_panel.is_visible_in_tree():
			top = hud.top_panel.get_global_rect().end.y + 6.0
		var w := size.x
		banner.position = Vector2(10.0, top)
		banner.size = Vector2(maxf(0.0, w - 20.0), 0.0)
		queue_redraw()
		_over.queue_redraw()

	const BUTTON_BLUE := Color("62bdff")      # 1.7: the banner's button: the highlight's blue, light enough for ink words
	const BUTTON_EDGE := Color("0f5f9e")
	const HIGHLIGHT := Color("1e9bff")        # 0.99.1: bright blue (was the hearth's orange)
	const HIGHLIGHT_GLOW := Color("7cc8ff")   # ...and its glow

	## The control the step names, while it shows and no sheet covers it.
	func target_control() -> Control:
		if hud == null or target == "" or (sheet != null and sheet.visible):
			return null
		var c = hud.tutor.get(target)
		if c == null or not is_instance_valid(c) or not c.is_visible_in_tree():
			return null
		return c

	func _draw() -> void:
		var c := target_control()
		if c == null:
			return
		_glow(self, get_global_transform().affine_inverse() * c.get_global_rect())

	## The banner's button glows as the outline does, over the banner (nothing while a sheet covers them).
	func _draw_button_glow() -> void:
		if step_button.is_visible_in_tree() and not (sheet != null and sheet.visible):
			_glow(_over, _over.get_global_transform().affine_inverse() * step_button.get_global_rect(), 0.0)

	func _glow(on: Control, r: Rect2, out := 3.0) -> void:
		# 0.99.1 (the designer, NPE notes: "make the pulsing highlight square a bright blue, and make it
		# glow a bit. The dull orange is really hard to see against the rest of the UI"): a bright blue
		# frame with a soft glow round it, both breathing
		var pulse := 0.5 + 0.5 * sin(_t * 5.0)
		var grow := out + 4.0 * pulse
		for k in range(6, 0, -1):   # the glow: wider, fainter rings outside the frame
			on.draw_rect(r.grow(grow + 2.0 * k), Color(HIGHLIGHT_GLOW, (0.10 + 0.10 * pulse) * (1.0 - float(k) / 7.0)), false, 3.0)
		on.draw_rect(r.grow(grow), Color(HIGHLIGHT, 0.75 + 0.25 * pulse), false, 3.0)
		on.draw_rect(r.grow(grow - 2.0), Color(1, 1, 1, 0.35 + 0.35 * pulse), false, 1.0)   # a bright edge inside it


## 0.99 (npe_vision_scenes): the Vision's own screen, in place of the HUD: "A vision · n of N" and
## Wake up at the top, the scene's words in a panel at the foot with Go on. Only watching: the map
## takes no taps but a drag (the Arena's pan), and the panel's own buttons.
class VisionPanel extends Control:
	signal go_on
	signal wake_pressed
	const Palette := preload("res://view/palette.gd")
	const UI := preload("res://view/ui_theme.gd")
	var owner_view = null
	var top: PanelContainer
	var count: Label
	var foot: PanelContainer
	var words: Label
	var go_button: Button
	var wake_button: Button

	func build() -> void:
		name = "VisionPanel"
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		top = PanelContainer.new()
		top.name = "VisionTop"
		top.mouse_filter = Control.MOUSE_FILTER_STOP
		top.add_theme_stylebox_override("panel", _style())
		add_child(top)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		top.add_child(row)
		count = UI.label("A vision", 13, Palette.MUTED)
		count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(count)
		wake_button = UI.button("Wake up", func(): wake_pressed.emit())
		wake_button.name = "WakeUp"
		row.add_child(wake_button)
		foot = PanelContainer.new()
		foot.name = "VisionFoot"
		foot.mouse_filter = Control.MOUSE_FILTER_STOP
		foot.add_theme_stylebox_override("panel", _style())
		foot.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed:
				go_on.emit())
		add_child(foot)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 8)
		foot.add_child(col)
		words = UI.label("", 15, Palette.TEXT)
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.mouse_filter = Control.MOUSE_FILTER_PASS
		col.add_child(words)
		go_button = UI.button("Go on", func(): go_on.emit())
		go_button.name = "VisionGoOn"
		go_button.size_flags_horizontal = Control.SIZE_SHRINK_END
		col.add_child(go_button)

	func _style() -> StyleBox:
		var style := UI.frame(Palette.PANEL)
		style.border_color = Palette.CASTER
		style.set_border_width_all(2)
		style.set_content_margin_all(10)
		return style

	func set_scene(text: String, n: int, of: int, last: bool) -> void:
		words.text = text
		count.text = "A vision · %d of %d" % [n, of]
		go_button.text = "Go on"

	func _process(delta: float) -> void:
		var w := size.x
		top.position = Vector2(10.0, 10.0)
		top.size = Vector2(maxf(0.0, w - 20.0), 0.0)
		foot.size = Vector2(maxf(0.0, w - 20.0), 0.0)
		foot.position = Vector2(10.0, size.y - foot.get_combined_minimum_size().y - 16.0)
		if owner_view != null:
			owner_view.vision_tick(delta)
