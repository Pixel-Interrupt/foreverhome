extends Node2D
const Prof := preload("res://sim/core/prof.gd")
const Features := preload("res://sim/core/features.gd")   # 0.79 (costs079): tools only
## The world on screen: terrain, structures, the character, their route, day and night;
## the other people and the animals (slice 3), each with a name: red for a hostile, green
## for an ally in a fight; a hit flashes the sprite. Tap a tile to choose where to go
## (emits `tapped`); drag to look around. The camera follows the character again as soon
## as time runs.

signal tapped(tile: Vector2i)
signal inspected(tile: Vector2i)   # a long press (0.12): look at a tile from afar

const TileArt := preload("res://view/tile_art.gd")
const Pictures := preload("res://view/pictures.gd")
const DoingWords := preload("res://view/doing_words.gd")   # 0.72: one rule for a label's doing word
const Clock := preload("res://sim/core/clock.gd")
const Fire := preload("res://sim/systems/fire.gd")   # 1.5
const Light := preload("res://sim/systems/light.gd")
const Carts := preload("res://sim/systems/carts.gd")   # 0.65: the household's handcart (the walk-and-talk)
const Movement := preload("res://sim/systems/movement.gd")
const Palette := preload("res://view/palette.gd")
const Pets := preload("res://sim/systems/pets.gd")   # 0.99: a kept pet's name in blue
const ScreenSettings := preload("res://view/screen_settings.gd")   # 0.91: the player's name in green
const UI := preload("res://view/ui_theme.gd")
const MapFx := preload("res://view/map_fx.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Orchard := preload("res://sim/systems/orchard.gd")
const Hollow := preload("res://sim/systems/hollow.gd")   # 0.86: the land's grey and dimmer light round the player
const Livestock := preload("res://sim/systems/livestock.gd")   # 0.45: joined pens
const Entity := preload("res://sim/state/entity.gd")
const Pens := preload("res://sim/systems/pens.gd")   # 1.5 (pasture_marker)
const Places := preload("res://sim/systems/places.gd")   # 0.40: "Heading home"
const Graves := preload("res://sim/systems/graves.gd")   # 0.96: the burial grounds' reserved tiles
const Bridges := preload("res://sim/systems/bridges.gd")   # 0.44
const Wear := preload("res://sim/systems/wear.gd")   # 0.47: a worn building looks it
const Flags := preload("res://sim/systems/flags.gd")   # 0.67: the player's flags, with their notes
const FlagMarks := preload("res://view/flag_marks.gd")
const Borders := preload("res://view/borders.gd")   # 0.72: every village's ground, each in its own colour
const Dress := preload("res://view/dress.gd")       # 0.73: what people have on and in hand, drawn on them
const GearArt := preload("res://view/gear_art.gd")
const Oxcarts := preload("res://sim/systems/oxcarts.gd")   # 1.5
const Rafts := preload("res://sim/systems/rafts.gd")   # 0.82: the longship three tiles long
const Children := preload("res://sim/systems/children.gd")   # 0.84: children at home, drawn small
const GoneWild := preload("res://sim/systems/gone_wild.gd")   # 1.6: what has come up by itself
const Imprint := preload("res://sim/systems/imprint.gd")   # 1.6: turf, soot, and worn stone
const Paths := preload("res://sim/systems/paths.gd")   # 1.6
const Explore := preload("res://sim/systems/explore.gd")
const Maps := preload("res://sim/systems/maps.gd")   # 0.95: the cairns' glow   # 0.92.1: the explored map is what the screen shows

const T := TileArt.TILE
const ZOOMS := [2.0, 1.0]   # 0.51.1 (playtest): normal and faraway; the closest (3.0) was never useful
const DRAG_START := 12.0   # how far a finger moves before a tap becomes a drag
const FLASH_MS := 280      # how long a hit tints the sprite
const NAME_PLAIN := Palette.ON_MAP
const FLASH_TINT := Color(1.0, 0.35, 0.35)
const DEAD_TINT := Color(0.4, 0.4, 0.4, 0.6)
## 0.96 (playtest: wolves "seem not to leave corpses"): a carcass lay at DEAD_TINT, 40% bright and
## see-through, and a grey wolf so dimmed on snow at night (when wolves come) all but vanished,
## though the sim keeps it 17 to 19 hours. A carcass is drawn near full strength, lying on its side.
const CARCASS_TINT := Color(0.85, 0.78, 0.76, 0.95)
# How strong firelight is at full night. The night shade plus this is what a lit tile is
# multiplied by, so about 0.8 brings the ground by a fire back to its daylight colours,
# warm; the sheets' tiles are bright, and at the old 1.4 everything near a fire burned out to white.
const FIRE_ENERGY := 0.8
const OVERLAP_DIM := 0.8   # 0.46: how much each overlapping lit fire dims a light (by the share of their reach that overlaps)
const CARRIED_ENERGY := 0.8

var world
var defs
var following := true
var zoom_index := 0
var view_shift := 0.0        # screen px the character sits above the screen's centre: the combat
                             # bar's height while it's up, so the bar hides nothing the character faces

var _terrain: Node2D          # 0.55: the terrain, a TileMapLayer a CHUNK square painted near the view (`paint_more`)
var _beyond: Node2D           # 0.69.1: black past the land's edge, under everything
var _tile_set: TileSet        # the atlas every chunk draws from (dressed for the season: `TileArt.dress`)
var _chunks := {}             # chunk (Vector2i) -> its TileMapLayer
var _built: Node2D            # structures and plans, redrawn when they change
var _lights: Array = []       # [structure, PointLight2D]: the glow of lit fires at night
var _fx: MapFx
var _pc_light: PointLight2D   # the player's carried light (systems/light.gd)
var _built_sig: Array = []   # 0.79: the signature as a list (see _built_signature)
var _sig_key := []
var _pc: Sprite2D
var _people := {}            # entity id -> Sprite2D (with a name label): every person and animal but the player character
## 0.73 (view/dress.gd): each person's dress as drawn: id -> [Dress.sig, dress key, glows ([anchor, colour]
## of each enchanted piece, for map_fx), the game time the soonest of those workings runs out (0: none)]. Looked at every DRESS_EVERY frames each (by id, so a few a
## frame), and as they come into sight; a new figure made only when the dress itself changed, at
## most DRESS_USEC of making a frame, one at least (the rest wait a frame: `_dress_due`).
var _dress := {}
var _dress_due := {}
var _dress_until := 0      # (this frame's making ends at this tick, µs; 0: nothing made yet)
var dress_changes := 0       # sprites given a new dress (the screen check counts them)
static var gear_shown := true   # (a bench's switch: false draws everyone bare, as before 0.73)
const DRESS_EVERY := 8
const DRESS_EVERY_PC := 3
const DRESS_USEC := 3000   # (a figure is ~1-3 ms on the dev PC, about 2.5x that on the phone)
const NO_GLOWS := []
var _labels := {}            # entity id -> its name Label
var _last_doing := {}        # entity id -> what they were last seen doing (intent floaters, 0.11)
var _next_z := {}             # entity id -> ticks msec of their next sleeping "z"
var _float_last := {}        # entity id -> [ticks msec, count]: floaters over one head stack up
const FLOAT_SECONDS := 1.8
const FLOAT_RISE := 14.0
var _label_colour := {}      # entity id -> the colour the label has now
var _flash_until := {}       # entity id -> ticks msec: a hit tints the sprite until then
var _route: Line2D
var _goal: Sprite2D
var _camera: Camera2D
var _shade: CanvasModulate
var _press_at := Vector2.ZERO
var _pressed := false
var _press_ms := 0
const LONG_MS := 450


func setup(p_world, p_defs) -> void:
	world = p_world
	defs = p_defs
	ScreenSettings.is_pc_green()   # 0.91: read once from the settings file (name_colour reads the bool)
	_beyond = Node2D.new()   # 0.69.1: black past the land's edge (the camera no longer stops at it)
	_beyond.draw.connect(_draw_beyond)
	add_child(_beyond)
	_terrain = Node2D.new()
	add_child(_terrain)
	_first_paint()   # 0.42: the ground near the player now; 0.55: and only ever near the view (paint_more)

	_spent = Node2D.new()  # 0.16: worked-out ground near the player, drawn over the terrain
	_spent.draw.connect(_draw_spent_timed)
	add_child(_spent)

	_paths = Node2D.new()  # 0.53: paths laid and worn near the player, over the ground and under the buildings
	_paths.draw.connect(func(): _paths_whole = true)   # (1.7.2: asked to draw again, as the checks do: every patch of it)
	add_child(_paths)
	_soot = Node2D.new()
	_soot.draw.connect(_draw_soot)
	add_child(_soot)

	_home_line = Node2D.new()   # 0.72: the villages' grounds, a faint line round each and its name, over the ground and under the buildings
	_home_line.draw.connect(_draw_home_line_timed)
	add_child(_home_line)
	_refresh_home_line()

	_grounds = Node2D.new()   # 0.96: the burial grounds' reserved tiles, over the ground and under the buildings
	_grounds.draw.connect(_draw_grounds)
	add_child(_grounds)
	_refresh_grounds()

	_built = Node2D.new()
	add_child(_built)
	draw_built()

	_area_names = Node2D.new()   # 0.83.3: the grounds' and borders' names, over what is built (a palisade drew over them)
	_area_names.draw.connect(_draw_area_names)
	add_child(_area_names)

	_flags = Node2D.new()   # 0.67: the player's flags, a pennant and its note each, over the land and its people
	_flags.z_index = NAME_Z
	_flags.material = _unshaded()   # (read at night, as the names are)
	_flags.draw.connect(_draw_flags_timed)
	add_child(_flags)
	_pasture = Node2D.new()   # 1.5 (pasture_marker): each pen's pasture, used and given, over its animals
	_pasture.z_index = NAME_Z
	_pasture.material = _unshaded()   # (read at night, as the names are)
	_pasture.draw.connect(_draw_pasture)
	add_child(_pasture)
	_arrows = Node2D.new()   # the asked flags out of sight: an arrow at the screen's edge toward each
	_arrows.z_index = NAME_Z
	_arrows.material = _unshaded()
	_arrows.draw.connect(_draw_arrows)
	add_child(_arrows)
	refresh_flags()

	_route = Line2D.new()
	_route.width = 2.0
	_route.default_color = Color(Palette.HEARTH, 0.75)
	_route.joint_mode = Line2D.LINE_JOINT_ROUND
	add_child(_route)
	_goal = Sprite2D.new()
	_goal.texture = TileArt.ring(Palette.HEARTH)
	add_child(_goal)

	_hulls = Node2D.new()   # 0.82: ridden longships, over the land and what is built, under every person
	add_child(_hulls)
	_people_root = Node2D.new()
	add_child(_people_root)
	_zs = Node2D.new()   # 0.79.3: every sleeper's z, drawn by one item (_draw_zs)
	_zs.z_index = 5
	_zs.material = _unshaded()
	_zs.draw.connect(_draw_zs)
	_people_root.add_child(_zs)
	_pen_fronts = Node2D.new()   # 1.7 (pen_front_over)
	_people_root.add_child(_pen_fronts)
	_carts = Node2D.new()   # 1.7 (cart_before_fence)
	_pen_fronts.add_child(_carts)
	if _built_drawn != null:
		_take_fronts(_built_drawn)   # (what is built was drawn above, before there were people to order)
	_sync_people()
	_pc = Sprite2D.new()
	_pc.texture = Pictures.figure(world, defs, world.pc_entity())   # the peoples: drawn as one of their own; 0.51: in the look chosen for them
	_pc_light = PointLight2D.new()  # 0.12: a torch, a lantern or a glimmer, at night
	_pc_light.texture = _light_texture()
	_pc_light.color = Color(1.0, 0.8, 0.55)
	_pc_light.enabled = false
	_pc.add_child(_pc_light)
	_pc.offset = Vector2(0, -3)
	add_child(_pc)
	_pc_label = _name_label(world.pc_entity().name)   # 0.59: shown only while someone stands on the player
	_pc_label.visible = false
	_pc.add_child(_pc_label)
	_centre_name(_pc_label)
	_pc_front = Sprite2D.new()   # 1.7 (pen_front_over): the front of the pen the player stands in, over them
	_pc_front.centered = false
	_pc_front.region_enabled = true
	_pc_front.visible = false
	add_child(_pc_front)
	_after_people()


var _people_root: Node2D


const YOUNG_SCALE := 0.65   # 0.38 playtest: the size a young animal is drawn at
## 0.84 (sim/systems/children.gd): a child is drawn small by stage (baby, child, youth; a child who
## died lies at their size: `ai.young`). A baby lies at home; a child or youth steps as animals do.
const CHILD_SCALES := [0.45, 0.62, 0.8]


## One sprite per person other than the player character, and per animal; kept in step
## as people come (a passer-by) and go, and animals appear and are cleared away.
func _sync_people() -> void:
	for id in _people.keys():
		if not world.entities.has(id) or not _drawn(world.entities[id]):
			_people[id].queue_free()
			_people.erase(id)
			_labels.erase(id)
			_shown_names = _shown_names.filter(func(n): return n[0] != id)   # (1.7: their name went with them: looked at again before the next layout, it was a freed label)
			_label_colour.erase(id)
			_flash_until.erase(id)
			_label_on.erase(id)
			_label_row.erase(id)
			_label_more.erase(id)
			_faded.erase(id)
			_dress.erase(id)
			_dress_due.erase(id)
	for id in world.entity_ids():
		var e = world.entities[id]
		if not _drawn(e) or id == world.pc or _people.has(id):
			continue
		var spr := Sprite2D.new()
		spr.texture = Pictures.figure(world, defs, e)   # 0.45: one look for the map and the sheets (a villager's by their id)
		spr.offset = Vector2(0, -3)
		var name := _name_label(_base_name(e))
		_labels[id] = name
		_label_colour[id] = NAME_PLAIN
		_label_on[id] = _shows_name(e)  # a penful of "Hen Hen Hen" is noise: hold one to see what it is
		name.visible = _label_on[id]
		spr.add_child(name)
		_centre_name(name)
		if guard_marks.has(id):
			_guard_badge(id)
		spr.visible = shown_on_map(e)
		_people_root.add_child(spr)
		_people[id] = spr
	_sprite_list = []   # 0.47: [id, sprite, shown] in the order of _people, for refresh's loop (0.79: and whether it is an animal)
	for id in _people:
		_sprite_list.append([id, _people[id], _people[id].visible, world.entities[id].kind == "animal", NOWHERE, -1])   # (1.7: and the tile and fronts it was last set in order for, `_pen_order`)


func _after_people() -> void:

	# 0.69.1 (playtest: "he can walk under the top/bottom menus and lose sight of himself. Keep the
	# character centred always; past the map edge, show black tiles. This also lets him see the map's
	# top and bottom rows"): no limits at the land's edge, so the view never stops short of the
	# character; what lies past the edge is drawn black (`_draw_beyond`), and `view_shift` (main)
	# keeps them in the middle of the map between the top bar and the buttons.
	_camera = Camera2D.new()
	_camera.position_smoothing_enabled = true
	_camera.position_smoothing_speed = 10.0
	_camera.zoom = Vector2.ONE * ZOOMS[zoom_index]
	add_child(_camera)
	_fx = MapFx.new()  # 0.16: glints on water, smoke and embers (over what's built, under the people)
	add_child(_fx)
	move_child(_fx, _built.get_index() + 1)
	move_child(_area_names, _fx.get_index() + 1)   # 0.83.3: the names over the smoke and the crows too, under the people
	_fx.setup(world, defs, _camera)
	_fx.view = self
	_shade = CanvasModulate.new()
	add_child(_shade)
	_lightmap_setup()   # 0.79.3
	refresh()
	_camera.reset_smoothing()


## Structures (fires drawn lit or out) and plans (faint): redrawn when any of that changes.
## 0.55 (a 4x map: ~350 structures, every one a sprite, all made again whenever any changed):
## only those within BUILT_AHEAD of the view (`_built_rect`), made again when the view nears
## its edge (BUILT_SLACK) or something there changes; in the order they had among all of them.
## A lit fire's light is dimmed by the lit fires it overlaps (`_overlap_share`), so the fires
## SHARE_REACH beyond are listed too (`_share_lights`), without a node.
const BUILT_AHEAD := 28
const BUILT_SLACK := 12
const SHARE_REACH := 22   # tiles: past two of the widest lights' reach (2 x 163 px before 0.61; a lamp's 125 px now)
var _built_rect := Rect2i()
var _share_lights: Array = []   # [structure, position, texture scale, PointLight2D or null]: every light that may dim a drawn one
var _light_at: Array = []       # for each of _lights, its place in _share_lights

func draw_built() -> void:
	_prep_drop()   # 0.79: a redraw made now: one being prepared is stale
	var st := _built_begin(_built, _view_tiles().grow(BUILT_AHEAD))
	for c in _built.get_children():
		c.queue_free()
	_built_part(st, 1 << 30)
	_built_take(st)


## 0.79 (speed; the phone walking through the village: a frame of 28-33 ms every few seconds, the
## whole redraw of what is built, ~1,600 nodes there, 52 ms of the dev PC's processor): the redraw a
## walk is heading for is made ahead, a slice a frame (PREP_NODES), into a hidden twin of `_built`,
## from PREP_AHEAD tiles before the view would reach BUILT_SLACK of the drawn rect's edge; done, it
## is shown in the old one's place, which is let go a slice a frame. It is what draw_built makes
## for that rect: the same nodes from the same code (`_built_part`), taken in only if what it drew
## is what the world has when it is done (each structure's and plan's signature bits kept as it was
## drawn, against the signature then) and nothing was built, planned or taken down, the season and
## the world the same, meanwhile; else it is dropped, and the view reaching the edge redraws it
## whole there and then, as before. Off the screen's edge by BUILT_AHEAD less the tiles walked
## while it was made: the same picture. (A signature at its start, as first built, cost a frame
## of its own: ~500 structures looked at.)
const PREP_AHEAD := 8
const PREP_NODES := 80    # nodes made a frame (a structure passed over is an eighth of one; ~20 frames for the village)
const FREE_NODES := 200   # old nodes let go a frame
var _prep = null          # the build being prepared (_built_begin's state), or null
var _old_built: Array = []   # hidden containers whose nodes are let go a slice a frame


## A redraw's state: the rect, its lights' lists and where it has got to.
func _built_begin(into: Node2D, rect: Rect2i) -> Dictionary:
	return {"node": into, "rect": rect, "share": rect.grow(SHARE_REACH), "i": 0, "tall": [], "lights": [], "share_lights": [],
			"light_at": [], "winter": Clock.season(world.time, defs.config.calendar) == "winter", "plans_done": false,
			"drawn": [[], [], [], []], "near": [], "gen": [world.structures_gen, world.structures.size()],
			"sprite_of": {}, "bits_of": {}, "plan_ids": [], "plan_sprites": []}   # (0.79: what a change can be drawn into: `_built_patch`)   # (the signature's four sections, each structure's as it was drawn; the structures it looked at)


## The redraw's next `budget` nodes (structures in world.structures' order, a lit one's light after
## it; then the tall ones to the top and the plans): true once it is done. What draw_built did,
## a part at a time.
func _built_part(st: Dictionary, budget: int) -> bool:
	var into: Node2D = st.node
	var rect: Rect2i = st.rect
	var share_rect: Rect2i = st.share
	var made := 0
	var looked := 0   # (a structure passed over is an eighth of a node's work)
	var drawn: Array = st.drawn
	while int(st.i) < world.structures.size():
		if made * 8 + looked >= budget * 8:
			return false
		var s: Dictionary = world.structures[int(st.i)]
		st.i = int(st.i) + 1
		looked += 1
		var d: Dictionary = defs.get_def("structures", s.type)
		var sr := _structure_rect(s, d)
		if not sr.intersects(share_rect):
			continue
		st.near.append(s)
		var b0 := _sig_of(s)
		var b1 := _sig_loose(s)
		var b2 := _sig_crop(s)
		drawn[0].append_array(b0)
		drawn[1].append_array(b1)
		drawn[2].append_array(b2)
		st.bits_of[s.id] = [b0, b1, b2]
		if not sr.intersects(rect):
			if d.has("burns"):   # out of sight, but its light may dim one in sight
				var lp := _light_place(s, d)
				st.share_lights.append([s, lp[0], lp[1], null])
			continue
		var spr := Sprite2D.new()
		_dress_built(spr, s, d, st.winter)
		st.sprite_of[s.id] = spr
		into.add_child(spr)
		made += 1
		if TileArt.rise(d) > 0 or _long_hull(s, d):   # 0.40: drawn over whatever stands just north of it, which is behind it; 0.82: a longship's bow and stern over anything
			st.tall.append([sr.end.y, st.tall.size(), spr, 0, sr if d.has("cover") else null, true])   # (1.1: with its foot's row, for the order below; 1.5: and a wall's rect, `_over_walls`)
			if d.has("caps"):
				st.tall[-1][3] = 1
			elif d.has("gate") and _gate_ns(Vector2i(s.pos[0], s.pos[1])):   # (1.5, gate_side_on: in its turn along the wall, as a post is)
				st.tall[-1][3] = 1
				st.tall[-1][4] = sr
		# (0.57's fill bar under every store: 0.58, playtest: "visually unappealing on the main map":
		# it is on the store's sheet now, main._fill_bar_row)
		if d.has("burns"):  # firelight: a soft warm circle, brighter the darker it gets
			var light := PointLight2D.new()
			light.texture = _light_texture()
			light.color = Color(1.0, 0.72, 0.4)
			# 0.37 (playtest: "the only reason I have a campfire is because the huts don't create
			# light"): a dwelling's lit hearth spills out of its door (0.61: close round it).
			var lp := _light_place(s, d)
			light.texture_scale = lp[1]
			light.position = lp[0]
			light.energy = 0.0
			if bool(d.get("lamp", false)) and d.has("light_scale") and not bool(d.burns.get("magic", false)):   # 0.88: a standing lantern's glow, softer (`LAMP_DIM`); 0.99 (playtest: "my sung glow lantern is shining but doesn't appear to be giving off any light"): a glow-lantern's is not: its wide reach overlaps every torch about, which shares it out already (to a third of a torch's)
				light.set_meta("dim", LAMP_DIM)
			into.add_child(light)
			made += 1
			st.light_at.append(st.share_lights.size())
			st.share_lights.append([s, lp[0], lp[1], light])
			st.lights.append([s, light])
	if made * 8 + looked >= budget * 8 and not bool(st.plans_done):
		return false   # (the tall ones and the plans: the next slice)
	for pl in world.plans:
		var pd: Dictionary = defs.get_def("structures", pl.type)
		var pr := _structure_rect(pl, pd)
		if pr.intersects(share_rect):
			drawn[3].append_array(_sig_plan(pl))
			st.plan_ids.append(pl.id)
		if Wear.is_wear_plan(pl):
			continue   # 0.47: a mend or a clearing is worked on what stands: no ghost over it
		if not pr.intersects(rect):
			continue
		var spr := Sprite2D.new()
		_dress_plan(spr, pl, pd)
		st.plan_sprites.append([pl, pd, spr])
		into.add_child(spr)
		if pd.has("caps") or pd.has("gate") and _wall_runs_ns(Vector2i(pl.pos[0], pl.pos[1])):   # 1.5 (wall_end_caps): its ghost stands over the wall too, not hidden behind it
			st.tall.append([pr.end.y, st.tall.size(), spr, 1, pr, false])
	# 0.99 (the designer: "two lit glow lamps, but only one looks lit"): the tall ones go last, after the
	# plans' ghosts too, so a lamp rising into a tile with a planting planned on it stands in front of
	# the faint ghost (it was drawn over the lamp's globe, and the lit lamp looked unlit)
	# 1.1 (towers_before_palisade; the designer: "the watchtowers are drawn behind the palisades
	# somehow, they should be in front"): among the tall ones, the one whose foot is further down is in
	# front, as people are, so a tower standing on a wall's line stands before the wall
	_over_walls(st.tall)
	st.tall.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else (a[3] < b[3] if a[3] != b[3] else a[1] < b[1]))
	for t in st.tall:
		into.move_child(t[2], -1)
	st.plans_done = true
	return true
	# 0.45 (playtest: "a little flag in the ground next to the one I've agreed to help with.
	# Actually put it in the middle, otherwise it'll get confusing with adjacent fields"): the field
	# or plan the player has promised to help with has its flag at its middle until done; since the
	# flags of what the player said yes to (Flags.asked), it is one of those, a pennant with its note.


## 1.5 (wall_end_caps; the designer: "either way render them on top"; walls_back_to_front, 2026-12-30:
## "draw walls and end caps bottom up... so the things furthest from our vision are obscured by things
## that are closer"): walls, gates, and posts are drawn from the far end of the map to the near one, as
## everything tall is (by the row of the foot), so a wall running south from a post covers the post's
## foot. A post in a wall's own line across is drawn after the wall. A post standing on a wall that
## runs away from us goes after that wall, and the stretch of the wall nearer than it is drawn again
## over its foot (`_wall_before`). Only worked out in a redraw with a post in it.
func _over_walls(tall: Array) -> void:
	var posts := tall.filter(func(t): return t[3] == 1)
	if posts.is_empty():
		return
	posts.sort_custom(func(a, b): return a[0] < b[0])
	var walls := tall.filter(func(t): return t[3] == 0 and t[4] != null)
	for i in posts.size():
		var r: Rect2i = posts[i][4]
		var stands := Rect2i(r.position.x, r.end.y - 1, 1, 1)   # (the rects hold the row a tall look rises over: the ground is under it)
		for w in walls:
			var ground: Rect2i = w[4]
			if ground.grow_side(SIDE_TOP, -1).intersects(stands) and int(w[0]) > r.end.y:
				posts[i][0] = int(w[0])
				if posts[i][5]:
					_wall_before(posts[i][2], r, w)
		posts[i][3] = 1 + i   # (after the walls at that foot, and after the post behind it)


## The stretch of the wall `w` (a row of `tall`) nearer than the post on it (`post`, its tile `r`),
## drawn over the post's foot: a child of the post's picture, so it comes straight after it.
func _wall_before(post: Sprite2D, r: Rect2i, w: Array) -> void:
	var wall: Sprite2D = w[2]
	var full: Texture2D = wall.texture
	if full == null:
		return
	var top := (r.end.y - 1 - (w[4] as Rect2i).position.y) * T   # (the wall's next tile down, from the row it rises over: the post's own)
	var rest := Sprite2D.new()
	rest.texture = full
	rest.region_enabled = true
	rest.region_rect = Rect2(0, top, full.get_width(), full.get_height() - top)
	rest.centered = false
	rest.position = wall.position + Vector2(0, top) - post.position
	post.add_child(rest)


## 1.7 (pen_front_over; the designer: "for the front part of the pen it looks like they've escaped... draw
## the front part of the pen first, then the animal... so it looks like the animal is behind the fence?"):
## a pen's front, the bottom row of its own picture as it is drawn (any fence, any season, its gate, its
## wear, and the hurdles left out where pens join), drawn again among the people and beasts: whoever
## stands in a pen comes before it in the order, everyone else after, so it is over those inside and
## under those who pass in front. The back and the sides stay under them all. The fronts are made with
## what is built; the order is looked at only for someone who has changed tile (`_pen_order`), and not
## at all where no pen is near.
##
## 1.7 (cart_before_fence; the designer: "The animals are drawn behind the fence properly but now so is the
## top part of the oxcart"): what stands south of a front and is tall enough to reach up over it has that much of
## it drawn again over the front (`_over_fronts`), and a cart being driven is drawn here, over the fronts and under
## the people, as no cart is ever in a pen.
const NOWHERE := Vector2i(-9999, -9999)
const PEN_FRONT_PC := 13   # the rows of a front drawn over the player: down to their feet, clear of a head before the fence
var _pen_fronts: Node2D
var _pc_front: Sprite2D
var _pc_front_key := []
var _carts: Node2D         # (the last of `_pen_fronts`)
var _pens_drawn := []      # [[the pen, its sprite], ...] of what is built and drawn
var _tall_drawn := []      # the sprites of what else is built whose picture stands up over the tile behind it
var _fronts_sig := []      # what the fronts were made from
var _fronts_gen := 0       # one more each time they are made
var pen_orders := 0        # (for the checks: how often somebody's place in the order was looked at)


## The fronts of the pens drawn in `st` (`_built_take`'s, `_built_patch`'s), made again if any has changed.
func _take_fronts(st: Dictionary, anew := true) -> void:
	if _pen_fronts == null:
		return
	if anew:
		_pens_drawn = []
		_tall_drawn = []
		for s in st.near:
			var drawn = st.sprite_of.get(s.id)
			if drawn == null:
				continue
			if Livestock.is_pen(defs, s):
				_pens_drawn.append([s, drawn])
			elif drawn.texture != null and drawn.position.y < float(s.pos[1]) * T and not bool(defs.get_def("structures", String(s.type)).get("loose", false)):
				_tall_drawn.append([s, drawn])
	var sig := []
	for p in _pens_drawn:
		sig.append([p[0].id, p[1].texture, p[1].position, p[1].modulate])
	var over := _over_fronts()
	for o in over:
		sig.append([o[0].texture, o[1], o[0].modulate])
	if sig == _fronts_sig:
		return
	_fronts_sig = sig
	_fronts_gen += 1
	for c in _pen_fronts.get_children():
		if c != _carts:
			_pen_fronts.remove_child(c)
			c.queue_free()
	for p in _pens_drawn:
		var size: Vector2 = p[1].texture.get_size()
		var front := Sprite2D.new()
		front.centered = false
		front.texture = p[1].texture
		front.region_enabled = true
		front.region_rect = Rect2(0, size.y - T, size.x, T)
		front.position = p[1].position + Vector2(0, size.y - T)
		front.modulate = p[1].modulate
		front.set_meta("pen", int(p[0].id))
		_pen_fronts.add_child(front)
	for o in over:
		_pen_fronts.add_child(_part_of(o[0], o[1]))
	_pen_fronts.move_child(_carts, -1)


## What of the tall things standing before a pen reaches up over its front: [[the sprite, how much of it (on the map)], ...],
## the furthest back first.
func _over_fronts() -> Array:
	var out := []
	for t in _tall_drawn:
		var spr: Sprite2D = t[1]
		var all := Rect2(spr.position, spr.texture.get_size())
		for p in _pens_drawn:
			var size: Vector2 = p[1].texture.get_size()
			var front := Rect2(p[1].position + Vector2(0, size.y - T), Vector2(size.x, T))
			if float(t[0].pos[1]) * T >= front.end.y and all.intersects(front):
				out.append([spr, all.intersection(front)])
	out.sort_custom(func(a, b): return a[0].position.y < b[0].position.y)
	return out


## `part` (on the map) of what the sprite `spr` shows, as a sprite of its own.
func _part_of(spr: Sprite2D, part: Rect2) -> Sprite2D:
	var out := Sprite2D.new()
	out.centered = false
	out.texture = spr.texture
	out.region_enabled = true
	out.region_rect = Rect2(part.position - spr.position, part.size)
	out.position = part.position
	out.modulate = spr.modulate
	return out


## The sprite of someone at `pos` put before the fronts if that is in a pen, else after them.
func _pen_order(row: Array, pos: Vector2i) -> void:
	row[4] = pos
	row[5] = _fronts_gen
	pen_orders += 1
	var spr: Sprite2D = row[1]
	if (spr.get_index() < _pen_fronts.get_index()) != (Livestock.pen_at(world, defs, pos) != null):
		_people_root.move_child(spr, _pen_fronts.get_index())   # (either way: just before them, or just after)


## The player, who is drawn over everybody: the front of the pen they stand in is drawn over them.
func _pen_over_pc(pos: Vector2i) -> void:
	var key := [pos, _fronts_gen]
	if key == _pc_front_key:
		return
	_pc_front_key = key
	_pc_front.visible = false
	for c in _pc_front.get_children():
		_pc_front.remove_child(c)
		c.queue_free()
	var pen = Livestock.pen_at(world, defs, pos) if not _pens_drawn.is_empty() else null
	if pen == null:
		return
	for f in _pen_fronts.get_children():
		if int(f.get_meta("pen", -1)) == int(pen.id):
			_pc_front.texture = f.texture
			_pc_front.region_rect = Rect2(f.region_rect.position, Vector2(f.region_rect.size.x, PEN_FRONT_PC))
			_pc_front.position = f.position
			_pc_front.modulate = f.modulate
			_pc_front.visible = _pc.visible
	for o in _over_fronts():   # (and over that, what stands before the fence)
		var both: Rect2 = (o[1] as Rect2).intersection(Rect2(_pc_front.position, _pc_front.region_rect.size))
		if both.has_area():
			var again := _part_of(o[0], both)
			again.position -= _pc_front.position
			_pc_front.add_child(again)


## A structure's picture (a new Sprite2D's, or one drawn again: `_built_patch`).
func _dress_built(spr: Sprite2D, s: Dictionary, d: Dictionary, winter: bool) -> void:
	spr.texture = TileArt.field(d, Farming.stage(defs, s), Vector2i(s.pos[0], s.pos[1])) if Farming.is_field(defs, s) else TileArt.structure(d, _looks_lit(s) and not s.has("opened"))   # (0.95: an opened cairn, its capstone off)
	if String(s.type) == "snare_trap" or String(s.type) == "fish_trap":   # 0.96: set, sprung on its catch, or broken (systems/snares.gd; 1.1: a fish trap likewise)
		spr.texture = TileArt.trap(String(s.type), String(s.get("sprung", "set")))
	if Livestock.is_pen(defs, s):   # 0.45: pens side by side are one, no hurdles between them
		spr.texture = TileArt.pen(d, Livestock.open_edges(world, defs, s))
	if d.has("bridge"):   # 0.44: the way it runs, and an end post or pier where it meets a bank
		spr.texture = _bridge_tex(d, Vector2i(s.pos[0], s.pos[1]), String(s.get("axis", "x")))
	if winter and TileArt.takes_snow(d):
		spr.texture = TileArt.in_winter(d, spr.texture)   # 0.31+ (1.4: or the artist's own winter)
	spr.centered = false
	spr.position = Vector2(s.pos[0], s.pos[1] - TileArt.rise(d)) * T   # 0.40: a tall look stands up from its footprint
	if d.has("gate"):
		_dress_gate(spr, d, Vector2i(s.pos[0], s.pos[1]), winter)
	elif (d.has("cover") or d.has("caps")) and int(d.footprint[0]) == 1:   # 1.5 (gate_side_on): the way through a gate beside it left clear
		var rows := []
		for y in range(-1, int(d.footprint[1])):
			if _gate_ns(Vector2i(s.pos[0], s.pos[1] + y)):
				rows.append(y)
		if not rows.is_empty():
			spr.texture = TileArt.beside_gate(d, rows, winter)
	if _long_hull(s, d):   # 0.82: a moored longship three tiles long, lying as it last went, its sail furled
		var tex: Texture2D = TileArt.long_hull(Rafts.face_of(s), false) if not Oxcarts.is_cart(s) else TileArt.long_cart(Rafts.face_of(s))   # (1.5: or an oxcart)
		spr.texture = TileArt.snowcapped(tex, false) if winter else tex
		spr.position = (Vector2(s.pos[0], s.pos[1]) + Vector2(0.5, 0.5)) * T - TileArt.HULL_PIVOT
	spr.modulate = Color(1, 1, 1, 1)
	spr.scale = Vector2.ONE
	if s.has("condition") and Wear.condition(s) < Wear.WEATHERED:   # 0.47: in need of repair, it looks it: greyed and dulled
		var k := 1.0 - float(Wear.condition(s)) / float(Wear.WEATHERED)   # 0 at the line .. 1 at nothing
		spr.modulate = Color(0.92 - 0.3 * k, 0.9 - 0.34 * k, 0.88 - 0.38 * k)
	if bool(d.get("loose", false)) and s.has("storage") and not s.storage.is_empty():
		# A pile on the ground shows what's in it: the icon of its first thing (0.15).
		var icon := UI.icon(defs, String(s.storage[0].item))
		if icon != null:
			spr.texture = icon
			spr.scale = Vector2.ONE * (float(T) / float(icon.get_width()))
	elif bool(d.get("loose", false)):
		spr.texture = null   # 0.91: an empty pile (gone at the next tidy) is the ground under it, not a blank tile


## 1.5 (gate_side_on; the designer: "sideways gate tiles when it's put into north-south walls and
## palisades... i'd prefer it auto-picked"): whether the wall about a gate at `p` runs north and south:
## walled, or gated, on both of those sides, or on one with nothing east or west.
func _wall_runs_ns(p: Vector2i) -> bool:
	var n := _walled(p + Vector2i.UP)
	var s := _walled(p + Vector2i.DOWN)
	var e := _walled(p + Vector2i.RIGHT)
	var w := _walled(p + Vector2i.LEFT)
	return (n and s) if (n and s) != (e and w) else (n or s) and not (e or w)


func _walled(p: Vector2i) -> bool:
	return world.map.walled(p) or world.gate_at(p) != null


## A gate standing at `p`, drawn side on.
func _gate_ns(p: Vector2i) -> bool:
	return world.gate_at(p) != null and _wall_runs_ns(p)


## A gate's picture where the wall runs north and south (built, planned, or the place being picked).
func _dress_gate(spr: Sprite2D, d: Dictionary, p: Vector2i, winter := false) -> void:
	if not TileArt.has_gate_ns(d) or not _wall_runs_ns(p):
		return
	spr.texture = TileArt.gate_ns(d, not _gate_ns(p + Vector2i.UP), not _gate_ns(p + Vector2i.DOWN), winter)
	spr.position = Vector2(p * T + TileArt.GATE_NS_AT)


## 0.82: a structure drawn as a three-tile longship (sim/systems/rafts.gd `long`).
func _long_hull(s: Dictionary, d: Dictionary) -> bool:
	return TileArt.has_long_hull(d) and Rafts.drawn_long(defs, s)


func _dress_plan(spr: Sprite2D, pl: Dictionary, pd: Dictionary) -> void:
	spr.texture = TileArt.field(pd, "", Vector2i(pl.pos[0], pl.pos[1])) if Farming.STATION in pd.get("station_tags", []) else TileArt.structure(pd)
	if pd.has("bridge"):
		spr.texture = _bridge_tex(pd, Vector2i(pl.pos[0], pl.pos[1]), String(pl.get("axis", "x")))
	spr.centered = false
	spr.position = Vector2(pl.pos[0], pl.pos[1] - TileArt.rise(pd)) * T
	if pd.has("gate"):
		_dress_gate(spr, pd, Vector2i(pl.pos[0], pl.pos[1]))
	spr.modulate = Color(1, 1, 1, 0.35 + 0.4 * minf(1.0, pl.labour / maxf(1.0, preload("res://sim/systems/building.gd").labour_of(defs, pl) * 3600.0)))   # 0.46: an upgrade's own hours


## 0.79 (the phone, time running in the village: a 29-38 ms frame whenever a fire was fed or went
## out, a crop turned, a pile changed or a plan's labour moved on: each was the whole redraw of
## what is built, ~1,600 nodes): with the same structures and plans about (the signature's near
## list and plans, the season, the rect as drawn), what has changed is drawn into its own sprite,
## and with it every picture that reads a running figure (a weathered one's wear, a plan's labour),
## so the picture is what a whole redraw makes: the same nodes in the same order, each dressed by
## the same code (`_dress_built`, `_dress_plan`). A structure whose kind changed (a hut raised to a
## stone house: its height, light and place among the tall) or anything else is redrawn whole.
var _built_drawn = null   # the state of the redraw shown (_built_begin's), or null

func _built_patch(now: Array) -> bool:
	var st = _built_drawn
	if st == null or st.node != _built or st.rect != _built_rect or not st.plans_done:
		return false
	if (Clock.season(world.time, defs.config.calendar) == "winter") != bool(st.winter):
		return false
	if _near_key != [world.get_instance_id(), world.structures_gen, world.structures.size(), st.share] or _near.size() != st.near.size():
		return false
	for i in _near.size():
		if not is_same(_near[i], st.near[i]):
			return false
	var ids := []
	for pl in world.plans:
		if _structure_rect(pl, defs.get_def("structures", pl.type)).intersects(st.share):
			ids.append(pl.id)
	if ids != st.plan_ids:
		return false
	var redo := []
	for s in _near:
		var b := [_sig_of(s), _sig_loose(s), _sig_crop(s)]
		var was: Array = st.bits_of[s.id]
		if b[0][2] != was[0][2] or b[0][5] != was[0][5] or b[0][6] != was[0][6]:
			return false   # (its kind; 0.97: or where it stands)
		var spr = st.sprite_of.get(s.id)
		if spr == null:
			continue
		var d: Dictionary = defs.get_def("structures", s.type)
		if b != was or s.has("condition") and Wear.condition(s) < Wear.WEATHERED or d.has("bridge"):   # (a bridge's ends read the ground and plans about it)
			redo.append([spr, s, b, d])
	for r in redo:
		_dress_built(r[0], r[1], r[3], bool(st.winter))
		st.bits_of[r[1].id] = r[2]
	for row in st.plan_sprites:
		_dress_plan(row[2], row[0], row[1])
	if not _pens_drawn.is_empty():
		_take_fronts(st, false)
	_built_sig = now
	return true


## 1.7 (village_stutter; what is built was all drawn again, ~1,600 nodes in one frame, whenever anybody built, planned,
## or took something down): the new thing is put on the picture shown, what has gone is hidden, and the whole is made
## again a slice a frame behind it (`_prep_step`), for the order things stand in and their lights. False when the whole
## has to be drawn now: nothing to add to, the season turned, or the one being made dropped TOUCH_MOST times running.
const TOUCH_MOST := 5
var _owed := 0            # the picture shown is a touched-up one, and a prepared redraw is due: how many were begun for it

func _built_touch(now: Array) -> bool:
	var st = _built_drawn
	if st == null or st.node != _built or st.rect != _built_rect or not st.plans_done or _owed >= TOUCH_MOST:
		return false
	if (Clock.season(world.time, defs.config.calendar) == "winter") != bool(st.winter):
		return false
	var here := {}
	for s in _near:
		here[s.id] = s
		var b := [_sig_of(s), _sig_loose(s), _sig_crop(s)]
		var was = st.bits_of.get(s.id)
		if was == b:
			continue
		var d: Dictionary = defs.get_def("structures", s.type)
		st.bits_of[s.id] = b
		var spr = st.sprite_of.get(s.id)
		if spr == null:
			if not _structure_rect(s, d).intersects(st.rect):
				continue
			spr = Sprite2D.new()
			_built.add_child(spr)
			st.sprite_of[s.id] = spr
		_dress_built(spr, s, d, bool(st.winter))
	for id in st.sprite_of:
		if not here.has(id):
			st.sprite_of[id].visible = false
	var planned := {}
	for pl in world.plans:
		planned[pl.id] = pl
	for row in st.plan_sprites:
		if planned.has(row[0].id):
			_dress_plan(row[2], row[0], row[1])
			planned.erase(row[0].id)
		else:
			row[2].visible = false
	for id in planned:
		var pd: Dictionary = defs.get_def("structures", planned[id].type)
		if Wear.is_wear_plan(planned[id]) or not _structure_rect(planned[id], pd).intersects(st.rect):
			continue
		var spr := Sprite2D.new()
		_dress_plan(spr, planned[id], pd)
		st.plan_sprites.append([planned[id], pd, spr])
		_built.add_child(spr)
	_built_sig = now
	if _owed == 0 or _prep == null or _prep.key != _prep_key():   # (else the one under way has what stands: only a fire or a crop turned)
		_prep_drop()
		_owed += 1
	return true


## The redraw done: its rect, signature and lights are the map's. A prepared one (`check`) is
## taken only if the signature of what it drew is the world's now: false, nothing taken.
func _built_take(st: Dictionary, check := false) -> bool:
	if st.gen == [world.structures_gen, world.structures.size()]:   # (the structures it looked at are the signature's near ones, in order: not looked for again)
		_near_key = [world.get_instance_id(), world.structures_gen, world.structures.size(), st.share]
		_near = st.near
	var now := _built_signature(st.rect)
	var drew: Array = st.drawn[0] + st.drawn[1] + st.drawn[2] + st.drawn[3]
	if check and drew != now:
		if _owed == 0:
			return false
		now = drew   # (1.7: what turned while it was made, a fire or a crop, is drawn into it at the next look: `_built_patch`)
	_owed = 0
	_built_rect = st.rect
	_built_sig = now
	_built_drawn = st   # 0.79: its sprites by structure, their bits, its plans (`_built_patch`)
	_lights = st.lights
	_share_lights = st.share_lights
	_light_at = st.light_at
	_shares_mask = PackedByteArray()   # 0.47: the overlaps are worked out again for the new lights
	_take_fronts(st)
	return true


## 0.79: the prepared redraw (see PREP_AHEAD), a slice a frame; and the old nodes let go. From refresh.
func _prep_step(view: Rect2i, budget := PREP_NODES) -> void:
	if not _old_built.is_empty():
		var old: Node2D = _old_built[0]
		var kids := old.get_children()
		for i in mini(FREE_NODES, kids.size()):
			kids[i].free()
		if old.get_child_count() == 0:
			_old_built.pop_front()
			old.free()
	if _prep == null:
		if _owed == 0 and _built_rect.encloses(view.grow(BUILT_SLACK + PREP_AHEAD)):
			return
		var node := Node2D.new()
		node.visible = false
		add_child(node)
		move_child(node, _built.get_index())   # (just under the shown one: the same place among the map's layers)
		_prep = _built_begin(node, view.grow(BUILT_AHEAD))
		_prep["key"] = _prep_key()
	elif _prep_key() != _prep.key:
		_prep_drop()   # (something built or planned, the season or the world changed since it began: dropped; the edge's whole redraw stands)
		return
	if not _built_part(_prep, budget):
		return
	if not _built_take(_prep, true):
		_prep_drop()   # (what it drew has changed since: dropped; the edge's whole redraw stands)
		return
	var was := _built
	was.visible = false
	_built = _prep.node
	_built.visible = true
	_prep = null
	_old_built.append(was)


## What a prepared redraw read besides the signature: the world, what is built and planned, the season.
func _prep_key() -> Array:
	return [world.get_instance_id(), world.structures_gen, world.structures.size(), world.plans.size(), Clock.season(world.time, defs.config.calendar) == "winter"]


func _prep_drop() -> void:
	if _prep != null:
		var node: Node2D = _prep.node
		_prep = null
		node.visible = false
		_old_built.append(node)   # (let go a slice a frame, as an old one is)


## 0.57: a thin bar along the foot of a store: how many of its kinds of thing (slots) are taken,
## green with room, amber nearly full, red full. Redrawn with the buildings (the signature
## counts each store's stacks).
const FILL_H := 2.0
const FILL_NEARLY := 0.75

static func fill_share(defs, s: Dictionary) -> float:
	var slots := int(defs.get_def("structures", s.type).get("storage", {}).get("slots", 0))
	return clampf(float(s.storage.size()) / float(slots), 0.0, 1.0) if slots > 0 else 0.0


## 0.55: the tiles a structure's (or a plan's) picture covers: its footprint, and the rows a
## tall look rises over north of it.
func _structure_rect(s: Dictionary, d: Dictionary) -> Rect2i:
	if _long_hull(s, d):   # 0.82: a longship's picture covers the tiles round its centre (and its sail, above)
		return Rect2i(int(s.pos[0]) - 1, int(s.pos[1]) - 2, 3, 4)
	var rise: int = TileArt.rise(d)
	return Rect2i(int(s.pos[0]), int(s.pos[1]) - rise, int(d.footprint[0]), int(d.footprint[1]) + rise)


## Where a fire's light sits and how wide it is: [position, texture scale].
## 0.37 (playtest: "the only reason I have a campfire is because the huts don't create
## light"): a dwelling's lit hearth spills out of its door. 0.61 (playtest: what read as
## daylight at night was the huts' light, 3.4 wide, ten tiles about each door; "soften it"):
## it glows close round the door (HEARTH_LIGHT, about four tiles, under a campfire's ring),
## so the yard between the huts is night.
const HEARTH_LIGHT := 1.3
const CAMPFIRE_LIGHT := 1.6
const LAMP_LIGHT := 2.6
## 0.88 (playtest: "Light of the standing lanterns intersecting with the two huts in ithvael is a bit
## much"): a standing lantern's light reaches as far as its data says (the lit ground the sim keeps
## safe: Light.lit_at), but glows at this share of a fire's, so with two hut doors beside it the
## yard is lit, not white.
const LAMP_DIM := 0.55

static func _light_place(s: Dictionary, d: Dictionary) -> Array:
	var dwelling: bool = int(d.get("capacity", 0)) > 0
	var sc := HEARTH_LIGHT if dwelling else (LAMP_LIGHT if bool(d.get("lamp", false)) else CAMPFIRE_LIGHT)
	if d.has("light_scale"):   # 0.77: a standing lantern's, a glow-lantern's (from the data)
		sc = float(d.light_scale)
	sc = PackedFloat32Array([sc])[0]   # (as the light keeps it: the overlaps are summed from what the lights hold)
	var at := Vector2(s.pos[0], s.pos[1]) + Vector2(d.footprint[0] * 0.5, d.footprint[1] + 0.3 if dwelling else d.footprint[1] * 0.5)
	if bool(d.get("lamp", false)):
		at.y -= TileArt.rise(d)   # 0.84 (art): a lamp drawn tall (the grown glow lamp) shines from its globe, up at its top
	return [at * T, sc]


## 0.44: a bridge section's picture: its axis, and a bank's end where the ground meets it.
## 0.57: a section over the reeds runs on into the next section, not to an end post (`span`: the
## tiles of a span being placed, which have no plan yet).
func _bridge_tex(d: Dictionary, at: Vector2i, axis: String, span := {}) -> Texture2D:
	var step := Vector2i(1, 0) if axis == "x" else Vector2i(0, 1)
	return TileArt.bridge(d, axis, _bank_end(at - step, span), _bank_end(at + step, span), at)


func _bank_end(p: Vector2i, span: Dictionary) -> bool:
	if not world.map.ground_walkable(p) or span.has(p) or world.bridge_at(p):
		return false
	var pl = preload("res://sim/systems/building.gd").plan_at(world, defs, p)
	return pl == null or not defs.get_def("structures", String(pl.type)).has("bridge")


# --- a building being placed (0.24, playtest: "one tap to plan and one to confirm") ----------

var _ghost: Sprite2D
var _ghost_frame: Line2D
var _ghost_parts: Array = []   # 0.44: a bridge's sections, each its own sprite

## Shows where a building would stand (green if it can, red if not); "" hides it. 0.96: `block`, a
## burial ground being moved: the frame is the whole block (and the tile round it), the marker at `tile`.
func set_ghost(type: String, tile: Vector2i, ok: bool, block := Rect2i()) -> void:
	if _ghost == null:
		_ghost = Sprite2D.new()
		_ghost.centered = false
		_ghost.z_index = 4
		add_child(_ghost)
		_ghost_frame = Line2D.new()
		_ghost_frame.width = 1.5
		_ghost_frame.closed = true
		_ghost_frame.z_index = 4
		add_child(_ghost_frame)
	_ghost.visible = type != ""
	_ghost_frame.visible = type != ""
	for g in _ghost_parts:
		g.queue_free()
	_ghost_parts = []
	if type == "":
		return
	var d: Dictionary = defs.get_def("structures", type)
	if d.has("bridge"):   # 0.44: the whole span it would lay from here, or the tile in red
		var sp: Dictionary = Bridges.span(world, defs, type, tile, world.pc_entity().pos)
		if not sp.has("why"):
			var lo: Vector2i = sp.tiles[0]
			var hi: Vector2i = sp.tiles[0]
			var on := {}
			for t in sp.tiles:
				on[t] = true
			for t in sp.tiles:
				var g := Sprite2D.new()
				g.centered = false
				g.z_index = 4
				g.texture = _bridge_tex(d, t, String(sp.axis), on)
				g.position = Vector2(t) * T
				g.modulate = Color(0.75, 1.0, 0.7, 0.8)
				add_child(g)
				_ghost_parts.append(g)
				lo = Vector2i(mini(lo.x, t.x), mini(lo.y, t.y))
				hi = Vector2i(maxi(hi.x, t.x), maxi(hi.y, t.y))
			_ghost.visible = false
			var a := Vector2(lo) * T
			var b := Vector2(hi + Vector2i.ONE) * T
			_ghost_frame.points = PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
			_ghost_frame.default_color = Palette.ON_MAP_GOOD
			return
		_ghost.texture = TileArt.bridge(d, "x", true, true)
		_ghost.position = Vector2(tile) * T
		_ghost.modulate = Color(1.0, 0.45, 0.4, 0.75)
		var at0 := Vector2(tile) * T
		_ghost_frame.points = PackedVector2Array([at0, at0 + Vector2(T, 0), at0 + Vector2(T, T), at0 + Vector2(0, T)])
		_ghost_frame.default_color = Palette.ON_MAP_DANGER
		return
	_ghost.texture = TileArt.field(d, "", tile) if Farming.STATION in d.get("station_tags", []) else TileArt.structure(d)
	_ghost.position = Vector2(tile.x, tile.y - TileArt.rise(d)) * T
	if d.has("gate"):
		_dress_gate(_ghost, d, tile)
	_ghost.modulate = Color(0.75, 1.0, 0.7, 0.75) if ok else Color(1.0, 0.45, 0.4, 0.75)
	var size := Vector2(d.footprint[0], d.footprint[1]) * T
	var at := Vector2(tile) * T
	if block.size != Vector2i.ZERO:
		size = Vector2(block.size) * T
		at = Vector2(block.position) * T
	_ghost_frame.points = PackedVector2Array([at, at + Vector2(size.x, 0), at + size, at + Vector2(0, size.y)])
	_ghost_frame.default_color = Palette.ON_MAP_GOOD if ok else Palette.ON_MAP_DANGER


static var _light_tex: Texture2D


static func _light_texture() -> Texture2D:
	if _light_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(0.5, 0.0)
		gt.width = 96
		gt.height = 96
		_light_tex = gt
	return _light_tex


var _near_key := []
var _near: Array = []

## 0.79 (perf079: 3 ms every tenth frame on the dev PC, a string made for each structure near): the same
## facts as the old joined string, in the same order, as a flat list of the values themselves
## (each section marked). Two lists are equal only when every value is, and the string was made
## from those values alone, so the map is drawn again whenever it was (never less often).
func _built_signature(rect = null) -> Array:   # (0.79: `rect`, a prepared redraw's; else what is drawn)
	var bits := []
	var near: Rect2i = (_built_rect if rect == null else rect).grow(SHARE_REACH)   # 0.55: what is drawn, and the lights that may dim it
	# 0.57 (perf057): which structures are near is kept while the structures and the drawn rect
	# are as they were (`World.structures_gen`, their number): asked of all 265 every few frames,
	# it was most of the map's 1.6 ms a frame on the dev PC. The bits below are read afresh each time.
	var key := [world.get_instance_id(), world.structures_gen, world.structures.size(), near]
	if key != _near_key:
		_near_key = key
		_near = []
		for s in world.structures:
			if _structure_rect(s, defs.get_def("structures", s.type)).intersects(near):
				_near.append(s)
	var here: Array = _near
	for s in here:
		bits.append_array(_sig_of(s))
	for s in here:
		bits.append_array(_sig_loose(s))
	for s in here:
		bits.append_array(_sig_crop(s))
	for pl in world.plans:
		if _structure_rect(pl, defs.get_def("structures", pl.type)).intersects(near):
			bits.append_array(_sig_plan(pl))
	return bits


## 0.79: the signature's bits of one structure (or plan), a section each (a prepared redraw keeps
## them as it draws each: `_built_part`).
## 1.5 (lanterns_out_by_day): burning (or nothing that burns), and not a lantern out for the day.
func _looks_lit(s: Dictionary) -> bool:
	if not s.has("fuel"):
		return true
	return s.fuel > 0.0 and Fire.shining(world, defs, s)


func _sig_of(s: Dictionary) -> Array:
	return [s.id, _looks_lit(s) and not s.has("opened"), String(s.type), int(s.get("condition", Wear.FULL)) / 50 if s.has("condition") and int(s.condition) < Wear.WEATHERED else 99, String(s.get("sprung", "")), int(s.pos[0]), int(s.pos[1])]   # (0.96: a snare's state; 0.97: where it stands: a burial ground moved moves its marker and graves, ids kept)   # 0.46: (a hut raised to a stone house keeps its id); 0.47: its wear, in steps


func _sig_loose(s: Dictionary) -> Array:
	if s.has("storage") and bool(defs.get_def("structures", s.type).get("loose", false)):
		return ["l", s.id, String(s.storage[0].item) if not s.storage.is_empty() else ""]
	return []


func _sig_crop(s: Dictionary) -> Array:
	return ["c", s.id, Farming.stage(defs, s)] if s.has("crop") else []   # slice 4: a field is redrawn as its crop changes stage


func _sig_plan(pl: Dictionary) -> Array:
	return ["p", pl.id, int(pl.labour / 600.0), int(pl.pos[0]), int(pl.pos[1])]   # (0.97: a plan on a grave goes with the ground)


# --- worked-out ground (0.16, playtest: "if there are no berries, show no berries") -----------

# --- 0.67: flags (sim/systems/flags.gd) -------------------------------------------------------------

const FLAG_H := 13.0     # a pennant's height in world px (a tile is T)
const FLAGS_EVERY := 15  # frames between looks at the flags (the asked ones follow a plan or a person)
var _flags: Node2D
var _flags_sig := ""
var _asked: Array = []   # Flags.asked as last looked at: the flags of what the player said yes to


## The flags drawn again if they have changed (main calls it after a command; every FLAGS_EVERY
## frames catches anything else: a word kept or lapsed, a sick neighbour carried home).
func refresh_flags() -> void:
	if _flags == null:
		return
	_asked = Flags.asked(world, defs)
	var sig := str(Flags.all(world)) + str(_asked) + str(_home_door())
	if sig != _flags_sig:
		_flags_sig = sig
		_flags.queue_redraw()
		_arrows.queue_redraw()
		_arrows_at = []


## Where a flag's pennant stands, in world px: the middle of its tile's foot.
static func flag_foot(f: Dictionary) -> Vector2:
	return Vector2((int(f.x) + 0.5) * T, (int(f.y) + 1.0) * T - 2.0 - (T * 1.4 if f.has("over") else 0.0))   # (1.7: over a beast's head and name)


## 0.73 (playtest: "indicate which house is mine"): the door of the dwelling the player sleeps in
## (world px), or null with no bed under a roof.
func _home_door():
	var pc = world.pc_entity() if world != null else null
	if pc == null or pc.bed == null:
		return null
	var s = world.dwelling_at(pc.bed)
	if s == null:
		return null
	return _light_place(s, defs.get_def("structures", s.type))[0]


## 0.79 (costs079): the layer's drawing, timed for the profiler (Prof: tools, and the phone's PERF view line).
func _draw_flags_timed() -> void:
	var t := Prof.t()
	_draw_flags()
	Prof.lap("draw flags", t)


func _draw_flags() -> void:
	var font := UI.font(600)
	var fs := UI.px(6)
	var door = _home_door()
	if door != null:
		FlagMarks.home_banner(_flags, door, FLAG_H)
	for list in [Flags.all(world), _asked]:
		for f in list:
			var foot := flag_foot(f)
			var h := FLAG_H if world.dreaming.is_empty() else FLAG_H * DREAM_MARK
			FlagMarks.pennant(_flags, foot, h)
			if not f.has("over"):
				FlagMarks.note(_flags, font, foot, h, String(f.note), fs)


## The asked flags off the screen: a small arrow just inside its edge pointing toward each (the
## designer's "no edge arrow" was for the player's own flags; these are the ones you go looking
## for). Inside the band the map shows between the top bar and the pad (`name_band`, as the names
## keep to). Redrawn only when the view or the flags move; nothing at all while there are none.
const ARROW_PX := 15.0         # the arrow's length on the screen
const DREAM_MARK := 1.5        # 1.7 (npe_arrow_to_things): how much larger the tutorial dream's flag and arrow are, for someone who hasn't seen one before
const ARROW_EDGE := 16.0       # screen px kept between it and the edge of the map's band
var _arrows: Node2D
var _arrows_at := []           # the view and band the arrows were drawn for


func _step_arrows() -> void:
	if _asked.is_empty() and _arrows_at.is_empty():
		return
	var size: Vector2 = get_viewport_rect().size / _camera.zoom
	var key := [] if _asked.is_empty() else [(_camera.get_screen_center_position() - size * 0.5).round(), size.round(), name_band]
	if key != _arrows_at:
		_arrows_at = key
		_arrows.queue_redraw()


## Where an arrow stands for a flag at `foot` (world px), and which way it points, or [] when it is
## on the screen (within the map's band).
func arrow_for(foot: Vector2) -> Array:
	if _camera == null:
		return []
	var z: Vector2 = _camera.zoom
	var vp: Vector2 = get_viewport_rect().size
	var c: Vector2 = _camera.get_screen_center_position()
	var top := clampf(name_band.x, 0.0, vp.y)
	var bottom := clampf(name_band.y, top + 4.0 * ARROW_EDGE, vp.y)
	var band := Rect2(c + (Vector2(0.0, top) - vp * 0.5) / z, Vector2(vp.x, bottom - top) / z)   # the map's band, in world px
	var aim := foot - Vector2(0.0, FLAG_H * 0.5)
	if band.has_point(aim):
		return []
	var inner := band.grow(-ARROW_EDGE / z.x)
	var mid := inner.get_center()
	var d := aim - mid
	if d.length() < 1.0:
		return []
	var half := inner.size * 0.5
	var k := minf(half.x / maxf(absf(d.x), 0.001), half.y / maxf(absf(d.y), 0.001))
	return [mid + d * minf(k, 1.0), d.normalized()]


func _draw_arrows() -> void:
	if _camera == null:
		return
	var s: float = 1.0 / _camera.zoom.x
	for f in _asked:
		var a := arrow_for(flag_foot(f))
		if not a.is_empty():
			FlagMarks.arrow(_arrows, a[0], a[1], ARROW_PX * s * (1.0 if world.dreaming.is_empty() else DREAM_MARK))


const SPENT_REACH := 40      # tiles from the player that spent ground is drawn within
var _spent: Node2D
var _spent_sig := ""
var _dressed := "[]"   # the out-of-season gatherings the terrain is drawn for
var _hollow_band := 0   # 0.86 (sim/systems/hollow.gd): the land's grey where the player stands, 0..4 (a game hour or 8 tiles at a time)
var _hollow_dim := 1.0   # ...and the lights x this


## 0.86: the season the land is drawn in, with its grey round the player ("winter~2": TileArt.seasonal).
func _land_season() -> String:
	var season: String = Clock.season(world.time, defs.config.calendar)
	return season if _hollow_band <= 0 else "%s~%d" % [season, _hollow_band]

## Redraws the spent tiles when the picture could have changed: something was worked out or
## grew back (the count, the hour), or the player has walked far enough to see new ground.
func _refresh_spent() -> void:
	var pc: Vector2i = world.pc_entity().pos
	var n := 0
	for pid in world.depleted:
		n += world.depleted[pid].size()
	var sig := "%d %d %d %d" % [n, world.time / Clock.HOUR, pc.x / 8, pc.y / 8]
	if sig != _spent_sig:
		_spent_sig = sig
		_spent.queue_redraw()
		_dress_land()


## 0.29: the land in the season's own look (no berries on the bushes in winter), if it isn't already.
func _dress_land() -> void:
	var pc: Vector2i = world.pc_entity().pos
	var off := []
	for lid in TileArt.SHOWS:
		if not Farming.in_season(world, defs, String(TileArt.SHOWS[lid].by)):
			off.append(String(TileArt.SHOWS[lid].by))
	_hollow_band = Hollow.view_band(world, defs, pc)   # 0.86: the land's grey, by how near the player is to tainted land
	_hollow_dim = Hollow.light_mult(defs, _hollow_band)
	var season: String = _land_season()   # 0.31+: the land in its season (0.86: and its grey)
	if str(off) + season != _dressed:
		_dressed = str(off) + season
		TileArt.dress(_tile_set, defs, off, season, "" if DisplayServer.get_name() == "headless" else ATLAS_CACHE)   # 0.42: kept between starts
		draw_built()   # roofs under snow, or not


## 0.79 (costs079): the layer's drawing, timed for the profiler (Prof: tools, and the phone's PERF view line).
func _draw_spent_timed() -> void:
	var t := Prof.t()
	_draw_spent()
	Prof.lap("draw spent", t)


func _draw_spent() -> void:
	var pc: Vector2i = world.pc_entity().pos
	var done := {}
	for lid in TileArt.SPENT:
		for pid in TileArt.SPENT[lid].by:
			var spots = world.depleted.get(pid)
			if spots == null:
				continue
			for p in spots:
				if int(spots[p]) <= world.time or done.has(p) or absi(p.x - pc.x) > SPENT_REACH or absi(p.y - pc.y) > SPENT_REACH:
					continue
				if TileArt.look_id(defs.get_def("terrain", world.map.terrain_at(p))) != lid:
					continue  # berries picked in a thicket don't fell the forest's trees
				var tex := TileArt.spent(defs, world.map, p, _land_season())
				if tex != null:
					done[p] = true
					_spent.draw_texture(tex, Vector2(p * T))
	for lid in TileArt.SHOWS:  # 0.29: picked mushrooms are gone from the tile that showed them
		var spots = world.depleted.get(String(TileArt.SHOWS[lid].by))
		if spots == null or not (Farming.in_season(world, defs, String(TileArt.SHOWS[lid].by)) or _land_season().get_slice("~", 0) in TileArt.SHOWS[lid].get("seasons", {})):   # (1.5: blossom the frost took)
			continue
		for p in spots:
			if int(spots[p]) <= world.time or done.has(p) or absi(p.x - pc.x) > SPENT_REACH or absi(p.y - pc.y) > SPENT_REACH:
				continue
			if TileArt.look_id(defs.get_def("terrain", world.map.terrain_at(p))) != lid:
				continue
			var tex := TileArt.bare(lid, p, _land_season())
			if tex != null:
				_spent.draw_texture(tex, Vector2(p * T))
	for t in wild_trees():   # 1.5 (fruit_trees)
		var tex := TileArt.wild_tree(String(t[1]), _land_season())
		if tex != null:
			_spent.draw_texture(tex, Vector2((t[0] as Vector2i) * T))
	for w in wild_shown():   # 1.3.2 (dye_plants_seen)
		_spent.draw_texture(TileArt.drawn_texture(String(w[1])), Vector2((w[0] as Vector2i) * T))


## 1.3.2 (dye_plants_seen): the wild dye plants showing within SPENT_REACH of the player: [[tile, its look
## (TileArt.DRAWN), the gathering]]. Worked out with the spent ground (when something was picked, the hour
## turned, or the player has walked eight tiles). What a block of ground could show is the map's alone, so
## it is looked at once (`_wild`): walking on, only the blocks newly in reach are; nothing out of every season.
var _wild := {}        # block -> [tile, the number to choose by, [an index into TileArt.WILD, ...]], or null for none
var _wild_of := []

func wild_shown() -> Array:
	var out := []
	var on := []   # by index into TileArt.WILD: what was picked where, or null when it isn't to be had now
	for k in TileArt.WILD:
		on.append(world.depleted.get(String(k.by), {}) if defs.has("processes", String(k.by)) and Farming.in_season(world, defs, String(k.by)) else null)
	if on.all(func(x): return x == null):
		return out
	if _wild_of != [world.map, world.map.worked_sig]:
		_wild_of = [world.map, world.map.worked_sig]
		_wild = {}
	var pc: Vector2i = world.pc_entity().pos
	var size: int = TileArt.WILD_BLOCK
	var from := Vector2i(floori(float(pc.x - SPENT_REACH) / size), floori(float(pc.y - SPENT_REACH) / size))
	var n := 2 * SPENT_REACH / size + 1
	for by in range(from.y, from.y + n):
		for bx in range(from.x, from.x + n):
			var b := Vector2i(bx, by)
			if not _wild.has(b):
				_wild[b] = _wild_block(b)
			var w = _wild[b]
			if w == null:
				continue
			var here := []
			for i in w[2]:
				if on[i] != null:
					here.append(i)
			if here.is_empty():
				continue
			var i: int = here[int(w[1]) % here.size()]
			if int(on[i].get(w[0], 0)) > world.time or world.structure_at(w[0]) != null:
				continue
			out.append([w[0], String(TileArt.WILD[i].look), String(TileArt.WILD[i].by)])
	return out


## 1.5 (fruit_trees): the wild fruit trees in blossom (1.6: or in fruit) near the player: [[tile, the graft's gathering]]. Where they
## stand never changes, so each block of ground is worked out once; whether the wood there still does is asked now.
const WILD_TREE_REACH := 28   # (past the widest view, as the spent ground is drawn again every eight tiles walked)
var _wild_trees := {}
var _wild_trees_of = null

func wild_trees() -> Array:
	var out := []
	var on := TileArt.WILD_TREES.keys().filter(func(pid): return defs.has("processes", pid) and Farming.in_season(world, defs, pid))
	if on.is_empty():
		return out
	if _wild_trees_of != world.map:
		_wild_trees_of = world.map
		_wild_trees = {}
	var pc: Vector2i = world.pc_entity().pos
	var size: int = TileArt.WILD_BLOCK
	var from := Vector2i(floori(float(pc.x - WILD_TREE_REACH) / size), floori(float(pc.y - WILD_TREE_REACH) / size))
	var n := 2 * WILD_TREE_REACH / size + 1
	for by in range(from.y, from.y + n):
		for bx in range(from.x, from.x + n):
			var b := Vector2i(bx, by)
			if not _wild_trees.has(b):
				var found := []
				for i in size * size:
					var p := b * size + Vector2i(i % size, i / size)
					for pid in TileArt.WILD_TREES:
						if world.map.in_bounds(p) and defs.has("processes", pid) and Orchard.wild_at(defs, pid, p):
							found.append([p, pid])
				_wild_trees[b] = found
			for f in _wild_trees[b]:
				if f[1] in on and world.map.has_tag(f[0], String(defs.get_def("processes", f[1]).requires.terrain_tag)) and world.structure_at(f[0]) == null \
						and int(world.depleted.get(f[1], {}).get(f[0], 0)) <= world.time:
					out.append(f)
	return out


func _wild_block(b: Vector2i):
	var spot := TileArt.wild_spot(b)
	var p: Vector2i = spot[0]
	if not world.map.in_bounds(p):
		return null
	var could := []
	for i in TileArt.WILD.size():
		var k: Dictionary = TileArt.WILD[i]
		var tag := String(defs.get_def("processes", String(k.by)).get("requires", {}).get("terrain_tag", ""))
		if world.map.has_tag(p, tag) and (not bool(k.edge) or _wood_edge(p, tag)):
			could.append(i)
	return [p, spot[1], could] if not could.is_empty() else null


func _wood_edge(p: Vector2i, tag: String) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if world.map.in_bounds(p + d) and not world.map.has_tag(p + d, tag):
			return true
	return false


# --- 0.72: the villages' ground (playtest: "'The homestead' as an area defined on the map would be --
# nice, that expands as new stuff is built"; then "Other villages areas outlined too... yes. Let's get
# some civ culture war type shit going on"): Places.area of every village the player could know of
# (view/borders.gd `shown`: the land map's rule), each as a line of its colour, its name at the top
# left corner. 0.72.1 (playtest: "The colour highlights for tiles within village borders breaks
# immersion, keep the border line but remove the highlight on the main map. the highlight can stay
# on the minimap"): no tint inside the line here; the land map keeps its fill (Minimap._draw_home).
# The player's home keeps its parchment and its dashed line; every other village has a solid line
# in its own banner (Borders.colour_of). Lines are drawn just
# inside their own ground, so where two villages touch both lines read side by side. Only grounds
# that reach into the view are drawn, and only redrawn when one of them, a name or the view moves.

const HOME_EDGE := Color(Borders.HOME, 0.55)
const AREA_EDGE := 0.85     # a village's line: its banner at this alpha
const AREA_INSET := 2.0     # px inside its own ground (two touching grounds: two lines side by side, 4 px apart)
const AREA_LOOK := 6        # tiles past the view an area may lie and still be drawn (the view redraws every 3)
var _home_line: Node2D
var _home_drawn := []   # [{id, area, label}] the lines were drawn for (Borders.shown, in the view), and the home's id last
var _home_view := Vector2i(-99999, 0)
var area_drawn := {"fill": 0, "line": 0}   # what the grounds' last drawing put down, for the checks (0.72.1: lines, never a fill)


func _refresh_home_line() -> void:
	var pc = world.pc_entity()
	var home := Places.home_id(world, pc) if pc != null else ""
	var v := _view_tiles()
	var near := v.grow(AREA_LOOK)
	var now := []
	for p in Borders.shown(world, defs, home) + (Borders.bands_shown(world, defs) if not keep_in else []):   # 0.85: and every band's ground (1.7: a Vision's bandits hold none)
		if (p.area as Rect2i).intersects(near) or (p.border as Rect2i).intersects(near):   # 0.78: or its border does
			now.append(p)
	now.append(home)
	var at := Vector2i(v.position.x / 3, v.position.y / 3)   # (the names keep to the view: drawn again as the view moves on)
	if now != _home_drawn or at != _home_view:
		_home_drawn = now
		_home_view = at
		_home_line.queue_redraw()
		if _area_names != null:   # (the first refresh comes before the names' layer is made)
			_area_names.queue_redraw()


## 0.96 (the designer: "some sort of visual indicator for which tiles are reserved for the burial
## ground"; 0.97: only the one whose marker is tapped, `ground_shown`): the burial ground (sim/systems/graves.gd: the block and the tile round it,
## what Graves.ground_in keeps for the dead) a faint wash of turned earth with a low kerb of small
## stones round its edge. Read from the place entities' graves_at/rows every 10 frames (a dozen
## places); redrawn only when what is in view changes. The marker on its middle is a structure.
var _grounds: Node2D
var grounds_drawn: Array = []   # [Rect2i] the reserved blocks drawn (for the checks)
var grounds_planned: Array = []   # 0.97: [Rect2i] the blocks moves will take, drawn fainter (for the checks)
## 0.97 (the designer, 2026-12-21: "Only show the grey reserved-tiles highlight when the player taps
## the marker headstone"): the place whose ground is drawn ("" none). The screen sets it while the
## marker's sheet is open and while a move is being placed (`show_ground`), and clears it after.
var ground_shown := ""

func show_ground(place_id: String) -> void:
	if place_id != ground_shown:
		ground_shown = place_id
		_refresh_grounds()


func _refresh_grounds() -> void:
	var now := []
	var planned := []   # 0.97: the ground a move will take, while the work goes on
	var pe = world.entities.get(int(world.place_ids.get(ground_shown, -1))) if ground_shown != "" else null
	if pe != null and pe.ai.has("graves_rows"):
		now.append(Graves.ground_rect(pe).grow(1))
		var mv = Graves.move_plan_of(world, ground_shown)
		if mv != null:
			planned.append(Graves.plan_block(mv).grow(1))
	if now != grounds_drawn or planned != grounds_planned:
		grounds_drawn = now
		grounds_planned = planned
		_grounds.queue_redraw()


## 1.5 (pasture_marker; the designer: "allow the player to see that when they tap the pen (maybe give
## the pen a marker in the center like in rimworld)"): in the middle of each joined pen, the pasture its
## animals take and the pasture it gives, "18/24", red when over. Asked for every ten frames whether
## anything it is read from has moved (the ten minutes, the pens, the animals, the ground, the view);
## only then are the pens near the view read, and only when a number or a place changed is it drawn.
const PASTURE_LOOK := 8       # tiles past the view a pen is read in (and how far the view goes between readings)
const PASTURE_PX := 8.0       # the figures' height on the map: they shrink as names do when it is seen from further off
const PASTURE_EDGE := Palette.BUTTON_BORDER   # (parchment, a wooden edge, and ink, as every panel has)
var _pasture: Node2D
var _pasture_key := []
var pasture_marks: Array = []   # Pens.marks as drawn: [{at, used, given, id}]
var pasture_drawn := 0          # how often the marks have been drawn, and read (for the checks)
var pasture_read := 0

func refresh_pasture(afresh := false) -> void:
	if _pasture == null or _camera == null or fight_view:   # (a bout or a vision is watched, not farmed)
		return
	var v := _view_tiles()
	var key := [world.time / (10 * Clock.MINUTE), world.structures_gen, world.structures.size(), world.entities.size(), Entity.roster_rev,
			world._pen_rev, world.map.ground_key(), v.position / PASTURE_LOOK, _camera.zoom.x]   # (not the view's size in tiles: it goes up and down one with every step)
	if afresh or key != _pasture_key:
		_pasture_key = key
		pasture_read += 1
		var now := Pens.marks(world, defs, v.grow(PASTURE_LOOK + 1))
		if now != pasture_marks:
			pasture_marks = now
			_pasture.queue_redraw()


## 1.5 (pen_numbers_setting): of the marks, those drawn: every one, or only the pens over their pasture.
func pasture_shown() -> Array:
	return pasture_marks if ScreenSettings.is_pen_numbers_on() else pasture_marks.filter(func(m): return int(m.used) > int(m.given))


func redraw_pasture() -> void:
	if _pasture != null:
		_pasture.queue_redraw()


func _draw_pasture() -> void:
	pasture_drawn += 1
	var f := UI.font(700)
	var fs := 32   # (drawn large and scaled down: whole at any zoom)
	var k := PASTURE_PX / fs
	for m in pasture_shown():
		var text := "%d/%d" % [int(m.used), int(m.given)]
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var box := Vector2(w + 44.0, 36.0)
		var bad: bool = int(m.used) > int(m.given)
		_pasture.draw_set_transform((m.at as Vector2) * T - box * 0.5 * k, 0.0, Vector2.ONE * k)
		_pasture.draw_rect(Rect2(Vector2.ZERO, box).grow(4.0), PASTURE_EDGE)
		_pasture.draw_rect(Rect2(Vector2.ZERO, box), Palette.PANEL)
		for b in [[12.0, 6.0, 14.0], [16.0, 16.0, 7.0], [20.0, 26.0, 14.0]]:   # a tuft of grass: foot x, tip x, tip y
			_pasture.draw_line(Vector2(b[0], 29.0), Vector2(b[1], b[2]), Palette.GOOD, 3.5)
		_pasture.draw_string(f, Vector2(36.0, 29.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Palette.DANGER if bad else Palette.TEXT)
	_pasture.draw_set_transform(Vector2.ZERO)


const GROUND_WASH := Color(0.36, 0.28, 0.2, 0.13)
const GROUND_KERB := Color(0.72, 0.7, 0.64, 0.55)
const GROUND_KERB_DARK := Color(0.25, 0.24, 0.22, 0.45)
const GROUND_PLANNED := Color(0.36, 0.28, 0.2, 0.07)   # 0.97: a move's new ground, fainter than the kept one

func _draw_grounds() -> void:
	for r: Rect2i in grounds_planned:   # 0.97: a move's new ground: the wash, and a line of pegs at its edge
		var pp := Rect2(Vector2(r.position * T), Vector2(r.size * T))
		_grounds.draw_rect(pp, GROUND_PLANNED)
		var pe := pp.grow(-1.5)
		var px := pe.position.x
		while px < pe.end.x - 1.0:
			_grounds.draw_rect(Rect2(Vector2(px, pe.position.y), Vector2(1, 1)), GROUND_KERB)
			_grounds.draw_rect(Rect2(Vector2(px, pe.end.y - 1.0), Vector2(1, 1)), GROUND_KERB)
			px += 6.0
		var py := pe.position.y + 6.0
		while py < pe.end.y - 6.0:
			_grounds.draw_rect(Rect2(Vector2(pe.position.x, py), Vector2(1, 1)), GROUND_KERB)
			_grounds.draw_rect(Rect2(Vector2(pe.end.x - 1.0, py), Vector2(1, 1)), GROUND_KERB)
			py += 6.0
	for r: Rect2i in grounds_drawn:
		var px := Rect2(Vector2(r.position * T), Vector2(r.size * T))
		_grounds.draw_rect(px, GROUND_WASH)
		var e := px.grow(-1.5)
		var x := e.position.x
		while x < e.end.x - 1.0:   # small stones every 4 px along the top and bottom...
			_grounds.draw_rect(Rect2(Vector2(x, e.position.y), Vector2(2, 1)), GROUND_KERB)
			_grounds.draw_rect(Rect2(Vector2(x, e.position.y + 1.0), Vector2(2, 1)), GROUND_KERB_DARK)
			_grounds.draw_rect(Rect2(Vector2(x, e.end.y - 2.0), Vector2(2, 1)), GROUND_KERB)
			_grounds.draw_rect(Rect2(Vector2(x, e.end.y - 1.0), Vector2(2, 1)), GROUND_KERB_DARK)
			x += 4.0
		var y := e.position.y + 4.0
		while y < e.end.y - 4.0:   # ...and down the sides
			_grounds.draw_rect(Rect2(Vector2(e.position.x, y), Vector2(1, 2)), GROUND_KERB)
			_grounds.draw_rect(Rect2(Vector2(e.position.x + 1.0, y), Vector2(1, 2)), GROUND_KERB_DARK)
			_grounds.draw_rect(Rect2(Vector2(e.end.x - 2.0, y), Vector2(1, 2)), GROUND_KERB)
			_grounds.draw_rect(Rect2(Vector2(e.end.x - 1.0, y), Vector2(1, 2)), GROUND_KERB_DARK)
			y += 4.0


## The area drawn for the home now (tiles), or an empty rect.
func home_line_rect() -> Rect2i:
	var home := String(_home_drawn[-1]) if not _home_drawn.is_empty() else ""
	for p in area_lines():
		if p.id == home:
			return p.area
	return Rect2i()


## Every village's ground drawn now: [{id, area, label, colour, home}] (for the checks).
func area_lines() -> Array:
	var out := []
	if _home_drawn.is_empty():
		return out
	var home := String(_home_drawn[-1])
	for i in _home_drawn.size() - 1:
		var p: Dictionary = _home_drawn[i]
		out.append({"id": p.id, "area": p.area, "label": p.label, "home": p.id == home, "colour": Borders.colour_of(world, p.id, home), "border": p.get("border", p.area), "band": p.get("band", false)})
	return out


## 0.79 (costs079): the layer's drawing, timed for the profiler (Prof: tools, and the phone's PERF view line).
func _draw_home_line_timed() -> void:
	var t := Prof.t()
	_draw_home_line()
	Prof.lap("draw home line", t)


func _draw_home_line() -> void:
	area_drawn = {"fill": 0, "line": 0, "border": 0, "band": 0}
	for p in area_lines():
		if (p.border as Rect2i) != (p.area as Rect2i):
			_draw_border(p.border, p.colour, p.home)
		if p.band:   # 0.85: a band's ground: the influence line only, no land border
			area_drawn.band += 1
			continue
		_draw_area(p.area, p.colour, p.home)


## 0.83.3 (the designer: "Palisade draws over the name of the village next to the border"): the names
## are a layer of their own over what is built (`_area_names`, after `_built` and the effects, under the
## people), redrawn with the lines. The ground's solid line reads "<Village> Border"; the dotted line
## of its reach (0.78, Culture.border) its own "<Village> Influence", drawn the same way where that line
## reaches into view. `area_labels` keeps what was drawn, for the checks: [{text, kind, at, id}].
var _area_names: Node2D
var area_labels: Array = []

func _draw_area_names() -> void:
	var v := Rect2(Vector2(_view_tiles().position * T), Vector2(_view_tiles().size * T)).grow(-2.0 * T)   # (the view in whole tiles runs a little past the screen)
	area_labels = []
	for p in area_lines():
		var nm := String(p.label)
		if nm == "":
			continue
		if (p.border as Rect2i) != (p.area as Rect2i):
			_area_name(p.border, "%s Influence" % (nm.substr(0, 1).to_upper() + nm.substr(1)), p.colour, p.home, v, "influence", String(p.id), 0.7)
		if not p.band:   # (0.85: a band has no land border to name)
			_area_name(p.area, "%s Border" % nm, p.colour, p.home, v, "border", String(p.id), 0.85)


## 0.78 (sim/systems/culture.gd): a village's border, its reach past its ground: a dotted line of its
## colour, fainter than the ground's own (0.83.3: named "<Village> Influence", `_draw_area_names`).
func _draw_border(r: Rect2i, col: Color, home: bool) -> void:
	area_drawn.border += 1
	var e := Rect2(Vector2(r.position * T), Vector2(r.size * T)).grow(-AREA_INSET)
	var c := [e.position, Vector2(e.end.x, e.position.y), e.end, Vector2(e.position.x, e.end.y)]
	var lc := Color(HOME_EDGE, 0.45) if home else Color(col, 0.55)
	for i in 4:
		_home_line.draw_dashed_line(c[i], c[(i + 1) % 4], Color(Palette.OUTLINE, 0.2), 3.0, 3.0)
		_home_line.draw_dashed_line(c[i], c[(i + 1) % 4], lc, 1.5, 3.0)


func _draw_area(r: Rect2i, col: Color, home: bool) -> void:
	var px := Rect2(Vector2(r.position * T), Vector2(r.size * T))
	area_drawn.line += 1   # (the line only: no fill inside it on this map, 0.72.1)
	var e := px.grow(-AREA_INSET)
	var c := [e.position, Vector2(e.end.x, e.position.y), e.end, Vector2(e.position.x, e.end.y)]
	if home:
		for i in 4:
			_home_line.draw_dashed_line(c[i], c[(i + 1) % 4], HOME_EDGE, 1.0, 6.0)
		for i in 4:   # the corners solid, so the line reads as a boundary even when only a corner shows
			var a: Vector2 = c[i]
			var to_next: Vector2 = (c[(i + 1) % 4] - a).normalized() * 8.0
			var to_prev: Vector2 = (c[(i + 3) % 4] - a).normalized() * 8.0
			_home_line.draw_line(a, a + to_next, HOME_EDGE, 1.0)
			_home_line.draw_line(a, a + to_prev, HOME_EDGE, 1.0)
	else:   # a banner's line: solid, on a faint dark edge so it reads over pale ground too
		_home_line.draw_rect(e, Color(Palette.OUTLINE, 0.3), false, 3.0)
		_home_line.draw_rect(e, Color(col, AREA_EDGE), false, 2.0)


## A line's name: just inside the top edge where it is in view, else the bottom edge; along it, as far
## left as the view lets it be read (a corner off the screen doesn't take the name with it). Drawn only
## where the rect reaches into the view.
func _area_name(r: Rect2i, name: String, col: Color, home: bool, v: Rect2, kind: String, id: String, alpha: float) -> void:
	var px := Rect2(Vector2(r.position * T), Vector2(r.size * T))
	if not px.intersects(v.grow(2.0 * T)) or px.encloses(v.grow(2.0 * T)):   # (no edge of it in sight: nothing to name)
		return
	var f := UI.font(600)
	var fs := UI.px(6)
	var w := f.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := clampf(maxf(px.position.x + 4.0, v.position.x), px.position.x + 4.0, maxf(px.position.x + 4.0, px.end.x - w - 4.0))
	var y := px.position.y + 4.0 + fs
	if y < v.position.y and px.end.y - 4.0 <= v.end.y:
		y = px.end.y - 5.0
	var at := Vector2(x, y)
	_area_names.draw_string_outline(f, at, name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(Palette.OUTLINE, 0.6))
	_area_names.draw_string(f, at, name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(Palette.ON_MAP if home else col.lerp(Palette.ON_MAP, 0.55), alpha))
	area_labels.append({"text": name, "kind": kind, "at": at, "id": id})


# --- paths (0.53, systems/paths.gd): their own layer, drawn over the ground near the player --------

const PATH_REACH := 44       # tiles from the player that paths are drawn within
var _paths: Node2D
var _paths_sig := ""
var _road_fam = null         # terrain index -> 1 where the ground is the map's own road or village earth (a path joins it)


## 1.7.2 (village_stutter; the designer: "still getting village stutter"): the whole layer was drawn again in one
## frame at every eighth tile walked and every path laid or worn: 40-60 ms on the phone in a cobbled village. It
## is in patches now, PATCH tiles a side, a node each, drawn only when what it shows has changed (`_patch_key`).
## Something changing, or the player coming on, sets a round going: every patch in reach is looked at, the
## nearest first, for at most PATCH_MS a frame, and one drawn a frame beyond those about the player. At a new
## day they are all drawn again in their turn; a season's new tiles, and a place come to at once, whole.
const PATCH := 8
const PATCH_MS := 1.0
const PATCH_NEAR := 2      # patches from the player's drawn the frame they are found changed
var _patches := {}         # patch -> [its node, its key when last drawn, the round that drew it whole]
var _patch_round: Array = []
var _patch_next := 0
var _patch_turn := 0       # rises with the day, and with all to be drawn again
var _patch_day := ""
var _paths_whole := true
var _path_on: Node2D       # the patch being drawn
var _crop_rects: Array[Rect2i] = []   # the fields with a crop in, as the round found them
var _soot: Node2D

func _refresh_paths() -> void:
	var pc: Vector2i = world.pc_entity().pos
	var mid := pc / PATCH
	var day := "%s %d" % [_land_season(), Imprint._turned]   # (1.6: once a day, for the turf and the soot)
	var sig := "%d %d %d %s" % [world.paths_rev, mid.x, mid.y, day]
	if sig == _paths_sig and not _paths_whole:
		if _patch_next < _patch_round.size():
			_paths_go_on(mid)
		return
	var whole := _paths_whole or _paths_sig == "" or not _patches.has(mid) or _atlas_n >= ATLAS_SLOTS or _atlas_season != _land_season()
	_paths_sig = sig
	_paths_whole = false
	if day != _patch_day or whole:
		_patch_day = day
		_patch_turn += 1
		_soot.queue_redraw()
		_crop_rects = []
		for s in world.structures:
			if s.get("crop") is Dictionary and not s.crop.is_empty():
				var fp: Array = defs.get_def("structures", String(s.type)).footprint
				_crop_rects.append(Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1])))
	if whole:
		_atlas_at.clear()   # (full, or a new season's tiles: begun again)
		_atlas_n = 0
		_atlas_season = _land_season()
	_patch_round = _patches_about(mid)
	_patch_next = 0
	for k in _patches.keys():
		if maxi(absi(k.x - mid.x), absi(k.y - mid.y)) > PATH_REACH / PATCH + 2:
			_patches[k][0].queue_free()
			_patches.erase(k)
	_paths_go_on(mid, whole)


static var _about: Array = []   # the steps to every patch in reach, the nearest first

static func _patches_about(mid: Vector2i) -> Array:
	if _about.is_empty():
		var r := ceili(float(PATH_REACH) / PATCH)
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				_about.append(Vector2i(x, y))
		_about.sort_custom(func(a, b): return a.length_squared() < b.length_squared() if a.length_squared() != b.length_squared() else a < b)
	return _about.map(func(d): return mid + d)


func _paths_go_on(mid: Vector2i, whole := false) -> void:
	var t := Time.get_ticks_usec()
	while _patch_next < _patch_round.size():
		var k: Vector2i = _patch_round[_patch_next]
		_patch_next += 1
		var near := maxi(absi(k.x - mid.x), absi(k.y - mid.y)) <= PATCH_NEAR
		var drew := false
		var box := Rect2i(k * PATCH, Vector2i(PATCH, PATCH)).intersection(Rect2i(0, 0, world.map.width, world.map.height))
		if box.size.x > 0 and box.size.y > 0 and k.x >= 0 and k.y >= 0:
			var key := _patch_key(box)
			var was = _patches.get(k)
			if was == null:
				var node := Node2D.new()
				node.draw.connect(_draw_patch.bind(node, box))
				_paths.add_child(node)
				was = [node, 0, -1]
				_patches[k] = was
			if int(was[1]) != key or int(was[2]) != _patch_turn:
				was[1] = key
				was[2] = _patch_turn
				was[0].queue_redraw()
				drew = true
		if not whole and ((drew and not near) or Time.get_ticks_usec() - t > int(PATCH_MS * 1000.0)):
			return


## What a patch shows that can change within a day: the paths and the plans on it and just round it, how worn
## they are, and the ground.
func _patch_key(box: Rect2i) -> int:
	var w: int = world.map.width
	var r := box.grow(1).intersection(Rect2i(0, 0, w, world.map.height))
	var key := 17
	var planned: bool = not world.path_plans.is_empty()
	for y in range(r.position.y, r.end.y):
		var row: int = y * w
		key = (key * 1000003) ^ hash(world.map.cells.slice(row + r.position.x, row + r.end.x))
		for i in range(row + r.position.x, row + r.end.x):
			var id = world.paths.get(i)
			if id != null:
				key = (key * 1000003) ^ (hash(id) + (i % w) * 16 + Paths.worn_smooth(world, defs, i))
			if planned and world.path_plans.has(i):
				key = (key * 1000003) ^ (hash(world.path_plans[i]) + (i % w) * 16 + 7)
	return key


## 0.79 (costs079): the layer's drawing, timed for the profiler (Prof: tools, and the phone's PERF view line).
func _draw_patch(node: Node2D, box: Rect2i) -> void:
	var t := Prof.t()
	_path_on = node
	if TileArt.has_sheets():
		_draw_turf(box, _land_season())
		_draw_wild(box, _land_season())
	_draw_ways(box)
	if _atlas_dirty:
		_atlas_dirty = false
		_atlas_up.call_deferred()   # (once a frame, after every patch of it is drawn)
	Prof.lap("draw paths", t)


var _atlas_up_at := -1

func _atlas_up() -> void:
	if _atlas_up_at == Engine.get_process_frames() and not _atlas_dirty and _atlas_n == _atlas_sent:
		return
	var t := Prof.t()
	_atlas_up_at = Engine.get_process_frames()
	_atlas_sent = _atlas_n
	_atlas_tex.update(_atlas_img)
	Prof.lap("draw paths atlas", t)


var _atlas_sent := -1


## 1.0 (perf_final): the paths layer drew each tile with its own texture, so nothing batched: at
## Hearthfold ~450 of the frame's ~670 draw calls. Every tile it draws is copied once into one atlas
## (TileArt.source_image) and drawn as a region of it, so the layer is a draw call or two. Exact: the
## same pixels at the same places, nearest filtering. A tile not made by TileArt._kept, or the atlas
## full, is drawn as before.
const ATLAS_PX := 1024
const ATLAS_PITCH := T + 2   # a tile with a pixel of its own edge round it, so no sampling between pixels reaches its neighbour
const ATLAS_ROW := ATLAS_PX / ATLAS_PITCH
const ATLAS_SLOTS := ATLAS_ROW * ATLAS_ROW
var _atlas_img: Image
var _atlas_tex: ImageTexture
var _atlas_at := {}        # tile texture -> its corner in the atlas (pixels)
var _atlas_n := 0
var _atlas_dirty := false
var _atlas_season := ""

func _path_tex(tex: Texture2D, at: Vector2, tint := Color.WHITE) -> void:
	var o = _atlas_at.get(tex)
	if o == null and _atlas_n < ATLAS_SLOTS:
		var img: Image = TileArt.source_image(tex)
		if img != null and img.get_width() == T and img.get_height() == T:
			if _atlas_img == null:
				_atlas_img = Image.create(ATLAS_PX, ATLAS_PX, false, Image.FORMAT_RGBA8)
				_atlas_tex = ImageTexture.create_from_image(_atlas_img)
			if img.get_format() != Image.FORMAT_RGBA8:
				img = img.duplicate()
				img.convert(Image.FORMAT_RGBA8)
			var c := Vector2i((_atlas_n % ATLAS_ROW) * ATLAS_PITCH, (_atlas_n / ATLAS_ROW) * ATLAS_PITCH)
			o = c + Vector2i.ONE
			_atlas_img.blit_rect(img, Rect2i(0, 0, T, T), o)
			for i in T:   # (the edge, copied out a pixel)
				_atlas_img.set_pixel(c.x + 1 + i, c.y, img.get_pixel(i, 0))
				_atlas_img.set_pixel(c.x + 1 + i, c.y + T + 1, img.get_pixel(i, T - 1))
				_atlas_img.set_pixel(c.x, c.y + 1 + i, img.get_pixel(0, i))
				_atlas_img.set_pixel(c.x + T + 1, c.y + 1 + i, img.get_pixel(T - 1, i))
			_atlas_img.set_pixel(c.x, c.y, img.get_pixel(0, 0))
			_atlas_img.set_pixel(c.x + T + 1, c.y, img.get_pixel(T - 1, 0))
			_atlas_img.set_pixel(c.x, c.y + T + 1, img.get_pixel(0, T - 1))
			_atlas_img.set_pixel(c.x + T + 1, c.y + T + 1, img.get_pixel(T - 1, T - 1))
			_atlas_at[tex] = o
			_atlas_n += 1
			_atlas_dirty = true
	if o == null:
		_path_on.draw_texture(tex, at, tint)
	else:
		_path_on.draw_texture_rect_region(_atlas_tex, Rect2(at, Vector2(T, T)), Rect2(Vector2(o), Vector2(T, T)), tint)


## 1.6 (land_shows_kind, soot_and_noise): what the beasts have grazed short, under the paths.
func _draw_turf(box: Rect2i, season: String) -> void:
	var m = world.map
	for t in Imprint.turf(world, defs):
		var pens: Rect2i = t[0]
		var r := pens.grow(int(t[1]))
		if not r.intersects(box):
			continue
		for y in range(maxi(box.position.y, r.position.y), mini(box.end.y, r.end.y)):
			for x in range(maxi(box.position.x, r.position.x), mini(box.end.x, r.end.x)):
				var p := Vector2i(x, y)
				var out := maxi(maxi(pens.position.x - x, x - pens.end.x + 1), maxi(pens.position.y - y, y - pens.end.y + 1))
				if out == int(t[1]) and TileArt.variant(x, y) % 3 == 0:
					continue   # (a ragged edge)
				if not world.paths.has(y * m.width + x) and m.terrain_at(p) in ["grass", "meadow", "fescue"]:
					var bare := clampi(roundi(float(t[2]) * 4.0 + (0.5 if out <= 1 else -0.5)) - int(out == int(t[1])), 0, 3) if float(t[2]) > 0.0 else 0
					var tex := TileArt.turf_tile(p, bare, season)
					if tex != null:
						_path_tex(tex, Vector2(p * T))


## 1.6 (land_shows_kind, systems/gone_wild.gd): what has come up by itself: herbs and dye plants where they've run
## wild, flowers along the fields with a crop in (neither in the cold), and glowing mushrooms on ground with a
## little magic in it. A tile's own number says whether it has any, so they stay put.
const WILD_AS := {"gather_woundwort": "woundwort", "gather_woad": "woad", "gather_weld": "weld", "dig_madder": "madder"}

func _draw_wild(box: Rect2i, season: String) -> void:
	var m = world.map
	var land := Rect2i(0, 0, m.width, m.height)
	var warm := season.begins_with("spring") or season.begins_with("summer")
	var cs: int = Imprint.Land.cell_size(defs)
	var b := box.intersection(land)
	for cy in range(b.position.y / cs, (b.end.y - 1) / cs + 1):
		for cx in range(b.position.x / cs, (b.end.x - 1) / cs + 1):
			var cell: int = cy * Imprint.Land.STRIDE + cx
			var grown := []   # [kind, share of its ground's tiles, the ground's tag]
			if warm:
				for pid in WILD_AS:
					var v := GoneWild.wild(world, pid, cell)
					if v >= 0.1:
						grown.append([WILD_AS[pid], v * 0.5, String(Imprint.Land.spec(defs, pid)[0])])
			if season.begins_with("autumn") or season.begins_with("spring"):
				var g := GoneWild.glow(world, defs, Vector2i(cx * cs + cs / 2, cy * cs + cs / 2))
				if g > 0.1:
					grown.append(["glow", g * 0.25, "floor"])
			if grown.is_empty():
				continue
			for p in _tiles_in(Rect2i(cx * cs, cy * cs, cs, cs).intersection(b)):
				if world.paths.has(p.y * m.width + p.x) or world.structure_at(p) != null:
					continue
				var h := absi(hash(p)) % 1000
				var gr: Array = grown[h % grown.size()]
				if float(h / 10 % 100) / 100.0 < float(gr[1]) and m.has_tag(p, String(gr[2])):
					_path_tex(TileArt.wild_tile(String(gr[0]), h % 4, season), Vector2(p * T))
	if not warm:
		return
	for r in _crop_rects:
		if not r.grow(1).intersects(box):
			continue
		for p in _tiles_in(r.grow(1).intersection(b)):
			var h := absi(hash(p)) % 1000
			if h < 350 and not r.has_point(p) and m.terrain_at(p) in ["grass", "meadow"] and not world.paths.has(p.y * m.width + p.x) and world.structure_at(p) == null:
				_path_tex(TileArt.wild_tile("field", h % 4, season), Vector2(p * T))


func _tiles_in(r: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			out.append(Vector2i(x, y))
	return out


## ...and the soot about a smelter that has been burning, over them: one picture each, as dark as it is sooty.
func _draw_soot() -> void:
	if not TileArt.has_sheets():
		return
	for s in world.structures:
		if not s.has("soot") or int(s.soot[0]) < 50:
			continue
		var fp: Array = defs.get_def("structures", String(s.type)).footprint
		var size := Vector2i(int(fp[0]), int(fp[1]))
		var r := Rect2i(Vector2i(int(s.pos[0]), int(s.pos[1])), size).grow(Imprint.SOOT_REACH)
		_soot.draw_texture_rect(TileArt.soot_stain(size, Imprint.SOOT_REACH), Rect2(r.position * T, r.size * T), false,
				Color(1, 1, 1, float(s.soot[0]) / 1000.0))


func _draw_ways(box: Rect2i) -> void:
	if world.paths.is_empty() and world.path_plans.is_empty():
		return
	var m = world.map
	_ensure_road_fam()
	var season: String = _land_season()
	var w: int = m.width
	var h: int = m.height
	# 0.93: a planned tile ("Plan a path as I walk") is its path drawn faint, under any laid one
	if not world.path_plans.is_empty():
		for pp in _tiles_in(box):
			var i: int = pp.y * w + pp.x
			if world.path_plans.has(i) and not world.paths.has(i):
				var ptex := TileArt.path_tile(defs, String(world.path_plans[i]), pp, 0, season, 0)
				if ptex != null:
					_path_tex(ptex, Vector2(pp * T), PLAN_TINT)
	if world.paths.is_empty():
		return
	# 0.54.2 (playtest: "the tiles don't 'line up' with the existing map roads"): the map's own
	# earth beside a path is drawn again over the terrain with the path counted as more of it,
	# so a road runs into a path as into more road, with no grassy bank between. Only the road
	# tiles touching a path, and only where that takes a bank away.
	var near: Array[Vector2i] = []
	for p in _tiles_in(box):
		if world.paths.has(p.y * w + p.x):
			near.append(p)
		if _road_fam[m.cells[p.y * w + p.x]] != 1:
			continue
		for d: Vector2i in _AROUND:
			var q := p + d
			if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and world.paths.has(q.y * w + q.x):
				var rt := road_tile_at(p, season)
				if rt != null:
					_path_tex(rt, Vector2(p * T))
				break
	for p in near:
		var i: int = p.y * w + p.x
		var tex := TileArt.path_tile(defs, String(world.paths[i]), p, _path_mask(p, w, h), season, _solid_sides(p, w, h), Paths.worn_smooth(world, defs, i))
		if tex != null:
			_path_tex(tex, Vector2(p * T))


const PLAN_TINT := Color(1, 1, 1, 0.4)   # 0.93: a planned path, faint
const _AROUND := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]


## 0.54.2: the tile a road (or village earth) at `p` is drawn with over the terrain while a path
## beside it takes a bank away (its mask counting paths as road: `_path_mask`, the very rule the
## path's own tile joins it by), in its season; null where the terrain's own tile already serves.
func road_tile_at(p: Vector2i, season := "") -> ImageTexture:
	var m = world.map
	var w: int = m.width
	var h: int = m.height
	if not m.in_bounds(p) or world.paths.is_empty():
		return null
	_ensure_road_fam()
	if _road_fam[m.cells[p.y * w + p.x]] != 1:
		return null
	var joined := _path_mask(p, w, h)
	if joined == _road_mask(p, w, h):
		return null
	if season == "":
		season = _land_season()
	return TileArt.joined_tile(defs, m, p, joined, season)


## The road's own banks, as the terrain was painted (`TileArt._mask` over the dirt family alone).
func _road_mask(p: Vector2i, w: int, h: int) -> int:
	var c: PackedByteArray = world.map.cells
	var n: bool = p.y > 0 and _road_fam[c[(p.y - 1) * w + p.x]] != 1
	var s: bool = p.y < h - 1 and _road_fam[c[(p.y + 1) * w + p.x]] != 1
	var e: bool = p.x < w - 1 and _road_fam[c[p.y * w + p.x + 1]] != 1
	var wst: bool = p.x > 0 and _road_fam[c[p.y * w + p.x - 1]] != 1
	var mk := (1 if n else 0) | (2 if e else 0) | (4 if s else 0) | (8 if wst else 0)
	if not n and not e and p.y > 0 and p.x < w - 1 and _road_fam[c[(p.y - 1) * w + p.x + 1]] != 1:
		mk |= 16
	if not s and not e and p.y < h - 1 and p.x < w - 1 and _road_fam[c[(p.y + 1) * w + p.x + 1]] != 1:
		mk |= 32
	if not s and not wst and p.y < h - 1 and p.x > 0 and _road_fam[c[(p.y + 1) * w + p.x - 1]] != 1:
		mk |= 64
	if not n and not wst and p.y > 0 and p.x > 0 and _road_fam[c[(p.y - 1) * w + p.x - 1]] != 1:
		mk |= 128
	return mk


## 0.54.2: the sides (N 1, E 2, S 4, W 8) of a path tile where solid earth meets it: the map's
## road or village earth, or an earth path. A trodden path firms up toward them (`path_tile`).
func _solid_sides(p: Vector2i, w: int, h: int) -> int:
	var mk := 0
	if p.y > 0 and _solid(p.x, p.y - 1, w):
		mk |= 1
	if p.x < w - 1 and _solid(p.x + 1, p.y, w):
		mk |= 2
	if p.y < h - 1 and _solid(p.x, p.y + 1, w):
		mk |= 4
	if p.x > 0 and _solid(p.x - 1, p.y, w):
		mk |= 8
	return mk


func _solid(x: int, y: int, w: int) -> bool:
	var i := y * w + x
	if world.paths.has(i):
		var look := TileArt.path_look(defs, String(world.paths[i]))
		return String(look.get("blob", "")) == "dirt" and float(look.get("alpha", 1.0)) >= 1.0   # (0.95: a forest path's look has no blob)
	return _road_fam[world.map.cells[i]] == 1


func _ensure_road_fam() -> void:
	if _road_fam != null:
		return
	_road_fam = PackedByteArray()
	for tid in world.map.terrain_ids:
		var look: Dictionary = TileArt.TERRAIN.get(TileArt.look_id(defs.get_def("terrain", tid)), {})
		_road_fam.append(1 if String(look.get("blob", "")) == "dirt" else 0)


## _mask's bits for a path tile: a neighbour with no path and no road of the map's is "other".
func _path_mask(p: Vector2i, w: int, h: int) -> int:
	_ensure_road_fam()
	var n := p.y > 0 and not _joins(p.x, p.y - 1, w)
	var s := p.y < h - 1 and not _joins(p.x, p.y + 1, w)
	var e := p.x < w - 1 and not _joins(p.x + 1, p.y, w)
	var wst := p.x > 0 and not _joins(p.x - 1, p.y, w)
	var mk := (1 if n else 0) | (2 if e else 0) | (4 if s else 0) | (8 if wst else 0)
	if not n and not e and p.y > 0 and p.x < w - 1 and not _joins(p.x + 1, p.y - 1, w):
		mk |= 16
	if not s and not e and p.y < h - 1 and p.x < w - 1 and not _joins(p.x + 1, p.y + 1, w):
		mk |= 32
	if not s and not wst and p.y < h - 1 and p.x > 0 and not _joins(p.x - 1, p.y + 1, w):
		mk |= 64
	if not n and not wst and p.y > 0 and p.x > 0 and not _joins(p.x - 1, p.y - 1, w):
		mk |= 128
	return mk


func _joins(x: int, y: int, w: int) -> bool:
	var i := y * w + x
	return world.paths.has(i) or _road_fam[world.map.cells[i]] == 1


## 0.35: a tile the world changed (Work.work_out). 0.55: the plan takes the change (a chunk
## painted later paints it), and the chunk it is in, if painted, is changed in place. As
## `TileArt.paint_cell`, only ground without banks (a blob's edges would need its neighbours too).
func repaint_tile(p: Vector2i) -> void:
	_spent_sig = ""
	if _paint_plan.is_empty() or not world.map.in_bounds(p):
		return
	var t: int = world.map.cells[p.y * world.map.width + p.x]
	if TileArt.has_banks(defs, world.map.terrain_ids[t]) or _banked_near(p):
		_repaint_banked(p)   # 0.73: a broken ford is the river's open water, banks and all
		return
	var coords: PackedInt32Array = _paint_plan.coords
	var cc := TileArt.cleared_coord(_paint_plan, defs, p) if _is_cleared(p) else -1   # 0.91.1: stumps grubbed out: the wood's floor
	coords[p.y * world.map.width + p.x] = cc if cc >= 0 else (TileArt.variant(p.x, p.y) & (TileArt.VARIANTS - 1)) | (t << 16)
	_paint_plan["coords"] = coords
	var lay = _chunks.get(Vector2i(p.x / CHUNK, p.y / CHUNK))
	if lay != null:
		if cc >= 0:
			lay.set_cell(p, 0, Vector2i(cc & 0xffff, cc >> 16))
		else:
			TileArt.paint_cell(lay, defs, world.map, p)


## 0.91.1 (playtest: "Grubbed out stump tiles without a path are plain green, give them the same
## seasonal texture as the tree tiles"): the tiles the world grubbed out (the homestead's `worked`
## list: the last word on a tile a terrain some `clear` process of the woods or the thicket leaves,
## and that tile that terrain still), drawn as the wood's floor (TileArt.CLEARED). Read when the
## terrain is planned and when a tile is worked out; nothing a frame.
const NOT_WOOD := ["spoil", "path", "rubble"]   # 1.3.2: ground that turns to grass with no trees grubbed out of it (1.6: rubble picked clean)

func _cleared_tiles() -> Array:
	var out := []
	var home = world.entities.get(world.homestead)
	if home == null or world.map == null:
		return out
	var into := _clears_into()
	if into.is_empty():
		return out
	var last := {}
	for w in home.ai.get("worked", []):
		var bits := String(w).split(",")
		if bits.size() == 3:
			var q := Vector2i(int(bits[0]), int(bits[1]))
			last[q] = "" if bits[2] == "grass" and String(last.get(q, "")) in NOT_WOOD else bits[2]   # 1.3.2: a pit healed, or an old road taken up, was never a wood
	for q in last:
		if into.has(String(last[q])) and world.map.in_bounds(q) and world.map.terrain_at(q) == String(last[q]):
			out.append(q)
	return out


func _is_cleared(p: Vector2i) -> bool:
	var home = world.entities.get(world.homestead)
	if home == null:
		return false
	var key := "%d,%d," % [p.x, p.y]
	var list: Array = home.ai.get("worked", [])
	for i in range(list.size() - 1, -1, -1):
		if String(list[i]).begins_with(key):
			var to := String(list[i]).substr(key.length())
			if to == "grass":   # 1.3.2 (old_road)
				for j in range(i - 1, -1, -1):
					if String(list[j]).begins_with(key):
						if String(list[j]).substr(key.length()) in NOT_WOOD:
							return false
						break
			return _clears_into().has(to) and world.map.terrain_at(p) == to
	return false


## The terrains grubbing leaves behind: `clears_to` of a `clear` process on wooded ground (forest, berries).
var _into := {}
func _clears_into() -> Dictionary:
	if _into.is_empty():
		_into["-"] = true   # (worked out once; "-" is no terrain)
		for pid in defs.ids("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if d.has("clears_to") and String(d.get("requires", {}).get("terrain_tag", "")) in ["forest", "berries"]:
				_into[String(d.clears_to)] = true
	return _into


## 0.73: whether any neighbour of `p` has banks (its edge looks at `p`).
func _banked_near(p: Vector2i) -> bool:
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var q: Vector2i = p + Vector2i(dx, dy)
			if (dx != 0 or dy != 0) and world.map.in_bounds(q) and TileArt.has_banks(defs, world.map.terrain_ids[world.map.cells[q.y * world.map.width + q.x]]):
				return true
	return false


## 0.73 (playtest: "Breaking up the ford doesn't change the icons to water"): a changed tile among
## banks, with its neighbours, planned again (TileArt.replan_cells) and painted in the chunks that
## are up; a new banked look remakes the atlas, so every chunk takes it and the season is re-dressed.
func _repaint_banked(p: Vector2i) -> void:
	var cells := []
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			cells.append(p + Vector2i(dx, dy))
	if TileArt.replan_cells(_paint_plan, defs, world.map, cells):
		_tile_set = _paint_plan.tile_set
		for k in _chunks:
			_chunks[k].tile_set = _tile_set
		_dressed = "[]"
		_dress_land()   # 1.3.2 (summer_flash): now, not at the next look: the whole land showed in summer for a frame
	var coords: PackedInt32Array = _paint_plan.coords
	for q in cells:
		if not world.map.in_bounds(q):
			continue
		if _is_cleared(q):   # 0.91.1: replanned as plain ground: the cleared look again
			var cq := TileArt.cleared_coord(_paint_plan, defs, q)
			if cq >= 0:
				coords[q.y * world.map.width + q.x] = cq
		var lay = _chunks.get(Vector2i(q.x / CHUNK, q.y / CHUNK))
		if lay != null:
			var c: int = coords[q.y * world.map.width + q.x]
			lay.set_cell(q, 0, Vector2i(c & 0xffff, c >> 16))


## The terrain planned afresh from the map (every tile's look and the atlas), every chunk
## painted again from it.
func draw_terrain() -> void:
	_first_paint()


## 0.42: the first painting is only the ground around the player. 0.55 (a 4x map: the whole
## map's layer was 130-200 MB and a second of painting): only ever the ground near the view, in
## chunks of CHUNK x CHUNK tiles, each its own TileMapLayer over the one atlas: the chunks the
## view touches at once, those within PAINT_AHEAD of it a few a frame (`paint_more`, nearest
## first), and a chunk let go once it is KEEP_AROUND from the view. The plan (where each tile's
## look sits in the atlas, worked out for the whole map at once, so the atlas is the same) stays.
const ATLAS_CACHE := "user://cache/atlas"
const CHUNK := 32
const PAINT_AHEAD := 24        # tiles round the view painted ahead of need
const KEEP_AROUND := 56        # tiles round the view a painted chunk is kept within
const CHUNKS_A_FRAME := 2      # chunks ahead of need painted in a frame
var _paint_plan := {}


var planned := {}   # 0.55: TileArt.plan_coords made on the loading thread (main), used once


func _first_paint() -> void:
	_paint_plan = TileArt.plan(defs, world.map, planned)
	planned = {}
	var cleared := _cleared_tiles()   # 0.91.1: grubbed ground drawn as the wood's floor
	if not cleared.is_empty():
		var coords: PackedInt32Array = _paint_plan.coords
		for q in cleared:
			var cq := TileArt.cleared_coord(_paint_plan, defs, q)
			if cq >= 0:
				coords[q.y * world.map.width + q.x] = cq
		_paint_plan["coords"] = coords
	_tile_set = _paint_plan.tile_set
	for k in _chunks:
		_chunks[k].queue_free()
	_chunks = {}
	_paint_chunks(DisplayServer.get_name() == "headless")   # (the checks have no frames to spread it over)
	_dressed = "[]"
	_spent_sig = ""


## The chunks near the view, painted and let go; true while some within PAINT_AHEAD are still
## to paint (main calls it every frame).
func paint_more() -> bool:
	if _terrain == null or _paint_plan.is_empty():
		return false
	return _paint_chunks(false)


func _paint_chunks(all_ahead: bool) -> bool:
	var view := _view_tiles()
	var keep := _chunk_span(view.grow(KEEP_AROUND))
	for k in _chunks.keys():
		if not keep.has_point(k):
			_chunks[k].queue_free()
			_chunks.erase(k)
	var seen := _chunk_span(view.grow(1))
	for cy in range(seen.position.y, seen.end.y):
		for cx in range(seen.position.x, seen.end.x):
			if not _chunks.has(Vector2i(cx, cy)):
				_paint_chunk(Vector2i(cx, cy))   # on screen: now, whatever it costs
			elif _chunks[Vector2i(cx, cy)].rendering_quadrant_size != _quadrant:
				_chunks[Vector2i(cx, cy)].rendering_quadrant_size = _quadrant   # 0.61: on screen, now
	var requad := 0   # 0.61: the rest at dusk and dawn a few a frame (each is its quadrants made afresh)
	for k in _chunks:
		if requad < QUADRANTS_A_FRAME and _chunks[k].rendering_quadrant_size != _quadrant:
			_chunks[k].rendering_quadrant_size = _quadrant
			requad += 1
	var ahead := _chunk_span(view.grow(PAINT_AHEAD))
	var todo := []
	var mid := Vector2(view.get_center()) / CHUNK
	for cy in range(ahead.position.y, ahead.end.y):
		for cx in range(ahead.position.x, ahead.end.x):
			if not _chunks.has(Vector2i(cx, cy)):
				todo.append([(Vector2(cx + 0.5, cy + 0.5) - mid).length_squared(), cx, cy])
	todo.sort()
	var n := 0
	for t in todo:
		if not all_ahead and n >= CHUNKS_A_FRAME:
			return true
		_paint_chunk(Vector2i(t[1], t[2]))
		n += 1
	return false


func _paint_chunk(k: Vector2i) -> void:
	var lay := TileMapLayer.new()
	lay.tile_set = _tile_set
	lay.rendering_quadrant_size = _quadrant
	TileArt.paint_rect(lay, _paint_plan, world.map, Rect2i(k * CHUNK, Vector2i(CHUNK, CHUNK)))
	_terrain.add_child(lay)
	_chunks[k] = lay


## The chunks (as a rect of chunk coordinates, within the map) a rect of tiles touches.
func _chunk_span(r: Rect2i) -> Rect2i:
	var nx: int = (world.map.width + CHUNK - 1) / CHUNK
	var ny: int = (world.map.height + CHUNK - 1) / CHUNK
	var x0 := clampi(floori(r.position.x / float(CHUNK)), 0, nx)
	var y0 := clampi(floori(r.position.y / float(CHUNK)), 0, ny)
	var x1 := clampi(floori((r.end.x - 1) / float(CHUNK)) + 1, 0, nx)
	var y1 := clampi(floori((r.end.y - 1) / float(CHUNK)) + 1, 0, ny)
	return Rect2i(x0, y0, maxi(0, x1 - x0), maxi(0, y1 - y0))


## 0.55: the tiles on screen (the camera's, as drawn; before there is one, round the player at
## the zoom it will have).
func _view_tiles() -> Rect2i:
	var size := Vector2(1200, 1200)
	if is_inside_tree():
		size = get_viewport_rect().size
	var z := Vector2.ONE * float(ZOOMS[zoom_index])
	var c: Vector2
	if _camera != null and _camera.is_inside_tree():
		z = _camera.zoom
		c = _camera.get_screen_center_position() / T
	else:
		var pc = world.pc_entity()
		c = (Vector2(pc.pos) + Vector2(0.5, 0.5)) if pc != null and pc.pos != null else Vector2(world.map.width, world.map.height) * 0.5
	var h: Vector2 = size / z * 0.5 / T
	var p0 := Vector2i(floori(c.x - h.x), floori(c.y - h.y))
	var p1 := Vector2i(ceili(c.x + h.x), ceili(c.y + h.y))
	return Rect2i(p0, p1 - p0)


## (for the checks) how many terrain cells are painted, and how many chunks.
func painted() -> Vector2i:
	var cells := 0
	for k in _chunks:
		cells += _chunks[k].get_used_cells().size()
	return Vector2i(cells, _chunks.size())


## Where the character is drawn: between tiles while walking.
func pc_screen_pos() -> Vector2:
	return screen_pos(world.pc_entity())


## 0.31+: a spell's flourish where it landed (map_fx draws it for a second or two).
## 0.57: a field just quickened, its motes over it (map_fx).
## 0.95: the fields' and plantings' marks read again now (map_fx.refresh_marks), as time stops.
func refresh_marks() -> void:
	if _fx != null:
		_fx.refresh_marks()


func quicken_fx(field_id: int) -> void:
	for s in world.structures:
		if int(s.id) == field_id:
			var fp: Array = defs.get_def("structures", String(s.type)).footprint
			_fx.quickened(Rect2(Vector2(int(s.pos[0]), int(s.pos[1])) * T, Vector2(int(fp[0]), int(fp[1])) * T))
			return


## 0.68: `from` the caster (a bolt flies from them to `id` and leaves its trail first: the spell's
## `trail`), `paid_by` whoever paid a dark casting's price (a sickly thread from them to the caster);
## everything in the spell's `glow`.
## 0.95: a sung weapon's blow: a quick green-gold glint on the one struck (view/map_fx.gd "sung").
func sung_glint(id: int) -> void:
	var e = world.entities.get(id)
	if e != null and e.pos != null:
		_fx.burst(screen_pos(e), "sung", Color(0.78, 0.85, 0.42), Color(0.75, 0.9, 0.45))


## 0.99.1: the caster gathering a spell's light before it is cast (main._cast_shown): its afterglow,
## twice over the wind-up, in the spell's own light.
func cast_windup(id: int, spell: String) -> void:
	if not defs.has("spells", spell):
		return
	var sd: Dictionary = defs.get_def("spells", spell)
	var glow := Color(String(sd.glow)) if sd.has("glow") else Color(1.0, 0.6, 0.25)
	var col := Color(String(sd.colour)) if sd.has("colour") else glow
	var style := String(MapFx.variant(defs, spell)[2])
	_fx.afterglow(id, glow, col, style)
	get_tree().create_timer(0.6).timeout.connect(func(): if is_instance_valid(_fx): _fx.afterglow(id, glow, col, style))


func spell_burst(id: int, spell: String, from := -1, paid_by := -1) -> void:
	var e = world.entities.get(id)
	if e == null or e.pos == null or not defs.has("spells", spell):
		return
	var sd: Dictionary = defs.get_def("spells", spell)
	var glow := Color(String(sd.glow)) if sd.has("glow") else Color(0, 0, 0, 0)
	var at := screen_pos(e)
	var delay := 0.0
	var caster = world.entities.get(from) if from >= 0 and from != id else null
	var looks: Array = MapFx.variant(defs, spell)   # 0.86: [trail, splash, afterglow], the spell's own (view/map_fx.gd)
	var col := Color(String(sd.colour)) if sd.has("colour") else Color(0, 0, 0, 0)
	if caster != null and caster.pos != null:   # 0.86: every spell cast on another flies to them (was bolts only)
		var trail := String(sd.get("trail", looks[0]))
		_fx.flight(screen_pos(caster), at, trail, glow if glow.a > 0.0 else col)
		delay = 0.12 if trail == "flash" else MapFx.FLIGHT_SECONDS
	var who_cast = world.entities.get(from) if from >= 0 else e
	if who_cast != null and who_cast.pos != null:
		_fx.afterglow(int(who_cast.id), glow if glow.a > 0.0 else Color(1.0, 0.6, 0.25), col, String(looks[2]))   # 0.86: on the caster
	var payer = world.entities.get(paid_by) if paid_by >= 0 else null
	var by = caster if caster != null else world.entities.get(from)
	if payer != null and payer.pos != null and by != null and by.pos != null and payer != by:
		var dark: String = ""
		for sid in defs.ids("spells"):   # the dark art's own light (data), else the spell's
			if String(defs.get_def("spells", sid).get("kind", "")) == "art":
				dark = sid
				break
		_fx.flight(screen_pos(payer), screen_pos(by), "drain", Color(String(defs.get_def("spells", dark).glow)) if dark != "" else glow)
	_fx.burst(at, String(sd.get("effect", {}).get("type", "")), col, glow, delay, String(looks[1]))   # 0.42: a spell's own colour (0.86: and its splash)


func screen_pos(e) -> Vector2:
	if e.kind == "animal" or e.kind == "child" or e.ai.has("undead"):
		var k := animal_step(e)
		if k < 1.0:
			var f: Array = e.ai.step_from
			return (Vector2(int(f[0]), int(f[1])) + Vector2(0.5, 0.5)).lerp(Vector2(e.pos) + Vector2(0.5, 0.5), k) * T
	var at := Vector2(e.pos) + Vector2(0.5, 0.5)
	if e.action != null and e.action.type == "walk" and not e.action.path.is_empty():
		var next := Vector2(e.action.path[0][0], e.action.path[0][1]) + Vector2(0.5, 0.5)
		at = at.lerp(next, Movement.step_fraction(world, defs, e))
	return at * T


## 0.84: a child's stage as a number (0 baby, 1 child, 2 youth); a child who died, theirs then.
func _young_stage(e) -> int:
	if e.ai.has("young"):
		return int(e.ai.young)
	var st: String = Children.stage(world, defs, e)
	return 0 if st == "baby" else (1 if st == "child" else 2)


## 0.50.3: how far through its step an animal is (0..1), from the sim's `ai.step_from`,
## `step_at` and `step_pace`; 1 when it is not stepping, or the step is not to a neighbour
## (set down somewhere: drawn there at once).
func animal_step(e) -> float:
	var f = e.ai.get("step_from")
	if not (f is Array) or e.pos == null:
		return 1.0
	if maxi(absi(int(f[0]) - e.pos.x), absi(int(f[1]) - e.pos.y)) != 1:
		return 1.0
	var pace := float(e.ai.get("step_pace", 60))
	return clampf(float(world.time - int(e.ai.get("step_at", 0))) / maxf(1.0, pace), 0.0, 1.0)


## Which way someone faces: the way they're walking (or the d-pad is pointing); kept
## once they stop. -1 left, 1 right, 0 unchanged.
func facing(e) -> int:
	if e.action != null and e.action.type == "walk":
		var dx := 0
		if not e.action.path.is_empty():
			dx = int(e.action.path[0][0]) - e.pos.x
		elif e.action.has("dir"):
			dx = int(e.action.dir[0])
		return signi(dx)
	return 0


## The person (not the player character) on or right next to a tapped tile, or null.
func person_at(tile: Vector2i):
	return _nearest(tile, false)


## The person or animal (not the player character) on or right next to a tapped tile,
## or null: what a tap on the map reaches (slice 3).
func entity_at(tile: Vector2i):
	return _nearest(tile, true)


## Everyone and every animal standing on the very tile `e` is on, `e` first (0.29: so a
## tap on a heap of them can ask which was meant).
func together_with(e) -> Array:
	var out := [e]
	for id in _people:
		var o = world.entities.get(id)   # 0.92.1: gone since the count
		if o != null and o != e and o.pos != null and o.pos == e.pos and shown_on_map(o):
			out.append(o)
	return out


## The picture the map is showing for someone (for lists that name them).
func picture_of(id: int) -> Texture2D:
	return _people[id].texture if _people.has(id) else null


func _nearest(tile: Vector2i, animals_too: bool):
	var best = null
	var best_d := 1.6
	for id in _people:
		var e = world.entities.get(id)   # 0.92.1: gone since the count
		if e == null or e.pos == null or (e.kind == "animal" and not animals_too) or not shown_on_map(e):
			continue
		var d: float = (Vector2(e.pos) - Vector2(tile)).length()
		if d < best_d:
			best = e
			best_d = d
	return best


## A hit: the sprite is tinted for a moment (refresh reads _flash_until).
func flash(id: int) -> void:
	if id == world.pc or _people.has(id):
		_flash_until[id] = Time.get_ticks_msec() + FLASH_MS


var _own_home := ""   # 0.83.2: name_colour's own village, worked out once a game moment
var _own_at := -1


## The name's colour: red for a living hostile, green for an ally in a fight. 0.83.2 (the designer:
## Drogo of the homestead, out raiding Lindenthorpe, was red beside him): red is for what is hostile to
## you (Combat.hostile_to: going for you, raiding your village or band, a hostile beast), never one of
## your own village out raiding elsewhere; your own village's people are sky blue (ON_MAP_HOME).
func name_colour(e) -> Color:
	if not e.alive:
		return NAME_PLAIN
	var pc = world.pc_entity()
	# 0.99 (name_red_attack; the designer: "My name turns from green to red when I attack, it
	# shouldn't. Check friendly NPCs don't turn red either"): red only for someone against you; your
	# own name never (it was red whenever you had a target), and a friend fighting stays green.
	if e != pc and (e.hostile or (pc != null and e.kind == "person" and e.combat.has("target"))):
		if pc == null or Combat.hostile_to(world, pc, e):
			return Palette.on_map(Palette.DANGER)
	if e.kind == "person" and Combat.in_combat(world, e):
		return Palette.on_map(Palette.GOOD)
	if pc != null and e == pc and ScreenSettings.is_pc_green():   # 0.91: Menu → Settings, "Your name in green" (0.96: read through is_pc_green, so it is loaded at start)
		return Palette.ON_MAP_PC
	if need_marks.has(e.id):   # 0.50: someone you could help (main._sight_marks)
		return Palette.on_map(Palette.HEARTH)
	if pc != null and e != pc and e.kind == "person":
		if _own_at != world.time:   # (the player's village once a game moment: the line's, homeless)
			_own_at = world.time
			_own_home = Combat.own_village(world, pc)
		if _own_home != "" and not Places.is_group_home(_own_home) and Places.home_id(world, e) == _own_home:
			return Palette.ON_MAP_HOME
	if e.kind == "animal" and Pets.is_pet(world, defs, e):   # 0.99 (pet_names_blue): a kept dog or cat
		return Palette.ON_MAP_PET
	return NAME_PLAIN


## 0.50: person id -> 1 (could use a hand you can give) or 2 (may die): set once a game hour by
## the screen (main._sight_marks). The name is drawn in ember with a "+" before it.
var need_marks := {}:
	set(v):
		need_marks = v
		for id in _labels:
			var e = world.entities.get(id)
			if e != null:
				_set_label_text(id)


## 1.6 (defenders_wait_alive): person id -> the village they came to defend (StandBy.defenders, set with the marks above):
## a small sign beside their name says why they are there.
var guard_marks := {}:
	set(v):
		if v == guard_marks:
			return
		guard_marks = v
		for id in _labels:
			_guard_badge(id)


func _guard_badge(id: int) -> void:
	var l: Label = _labels.get(id)
	if l == null:
		return
	var b: TextureRect = l.get_node_or_null("guard")
	if not guard_marks.has(id):
		if b != null:
			b.queue_free()
			b.name = "gone"
		return
	if b == null:
		b = TextureRect.new()
		b.name = "guard"
		b.texture = Pictures.stat("safety")
		b.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		b.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.material = _unshaded()
		b.set_anchors_preset(Control.PRESET_CENTER_TOP)
		b.offset_top = (l.get_line_height() - GUARD_PX) * 0.5
		b.offset_bottom = b.offset_top + GUARD_PX
		l.add_child(b)
	# Beside the letters (above them it hid the person; the label's own box is wider than a short name).
	b.offset_left = -l.get_minimum_size().x * 0.5 - GUARD_PX - 1.0
	b.offset_right = b.offset_left + GUARD_PX


const GUARD_PX := 9.0


func _tint(e, now: int) -> Color:
	if int(_flash_until.get(e.id, 0)) > now:
		return FLASH_TINT
	if e.alive and (e.kind == "person" or e.ai.has("restless")) and e.ai.has("undead"):   # (1.6: dead game too)
		return Color(0.62, 0.78, 0.66, 1) if not e.hostile else Color(0.75, 0.6, 0.62, 1)   # 0.31+: the risen, grey-green; turned, a sickly red
	if not e.alive and e.kind == "animal":
		return CARCASS_TINT
	return Color(1, 1, 1, 1) if e.alive else DEAD_TINT


func refresh() -> void:
	var _pt := Prof.t()
	if Engine.get_process_frames() % FLAGS_EVERY == 0:   # 0.67: (a world loaded or changed under the screen; a word given or done)
		refresh_flags()
	_step_arrows()
	_pt = Prof.lap("map flags", _pt)   # (0.79 costs079: "map built" in its parts)
	_refresh_spent()
	_pt = Prof.lap("map spent", _pt)
	_refresh_paths()   # 0.53
	_pt = Prof.lap("map paths", _pt)
	if Engine.get_process_frames() % 10 == 0:
		_refresh_home_line()   # 0.72 (the areas grow as households build; the names keep in view)
		_refresh_grounds()   # 0.96
		refresh_pasture()   # 1.5 (pasture_marker)
	_pt = Prof.lap("map home line", _pt)
	# 0.46 (speed: ~90 structures after the century, the signature a long string every frame):
	# looked at when the clock or the counts move, and every few frames for the rest (a pile
	# taken from while time stands still). 0.47: when the game minute moves, not every tick
	# (12 a minute while walking): a fire going out, a crop's stage, a plan's progress show a
	# fifth of a second later at most.
	var sig_key := [world.time / 60, world.structures.size(), world.plans.size(), world.structures_gen]   # (0.97: and the structures re-indexed: a burial ground moved keeps its count, ids, and clock, and its stone was left drawn where it stood)
	var view_t := _view_tiles()
	if not _built_rect.encloses(view_t.grow(BUILT_SLACK)):
		_sig_key = sig_key
		draw_built()   # 0.55: the view nears the edge of what is drawn
	elif sig_key != _sig_key or Engine.get_process_frames() % 10 == 0:
		_sig_key = sig_key
		var sig_now := _built_signature()
		if sig_now != _built_sig and not _built_patch(sig_now) and not _built_touch(sig_now):   # 0.79: what changed drawn into its own sprite, else all
			draw_built()
	_prep_step(view_t)   # 0.79: the next redraw, made ahead while walking
	_pt = Prof.lap("map built", _pt)
	var pc = world.pc_entity()
	_frame_pos = {}
	_frame_pos_at = Engine.get_process_frames()
	var pc_frac := Movement.step_fraction(world, defs, pc)
	_pc.position = _screen_at(pc, pc_frac)
	if fight_view:   # 1.0: a bout's player copy sitting down after it (Vision's camp)
		var sat: bool = pc.ai.has(SIT_KEY)
		if sat:
			_pc.position += SIT_DROP
		if _pc.scale != (SIT_SCALE if sat else Vector2.ONE):
			_pc.scale = SIT_SCALE if sat else Vector2.ONE
	var pc_shown: bool = (pc.alive or not fight_near(pc.pos)) and not hide_pc   # 0.67.1: you too, fallen in the Arena (0.99: not an onlooker in a Vision)
	if _pc.visible != pc_shown:
		_pc.visible = pc_shown
	_pen_over_pc(pc.pos)   # 1.7
	_frame_pos[pc.id] = _pc.position
	# 0.25 (playtest: "Wren was moving but the screen didn't move"): the camera follows here, straight
	# after the character is placed, so nothing that goes wrong further down this update can leave it behind.
	if following:
		_camera.position = _pc.position + Vector2(0.0, view_shift / _camera.zoom.y)
	_tell_explore()   # 0.92.1: the explored map is what the screen shows at this zoom
	_pt = Prof.lap("map pc", _pt)
	paint_more()   # 0.55: the ground the camera now shows (main also calls it every frame)
	_pt = Prof.lap("map paint", _pt)   # 0.79: on its own (the ground painted ahead while walking)
	var f := facing(pc)
	if f != 0:
		_pc.flip_h = f < 0
	var now := Time.get_ticks_msec()
	_pc.modulate = _tint(pc, now)
	_dress_until = 0
	if (Engine.get_process_frames() % DRESS_EVERY_PC == 0 or _dress_due.has(pc.id) or not _dress.has(pc.id)) and pc.alive:
		_dress_sprite(_pc, pc)
	_step_life(_pc, pc, now, pc.action != null and pc.action.type == "walk" and not pc.action.path.is_empty() and not pc.ai.has("raft"), pc_frac)
	if pc.ai.has("raft") or _pc.has_meta("raft"):
		_raft_under(_pc, pc)
	_tent_door(_pc, pc)   # 0.63
	_pt = Prof.lap("map pc dress", _pt)
	# 0.47 (speed): whether anyone has come or gone is counted when the entities or the minute
	# change, or every few frames; someone gone or buried in between is caught in the loop below.
	var count_key := [world.entities.size(), world.time / 60]
	if count_key != _count_key or Engine.get_process_frames() % 10 == 0:
		_count_key = count_key
		if _people.size() != _drawn_count():
			_sync_people()
	_pt = Prof.lap("map count", _pt)
	var stale := false
	var seen := _in_sight()
	var lkey := (int(_pc.position.x * 0.25) * 73856093) ^ (int(_pc.position.y * 0.25) * 19349663)
	var ln := 0
	_name_rows.clear()
	_refreshes += 1
	var frame := _refreshes   # (refreshes, not engine frames: a check may refresh many times in one frame)
	# 0.79.3 (speed: ~360 rows a frame in the designer's day-409 world, ~35 of them in sight;
	# looking up the rest was ~2.5 ms a frame on the dev PC): while the clock runs, someone hidden is
	# looked at every HIDDEN_EVERY refreshes, by turns. People then go only at the sim's pace, and
	# SIGHT_MARGIN (6 tiles) is far more than anyone goes in that time, so they are placed and shown
	# before they reach the screen's edge. With the clock still for TIME_STILL_AFTER refreshes
	# (nothing moves but by a command or a check setting someone down), everyone is looked at every
	# frame, as before.
	if world.time != _refresh_time:   # (a minute's work is sliced over frames: the clock can stand a few while walking)
		_refresh_time = world.time
		_time_moved = _refreshes
	var by_turns: bool = _refreshes - _time_moved < TIME_STILL_AFTER
	for row: Array in _sprite_list:
		var id: int = row[0]
		if by_turns and not row[2] and (frame + id) % HIDDEN_EVERY != 0:
			continue
		var spr: Sprite2D = row[1]
		var e = world.entities.get(id)
		if e == null or e.pos == null:   # (_drawn: a person or an animal, with a place)
			spr.visible = false   # gone, or laid in the ground, since the count: hidden now, let go below
			row[2] = false
			stale = true
			continue
		# 0.45 (playtest: Corwen "appearing and disappearing"): someone away in the settlement
		# tier has only an abstract place (home, or how far the hours have brought them), not
		# one to draw: they are shown once they're back in the bubble, where the full
		# simulation puts them. (0.47: `row[2]` is the sprite's visible, kept beside it.)
		# 0.57 (playtest: "Villagers occasionally teleport when I enter or leave town. Talk shows their
		# correct location, but they're first drawn somewhere else"): someone out of sight isn't
		# placed (0.47, speed), so their sprite stayed where it was last drawn, still showing:
		# walk towards that spot (into town, out of it) and there they stood, until they came into
		# sight and jumped to where they were. Out of sight is hidden now, and shown again only
		# once placed (as is anyone promoted into the bubble, where they were last drawn long ago).
		var shown: bool = e.tier < 2 and seen.has_point(e.pos)   # shown_on_map (0.49: nor tier 3), and in sight
		if shown and not e.alive and fight_near(e.pos):
			shown = false   # 0.67.1: the fallen aren't drawn (body nor name) while the fight goes on about them
		if row[2] != shown:
			spr.visible = shown
			row[2] = shown
			if shown and spr.has_meta("still_at"):
				spr.remove_meta("still_at")   # (the dead are placed again too)
		if shown and (row[4] != e.pos or row[5] != _fronts_gen):   # 1.7 (pen_front_over)
			if _pens_drawn.is_empty():
				row[5] = _fronts_gen
				row[4] = e.pos
			else:
				_pen_order(row, e.pos)
		if not shown:
			continue   # 0.47 (speed): out of sight (most of the bubble is): placed when it comes near the view
		if _label_on.get(id, false):   # 0.59: where the names shown stand, for _layout_labels (last frame's place: a frame late at most)
			lkey = lkey * 31 + id * 83492791 + (int(spr.position.x * 0.25) * 73856093 ^ int(spr.position.y * 0.25) * 19349663)
			ln += 1
			_name_rows.append(row)
		if not e.alive and spr.has_meta("still_at") and spr.get_meta("still_at") == e.pos:
			continue   # 0.46: the dead lie still (77 of them after the century): drawn once where they lie
		if e.kind == "person" and e.alive and ((Engine.get_process_frames() + id) % DRESS_EVERY == 0 or _dress_due.has(id) or not _dress.has(id)):
			_dress_sprite(spr, e)   # 0.73
		var walking: bool = e.action != null and e.action.type == "walk" and not e.action.path.is_empty()
		var frac: float = Movement.step_fraction(world, defs, e) if walking else 0.0   # (0.47: worked out once a frame)
		var target := _screen_at(e, frac)
		var stepping := false
		var step_k := 0.0   # 0.55: how far through its step an animal is (game time), for its hop
		if e.alive and not walking and not (e.ai.has("lap") or e.ai.has("hitched")) and (e.kind == "animal" or e.kind == "child" or e.ai.has("undead")):   # (the risen dead step the same way; 0.84: a child at play)
			# 0.50.3 (playtest: "rabbits and deer teleport"): the sim takes an animal's going a tile
			# a step (Animals.step_tick); each step is drawn from the tile it left to the one it
			# is on over the step's pace in game time, as a walker's is (no catching up by frames).
			var k := animal_step(e)
			if k < 1.0:
				var sf: Array = e.ai.step_from
				var from := (Vector2(int(sf[0]), int(sf[1])) + Vector2(0.5, 0.5)) * T
				if from.x != target.x:
					spr.flip_h = target.x < from.x
				target = from.lerp(target, k)
				stepping = true
				step_k = k
		_frame_pos[id] = target
		if e.kind == "child" or e.ai.has("young"):   # 0.84: drawn small by stage
			if spr.position != target:
				spr.position = target
			var cs: float = CHILD_SCALES[clampi(_young_stage(e), 0, 2)]
			if spr.scale.x != cs:
				spr.scale = Vector2(cs, cs)
		elif e.kind == "animal" and e.alive:
			if spr.position != target:
				spr.position = target
			# 0.38 playtest: a kid or a chick is drawn small until it's grown
			var sc: float = YOUNG_SCALE if world.time < int(e.ai.get("grown_at", 0)) else 1.0
			var lying := Vector2(sc, sc * (ASLEEP_SQUASH if e.ai.has("asleep") else 1.0))   # 0.70: a sleeping beast lies low
			if spr.scale != lying:
				spr.scale = lying
		elif fight_view and e.kind == "person" and e.ai.has(SIT_KEY):   # 1.0: one of a Vision's folk sitting down
			if spr.position != target + SIT_DROP:
				spr.position = target + SIT_DROP
			if spr.scale != SIT_SCALE:
				spr.scale = SIT_SCALE
		else:
			if spr.position != target:
				spr.position = target
			if spr.scale != Vector2.ONE and e.kind == "person":
				spr.scale = Vector2.ONE   # 0.84: a child grown up (the same sprite) is drawn full size, named
				refresh_names([id])
		var ff := 0
		if e.ai.has("hitched") or spr.has_meta("harness"):   # 1.5 (cow_up_and_down): turned with her cart; side on again out of it
			var way: Vector2i = Oxcarts.heading(world, e) if e.ai.has("hitched") and e.alive else Vector2i.ZERO
			ff = way.x
			if spr.get_meta("harness", Vector2i.ZERO) != way:
				spr.set_meta("harness", way)
				spr.texture = TileArt.in_harness(defs.get_def("animals", e.animal), Color.WHITE, way)
				if way.x == 0 and way.y != 0:
					spr.flip_h = false
			if not e.ai.has("hitched"):
				spr.remove_meta("harness")
		if not e.ai.has("hitched"):
			ff = facing(e)
		if ff != 0 and spr.flip_h != (ff < 0):
			spr.flip_h = ff < 0
		var tint := _tint(e, now)
		if spr.modulate != tint:
			spr.modulate = tint
		var moving: bool = walking or stepping
		# 0.55 (playtest: "animals sometimes vibrate when I'm not moving... stuck between two movement
		# animation frames"): an animal's hop follows its step through game time, as a walker's does;
		# it took the wall clock, so one caught mid-step while time stood still hopped on the spot.
		_step_life(spr, e, now, moving and not e.ai.has("raft"), frac if walking else step_k)
		if e.ai.has("raft") or spr.has_meta("raft"):
			_raft_under(spr, e)
		if e.kind == "person":
			_tent_door(spr, e)   # 0.63
		var col := name_colour(e)
		if _label_colour[id] != col:
			_labels[id].add_theme_color_override("font_color", col)
			_label_colour[id] = col
		if not e.alive and int(_flash_until.get(id, 0)) <= now:
			spr.set_meta("still_at", e.pos)
		elif spr.has_meta("still_at"):
			spr.remove_meta("still_at")
	if stale:
		_sync_people()
	if not _hull_of.is_empty():
		_hulls_tidy()   # 0.82
	_pt = Prof.lap("map people", _pt)
	_layout_labels(lkey, ln)
	_clip_names()   # 0.60
	_pt = Prof.lap("map labels", _pt)
	if not Features.off.has("floaters"):   # (0.79 costs079: tools only)
		_intent_floaters()
	if not _z_rows.is_empty():
		_zs.queue_redraw()   # 0.79.3: the z's rise and fade
	_pt = Prof.lap("map intents", _pt)
	var walking: bool = pc.action != null and pc.action.type == "walk" and not pc.action.path.is_empty()
	walking = walking and not fight_view and not pc.action.has("dir") and not pc.action.has("sail")  # 0.15: no pointer for a d-pad walk; routes (if ever turned back on) keep theirs (0.77: nor a heading's step at a time; 1.7, npe_vision_no_line: nor a scene's own folk walking to their steps, in a Vision or the Arena)
	_route.visible = walking
	_goal.visible = walking
	if walking:
		var pts := PackedVector2Array([_pc.position])
		for p in pc.action.path:
			pts.append((Vector2(p[0], p[1]) + Vector2(0.5, 0.5)) * T)
		_route.points = pts
		_goal.position = pts[-1]
	var day := Clock.daylight(world.time, defs.config.calendar)
	_ambient = light_colour(day)
	_shade.color = Color.WHITE if LIGHTMAP else _ambient   # 0.79.3: the lightmap darkens instead (_lightmap)
	var tsec := now / 1000.0
	var dark: bool = day < 0.95
	_set_quadrant(NIGHT_QUADRANT if dark else DAY_QUADRANT)
	# 0.47 (speed): which fires are lit is read once a frame, and how much each light overlaps
	# the other lit ones (`_overlap_share`, every pair) only when that changes; by day the
	# lights are off and nothing more is worked out.
	var lit_mask := PackedByteArray()   # 0.55: of _share_lights (the drawn lights and those that may dim them)
	lit_mask.resize(_share_lights.size())
	var by_day: bool = dark and Fire.by_day(world, defs)   # 1.5: in the half light, with the sun up, a lantern is out
	for i in _share_lights.size():
		lit_mask[i] = 1 if _share_lights[i][0].get("fuel", 0.0) > 0.0 and (not by_day or Fire.shining(world, defs, _share_lights[i][0])) else 0
	if dark and lit_mask != _shares_mask:
		_shares_mask = lit_mask
		_shares = []
		for i in _lights.size():
			_shares.append(_overlap_share(_light_at[i], lit_mask))
	var seen_px := _seen_px() if dark else Rect2()
	for i in _lights.size():
		var pair: Array = _lights[i]
		# 0.61 (the small hours: the night's frames were the lights' drawing): a light none of
		# whose reach is on screen lights no pixel that is seen, but Godot still walks it for every
		# fragment of each drawn thing whose bounds it touches (a terrain quadrant, the weather):
		# off while out of sight (`_light_reaches`). The picture is the same.
		var on: bool = lit_mask[_light_at[i]] == 1 and dark and _light_reaches(pair[1], seen_px) and not Features.off.has("lights")   # (0.79 costs079: tools only)
		if pair[1].enabled != on:
			pair[1].enabled = on
		if not on:
			continue   # (an unlit light's energy is set again the frame it lights)
		# A fire breathes: two slow waves and a quick one, each fire on its own beat (0.16).
		var beat: float = tsec + float(int(pair[0].id) % 7)
		var flicker := 1.0 + 0.07 * sin(beat * 7.3) + 0.05 * sin(beat * 13.1) + 0.03 * sin(beat * 31.0)
		# 0.45 (playtest: "the intersection of light from four huts is blinding, cap it") and 0.46
		# ("black patches where the huts intersect... only in the evening": the 0.45 cap mixed
		# lights, and a mixing light faded at dusk pulls toward black): lights add, each dimmed
		# by how much it overlaps the other lit fires (`_overlap_share`), so four huts together
		# are a little brighter than one, never blinding, and nothing goes dark.
		pair[1].energy = FIRE_ENERGY * (1.0 - day) * flicker / float(_shares[i]) * _hollow_dim * float(pair[1].get_meta("dim", 1.0))
	if not world.fires.is_empty() or not _blaze.is_empty():
		_blaze_lights(day, tsec)   # 0.77
	_carried_lights_update(dark, day, tsec, now)   # 0.85: others' glimmers, torches and lanterns
	_cairn_lights(dark, day, tsec, now)   # 0.95: the cairns that still hold something
	var carried := Light.lit(world, pc)
	_pc_light.enabled = not carried.is_empty() and dark
	if _pc_light.enabled:
		_pc_light.texture_scale = 0.55 * float(carried.get("radius", 4))
		var cold := String(carried.get("spell", "")) != "" and not carried.has("fyre")   # (0.90: a witchfyre's light is warm)
		_pc_light.color = Color(0.7, 0.85, 1.0) if cold else Color(1.0, 0.8, 0.55)
		_pc_light.energy = _hollow_dim * CARRIED_ENERGY * (1.0 - day) * (1.0 if cold else 1.0 + 0.08 * sin(tsec * 9.0) + 0.04 * sin(tsec * 23.0))
	if LIGHTMAP:
		_lightmap()
	elif _lm_over != null and _lm_over.visible or _pc_light.visible == false:
		_real_lights()
	_pt = Prof.lap("map lights", _pt)


## 0.95 (systems/maps.gd): a cairn that still holds what was left under it glows at night, a cool
## light that swells and fades slowly (CAIRN_ENERGY), its own PointLight2D, for the cairns within
## CAIRN_WITHIN tiles of the player (the list looked at again every CAIRN_EVERY_MS: one opened goes
## dark within the second). By day map_fx shimmers over it instead.
const CAIRN_EVERY_MS := 1000
const CAIRN_WITHIN := 48
const CAIRN_ENERGY := 0.6
var _cairn_glow := {}          # structure id -> PointLight2D
var _cairn_at := -1000000
var _cairn_list := []

func _cairn_lights(dark: bool, day: float, tsec: float, now: int) -> void:
	if not dark:
		if not _cairn_glow.is_empty():
			for id in _cairn_glow:
				_cairn_glow[id].queue_free()
			_cairn_glow = {}
		_cairn_at = -1000000
		return
	var pc = world.pc_entity()
	if now - _cairn_at >= CAIRN_EVERY_MS:
		_cairn_at = now
		_cairn_list = Maps.glowing(world, defs, pc.pos, CAIRN_WITHIN) if pc != null and pc.pos != null else []
	var keep := {}
	for s in _cairn_list:
		var id := int(s.id)
		keep[id] = true
		var light: PointLight2D = _cairn_glow.get(id)
		if light == null:
			light = PointLight2D.new()
			light.texture = _light_texture()
			light.color = Color(String(defs.get_def("structures", String(s.type)).get("glows", "#8fd8ff")))
			light.texture_scale = 1.4
			light.position = (Vector2(s.pos[0], s.pos[1]) + Vector2(0.5, 0.4)) * T
			add_child(light)
			_cairn_glow[id] = light
		var beat := tsec * 0.8 + float(id % 11)
		light.energy = _hollow_dim * CAIRN_ENERGY * (1.0 - day) * (0.7 + 0.3 * sin(beat))
		light.enabled = true
	for id in _cairn_glow.keys():
		if not keep.has(id):
			_cairn_glow[id].queue_free()
			_cairn_glow.erase(id)


## 0.77 (systems/burning.gd): a building alight throws a red-orange light about it at night,
## wider and brighter the hotter it burns, flickering hard; one PointLight2D a fire, made when it
## starts and freed when it is out or down. Nothing when nothing burns.
var _blaze := {}   # structure id -> PointLight2D

func _blaze_lights(day: float, tsec: float) -> void:
	var now := {}
	for s in world.fires:
		var id := int(s.id)
		now[id] = true
		var light: PointLight2D = _blaze.get(id)
		if light == null:
			light = PointLight2D.new()
			light.texture = _light_texture()
			light.color = Color(1.0, 0.5, 0.22)
			add_child(light)
			_blaze[id] = light
		var d: Dictionary = defs.get_def("structures", s.type)
		light.position = (Vector2(s.pos[0], s.pos[1]) + Vector2(d.footprint[0], d.footprint[1]) * 0.5) * T
		var heat := clampf(float(s.fire.get("h", 0.0)), 0.0, 1.0)
		light.texture_scale = 1.0 + 1.6 * heat
		var beat := tsec + float(id % 5)
		light.energy = _hollow_dim * FIRE_ENERGY * 0.7 * (1.0 - day) * (0.3 + heat) * (1.0 + 0.15 * sin(beat * 11.0) + 0.1 * sin(beat * 23.0))
		light.enabled = day < 0.95
	for id in _blaze.keys():
		if not now.has(id):
			_blaze[id].queue_free()
			_blaze.erase(id)


## 0.61 (the small hours): a chunk's ground is drawn in quadrants (one drawn thing each) of
## `_quadrant` tiles square. Godot works out each lit fire's light for every pixel of a quadrant
## its reach touches, so by night smaller ones (NIGHT_QUADRANT, 64 px) spare most of the ground
## the lights that don't reach it; by day bigger ones (Godot's own 16) are fewer things to draw.
## Changed at dusk and dawn by `_paint_chunks`: the chunks on screen at once, the rest
## QUADRANTS_A_FRAME a frame (a chunk's quadrants are made afresh); the picture is the same
## either way.
const DAY_QUADRANT := 16
const NIGHT_QUADRANT := 4
const QUADRANTS_A_FRAME := 2
var _quadrant := DAY_QUADRANT
var quadrant_held := 0   # (tools: a quadrant size held whatever the hour, tools/bench_night061.gd)

func _set_quadrant(q: int) -> void:
	_quadrant = quadrant_held if quadrant_held > 0 else q


## 0.69.1: past the land's edge, black: four bands round the map, wider than any screen at the
## farthest zoom (the camera may stand at the edge with half a screen beyond it).
const BEYOND := 4096.0

func _draw_beyond() -> void:
	var w := float(world.map.width * T)
	var h := float(world.map.height * T)
	var b := BEYOND
	for r in [Rect2(-b, -b, w + 2.0 * b, b), Rect2(-b, h, w + 2.0 * b, b), Rect2(-b, 0, b, h), Rect2(w, 0, b, h)]:
		_beyond.draw_rect(r, Color.BLACK)


## 0.61: the screen in the map's pixels as the camera shows it now (its zoom already the new one
## after a zoom), grown by LIGHT_SLACK for the camera's glide between this and the drawing.
const LIGHT_SLACK := 48.0

func _seen_px() -> Rect2:
	if _camera == null or not is_inside_tree():
		return Rect2(Vector2.ZERO, Vector2(world.map.width, world.map.height) * T)
	var half: Vector2 = get_viewport_rect().size / _camera.zoom * 0.5
	var c: Vector2 = _camera.get_screen_center_position()
	return Rect2(c - half, half * 2.0).grow(LIGHT_SLACK)


## Whether a light's square (its texture's size x its scale, about where it stands) touches the
## screen: outside it the light adds nothing to any pixel seen.
func _light_reaches(light: PointLight2D, seen_px: Rect2) -> bool:
	var half: Vector2 = Vector2(light.texture.get_size()) * light.texture_scale * 0.5
	return Rect2(light.global_position + light.offset - half, half * 2.0).intersects(seen_px)


## 0.47: what refresh worked out this frame, kept for map_fx's drawing (`screen_pos_now`).
var _frame_pos := {}          # entity id -> where it is drawn this frame (its target)
var _frame_pos_at := -1       # the frame they are for
var _count_key := []          # [entities, game minute] when the sprites were last counted
var _shares_mask := PackedByteArray()   # which lights were lit when _shares was worked out
var _shares: Array = []       # each light's _overlap_share for that
var _sprite_list: Array = []  # [id, sprite, whether it is visible]: _people as a list (_sync_people)


## Where someone is drawn this frame: as refresh placed them, else worked out (screen_pos).
func screen_pos_now(e) -> Vector2:
	if _frame_pos_at == Engine.get_process_frames() and _frame_pos.has(e.id):
		return _frame_pos[e.id]
	return screen_pos(e)


## 0.47: the tiles on screen, and SIGHT_MARGIN more each way: the sprites refresh moves. A
## walker comes no nearer than the margin between two frames, so nothing is seen unplaced.
const SIGHT_MARGIN := 6
const HIDDEN_EVERY := 4   # 0.79.3: refreshes between looks at someone hidden (refresh)
var _refreshes := 0
var _refresh_time := -1
var _time_moved := -1000
const TIME_STILL_AFTER := 30   # refreshes without the clock moving before everyone is looked at every frame again


## 0.80.1: everyone is looked at in the next refreshes, not by turns, until the clock moves again:
## for when people are set down at once rather than walking in (the view jumping: `centre`, after
## sleep or coming into a new land; a check setting a crowd down). By turns, someone just set
## down out of sight could wait up to HIDDEN_EVERY - 1 refreshes to be placed, and the names'
## layout of those refreshes was made without them (ui_fix059_check, 1).
func look_all() -> void:
	_time_moved = _refreshes - TIME_STILL_AFTER

func _in_sight() -> Rect2i:
	if _camera == null or not is_inside_tree():
		return Rect2i(0, 0, world.map.width, world.map.height)
	var half: Vector2 = get_viewport_rect().size / _camera.zoom * 0.5
	var c: Vector2 = _camera.get_screen_center_position() / T
	var h: Vector2 = half / T
	var p0 := Vector2i(floori(c.x - h.x) - SIGHT_MARGIN, floori(c.y - h.y) - SIGHT_MARGIN)
	var p1 := Vector2i(ceili(c.x + h.x) + SIGHT_MARGIN, ceili(c.y + h.y) + SIGHT_MARGIN)
	return Rect2i(p0, p1 - p0)


## screen_pos, with the step's fraction already worked out.
const SEAT_X := 5.0   # 0.77: px either side of the helm the crew of a boat sit

func _screen_at(e, frac: float) -> Vector2:
	if e.ai.has("crew") and e.alive:   # 0.77: one of a crew rides with the helm, a seat to one side (sim/systems/rafts.gd)
		var h = world.entities.get(int(e.ai.crew))
		if h != null and h.ai.get("raft") is Dictionary:
			var seat: int = h.ai.raft.get("crew", []).find(e.id)
			var hf: float = Movement.step_fraction(world, defs, h)
			var hull: Sprite2D = _hull_of.get(h.id)
			if hull != null and hull.visible and not hull.has_meta("cart"):   # 0.82: on a longship, the first on the bow tile and the next on the stern
				return _screen_at(h, hf) + seat_offset(hull, _drawn_seat(h, hull, seat))
			return _screen_at(h, hf) + Vector2(SEAT_X * (-1.0 if seat % 2 == 0 else 1.0), 1.0)
	if e.ai.has("hitched") and e.alive:   # 1.5: a cow in the shafts of her cart (sim/systems/oxcarts.gd)
		var c: Array = Oxcarts.cart_of(world, e)
		if not c.is_empty() and c[1] != null:
			var drawn: Sprite2D = _hull_of.get(c[2].id) if c[2] != null else null
			if drawn != null:   # (oxcart_long: on the tile ahead, round with the cart as it turns)
				return _screen_at(c[2], Movement.step_fraction(world, defs, c[2])) + seat_offset(drawn, 0) + Vector2(0, TileArt.CART_LIFT)
			return (Vector2(c[1]) + Vector2(0.5, 0.5)) * T + Vector2(Rafts.face_of(c[0]) if c[2] == null else hull_face(c[2])) * T
	if e.ai.has("lap") and e.alive and Rafts.in_lap(world, e):   # 1.5 (dog_rides; the designer: "just treat my dog however you're treating the other passenger")
		var k = world.entities[int(e.ai.lap)]
		return _screen_at(k, Movement.step_fraction(world, defs, k)) + Vector2(SEAT_X, 1.0)
	var at := Vector2(e.pos) + Vector2(0.5, 0.5)
	if e.action != null and e.action.type == "walk" and not e.action.path.is_empty():
		var next := Vector2(e.action.path[0][0], e.action.path[0][1]) + Vector2(0.5, 0.5)
		at = at.lerp(next, frac)
	if e.ai.has("raft") and Oxcarts.is_cart(e.ai.raft):   # 1.5: up on the cart's bed
		return at * T - Vector2(0, TileArt.CART_LIFT)
	return at * T


## Night is a cool blue; dawn and dusk pass through a warm glow.
## 0.79.3 (designer: "jerky as hell in the village"; 0.79.2's speed tests on the phone, at night
## with ~15 fires lit: 25 frames a second, 54 with the fires' lights off or the screen drawn at a
## seventh of the pixels). In GL Compatibility every PointLight2D draws again, at the phone's
## full resolution, each drawn thing whose bounds it touches (the terrain's quadrants are big).
## So the lights are no longer drawn as lights: the night is a small picture, `_lm_vp` (a
## quarter of the screen's pixels, LIGHTMAP_SHRINK each way), filled with the hour's ambient
## colour (light_colour, what the CanvasModulate used to be) with each lit light added on it as
## a soft glow (its own colour x energy, its own reach), and that picture multiplies the map
## once (`_lm_over`, blend MUL, z LIGHTMAP_Z): the same sum a light made over the shade
## (albedo x (ambient + light)), one pass instead of one a light. What stays bright at night
## (names, floaters, flags, the fireflies, flames and spells) is drawn above it (z > LIGHTMAP_Z),
## as it stood outside the shade before. By full day (white, nothing lit) it is not drawn at all.
## The PointLight2D nodes stay as the record of each light (lit, energy, colour, reach: the
## code that keeps them is unchanged) but are never shown.
static var LIGHTMAP := true   # (Settings' "Real lights" speed test turns it off: main.apply_speed_tests)
const LIGHTMAP_SHRINK := 2.0
const LIGHTMAP_Z := 1
const LIGHTMAP_MARGIN := 64.0   # screen units the picture reaches past each edge (see _lightmap)
var _ambient := Color.WHITE
var _lm_vp: SubViewport
var _lm_bg: ColorRect
var _lm_glows: Array = []   # Sprite2D in the lightmap, reused frame to frame
var _lm_over: Sprite2D
var _lm_add: CanvasItemMaterial


func _lightmap_setup() -> void:
	if not LIGHTMAP:
		return
	_lm_vp = SubViewport.new()
	_lm_vp.disable_3d = true
	_lm_vp.transparent_bg = false
	_lm_vp.size = Vector2i(8, 8)
	_lm_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	_lm_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_lm_vp)
	_lm_bg = ColorRect.new()
	_lm_vp.add_child(_lm_bg)
	_lm_add = CanvasItemMaterial.new()
	_lm_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_lm_over = Sprite2D.new()
	_lm_over.centered = false
	_lm_over.texture = _lm_vp.get_texture()
	_lm_over.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var mul := CanvasItemMaterial.new()
	mul.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	mul.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_lm_over.material = mul
	_lm_over.z_index = LIGHTMAP_Z
	_lm_over.visible = false
	add_child(_lm_over)


## The real lights back (the speed test "Real lights"): the nodes shown, the picture put away.
func _real_lights() -> void:
	for pair in _lights:
		pair[1].visible = true
	for id in _blaze:
		_blaze[id].visible = true
	for id in _cairn_glow:
		_cairn_glow[id].visible = true
	_pc_light.visible = true
	for id in _carried:
		if is_instance_valid(_carried[id]):
			_carried[id].visible = true
	if _lm_over != null and _lm_over.visible:
		_lm_over.visible = false
		_lm_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


## 0.85 (playtest: "Glimmer globes don't give off light like everything else. Glimmer on self
## works"): a villager's glimmer was drawn as a globe over them (map_fx) and lit nothing; only the
## player's own light (`_pc_light`) did. Now anyone in sight carrying a light (Light.lit: a glimmer,
## a torch, a lantern) at night throws one as the player's does: its own PointLight2D on their
## sprite, at most CARRIED_MOST (the nearest), the list looked at again every CARRIED_EVERY_MS.
const CARRIED_MOST := 8
const CARRIED_EVERY_MS := 500
var _carried := {}           # person id -> PointLight2D (on their sprite)
var _carried_at := -1000000  # ms when the list was last worked out

func _carried_lights_update(dark: bool, day: float, tsec: float, now: int) -> void:
	if not dark:
		if not _carried.is_empty():
			_carried_clear()
		return
	if now - _carried_at >= CARRIED_EVERY_MS:
		_carried_at = now
		var pc = world.pc_entity()
		var want := []
		for row: Array in _sprite_list:
			var id: int = row[0]
			if row[3] or not (row[1] as Sprite2D).visible:
				continue   # (an animal, or out of sight)
			var e = world.entities.get(id)
			if e == null or not e.alive or e.pos == null or Light.lit(world, e).is_empty():
				continue
			want.append([(Vector2(e.pos) - Vector2(pc.pos)).length_squared() if pc != null and pc.pos != null else 0.0, id])
		want.sort()
		var keep := {}
		for k in mini(CARRIED_MOST, want.size()):
			keep[int(want[k][1])] = true
		for id in _carried.keys():
			if not keep.has(id) or not _people.has(id):
				if is_instance_valid(_carried[id]):
					_carried[id].queue_free()
				_carried.erase(id)
		for id in keep:
			if not _carried.has(id) and _people.has(id):
				var l := PointLight2D.new()
				l.texture = _light_texture()
				l.enabled = false
				l.visible = not LIGHTMAP
				_people[id].add_child(l)
				_carried[id] = l
	for id in _carried:
		var e = world.entities.get(id)
		if not is_instance_valid(_carried[id]):
			continue   # (their sprite gone: dropped at the next look)
		var l: PointLight2D = _carried[id]
		var c: Dictionary = Light.lit(world, e) if e != null else {}
		l.enabled = not c.is_empty()
		if not l.enabled:
			continue
		var spell := String(c.get("spell", "")) != "" and not c.has("fyre")   # (0.90: a witchfyre's light is a fire's, warm and flickering)
		l.texture_scale = 0.55 * float(c.get("radius", 4))
		l.color = Color(0.7, 0.85, 1.0) if spell else Color(1.0, 0.8, 0.55)
		l.energy = _hollow_dim * CARRIED_ENERGY * (1.0 - day) * (1.0 if spell else 1.0 + 0.08 * sin(tsec * 9.0 + id) + 0.04 * sin(tsec * 23.0 + id))


func _carried_clear() -> void:
	for id in _carried:
		if is_instance_valid(_carried[id]):
			_carried[id].queue_free()
	_carried = {}


## Each frame from the lights' update: every light that would have lit, as a glow in the picture.
func _lightmap() -> void:
	var lit: Array = []
	for pair in _lights:
		var l: PointLight2D = pair[1]
		if l.visible:
			l.visible = false
		if l.enabled and l.energy > 0.001:
			lit.append(l)
	for id in _blaze:
		var b: PointLight2D = _blaze[id]
		if b.visible:
			b.visible = false
		if b.enabled and b.energy > 0.001:
			lit.append(b)
	for id in _cairn_glow:
		var cg: PointLight2D = _cairn_glow[id]
		if cg.visible:
			cg.visible = false
		if cg.enabled and cg.energy > 0.001:
			lit.append(cg)
	if _pc_light.visible:
		_pc_light.visible = false
	if _pc_light.enabled and _pc_light.energy > 0.001:
		lit.append(_pc_light)
	for id in _carried:
		if not is_instance_valid(_carried[id]):
			continue
		var cl: PointLight2D = _carried[id]
		if cl.visible:
			cl.visible = false
		if cl.enabled and cl.energy > 0.001:
			lit.append(cl)
	var white := _ambient.r >= 0.999 and _ambient.g >= 0.999 and _ambient.b >= 0.999
	if white and lit.is_empty():
		if _lm_over.visible:
			_lm_over.visible = false
			_lm_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	# 0.79.3 (designer: "when I'm walking left and right there's this weird artifact line of normal
	# light on the edge of the screen"): the camera eases after this is worked out, so the picture
	# lagged a frame behind it and left a strip unshaded. It now reaches LIGHTMAP_MARGIN past every
	# edge of the screen.
	var vr := get_viewport().get_visible_rect().grow(LIGHTMAP_MARGIN)
	var size := Vector2i(maxi(1, ceili(vr.size.x / LIGHTMAP_SHRINK)), maxi(1, ceili(vr.size.y / LIGHTMAP_SHRINK)))
	if _lm_vp.size != size:
		_lm_vp.size = size
	var k := Vector2(size) / vr.size   # screen units -> lightmap pixels
	_lm_bg.color = _ambient
	_lm_bg.size = Vector2(size)
	var ct := get_canvas_transform()
	var zoom := ct.get_scale().x
	var tex := _light_texture()
	var half := Vector2(tex.get_width(), tex.get_height()) * 0.5
	for i in lit.size():
		var l: PointLight2D = lit[i]
		var g: Sprite2D
		if i < _lm_glows.size():
			g = _lm_glows[i]
		else:
			g = Sprite2D.new()
			g.texture = tex
			g.material = _lm_add
			_lm_vp.add_child(g)
			_lm_glows.append(g)
		var at := (l.get_global_transform_with_canvas().origin - vr.position) * k
		var reach := l.texture_scale * zoom * k.x
		if at.x + half.x * reach < 0.0 or at.y + half.y * reach < 0.0 or at.x - half.x * reach > size.x or at.y - half.y * reach > size.y:
			g.visible = false
			continue
		g.visible = true
		g.position = at
		g.scale = Vector2(reach, reach)
		var e := l.energy
		g.modulate = Color(l.color.r * e, l.color.g * e, l.color.b * e, 1.0)
	for i in range(lit.size(), _lm_glows.size()):
		if _lm_glows[i].visible:
			_lm_glows[i].visible = false
	# The picture over the map: the visible rect, in the map's own units.
	var inv := ct.affine_inverse()
	_lm_over.position = inv * vr.position
	_lm_over.scale = Vector2.ONE / (k * zoom)
	if not _lm_over.visible:
		_lm_over.visible = true
		_lm_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


static func light_colour(day: float) -> Color:
	var c := Color(0.30, 0.34, 0.55).lerp(Color.WHITE, day)
	return c.lerp(Color(1.0, 0.74, 0.55), 0.4 * sin(PI * day))


## 0.91: whether the next cycle_zoom() would bring the view closer (Zoom's +), else take it further (-).
func next_zoom_in() -> bool:
	if _camera == null:
		return false
	var now := _camera.zoom.x
	if fight_view and fit_zoom > 0.0:
		var zs := [float(ZOOMS[0]), float(ZOOMS[1])]
		if fit_zoom < float(ZOOMS[1]) - 0.01:
			zs.append(fit_zoom)
		var at := 0
		for i in zs.size():
			if absf(float(zs[i]) - now) < absf(float(zs[at]) - now):
				at = i
		return float(zs[(at + 1) % zs.size()]) > now
	return float(ZOOMS[(zoom_index + 1) % ZOOMS.size()]) > float(ZOOMS[zoom_index])


func cycle_zoom() -> void:
	if fight_view and fit_zoom > 0.0:
		# 0.68: in the Arena the zoom is the player's from the first frame: Zoom steps closer, then
		# out to the match's opening view again (the closest, normal, then the framed one)
		var zs := [float(ZOOMS[0]), float(ZOOMS[1])]
		if fit_zoom < float(ZOOMS[1]) - 0.01:
			zs.append(fit_zoom)
		var at := 0
		for i in zs.size():
			if absf(float(zs[i]) - _camera.zoom.x) < absf(float(zs[at]) - _camera.zoom.x):
				at = i
		_camera.zoom = Vector2.ONE * float(zs[(at + 1) % zs.size()])
		return
	zoom_index = (zoom_index + 1) % ZOOMS.size()
	_camera.zoom = Vector2.ONE * ZOOMS[zoom_index]


# --- 0.83.2: a fight that starts out of sight (the designer: "when a fight starts, if there are no
# enemies on screen, zoom out") -----------------------------------------------------------------------
# main asks once, as the player's fight begins: if none of the foes stands within the map's band of the
# screen (where the camera is going: about the player while it follows), the zoom steps out a level at
# a time (ZOOMS, the Zoom button's own) until one does, or the widest is reached. After that the zoom is
# the player's: a Zoom back in during the fight is left be. As the fight ends, the zoom it had is put
# back, unless the player changed it meanwhile.

var _fight_zoom_from := -1   # the zoom_index before a fight's zoom-out (-1: none to put back)
var _fight_zoom_to := -1     # ...and the one it set


## 0.92.1 (the designer: "the explored area is exactly the tiles on screen", whatever the zoom): tells
## the sim (Explore.set_view) how far the map's band of the screen (between the top bar and the pad,
## `name_band`) reaches from the middle of the player's tile at the zoom now, as the camera follows
## them. Worked out again only when the zoom, the screen or the band changes.
var _explore_key := []

func _tell_explore() -> void:
	if _camera == null or not is_inside_tree():
		return
	var vp: Vector2 = get_viewport_rect().size
	var z: float = _camera.zoom.x
	var top := clampf(name_band.x, 0.0, vp.y)
	var bottom := clampf(name_band.y, top + 1.0, vp.y)
	var key := [vp, z, top, bottom, view_shift]
	if key == _explore_key or z <= 0.0:
		return
	_explore_key = key
	var half_x := vp.x * 0.5 / z / T
	Explore.set_view(half_x, -(view_shift + top - vp.y * 0.5) / z / T, half_x, (view_shift + bottom - vp.y * 0.5) / z / T)


## Whether tile `p` is within the map's band of the screen at zoom `z` (about the player while the view follows).
func tile_in_view(p: Vector2i, z: float) -> bool:
	if _camera == null or _pc == null:
		return true
	var vp: Vector2 = get_viewport_rect().size
	var c: Vector2 = (_pc.position + Vector2(0.0, view_shift / z)) if following else _camera.get_screen_center_position()
	var top := clampf(name_band.x, 0.0, vp.y)
	var bottom := clampf(name_band.y, top + 1.0, vp.y)
	var band := Rect2(c + (Vector2(0.0, top) - vp * 0.5) / z, Vector2(vp.x, bottom - top) / z)
	return band.has_point(Vector2(p) * T + Vector2(T, T) * 0.5)


## The fight begins with `foes` (their tiles): zoomed out until one is in view. True if it zoomed.
func fight_zoom_out(foes: Array) -> bool:
	if fight_view or foes.is_empty() or _camera == null:
		return false
	var start := zoom_index
	var i := zoom_index
	while true:
		var z := float(ZOOMS[i])
		if foes.any(func(p): return tile_in_view(p, z)):
			break
		if i + 1 >= ZOOMS.size() or float(ZOOMS[i + 1]) >= z:
			break   # (the widest)
		i += 1
	if i == start:
		return false
	_fight_zoom_from = start
	_fight_zoom_to = i
	zoom_index = i
	_camera.zoom = Vector2.ONE * ZOOMS[zoom_index]
	return true


## The fight is over: the zoom it had back, unless the player has zoomed since.
func fight_zoom_back() -> void:
	if _fight_zoom_from >= 0 and zoom_index == _fight_zoom_to and _camera != null:
		zoom_index = _fight_zoom_from
		_camera.zoom = Vector2.ONE * ZOOMS[zoom_index]
	_fight_zoom_from = -1
	_fight_zoom_to = -1


func centre() -> void:
	look_all()   # 0.80.1: the view jumps; whoever it now shows is placed at once
	if fight_view:   # 0.67.1: in the Arena, back to the framed fight (with you in it)
		panned = false
		framing = true
		frame_fight(_framed, true)
		return
	following = true
	if _camera != null and world != null:  # 0.25: and at once, not by gliding there (called when the view may have been left behind)
		_camera.position = _pc.position + Vector2(0.0, view_shift / _camera.zoom.y)


# --- 0.67.1: the Arena's view (playtest: "Start fights zoomed out, most of the time I can't see what
# I'm shooting"; "Bonus points - allow me to scroll around the map during the fight") -------------
# A match's view frames everyone still fighting (both sides, you among them): their middle. 0.68
# (playtest: "The arena constantly adjusts zoom throughout the fight which is really disconcerting.
# Don't do that, just zoom out to start with and let me manually adjust the zoom"): the zoom is set
# once, as the match starts, out as far as fitting both sides takes (between FRAME_LEAST and the
# closest zoom: `fit_zoom`), and never again by itself; Zoom is the player's (closer, normal, the
# opening view). A drag pans the camera off (`panned`); Centre, or a tap on yourself, brings the
# fight's middle back, at the zoom as it is. Only in the Arena: the real game's view stays on the
# player (0.7.2).
var fight_view := false    # set by the Arena's view on its own map view
var hide_pc := false       # 0.99 (npe_vision_scenes): the dreamer only watches a Vision's scene: not drawn
var keep_in := false       # 1.0 (vision_no_black): the camera never shows past the land's edge (`_keep_in`)
var framing := false       # the camera frames `_framed`, not the player
var auto_zoom := true      # ...and the first framing zooms to fit them (then never again)
var fit_zoom := 0.0        # 0.68: the zoom the match opened at (0 until framed)
var panned := false        # dragged off by the player
var _framed: Array = []
var _dragging := false
const FRAME_LEAST := 0.85
const FRAME_ROOM := Vector2(1.0, 0.5)   # the share of the screen the fight is fitted into (the HUD has the rest)
const FRAME_MARGIN := 3                 # tiles round the fighters


## Frames `list` (entities with a position): their box's middle, and (0.68: the first time only,
## while `auto_zoom`) a zoom that fits them. `now`: at once, not by gliding.
func frame_fight(list: Array, now := false) -> void:
	if not fight_view or _camera == null:
		return
	if not list.is_empty():
		_framed = list
	if not framing or panned or _framed.is_empty():
		return
	following = false
	var r := Rect2i(_framed[0].pos, Vector2i.ONE)
	for e in _framed:
		if e.pos != null:
			r = r.expand(e.pos).expand(e.pos + Vector2i.ONE)
	r = r.grow(FRAME_MARGIN)
	var vp: Vector2 = get_viewport_rect().size
	var z: float = _camera.zoom.x
	if auto_zoom:
		var fit := minf(vp.x * FRAME_ROOM.x / float(r.size.x * T), vp.y * FRAME_ROOM.y / float(r.size.y * T))
		var least := maxf(FRAME_LEAST, vp.x / float(maxi(1, world.map.width) * T))
		if keep_in:   # (1.0: close enough that the land fills the screen both ways)
			least = maxf(least, vp.y / float(maxi(1, world.map.height) * T))
		z = clampf(fit, least, maxf(least, float(ZOOMS[0])))
		_camera.zoom = Vector2.ONE * z
		fit_zoom = z
		auto_zoom = false   # 0.68: once, as the match opens; the zoom is the player's from here
		_keep_in()
	_camera.position = Vector2(r.get_center()) * T + Vector2(0.0, view_shift / z)
	if now:
		_camera.reset_smoothing()


## 1.0 (vision_no_black; the designer: "The visions never show the black past the map's edge"): a
## Vision's camera is held inside the land by the camera's own limits (whatever it is framing, gliding
## to, or dragged to, the screen shows only land), and `frame_fight` comes close enough that the land
## fills the screen both ways. The scenes' lands are grown to be big enough for it (Vision._pad).
func _keep_in() -> void:
	if not keep_in or _camera == null or world == null:
		return
	_camera.limit_left = 0
	_camera.limit_top = 0
	_camera.limit_right = world.map.width * T
	_camera.limit_bottom = world.map.height * T
	_camera.limit_smoothed = false


## The part of the land the screen shows now, in the map's pixels (the camera's own view, limits and
## all): for the Vision's check that it never strays past the land.
func view_rect() -> Rect2:
	var vp: Vector2 = get_viewport_rect().size
	var inv: Transform2D = get_global_transform_with_canvas().affine_inverse()
	var a: Vector2 = inv * Vector2.ZERO
	var b: Vector2 = inv * vp
	return Rect2(a, b - a)


## A drag on the map in the Arena moves the camera by as much (the map follows the finger).
func _pan(event: InputEventMouseMotion) -> void:
	if not _dragging and event.position.distance_to(_press_at) <= DRAG_START:
		return
	_dragging = true
	panned = true
	framing = false
	following = false
	_camera.position -= event.relative / _camera.zoom
	var half: Vector2 = get_viewport_rect().size / _camera.zoom * 0.5   # (kept where the camera's limits let it show: no dead drag back)
	var whole := Vector2(world.map.width, world.map.height) * T
	var lo := Vector2(minf(half.x, whole.x * 0.5), minf(half.y, whole.y * 0.5))
	var hi := Vector2(maxf(whole.x - half.x, whole.x * 0.5), maxf(whole.y - half.y, whole.y * 0.5))
	_camera.position = _camera.position.clamp(lo, hi)
	get_viewport().set_input_as_handled()


## Taps on the map (to talk to someone, to place a building). The view always stays on
## the player character: no dragging the map around (playtest, 2026-11-12).
func _unhandled_input(event: InputEvent) -> void:
	if fight_view and _pressed and event is InputEventMouseMotion:
		_pan(event)   # 0.67.1: the Arena's map can be dragged about
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed = true
			_dragging = false
			_press_at = event.position
			_press_ms = Time.get_ticks_msec()
		elif _pressed:
			_pressed = false
			if _dragging:
				_dragging = false
				get_viewport().set_input_as_handled()
			elif event.position.distance_to(_press_at) <= DRAG_START:
				var p := get_global_mouse_position() / T
				var tile := Vector2i(floori(p.x), floori(p.y))
				if Time.get_ticks_msec() - _press_ms >= LONG_MS:
					inspected.emit(tile)
				else:
					tapped.emit(tile)
			get_viewport().set_input_as_handled()


## 0.67.1 (playtest: "don't show corpses and names of corpses during fights. they only appear
## afterwards"): a fight is still going on about `p`: someone alive within FIGHT_NEAR of it is in a
## fight (Combat's state, as the sim has it). Worked out once a frame, and only when someone fallen
## is in sight. View only: the sim keeps the dead where they fell.
const FIGHT_NEAR := 12   # (Combat.NEAR: a fight in sight of where they lie)
var _fighting_frame := -1
var _fighting_at: Array = []

func fight_near(p) -> bool:
	if p == null or world == null:
		return false
	var f := Engine.get_process_frames()
	if f != _fighting_frame:
		_fighting_frame = f
		_fighting_at = []
		for id in world.entity_ids():
			var o = world.entities[id]
			if o.alive and o.pos != null and o.tier == 1 and not o.combat.is_empty():
				_fighting_at.append(o.pos)
	for q in _fighting_at:
		if maxi(absi(q.x - p.x), absi(q.y - p.y)) <= FIGHT_NEAR:
			return true
	return false


## Whether an entity gets a sprite: people and animals (places and groups don't).
static func _drawn(e) -> bool:
	return (e.kind == "person" or e.kind == "animal" or e.kind == "child") and e.pos != null   # 0.45: the buried are off the map; 0.84: children


## 0.45: whether a drawn person or animal shows on the map now: not while away in the
## settlement tier.
static func shown_on_map(e) -> bool:
	return e.tier < 2   # (0.49: tier 3 is further away still)


## How many sprites there should be: everyone drawn but the player character.
func _drawn_count() -> int:
	# 0.79 (perf079: 1.5 ms every tenth frame on the dev PC): the entities' values walked as they are
	# (no lookup by id) and `_drawn` written out; the same count.
	var n := 0
	var pc: int = world.pc
	for e in world.entities.values():
		if (e.kind == "person" or e.kind == "animal" or e.kind == "child") and e.pos != null and e.id != pc:
			n += 1
	return n


# --- floating words (0.11, playtest: "like WoW damage numbers") -----------------------------

## A word or two rising from someone's head and fading: what they did, what hit them.
## `small` is a whisper (0.16: skill gains): tiny, brief, off to the side, and it doesn't
## push the stack of proper floaters up. 0.80 (the designer: "most of it goes during fights. Only big
## moments float"): while `hush` (the fight's screen is up) only a `big` one floats: a kill, a
## critical blow, someone running, a formation holding or charging.
var hush := false
var floats_hushed := 0   # (for the checks: words a fight kept from floating)

func float_text(id: int, text: String, colour := Palette.ON_MAP, small := false, big := false) -> void:
	if hush and not big:
		floats_hushed += 1
		return
	var at: Node2D = _pc if id == world.pc else _people.get(id)
	if at == null or text == "" or not at.visible:   # 0.45: nothing floats over someone away (hidden)
		return
	floated.append(text)
	if floated.size() > FLOATED_MOST:
		floated.remove_at(0)
	var now := Time.get_ticks_msec()
	var stack := 0
	if not small:
		var last: Array = _float_last.get(id, [0, 0])
		stack = (int(last[1]) + 1) if now - int(last[0]) < 600 else 0
		_float_last[id] = [now, stack]
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UI.px(5 if small else 8))
	l.add_theme_font_override("font", UI.font(600))
	l.add_theme_color_override("font_color", colour if colour == Palette.ON_MAP else Palette.on_map(colour))
	l.add_theme_color_override("font_outline_color", Palette.OUTLINE)
	l.add_theme_constant_override("outline_size", 2 if small else 3)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if small else HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(80, 12)
	var name_row := 0 if at == _pc else int(_label_row.get(id, 0))   # 0.59: above their name where it is drawn now
	l.position = at.position + (Vector2(9, -6) if small else Vector2(-40, -30 - LABEL_H * maxi(0, name_row) - 8 * stack))  # a whisper sits beside them, clear of the name and the proper floaters
	if not small:   # 1.6 (floaters_clear_names)
		var fw := UI.font(600).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(8)).x
		l.position.y -= _lift_over_names(Rect2(l.position.x + 40.0 - fw * 0.5, l.position.y + 1.0, fw, 10.0))
	l.z_index = 5
	l.material = _unshaded()   # 0.50.3 (playtest: "xp notifications are dimmed at nighttime"): outside the night's shade, as the fireflies are
	if small:
		l.modulate.a = 0.75
	_people_root.add_child(l)
	if not small:   # 0.59: names it rises across fade while it does (_fade_under_floaters)
		l.set_meta("w", UI.font(600).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(8)).x)   # (its own size: not the names' cache)
		_floats.append(l)
	var secs := FLOAT_SECONDS * (0.5 if small else 1.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - (FLOAT_RISE * 0.5 if small else FLOAT_RISE), secs).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, secs).set_delay(secs * 0.4)
	tw.chain().tween_callback(l.queue_free)


const FLOATED_MOST := 40
var floated := []   # the last words floated, oldest first (for the checks)

## 0.79.3 (the designer: "I'm still getting a bit of lag when I walk past everyone sleeping"): a
## sleeper's z was a Label of its own, themed, tweened and freed: a village asleep made ten a
## second, each its own draw. Now a z is a row in `_z_rows` [at, born msec, text] and one item
## draws them all, as a small float_text did: rising FLOAT_RISE / 2 over half FLOAT_SECONDS,
## at 0.75, fading from 0.4 of that time over that time, gone at 1.4 of it.
var _zs: Node2D
var _z_rows: Array = []

func float_z(id: int, text: String) -> void:
	var at: Node2D = _pc if id == world.pc else _people.get(id)
	if at == null or not at.visible:
		return
	_z_rows.append([at.position + Vector2(9, -6), Time.get_ticks_msec(), text])
	_zs.queue_redraw()


func _draw_zs() -> void:
	if _z_rows.is_empty():
		return
	var now := Time.get_ticks_msec()
	var secs := FLOAT_SECONDS * 0.5
	var font := UI.font(600)
	var px := UI.px(5)
	var top := font.get_ascent(px)
	var keep: Array = []
	for r: Array in _z_rows:
		var age := (now - int(r[1])) / 1000.0
		if age >= secs * 1.4:
			continue
		keep.append(r)
		var a := 0.75 * (1.0 - clampf((age - secs * 0.4) / secs, 0.0, 1.0))
		var at: Vector2 = r[0] + Vector2(0.0, top - FLOAT_RISE * 0.5 * minf(age / secs, 1.0))
		_zs.draw_string_outline(font, at, String(r[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, px, 2, Color(Palette.OUTLINE, Palette.OUTLINE.a * a))
		_zs.draw_string(font, at, String(r[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(Palette.ON_MAP, Palette.ON_MAP.a * a))
	_z_rows = keep


var _unshaded_mat: CanvasItemMaterial

## 0.50.3: one material for every floating word: drawn as if unlit, so the CanvasModulate that
## darkens the map at night doesn't dim them (map_fx's fireflies are drawn the same way).
func _unshaded() -> CanvasItemMaterial:
	if _unshaded_mat == null:
		_unshaded_mat = CanvasItemMaterial.new()
		_unshaded_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return _unshaded_mat


# --- 0.59: names that don't run together -------------------------------------------------------
# The player's 0.58 playtest: "OrrirBreBrida" (three side by side), "Haltamsin", Maud's name over
# Tamsin's, floaters over names, and someone standing on Yara read as her. Each name shown has its
# own line: its place over the head, else a line higher, else under the feet, else two higher;
# with none free it is left out and the name that kept the place says "+1" (hold the tile for
# Who?). The nearest to the player choose first, a hostile before anyone. The player's sprite is
# kept clear, and while someone stands on the player both names show, the player's first. Laid
# out again only when someone shown moves a couple of pixels, comes or goes (a hash of where
# they stand); a floater's crossing is looked at every frame (there are seldom more than two).
const LABEL_H := 8.0          # a name's line, world px (the font's box)
const LABEL_TOP := -18.0      # the top of a name's line over the sprite's centre
const LABEL_PAD := 2.0        # either side of the letters: the outline and a hair of air
const LABEL_SLOTS := [0, 1, -2, 2]   # lines up from its place (-2: under the feet)
const FADED := 0.5            # a name a floater crosses (0.85: was 0.3, read as grey)
const FADE_EVERY := 3         # frames between looks at which names the floaters cross
var _fade_tick := 0
var _label_on := {}           # id -> whether this name is ever shown (not a kept animal's)
var _label_row := {}          # id -> the slot it is drawn at, -1 left out
var _label_more := {}         # id -> how many names left out beside it ("+2")
var _text_w := {}             # text -> its width in world px at the names' size
var _layout_key := -1
var _layout_n := -1
var _shown_names: Array = []  # [id, Label, Sprite2D] laid out last time, for the floaters' fading
var _pc_label: Label
var _floats: Array = []       # the proper floaters rising now
var _faded := {}              # id (or -1, the player) -> true while a floater crosses the name
var labels_laid := 0          # (for the checks: how many times the names were laid out)


## 0.60 (the coordinator, from the phone: a name showed in the gap over the Do button): screen
## rows [top, bottom] the names may show in (main sets it from Hud.map_band each frame); a name
## outside is hidden by its self_modulate (the layout keeps its line; `visible` is the layout's).
## The names sit on the map's canvas, under every HUD and sheet layer, whatever their z.
var name_band := Vector2(-1e9, 1e9)
var names_clipped := 0        # (for the checks: names hidden at the band's edges last frame)

func _clip_names() -> void:
	var ct := get_canvas_transform()
	var clipped := 0
	for nm: Array in _shown_names:
		clipped += _clip_name(nm[1], ct)
	if _pc_label.visible:
		clipped += _clip_name(_pc_label, ct)
	names_clipped = clipped


func _clip_name(l: Label, ct: Transform2D) -> int:
	if not is_instance_valid(l):
		return 0
	var gt := l.get_global_transform()
	var top: float = (ct * gt.origin).y
	var bot: float = (ct * (gt * Vector2(0.0, l.size.y))).y
	var out := l.visible and (top < name_band.x or bot > name_band.y)
	var a := 0.0 if out else 1.0
	if l.self_modulate.a != a:
		l.self_modulate.a = a
	return 1 if out else 0


## 0.60 (playtest: "Kenna" under a sheep, "Hale" cut to "Ha.e" by Maud's sprite): a name's
## z_index, relative to its sprite (z 0, as every person, animal and building is): above them
## all, still in the world's transform; the floaters (5) and a building's ghost (4) stay above.
const NAME_Z := 3

func _name_label(text: String) -> Label:
	var name := Label.new()
	name.text = text
	name.add_theme_font_size_override("font_size", UI.px(6))
	name.add_theme_color_override("font_color", NAME_PLAIN)
	name.z_index = NAME_Z   # 0.60: over every sprite (people, animals, buildings), under the floaters and a ghost
	name.material = _unshaded()   # 0.54.2 (playtest: "don't dim character and animal names at night"): as the floating words are
	name.add_theme_color_override("font_outline_color", Palette.OUTLINE)
	name.add_theme_constant_override("outline_size", 2)
	name.position = Vector2(-30, LABEL_TOP)  # a box wide enough for any name, centred on the sprite (0.11)
	name.size = Vector2(60, LABEL_H)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.grow_horizontal = Control.GROW_DIRECTION_BOTH   # 1.3 (name_centred): a box the letters widen grows both ways
	return name


## 1.3 (name_centred; playtest: a name "isn't centred over their head"): a name wider than
## its 60 px box (or measured before the game's font was on it) grew to the right only, so it sat off
## to one side. The box is fitted to the letters, no narrower than 60, and centred on the sprite,
## once it is on the map and whenever its words change.
const NAME_BOX := 60.0

static func _centre_name(l: Label) -> void:
	l.size = Vector2(0.0, LABEL_H)   # (a Label is never smaller than its letters: this is their width)
	var w: float = maxf(NAME_BOX, l.size.x)
	if l.size.x != w:
		l.size = Vector2(w, l.size.y)
	l.position.x = -w * 0.5


func _base_name(e) -> String:
	return ("+ " + e.name) if need_marks.has(e.id) else e.name   # 0.50


## The name with the count of those left out beside it.
func _set_label_text(id: int) -> void:
	var e = world.entities.get(id)
	var l: Label = _labels.get(id)
	if e == null or l == null:
		return
	var more := int(_label_more.get(id, 0))
	var t := _base_name(e) + ((" +%d" % more) if more > 0 else "")
	if l.text != t:
		l.text = t
		_centre_name(l)
		if guard_marks.has(id):
			_guard_badge(id)
	_layout_key = -1


## 0.64 (playtest: "named cats are still 'Stray cat' on the map"): a name label's words were
## set when its sprite was made and changed only with the help marks or the count beside it,
## so a stray taken in ("Cat"), a kitten grown, or a cat given a name kept the name it was
## first drawn with until the world was loaded again. Every label whose entity is now called
## something else is set again: `ids` those of one event, else every label (once a game hour,
## main._sight_marks). Nothing is laid out again unless a name changed.
## Whether it is shown too: a kept animal's name only once it has one of its own (a hen is "Hen").
func refresh_names(ids: Array = []) -> int:
	var n := 0
	for id in (ids if not ids.is_empty() else _labels.keys()):
		var e = world.entities.get(int(id))
		var l: Label = _labels.get(int(id))
		if e == null or l == null:
			continue
		var more := int(_label_more.get(int(id), 0))
		if l.text != _base_name(e) + ((" +%d" % more) if more > 0 else ""):
			_set_label_text(int(id))
			n += 1
		var on := _shows_name(e)
		if bool(_label_on.get(int(id), false)) != on:
			_label_on[int(id)] = on
			if not on:
				l.visible = false
			_layout_key = -1
			n += 1
	return n


## A name over everyone and every wild or stray animal; over a kept one only when it has been
## given a name of its own (0.64: a cat called Whiskers says so; a penful of hens says nothing).
static func _shows_name(e) -> bool:
	if e.kind == "child":
		return false   # 0.84: a child's name, drawn at their size, is too small to read: tap them to see who
	return not (e.kind == "animal" and e.owner != -1 and not e.ai.has("named"))


func _text_width(l: Label, text: String) -> float:
	var w = _text_w.get(text)
	if w == null:
		var font: Font = l.get_theme_font("font")
		w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x if font != null else text.length() * 4.0
		_text_w[text] = w
	return w


## The line a name takes at a slot, over a sprite at `p` drawn at `sc`.
static func _slot_rect(p: Vector2, sc: float, w: float, slot: int) -> Rect2:
	var top: float = p.y + LABEL_TOP * sc - LABEL_H * slot if slot >= 0 else p.y + (6.0 * sc) + LABEL_H * (-slot - 2)
	return Rect2(p.x - w * 0.5, top, w, LABEL_H)


## `key` and `count` are where the names shown stand and how many, summed by refresh's loop over
## the people (so a frame where nobody moved costs nothing more); with someone walking, laid out
## at most every LAYOUT_EVERY frames (the names ride on their sprites between).
const LAYOUT_EVERY := 6
var _name_rows: Array = []   # the _sprite_list rows of the names shown this frame (refresh's loop gathers them)
var _laid_frame := -100

func _layout_labels(key := -2, count := -1) -> void:
	var pc_p: Vector2 = _pc.position
	var frame := Engine.get_process_frames()
	if key != -2 and key == _layout_key and count == _layout_n:
		_fade_under_floaters()
		return
	if key != -2 and count == _layout_n and frame - _laid_frame < LAYOUT_EVERY:
		_fade_under_floaters()
		return   # (someone walking: the next layout is a few frames off)
	var _lt := Prof.t()
	if key == -2:   # (asked from outside a refresh: the names shown, gathered here)
		_name_rows.clear()
		for row: Array in _sprite_list:
			if row[2] and _label_on.get(row[0], false):
				_name_rows.append(row)
	if _name_rows.any(func(r): return not world.entities.has(r[0]) or not is_instance_valid(r[1])):
		_name_rows = _name_rows.filter(func(r): return world.entities.has(r[0]) and is_instance_valid(r[1]))   # (someone gone this frame)
	_layout_key = key
	_layout_n = count if key != -2 else _name_rows.size()
	_laid_frame = frame
	labels_laid += 1
	# Nearest the player first (a hostile before anyone, the dead last), by a native sort of
	# numbers that carry their row's index (a sort with a callable was half the layout's time).
	var order := PackedFloat64Array()
	var m := _name_rows.size()
	order.resize(m)
	for i in m:
		var row: Array = _name_rows[i]
		var e = world.entities[row[0]]
		var d2: float = minf(1e6, (row[1].position - pc_p).length_squared())
		order[i] = (roundf(d2) + (0.0 if e.hostile and e.alive else 2e6) + (0.0 if e.alive else 4e6)) * 4096.0 + i
	order.sort()
	var cand := []
	cand.resize(m)
	for k in m:
		var row: Array = _name_rows[int(order[k]) % 4096]
		cand[k] = [row[0], row[1], row[1].position]
	_lt = Prof.lap("labels sort", _lt)
	var body := Rect2(pc_p + Vector2(-6, -11), Vector2(12, 16))   # the player's figure, kept clear
	var placed: Array[Rect2] = []
	var owners := []
	var on_pc := false
	for c in cand:
		if absf(c[2].x - pc_p.x) < 10.0 and absf(c[2].y - pc_p.y) < 10.0:
			on_pc = true
			break
	# 0.96 (the designer: "'Your name in green' doesn't show the name in green, or at all; only seen in
	# white when someone shares the tile"): with the setting on, the player's own name is always shown
	# over them, in green; off, only while someone stands on them (0.59), plain
	var green := ScreenSettings.is_pc_green()
	on_pc = on_pc or green
	var pc_col: Color = name_colour(world.pc_entity()) if world.pc_entity() != null else NAME_PLAIN
	if _pc_label.get_theme_color("font_color") != pc_col:
		_pc_label.add_theme_color_override("font_color", pc_col)
	if _pc_label.visible != on_pc:
		_pc_label.visible = on_pc
	if on_pc:
		placed.append(_slot_rect(pc_p, 1.0, _text_width(_pc_label, _pc_label.text) + 2.0 * LABEL_PAD, 0))
		owners.append(-1)
	var more := {}
	var rows := {}
	_shown_names = []
	for c in cand:
		var id: int = c[0]
		var l: Label = _labels[id]
		var sc: float = c[1].scale.y
		var w: float = _text_width(l, _base_name(world.entities[id])) + 2.0 * LABEL_PAD
		var got := -1
		var blocker := -1
		for slot: int in LABEL_SLOTS:
			var r := _slot_rect(c[2], sc, w, slot)
			if r.intersects(body):
				continue
			var hit := -1
			for i in placed.size():
				if placed[i].intersects(r):
					hit = i
					break
			if hit < 0:
				got = slot
				placed.append(r)
				owners.append(id)
				break
			if blocker < 0:
				blocker = hit
		rows[id] = got
		if got == -1 and blocker >= 0 and int(owners[blocker]) >= 0:   # (-2 is a slot: under the feet)
			more[owners[blocker]] = int(more.get(owners[blocker], 0)) + 1
	_lt = Prof.lap("labels place", _lt)
	for c in cand:
		var id: int = c[0]
		var l: Label = _labels[id]
		var slot: int = rows[id]
		var show := slot != -1
		if l.visible != show:
			l.visible = show
		_label_row[id] = slot
		if show:
			var y: float = LABEL_TOP - LABEL_H * slot if slot >= 0 else 6.0 + LABEL_H * (-slot - 2)
			if l.position.y != y:
				l.position.y = y
			_shown_names.append([id, l, c[1], _text_width(l, _base_name(world.entities[id]))])
		if int(_label_more.get(id, 0)) != int(more.get(id, 0)):
			_label_more[id] = int(more.get(id, 0))
			_set_label_text(id)
			_layout_key = key   # (the count is part of this layout, not a reason for another)
	_lt = Prof.lap("labels apply", _lt)
	_fade_under_floaters()
	Prof.lap("labels fade", _lt)


## 1.6 (floaters_clear_names; the designer: "Reduce the amount of times word floaters cross villager names to
## minimize the amount the name turns grey"): how much higher words must start so that nothing they rise
## through (`box`, where they would start, and FLOAT_RISE above it) is anyone's name: just over the highest
## name in the way, then over any that puts in the way. 0 past LIFT_MOST: in a crowd of names there is no
## way round, and words far from the head they came from read as somebody else's; those names fade.
const LIFT_MOST := 34.0

func _lift_over_names(box: Rect2) -> float:
	var names: Array[Rect2] = []
	for n: Array in _shown_names:
		_name_box(n, names)
	if _pc_label.visible:
		_name_box([-1, _pc_label, _pc, _text_width(_pc_label, _pc_label.text)], names)
	var lift := 0.0
	for _i in names.size() + 1:
		var way := Rect2(box.position.x, box.position.y - lift - FLOAT_RISE, box.size.x, box.size.y + FLOAT_RISE)
		var top := INF
		for r in names:
			if way.intersects(r):
				top = minf(top, r.position.y)
		if top == INF:
			return lift
		lift = box.end.y - top + 0.5
		if lift > LIFT_MOST:
			return 0.0
	return 0.0


func _name_box(n: Array, into: Array[Rect2]) -> void:
	var l: Label = n[1]
	var spr: Node2D = n[2]
	if is_instance_valid(l) and l.visible and is_instance_valid(spr):
		into.append(Rect2(spr.position.x - float(n[3]) * 0.5, spr.position.y + l.position.y * spr.scale.y, float(n[3]), LABEL_H))


## A name a rising floater crosses is faded until it has passed (the floater is what's new).
func _fade_under_floaters() -> void:
	if _floats.is_empty():
		if not _faded.is_empty():
			for id in _faded:
				var l: Label = _pc_label if id == -1 else _labels.get(id)
				if l != null and is_instance_valid(l):
					_fade_to(l, 1.0)
			_faded = {}
		return
	_fade_tick += 1
	if _fade_tick % FADE_EVERY != 0:
		return   # (a floater rises 14 px in 1.8 s: looked at every few frames is soon enough)
	var boxes: Array[Rect2] = []
	var gone := false
	for f in _floats:
		if is_instance_valid(f) and not f.is_queued_for_deletion():
			var fw: float = f.get_meta("w", 40.0)
			boxes.append(Rect2(f.position.x + 40.0 - fw * 0.5, f.position.y + 1.0, fw, 10.0))
		else:
			gone = true
	if gone:
		_floats = _floats.filter(func(f): return is_instance_valid(f) and not f.is_queued_for_deletion())
	var now_faded := {}
	for n: Array in _shown_names:
		_fade_test(n, boxes, now_faded)
	if _pc_label.visible:
		_fade_test([-1, _pc_label, _pc, _text_width(_pc_label, _pc_label.text)], boxes, now_faded)
	if now_faded.is_empty() and _faded.is_empty():
		return
	for id in now_faded:
		if not _faded.has(id):
			var l: Label = _pc_label if id == -1 else _labels.get(id)
			if l != null:
				_fade_to(l, FADED)
	for id in _faded:
		if not now_faded.has(id):
			var l: Label = _pc_label if id == -1 else _labels.get(id)
			if l != null and is_instance_valid(l):
				_fade_to(l, 1.0)
	_faded = now_faded


## 0.85 (playtest: "Trader Merethil name occasionally flickers from white to grey": a trader at a
## store among villagers' rising floaters had their name snapped to FADED and back as each passed):
## the name eases there over FADE_SECS, so a floater passing is a soft dip, not a flicker.
const FADE_SECS := 0.35

func _fade_to(l: Label, a: float) -> void:
	var tw = l.get_meta("fade_tw") if l.has_meta("fade_tw") else null
	if tw != null and (tw as Tween).is_valid():
		(tw as Tween).kill()
	if absf(l.modulate.a - a) < 0.01:
		return
	if not is_inside_tree():
		l.modulate.a = a
		return
	var t := l.create_tween()
	t.tween_property(l, "modulate:a", a, FADE_SECS)
	l.set_meta("fade_tw", t)


func _fade_test(n: Array, boxes: Array[Rect2], into: Dictionary) -> void:
	var l: Label = n[1]
	if not is_instance_valid(l) or not l.visible:
		return
	var spr: Node2D = n[2]
	var hw: float = float(n[3]) * 0.5
	var x: float = spr.position.x
	var y: float = spr.position.y + l.position.y * spr.scale.y
	for b in boxes:
		if b.position.y < y + LABEL_H and b.end.y > y and b.position.x < x + hw and b.end.x > x - hw:
			into[n[0]] = true
			return


## Intent: when someone (not the player) starts something new, say so over their head.
func _intent_floaters() -> void:
	var now := Time.get_ticks_msec()
	# 0.79 (perf079: ~0.9 ms a frame for ~230 animals, almost all out of sight): _people's own order,
	# from _sprite_list, where each row says whether it is an animal (a kind never changes), so an
	# animal whose sprite isn't showing (all that the test below needs to fail) is passed over
	# without looking it up.
	for row: Array in _sprite_list:
		var id: int = row[0]
		if row[3] and not (row[1] as Sprite2D).visible:
			continue
		var e = world.entities.get(id)   # 0.92.1 (a phone log: a rotted carcass gone since the count): skip the gone
		if e == null:
			continue
		if e.kind == "animal":
			# 0.70: a wild or feral beast asleep (systems/slumber.gd) floats its z's too, slower
			if e.alive and e.tier == 1 and e.ai.has("asleep") and (row[1] as Sprite2D).visible and now >= int(_next_z.get(id, 0)):
				_next_z[id] = now + 2600 + (id * 137) % 900
				float_z(id, "z")
			continue
		if e.kind != "person" or not e.alive:
			continue
		# 0.23 (playtest: "little z's when people are sleeping"): asleep, not just standing in the hut.
		if e.action != null and e.action.type == "sleep":
			if now >= int(_next_z.get(id, 0)):
				_next_z[id] = now + 1500 + (id * 137) % 700  # not all in step
				float_z(id, "z" if (now / 1500) % 2 == 0 else "Z")
			_last_doing[id] = _doing_words(e)
			# 0.86 (playtest: "Tired: off to bed" popped as villagers woke): their goal is still "sleep"
			# for a moment after waking, until they think again; what was going to bed is said already
			_intent_shown[id] = GOAL_WORDS.sleep
			continue
		if e.tier != 1 and _last_doing.has(id):
			continue   # 0.47 (speed): away, nobody sees them, and they have been seen once (all _last_doing is read for)
		if e.tier == 1 and _last_doing.has(id) and now - int(_intent_at.get(id, -INTENT_GAP_MS)) < INTENT_GAP_MS:
			continue   # 0.79 (speed): floated within the gap, nothing can float yet, and what they are doing in between is never read (the gap's end compares the words of that frame)
		var doing := _doing_words(e)
		# 0.40 (playtest: "we've lost the little... 'doing a thing' 'going to this place'
		# messages. They pop up occasionally but mostly for food and drink"): a change used to
		# float only from one worded thing to another, so everything begun from idling (most
		# things) was silent, and the goals added since 0.37 had no words at all. Now anything
		# new floats, the first sight of someone excepted, at most one every INTENT_GAP_MS each
		# (a change in between floats when the gap is up, if they're still at it).
		if not _last_doing.has(id):
			_last_doing[id] = doing
			_intent_shown[id] = doing
			continue
		_last_doing[id] = doing
		if e.tier != 1:   # away in the settlement tier: nobody sees them
			continue
		if doing == "" or doing == String(_intent_shown.get(id, "")) or now - int(_intent_at.get(id, -INTENT_GAP_MS)) < INTENT_GAP_MS:
			continue
		_intent_shown[id] = doing
		_intent_at[id] = now
		intents_floated += 1
		float_text(id, doing, Palette.ON_MAP)


const ASLEEP_SQUASH := 0.72   # 0.70: a sleeping beast is drawn this much lower (lying down)
## 1.0 (vision_scenes_more: "the wolf hunters build a campfire and sit down to cook their meat"): one of
## a Vision's folk sat down (ai `sit`, set by the scene's `_sit` step: Vision.SIT) is drawn a little
## squat and lower, feet where they were. Only on a framed view (fight_view: the Arena's and the
## Vision's), so the real map's loop asks nothing more.
const SIT_KEY := "sit"
const SIT_SCALE := Vector2(1.0, 0.78)
const SIT_DROP := Vector2(0.0, 2.0)
const INTENT_GAP_MS := 4000   # 0.40: one "doing / going" floater a person per this long (4 game minutes at the design's rate)
var _intent_shown := {}       # id -> the words last floated over them
var _intent_at := {}          # id -> when they were floated (ms)
var intents_floated := 0      # (for the checks)


## What they're doing, as words: the work's label; setting off for another place, where to;
## else the AI's goal.
func _doing_words(e) -> String:
	var a = e.action
	if a != null:
		match a.type:
			"work":
				return _ing(String(defs.get_def("processes", a.process).get("label", "Working")))
			"build":
				return "Building"
			"sleep":
				return "Sleeping"
			"chat":
				if a.has("teach"):   # 1.6 (indoors_together)
					return "Teaching" if int(a.by) == e.id else "Learning"
				return "Chatting"
			"teach":
				return "Teaching"
			"study":
				return "Studying the building"
			"force_chest":   # 0.99: loud, and seen
				return "Breaking a chest open"
			"write":   # 0.68: a plan in ink
				return "Writing a plan"
			"experiment":
				return "Working out a spell"
			"channel":   # 0.58: Tend the land; 0.64: an enchantment ("Casting Warding", not "Wardinging": DoingWords.spell)
				return DoingWords.spell(defs, String(a.get("spell", "")))
			"relax":
				return "Taking it easy"
	var cart: String = Carts.doing_words(world, defs, e) if a != null and a.type == "walk" else ""
	if cart != "":
		return cart   # 0.65: "Hauling stone with the cart" (systems/carts.gd)
	var goal := String(e.ai.get("goal", ""))
	if goal == "come" and world.entities.has(int(e.ai.get("commit", {}).get("for", -1))):
		return "Coming to %s" % world.entities[int(e.ai.commit["for"])].name
	if guard_marks.has(e.id) and goal in ["follow", "sally"]:   # 1.6 (defenders_wait_alive)
		var post := String(guard_marks[e.id])
		match String(e.ai.get("stand", {}).get("d", "")):
			"watch":
				return "On watch for %s" % _the(Places.label(world, post))
			"fire":
				return "Sitting by the fire"
			"hand":
				return "Lending %s a hand" % _the(Places.label(world, post))
		return "Here to defend %s" % _the(Places.label(world, post))
	if goal == "follow" and e.ai.has("follow") and world.entities.has(int(e.ai.follow.get("l", -1))):
		return "With %s" % world.entities[int(e.ai.follow.l)].name   # 0.66: out with whoever leads them
	if goal == "satisfy":   # which need: the worse of food and water
		return _satisfy_words(e)
	if goal == "round" and round_words(world, e) != "":
		return round_words(world, e)
	# 0.40: setting off for another place says where (not a raid: that's "up to something")
	if a != null and a.type == "walk" and not a.path.is_empty() and goal != "raid" and e.pos != null:
		var to: Dictionary = world.map.place_at(Vector2i(int(a.path[-1][0]), int(a.path[-1][1])))
		if not to.is_empty() and String(to.get("id", "")) != String(world.map.place_at(e.pos).get("id", "")):
			return "Heading home" if String(to.get("id", "")) == Places.home_id(world, e) else "Off to %s" % _the(String(to.get("label", "somewhere")))
	return GOAL_WORDS.get(goal, "")


## 1.6 (winter_food_by_trade): on the road to buy food, and where ("" for any other errand).
static func round_words(w, e) -> String:
	var r: Dictionary = e.ai.get("round", {})
	if String(r.get("why", "")) != "buy" or String(r.get("stage", "")) != "out":
		return ""
	for p in w.map.places:
		if String(p.id) == String(r.get("to", "")):
			return "Off to trade for food at %s" % _the(String(p.get("label", "the next village")))
	return ""


## "The homestead" -> "the homestead" (mid-sentence); other names as they are.
static func _the(label: String) -> String:
	return "the" + label.substr(3) if label.begins_with("The ") else label


## Eating or drinking: which, by the lower of the two.
func _satisfy_words(e) -> String:
	var food := float(e.needs.get("food", 100.0))
	var water := float(e.needs.get("water", 100.0))
	if food >= 100.0 and water >= 100.0:
		return GOAL_WORDS.satisfy
	return "Thirsty: off for a drink" if water < food else "Hungry: off to eat"


## Words for every AI goal (sim/systems/ai.gd `_act` and `choose`; tools/check_interface.gd
## holds that none is missing). Idling says so once, when what they were about is done.
const GOAL_WORDS := {
	"sleep": "Tired: off to bed", "warm": "Cold: getting warm", "tend_fire": "Seeing to the fire", "tend_lamp": "Seeing to the torch", "feed_smelter": "Feeding the smelter", "wake_lantern": "Singing the lantern awake",
	"gather_food": "Looking for food", "stock_firewood": "Fetching firewood", "stock_clothes": "Making winter clothes",
	"put_away": "Putting things away", "company": "Looking for company", "build": "Off to build",
	"help": "Going to help", "teach": "Going to teach", "job": "Off to work", "farm": "To the fields",
	"raid": "Up to something", "revenge": "Out for revenge", "satisfy": "Needs something", "smith": "To the forge", "make_tool": "Making a tool", "keep_watch": "Keeping watch by the stores", "fight_fire": "Running to put the fire out", "calling": "Come to see you", "preserve": "Drying food for later", "cook_meal": "Cooking the day's meal", "dress": "Fetching warmer clothes", "kindness": "Bringing someone something", "offer": "Has something to ask",
	# 0.40: the goals since 0.37 (households look ahead), and the rest
	"stock_water": "Fetching water", "supply_plan": "Fetching for the building", "plan_build": "Planning a building",
	"keep_store": "Keeping the food", "rite": "Tending the land", "arm": "Arming", "see_friend": "Off to see someone", "doing": "Seeing to something", "pursue_aim": "Practising", "drill": "Off to drill", "lay_paths": "Laying a path", "be_kind": "Bringing someone cheer", "own_stall": "Off to the stall", "clear_land": "Clearing the woods", "ford": "Breaking up the ford", "textiles": "Spinning and weaving", "plant": "Planting", "tend_planting": "Tending a young tree", "seek_teacher": "Off to learn a spell", "feast": "Off to the feast", "worship": "Off to prayer", "home_craft": "Stitching pelts", "longing": "Working at a craft", "tailor": "Making clothes", "sow_sward": "Sowing fescue", "make_cart": "Making a handcart", "enchant": "Laying an enchantment",
	"tend_animals": "Seeing to the animals", "assign": "Setting a task", "trader": "On the road", "come": "Coming over",
	"remedy": "Seeing to the sick", "take_apart": "Taking something apart",   # 0.46
	"sally": "Leading them out", "follow": "Going out together", "go_home": "Heading home",   # 0.66 (systems/sally.gd)
	"hunt_game": "Off after the game",   # 0.86 (systems/hunt_chore.gd)
	"camp": "Making camp", "camp_watch": "On watch", "forage": "Foraging for the road", "wait": "Waiting here", "strike_camp": "Striking the tent", "board": "Waiting for the boat", "raze": "Setting fires",   # 0.79 (systems/orders.gd; 0.84 board)
	"muster": "Joining the band",   # 0.67 (systems/trip.gd)
	"tithe": "Carrying the tithe",   # 0.69 (systems/pacts.gd)
	"cure": "Going to be healed",   # 1.7 (systems/cure.gd)
	"escort": "Guarding a load",   # 1.6 (systems/escort.gd)
	"waylay": "Watching the road",   # 1.6 (systems/waylay.gd)
	"scout": "Looking about",   # 1.6 (systems/scouts.gd)
	"round": "Off to trade",   # 0.85 (systems/rounds.gd)
	"write_plan": "Writing a plan", "ret_hemp": "Retting hemp",   # 0.68 (systems/calligraphy.gd, hemp.gd)
	"gather_dye": "Gathering dye plants", "cartographer": "Making a map for the watchtower",   # 1.3 (systems/dyes.gd, cartography.gd)
	"tidy_piles": "Tidying up",   # 0.72 (systems/piles.gd)
	"pick_up": "Taking up their things",   # 0.95: what they put down for a fight (systems/carts.gd)
	"idle": "Taking it easy",
}


## "Dig roots" -> "Digging roots", "Forage berries" -> "Foraging berries", "Cut poles" -> "Cutting poles".
static var _ing_memo := {}   # 0.47: label -> its words (asked every frame for everyone at work)

static func _ing(label: String) -> String:
	var known = _ing_memo.get(label)
	if known == null:
		known = _ing_words(label)
		_ing_memo[label] = known
	return known


static func _ing_words(label: String) -> String:
	return DoingWords.of_label(label)   # 0.72: the rule lives in view/doing_words.gd (the chore board's too)


## 0.73: a person's sprite in what they have on and in hand now (Dress.of, drawn by GearArt through
## Pictures.dressed). Dress.sig first, which allocates nothing: only when it moved is the dress read,
## and only when the dress differs is the sprite given the figure for it (made once a look: cached).
## A dressed figure is GearArt.RISE rows taller, so its offset is raised by half that and the figure
## stands where it always did (the walking bob and a hit's shake go from that offset, `base`).
func _dress_sprite(spr: Sprite2D, e) -> void:
	var sig: int = Dress.sig(world, e) if gear_shown else 0
	var had = _dress.get(e.id) if int(spr.get_meta("dress_of", -1)) == e.id else null   # (a sprite new to them: an heir's, one made again)
	if had != null and had[0] == sig and not _dress_due.has(e.id) and (int(had[3]) == 0 or world.time < int(had[3])):
		return
	var dress: Dictionary = Dress.of(world, defs, e) if gear_shown else {"key": "", "parts": []}
	if had != null and String(had[1]) == String(dress.key):
		had[0] = sig
		had[3] = int(dress.get("until", 0))
		_dress_due.erase(e.id)
		return
	if _dress_until != 0 and Time.get_ticks_usec() > _dress_until:
		_dress_due[e.id] = true   # (enough made this frame: next frame)
		return
	var made := GearArt.made
	var t0 := Time.get_ticks_usec()
	var tex: Texture2D = Pictures.dressed(world, defs, e, dress)
	if GearArt.made != made and _dress_until == 0:
		_dress_until = t0 + DRESS_USEC
	spr.texture = tex
	var base := Vector2(0, -3.0 - float(tex.get_height() - T) * 0.5)
	spr.set_meta("base", base)
	spr.offset = base
	var glows := []
	for p: Array in dress.parts:
		if (p[2] as Color).a > 0.0:
			glows.append([GearArt.anchor(String(p[0])), p[2]])
	_dress[e.id] = [sig, String(dress.key), glows, int(dress.get("until", 0))]
	spr.set_meta("dress_of", e.id)
	_dress_due.erase(e.id)
	dress_changes += 1


## 0.73: the enchanted pieces someone is drawn with: [[anchor from the sprite's place (facing right),
## glow colour]], for map_fx's light at night; and whether their sprite faces left.
func dress_glows(id: int) -> Array:
	var d = _dress.get(id)
	return d[2] if d != null else NO_GLOWS


func faces_left(id: int) -> bool:
	var spr: Sprite2D = _pc if id == world.pc else _people.get(id)
	return spr != null and spr.flip_h


## A sprite's small life (0.16): two little hops a tile while walking, a shake while a hit
## still shows, and the dead lying down. The sprite's own offset is kept as its base.
func _step_life(spr: Sprite2D, e, now: int, moving: bool, step: float) -> void:
	if not spr.has_meta(&"base"):   # (0.79: StringName literals, not one made from a String a call)
		spr.set_meta(&"base", spr.offset)
	var base: Vector2 = spr.get_meta(&"base")
	var off := base
	if moving and e.alive:
		off.y -= absf(sin(step * TAU)) * 1.6
	if int(_flash_until.get(e.id, 0)) > now:
		off.x += sin(now * 0.09) * 1.5
	# 0.57 (perf057): set only when it changes: each set redraws the sprite and sends its
	# transform again, every frame for every animal and person in sight standing still.
	if spr.offset != off:
		spr.offset = off
	var rot := 0.0 if e.alive else PI * 0.5
	if spr.rotation != rot:
		spr.rotation = rot
		_upright(spr, rot)


## 0.62.1 (playtest: "a dead body's name label is drawn rotated 90 degrees", the risen guardian's
## corpse): the sprite lies down; its name (and anything else of words on it) stands up. The
## labels go in a holder turned back by as much, so they read and sit as on the living: their
## own place (the name layout sets it) is unchanged.
func _upright(spr: Sprite2D, rot: float) -> void:
	var holder: Node2D = spr.get_node_or_null("Upright")
	if holder == null:
		if rot == 0.0:
			return
		holder = Node2D.new()
		holder.name = "Upright"
		spr.add_child(holder)
		for c in spr.get_children():
			if c is Label:
				c.reparent(holder, false)
	holder.rotation = -rot


## 0.62 (sim/systems/rafts.gd): the raft under whoever rides one, drawn behind their sprite and
## moving with it (a ridden raft is carried on its rider, not among the structures); no walking bob.
const RAFT_DROP := Vector2(0, 3)
const LONGSHIP_SCALE := Vector2(1.8, 1.6)   # 0.77
const LONGSHIP_DROP := Vector2(0, 1)

func _raft_under(spr: Sprite2D, e) -> void:
	var on: bool = e.alive and e.ai.has("raft")
	if on and TileArt.has_long_hull(defs.get_def("structures", String(e.ai.raft.get("type", "raft")))) and Rafts.drawn_long(defs, e.ai.raft):
		_hull_under(spr, e)   # 0.82: a longship three tiles long, in the hulls' layer (1.5: and an oxcart)
		on = false
	elif _hull_of.has(e.id):
		_hull_gone(e.id)
	var r: Sprite2D = spr.get_node_or_null("Raft")
	if r == null:
		if not on:
			spr.remove_meta("raft")
			return
		r = Sprite2D.new()
		r.name = "Raft"
		r.show_behind_parent = true
		r.position = RAFT_DROP
		spr.add_child(r)
		spr.set_meta("raft", true)
	if on:
		var bd: Dictionary = defs.get_def("structures", String(e.ai.raft.get("type", "raft")))
		var tex: Texture2D = TileArt.structure(bd)
		if r.texture != tex:
			r.texture = tex
			# 0.77: a longship is drawn bigger than its tile, so its prow and stern show either side of
			# the crew and its sail above their heads
			var big: bool = int(bd.get("raft", {}).get("crew", 1)) > 1
			r.scale = LONGSHIP_SCALE if big else Vector2.ONE
			r.position = LONGSHIP_DROP if big else RAFT_DROP
	if r.visible != on:
		r.visible = on


## 0.82 (the designer: "Make it three tiles long and pivot around the center tile... then people
## stand one on each tile"): a ridden longship is one sprite in `_hulls` (under every person, over
## the land and whatever is built: its bow and stern pass over anything), its pivot the helm's
## place, so the helm stands on its centre and the crew on its bow and stern (`_screen_at`,
## `seat_offset`: TileArt.hull_seat, their feet on the drawn deck in every facing). It lies the way
## it is stepping (the walk's next tile), else the way it last went (`Rafts.face_of`): two
## subtractions a frame.
## 0.82b: the hull is drawn bare and its mast and sail (the rig, `_rig_of`) are a sprite of their
## own among the people (`_rig_order`): a rider standing behind the mast (higher on the screen) is
## drawn before it, under the sail, and the helm and the rest after it. A turn is never a rotation
## of the pixel art: the hull steps through the hand-drawn pictures between the old facing and the
## new, HULL_STEP_MS each (a 90-degree turn swaps at once, a reversal shows the one between: 0.84,
## square facings only), while the crew slide round the seats of those facings to their new ones
## (`seat_offset`). Nothing is worked out a frame but while a turn runs.
const HULL_STEP_MS := 90.0
var hull_step_ms := HULL_STEP_MS   # (a check slows it down to look at a turn part way)
const HULL_ROUND: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]   # clockwise on the screen (0.84: square facings only)
var _hulls: Node2D
var _hull_of := {}   # helm id -> its longship's Sprite2D
var _rig_of := {}    # helm id -> its mast and sail (a Sprite2D among the people)

func _hull_under(spr: Sprite2D, e) -> void:
	var hull: Sprite2D = _hull_of.get(e.id)
	var rig: Sprite2D = _rig_of.get(e.id)
	if hull == null:
		hull = Sprite2D.new()
		hull.centered = false
		hull.offset = -TileArt.HULL_PIVOT
		hull.set_meta("face", Vector2i.ZERO)
		hull.set_meta("shown", Vector2i.ZERO)
		var cart := Oxcarts.is_cart(e.ai.raft)
		(_carts if cart else _hulls).add_child(hull)   # (1.7: a cart over the fronts of the pens it passes)
		_hull_of[e.id] = hull
		if cart:   # 1.5: no mast on an oxcart
			hull.set_meta("cart", true)
	if rig == null and not hull.has_meta("cart"):
		rig = Sprite2D.new()
		rig.centered = false
		rig.offset = Vector2(TileArt.HULL_RIG_AT) - TileArt.HULL_PIVOT
		rig.texture = TileArt.long_rig(true)
		_people_root.add_child(rig)
		_rig_of[e.id] = rig
	var f := hull_face(e)
	var was: Vector2i = hull.get_meta("face")
	if f != was:
		hull.set_meta("face", f)
		var from: Vector2i = hull.get_meta("shown")
		if from == Vector2i.ZERO or from == f:
			_hull_show(hull, f)
			hull.remove_meta("turn")
		else:
			hull.set_meta("turn", [turn_path(from, f), Time.get_ticks_msec()])
	if hull.has_meta("turn"):
		var turn: Array = hull.get_meta("turn")
		var path: Array = turn[0]
		var gone := float(Time.get_ticks_msec() - int(turn[1]))
		_hull_show(hull, path[mini(int(gone / hull_step_ms) + 1, path.size() - 1)])
		if gone >= hull_step_ms * float(path.size() - 1):
			hull.remove_meta("turn")
	var foot := spr.position + Vector2(0, TileArt.CART_LIFT if hull.has_meta("cart") else 0)
	if hull.position != foot:
		hull.position = foot
		if rig != null:
			rig.position = spr.position
	var shown := spr.visible
	if hull.visible != shown:
		hull.visible = shown
		if rig != null:
			rig.visible = shown
	if rig != null:
		_rig_order(e, hull, rig)


func _hull_show(hull: Sprite2D, f: Vector2i) -> void:
	if hull.get_meta("shown") != f:
		hull.set_meta("shown", f)
		hull.texture = TileArt.long_hull_bare(f) if not hull.has_meta("cart") else TileArt.long_cart(f)


## 0.82b: the facings a turn from `a` to `b` shows, both ends included, a step at a time the
## shorter way round (clockwise for a reversal). 0.84 (boats): square facings only, so a step is 90
## degrees, and a reversal shows the one square to them between.
static func turn_path(a: Vector2i, b: Vector2i) -> Array:
	var i := HULL_ROUND.find(a)
	var j := HULL_ROUND.find(b)
	if i < 0 or j < 0:
		return [a, b]
	var n := HULL_ROUND.size()
	var d := posmod(j - i, n)
	var step := 1 if d <= n / 2 else -1
	var out := [a]
	while i != j:
		i = posmod(i + step, n)
		out.append(HULL_ROUND[i])
	return out


## 0.82b: the facing the hull's picture shows now (an in-between one while a turn runs).
func hull_shown_face(hull: Sprite2D) -> Vector2i:
	return hull.get_meta("shown", Vector2i.ZERO)


## 0.82b: the rig among the people: the crew drawn behind the mast first, then the rig, then the
## helm and the crew in front (all in `_people_root`; the player is drawn after it, and is never
## seated behind the mast: `_drawn_seat`). Moved only when out of that order (boarding, a turn
## carrying someone round behind the mast or out from behind it).
func _rig_order(h, hull: Sprite2D, rig: Sprite2D) -> void:
	var behind := []
	var front := []
	var helm_spr = _people.get(h.id)
	if helm_spr != null:
		front.append(helm_spr)
	var crew: Array = h.ai.raft.get("crew", [])
	for i in crew.size():
		var c = _people.get(int(crew[i]))
		if c == null:
			continue
		(behind if seat_offset(hull, _drawn_seat(h, hull, i)).y < 0.0 else front).append(c)   # (where they are now: part way round a turn too)
	var r := rig.get_index()
	var ok := true
	for b in behind:
		ok = ok and b.get_index() < r
	for o in front:
		ok = ok and o.get_index() > r
	if ok:
		return
	_people_root.move_child(rig, 0)
	for b in behind:
		_people_root.move_child(b, 0)


## 0.82b: the seat one of the crew is drawn in (0 the bow, 1 the stern): their place in the boat's
## list, but the player (drawn over every other person) is never put behind the mast: if their seat
## is, the two seats are swapped.
func _drawn_seat(h, hull: Sprite2D, seat: int) -> int:
	var crew: Array = h.ai.raft.get("crew", [])
	var at := crew.find(world.pc)
	if at < 0 or at > 1 or seat > 1:
		return seat
	if TileArt.hull_seat(hull.get_meta("face"), 1 if at == 0 else -1).y >= 0.0:
		return seat
	return 1 - seat


func _hull_gone(id: int) -> void:
	var hull: Sprite2D = _hull_of.get(id)
	_hull_of.erase(id)
	if hull != null:
		hull.queue_free()
	var rig: Sprite2D = _rig_of.get(id)
	_rig_of.erase(id)
	if rig != null:
		rig.queue_free()


## 0.82: the way a ridden longship lies: toward the tile it is stepping to, else as it last went.
## 0.84 (boats): north, south, east or west only (`Rafts.square`: a corner step lies along the
## square way nearer the one it lay).
func hull_face(h) -> Vector2i:
	var was := Rafts.face_of(h.ai.get("raft"))
	if h.action != null and h.action.type == "walk" and not h.action.path.is_empty() and h.pos != null:
		var d := Vector2i(signi(int(h.action.path[0][0]) - h.pos.x), signi(int(h.action.path[0][1]) - h.pos.y))
		if d != Vector2i.ZERO:
			return Rafts.square(d, was)
	return was


## 0.82: where one of the crew stands from the helm, in world px: seat 0 the bow, 1 the stern, feet
## on the deck (TileArt.hull_seat). 0.82b: while a turn runs, slid round the seats of the facings it
## passes through (eased), never by turning the picture.
func seat_offset(hull: Sprite2D, seat: int) -> Vector2:
	var end := 1 if seat % 2 == 0 else -1
	if not hull.has_meta("turn"):
		return TileArt.hull_seat(hull.get_meta("face", Vector2i(1, 0)), end)
	var turn: Array = hull.get_meta("turn")
	var path: Array = turn[0]
	var k := path.size() - 1
	var u := clampf(float(Time.get_ticks_msec() - int(turn[1])) / (hull_step_ms * float(k)), 0.0, 1.0)
	u = u * u * (3.0 - 2.0 * u) * float(k)
	var j := mini(int(u), k - 1)
	return TileArt.hull_seat(path[j], end).lerp(TileArt.hull_seat(path[j + 1], end), u - float(j))


## 0.82: the longship drawn under a helm (a check's view of it), or null.
func hull_sprite(helm_id: int):
	return _hull_of.get(helm_id)


## 0.82b: its mast and sail (a check's view of them), or null.
func hull_rig(helm_id: int):
	return _rig_of.get(helm_id)


## Hulls whose helm is no longer drawn or aboard (died, stepped off out of sight, left): let go.
## Per frame, over the hulls (none, or one or two).
func _hulls_tidy() -> void:
	for id in _hull_of.keys():
		var h = world.entities.get(id)
		var spr = _pc if id == world.pc else _people.get(id)
		if h == null or not h.alive or not h.ai.has("raft") or spr == null:
			_hull_gone(id)
		elif not spr.visible and _hull_of[id].visible:
			_hull_of[id].visible = false
			if _rig_of.has(id):
				_rig_of[id].visible = false


## 0.63 (playtest: "a pitched tent under you is hidden by your own sprite... standing in it, nothing on
## the map says you are in a tent"): someone standing in a pitched tent is drawn inside it: the tent's
## front over their sprite, its doorway cut out, so the tent shows whole and they show in its door.
static var _tent_front: ImageTexture = null
const TENT_DOOR := Color8(0x3e, 0x2c, 0x1b)   # TileArt's tent palette "d": the dark of the door

func _tent_door(spr: Sprite2D, e) -> void:
	var s = world.structure_at(e.pos) if e.alive and e.pos != null and not e.ai.has("raft") else null
	var walking: bool = e.action != null and e.action.type == "walk" and not e.action.path.is_empty()
	var on: bool = s != null and String(s.type) == "tent" and not walking
	var f: Sprite2D = spr.get_node_or_null(^"TentFront")   # (0.79: a NodePath literal, not one made from a String every frame for everyone in sight)
	if f == null:
		if not on:
			return
		if _tent_front == null:
			var img: Image = TileArt.structure(defs.get_def("structures", "tent")).get_image()
			img.convert(Image.FORMAT_RGBA8)
			for y in img.get_height():
				for x in img.get_width():
					var c := img.get_pixel(x, y)
					if c.a > 0.0 and absf(c.r - TENT_DOOR.r) + absf(c.g - TENT_DOOR.g) + absf(c.b - TENT_DOOR.b) < 0.03:
						img.set_pixel(x, y, Color(0, 0, 0, 0))
			_tent_front = ImageTexture.create_from_image(img)
		f = Sprite2D.new()
		f.name = "TentFront"
		f.texture = _tent_front
		spr.add_child(f)
		spr.move_child(f, 0)   # (over the sprite, under its name)
	if f.visible != on:
		f.visible = on


## 0.46: 1 + how much a light overlaps the other lit fires' (each 0..1 by how far apart
## the two are against their reaches) x OVERLAP_DIM: what its energy is divided by.
## 0.55: `me` is its place in _share_lights, `lit` which of them are lit (the same sum, in the
## same order, as over every light on the map: the rest are out of reach).
func _overlap_share(me: int, lit: PackedByteArray) -> float:
	var mine: Array = _share_lights[me]
	var r1: float = 48.0 * float(mine[2])
	var at: Vector2 = mine[1]
	var share := 1.0
	for j in _share_lights.size():
		if j == me or lit[j] == 0:
			continue
		var other: Array = _share_lights[j]
		var reach: float = r1 + 48.0 * float(other[2])
		var d: float = at.distance_to(other[1])
		if d < reach:
			share += OVERLAP_DIM * (1.0 - d / reach)
	return share
