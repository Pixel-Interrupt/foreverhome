extends Control
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
const Purpose093 := preload("res://sim/systems/purpose.gd")
const Aims := preload("res://sim/systems/aims.gd")   # 0.99: only a path's first tier at creation
## 0.51: a new world (playtest: "probably need a more elegant flow after wiping the world - like
## I don't know if we ever did world setup, character creation, etc."). Shown on a first
## install (no world saved) after the title, and after a debug wipe has moved the old world
## aside. One page at a time, a step at a time:
##   1. The world: the seed (shown, editable: a number or any word; "New seed"), the starting
##      village's name (its own; 0.97 "Suggest another" in its naming culture; editable), and where to
##      start (the default place, or any map village with a household).
##   2. Who you are: a name (a suggestion from any naming culture, "Suggest another" for the next) and a
##      people (data/peoples, each with what it means as the data states it: Peoples.words).
##   3. How you look: the shirt's colour, the hair's cut and shade, the skin: the folk sheet's
##      own (TileArt.PLAYER_*, FOLK_TUNICS), with the figure drawn live as the map will.
##   4. What you live for: a life aim from data/goals (or later, on the Character sheet).
##   5. Ready: everything chosen, each line a way back to its page; Begin.
## `begun(opts)` hands main the choice as World.found's opts: {seed, village_name,
## start_place, pc: {name, people, colour, hair, skin, aim}}. 0.79 (Here Be Dragons): page 1 also
## picks the map of the world you begin on (`cell`, a WorldGrid of its maps by name), then a
## village on it; the map is made from that map's own seed (`map_seed`: Atlas.cell_seed). `cancelled` (offered only after
## a wipe: `can_cancel`) means a world as it comes. Suggestions use the screen's own RNG; the
## seed alone decides the world. Lists are read from the definitions, never written here.

signal begun(opts: Dictionary)
signal cancelled

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const SeasonFrame := preload("res://view/season_frame.gd")
const TileArt := preload("res://view/tile_art.gd")
const Peoples := preload("res://sim/systems/peoples.gd")
const World := preload("res://sim/state/world.gd")
const Mapgen := preload("res://sim/systems/mapgen.gd")
const Villages := preload("res://sim/systems/villages.gd")   # 0.97: the start village's name suggested in its culture
const PlainNotes := preload("res://view/plain_notes.gd")
const Keyboard := preload("res://view/keyboard.gd")   # 0.64: the keyboard's height, one reading for every screen
const Rows := preload("res://view/rows.gd")   # 0.70: a village card's chips
const Pictures := preload("res://view/pictures.gd")
const StartCards := preload("res://sim/systems/start_cards.gd")   # 0.70: what each village is like
const NewLand := preload("res://sim/systems/new_land.gd")   # 1.2.1: the lands a new character may begin on
const Bent := preload("res://sim/systems/bent.gd")
const Atlas := preload("res://sim/systems/atlas.gd")   # 0.79: the world is many maps: which one you begin on
const WorldGrid := preload("res://view/world_grid.gd")
const OldMap := preload("res://view/old_map.gd")   # 0.99.1: a row's climate in words
const Climate := preload("res://sim/systems/climate.gd")   # 1.0: a row's band (climate_rows)
const Nature := preload("res://sim/systems/nature.gd")   # 1.6 (pick_your_traits)
const Traits := preload("res://sim/systems/traits.gd")
const Gods := preload("res://sim/systems/gods.gd")   # 0.96: a god (or none) chosen at creation
const GodArt := preload("res://view/god_art.gd")
const Lands := preload("res://sim/systems/lands.gd")   # 0.99: the start land's thumb of its real ground, for the world grid

const PAGES := ["world", "you", "look", "nature", "aim", "god", "ready"]
const CHARACTER_PAGES := ["you", "look", "nature", "aim", "god", "ready"]   # 0.94: a new character in a world already made
const WHERE_PAGES := ["where", "you", "look", "nature", "aim", "god", "ready"]   # 1.2.1 (new_land_world_grid): ...picking where first
const TITLES := {"where": "Where in the world", "world": "The world", "you": "Who you are", "look": "How you look", "nature": "What you're like", "aim": "What you live for", "god": "Your god", "ready": "Ready"}
const TAP_SLOP := 14.0        # a press that moves further than this is a scroll, not a choice
const PREVIEW_SCALE := 7
const CANCEL_ARMED_MS := 4000

var defs
var can_cancel := false
## 0.94 (the designer: "When I created Yara I picked name, appearance, race etc - that doesn't seem
## to be possible anymore"): `character` mode, for a new character in the world there is (after a
## death, or Menu → New character: view/main.gd `_open_begin_again`): the pages who you are, how you
## look, what you live for, and ready; no seed, map, or village (where they begin is chosen after,
## a village here or a new land); the names already living there taken (`taken`); `begun` hands
## main {pc} alone. The same pages, the same choices, the same rules as the first character's.
var character := false
var taken: Array = []           # (character mode) the living's names, lower case
var game_world = null           # 1.2.1 (character mode): the world they begin in, for the "where" page
var pages: Array = PAGES
var page := 0
var choice := {}              # seed, seed_text, village_name, start_place, name, people, tunic, cut, shade, skin, aim, aim_skill
var rng := RandomNumberGenerator.new()   # the screen's own (names, a new seed): never the world's
var founding := false         # Begin pressed: the world is being founded
var _stage := "Founding the world"   # 0.51.1: what the founding is doing, under the moving bar
var _sweep: ColorRect = null  # 0.51.1: the bar that sweeps along Begin while the world is founded
var _anim := 0.0
var fields := {}              # "seed", "village", "name" -> LineEdit (tools)
var _choices := {}            # "group:value" -> Callable that chooses it (tools: tap())
var _cards := {}              # "group:value" -> the Control showing it, marked when chosen
var _name_touched := false
var _village_touched := false
var _land_picked := false   # 1.5: a land tapped on the grid stays, whatever the seed
var _cancel_armed_until := 0
var _margin: MarginContainer
var _base_insets := Vector2.ZERO
var _kb_lift := -1.0
var _title: Label
var _step: Label
var _scroll: ScrollContainer
var _body: VBoxContainer
var _back: Button
var _next: Button
var _problem: Label
var _preview: TextureRect
# 0.56: the world's map is made from its seed (sim/systems/mapgen.gd): made on a worker thread
# once the seed has stood still a moment, and its places listed under "Where you start" when it
# is ready (the map's first village until then, unnamed: every made map has one). World.found makes it again for
# the seed chosen, or finds it made.
const MAP_SETTLE := 0.6       # seconds the seed stands still before its map is made
var _map_seed := -1           # the seed whose map `_map_meta` is
var _map_meta := {}
var _map_task := -1
var _map_task_seed := -1
var _map_made := {}           # (the worker's result)
var _map_wait := 0.0
var _starts_box: VBoxContainer = null
# 0.70: each village's card (StartCards: people, food, ways, dangers) read off a preview world
# founded from the seed on a worker once its map is made (Begin waits for it: never two foundings
# at once). Until then the villages are listed from the map's layout alone.
var _cards_seed := -1
var _village_cards := {}      # place id -> StartCards card
var _cards_task := -1
var _cards_task_seed := -1
var _cards_made := {}
var _card_parent: Control = null


func build(insets: Vector2, p_defs, p_can_cancel := false, p_character := false, p_taken := [], p_world = null, p_choice := {}) -> void:
	defs = p_defs
	can_cancel = p_can_cancel
	character = p_character
	taken = p_taken
	game_world = p_world if character else null
	pages = (WHERE_PAGES if game_world != null else CHARACTER_PAGES) if character else PAGES
	rng.randomize()
	_base_insets = insets
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UI.make()
	var bg := ColorRect.new()
	bg.color = Palette.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.add_theme_constant_override("margin_left", 12)
	_margin.add_theme_constant_override("margin_right", 12)
	_margin.add_theme_constant_override("margin_top", int(12 + insets.x))
	_margin.add_theme_constant_override("margin_bottom", int(12 + insets.y))
	add_child(_margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_margin.add_child(box)
	var head := HBoxContainer.new()
	var kicker := UI.label("A NEW CHARACTER" if character else "A NEW WORLD", 12, Palette.HEARTH)
	kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(kicker)
	_step = UI.label("", 12, Palette.MUTED)
	_step.autowrap_mode = TextServer.AUTOWRAP_OFF
	_step.custom_minimum_size.x = 64   # (it wrapped a letter a line, squeezed by the kicker)
	_step.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_step.size_flags_horizontal = Control.SIZE_SHRINK_END
	head.add_child(_step)
	box.add_child(head)
	_title = UI.label("", 26, Palette.TEXT)
	box.add_child(_title)
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	SeasonFrame.dress(panel)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.steady_scroll(_scroll)
	_scroll.scroll_deadzone = 12
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	_scroll.add_child(_body)
	box.add_child(panel)
	_problem = UI.label("", 14, Palette.DANGER)
	_problem.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_problem)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 10)
	_back = UI.button("Back", back)
	_back.custom_minimum_size = Vector2(0, 56)
	_back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(_back)
	_next = UI.button("Next", next)
	_next.custom_minimum_size = Vector2(0, 56)
	_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next.size_flags_stretch_ratio = 1.4
	nav.add_child(_next)
	box.add_child(nav)
	_defaults()
	if not p_choice.is_empty():   # 1.2.1: back from a new land's picker, the pages as they were left
		choice = p_choice.duplicate(true)
	show_page(0)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.25)


# --- the choice ------------------------------------------------------------------------------

func _defaults() -> void:
	if character:
		choice = {"people": Peoples.default_id(defs), "tunic": String(TileArt.FOLK_PLAYER.tunic), "cut": TileArt.PLAYER_HAIR.get_slice(":", 0),
			"shade": TileArt.PLAYER_HAIR.get_slice(":", 1), "skin": _default_skin(), "eyes": TileArt.PLAYER_EYE, "aim": "", "aim_skill": "", "god": "", "traits": []}
		choice["name"] = suggest_name()
		if game_world != null:   # 1.2.1: the land they are on, and its likeliest village
			choice["cell"] = String(game_world.cell)
			choice["start_place"] = _where_default()
		return
	var s := rng.randi()
	choice = {"seed": s, "seed_text": str(s), "cell": default_cell(s), "start_place": _default_start(), "people": Peoples.default_id(defs),
		"tunic": String(TileArt.FOLK_PLAYER.tunic), "cut": TileArt.PLAYER_HAIR.get_slice(":", 0), "shade": TileArt.PLAYER_HAIR.get_slice(":", 1),
		"skin": _default_skin(), "eyes": TileArt.PLAYER_EYE, "aim": "", "aim_skill": "", "god": "", "traits": []}
	choice["village_name"] = _village_default()
	choice["name"] = suggest_name()


## World.found's opts, from what is chosen (character mode: {pc} alone).
func opts() -> Dictionary:
	var pc := {"name": World.clean_name(String(choice.name)), "people": String(choice.people), "colour": "#" + String(choice.tunic),
		"hair": "%s:%s" % [choice.cut, choice.shade]}
	_skin_into(pc)
	if game_world != null:   # 1.2.1: where they begin (a village id on the land they're on, else "name:<village>")
		pc["cell"] = String(choice.get("cell", game_world.cell))
		pc["start_place"] = String(choice.get("start_place", ""))
	if String(choice.get("eyes", "")) != "":   # 0.99 (npe_eye_colour)
		pc["eyes"] = String(choice.eyes)
	if String(choice.aim) != "":
		pc["aim"] = {"id": String(choice.aim), "skill": String(choice.aim_skill)}
	if not Gods.cfg(defs).is_empty():
		pc["god"] = String(choice.get("god", ""))   # 0.96: "" is no god, chosen
	if not (choice.get("traits", []) as Array).is_empty():   # 1.6 (pick_your_traits)
		pc["traits"] = choice.traits.duplicate()
	if character:
		return {"pc": pc}
	return {"seed": int(choice.seed), "village_name": World.clean_name(String(choice.village_name)), "start_place": String(choice.start_place), "pc": pc, "map": "made",
			"cell": String(choice.cell), "map_seed": _mseed()}


## 0.79: the map of the world a seed starts you on unless you pick another. 1.0 (climate_rows): one of
## the temperate rows, the recommended start (rows 1 and 3 of five; of four, 1 and 2 as before).
static func default_cell(p_seed: int) -> String:
	var rows: Array = Climate.temperate_rows(Atlas.ROWS)
	return Atlas.key(p_seed % Atlas.COLS, int(rows[(p_seed / Atlas.COLS) % rows.size()]))


## 0.79: the seed of the map chosen (the world's seed and where on it): what the land and its villages are made from.
func _mseed() -> int:
	if not choice.has("seed"):
		return -1
	return Atlas.cell_seed(int(choice.seed), String(choice.get("cell", default_cell(int(choice.seed)))))


var _atlas_seed := -1
var _atlas := {}
## 0.79: the world's maps for the seed chosen (their names; nothing else is made until Begin).
func world_atlas() -> Dictionary:
	if _atlas_seed != int(choice.seed):
		_atlas_seed = int(choice.seed)
		_atlas = Atlas.new_atlas(defs, int(choice.seed), String(choice.cell))
	return _atlas


## The look as the entity will carry it (`ai.look`), for the live figure.
func look(skin := SKIN_CHOSEN) -> Dictionary:
	var lk := {"tunic": String(choice.tunic), "hair": "%s:%s" % [choice.cut, choice.shade]}
	_skin_into(lk, skin)
	if String(choice.get("eyes", "")) != "":
		lk["eyes"] = String(choice.eyes)
	return lk


func _people_def(pid := "") -> Dictionary:
	var id := pid if pid != "" else String(choice.people)
	return defs.get_def("peoples", id) if id != "" and defs.has("peoples", id) else {}


## A seed from what was typed: a whole number as it stands, any other words by their hash.
static func seed_of(text: String) -> int:
	var t := text.strip_edges()
	if t.is_valid_int() and t.length() <= 18:
		return absi(t.to_int())
	return absi(t.hash())


## The chosen seed's map, as far as it is made: its layout once made, else its first village
## alone (every made map has one, where a new life usually begins; its name comes with the map).
func _meta() -> Dictionary:
	if _map_seed == _mseed() and not _map_meta.is_empty():
		return _map_meta
	return {"spawn": [10, 10], "places": [{"id": "homestead", "label": "", "unnamed": true, "area": [0, 0, 21, 21]}], "people": []}


func map_ready() -> bool:
	return _map_seed == _mseed() and not _map_meta.is_empty()


## (each frame) the map for the seed chosen: made once the seed has stood still MAP_SETTLE.
func _map_step(delta: float) -> void:
	if character:
		return   # (no map to make: the world is there)
	if founding and _map_task < 0 and _cards_task < 0:
		return   # 0.99: Begin pressed: nothing new is made (the screen goes once the world is founded)
	if _map_task >= 0:
		if not WorkerThreadPool.is_task_completed(_map_task):
			return
		WorkerThreadPool.wait_for_task_completion(_map_task)
		_map_task = -1
		_map_seed = _map_task_seed
		_map_meta = _map_made.get("meta", {})
		_map_rows = _map_made.get("rows", PackedStringArray())
		_map_thumb = String(_map_made.get("thumb", ""))
		if _map_seed == _mseed():
			_map_arrived()
		return
	if _cards_task >= 0:
		if not WorkerThreadPool.is_task_completed(_cards_task):
			return
		WorkerThreadPool.wait_for_task_completion(_cards_task)
		_cards_task = -1
		_cards_from(_cards_task_seed, _cards_made.get("cards", []))
		return
	if map_ready() and _cards_seed != _mseed():
		var cs := _mseed()
		_cards_task_seed = cs
		_cards_made = {}
		var ws := int(choice.seed)
		var cout := _cards_made   # (0.99: the worker writes to this dict, never through the screen: it may be gone first)
		var cdefs = defs
		_cards_task = WorkerThreadPool.add_task(func(): cout["cards"] = preview_cards(cdefs, ws, cs), false, "read the villages")
		return
	if map_ready() or not choice.has("seed"):
		return
	_map_wait += delta
	if _map_wait < MAP_SETTLE:
		return
	_map_wait = 0.0
	var s := _mseed()
	_map_task_seed = s
	_map_made = {}
	var out := _map_made   # (the worker writes to this dict, never through the screen: it may be gone first)
	var mdefs = defs
	_map_task = WorkerThreadPool.add_task(func():
		var src: Dictionary = Mapgen.make(mdefs, s)
		out["rows"] = src.rows
		out["thumb"] = thumb_of(mdefs, src.rows)   # (plain data: nothing here touches a node)
		out["meta"] = src.meta, false, "make the map")


## 0.99: a task still running when the screen goes is waited for (the pool wants every task waited on).
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for t in [_map_task, _cards_task]:
			if t >= 0:
				WorkerThreadPool.wait_for_task_completion(t)


## Tools: the map made now, on this thread (the checks don't wait on frames).
func make_map_now() -> void:
	if _map_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_map_task)
		_map_task = -1
	_map_seed = _mseed()
	var src: Dictionary = Mapgen.make(defs, _map_seed)
	_map_meta = src.meta
	_map_rows = src.rows
	_map_thumb = thumb_of(defs, src.rows)
	_map_arrived()


## Tools: the villages' cards read now, on this thread (after make_map_now).
func make_cards_now() -> void:
	wait_cards()
	_cards_from(_mseed(), preview_cards(defs, int(choice.seed), _mseed()))


## Waits for a preview founding under way (Begin: one founding at a time).
func wait_cards() -> void:
	if _cards_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_cards_task)
		_cards_task = -1
		_cards_from(_cards_task_seed, _cards_made.get("cards", []))


## 0.70: the cards of a seed's villages, from a world founded on it as it comes (the player left
## out: a stand-in) with its ways worked out once (Bent.day). Plain data; the world is dropped.
static func preview_cards(p_defs, p_seed: int, map_seed := -1) -> Array:
	var w := World.new()
	w.found(p_defs, p_seed, "", true, {"map": "made", "map_seed": map_seed if map_seed >= 0 else p_seed})
	Bent.day(w, p_defs)
	return StartCards.cards(w, p_defs, true)


func _cards_from(s: int, list: Array) -> void:
	if s != _mseed():
		return
	_cards_seed = s
	_village_cards = {}
	for c in list:
		_village_cards[String(c.id)] = c
	if pages[page] == "world" and _starts_box != null:
		_fill_starts()
		_marks()


func cards_ready() -> bool:
	return _cards_seed == _mseed() and not _village_cards.is_empty()


## Another seed: another land. Its villages are listed once its map is made.
func _seed_changed() -> void:
	_map_wait = 0.0
	if not _land_picked and choice.has("seed"):   # 1.5: a seed is the same start for everyone, whatever was on the screen before it
		choice.cell = default_cell(int(choice.seed))
	_show_world_pick()   # 0.79: another seed, another world
	if map_ready():
		return
	if not starts().any(func(st): return String(st.id) == String(choice.start_place)):
		choice.start_place = _default_start()
	if _starts_box != null:
		_fill_starts()
		_marks()


func _map_arrived() -> void:
	if not starts().any(func(st): return String(st.id) == String(choice.start_place)):
		choice.start_place = _default_start()
	_name_free()
	if not _village_touched:   # 0.97: the first village has a name of its own once its map is made (a suggestion stood in until then)
		choice.village_name = _village_default()
		if fields.has("village"):
			fields.village.text = String(choice.village_name)
	if pages[page] == "world" and _starts_box != null:
		_fill_starts()
		_marks()
		_nav()
	_show_world_pick()
	_draw_start_land()


## Every map place (0.70: any village, the first among them; 0.51 listed those with a
## household), the default (where the map's spawn stands) first: [{id, label, who: [names], unnamed}].
## 0.97: a place the map leaves unnamed is "A village yet to be named" (the world names it when
## founded, or it takes the name typed above when you start there), never the map's placeholder.
func starts() -> Array:
	var meta := _meta()
	var names := {}
	for mp in meta.get("people", []):
		names[String(mp.id)] = String(mp.name)
	var who := {}
	for b in meta.get("bonds", []):
		if String(b.type) == "home" and names.has(String(b.a)):
			if not who.has(String(b.b)):
				who[String(b.b)] = []
			who[String(b.b)].append(names[String(b.a)])
	var out := []
	var dflt := _default_start()
	for p in meta.get("places", []):
		var unnamed := bool(p.get("unnamed", false))
		var e := {"id": String(p.id), "label": UNNAMED_LABEL if unnamed else String(p.label), "who": who.get(String(p.id), []), "unnamed": unnamed}
		if String(p.id) == dflt:
			out.push_front(e)
		else:
			out.append(e)
	return out


const UNNAMED_LABEL := "A village yet to be named"


func _default_start() -> String:
	var meta := _meta()
	var sp: Array = meta.get("spawn", [0, 0])
	for p in meta.get("places", []):
		var a: Array = p.get("area", [])
		if a.size() == 4 and Rect2i(int(a[0]), int(a[1]), int(a[2]), int(a[3])).has_point(Vector2i(int(sp[0]), int(sp[1]))):
			return String(p.id)
	return String(meta.places[0].id) if not meta.get("places", []).is_empty() else ""


## 1.2.1 (skin_all_peoples; the designer: "it only works for humans. Add all options to all races"):
## the skin into a look or World.found's pc. `OWN_SKIN` (a people with its own skin: theirs, the
## default) writes none; any other choice for such a people writes `skin_over` 1 with it, so the
## pick is drawn instead of the people's (a look without it, every character made before, keeps
## the people's skin as it always did). `skin` other than SKIN_CHOSEN draws that one (the pictures).
const OWN_SKIN := -1
const SKIN_CHOSEN := -2

func _skin_into(d: Dictionary, skin := SKIN_CHOSEN) -> void:
	var k := int(choice.skin) if skin == SKIN_CHOSEN else skin
	if _people_def().has("skin"):
		if k < 0:
			return
		d["skin_over"] = 1
	d["skin"] = maxi(k, 0) if k >= 0 else _default_skin()


func _default_skin() -> int:
	for i in TileArt.FOLK_BODIES.size():
		if (TileArt.FOLK_BODIES[i] as Vector2i).y == (TileArt.FOLK_PLAYER.body as Vector2i).y:
			return i
	return 0


## 0.97 (the designer, 2026-12-21: the name suggested for the start village matches its culture):
## a name in the style of the start place's naming culture (the made map's `tongue`), picked as the
## world names an unnamed village (`Villages.pick_from`: a hash of the place and the seed, no draw
## on any rng; the map's other places and the far places' names left out), not the one shown. Each
## "Suggest another" hashes on with a count. The player can still type their own.
var _suggested := 0

func suggest_village() -> String:
	var was := String(choice.get("village_name", ""))
	var pid := String(choice.get("start_place", ""))
	var tongue := ""
	var taken := {}
	var Newcomer = load("res://sim/systems/newcomer.gd")
	for p in _meta().get("places", []):
		if String(p.id) == pid:
			tongue = String(p.get("tongue", ""))
		elif String(p.get("label", "")) != "":
			taken[Newcomer.name_key(String(p.label))] = true
	for fname in defs.config.get("far", {}).get("names", []):
		taken[Newcomer.name_key(String(fname))] = true
	for _i in 12:
		var s := Villages.pick_from(defs, Villages.name_key_of(pid, int(choice.get("seed", 0)), _suggested), tongue, taken)
		_suggested += 1
		if s != "" and s != was:
			return s
	return was


## The default for the chosen start: a suggestion for a place the map leaves unnamed, a map
## village's own name for a village.
func _village_default() -> String:
	for s in starts():
		if s.id == choice.start_place:
			return suggest_village() if bool(s.get("unnamed", false)) else String(s.label)
	return suggest_village()


## 0.93: a name from any naming culture (systems/tongues.gd), each "Suggest another" the next
## culture in turn (Saxon, Gaelic, Norse, Elvish, Orcish, Dwarven, round again), nobody's on the
## map and not the one shown. The name is yours to type over.
var _tongue_i := -1

func suggest_name() -> String:
	var r := name_from(defs, _tongue_i, _cast_names(), String(choice.get("name", "")), rng, _people_def().get("names", []))
	_tongue_i = int(r[1])
	return String(r[0])


## The rule, for this screen and the new character's (0.94, view/main.gd `_open_begin_again`): the
## next naming culture after `tongue_i` (-1: one by `rng`), a name of it nobody in `taken` (lower
## case) has and not `was`. [name, the culture's index].
static func name_from(p_defs, tongue_i: int, taken: Array, was: String, p_rng: RandomNumberGenerator, fallback := []) -> Array:
	var Tongues = load("res://sim/systems/tongues.gd")
	var ts: Array = Tongues.ids(p_defs)
	var names: Array = []
	if not ts.is_empty():
		tongue_i = (tongue_i + 1) % ts.size() if tongue_i >= 0 else p_rng.randi() % ts.size()
		names = Tongues.names(p_defs, String(ts[tongue_i]))
	if names.is_empty():
		names = fallback
	if names.is_empty():
		names = p_defs.config.newcomers.get("names", [])
	var open := names.filter(func(n): return not String(n).to_lower() in taken and String(n) != was)
	if open.is_empty():
		return [was if was != "" else String(p_defs.config.start.pc_name), tongue_i]
	return [String(open[p_rng.randi() % open.size()]), tongue_i]


## 1.3 (new_world_name_free; a newcomer's playtest: "Juliot" was suggested, then refused, "Juliot already
## lives here"): the name was suggested before the map it would join was made, so nobody on it could be
## left out. Once the map is there (and on the name's own page) a suggested name someone has is swapped
## for a free one; a name the player typed is left for them (the page says why it won't do).
func _name_free() -> void:
	if _name_touched or not choice.has("name"):
		return
	var nm := World.clean_name(String(choice.name)).to_lower()
	if nm == "" or not nm in _cast_names():
		return
	choice.name = suggest_name()
	if fields.has("name") and is_instance_valid(fields.name):
		fields.name.text = String(choice.name)


func _cast_names() -> Array:
	if character:
		return taken
	return _meta().get("people", []).map(func(mp): return String(mp.name).to_lower())


## Why the page can't be left forward yet, or "".
func problem() -> String:
	match pages[page]:
		"world":
			if String(choice.seed_text).strip_edges() == "":
				return "The world needs a seed: a number or any word."
			if World.clean_name(String(choice.village_name)) == "":
				return "Your village needs a name."
		"where":
			var why := where_refusal()
			if why != "":
				return why
		"you":
			var nm := World.clean_name(String(choice.name))
			if nm == "":
				return "You need a name."
			if nm.to_lower() in _cast_names():
				return "%s already lives here: choose another name." % nm
	return ""


# --- pages -----------------------------------------------------------------------------------

func show_page(i: int, keep_scroll := false) -> void:
	var was := _scroll.scroll_vertical
	_hide_keyboard()
	page = clampi(i, 0, pages.size() - 1)
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_choices.clear()
	_cards.clear()
	fields.clear()
	_preview = null
	_starts_box = null
	_land_view = null    # 0.99: the world page's own, made again with it
	world_pick = null
	_new_seed = null
	var id: String = pages[page]
	_title.text = TITLES[id]
	_step.text = "%d of %d" % [page + 1, pages.size()]
	call("_page_" + id)
	_marks()
	_hold_buttons()
	_nav()
	_scroll.scroll_vertical = 0
	if keep_scroll:   # (redrawn in place: a choice that opens more below it)
		_scroll.set_deferred("scroll_vertical", was)


func next() -> void:
	if founding:
		return
	if problem() != "":
		_nav()
		return
	if page == pages.size() - 1:
		_begin()
		return
	show_page(page + 1)


func back() -> void:
	if founding:
		return
	if page > 0:
		show_page(page - 1)
		return
	if not can_cancel:
		return
	if character:   # (nothing is lost: back to Begin again)
		_hide_keyboard()
		cancelled.emit()
		return
	var now := Time.get_ticks_msec()
	if now > _cancel_armed_until:
		_cancel_armed_until = now + CANCEL_ARMED_MS
		_back.text = "Tap again"
		Rows.glow(_back, true)   # 0.72: armed, it looks it (Rows.glow, as every "tap again")
		_problem.add_theme_color_override("font_color", Palette.MUTED)
		_problem.text = "Cancelling founds a world as it comes, with the usual character."
		_unarm_later(_cancel_armed_until)
		return
	_hide_keyboard()
	cancelled.emit()


## Left alone, the armed Cancel goes back to its words, unlit, once `until` has passed on the wall
## clock (the tree's timers run on the frames' clock, which can run ahead: wait out the rest).
func _unarm_later(until: int) -> void:
	if not is_inside_tree():
		return
	# (a method, not a lambda: the connection goes with the screen if it is freed first)
	get_tree().create_timer(maxf(until - Time.get_ticks_msec(), 20) / 1000.0 + 0.05).timeout.connect(_unarm_due.bind(until))


func _unarm_due(until: int) -> void:
	if _cancel_armed_until != until:
		return
	if Time.get_ticks_msec() <= until:
		_unarm_later(until)
	else:
		_nav()


func _nav() -> void:
	_back.visible = page > 0 or can_cancel
	_back.text = "Back" if page > 0 or character else "Cancel"
	_cancel_armed_until = 0
	Rows.glow(_back, false)
	var why := problem()
	_problem.add_theme_color_override("font_color", Palette.DANGER)
	_problem.text = why
	_next.disabled = why != "" or founding or _busy
	_next.text = ("Where they begin" if character and game_world == null else "Begin") if page == pages.size() - 1 else "Next"
	if _busy:
		_anim_step(0.0)
	if page == pages.size() - 1:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Palette.GOOD
		sb.border_color = Palette.BUTTON_BORDER
		sb.set_border_width_all(2)
		sb.border_width_bottom = 4
		sb.set_corner_radius_all(4)
		sb.set_content_margin_all(8)
		for st in ["normal", "hover", "focus"]:
			_next.add_theme_stylebox_override(st, sb)
		_next.add_theme_color_override("font_color", Palette.PANEL)
		_next.add_theme_color_override("font_hover_color", Palette.PANEL)
	else:
		for st in ["normal", "hover", "focus"]:
			_next.remove_theme_stylebox_override(st)
		_next.remove_theme_color_override("font_color")
		_next.remove_theme_color_override("font_hover_color")


## 1.2.1 (new_land_world_grid; the designer: "for new characters, we should re-use the \"Where in the
## world\" map picker, highlighting maps that have already been generated. Then the same \"Where you
## start\" list of villages... Then when I click Next I get \"Who you are\""): a new character's first
## page. No seed (the world is made once and kept). The world grid as a new world's, every land in its
## ground, the lands already made at full colour and the rest washed pale; the live land blinks, home
## is ringed. Then where they start: on the land they are on, its villages' cards (StartCards, as the
## 0.70 picker); on any other land, the villages it is known to have (the atlas's word: their kind
## and about how many; made, or woken and caught up, as they arrive), and the one picked is where they settle (main.gd:
## `_open_new_land_picker`, by name; the picker only if it is gone). A land they can't begin on says why.
func _page_where() -> void:
	var w = game_world
	_note("The world is made once and kept. Pick the land your new character begins on: the one you're on, or one your line has never lived on. The lands already made are drawn in full colour.")
	world_pick = WorldGrid.new()
	world_pick.pickable = true
	world_pick.centred = false
	world_pick.defs = defs
	world_pick.show_all = true
	world_pick.mark_start = true
	world_pick.mark_made = true
	world_pick.chosen = String(choice.cell)
	world_pick.custom_minimum_size = Vector2(UI.px(220), 0)
	world_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	world_pick.picked.connect(pick_where)
	_body.add_child(world_pick)
	world_pick.show_atlas(w.atlas, String(w.cell), Atlas.home_key(w))
	var k := String(choice.cell)
	var at := Atlas.cell_of(k)
	var rows := Climate.rows_of(w.atlas)
	var said := "%s: in the %s; %s." % [Atlas.map_name(w.atlas, k), OldMap.row_words(at.y, rows), OldMap.climate_words(at.y, rows)]
	if k == String(w.cell):
		said += " You are here."
	elif Atlas.built(w.atlas, k):
		said += " Your line has been here: it is caught up to now as you arrive."
	else:
		said += " Nobody of your line has been here: it is made as you arrive, a minute or two's wait, once."
	_land_words = UI.label(said, 15, Palette.TEXT)
	_land_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_land_words)
	_heading("Where you start")
	_starts_box = VBoxContainer.new()
	_starts_box.add_theme_constant_override("separation", 10)
	_body.add_child(_starts_box)
	_card_parent = _starts_box
	var why := _land_refusal(k)
	if why != "":
		_starts_box.add_child(UI.label(why, 14, Palette.MUTED))
	for st in where_starts():
		var sid := String(st.id)
		_card("start", sid, String(st.label), String(st.text), func():
			choice.start_place = sid
			_marks()
			_nav(), st.chips)
	_card_parent = null


## A land tapped on the grid: picked, with its likeliest village.
func pick_where(k: String) -> void:
	if game_world == null or not game_world.atlas.get("maps", {}).has(k):
		return
	choice.cell = k
	choice.start_place = _where_default()
	show_page(page, true)


## Why a new character can't begin on land `k`, or "": the land they're on is always open.
func _land_refusal(k: String) -> String:
	if game_world == null or k == String(game_world.cell):
		return ""
	return NewLand.refusal(game_world, k)


## The where page's villages: [{id, label, text, chips, n}]. The land they're on: each start place's
## card (as the 0.70 picker's rows). A land never lived on: its known villages, id "name:<name>".
func where_starts() -> Array:
	var out := []
	if game_world == null:
		return out
	var k := String(choice.get("cell", game_world.cell))
	if _land_refusal(k) != "":
		return out
	if k == String(game_world.cell):
		for c in StartCards.cards(game_world, defs):
			var lines := PackedStringArray()
			var chips := [{"id": "belonging", "text": str(int(c.n))}]
			if int(c.days) >= 0:
				chips.append({"id": "food", "text": "%dd" % mini(999, int(c.days))})
			chips.append({"icon": Pictures.of(defs, "item:tent"), "text": "tent"} if String(c.bed) == "tent" else {"id": "rest", "text": "bed"})
			if bool(c.empty):
				lines.append("Nobody lives here: it is yours to settle.")
			elif not c.names.is_empty():
				var more: int = int(c.n) - (c.names as Array).size()
				lines.append("%s." % Words.and_more(c.names, more))   # 1.3 (and_more_oxford)
			if String(c.bent) != "":
				lines.append(_cap(String(c.bent)) + ".")
			if not c.dangers.is_empty():
				lines.append("Dangers: " + Words.and_list(c.dangers) + ".")
			out.append({"id": String(c.id), "label": String(c.name), "text": "\n".join(lines), "chips": chips, "n": int(c.n)})
		return out
	for v in game_world.atlas.get("maps", {}).get(k, {}).get("villages", []):
		if int(v.get("gone", 0)) == 1 or String(v.get("name", "")) == "":
			continue
		var kind := String(v.get("kind", ""))
		var n := int(v.get("people", 0))
		var text := ("%s, about %d people." % [_cap(kind), n]) if kind != "" else ("About %d people." % n)
		out.append({"id": "name:" + String(v.name), "label": String(v.name), "text": text + " What it has, and who lives there now, you'll see as you arrive.",
			"chips": [{"id": "belonging", "text": str(n)}], "n": n})
	return out


## The village picked by default: the land's with the most people (the first on a tie).
func _where_default() -> String:
	var best := ""
	var most := -1
	for st in where_starts():
		if int(st.n) > most:
			most = int(st.n)
			best = String(st.id)
	return best


## Why the where page can't be left yet, or "".
func where_refusal() -> String:
	var why := _land_refusal(String(choice.get("cell", "")))
	if why != "":
		return why
	if not where_starts().any(func(st): return String(st.id) == String(choice.get("start_place", ""))):
		return "Pick a village to start in."
	return ""


## The Ready page's line: "Brackenford, in Eastmoor."
func where_words() -> String:
	var sp := String(choice.get("start_place", ""))
	var label := sp.trim_prefix("name:")
	for st in where_starts():
		if String(st.id) == sp:
			label = String(st.label)
	return "%s, in %s." % [label, Atlas.map_name(game_world.atlas, String(choice.cell))]


func _page_world() -> void:
	_heading("Seed")
	_note("The seed decides the world: its land and villages, its weather and seasons, the places beyond the map, who comes and goes. The same seed makes the same world. A number or any word.")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var seed_field := _field("seed", String(choice.seed_text), 24, func(t: String):
		choice.seed_text = t
		if t.strip_edges() != "":
			choice.seed = seed_of(t)
		_seed_changed()
		_nav())
	row.add_child(seed_field)
	var again := UI.button("New seed", func():
		var s := rng.randi()
		choice.seed = s
		choice.seed_text = str(s)
		fields.seed.text = str(s)
		_seed_changed()
		_nav())
	_choices["do:new_seed"] = func(): again.pressed.emit()
	row.add_child(again)
	_new_seed = again
	_body.add_child(row)
	# 0.79: which map of the world you begin on, then (below) where on it
	_heading("Where in the world")
	_note("The world is %d lands around and %d deep: east and west go round, north and south end. The far north and south are cold, the middle hot and dry; the lands between, marked with a leaf, are temperate, the gentlest start for a first world. Pick the land you begin in; you can walk to any other." % [Atlas.COLS, Climate.rows_of(world_atlas())])
	world_pick = WorldGrid.new()
	world_pick.pickable = true
	world_pick.centred = false
	world_pick.defs = defs       # 0.99 (npe_where_tiles): every land drawn in its ground on this screen alone
	world_pick.show_all = true   # (in the game a land shows only once been to, as before)
	world_pick.mark_start = true   # 1.0 (climate_rows): the temperate rows marked as the recommended start
	world_pick.custom_minimum_size = Vector2(UI.px(220), 0)
	world_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	world_pick.picked.connect(pick_cell)
	_body.add_child(world_pick)
	_land_words = UI.label("", 15, Palette.TEXT)
	_land_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_land_words)
	_land_view = TextureRect.new()   # 0.99 (npe_where_tiles): the start village and the land around it, in the map's own tiles
	_land_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_land_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_land_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_land_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_land_view.custom_minimum_size = Vector2(0, UI.px(210))
	_land_view.set_meta("start_land", true)
	_body.add_child(_land_view)
	_show_world_pick()
	_draw_start_land()
	# (0.97, the designer: you join the start village as a newcomer, so it keeps its own name: no
	# field to rename it here; its head may rename it later. A place the map leaves unnamed is named
	# by suggest_village, in its culture)
	_heading("Where you start")
	_starts_box = VBoxContainer.new()
	_starts_box.add_theme_constant_override("separation", 10)
	_body.add_child(_starts_box)
	_fill_starts()


var world_pick: WorldGrid   # 0.79
var _land_words: Label
var _land_view: TextureRect = null   # 0.99: the start's land in its tiles (null off the world page)
var start_land: Image = null         # ...as last drawn (the checks: a texture's image is empty headless)
var start_land_at := Rect2i()        # ...the tiles it shows
var _map_rows := PackedStringArray() # the made map's terrain, a letter a tile (with `_map_meta`)
var _map_thumb := ""                 # its thumb of real ground (Lands.THUMB a side), for the world grid
const LAND_PX := 8                   # a tile on the land picture: the tileset's own, at half size (a village is 31 x 23 tiles)
const LAND_ROOM := Vector2i(6, 4)     # tiles shown round the start village's area, each side


## 0.79: a map of the world chosen (a tap on the grid; the tools call it): its land is made, its villages listed.
func pick_cell(k: String) -> void:
	if not world_atlas().get("maps", {}).has(k):
		return
	choice.cell = k
	_land_picked = true
	_seed_changed()
	_show_world_pick()
	_nav()


func _show_world_pick() -> void:
	if world_pick == null:
		return
	var a := world_atlas()
	if map_ready() and _map_thumb != "":   # 0.99: the land you begin in drawn from its real ground once it is made
		a["line"] = {"thumbs": {String(choice.cell): _map_thumb}}
	elif a.has("line"):
		a.erase("line")
	world_pick.chosen = String(choice.cell)
	world_pick.show_atlas(a, "", "")
	_hold_buttons()
	var at := Atlas.cell_of(String(choice.cell))
	var rows := Climate.rows_of(a)
	_land_words.text = "%s: in the %s; %s." % [Atlas.map_name(a, String(choice.cell)), OldMap.row_words(at.y, rows), OldMap.climate_words(at.y, rows)]


## 0.99 (npe_where_tiles; the designer: "show the actual map tiles so the player can see where they are
## starting, it looks kinda bland otherwise"): the made map's terrain around the start village, a tile
## of the tileset a tile (TileArt.terrain_image, its variant by place as the map's), the village ringed
## in ember. Hidden until the map is made. Drawn on the main thread when the map arrives or the start
## changes (a few hundred blits, the tiles cut once: `_tiles`), never a frame.
static var _tiles := {}

func _draw_start_land() -> void:
	if _land_view == null:
		return
	if not map_ready() or _map_rows.is_empty():
		_land_view.visible = false
		start_land = null
		return
	var h := _map_rows.size()
	var w := _map_rows[0].length()
	var area := Rect2i(int(_meta().spawn[0]), int(_meta().spawn[1]), 1, 1)
	for p in _meta().get("places", []):
		var ar: Array = p.get("area", [])
		if String(p.id) == String(choice.start_place) and ar.size() == 4:
			area = Rect2i(int(ar[0]), int(ar[1]), int(ar[2]), int(ar[3]))
	var c := area.get_center()
	var ww := mini(area.size.x + LAND_ROOM.x * 2, w)
	var hh := mini(area.size.y + LAND_ROOM.y * 2, h)
	var x0 := clampi(c.x - ww / 2, 0, w - ww)
	var y0 := clampi(c.y - hh / 2, 0, h - hh)
	start_land_at = Rect2i(x0, y0, ww, hh)
	var ids := terrain_chars(defs)
	var t := LAND_PX
	var img := Image.create(ww * t, hh * t, false, Image.FORMAT_RGBA8)
	for y in hh:
		var row := _map_rows[y0 + y]
		for x in ww:
			var id := String(ids.get(row[x0 + x], ""))
			if id == "":
				continue
			var v := TileArt.variant(x0 + x, y0 + y)
			var key := "%s|%d" % [id, v]
			if not _tiles.has(key):
				var tile: Image = TileArt.terrain_image(defs, id, v)
				if tile.get_format() != Image.FORMAT_RGBA8:
					tile.convert(Image.FORMAT_RGBA8)
				tile.resize(LAND_PX, LAND_PX, Image.INTERPOLATE_BILINEAR)   # (half size exactly: each pixel the mean of four)
				_tiles[key] = tile
			img.blit_rect(_tiles[key], Rect2i(0, 0, t, t), Vector2i(x * t, y * t))
	var ring := Rect2i((area.position - start_land_at.position) * t, area.size * t).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	for k in 1:   # the start village ringed
		var r := ring.grow(-k)
		if r.size.x <= 0 or r.size.y <= 0:
			break
		img.fill_rect(Rect2i(r.position.x, r.position.y, r.size.x, 1), Palette.HEARTH)
		img.fill_rect(Rect2i(r.position.x, r.end.y - 1, r.size.x, 1), Palette.HEARTH)
		img.fill_rect(Rect2i(r.position.x, r.position.y, 1, r.size.y), Palette.HEARTH)
		img.fill_rect(Rect2i(r.end.x - 1, r.position.y, 1, r.size.y), Palette.HEARTH)
	start_land = img
	_land_view.texture = ImageTexture.create_from_image(img)
	_land_view.visible = true


## A terrain letter -> its id, from the definitions (the made map's rows are letters).
static func terrain_chars(p_defs) -> Dictionary:
	var out := {}
	for id in p_defs.ids("terrain"):
		out[String(p_defs.get_def("terrain", id).get("char", ""))] = String(id)
	return out


## 0.99: a made map's thumb of real ground (Lands.thumb, as a land been to keeps), from its rows.
static func thumb_of(p_defs, rows: PackedStringArray) -> String:
	if rows.is_empty():
		return ""
	var chars := terrain_chars(p_defs)
	var ids: Array = []
	var index := {}
	var w := rows[0].length()
	var cells := PackedByteArray()
	cells.resize(w * rows.size())
	var i := 0
	for row in rows:
		for x in w:
			var ch := row[x] if x < row.length() else ""
			if not index.has(ch):
				index[ch] = ids.size()
				ids.append(String(chars.get(ch, "grass")))
			cells[i] = int(index[ch])
			i += 1
	return Lands.thumb({"width": w, "height": rows.size(), "cells": cells, "terrain_ids": ids})


func _fill_starts() -> void:
	for c in _starts_box.get_children():
		_starts_box.remove_child(c)
		c.queue_free()
	for key in _cards.keys():
		if String(key).begins_with("start:"):
			_cards.erase(key)
			_choices.erase(key)
	_card_parent = _starts_box
	for s in starts():
		var lines := PackedStringArray()
		var chips := []
		var c: Dictionary = _village_cards.get(String(s.id), {}) if cards_ready() else {}
		if s.id == _default_start():
			lines.append("Where a new life usually begins.")
		if not c.is_empty():   # 0.70: its card (people, food, ways, dangers)
			chips = [{"id": "belonging", "text": str(int(c.n))}]
			if int(c.days) >= 0:
				chips.append({"id": "food", "text": "%dd" % mini(999, int(c.days))})
			chips.append({"icon": Pictures.of(defs, "item:tent"), "text": "tent"} if String(c.bed) == "tent" else {"id": "rest", "text": "bed"})
			if not c.names.is_empty():
				var more: int = int(c.n) - (c.names as Array).size()
				lines.append("%s." % Words.and_more(c.names, more))
			if String(c.bent) != "":
				lines.append(_cap(String(c.bent)) + ".")
			if not c.dangers.is_empty():
				lines.append("Dangers: " + ", ".join(c.dangers) + ".")
		elif not s.who.is_empty():
			lines.append("%s live%s there." % [_and(s.who), "s" if s.who.size() == 1 else ""])
		var pick := func():
			choice.start_place = String(s.id)
			if not _village_touched:
				choice.village_name = _village_default()
				if fields.has("village"):
					fields.village.text = String(choice.village_name)
			_marks()
			_nav()
			_draw_start_land()
		_card("start", String(s.id), String(s.label), "\n".join(lines), pick, chips)
	if not map_ready():
		_starts_box.add_child(UI.label("The land is being made from the seed: its villages will be here in a moment.", 14, Palette.MUTED))
	elif not cards_ready():
		_starts_box.add_child(UI.label("Getting to know the villages...", 14, Palette.MUTED))
	_card_parent = null


func _page_you() -> void:
	_name_free()
	_figure_row()
	_heading("Name")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_field("name", String(choice.name), World.NAME_MOST, func(t: String):
		choice.name = t
		_name_touched = true
		_nav()))
	var again := UI.button("Suggest another", func():
		choice.name = suggest_name()
		fields.name.text = String(choice.name)
		_nav())
	_choices["do:suggest_name"] = func(): again.pressed.emit()
	row.add_child(again)
	_body.add_child(row)
	_heading("Your people")
	for pid in defs.ids("peoples"):
		var d: Dictionary = defs.get_def("peoples", pid)
		var words := Peoples.words(defs, pid)
		var text := " ".join(words) if not words.is_empty() else "As anyone: no gift and no failing; everything as the rest of the world is."
		_card("people", pid, String(d.get("label", pid)), text, func():
			var was := String(choice.people)
			choice.people = pid
			if was != pid:
				choice.shade = _shades()[0][0] if not _shade_ok() else choice.shade
				if _people_def().has("skin"):   # 1.2.1: a people with its own skin begins with it
					choice.skin = OWN_SKIN
				elif int(choice.skin) < 0:
					choice.skin = _default_skin()
			_marks()
			_redraw_figure()
			_nav())


func _page_look() -> void:
	_figure_row()
	_heading("Shirt")
	var flow := _flow()
	var tunics: Array = [String(TileArt.FOLK_PLAYER.tunic)]
	for t in TileArt.FOLK_TUNICS:
		if not String(t) in tunics:
			tunics.append(String(t))
	for t in tunics:
		flow.add_child(_swatch("tunic", t, Color(t), func():
			choice.tunic = t
			_marks()
			_redraw_figure()))
	_heading("Hair")
	var cuts := _flow()
	for c in TileArt.PLAYER_CUTS:
		var cut := String(c[0])
		cuts.add_child(_picture("cut", cut, String(c[1]), func(): return _figure({"hair": "%s:%s" % [cut, choice.shade]}), func():
			choice.cut = cut
			_marks()
			_redraw_figure()
			_redraw_pictures()))
	_heading("Hair colour")
	var shades := _flow()
	for s in _shades():
		var shade := String(s[0])
		shades.add_child(_picture("shade", shade, String(s[1]), func(): return _figure({"hair": "%s:%s" % [choice.cut, shade]}), func():
			choice.shade = shade
			_marks()
			_redraw_figure()
			_redraw_pictures()))
	_heading("Eyes")   # 0.99 (npe_eye_colour)
	var eyes := _flow()
	for e in TileArt.PLAYER_EYES:
		var eye := String(e[0])
		eyes.add_child(_picture("eyes", eye, String(e[1]), func(): return _figure({"eyes": eye}), func():
			choice.eyes = eye
			_marks()
			_redraw_figure()
			_redraw_pictures()))
	# 1.2.1 (skin_all_peoples): every people may choose; one with its own skin (an elf's, an orc's)
	# has it first, as the default
	_heading("Skin")
	var skins := _flow()
	var firsts := [OWN_SKIN] if _people_def().has("skin") else []
	for i in TileArt.skin_count():   # 0.99 (npe_skin_colour): the sheet's three, then greys, purples, greens, and blues
		firsts.append(i)
	for i in firsts:
		var k: int = i
		skins.add_child(_picture("skin", str(k), "", func(): return _figure({"skin": k}), func():
			choice.skin = k
			_marks()
			_redraw_figure()
			_redraw_pictures()))


## 1.6 (pick_your_traits): the traits a character is made with, none, one, or two, theirs for life. Each card:
## what such a person is like, and what it does for the player (config `traits`, `you`). A tap picks it, or puts it
## back; one whose opposite is picked takes its place; past two, the tap says so and changes nothing.
func _page_nature() -> void:
	var most := int(Nature.cfg(defs).get("max_held", 2))
	if not choice.has("traits"):   # (a choice kept from before)
		choice["traits"] = []
	_note("Pick two traits, one, or none. What you pick is yours for life. A place you leave empty is filled by the way you live, and can change.")
	var left := UI.label("", 15, Palette.HEARTH)
	left.set_meta("traits_left", true)
	_body.add_child(left)
	var say := func(full := false):
		var n: int = choice.traits.size()
		left.text = "That's two already: tap one of them to put it back." if full else ("None picked." if n == 0 else "Picked: %s%s." % [
				Words.and_list(choice.traits.map(func(t): return String(Traits.def_of(defs, t).label))), "" if n >= most else ", with room for one more"])
	for td in Traits.list(defs):
		var t := String(td.id)
		var opp := PackedStringArray()
		for o in Traits.list(defs):
			if Nature.clash(defs, t, String(o.id)):
				opp.append(String(o.label))
		var words := PlainNotes.of(String(td.get("notes", ""))) + " " + String(td.get("you", "")) + (" Never with %s." % Words.or_list(Array(opp)) if not opp.is_empty() else "")
		_card("trait", t, String(td.label), words, func():
			var now: Array = choice.traits.duplicate()
			if t in now:
				now.erase(t)
			else:
				now = now.filter(func(o): return not Nature.clash(defs, o, t))
				if now.size() >= most:
					say.call(true)
					return
				now.append(t)
			choice.traits = now
			say.call()
			_marks())
	say.call()


func _page_aim() -> void:
	_note("Everyone lives for something: reaching it lifts the heart, and it can be changed later on the Character sheet.")
	_card("aim", "", "Decide later", "Choose on the Character sheet once you've found your feet.", func():
		choice.aim = ""
		choice.aim_skill = ""
		show_page(page, true))
	for gid in defs.ids("goals"):
		if Aims.tier(defs, String(gid)) > 1:
			continue   # 0.99 (npe_purpose_tier1; the designer: "just show the first tier"): a path's later steps open as it goes
		var g: Dictionary = defs.get_def("goals", gid)
		_card("aim", gid, String(g.get("label", gid)), PlainNotes.of(String(g.get("notes", ""))), func():
			choice.aim = gid
			if String(g.kind) == "skill_level" and not defs.has("skills", String(choice.aim_skill)):
				choice.aim_skill = _best_skill()
			show_page(page, true)
			if _cards.has("skill:" + String(choice.aim_skill)):   # the crafts open below it: bring them into view
				_scroll.ensure_control_visible.call_deferred(_cards["skill:" + String(choice.aim_skill)]),
			[], Pictures.purpose(defs, gid, String(choice.aim_skill) if String(choice.aim_skill) != "" else _best_skill(), null, String(choice.get("god", ""))))   # 1.5 (purpose_icons)
		if String(choice.aim) == gid and String(g.kind) == "skill_level":
			_heading("Which craft")
			var flow := _flow()
			for sk in defs.ids("skills"):
				var skill := String(sk)
				if not Purpose093.is_craft(skill):
					continue   # (0.93: fighting is the fighter's road)
				var b := UI.button(String(defs.get_def("skills", skill).label), Callable())
				b.toggle_mode = true
				b.custom_minimum_size = Vector2(0, 48)
				b.pressed.connect(func():
					choice.aim_skill = skill
					_marks())
				_choices["skill:" + skill] = func(): b.pressed.emit()
				_cards["skill:" + skill] = b
				flow.add_child(b)


## 0.96 (roadmap 2026-12-11: picking a god is a step of creation): each of the six gods as its own
## tarot card (GodArt, 0.85's pictures) with what it gives and asks, read from the data
## (Gods.pros_cons), and No god. The choice can be changed later on the Character sheet, but
## leaving a god then stings (Gods.leave_sting), and the page says so.
func _page_god() -> void:
	_note("Everyone follows one god or none. Choose now, or No god; you can turn to a god later, but leaving one costs its favour and the regard of its followers who know you (%d each)." % int(Gods.LEAVE_REGARD))
	_god_card("")
	for gid in Gods.ids(defs):
		_god_card(String(gid))


func _god_card(gid: String) -> void:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.custom_minimum_size = Vector2(0, 96 if gid != "" else 56)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	if gid != "":
		var tr := TextureRect.new()
		tr.texture = GodArt.card2(gid)
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(56, 80)
		tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.set_meta("god_card", gid)
		row.add_child(tr)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 2)
	var gd: Dictionary = Gods.god(defs, gid)
	var h := UI.label(String(gd.get("label", gid)) if gid != "" else "No god", 18, Palette.TEXT)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(h)
	if gid != "":
		var of := UI.label("God of %s." % String(gd.get("of", "")), 14, Palette.MUTED)
		of.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(of)
	var pc: Dictionary = Gods.pros_cons(defs, gid)
	for t in pc.pros:
		var l := UI.label("+ " + String(t), 13, Palette.GOOD)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l)
	for t in pc.cons:
		var l := UI.label("− " + String(t), 13, Palette.DANGER)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l)
	row.add_child(box)
	p.add_child(row)
	var pick := gid
	_tappable(p, func():
		choice["god"] = pick
		_marks())
	_choices["god:" + gid] = func():
		choice["god"] = pick
		_marks()
	_cards["god:" + gid] = p
	_body.add_child(p)


func _page_ready() -> void:
	_figure_row()
	var start := {}
	if not character:
		for s in starts():
			if s.id == choice.start_place:
				start = s
	var people := _people_def()
	var aim := "Decided later"
	if String(choice.aim) != "":
		aim = String(defs.get_def("goals", String(choice.aim)).label)
		if String(choice.aim_skill) != "" and defs.has("skills", String(choice.aim_skill)):
			aim += ": " + String(defs.get_def("skills", String(choice.aim_skill)).label).to_lower()
	var seed_words := String(choice.get("seed_text", "")).strip_edges()
	seed_words = ("Seed %s" % seed_words) if seed_words.is_valid_int() else ("Seed “%s” (%d)" % [seed_words, int(choice.get("seed", 0))])
	var at := String(start.get("label", choice.get("start_place", "")))
	if at.begins_with("The "):
		at = "the " + at.substr(4)
	if not character:
		var vname := World.clean_name(String(choice.village_name))
		var world_words := ("%s. Your village: %s." % [seed_words, vname]) if bool(start.get("unnamed", false)) or start.is_empty() else ("%s. %s, starting at %s." % [seed_words, vname, at])   # 0.97: the place you start in, by its name
		_card("goto", "world", "The world", world_words, func(): show_page(pages.find("world")))
	if game_world != null:   # 1.2.1
		_card("goto", "where", "Where they begin", where_words(), func(): show_page(pages.find("where")))
	_card("goto", "you", World.clean_name(String(choice.name)), "%s." % _cap(String(people.get("one", "someone"))), func(): show_page(pages.find("you")))
	var cut_words := ""
	for c in TileArt.PLAYER_CUTS:
		if c[0] == choice.cut:
			cut_words = String(c[3])
	var shade_words := ""
	for s in _shades():
		if s[0] == choice.shade:
			shade_words = String(s[1]).to_lower()
	var eye_words := ""
	for e in TileArt.PLAYER_EYES:
		if e[0] == String(choice.get("eyes", "")):
			eye_words = ", %s eyes" % String(e[1]).to_lower()
	_card("goto", "look", "How you look", "%s hair %s%s; a %s shirt." % [_cap(shade_words), cut_words, eye_words, colour_words(Color(String(choice.tunic)))], func(): show_page(pages.find("look")))
	if pages.has("nature"):
		_card("goto", "nature", "What you're like", ("%s, for life." % _cap(Words.and_list(choice.traits.map(func(t): return String(Traits.def_of(defs, t).label).to_lower())))) if not choice.traits.is_empty() else "It will show in what you do.", func(): show_page(pages.find("nature")))
	_card("goto", "aim", "Living for", aim, func(): show_page(pages.find("aim")))
	if pages.has("god"):
		_card("goto", "god", "Faith", Gods.label(defs, String(choice.get("god", ""))) if String(choice.get("god", "")) != "" else "No god", func(): show_page(pages.find("god")))
	if character:
		_note("Next, where they begin: a village of this land, or a new land.")
	else:
		_note("Begin founds the world and saves it. It is yours for good: one world, forever.")


# --- builders --------------------------------------------------------------------------------

func _heading(text: String) -> void:
	_body.add_child(UI.label(text.to_upper(), 12, Palette.HEARTH))


func _note(text: String) -> void:
	_body.add_child(UI.label(text, 14, Palette.MUTED))


func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 6)
	f.add_theme_constant_override("v_separation", 6)
	_body.add_child(f)
	return f


## A text field: big, parchment, the keyboard up while it has focus and down on Done.
func _field(key: String, text: String, most: int, changed: Callable) -> LineEdit:
	var f := LineEdit.new()
	f.text = text
	f.max_length = most
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f.custom_minimum_size = Vector2(0, 52)
	f.add_theme_font_size_override("font_size", UI.px(18))
	f.select_all_on_focus = true
	var sb := UI.frame(Palette.PANEL)
	sb.set_content_margin_all(8)
	sb.shadow_size = 0
	var focus := sb.duplicate()
	focus.border_color = Palette.HEARTH
	for st in ["normal", "read_only"]:
		f.add_theme_stylebox_override(st, sb)
	f.add_theme_stylebox_override("focus", focus)
	f.add_theme_color_override("font_color", Palette.TEXT)
	f.add_theme_color_override("caret_color", Palette.HEARTH)
	f.text_changed.connect(changed)
	f.text_submitted.connect(func(_t): _hide_keyboard())
	f.focus_entered.connect(func(): _kb_lift = -1.0)
	f.focus_exited.connect(func(): _keyboard_down())
	fields[key] = f
	return f


## A choice as a card: its name and a line on what it means; tapped (not dragged) chooses it.
func _card(group: String, value: String, heading: String, text: String, act: Callable, chips := [], pic: Texture2D = null) -> void:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.custom_minimum_size = Vector2(0, 56)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	var h := UI.label(heading, 18, Palette.TEXT)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if pic != null:   # 1.5 (purpose_icons): a picture before the heading
		var top := HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_theme_constant_override("separation", 8)
		var tr := TextureRect.new()
		tr.texture = pic
		tr.custom_minimum_size = Vector2(28, 28)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(tr)
		top.add_child(h)
		box.add_child(top)
	else:
		box.add_child(h)
	if not chips.is_empty():   # 0.70: a village's numbers, as the rows' chips
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 12)
		for c in chips:
			var ch := Rows.chip(c)
			ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(ch)
		box.add_child(row)
	if text != "":
		var l := UI.label(text, 14, Palette.MUTED)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l)
	p.add_child(box)
	_tappable(p, act)
	_choices[group + ":" + value] = act
	_cards[group + ":" + value] = p
	(_card_parent if _card_parent != null else _body).add_child(p)


## A swatch of colour, 48 square.
func _swatch(group: String, value: String, colour: Color, act: Callable) -> Control:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	p.custom_minimum_size = Vector2(48, 48)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.set_meta("fill", colour)
	_tappable(p, act)
	_choices[group + ":" + value] = act
	_cards[group + ":" + value] = p
	return p


## A little figure to choose by (a hair cut, a shade, a skin), redrawn as the rest changes.
const LABEL_H := 36   # 1.2.1: room for two lines of a picture's words

func _picture(group: String, value: String, words: String, draw: Callable, act: Callable) -> Control:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	p.custom_minimum_size = Vector2(64, 64 + (LABEL_H if words != "" else 0))
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.set_meta("fill", Palette.PANEL_HI)
	var tr := TextureRect.new()
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.position = Vector2(8, 6)
	tr.size = Vector2(48, 48)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = draw.call()
	tr.set_meta("draw", draw)
	tr.add_to_group("nw_picture")
	p.add_child(tr)
	if words != "":
		# 1.2.1 (hair_label_fits; the designer: "\"Dark brown\" text in hair colour picker runs off the
		# edge of the cell"): the words wrap onto a second line inside the cell, never past its edge
		var l := UI.label(words, 11, Palette.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		l.position = Vector2(0, 56)
		l.size = Vector2(64, LABEL_H)
		l.custom_minimum_size = Vector2(64, 0)
		l.clip_text = true
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(l)
	_tappable(p, act)
	_choices[group + ":" + value] = act
	_cards[group + ":" + value] = p
	return p


## The figure as the map will draw it, big, with the name beneath.
func _figure_row() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var frame := PanelContainer.new()
	var sb := UI.frame(Palette.PANEL_HI)
	sb.shadow_size = 0
	sb.set_content_margin_all(6)
	frame.add_theme_stylebox_override("panel", sb)
	_preview = TextureRect.new()
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.custom_minimum_size = Vector2(16, 16) * PREVIEW_SCALE
	frame.add_child(_preview)
	row.add_child(frame)
	_body.add_child(row)
	_redraw_figure()


func _figure(over := {}) -> Texture2D:
	var lk := look(int(over.skin) if over.has("skin") else SKIN_CHOSEN)
	for k in over:
		if k != "skin":
			lk[k] = over[k]
	return TileArt.player(_people_def(), lk)


func _redraw_figure() -> void:
	if _preview != null:
		_preview.texture = _figure()


func _redraw_pictures() -> void:
	if not is_inside_tree():
		return
	for tr in get_tree().get_nodes_in_group("nw_picture"):
		if is_ancestor_of(tr):
			tr.texture = (tr.get_meta("draw") as Callable).call()


## Hair shades: a people's own hair colours where it has them (the sprite tints to them), else
## the folk sheet's.
func _shades() -> Array:
	var hairs: Array = _people_def().get("hair", [])
	if hairs.is_empty():
		return TileArt.PLAYER_SHADES
	var out := []
	var seen := {}
	for i in hairs.size():
		var w := _cap(colour_words(Color(String(hairs[i]))))
		seen[w] = int(seen.get(w, 0)) + 1
		out.append([String(hairs[i]), w if int(seen[w]) == 1 else "%s %d" % [w, int(seen[w])], null])
	return out


## A colour in a word or two (a people's hair, a shirt), for the labels and the summary.
static func colour_words(c: Color) -> String:
	var h := c.h * 360.0
	if c.s < 0.18:
		return "white" if c.v > 0.9 else ("silver" if c.v > 0.75 else ("grey" if c.v > 0.45 else ("dark grey" if c.v > 0.27 else "black")))
	if c.v < 0.25:
		return "black"
	if h < 12.0 or h >= 345.0:
		return "dark red" if c.v < 0.5 else "red"
	if h < 45.0:
		if c.v < 0.42:
			return "dark brown"
		if c.s > 0.7 and c.v < 0.6:
			return "auburn"
		if c.s > 0.7:
			return "copper"
		return "light brown" if c.v > 0.65 else "brown"
	if h < 70.0:
		return "fair" if c.v > 0.8 and c.s < 0.45 else ("olive" if c.v < 0.55 else "ochre")
	if h < 165.0:
		return "dark green" if c.v < 0.45 else "green"
	if h < 200.0:
		return "dark teal" if c.v < 0.45 else "teal"
	if h < 260.0:
		return "dark blue" if c.v < 0.45 else "blue"
	if h < 300.0:
		return "purple"
	return "plum" if c.v < 0.55 else "rose"


func _shade_ok() -> bool:
	for s in _shades():
		if s[0] == choice.shade:
			return true
	return false


## The skill the character starts best at (the start's skills and their people's), for a
## craft to master.
func _best_skill() -> String:
	var lv := {}
	for sk in defs.config.start.skills:
		lv[String(sk)] = float(defs.config.start.skills[sk])
	for sk in _people_def().get("skills", {}):
		lv[String(sk)] = float(lv.get(String(sk), 0.0)) + float(_people_def().skills[sk])
	var keys := lv.keys()
	keys.sort()
	var best := ""
	for k in keys:
		if not Purpose093.is_craft(String(k)):
			continue   # (0.93: fighting is the fighter's road)
		if best == "" or float(lv[k]) > float(lv[best]):
			best = k
	return best


func _tappable(c: Control, act: Callable) -> void:
	c.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				c.set_meta("down_at", ev.global_position)
			elif c.has_meta("down_at") and (c.get_meta("down_at") as Vector2).distance_to(ev.global_position) <= TAP_SLOP:
				c.remove_meta("down_at")
				if _busy:
					return   # 0.99: the land being made: a tap is let go by
				_hide_keyboard()
				act.call())
	c.draw.connect(func(): _paint_card(c))


## Chosen things stand out: ember border, a shade darker.
func _paint_card(c: Control) -> void:
	if c is PanelContainer:
		return
	var on: bool = c.get_meta("on", false)
	c.draw_rect(Rect2(Vector2.ZERO, c.size), c.get_meta("fill", Palette.PANEL_HI))
	c.draw_rect(Rect2(Vector2.ONE, c.size - Vector2(2, 2)), Palette.HEARTH if on else Palette.BUTTON_BORDER, false, 4.0 if on else 2.0)


func _marks() -> void:
	var now := {"start": choice.get("start_place", ""), "people": choice.people, "tunic": choice.tunic, "cut": choice.cut,
		"shade": choice.shade, "skin": str(choice.skin), "eyes": choice.get("eyes", ""), "aim": choice.aim, "skill": choice.aim_skill, "god": choice.get("god", "")}
	for key in _cards:
		var group := String(key).get_slice(":", 0)
		var on: bool = now.has(group) and String(now[group]) == String(key).substr(group.length() + 1)
		if group == "trait":   # 1.6: up to two at once
			on = String(key).substr(group.length() + 1) in choice.get("traits", [])
		var c: Control = _cards[key]
		if c is Button:
			c.set_pressed_no_signal(on)
		elif c is PanelContainer:
			var sb := UI.frame(Palette.PANEL_HI if on else Palette.PANEL)
			sb.shadow_size = 0
			sb.set_content_margin_all(10)
			if on:
				sb.border_color = Palette.HEARTH
				sb.set_border_width_all(4)
			c.add_theme_stylebox_override("panel", sb)
		else:
			c.set_meta("on", on)
			c.queue_redraw()


## What is chosen on this page ("people:elf", "do:new_seed"...), as a tap would (tools).
func tap(key: String) -> bool:
	if not _choices.has(key):
		return false
	(_choices[key] as Callable).call()
	return true


func _begin() -> void:
	if character:   # (nothing to found: the choice goes back to main)
		_hide_keyboard()
		begun.emit(opts())
		return
	founding = true
	_nav()
	_back.disabled = true
	# 0.51.1 (playtest: "unsure if progress or hung"): the dots count and a bar sweeps along the
	# button the whole time (the world is founded on a worker thread: see main.gd).
	_sweep_on()
	set_stage("Founding the world")
	await get_tree().process_frame   # the words are drawn before the work starts
	await get_tree().process_frame
	while _cards_task >= 0 and not WorkerThreadPool.is_task_completed(_cards_task):   # 0.70: one founding at a time
		await get_tree().process_frame
	wait_cards()
	begun.emit(opts())


## 0.99 (npe_gen_progress; the designer: "need an animated progress indicator while villages are being
## generated so the player doesn't start clicking"): while the chosen land and its villages are being made
## (on workers: `_map_step`), the world page's Next reads "Settling the land" with its dots counting and
## the founding's bar sweeping along it (as Begin's), and its buttons are held: Next, New seed, Back or
## Cancel, the world grid, and the village cards (a tap on one is let go by). The seed can still be typed.
## What is made is untouched: the same seed, the same world.
const BUSY_WORDS := "Settling the land"
var _busy := false
var _new_seed: Button = null

func busy() -> bool:
	return not character and not founding and pages[page] == "world" and not (map_ready() and _cards_seed == _mseed())


func _show_busy(on: bool) -> void:
	_busy = on
	if on:
		_sweep_on()
	elif not founding and _sweep != null:
		_sweep.queue_free()
		_sweep = null
	_hold_buttons()
	_nav()


## The page's own buttons held while busy (again whenever the page or the grid is drawn anew).
func _hold_buttons() -> void:
	if is_instance_valid(_new_seed):
		_new_seed.disabled = _busy
	if is_instance_valid(world_pick):
		world_pick.mouse_filter = Control.MOUSE_FILTER_IGNORE if _busy else Control.MOUSE_FILTER_STOP
	_back.disabled = _busy or founding


func _sweep_on() -> void:
	if _sweep != null:
		return
	_sweep = ColorRect.new()
	_sweep.color = Palette.HEARTH
	_sweep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next.add_child(_sweep)


## 0.51.1: what the founding is doing now ("Drawing the map"), shown on the Begin button.
func set_stage(text: String) -> void:
	_stage = text
	_anim_step(0.0)


func _anim_step(delta: float) -> void:
	if not (founding or _busy) or _next == null:
		return
	_anim += delta
	_next.text = (_stage if founding else BUSY_WORDS) + ".".repeat(int(_anim * 3.0) % 4)
	if _sweep != null:
		var w := _next.size.x
		var bw := maxf(24.0, w * 0.25)
		var t := fmod(_anim * 0.8, 1.0)   # once along every 1.25 s
		_sweep.position = Vector2(-bw + t * (w + bw), _next.size.y - 6.0)
		_sweep.size = Vector2(bw, 4.0)
		_next.clip_contents = true


# --- the keyboard ----------------------------------------------------------------------------

static func _keyboard() -> bool:
	return DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD)


static func _keyboard_down() -> void:
	if _keyboard():
		DisplayServer.virtual_keyboard_hide()


func _hide_keyboard() -> void:
	var f: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if f is LineEdit and is_ancestor_of(f):
		f.release_focus()
	_keyboard_down()


## A tap anywhere but the field being typed in puts the keyboard away.
func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventMouseButton and event.pressed):
		return
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit and is_ancestor_of(f) and not f.get_global_rect().has_point(event.position):
		f.release_focus()
		_keyboard_down()


## With the keyboard up, the page and its buttons sit above it, the field in view.
func _process(_delta: float) -> void:
	_map_step(_delta)
	if busy() != _busy:
		_show_busy(not _busy)
	_anim_step(_delta)
	var lift: float = Keyboard.height(get_viewport()) if Keyboard.typing_in(self) != null else 0.0   # 0.64: one reading for every screen (tools can fake it)
	if lift == _kb_lift:
		return
	_kb_lift = lift
	_margin.add_theme_constant_override("margin_bottom", int(12 + (lift if lift > 0.0 else _base_insets.y)))
	var f := get_viewport().gui_get_focus_owner()
	if lift > 0.0 and f is LineEdit and _scroll.is_ancestor_of(f):
		_scroll.ensure_control_visible.call_deferred(f)


static func _and(names: Array) -> String:
	if names.size() <= 1:
		return "".join(names)
	return Words.and_list(names)


static func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1) if s != "" else s
