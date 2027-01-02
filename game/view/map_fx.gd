extends Node2D
## Small life on the map (0.16): glints on water, smoke from a lit hearth or forge, embers
## over a campfire. Drawn each frame for the tiles in view only; everything comes from a
## hash of the tile and the clock, so nothing is stored and nothing is random.

const Snares := preload("res://sim/systems/snares.gd")
const TileArt := preload("res://view/tile_art.gd")
const Prof := preload("res://sim/core/prof.gd")
const Features := preload("res://sim/core/features.gd")   # 0.79 (costs079): tools only
const T := TileArt.TILE

var world
var defs
var camera: Camera2D
var _t := 0.0
var _lt := 0.0           # 0.48.1: the living things' clock: only moves while game time runs (playtest: "the flocks of birds fly by while the world is paused")
var _lt_at := -1        # the game time it last moved at
var view = null    # the map view (for where people are drawn between tiles)
var _bursts := []  # [{at, kind, t0}]: spells just cast (0.31+)
const NO_FX := {}
const NO_LIST := []   # 0.73
var _water := {}   # terrain id -> true
var _fish := ""    # the process that takes fish from water ("-" if the data has none)
const PATCH := 160.0      # 0.31+: the size of the repeating patch of falling rain and snow, in pixels
const FISH_EVERY := 14.0   # seconds between one tile's leaps
const FISH_SHOWS := 0.07   # of that, the leap: about one water tile in fourteen at a time
const Farming := preload("res://sim/systems/farming.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Clock := preload("res://sim/core/clock.gd")
const Strain := preload("res://sim/systems/strain.gd")
# 0.48 (playtest: "the map is pretty dead, let's add some more life to it"): small life drawn
# from the view's own hash and clock (nothing in the world, nothing random): a flock of birds
# crossing now and then by day, butterflies over the summer meadows, ducks on the water,
# fireflies on summer nights, crows on the fields out of summer (0.83.3: that fly off when anyone comes
# within a tile of them, and come back later).
const BIRD_PATCH := 640.0   # px: one flock's patch of sky (40 tiles); each crosses it once a BIRD_EVERY
const BIRD_EVERY := 40.0    # seconds between one patch's flocks
const BIRD_CROSS := 11.0    # seconds a flock takes to cross its patch
var _meadow := {}           # terrain id -> true: what butterflies and fireflies keep to (meadow and grass)
var _glow: Node2D           # fireflies: drawn unshaded, so the night's shade doesn't put them out
# 0.61 (the small hours: at night every lit fire's light is worked out for every pixel of each
# drawn thing whose bounds it touches, and the weather's veil covers the whole view): the veil is
# its own canvas item that the fires don't light (it is a tenth-dark wash: what they added to it
# was about a hundredth), and the drops and the fires' smoke, drawn after it as before, another.
# The order of what is drawn is as it was: this node's own, the veil, the drops and smoke, the glow.
var _haze: Node2D
var _over: Node2D
var _night_x := Vector4i(0, -1, 0, -1)   # the tiles in view, for _glow
var _fields: Array = []     # the fields, for the crows
var _fields_n := -1


func setup(p_world, p_defs, p_camera: Camera2D) -> void:
	world = p_world
	defs = p_defs
	camera = p_camera
	for id in defs.ids("terrain"):
		var d: Dictionary = defs.get_def("terrain", id)
		if "water" in d.get("tags", []) and not "reeds" in d.get("tags", []):
			_water[id] = true
		if "meadow" in d.get("tags", []) or id == "grass":
			_meadow[id] = true
		if "ore" in d.get("tags", []):
			_ore[id] = true
	_haze = Node2D.new()
	_haze.light_mask = 0
	add_child(_haze)
	_haze.draw.connect(_draw_haze)
	_over = Node2D.new()
	add_child(_over)
	_over.draw.connect(_draw_over)
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_fires = Node2D.new()   # 1.7: as `_glow`, and under it
	_fires.material = mat
	_fires.z_index = 2
	add_child(_fires)
	_fires.draw.connect(_draw_fires)
	_glow = Node2D.new()
	_glow.material = mat
	_glow.z_index = 2   # 0.79.3: over the night's lightmap (map_view LIGHTMAP_Z), as it stood outside the shade
	add_child(_glow)
	_glow.draw.connect(_draw_glow)


## 0.46: whether anyone lives at the place a tile belongs to (a village's area or its
## outskirts, Places.on_outskirts), the lived-in places worked out once a game hour: a
## workshop's or smokehouse's chimney smokes only where people live.
var _lived := []   # the areas of the places someone lives at
var _lived_hour := -1

const Places := preload("res://sim/systems/places.gd")   # 0.47: (load() was 40 us a call, a call a chimney a frame)

func _lived_in(at: Vector2i) -> bool:
	var hour: int = world.time / 3600
	if hour != _lived_hour:
		_lived_hour = hour
		var ids := {}
		for id in world.entity_ids():
			var e = world.entities[id]
			if e.kind == "person" and e.alive:
				var h: String = Places.home_id(world, e)
				if h != "" and world.place_ids.has(h):
					ids[h] = true
		_lived = ids.keys().map(func(h): return Places.area(world, h))
	for a in _lived:
		if Places.on_outskirts(world, a, at):
			return true
	return false


## 0.47 (speed: every tile in view was looked up twice a frame, ~6 ms on the dev PC): a row's water
## tiles (x ascending), listed the first time the row is drawn; listed again if the ground is
## worked (Map.worked_sig) or the map changes.
## 0.57 (perf057): the structures that may smoke or glow (a kind that burns, or a look with a
## chimney), in the structures' order, listed again whenever the structures change
## (`World.structures_gen` and their number): every other kind was passed over by the loop.
var _smoke_key := []
var _smoke: Array = []

func _smokers() -> Array:
	var key := [world.get_instance_id(), world.structures_gen, world.structures.size()]
	if key != _smoke_key:
		_smoke_key = key
		_smoke = []
		for s in world.structures:
			var d: Dictionary = defs.get_def("structures", s.type)
			if d.has("burns") or TileArt.has_chimney(d):
				_smoke.append(s)
	return _smoke


var _wrows: Array = []
var _wrows_key := []
var _mrows: Array = []   # 0.48: the same, for meadow tiles
var _orows: Array = []   # 0.54.2: and for ore
var _srows: Array = []   # 0.96: and the few tree tiles a squirrel may show on (one in SQ_ONE, by the hash)
var _ore := {}           # terrain id -> true: ore ground, which glints now and then
var _mine := ""          # the process that works ore out ("-" if the data has none)
const GLINT_EVERY := 7.0    # 0.54.2: seconds between one ore tile's glints (a third of the tiles ever glint)
const GLINT_SHOWS := 0.05   # of that, the glint: about a third of a second


func _ore_xs(y: int) -> PackedInt32Array:
	var xs = _orows[y]
	if xs == null:
		xs = PackedInt32Array()
		for x in world.map.width:
			if _ore.has(world.map.terrain_at(Vector2i(x, y))):
				xs.append(x)
		_orows[y] = xs
	return xs

func _water_xs(y: int) -> PackedInt32Array:
	var xs = _wrows[y]
	if xs == null:
		xs = PackedInt32Array()
		for x in world.map.width:
			if _water.has(world.map.terrain_at(Vector2i(x, y))):
				xs.append(x)
		_wrows[y] = xs
	return xs


## 0.96: the row's tree tiles a squirrel may show on: plain woods (not a thicket), one in SQ_ONE by
## the tile's hash, so a frame looks at a handful, never every tree in view.
func _squirrel_xs(y: int) -> PackedInt32Array:
	var xs = _srows[y]
	if xs == null:
		xs = PackedInt32Array()
		for x in world.map.width:
			if world.map.terrain_at(Vector2i(x, y)) == "forest" and _hash(x * 7 + 3, y * 5 + 1) % SQ_ONE == 0:
				xs.append(x)
		_srows[y] = xs
	return xs


func _meadow_xs(y: int) -> PackedInt32Array:
	var xs = _mrows[y]
	if xs == null:
		xs = PackedInt32Array()
		for x in world.map.width:
			if _meadow.has(world.map.terrain_at(Vector2i(x, y))):
				xs.append(x)
		_mrows[y] = xs
	return xs


func _process(delta: float) -> void:
	_t += delta
	if world != null and int(world.time) != _lt_at:
		if _lt_at >= 0:
			_lt += delta
		_lt_at = int(world.time)
	queue_redraw()
	if _haze != null:
		_haze.queue_redraw()
		_over.queue_redraw()
	if _glow != null:
		_glow.queue_redraw()
	if _fires != null and absf(_t - _fires_at) >= FIRES_EVERY:
		_fires.queue_redraw()


static func _hash(x: int, y: int) -> int:
	var h := (x * 73856093) ^ (y * 19349663)
	return absi(h ^ (h >> 13))


func _draw() -> void:
	if world == null or camera == null:
		return
	var _pt := Prof.t()
	_draw_all()
	Prof.lap("fx draw", _pt)


func _draw_all() -> void:
	var half := get_viewport_rect().size / camera.zoom * 0.5
	# 0.57 (playtest: "As I walk to the right, the rain animation takes a second to render, so it's
	# only raining on half the screen"): the land in view is about where the camera is looking,
	# which trails the character (position smoothing); its node's own position is the character,
	# so walking drew the weather, the night and the rest a few tiles ahead of the screen.
	var c := camera.get_screen_center_position()
	var x0 := maxi(0, int(floor((c.x - half.x) / T)) - 1)
	var x1 := mini(world.map.width - 1, int(ceil((c.x + half.x) / T)) + 1)
	var y0 := maxi(0, int(floor((c.y - half.y) / T)) - 1)
	var y1 := mini(world.map.height - 1, int(ceil((c.y + half.y) / T)) + 1)
	var wkey := [world.map.get_instance_id(), world.map.worked_sig]
	if wkey != _wrows_key:
		_wrows_key = wkey
		_wrows = []
		_wrows.resize(world.map.height)
		_mrows = []
		_mrows.resize(world.map.height)
		_orows = []
		_orows.resize(world.map.height)
		_srows = []
		_srows.resize(world.map.height)
		_sq_key = []
	# Water: a glint or two on some tiles, each on its own slow beat. (0.48: and ducks by day
	# out of winter, in the same pass over the water.)
	var ducks: bool = Clock.daylight(world.time, defs.config.calendar) > 0.6 and Clock.season(world.time, defs.config.calendar) != "winter"
	var _pp := Prof.t()   # (0.79 costs079: the parts of "fx draw", "fx draw:<part>")
	for y in range(y0, y1 + 1):
		var xs_water: PackedInt32Array = _water_xs(y)
		for i_ in range(xs_water.bsearch(x0), xs_water.size()):   # 0.47 (speed): the water tiles of the row, not every tile in view
			var x: int = xs_water[i_]
			if x > x1:
				break
			if world.bridge_at(Vector2i(x, y)):   # (0.44: not through a bridge's deck)
				continue
			var h := _hash(x, y)
			if ducks and h % 29 == 0:
				_duck(x, y, h)
			if h % 3 != 0:
				continue
			var beat := fmod(_t * 0.6 + float(h % 97) / 97.0, 1.0)
			if beat > 0.35:
				continue
			var a := sin(beat / 0.35 * PI)
			var px := Vector2(x * T + 2 + (h >> 4) % 11, y * T + 3 + (h >> 9) % 10)
			draw_rect(Rect2(px, Vector2(3, 1)), Color(1, 1, 1, 0.55 * a))
			draw_rect(Rect2(px + Vector2(1, -1), Vector2(1, 1)), Color(1, 1, 1, 0.35 * a))
	_pp = Prof.lap("fx draw:water", _pp)
	# 0.29 (playtest: "little fish splashing icons so it's obvious when there are no fish"):
	# every stretch of water with fish to catch shows one leaping now and then, each on its
	# own long beat so only a few show at once; fished-out water and winter water lie still.
	if _fish == "":
		for pid in defs.ids("processes"):
			var pd: Dictionary = defs.get_def("processes", pid)
			if pd.get("kind", "") == "gather" and pd.get("requires", {}).get("terrain_tag", "") == "water" and pd.has("depletes_source"):
				_fish = pid
				break
		if _fish == "":
			_fish = "-"
	if _fish != "-" and Farming.in_season(world, defs, _fish):
		var out = world.depleted.get(_fish)
		for y in range(y0, y1 + 1):
			var xs_water: PackedInt32Array = _water_xs(y)
			for i_ in range(xs_water.bsearch(x0), xs_water.size()):   # 0.55: from the first in view (bsearch), not the row start: a 4x map has twice the row
				var x: int = xs_water[i_]
				if x > x1:
					break
				var p := Vector2i(x, y)
				if world.bridge_at(p):
					continue
				var h := _hash(x, y)
				var beat := fmod(_lt / FISH_EVERY + float(h % 251) / 251.0, 1.0)
				if beat > FISH_SHOWS:
					continue
				if out != null and out.has(p) and int(out[p]) > world.time:
					continue
				var k := beat / FISH_SHOWS            # 0..1 through the leap
				var c0 := Vector2(x * T + 5 + (h >> 5) % 6, y * T + 9 + (h >> 11) % 4)
				var up := sin(k * PI) * 6.0
				var at := c0 + Vector2((k - 0.5) * 6.0, -up)
				draw_rect(Rect2(at, Vector2(3, 2)), Color(0.82, 0.88, 0.92, 0.95))          # the fish
				draw_rect(Rect2(at + Vector2(-1 if k < 0.5 else 3, 0), Vector2(1, 1)), Color(0.55, 0.65, 0.72, 0.95))
				var ring := 2.0 + k * 4.0                                                    # and its ripple
				draw_rect(Rect2(c0 + Vector2(-ring, 1), Vector2(ring * 2.0, 1)), Color(1, 1, 1, 0.5 * (1.0 - k)))
	_pp = Prof.lap("fx draw:fish", _pp)
	if not Features.off.has("fx life"):
		_draw_squirrels(x0, x1, y0, y1)
	_pp = Prof.lap("fx draw:squirrels", _pp)
	_draw_ore(x0, x1, y0, y1)
	_pp = Prof.lap("fx draw:ore", _pp)
	if not Features.off.has("fx life"):   # (0.79 costs079: tools only, the cost of a layer)
		_draw_life(x0, x1, y0, y1)
	_pp = Prof.lap("fx draw:life", _pp)
	_draw_crops(x0, x1, y0, y1)   # 0.57: what wants tending now, blight (0.68: a quickening and the spells glow, on `_glow`)
	Prof.lap("fx draw:crops", _pp)


## 0.61: the weather's veil over the land in view (on `_haze`, unlit by the fires).
func _draw_haze() -> void:
	if world == null or camera == null:
		return
	var sky := Weather.sky(world, defs)
	if sky == "fair":
		return
	var v := _view_now()
	var area := Rect2(Vector2(v.x, v.z) * T, Vector2(v.y - v.x + 1, v.w - v.z + 1) * T)
	_haze.draw_rect(area, Color(0.12, 0.14, 0.22, 0.22 if sky == "storm" else 0.1))


## The tiles in view (as _draw_all works them out: the camera's centre, which trails the character).
func _view_now() -> Vector4i:
	var half := get_viewport_rect().size / camera.zoom * 0.5
	var c := camera.get_screen_center_position()
	return Vector4i(maxi(0, int(floor((c.x - half.x) / T)) - 1), mini(world.map.width - 1, int(ceil((c.x + half.x) / T)) + 1),
			maxi(0, int(floor((c.y - half.y) / T)) - 1), mini(world.map.height - 1, int(ceil((c.y + half.y) / T)) + 1))


## 0.61: the falling rain or snow, then the fires' smoke and embers (on `_over`, over the veil).
func _draw_over() -> void:
	if world == null or camera == null:
		return
	var _pt := Prof.t()
	var v := _view_now()
	var x0 := v.x
	var x1 := v.y
	var y0 := v.z
	var y1 := v.w
	if not Features.off.has("fx weather"):   # (0.79 costs079: tools only)
		_draw_sky(x0, x1, y0, y1)
	var _pp := Prof.lap("fx over:sky", _pt)   # (0.79 costs079: the parts of "fx over")
	# Fires: smoke from a roofed hearth or a forge, embers over an open fire.
	for s in (_smokers() if not Features.off.has("fx smoke") else []):   # 0.57 (perf057): only the kinds that can smoke, in the structures' order (all 265 were asked their kind every frame: ~2.4 ms on the dev PC)
		var sx: int = s.pos[0]
		var sy: int = s.pos[1]
		if sx < x0 - 3 or sx > x1 + 1 or sy < y0 - 1 or sy > y1 + 4:
			continue
		var d: Dictionary = defs.get_def("structures", s.type)
		var chimney: bool = TileArt.has_chimney(d)   # 0.40: a look that names its chimney (the smokehouse)
		if d.has("burns"):
			if float(s.get("fuel", 0.0)) <= 0.0:
				continue
		elif not chimney or not _lived_in(Vector2i(sx, sy)):   # 0.46: the smokehouse's and the workshop's stoves, kept in while people live there
			continue
		var fp: Array = d.footprint
		var roofed: bool = chimney or int(d.get("capacity", 0)) > 0 or "forge" in d.get("station_tags", [])
		if roofed:
			var from := Vector2(sx * T, sy * T) + TileArt.chimney(d) if chimney else Vector2((sx + fp[0] * 0.5 + 0.35) * T, sy * T + 2)
			var worked := _at_work.has(int(s.id))   # 1.7: thicker while somebody works at it
			var puffs := 6 if worked else 4
			for i in puffs:
				var p := fmod(_t * 0.22 + float(i) / float(puffs) + float(_hash(sx, sy) % 50) / 50.0, 1.0)
				var at := from + Vector2(sin(p * 5.0 + i) * 2.5 + p * 4.0, -p * (28.0 if worked else 22.0))
				var r := (2.0 if worked else 1.5) + p * 2.5
				_puff(_over, at, r, Color(0.92, 0.9, 0.86, (0.75 if worked else 0.55) * (1.0 - p)))
		else:
			var from := Vector2((sx + 0.5) * T, (sy + 0.4) * T)
			for i in 3:
				var p := fmod(_t * 0.7 + i * 0.33 + float(_hash(sx, sy) % 50) / 50.0, 1.0)
				var at := from + Vector2(sin(p * 9.0 + i * 2.0) * 3.0, -p * 12.0)
				_over.draw_rect(Rect2(at, Vector2(1, 1)), Color(1.0, 0.75 - 0.3 * p, 0.25, 0.9 * (1.0 - p)))
	_pp = Prof.lap("fx over:smoke", _pp)
	_draw_omen()
	_pp = Prof.lap("fx over:omen", _pp)
	for s in world.fires:   # 0.77: a building alight: scorched, and dark smoke pouring off it (its flames are on `_glow`)
		_draw_fire_smoke(s, x0, x1, y0, y1)
	Prof.lap("fx over:burning", _pp)
	Prof.lap("fx over", _pt)


## 0.76 (sim/systems/omens.gd): today's omen, while it lasts: a sign OMEN_TILES from the player
## toward what it points at, never in the way. A white stag at the edge of sight, a glint on the
## ground, a hawk circling. View only: nothing here touches the world.
const OMEN_TILES := 6.0
const STAG := Color(0.96, 0.95, 0.9)
const STAG_SHADE := Color(0.72, 0.7, 0.66)
const HAWK := Color(0.32, 0.22, 0.14)

func omen_at(pc) -> Vector2:   # where the sign is drawn (world pixels), or (-1, -1)
	var o = pc.ai.get("omen") if pc != null else null
	if o == null or pc.pos == null or int(world.time) >= int(o.get("until", 0)):
		return Vector2(-1, -1)
	var from: Vector2 = view.screen_pos_now(pc) if view != null else (Vector2(pc.pos) + Vector2(0.5, 0.5)) * T
	var to := (Vector2(int(o.x), int(o.y)) + Vector2(0.5, 0.5)) * T
	var d := to - from
	if d.length() < 1.0:
		return from + Vector2(0, -T * 2)
	return from + d.normalized() * minf(d.length(), OMEN_TILES * T)


func _draw_omen() -> void:
	var pc = world.pc_entity()
	if pc == null:
		return
	var at := omen_at(pc)
	if at.x < 0.0:
		return
	var sign := String(pc.ai.omen.get("sign", "hawk"))
	var a := 0.75 + 0.25 * sin(_t * 1.3)
	match sign:
		"glint":   # a pale gold flare, now and then
			var k := fmod(_t * 0.5, 1.0)
			var f := sin(clampf(k / 0.4, 0.0, 1.0) * PI) if k < 0.4 else 0.0
			_over.draw_rect(Rect2(at - Vector2(1, 1), Vector2(2, 2)), Color(1.0, 0.92, 0.55, 0.6 + 0.4 * f))
			var r := 1.0 + 4.0 * f
			_over.draw_line(at - Vector2(r, 0), at + Vector2(r, 0), Color(1.0, 0.95, 0.7, f), 1.0)
			_over.draw_line(at - Vector2(0, r), at + Vector2(0, r), Color(1.0, 0.95, 0.7, f), 1.0)
		"stag":   # a white stag, standing, its head turning now and then
			var b := at + Vector2(-5, -6)
			var c := Color(STAG, a)
			var sh := Color(STAG_SHADE, a)
			_over.draw_rect(Rect2(b + Vector2(0, 3), Vector2(9, 4)), c)                    # the body
			for lx in [0, 2, 6, 8]:                                                          # the legs
				_over.draw_rect(Rect2(b + Vector2(lx, 7), Vector2(1, 4)), sh)
			var hx := 9.0 if fmod(_t, 6.0) < 4.0 else 7.0
			_over.draw_rect(Rect2(b + Vector2(hx - 1, 0), Vector2(2, 4)), c)               # the neck
			_over.draw_rect(Rect2(b + Vector2(hx - 1, -1), Vector2(3, 2)), c)              # the head
			_over.draw_line(b + Vector2(hx, -1), b + Vector2(hx - 2, -5), sh, 1.0)          # the antlers
			_over.draw_line(b + Vector2(hx + 1, -1), b + Vector2(hx + 3, -5), sh, 1.0)
			_over.draw_line(b + Vector2(hx - 1, -3), b + Vector2(hx - 3, -3), sh, 1.0)
			_over.draw_line(b + Vector2(hx + 2, -3), b + Vector2(hx + 4, -3), sh, 1.0)
		_:   # "hawk": circling over the spot, its shadow under it
			var ang := _t * 1.4
			var p := at + Vector2(cos(ang), sin(ang) * 0.5) * 10.0 + Vector2(0, -14)
			var dirx := -sin(ang)
			_puff(_over, at + Vector2(cos(ang), sin(ang) * 0.5) * 10.0, 1.5, Color(0, 0, 0, 0.18))
			var flap := 1.0 + sin(_t * 6.0) * 1.0
			_over.draw_line(p, p + Vector2(-4, -flap), Color(HAWK, a), 1.5)
			_over.draw_line(p, p + Vector2(4, -flap), Color(HAWK, a), 1.5)
			_over.draw_rect(Rect2(p + Vector2(-1 if dirx < 0 else 0, -1), Vector2(2, 2)), Color(HAWK, a))


## 0.99.1 (a perf test at Hearthfold: 616-656 draw calls a frame against Ithevael's 96, its many
## chimneys' smoke a circle a puff): a puff of smoke as a disc picture. A circle is a polygon, a
## draw call of its own in the compatibility renderer; pictures of one texture go in one batch.
static var _disc: Texture2D = null

func _puff(c: CanvasItem, at: Vector2, r: float, col: Color) -> void:
	if _disc == null:
		var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
		for y in 32:
			for x in 32:
				img.set_pixel(x, y, Color(1, 1, 1, clampf(16.0 - Vector2(x + 0.5 - 16.0, y + 0.5 - 16.0).length(), 0.0, 1.0)))
		_disc = ImageTexture.create_from_image(img)
	c.draw_texture_rect(_disc, Rect2(at - Vector2(r, r), Vector2(r * 2.0, r * 2.0)), false, col)


## 0.77 (systems/burning.gd): a burning building's scorch and smoke: a thin grey thread while it
## smoulders, a dark column leaning with the drift once it has caught, thicker as it burns hotter.
func _draw_fire_smoke(s: Dictionary, x0: int, x1: int, y0: int, y1: int) -> void:
	var sx: int = s.pos[0]
	var sy: int = s.pos[1]
	var fp: Array = defs.get_def("structures", s.type).footprint
	if sx + int(fp[0]) < x0 - 2 or sx > x1 + 2 or sy + int(fp[1]) < y0 - 2 or sy > y1 + 6:
		return
	var f: Dictionary = s.fire
	var heat := clampf(float(f.h), 0.0, 1.0)
	_over.draw_rect(Rect2(Vector2(sx * T, sy * T), Vector2(int(fp[0]) * T, int(fp[1]) * T)), Color(0.05, 0.03, 0.02, 0.45 * clampf(float(f.b), 0.0, 1.0)))
	var caught := int(f.get("c", 0)) == 1
	var puffs := 3 if not caught else 4 + roundi(heat * 6.0)
	for tx in int(fp[0]):
		var from := Vector2((sx + tx + 0.5) * T, (sy + 0.3) * T)
		for i in puffs:
			var p := fmod(_t * (0.3 if caught else 0.2) + float(i) / float(puffs) + float(_hash(sx + tx, sy) % 50) / 50.0, 1.0)
			var at := from + Vector2(sin(p * 4.0 + i + tx) * 3.0 + p * 10.0, -p * (26.0 + 24.0 * heat))
			var r := (1.5 + p * 3.0) * (1.0 + heat * 1.2 if caught else 0.8)
			var g := 0.22 if caught else 0.7
			_puff(_over, at, r, Color(g, g * 0.95, g * 0.9, (0.7 if caught else 0.45) * (1.0 - p)))


## 0.77: a burning building's flames, unshaded so they light the night: a few tongues a tile,
## taller and more of them as it burns hotter, flickering by the view's clock; a smoulder is
## only a glow of embers along its foot.
func _draw_flames(x0: int, x1: int, y0: int, y1: int) -> void:
	for s in world.fires:
		var sx: int = s.pos[0]
		var sy: int = s.pos[1]
		var fp: Array = defs.get_def("structures", s.type).footprint
		if sx + int(fp[0]) < x0 - 1 or sx > x1 + 1 or sy + int(fp[1]) < y0 - 1 or sy > y1 + 2:
			continue
		var f: Dictionary = s.fire
		var heat := clampf(float(f.h), 0.0, 1.0)
		var caught := int(f.get("c", 0)) == 1
		for ty in int(fp[1]):
			for tx in int(fp[0]):
				var h := _hash(sx + tx, sy + ty)
				var base := Vector2((sx + tx) * T, (sy + ty + 1) * T - 2)
				if not caught:
					for i in 3:
						var a := 0.5 + 0.5 * sin(_t * 6.0 + float(h % 37) + i * 2.1)
						_glow.draw_rect(Rect2(base + Vector2(2 + i * 5 + (h >> (i + 2)) % 3, -1), Vector2(2, 1)), Color(1.0, 0.45, 0.1, 0.5 + 0.4 * a))
					continue
				var tongues := 1 + roundi(heat * 3.0)
				for i in tongues:
					var fl := 0.65 + 0.35 * sin(_t * (9.0 + i) + float((h >> i) % 31))
					var tall := (5.0 + 9.0 * heat) * fl
					var x := 2.0 + float((h >> (i * 3)) % 12)
					var w := 4.0
					var k := 0
					while float(k) < tall:
						var up := float(k) / maxf(1.0, tall)
						var c := Color(1.0, 0.85 - 0.55 * (1.0 - up), 0.25 * up, 0.95 - 0.5 * up) if up < 0.6 else Color(1.0, 0.95, 0.55, 0.8 * (1.0 - up))
						var ww := maxf(1.0, w * (1.0 - up))
						_glow.draw_rect(Rect2(base + Vector2(x - ww * 0.5 + sin(_t * 7.0 + up * 4.0 + i) * up * 1.5, -k - 1), Vector2(ww, 1)), c)
						k += 1


## 0.54.2 (playtest: "let's make it more obvious. maybe a little sparkle animation too, just a tiny
## one"): now and then a glint on ore ground in view: a pale gold point that flares to a tiny
## cross and goes, each tile on its own beat (the view's clock and a hash of the tile: nothing is
## drawn from the world's rng), so one or two show at once on a patch. Not where the ore is
## worked out for now, nor under winter's snow.
func _draw_ore(x0: int, x1: int, y0: int, y1: int) -> void:
	if _ore.is_empty() or Clock.season(world.time, defs.config.calendar) == "winter":
		return
	if _mine == "":
		_mine = "-"
		for pid in defs.ids("processes"):
			var pd: Dictionary = defs.get_def("processes", pid)
			if pd.get("kind", "") == "gather" and pd.get("requires", {}).get("terrain_tag", "") == "ore" and pd.has("depletes_source"):
				_mine = pid
				break
	var out = world.depleted.get(_mine) if _mine != "-" else null
	for y in range(y0, y1 + 1):
		var xs_ore: PackedInt32Array = _ore_xs(y)
		for i_ in range(xs_ore.bsearch(x0), xs_ore.size()):   # 0.55: from the first in view (bsearch), not the row start: a 4x map has twice the row
			var x: int = xs_ore[i_]
			if x > x1:
				break
			var h := _hash(x, y)
			if h % 3 != 0:
				continue
			var beat := fmod(_t / GLINT_EVERY + float(h % 509) / 509.0, 1.0)
			if beat > GLINT_SHOWS:
				continue
			var p := Vector2i(x, y)
			if out != null and out.has(p) and int(out[p]) > world.time:
				continue
			var a := sin(beat / GLINT_SHOWS * PI)
			var at := Vector2(x * T + 3 + (h >> 4) % 10, y * T + 3 + (h >> 9) % 10)
			draw_rect(Rect2(at, Vector2(1, 1)), Color(1.0, 0.98, 0.86, a))
			if a > 0.45:
				var arm := Color(1.0, 0.86, 0.5, (a - 0.45) / 0.55 * 0.85)
				draw_rect(Rect2(at + Vector2(-1, 0), Vector2(1, 1)), arm)
				draw_rect(Rect2(at + Vector2(1, 0), Vector2(1, 1)), arm)
				draw_rect(Rect2(at + Vector2(0, -1), Vector2(1, 1)), arm)
				draw_rect(Rect2(at + Vector2(0, 1), Vector2(1, 1)), arm)


## 0.48: a duck (and now and then a pair) paddling to and fro on a water tile, a ripple behind
## (drawn from the water's own pass in _draw_all).
func _duck(x: int, y: int, h: int) -> void:
	var swim := sin(_lt * 0.25 + float(h % 61))   # -1..1: across the tile and back
	var facing := 1.0 if cos(_lt * 0.25 + float(h % 61)) > 0.0 else -1.0
	var at := Vector2(x * T + 8 + swim * 5.0, y * T + 7 + (h >> 7) % 4 + sin(_lt * 2.0 + h) * 0.5)
	draw_line(at + Vector2(-3.0 * facing, 3), at + Vector2(-8.0 * facing, 5), Color(1, 1, 1, 0.4), 1.0)   # the wake
	draw_line(at + Vector2(-3.0 * facing, 3), at + Vector2(-8.0 * facing, 1), Color(1, 1, 1, 0.3), 1.0)
	draw_rect(Rect2(at + Vector2(-3, 0), Vector2(6, 3)), Color(0.45, 0.33, 0.22))                         # the body
	draw_rect(Rect2(at + Vector2(-2, 0), Vector2(3, 1)), Color(0.6, 0.47, 0.32))
	draw_rect(Rect2(at + Vector2(2.0 if facing > 0 else -4.0, -2), Vector2(2, 2)), Color(0.12, 0.42, 0.22))   # the head
	draw_rect(Rect2(at + Vector2(4.0 if facing > 0 else -5.0, -1), Vector2(1, 1)), Color(0.9, 0.7, 0.2))       # the bill
	if h % 2 == 0:   # a pair
		var at2 := at + Vector2(-7.0 * facing, 3)
		draw_rect(Rect2(at2 + Vector2(-2, 0), Vector2(5, 3)), Color(0.58, 0.45, 0.32))
		draw_rect(Rect2(at2 + Vector2(2.0 if facing > 0 else -3.0, -1), Vector2(2, 2)), Color(0.5, 0.38, 0.26))


## 0.48: the small life of the season over the land in view (see BIRD_PATCH above).
func _draw_life(x0: int, x1: int, y0: int, y1: int) -> void:
	var cal: Dictionary = defs.config.calendar
	var season := Clock.season(world.time, cal)
	var light := Clock.daylight(world.time, cal)
	var fair := Weather.sky(world, defs) == "fair"
	var day := light > 0.6
	if day:
		# Butterflies over the meadows, late spring to summer, fair days.
		if fair and (season == "summer" or (season == "spring" and Clock.day_of_season(world.time, cal) > 5)):
			for y in range(y0, y1 + 1):
				var xs_meadow: PackedInt32Array = _meadow_xs(y)
				for i_ in range(xs_meadow.bsearch(x0), xs_meadow.size()):   # 0.55: from the first in view (bsearch), not the row start: a 4x map has twice the row
					var x: int = xs_meadow[i_]
					if x > x1:
						break
					var h := _hash(x, y)
					if h % 31 != 0:
						continue
					var k := _lt * (0.5 + float(h % 5) * 0.1) + float(h % 97)
					var at := Vector2(x * T + 8 + sin(k) * 6.0 + sin(k * 2.3) * 2.0, y * T + 6 + cos(k * 1.3) * 4.0)
					var cols := [Color(1, 1, 1), Color(0.98, 0.86, 0.3), Color(0.95, 0.6, 0.2), Color(0.7, 0.75, 1.0)]
					var c: Color = cols[(h >> 5) % cols.size()]
					var flap := absf(sin(_lt * 12.0 + h))
					var w := 1.0 + 2.0 * flap
					draw_rect(Rect2(at + Vector2(-w, -1), Vector2(w, 2)), c)
					draw_rect(Rect2(at + Vector2(1, -1), Vector2(w, 2)), c)
					draw_rect(Rect2(at + Vector2(0, -1), Vector2(1, 3)), Color(0.2, 0.15, 0.1))
		# Crows on the fields out of summer: a hop and a peck.
		if season != "summer":
			if _fields_n != world.structures.size():   # (the fields, listed again when something is built or taken down)
				_fields_n = world.structures.size()
				_fields = world.structures.filter(func(x): return String(x.type) == "field")
			var look := _t - _crow_look_at >= CROW_LOOK or _t < _crow_look_at
			var looked := false
			for st in _fields:
				var sx: int = st.pos[0]
				var sy: int = st.pos[1]
				if sx < x0 - 3 or sx > x1 or sy < y0 - 3 or sy > y1:
					continue
				var h := _hash(sx, sy)
				if h % 3 == 0:
					continue
				if look and not looked:   # (who is about: once a look, and only with crows in view)
					looked = true
					_crow_look_at = _t
					_crows_near(x0, x1, y0, y1)
				for i in 1 + h % 2:
					_crow_turn(int(st.id) * 4 + i, Vector2(sx * T + 16 + (h >> 4) % 12, sy * T + 12 + (h >> 9) % 10) + Vector2(i * 9, 0), h + i * 7919, i, look)
		# A flock crossing the sky, now and then (fewer in winter, none in a storm).
		if Weather.sky(world, defs) != "storm":
			_draw_flocks(x0, x1, y0, y1, season)
	_night_x = Vector4i(x0, x1, y0, y1)


## 0.96 (the designer: "now and then a little animated squirrel scampers on a tree tile or two where
## small game can still be hunted"): view only, from the tile's hash and the living clock, nothing
## stored. On one tree tile in SQ_ONE (`_squirrel_xs`), each on its own SQ_EVERY-second beat, for
## SQ_SHOWS of it: a squirrel scampers in along the foot of the tree, stops to sit up, and runs up
## the trunk out of sight. Only by day, in the small game's seasons (hunt_small_game's), and never
## where the small game there is picked clean (its `world.depleted` spot).
const SQ_ONE := 31          # one tree tile in this many may show one
const SQ_EVERY := 45.0      # seconds between one tile's showings
const SQ_SHOWS := 0.06      # of that, the scamper (under three seconds)
const SQ_FUR := Color(0.66, 0.36, 0.16)
const SQ_DARK := Color(0.42, 0.22, 0.1)
const SQ_PALE := Color(0.9, 0.78, 0.6)
var squirrels_drawn := 0    # (for the checks: how many showed the last frame)

func _draw_squirrels(x0: int, x1: int, y0: int, y1: int) -> void:
	var at := squirrels_at(x0, x1, y0, y1)
	squirrels_drawn = at.size()
	for q in at:
		_squirrel(q[0], q[1], q[2], q[3])


## The squirrels showing in the tiles x0..x1, y0..y1 now: [x, y, hash, how far through] each (none
## by night, out of the small game's seasons, or where it is picked clean). The tree tiles in view
## that may show one are kept while the view is the same (`_sq_in`, with each one's place in its
## beat), and whether it is the time for them once a game minute, so a frame is a pass over a few
## dozen numbers.
var _sq_key := []
var _sq_in: Array = []       # [x, y, hash, phase] for each tile in view that may show one
var _sq_ok := false
var _sq_ok_at := -1

func squirrels_at(x0: int, x1: int, y0: int, y1: int) -> Array:
	var shown := []
	var minute: int = world.time / 60
	if minute != _sq_ok_at:
		_sq_ok_at = minute
		_sq_ok = defs.has("processes", "hunt_small_game") and Farming.in_season(world, defs, "hunt_small_game") and Clock.daylight(world.time, defs.config.calendar) >= 0.35
	if not _sq_ok:
		return shown
	if _srows.size() != world.map.height:
		_srows = []
		_srows.resize(world.map.height)
		_sq_key = []
	var key := [x0, x1, y0, y1, world.map.worked_sig]
	if key != _sq_key:
		_sq_key = key
		_sq_in = []
		for y in range(maxi(y0, 0), mini(y1 + 1, world.map.height)):
			var xs: PackedInt32Array = _squirrel_xs(y)
			for i_ in range(xs.bsearch(x0), xs.size()):
				var x: int = xs[i_]
				if x > x1:
					break
				var h := _hash(x, y)
				_sq_in.append([x, y, h, float(h % 499) / 499.0])
	if _sq_in.is_empty():
		return shown
	var out = world.depleted.get("hunt_small_game")
	var at: float = _lt / SQ_EVERY
	for q in _sq_in:
		var beat := fmod(at + float(q[3]), 1.0)
		if beat > SQ_SHOWS:
			continue
		if out != null and int(out.get(Vector2i(q[0], q[1]), 0)) > world.time:
			continue
		if Snares.stumped(world, Vector2i(q[0], q[1])):
			continue   # 0.96: felled woods have no game, so no squirrel
		shown.append([q[0], q[1], q[2], beat / SQ_SHOWS])
	return shown


## One squirrel `k` (0..1) through its scamper on tile (x, y): in along the ground from one side
## (the side by the hash), a pause sitting up with its tail curled over, then up the trunk and gone.
func _squirrel(x: int, y: int, h: int, k: float) -> void:
	var left := (h >> 3) % 2 == 0
	var trunk := Vector2(x * T + 7 + (h >> 5) % 3, y * T + 13)
	var at: Vector2
	var up := false
	if k < 0.45:   # running in, hopping
		var f := k / 0.45
		at = trunk + Vector2((-10.0 if left else 10.0) * (1.0 - f), -absf(sin(f * PI * 5.0)) * 1.5)
	elif k < 0.65:   # sitting up at the foot
		at = trunk
	else:   # up the trunk
		var f := (k - 0.65) / 0.35
		at = trunk + Vector2(0, -f * 12.0)
		up = true
	var a := 1.0 if k < 0.9 else (1.0 - (k - 0.9) / 0.1)
	var face := 1.0 if left else -1.0   # it faces the way it runs (in toward the trunk)
	var fur := Color(SQ_FUR, a)
	var dark := Color(SQ_DARK, a)
	if up:   # climbing: a body upright on the trunk, the tail hanging below
		draw_rect(Rect2(at + Vector2(0, -3), Vector2(2, 3)), fur)
		draw_rect(Rect2(at + Vector2(0, -4), Vector2(2, 1)), dark)
		draw_rect(Rect2(at + Vector2(-1, 0), Vector2(2, 3)), fur)
		return
	var sit := k >= 0.45 and k < 0.65
	draw_rect(Rect2(at + Vector2(-1, -2 if sit else -1), Vector2(3, 3 if sit else 2)), fur)            # the body
	var head_x := 2.0 if face > 0 else -2.0
	var tail_x := -3.0 if face > 0 else 2.0
	draw_rect(Rect2(at + Vector2(head_x, -3 if sit else -2), Vector2(1, 1)), dark)   # the head
	draw_rect(Rect2(at + Vector2(tail_x, -4), Vector2(2, 4)), fur)                    # the tail, up behind it
	draw_rect(Rect2(at + Vector2(tail_x, -5), Vector2(1, 1)), Color(SQ_PALE, a))


## 0.48.1: a crow on a field (playtest: they "look like little ants"): a side-on bird some nine
## pixels long, blue-black with a sheen, an eye and a beak, a tail and legs; it wanders the field,
## faces the way it goes, hops now and then and stoops to peck.
const CROW := Color(0.07, 0.07, 0.1)
const CROW_SHEEN := Color(0.25, 0.27, 0.38)
const CROW_BEAK := Color(0.42, 0.38, 0.3)

## 0.83.3 (the designer: "Let's make crows fly away (animation) when a PC or NPC or animal gets within 1
## tile"): view only. Every CROW_LOOK seconds, while a field with crows is in view, the tiles anyone
## alive stands on near the view are noted (`_crows_near`: the bubble, which is everyone drawn); a crow
## on the ground with someone within a tile of it takes off, away from them, and is drawn flying up and
## off for CROW_FLY seconds (`_crow_flying`); it stays away CROW_AWAY seconds or more and comes back,
## gliding in the way it left, once nobody is within a tile of its spot. Nothing in the world.
const CROW_LOOK := 0.25
const CROW_FLY := 2.4
const CROW_AWAY := 30.0
const CROW_SPEED := 46.0   # px a second, away
var _crow_look_at := -1.0
var _crow_near := {}   # tile (Vector2i) -> true: someone stands there (the last look)
var _crow_off := {}    # crow key -> [since (_t), dir (Vector2), back at (_t), landing (bool)]
var crows_taken_off := 0   # (for the checks: how many have taken off since the view began)


func _crows_near(x0: int, x1: int, y0: int, y1: int) -> void:
	_crow_near = {}
	var box := Rect2i(x0 - 4, y0 - 4, x1 - x0 + 9, y1 - y0 + 9)
	for e in world.bubble():
		if e.alive and e.pos != null and box.has_point(e.pos):
			_crow_near[e.pos] = true
	var pc = world.pc_entity()
	if pc != null and pc.pos != null:
		_crow_near[pc.pos] = true


## Who is within a tile of `tile`, by the last look: the first such tile, or (-1, -1).
func _crow_scare(tile: Vector2i) -> Vector2i:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var q := tile + Vector2i(dx, dy)
			if _crow_near.has(q):
				return q
	return Vector2i(-1, -1)


## Where a crow on the ground is now: its spot and its wander.
func _crow_at(base: Vector2, h: int, i: int) -> Vector2:
	var ph := float(h % 997)
	return base + Vector2(sin(_lt * 0.15 + i * 3.0 + ph) * 10.0, cos(_lt * 0.11 + i + ph) * 6.0)


## One crow this frame: on the ground (`_crow`), taking off, away, or coming back.
func _crow_turn(key: int, base: Vector2, h: int, i: int, look: bool) -> void:
	var at := _crow_at(base, h, i)
	var tile := Vector2i(floori(at.x / T), floori(at.y / T))
	var off = _crow_off.get(key)
	if off == null:
		var by := _crow_scare(tile) if look else Vector2i(-1, -1)
		if by.x < 0:
			_crow(base, h, i)
			return
		var dir := at - (Vector2(by) + Vector2(0.5, 0.5)) * T
		if dir.length() < 1.0:
			dir = Vector2(1.0 if h % 2 == 0 else -1.0, -0.4)
		dir = (dir.normalized() + Vector2(0, -0.6)).normalized()   # (up and away)
		off = [_t, dir, _t + CROW_AWAY + float(h % 13), false]
		_crow_off[key] = off
		crows_taken_off += 1
	var el: float = _t - float(off[0])
	var dir2: Vector2 = off[1]
	if not bool(off[3]):
		if el < CROW_FLY:
			_crow_flying(at + dir2 * CROW_SPEED * el + Vector2(0, -14.0 * el), dir2.x, h)
		elif _t >= float(off[2]) and look and _crow_scare(tile).x < 0:
			_crow_off[key] = [_t, dir2, 0.0, true]   # back, the way it left
		return
	if el < CROW_FLY:
		var left := CROW_FLY - el
		_crow_flying(at + dir2 * CROW_SPEED * left + Vector2(0, -14.0 * left), -dir2.x, h)
		return
	_crow_off.erase(key)
	_crow(base, h, i)


## Whether the crow `key` is off the ground (taking off, away or coming back).
func crow_off(key: int) -> bool:
	return _crow_off.has(key)


## A crow in the air: body, head and beating wings, facing `fx`'s way.
func _crow_flying(o: Vector2, fx: float, h: int) -> void:
	var f := 1.0 if fx >= 0.0 else -1.0
	var up := sin(_t * 16.0 + float(h % 31)) > 0.0
	var p := o.round()
	var part := func(x: float, y: float, w: float, hh: float, c: Color) -> void:
		var rx := x if f > 0.0 else -x - w
		draw_rect(Rect2(p + Vector2(rx, y), Vector2(w, hh)), c)
	part.call(-3, -1, 6, 2, CROW)            # the body
	part.call(3, -2, 2, 2, CROW)             # the head
	part.call(5, -1, 1, 1, CROW_BEAK)
	part.call(-5, -1, 2, 1, CROW)            # the tail
	if up:
		part.call(-2, -4, 2, 3, CROW)        # the wings raised
		part.call(0, -5, 2, 4, CROW_SHEEN)
	else:
		part.call(-2, 1, 2, 3, CROW)         # and down
		part.call(0, 1, 2, 4, CROW_SHEEN)


func _crow(base: Vector2, h: int, i: int) -> void:
	var ph := float(h % 997)
	var wander := Vector2(sin(_lt * 0.15 + i * 3.0 + ph) * 10.0, cos(_lt * 0.11 + i + ph) * 6.0)
	var facing := 1.0 if cos(_lt * 0.15 + i * 3.0 + ph) >= 0.0 else -1.0   # the way the wander is heading
	var hop := maxf(0.0, sin(_lt * 3.0 + i * 2.1 + ph)) * 2.0
	var peck := hop == 0.0 and sin(_lt * 1.7 + ph) > 0.6
	var o := (base + wander - Vector2(0, hop)).round()
	var part := func(x: float, y: float, w: float, hh: float, c: Color) -> void:
		var rx := x if facing > 0.0 else -x - w   # mirrored about the bird's middle when it faces left
		draw_rect(Rect2(o + Vector2(rx, y), Vector2(w, hh)), c)
	part.call(-4, -1, 6, 3, CROW)            # the body
	part.call(-3, -1, 4, 1, CROW_SHEEN)      # the wing's sheen
	part.call(-6, 0, 2, 1, CROW)             # the tail
	part.call(-7, 1, 2, 1, CROW)
	if peck:
		part.call(2, 0, 3, 3, CROW)          # head down to the ground
		part.call(5, 2, 2, 1, CROW_BEAK)
		part.call(3, 1, 1, 1, CROW_SHEEN)
	else:
		part.call(1, -3, 3, 3, CROW)         # the head
		part.call(4, -2, 2, 1, CROW_BEAK)
		part.call(2, -2, 1, 1, Color(0.85, 0.85, 0.8))   # the eye
	if hop == 0.0:
		part.call(-2, 2, 1, 2, CROW_BEAK)    # the legs
		part.call(0, 2, 1, 2, CROW_BEAK)


## 0.68 (playtest: "Spell effects should glow so they look cool at night"): what glows is drawn
## here, on the unshaded child (`_glow`) that the night's CanvasModulate doesn't darken: the
## fireflies (0.48), then every spell's effect on the map (`_draw_spells`, the quickened fields'
## motes). For the tiles in view only (`_view_now`, as the weather's veil).
func _draw_glow() -> void:
	if world == null or camera == null:
		return
	var _pt := Prof.t()
	var v := _view_now()
	_dark = 1.0 - clampf(Clock.daylight(world.time, defs.config.calendar), 0.0, 1.0)
	if not Features.off.has("fx life"):   # (0.79 costs079: tools only)
		_draw_fireflies()
	var _pp := Prof.lap("fx glow:fireflies", _pt)   # (0.79 costs079: the parts of "fx glow")
	if not world.fires.is_empty():
		_draw_flames(v.x, v.y, v.z, v.w)   # 0.77
	_pp = Prof.lap("fx glow:burning", _pp)
	_draw_smelters(v.x, v.y, v.z, v.w)   # 1.6
	_pp = Prof.lap("fx glow:smelters", _pp)
	_draw_spells(v.x, v.y, v.z, v.w)
	_pp = Prof.lap("fx glow:spells", _pp)
	_draw_quick(Rect2(Vector2(v.x, v.z) * T, Vector2(v.y - v.x + 1, v.w - v.z + 1) * T))
	_pp = Prof.lap("fx glow:quicken", _pp)
	_draw_shrine_signs(v.x, v.y, v.z, v.w)
	_pp = Prof.lap("fx glow:shrines", _pp)
	_draw_cairns(v.x, v.y, v.z, v.w)   # 0.95
	Prof.lap("fx glow:cairns", _pp)
	Prof.lap("fx glow", _pt)


## 1.6 (smelter_glow; the designer: "If the smelter is charring it should glow, if it's smelting it should
## burn. The building on the map I mean"): over each smelter in view, on the unshaded layer: charring, its
## mouth is a bed of embers in a warm halo that swells and dims over some four seconds; somebody working at
## it, flames stand in the mouth and at the top of its stack. All of it moves slowly (nothing turns faster
## than about once a second). The smelters are listed again only when the structures change, and who is
## working at one is asked twice a second, only of those in view.
const Charring := preload("res://sim/systems/charring.gd")
const SMELTER_MOUTH := Vector2(16, 24)   # from the footprint's top left: the foot of the fire in its mouth
const SMELTER_STACK := Vector2(16, -16)  # the top of its chimney
const SMELTER_ASK := 0.5                 # seconds between looks at who is working there
var _smelters_key := []
var _smelters: Array = []
var _smelting := {}         # structure id -> [asked at (_t), somebody working at it]
var smelters_drawn := {}    # (for the checks: structure id -> "glow" or "burn", the last frame)


func _draw_smelters(x0: int, x1: int, y0: int, y1: int) -> void:
	var key := [world.get_instance_id(), world.structures_gen, world.structures.size()]
	if key != _smelters_key:
		_smelters_key = key
		_smelting = {}
		_smelters = world.structures.filter(func(s): return Charring.process_of(defs, String(s.type)) != "")
	smelters_drawn = {}
	for s in _smelters:
		var sx: int = s.pos[0]
		var sy: int = s.pos[1]
		if sx < x0 - 2 or sx > x1 + 1 or sy < y0 - 1 or sy > y1 + 2:
			continue
		var asked: Array = _smelting.get(int(s.id), [-1.0, false])
		if float(asked[0]) < 0.0 or absf(_t - float(asked[0])) >= SMELTER_ASK:
			asked = [_t, Charring.worker_at(world, defs, s) != null]
			_smelting[int(s.id)] = asked
		var mouth := Vector2(sx, sy) * T + SMELTER_MOUTH
		var h := _hash(sx, sy)
		if bool(asked[1]):
			var sway := 0.9 + 0.1 * sin(_t * 2.2 + h)
			_glow_ring(mouth + Vector2(0, -3), 22.0 * sway, Color(1.0, 0.55, 0.18), 0.75 + 0.25 * _dark)
			_glow_ring(Vector2(sx, sy) * T + SMELTER_STACK, 11.0 * sway, Color(1.0, 0.5, 0.15), 0.7 + 0.3 * _dark)
			_licks(mouth, 5, 7.0, 2.2, h)
			_licks(Vector2(sx, sy) * T + SMELTER_STACK, 3, 7.0, 1.8, h >> 3)
			smelters_drawn[int(s.id)] = "burn"
		elif Charring.charring(s):
			var swell := 0.5 + 0.5 * sin(_t * 1.5 + h)
			_glow_ring(mouth + Vector2(0, -2), 19.0 + 3.0 * swell, Color(1.0, 0.42, 0.12), 0.6 + 0.3 * swell)
			for i in 7:
				var a := 0.6 + 0.4 * sin(_t * 1.1 + float(i) * 1.9 + h)
				_glow.draw_rect(Rect2(mouth + Vector2(-5 + i * 1.5, -1 - (i * 5 + h) % 3).round(), Vector2(2, 1)), Color(1.0, 0.36 + 0.3 * a, 0.1, 0.55 + 0.4 * a))
			smelters_drawn[int(s.id)] = "glow"


## 1.7 (assets_in_that_look; the designer: "the glow on that smelter is fucking sweet... Feel free to continue
## that theme"): who in view is at work at a fire, or at their prayers by a shrine, by what the sim has them
## doing: a round of work whose station is a lit fire they touch (as Work.check has it), an hour's prayer
## alone, or the day of prayer's gathering. The people are gone through twice a second, once for all the fires.
const Work := preload("res://sim/systems/work.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Gods := preload("res://sim/systems/gods.gd")
const Worship := preload("res://sim/systems/worship.gd")
const WHO_ASK := 0.5
const FIRES_EVERY := 1.0 / 12.0   # seconds between two drawings of them: what was drawn stands in between, and costs nothing
var _fires: Node2D                # the lights of hearths, forges, cooking fires, and shrines (unshaded)
var _fires_at := -1.0
const ROUND_ABOUT := [Vector2i(0, 0), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]
var _who_at := -1.0
var _who_key := []
var _at_work := {}     # structure id -> true: somebody is at work at its fire
var _at_prayer := {}   # structure id -> [the shrine, how many pray at it]


func _draw_fires() -> void:
	if world == null or camera == null:
		return
	_fires_at = _t
	var _pt := Prof.t()
	var v := _view_now() + Vector4i(-2, 2, -2, 2)   # (a little past the screen, which may move before the next)
	_dark = 1.0 - clampf(Clock.daylight(world.time, defs.config.calendar), 0.0, 1.0)
	_look_who(v.x, v.y, v.z, v.w)
	_draw_hearths(v.x, v.y, v.z, v.w)
	_draw_prayers()
	Prof.lap("fx fires", _pt)


func _look_who(x0: int, x1: int, y0: int, y1: int) -> void:
	var key := [world.get_instance_id(), world.structures_gen]
	if key == _who_key and _who_at >= 0.0 and absf(_t - _who_at) < WHO_ASK:
		return
	_who_key = key
	_who_at = _t
	_at_work = {}
	_at_prayer = {}
	for e in world.living_people():
		if e.pos == null or e.pos.x < x0 - 3 or e.pos.x > x1 + 3 or e.pos.y < y0 - 3 or e.pos.y > y1 + 5:
			continue
		if e.action == null:
			if e.ai.has(Worship.CALL):
				_prays(_called_to(e))
			continue
		match String(e.action.get("type", "")):
			"work":
				var req: Dictionary = defs.get_def("processes", String(e.action.process)).get("requires", NO_FX)
				if not req.has("station"):
					continue
				for d: Vector2i in ROUND_ABOUT:
					var s = world.structure_at(e.pos + d)
					if s == null or not s.has("fuel") or not Fire.lit(s):
						continue
					var sd: Dictionary = defs.get_def("structures", s.type)
					if Work.at_station(req, sd.get("station_tags", NO_LIST)) and not Work.shut_hearth(world, defs, s, sd, e):
						_at_work[int(s.id)] = true
						break
			"relax":
				if e.action.has("worship"):   # (Worship.pray: an hour alone at a shrine of their own god)
					for d: Vector2i in ROUND_ABOUT:
						var s = world.structure_at(e.pos + d)
						if s != null and String(s.get("god", "")) != "" and String(s.god) == Gods.of(e):
							_prays(s)
							break


## The shrine `e` stands at for the day of prayer, called and come to it (Worship.act), or null.
func _called_to(e):
	var k: Dictionary = e.ai[Worship.CALL]
	if world.time >= int(k.get("until", 0)):
		return null
	var r := Rect2i(int(k.x), int(k.y), int(k.get("w", 1)), int(k.get("h", 1)))
	return world.structure_at(r.position) if r.grow(maxi(1, int(Worship.cfg(defs).get("reach", 6)) - 2)).has_point(e.pos) else null


func _prays(s) -> void:
	if s != null and String(s.get("god", "")) != "":
		_at_prayer[int(s.id)] = [s, int(_at_prayer.get(int(s.id), [s, 0])[1]) + 1]


## Every hearth, forge, and cooking fire in view that burns: kept in, its own light (`TileArt.fire_light`: a
## hut's windows, the forge's mouth) is a low ember glow after dark and nothing by day; worked at, it is bright
## by day too, on the ground before it as well, and its flames stand up. A forge at work is blown nearly white,
## and throws sparks. All of it moves slowly, as the smelter's does. Lamps and torches have their own light.
const COOK := Color(1.0, 0.62, 0.22)
const WINDOW := Color(1.0, 0.78, 0.34)
const BLOWN := Color(1.0, 0.80, 0.42)
const EMBER := Color(1.0, 0.62, 0.42)
const SPARK_EVERY := 1.4   # seconds between one forge's showers
const SPARKS := 7
var _hearths_key := []
var _hearths: Array = []   # [[structure, its light, its picture's corner (pixels), "forge", "house", or "fire"], ...]
var hearths_drawn := {}    # (for the checks: structure id -> "kept" or "worked", the last frame)


func _hearths_now() -> Array:
	var key := [world.get_instance_id(), world.structures_gen, world.structures.size()]
	if key != _hearths_key:
		_hearths_key = key
		_hearths = []
		for s in world.structures:
			if not s.has("fuel"):
				continue
			var d: Dictionary = defs.get_def("structures", s.type)
			if not "fire" in d.get("station_tags", NO_LIST) or Charring.process_of(defs, String(s.type)) != "":
				continue
			var light: Dictionary = TileArt.fire_light(d)
			if not light.is_empty():
				_hearths.append([s, light, Vector2(s.pos[0], s.pos[1] - TileArt.rise(d)) * T,
						"forge" if "forge" in d.station_tags else ("house" if TileArt.has_chimney(d) else "fire")])
		_hearths.sort_custom(func(a, b): return [String(a[0].type), int(a[0].id)] < [String(b[0].type), int(b[0].id)])   # (one picture after its like: a batch a kind)
	return _hearths


func _draw_hearths(x0: int, x1: int, y0: int, y1: int) -> void:
	hearths_drawn = {}
	var worked := []
	for q in _hearths_now():
		var s: Dictionary = q[0]
		var sx: int = s.pos[0]
		var sy: int = s.pos[1]
		if sx < x0 - 2 or sx > x1 + 1 or sy < y0 - 2 or sy > y1 + 2 or float(s.fuel) <= 0.0:
			continue
		if _at_work.has(int(s.id)):
			worked.append(q)
			hearths_drawn[int(s.id)] = "worked"
			continue
		hearths_drawn[int(s.id)] = "kept"
		if _dark > 0.05:
			_fires.draw_texture(q[1].tex, q[2], Color(EMBER.r, EMBER.g, EMBER.b, (0.62 + 0.06 * sin(_t * 0.9 + _hash(sx, sy))) * _dark))
	for q in worked:   # (the soft light of all of them first, then the fires: each a batch)
		var h := _hash(int(q[0].pos[0]), int(q[0].pos[1]))
		var sway := 0.93 + 0.07 * sin(_t * 1.9 + h)
		for spot in q[1].spots:
			var at: Vector2 = q[2] + spot[0]
			match String(q[3]):
				"forge":
					_glow_ring(at + Vector2(0, 2), 27.0 * sway, Color(1.0, 0.62, 0.24), 0.95, _fires)
					_glow_ring(at + Vector2(0, 1), 13.0 * sway, BLOWN, 0.9, _fires)
				"house":
					_glow_ring(at + Vector2(0, 4), 15.0 * sway, WINDOW, 0.55 + 0.45 * _dark, _fires)
				_:
					_glow_ring(at, 23.0 * sway, COOK, 0.7 + 0.3 * _dark, _fires)
	for q in worked:
		var s: Dictionary = q[0]
		var h := _hash(int(s.pos[0]), int(s.pos[1]))
		var lit := 0.9 + 0.1 * sin(_t * 1.9 + h)
		_fires.draw_texture(q[1].tex, q[2], Color(1.25, 1.25, 1.1, lit) if String(q[3]) == "house" else Color(1, 1, 1, lit))
		if String(q[3]) == "house":
			continue
		var spot: Array = q[1].spots[0]
		var foot: Vector2 = q[2] + spot[0] + Vector2(0, 4)
		if String(q[3]) == "fire":
			_flame(foot, 13, h)
			continue
		_flame(foot, 10, h)
		var beat := fmod(_t + float(h % 97) * 0.1, SPARK_EVERY)   # the hammer falls, and sparks fly
		if beat < 0.7:
			var fall := int((_t + float(h % 97) * 0.1) / SPARK_EVERY)
			for i in SPARKS:
				var r := _hash(h + i * 31, fall + i)
				var go := Vector2(float(r % 41) - 20.0, -14.0 - float((r >> 6) % 18))
				var p := foot + Vector2(0, -1) + go * beat + Vector2(0, 46.0 * beat * beat)
				_fires.draw_rect(Rect2(p.round(), Vector2.ONE), Color(1.0, 0.92 - 0.5 * beat, 0.6 - 0.6 * beat, 1.0 - beat / 0.7 * 0.8))


## `_licks`' flames as a strip of pictures, one drawn a fire: a village's fires were some forty small rects each.
const FLAMES := 12          # pictures in the strip, and
const FLAME_LAST := 2.4     # seconds it takes to go round
const FLAME_AT := Vector2i(16, 16)
static var _flames := {}    # how tall -> the strip

func _flame(foot: Vector2, tall: int, h: int) -> void:
	if not _flames.has(tall):
		var img := Image.create(FLAME_AT.x * FLAMES, FLAME_AT.y, false, Image.FORMAT_RGBA8)
		for f in FLAMES:
			var turn := TAU * float(f) / float(FLAMES)
			for i in 5:
				var mid := 1.0 - absf(float(i) - 2.0) / 5.0
				var high := roundi(float(tall) * mid * (0.72 + 0.28 * sin(turn * float(1 + i % 2) + float(i) * 2.3)))
				for k in high:
					var up := float(k) / float(high)
					var x := 8.0 + (float(i) - 2.0) * 2.0 + sin(turn + up * 3.0 + i) * up
					for w in (2 if up < 0.55 else 1):
						var at := Vector2i(roundi(x) - 1 + w, FLAME_AT.y - 1 - k)
						var c := Color(1.0, 0.9 - 0.55 * up, 0.42 - 0.34 * up, 0.95 - 0.4 * up)
						var was := img.get_pixel(f * FLAME_AT.x + at.x, at.y)
						img.set_pixel(f * FLAME_AT.x + at.x, at.y, was.blend(c) if was.a > 0.0 else c)
		_flames[tall] = ImageTexture.create_from_image(img)
	var now := int(_t / FLAME_LAST * FLAMES + h) % FLAMES
	_fires.draw_texture_rect_region(_flames[tall], Rect2((foot - Vector2(FLAME_AT.x * 0.5, FLAME_AT.y)).round(), FLAME_AT), Rect2(now * FLAME_AT.x, 0, FLAME_AT.x, FLAME_AT.y))


## ...and over each shrine where somebody prays, its god's light, a few motes rising in it, and at its foot a
## candle for each of them (as many as there is room for).
var prayers_drawn := {}   # (for the checks: structure id -> candles lit, the last frame)

func _draw_prayers() -> void:
	prayers_drawn = {}
	for id in _at_prayer:
		var s: Dictionary = _at_prayer[id][0]
		var fp: Array = defs.get_def("structures", s.type).footprint
		var col: Color = GOD_GLOW.get(String(s.god), Color(1.0, 0.9, 0.6))
		var h := _hash(int(s.pos[0]), int(s.pos[1]))
		var size := Vector2(fp[0], fp[1]) * T
		var o := Vector2(s.pos[0], s.pos[1]) * T
		var br := 0.5 + 0.5 * sin(_t * 1.3 + h)
		_glow_ring(o + size * Vector2(0.5, 0.55), size.x * 0.5 + 13.0 + 2.0 * br, col, 0.9 + 0.1 * br, _fires)
		_glow_ring(o + size * Vector2(0.5, 0.6), size.x * 0.5 + 2.0, col, 0.55 + 0.25 * br, _fires)
		for i in 5:
			var p := fmod(_t * 0.22 + float(i) * 0.2 + float(h % 13) / 13.0, 1.0)
			var at := o + Vector2(size.x * (0.5 + 0.42 * sin(float(i) * 2.4 + h)) + sin(_t * 0.9 + i) * 1.5, size.y * 0.8 - p * (size.y * 0.5 + 12.0))
			_fires.draw_rect(Rect2(at.round(), Vector2.ONE), Color(col.r, col.g, col.b, 0.95 * sin(p * PI)))
		var n := mini(int(_at_prayer[id][1]), 6)
		for i in n:   # (to its left and its right by turns, clear of whoever stands before it)
			var c := (o + Vector2(size.x * 0.5 + (size.x * 0.5 - 1.0 + float(i / 2) * 3.0) * (1.0 if i % 2 == 0 else -1.0) - 0.5, size.y - 1.0 - float(i / 2 % 2))).round()
			_fires.draw_rect(Rect2(c + Vector2(0, -2), Vector2(1, 3)), Color(0.96, 0.92, 0.80))
			_fires.draw_rect(Rect2(c + Vector2(0, -4 if sin(_t * 2.1 + i * 1.7) < 0.3 else -5), Vector2(1, 2)), Color(1.0, 0.82, 0.35))
			_fires.draw_rect(Rect2(c + Vector2(0, -3), Vector2.ONE), Color(1.0, 0.97, 0.8))
		prayers_drawn[id] = n


## A few low flames side by side from `foot`: yellow at the heart, red at the tips, each rising and sinking
## on its own slow beat.
func _licks(foot: Vector2, n: int, tall: float, apart: float, h: int) -> void:
	for i in n:
		var mid := 1.0 - absf(float(i) - float(n - 1) * 0.5) / float(n)
		var high := int(roundf(tall * mid * (0.72 + 0.28 * sin(_t * (3.2 + 0.5 * float(i % 3)) + float(i) * 2.3 + h))))
		var x := (float(i) - float(n - 1) * 0.5) * apart
		for k in high:
			var up := float(k) / maxf(1.0, float(high))
			var w := 2.0 if up < 0.55 else 1.0
			_glow.draw_rect(Rect2((foot + Vector2(x - w * 0.5 + sin(_t * 2.0 + up * 3.0 + i) * up, -k - 1)).round(), Vector2(w, 1)),
					Color(1.0, 0.9 - 0.55 * up, 0.42 - 0.34 * up, 0.95 - 0.4 * up))


## 0.83.3 (the designer: "Shrines - make it obvious who the shrine is to... Maybe a glowing icon of
## that god hovering above the shrine"); 0.84.1 ("use glowing constellations for icons above shrines"):
## over each shrine in view (sticks, shrine or temple raised to a god), its god's constellation
## (view/god_art.gd: 3 stars over sticks, 5 over a shrine, all over a temple), drifting a little, on
## the unshaded layer (so it shows at night). The shrines are listed again only when the structures change.
const GodArt := preload("res://view/god_art.gd")
const GOD_GLOW := {"sower": Color("ffd860"), "green": Color("8ee05a"), "shield": Color("ff7a5c"),
		"quiet": Color("b8c4ff"), "anvil": Color("ffb040"), "mender": Color("8ff0e0")}
const SIGN_PX := 17.0   # (half the picture: drawn crisp)
var _shrines_key := []
var _shrines: Array = []   # [[structure, its god], ...]
var shrine_signs_drawn := 0   # (for the checks: the signs drawn the last frame)


func _draw_shrine_signs(x0: int, x1: int, y0: int, y1: int) -> void:
	var key := [world.get_instance_id(), world.structures_gen, world.structures.size()]
	if key != _shrines_key:
		_shrines_key = key
		_shrines = []
		for st in world.structures:
			if st.has("god") and String(st.god) != "" and int(defs.get_def("structures", st.type).get("god_shrine", 0)) > 0:
				_shrines.append(st)
	shrine_signs_drawn = 0
	for st in _shrines:
		var sx: int = st.pos[0]
		var sy: int = st.pos[1]
		if sx < x0 - 2 or sx > x1 + 1 or sy < y0 or sy > y1 + 2:
			continue
		var lv := int(defs.get_def("structures", st.type).get("god_shrine", 1))
		var tex: Texture2D = GodArt.constellation(String(st.god), lv)
		if tex == null:
			continue
		var fp: Array = defs.get_def("structures", st.type).footprint
		var h := _hash(sx, sy)
		# 0.84.1: the god's stars just over the building's drawn top, drifting a little; unshaded, so
		# they glow by night and (with their dark halo) show by day
		var ts := tex.get_size()
		var at := Vector2((sx + float(fp[0]) * 0.5) * T - ts.x * 0.5, sy * T + _drawn_top(st.type) - ts.y - 1.0 + sin(_t * 1.8 + float(h % 61)) * 1.2)
		var a := 0.85 + 0.15 * sin(_t * 1.3 + float(h % 17))
		_glow.draw_texture_rect(tex, Rect2(at.round(), ts), false, Color(1, 1, 1, a))
		shrine_signs_drawn += 1


## 0.95 (the designer: "a glowing cairn... a faint shimmer by day"): over each cairn in view that
## still holds something (systems/maps.gd: a cache not yet opened), a few pale motes rise and fade on
## the unshaded layer, faint by day and brighter at night (the map's own PointLight2D glows round it
## then). The hidden caches are few, so they are read each frame.
const CAIRN_MOTES := 4
var cairn_shimmers_drawn := 0   # (for the checks: the cairns shimmering the last frame)

func _draw_cairns(x0: int, x1: int, y0: int, y1: int) -> void:
	cairn_shimmers_drawn = 0
	var home = world.entities.get(world.homestead)
	if home == null or not home.ai.has("caches"):
		return
	for c in home.ai.caches:
		var cx := int(c[0])
		var cy := int(c[1])
		if int(c[2]) != 0 or cx < x0 - 1 or cx > x1 + 1 or cy < y0 - 1 or cy > y1 + 1:
			continue
		var st = world.structure_at(Vector2i(cx, cy))
		if st == null or String(st.type) != "cairn":
			continue
		var col := Color(String(defs.get_def("structures", "cairn").get("glows", "#8fd8ff")))
		var h := _hash(cx, cy)
		var base := 0.3 + 0.55 * _dark
		for k in CAIRN_MOTES:
			var ph := fmod(_t * 0.35 + float((h >> (k * 3)) % 97) / 97.0 + float(k) / float(CAIRN_MOTES), 1.0)
			var px := (cx + 0.5) * T + sin(_t * 1.1 + float(k * 7 + h % 13)) * 3.0 + float(k - 1) * 2.0
			var py := (cy + 0.55) * T - ph * T * 0.9
			var a := base * sin(ph * PI)
			_glow.draw_rect(Rect2(Vector2(px, py).round(), Vector2.ONE), Color(col.r, col.g, col.b, a))
		cairn_shimmers_drawn += 1


## Where a building's picture first shows, in pixels from the top of its footprint (negative when it
## rises above it): the map stands the picture on the footprint's foot. Worked out once a kind.
var _tops := {}

func _drawn_top(type: String) -> int:
	if not _tops.has(type):
		var def: Dictionary = defs.get_def("structures", type)
		var tex: Texture2D = TileArt.structure(def, true)
		var top := 0
		if tex != null:
			var img := tex.get_image()
			var first := 0
			var found := false
			for y in img.get_height():
				for x in img.get_width():
					if img.get_pixel(x, y).a > 0.0:
						found = true
						break
				if found:
					break
				first += 1
			top = int(def.footprint[1]) * T - img.get_height() + first
		_tops[type] = top
	return int(_tops[type])


## A soft glow round `at` by day and night alike (`_halo` fades by day: a sign should show at noon too).
func _glow_ring(at: Vector2, r: float, col: Color, a: float, on: Node2D = _glow) -> void:
	var keep := _dark
	_dark = 1.0
	_halo(at, r, col, a, on)
	_dark = keep


## 0.48: fireflies on summer nights, over the meadows and grass: a blink and a drift, drawn on
## an unshaded child so they glow in the dark.
func _draw_fireflies() -> void:
	if _mrows.size() != world.map.height:
		return
	var cal: Dictionary = defs.config.calendar
	if Clock.daylight(world.time, cal) >= 0.25 or Clock.season(world.time, cal) != "summer" or Weather.sky(world, defs) != "fair":
		return
	var x0 := _night_x.x
	var x1 := _night_x.y
	for y in range(_night_x.z, _night_x.w + 1):
		var xs_meadow: PackedInt32Array = _meadow_xs(y)
		for i_ in range(xs_meadow.bsearch(x0), xs_meadow.size()):   # 0.55: from the first in view (bsearch), not the row start: a 4x map has twice the row
			var x: int = xs_meadow[i_]
			if x > x1:
				break
			var h := _hash(x, y)
			if h % 11 != 0:
				continue
			var glow := sin(_lt * (0.9 + float(h % 7) * 0.15) + float(h % 113))
			if glow < 0.3:
				continue
			var at := Vector2(x * T + 4 + (h >> 3) % 9 + sin(_lt * 0.4 + h) * 3.0, y * T + 4 + (h >> 8) % 9 + cos(_lt * 0.3 + h) * 2.0)
			var a := (glow - 0.3) / 0.7
			_glow.draw_rect(Rect2(at - Vector2(1, 1), Vector2(3, 3)), Color(0.75, 1.0, 0.4, 0.25 * a))
			_glow.draw_rect(Rect2(at, Vector2(1, 1)), Color(0.9, 1.0, 0.55, a))


## 0.48: each BIRD_PATCH of sky the view overlaps has a flock of three to seven cross it once
## every BIRD_EVERY seconds, by a heading and a time of its own; in winter only one patch in
## three. A bird is a small dark "v" that beats its wings.
func _draw_flocks(x0: int, x1: int, y0: int, y1: int, season: String) -> void:
	var p0 := Vector2i(floori(x0 * T / BIRD_PATCH), floori(y0 * T / BIRD_PATCH))
	var p1 := Vector2i(floori((x1 + 1) * T / BIRD_PATCH), floori((y1 + 1) * T / BIRD_PATCH))
	for py in range(p0.y, p1.y + 1):
		for px in range(p0.x, p1.x + 1):
			var h := _hash(px + 1000, py + 2000)
			if season == "winter" and h % 3 != 0:
				continue
			var k := fmod(_lt + float(h % 997) / 997.0 * BIRD_EVERY, BIRD_EVERY)
			if k > BIRD_CROSS:
				continue
			var f := k / BIRD_CROSS   # 0..1 across the patch
			var ang := float(h % 360) * PI / 180.0
			var dir := Vector2(cos(ang), sin(ang) * 0.6).normalized()
			var mid := Vector2(px, py) * BIRD_PATCH + Vector2(BIRD_PATCH, BIRD_PATCH) * 0.5
			var lead := mid + dir * (f - 0.5) * BIRD_PATCH * 1.2
			var side := Vector2(-dir.y, dir.x)
			var n := 3 + h % 5
			var col := Color(0.12, 0.12, 0.14, 0.85) if season != "winter" else Color(0.05, 0.05, 0.06, 0.9)
			for i in n:
				var row := float((i + 1) / 2)
				var at := lead - dir * row * 7.0 + side * row * 6.0 * (1.0 if i % 2 == 0 else -1.0)
				var beat := sin(_lt * 9.0 + i * 1.3 + h)
				var wing := 2.0 + beat
				draw_line(at + Vector2(-3, -wing), at, col, 1.0)
				draw_line(at, at + Vector2(3, -wing), col, 1.0)


## 0.31: the day's weather over the land in view: rain slanting down, a storm darker and
## heavier, snow drifting. Positions come from a hash of the drop and the clock, so it costs
## a few hundred rectangles a frame and nothing else.
func _draw_sky(x0: int, x1: int, y0: int, y1: int) -> void:
	var sky := Weather.sky(world, defs)   # 0.61: snow or rain by the air now (Weather.sky)
	if sky == "fair":
		return
	var area := sky_rect(Rect2(Vector2(x0, y0) * T, Vector2(x1 - x0 + 1, y1 - y0 + 1) * T))
	var storm := sky == "storm"
	var snow := sky == "snow" or (storm and Weather.freezing(world, defs))
	# (0.61: the veil, Color(0.12, 0.14, 0.22, 0.22 if storm else 0.1) over `area`, is `_draw_haze`'s)
	# 0.31+ (playtest: "the snow moves jankily when moving the character"): the drops live in
	# the world, not in the view. Each sits in a PATCH-pixel square pattern that repeats over
	# the land; the view draws the repeats it overlaps. Walking moves past the snow, smoothly,
	# instead of dragging it along a tile at a time.
	var n := 30 if storm else 16   # (about the density the whole view had before)
	var p0 := Vector2(floor(area.position.x / PATCH), floor(area.position.y / PATCH))
	var p1 := Vector2(floor(area.end.x / PATCH), floor(area.end.y / PATCH))
	var c := Color(0.75, 0.82, 0.95, 0.55)
	# 0.79 (perf079: ~1,400 drops a frame in a storm): a drop's place in the patch is the same every
	# frame (`_drop_at`, worked out once), and where it is now only by the clock, the same for every
	# patch; the rain is one batch of lines (draw_multiline: the very quads draw_line makes, of one
	# colour, so their order is nothing to the picture), not a draw call a drop.
	var drops := _drop_at(n)
	var now := PackedVector2Array()
	now.resize(n)
	for i in n:
		var d: Array = drops[i]
		var fx: float = d[0]
		var fy: float = d[1]
		if snow:
			now[i] = Vector2(fmod(fx + sin(_t * 0.7 + i) * 0.01 + _t * 0.01, 1.0), fmod(fy + _t * (0.05 + 0.03 * float(d[2])), 1.0)) * PATCH
		else:
			now[i] = Vector2(fmod(fx - _t * (0.25 if storm else 0.12) + 1.0, 1.0), fmod(fy + _t * (0.9 if storm else 0.6), 1.0)) * PATCH
	var rain := PackedVector2Array()
	var tail := Vector2(-3 if storm else -2, 7)
	for py in range(int(p0.y), int(p1.y) + 1):
		for px in range(int(p0.x), int(p1.x) + 1):
			var origin := Vector2(px, py) * PATCH
			for i in n:
				var at: Vector2 = origin + now[i]
				if not area.has_point(at):   # (0.69.1: a patch reaches past the land's edge: none over the black)
					continue
				if snow:
					_over.draw_rect(Rect2(at, Vector2(2, 2)), Color(1, 1, 1, 0.85))
				else:
					rain.append(at)
					rain.append(at + tail)
	if not rain.is_empty():
		_over.draw_multiline(rain, c, 1.0)


## 0.79: each drop's [x, y] in its patch (0..1) and its fall's own pace (0..2), by its number: the
## sums _draw_sky did for every drop every frame, kept (they depend on nothing else).
static var _drops := []

static func _drop_at(n: int) -> Array:
	while _drops.size() < n:
		var i := _drops.size()
		var h := _hash(i, 7) + i * 131
		_drops.append([float(h % 1009) / 1009.0, float((h >> 10) % 1013) / 1013.0, float(h % 3)])   # (full floats, as the sums were)
	return _drops



## 0.69.1 (playtest: "rain covers half the screen when walking right, then pops in on the other
## half. Draw it earlier"; in the 0.57 backlog too): where the drops are drawn. The tiles in view
## (`view_tiles`, about the camera's smoothed centre) and as much again about where the camera is
## headed (its target: the character), each grown by SKY_LEAD: a frame that shows the view nearer
## the character than the centre read says (the glide, a slow frame on the phone) still finds drops
## to its edge. The drops repeat in PATCH squares, so the few more cost a few hundred rectangles.
const SKY_LEAD := 48.0

func sky_rect(view_tiles: Rect2) -> Rect2:
	var r := view_tiles
	if camera != null:
		var half := get_viewport_rect().size / camera.zoom * 0.5
		r = r.merge(Rect2(camera.get_screen_center_position() - half, half * 2.0))
		r = r.merge(Rect2(camera.position - half, half * 2.0))
	return r.grow(SKY_LEAD).intersection(Rect2(Vector2.ZERO, Vector2(world.map.width, world.map.height) * T))   # (none past the land's edge)


## 0.31+ (playtest: "make sure all the spells have visual effects. Hearthglow should be a faint
## glow with embers like a fire"). What a spell leaves on someone while it lasts, drawn
## under them: a hearthglow's warm light and rising embers, a ward's ring, a keep's slow
## motes (on the pack, and over a store it holds), the cold wisps of the risen; and a burst
## where any spell is cast, in the spell's own colours.
const BURST_SECONDS := 1.4

## 0.68 (playtest: "Spell effects should glow so they look cool at night. Firebolts should leave a
## trail of embers, tend should glow green, etc. Make that apply for enchantments like quicken and
## keep as well"). Every spell's effect is drawn on the unshaded `_glow`, so the night doesn't put it
## out, with a soft halo in the spell's own `glow` colour (data/spells: schema-held, every spell has
## one), stronger the darker it is (`_dark`): a bolt flies from caster to target (`flight`) and
## leaves its trail (the spell's `trail`: embers rising and fading behind a firebolt, icy shards
## behind a frost shard, a white flash for a thunderbolt, dust behind a stone fist) before its burst
## lands; a drain paid by someone else is a sickly thread from them to the caster; while they last,
## a hearthglow, a ward's shimmer, Keep on a pack or a store, a glimmer's light, an aura's ring held,
## the risen's wisps, the rite's motes, a quickened field's motes, and a faint glint on whoever
## carries an enchanted thing, in that enchantment's colour. Cheap on the phone: only what is in view,
## at most MAX_FX bursts and flights at once (the oldest go), a dozen points a trail, a halo three
## circles; nothing is worked out per frame that a game minute can keep (`_ench`). View only.
const FLIGHT_SECONDS := 0.32   # a bolt's flight, caster to target (its burst lands as it ends)
const TRAIL_SECONDS := 1.3     # how long a trail's last ember lingers after the bolt has passed (0.86: was 0.7)
const TRAIL_POINTS := 12
const MAX_FX := 24
var _flights := []   # [{from, to, t0, trail, glow, dur}]
var _dark := 0.0     # 0 by day, 1 at the dead of night: how strongly halos show
var _glows := {}     # spell id -> its glow colour (data)
var _ench := {}      # person id -> [game minute, [glow colours of what they carry enchanted]]
var QUICK_GLOW := Color(0.8, 0.96, 0.4)

## 0.86 (playtest: "spell effects you can see: an ember trail to the target, a splash of fading
## embers where it hits, a fiery afterglow on the caster", and each spell its own): every spell cast
## on another flies to them leaving a trail (the data's `trail`, else its variant's), splashes where
## it lands (a few bits flung out and fading, SPLASH_SECONDS: longer than the burst), and leaves an
## afterglow on the caster (a fading light and a few bits rising off them, AFTER_SECONDS). The look
## of each is the spell's variant, keyed on its id (VARIANTS: [trail, splash, afterglow]; a spell not
## listed takes its kind's: KIND_VARIANT), in the spell's own glow and colour:
##   embers  rise, cooling to a dull red (fire, warmth)
##   shards  hang and fall, glinting (frost, ward's hard light)
##   dust    settles, no light of its own (stone)
##   sparks  fly fast and flicker white (thunder, light, unweaving)
##   motes   drift up slowly, swaying (mending, calm, growing, keeping)
##   smoke   a dark puff rising with a sickly point in it (the hollow arts)
## Cheap: SPLASH_BITS and AFTER_BITS small rects a cast, capped at MAX_FX of each, nothing per tile;
## all of it on `_glow` (the night doesn't put it out). View only.
const SPLASH_SECONDS := 2.0
const SPLASH_BITS := 10
const AFTER_SECONDS := 2.2
const AFTER_BITS := 6
const VARIANTS := {
	"firebolt": ["embers", "embers", "embers"],
	"frost_shard": ["shards", "shards", "shards"],
	"stone_fist": ["dust", "dust", "dust"],
	"thunderbolt": ["flash", "sparks", "sparks"],
	"hearthglow": ["embers", "embers", "embers"],
	"mend": ["motes", "motes", "motes"],
	"knit": ["motes", "motes", "motes"],
	"keep": ["motes", "shards", "motes"],
	"glimmer": ["sparks", "sparks", "sparks"],
	"ward": ["shards", "sparks", "shards"],
	"quicken": ["motes", "motes", "motes"],
	"calm": ["motes", "motes", "motes"],
	"far_sight": ["sparks", "sparks", "motes"],
	"tend_land": ["motes", "motes", "motes"],
	"unweave": ["sparks", "sparks", "sparks"],
	"dispel": ["sparks", "shards", "sparks"],
	"lay_to_rest": ["motes", "motes", "motes"],
	"bulwark": ["embers", "embers", "embers"],
	"steadfast": ["embers", "embers", "embers"],
	"dread": ["smoke", "smoke", "smoke"],
	"warmth_weave": ["embers", "embers", "embers"],
	"warding": ["shards", "sparks", "shards"],
	"flame_edge": ["embers", "embers", "embers"],
	"tireless": ["motes", "motes", "motes"],
	"dark_art": ["smoke", "smoke", "smoke"],
	"raise_thrall": ["smoke", "smoke", "smoke"],
}
const KIND_VARIANT := {"combat": ["embers", "embers", "embers"], "art": ["smoke", "smoke", "smoke"]}
const ANY_VARIANT := ["motes", "motes", "embers"]
var _afters := []    # [{id, t0, glow, col, style}]: casters' afterglows


## A spell's [trail, splash, afterglow] looks (VARIANTS by id; else by its kind; else ANY_VARIANT).
static func variant(defs, spell: String) -> Array:
	if VARIANTS.has(spell):
		return VARIANTS[spell]
	var sd: Dictionary = defs.get_def("spells", spell) if defs != null and defs.has("spells", spell) else {}
	if String(sd.get("kind", "")) == "art" or sd.has("art") or String(sd.get("art_of", "")) != "":
		return KIND_VARIANT.art
	return KIND_VARIANT.get(String(sd.get("kind", "")), ANY_VARIANT)


func burst(at: Vector2, kind: String, col := Color(0, 0, 0, 0), glow := Color(0, 0, 0, 0), delay := 0.0, splash := "") -> void:
	_bursts.append({"at": at, "kind": kind, "t0": _t + delay, "col": col, "glow": glow, "splash": splash})   # 0.42: `col`, the spell's own colour (alpha 0: none); 0.68: `glow`, its light; `delay`, a bolt's flight; 0.86: `splash`, its look where it lands
	if _bursts.size() > MAX_FX:
		_bursts.pop_front()


## 0.86: the caster's afterglow: a light fading off them and a few bits rising, in `style`.
func afterglow(id: int, glow: Color, col: Color, style: String) -> void:
	_afters.append({"id": id, "t0": _t, "glow": glow, "col": col, "style": style})
	if _afters.size() > MAX_FX:
		_afters.pop_front()


## 0.86: one bit of a splash or an afterglow: `at` where it began, `dir` the way it goes (px a second),
## `age` and `life` in seconds, `h` its own beat.
func _bit(style: String, at: Vector2, dir: Vector2, age: float, life: float, glow: Color, col: Color, h: int) -> void:
	var q := 1.0 - age / life
	if q <= 0.0:
		return
	var p := at + dir * age * (1.0 - 0.35 * age / life)   # (slowing as it goes)
	match style:
		"embers":
			p.y -= age * 12.0
			var c := glow.lerp(Color(0.7, 0.16, 0.05), 1.0 - q)
			_glow.draw_rect(Rect2(p, Vector2(2, 2) if q > 0.45 else Vector2(1, 1)), Color(c.r, c.g, c.b, q))
		"shards":
			p.y += age * 7.0
			var d := dir.normalized() * 2.0 if dir.length() > 0.1 else Vector2(0, 2)
			_glow.draw_line(p - d, p + d, Color(glow.r, glow.g, glow.b, q), 1.0)
			if (h + int(_t * 8.0)) % 4 == 0:
				_glow.draw_rect(Rect2(p, Vector2(1, 1)), Color(1, 1, 1, q))
		"dust":
			p.y += age * 4.0
			var dc: Color = col if col.a > 0.0 else glow
			_glow.draw_rect(Rect2(p, Vector2(2, 1) if q > 0.5 else Vector2(1, 1)), Color(dc.r * 0.8, dc.g * 0.8, dc.b * 0.8, 0.75 * q))
		"sparks":
			if (h + int(_t * 14.0)) % 3 == 0:
				return   # a flicker
			var sc := glow.lerp(Color(1, 1, 1), 0.5 * q)
			_glow.draw_rect(Rect2(p, Vector2(1, 1)), Color(sc.r, sc.g, sc.b, q))
		"smoke":
			p.y -= age * 8.0
			p.x += sin(age * 3.0 + h) * 2.0
			_glow.draw_circle(p, 1.5 + 2.5 * (1.0 - q), Color(0.22, 0.16, 0.26, 0.4 * q))
			_glow.draw_rect(Rect2(p - Vector2(0.5, 0.5), Vector2(1, 1)), Color(glow.r, glow.g, glow.b, q))
		_:   # motes
			p.y -= age * 7.0
			p.x += sin(age * 2.4 + float(h % 7)) * 3.0
			_glow.draw_rect(Rect2(p, Vector2(2, 2) if q > 0.6 else Vector2(1, 1)), Color(glow.r, glow.g, glow.b, 0.9 * q))


## 0.86: a splash where a spell landed: SPLASH_BITS flung out from `at`, each fading on its own.
func _splash(b: Dictionary, age: float) -> void:
	var glow: Color = b.glow if b.glow.a > 0.0 else (b.col if b.col.a > 0.0 else Color(1.0, 0.6, 0.25))
	var h := _hash(int(b.at.x), int(b.at.y) + int(float(b.t0) * 61.0))
	var speed := {"sparks": 34.0, "shards": 22.0, "dust": 14.0, "motes": 10.0, "smoke": 8.0}.get(String(b.splash), 20.0) as float
	for i in SPLASH_BITS:
		var hh := _hash(h + i * 53, i)
		var a := (float(i) + float(hh % 100) / 100.0) * TAU / SPLASH_BITS
		var life := SPLASH_SECONDS * (0.6 + 0.4 * float((hh >> 5) % 100) / 100.0)
		_bit(String(b.splash), b.at, Vector2(cos(a), sin(a) * 0.6) * speed * (0.6 + 0.4 * float((hh >> 3) % 10) / 10.0), age, life, glow, b.col, hh)


## 0.86: the casters' afterglows, where each caster stands now (in view only).
func _draw_afters(view_r: Rect2) -> void:
	var keep := []
	for f in _afters:
		var age: float = _t - float(f.t0)
		if age >= AFTER_SECONDS:
			continue
		keep.append(f)
		var e = world.entities.get(int(f.id))
		if e == null or e.pos == null:
			continue
		var at: Vector2 = view.screen_pos_now(e) if view != null else (Vector2(e.pos) + Vector2(0.5, 0.5)) * T
		if not view_r.grow(16.0).has_point(at):
			continue
		var q := 1.0 - age / AFTER_SECONDS
		_halo(at, 10.0 + 6.0 * q, f.glow, q * 0.9)
		var h := _hash(int(f.id), int(float(f.t0) * 61.0))
		for i in AFTER_BITS:
			var hh := _hash(h + i * 37, i)
			var start := float(i) / AFTER_BITS * 0.5 * AFTER_SECONDS   # (one after another, not all at once)
			if age < start:
				continue
			var off := Vector2(float(hh % 11) - 5.0, float((hh >> 4) % 7) - 2.0)
			_bit(String(f.style), at + off, Vector2((float((hh >> 2) % 5) - 2.0) * 2.0, -6.0), age - start, AFTER_SECONDS - start, f.glow, f.col, hh)
	_afters = keep


## 0.68: a bolt or a drain on its way from `from` to `to`, its trail (vocab: embers, shards, flash,
## dust, drain) in `glow`.
func flight(from: Vector2, to: Vector2, trail: String, glow: Color) -> void:
	_flights.append({"from": from, "to": to, "t0": _t, "trail": trail, "glow": glow,
			"dur": 0.12 if trail == "flash" else (0.8 if trail == "drain" else FLIGHT_SECONDS)})
	if _flights.size() > MAX_FX:
		_flights.pop_front()


## A spell's glow colour from the data (`fallback` if the spell has none).
func _spell_glow(spell: String, fallback := Color(1, 1, 1)) -> Color:
	var g = _glows.get(spell)
	if g == null:
		var sd: Dictionary = defs.get_def("spells", spell) if defs != null else {}
		g = Color(String(sd.glow)) if sd.has("glow") else fallback
		_glows[spell] = g
	return g


## A soft light about `at`: one radial fade (a white disc going to nothing at its rim, made once)
## in `col`, fainter by day. One textured quad: cheaper than rings, and no banding.
static var _soft: Texture2D = null

func _halo(at: Vector2, r: float, col: Color, a: float, on: Node2D = _glow) -> void:
	var s := a * (0.3 + 0.7 * _dark)
	if s <= 0.01 or r <= 0.5:
		return
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.45))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_soft = t
	on.draw_texture_rect(_soft, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(col.r, col.g, col.b, minf(1.0, 0.55 * s)))


## 0.73: whether a glow colour is one of the pieces drawn on them (lit where they are).
static func _lit_on(pieces: Array, col: Color) -> bool:
	for p in pieces:
		if (p[1] as Color).is_equal_approx(col):
			return true
	return false


## The glow colours of the enchanted things `e` carries (a working not yet run out), kept a game minute.
func _enchanted(e) -> Array:
	var m := [int(world.time) / 60, e.inventory.size(), world.events.size()]   # (a working laid or a thing taken up shows at once, time running or not)
	var got = _ench.get(e.id)
	if got != null and got[0] == m:
		return got[1]
	var out := []
	for st in e.inventory:
		var en = st.get("en")
		if en is Dictionary and int(en.get("until", 0)) > world.time:
			var g := _spell_glow(String(en.get("id", "")))
			if not out.has(g):
				out.append(g)
	if _ench.size() > 64:
		_ench.clear()
	_ench[e.id] = [m, out]
	return out


## A tiny four-pointed glint at `at`, twinkling on its own beat `h`.
func _glint(at: Vector2, col: Color, h: int) -> void:
	var tw := 0.5 + 0.5 * sin(_t * 2.2 + float(h % 61))
	if tw < 0.25:
		return
	var a := tw * (0.55 + 0.45 * _dark)
	_halo(at, 6.0, col, tw)
	_glow.draw_rect(Rect2(at + Vector2(-2, 0), Vector2(5, 1)), Color(col.r, col.g, col.b, 0.8 * a))
	_glow.draw_rect(Rect2(at + Vector2(0, -2), Vector2(1, 5)), Color(col.r, col.g, col.b, 0.8 * a))
	_glow.draw_rect(Rect2(at, Vector2(1, 1)), Color(1, 1, 1, a))


## The flights under way: the bolt's head and the trail it leaves (each point of it passed at its
## share of the flight, and fading from then), then gone once the last has faded.
func _draw_flights(view_r: Rect2) -> void:
	var keep := []
	for f in _flights:
		var dur: float = f.dur
		var k: float = (_t - float(f.t0)) / dur
		if k >= 1.0 + TRAIL_SECONDS / dur:
			continue
		keep.append(f)
		var from: Vector2 = f.from
		var to: Vector2 = f.to
		if not view_r.grow(32.0).has_point(from) and not view_r.grow(32.0).has_point(to):
			continue
		var col: Color = f.glow
		var head_k := minf(k, 1.0)
		var head := from.lerp(to, head_k)
		var h := _hash(int(from.x), int(to.y + float(f.t0) * 97.0))
		match String(f.trail):
			"flash":   # a thunderbolt: a jagged white stroke, there and gone, and the air lit about it
				var fade := clampf(1.0 - (k - 1.0) * dur / TRAIL_SECONDS, 0.0, 1.0) if k > 1.0 else 1.0
				var pts := PackedVector2Array([from])
				var n := 6
				for i in range(1, n):
					var p := from.lerp(to, float(i) / n)
					var side := Vector2(-(to - from).y, (to - from).x).normalized()
					pts.append(p + side * (float((h >> (i * 3)) % 9) - 4.0))
				pts.append(to)
				_glow.draw_polyline(pts, Color(col.r, col.g, col.b, 0.5 * fade), 4.0)
				_glow.draw_polyline(pts, Color(1, 1, 1, fade), 1.5)
				_halo(from.lerp(to, 0.5), (to - from).length() * 0.4 + 8.0, col, fade)
			"drain":   # dark magic paid by another: a sickly thread from them to the caster, motes drawn along it
				var fade := clampf(1.0 - (k - 1.0) * dur / TRAIL_SECONDS, 0.0, 1.0) if k > 1.0 else 1.0
				var pts := PackedVector2Array()
				for i in 9:
					var p := from.lerp(to, i / 8.0)
					pts.append(p + Vector2(0, sin(i * 1.4 + _t * 6.0) * 2.0 * sin(i / 8.0 * PI)))
				_glow.draw_polyline(pts, Color(col.r, col.g, col.b, 0.45 * fade), 1.0)
				for i in 5:
					var p := fmod(k * 1.5 + i * 0.2, 1.0)
					_glow.draw_rect(Rect2(from.lerp(to, p) - Vector2(1, 1), Vector2(2, 2)), Color(col.r, col.g, col.b, fade * sin(p * PI)))
				_halo(to, 9.0, col, fade)
			_:   # embers, shards, dust: points left behind as the bolt passes, each fading from its passing
				for i in TRAIL_POINTS:
					var s := float(i) / TRAIL_POINTS
					if s > head_k:
						break
					var age := (k - s) * dur
					var life := TRAIL_SECONDS * (1.3 if f.trail == "shards" else 1.0)
					if age >= life:
						continue
					var q := 1.0 - age / life
					var hh := _hash(h + i * 31, i)
					var p := from.lerp(to, s) + Vector2(float(hh % 5) - 2.0, float((hh >> 4) % 5) - 2.0)
					match String(f.trail):
						"embers":   # rising, cooling from the spell's glow to a dull red
							p.y -= age * 16.0
							var c := col.lerp(Color(0.7, 0.16, 0.05), 1.0 - q)
							_glow.draw_rect(Rect2(p, Vector2(2, 2) if q > 0.5 else Vector2(1, 1)), Color(c.r, c.g, c.b, q))
						"shards":   # hanging and glinting, falling a little
							p.y += age * 5.0
							var d := (to - from).normalized() * 2.0
							_glow.draw_line(p - d, p + d, Color(col.r, col.g, col.b, q), 1.0)
							if (hh + int(_t * 8.0)) % 4 == 0:
								_glow.draw_rect(Rect2(p, Vector2(1, 1)), Color(1, 1, 1, q))
						"motes", "sparks", "smoke":   # 0.86: the other spells' trails (_bit's looks)
							_bit(String(f.trail), from.lerp(to, s), Vector2.ZERO, age, life, col, col, hh)
						_:   # dust: no light of its own
							p.y += age * 3.0
							_glow.draw_rect(Rect2(p, Vector2(1, 1)), Color(col.r * 0.8, col.g * 0.8, col.b * 0.8, 0.7 * q))
				if k < 1.0:   # the bolt itself
					_glow.draw_rect(Rect2(head - Vector2(1.5, 1.5), Vector2(3, 3)), Color(1, 1, 1, 0.95))
					_glow.draw_rect(Rect2(head - Vector2(2.5, 2.5), Vector2(5, 5)), Color(col.r, col.g, col.b, 0.6))
					if f.trail != "dust":
						_halo(head, 12.0, col, 1.0)
	_flights = keep


var _kept: Array = []
var _kept_key: Array = []

## 1.6 (experiment_glow; the designer: "Experiment (magic) should have a cool glowing blue animation around the
## character doing it"): a blue light about them that breathes over some four seconds, two arcs turning slowly
## round them, a ring on the ground, and a few motes circling up. Whoever it is, the player or a villager.
const EXPERIMENT_BLUE := Color(0.36, 0.66, 1.0)
const EXPERIMENT_MOTES := 7
var experiments_drawn := []   # (for the checks: whose experiments glowed the last frame)

func _draw_experiment(e, at: Vector2, h: int) -> void:
	var br := 0.5 + 0.5 * sin(_t * 1.5 + h)
	_glow_ring(at, 20.0 + 3.0 * br, EXPERIMENT_BLUE, 0.6 + 0.3 * br)
	_ground_ring(at, 11.0 + 1.5 * br, Color(EXPERIMENT_BLUE.r, EXPERIMENT_BLUE.g, EXPERIMENT_BLUE.b, 0.45 + 0.3 * br), 1.0)
	for k in 2:
		var a := _t * 0.9 + float(k) * PI
		_glow.draw_arc(at, 11.0, a, a + 1.5, 10, Color(0.62, 0.86, 1.0, 0.85), 1.0)
	for i in EXPERIMENT_MOTES:
		var p := fmod(_t * 0.28 + float(i) / float(EXPERIMENT_MOTES) + float(h % 17) / 17.0, 1.0)
		var turn := _t * 1.1 + float(i) * 2.4
		var mp := (at + Vector2(cos(turn) * (9.0 - 3.0 * p), 7.0 + sin(turn) * 2.5 - p * 20.0)).round()
		_glow.draw_rect(Rect2(mp, Vector2(2, 2) if p < 0.45 else Vector2(1, 1)), Color(0.55 + 0.4 * p, 0.82 + 0.13 * p, 1.0, 0.95 * sin(p * PI)))
	experiments_drawn.append(e.id)


func _draw_spells(x0: int, x1: int, y0: int, y1: int) -> void:
	experiments_drawn = []
	for e in world.living_people():   # 0.47: the living people, in id order (as the old filter of entity_ids)
		if e.kind != "person" or not e.alive or e.pos == null:
			continue
		if e.pos.x < x0 or e.pos.x > x1 or e.pos.y < y0 or e.pos.y > y1:
			continue
		var at: Vector2 = view.screen_pos_now(e) if view != null else (Vector2(e.pos) + Vector2(0.5, 0.5)) * T   # 0.47: as refresh placed them this frame
		var h := _hash(e.id, 3)
		if not e.glow.is_empty() and world.time < int(e.glow.get("until", 0)):   # hearthglow: a hearth's light about them
			var pulse := 0.85 + 0.15 * sin(_t * 3.0 + h)
			_halo(at + Vector2(0, 2), 26.0 * pulse, _spell_glow(String(e.glow.get("spell", "")), Color(1.0, 0.7, 0.3)), 1.0)
			for k in 5:
				_glow.draw_circle(at + Vector2(0, 2), (16.0 - k * 3.0) * pulse, Color(1.0, 0.6, 0.22, 0.07 + 0.04 * k))
			for k in 8:
				var p := fmod(_t * 0.55 + k * 0.125 + float(h % 50) / 50.0, 1.0)
				var ex := at + Vector2(sin(p * 7.0 + k * 1.7) * 7.0, 6.0 - p * 22.0)
				_glow.draw_rect(Rect2(ex, Vector2(2, 2) if p < 0.5 else Vector2(1, 1)), Color(1.0, 0.78 - 0.4 * p, 0.25, 0.95 * (1.0 - p)))
		if e.ai.has("ward") and world.time < int(e.ai.ward.get("until", 0)):   # ward: a ring that turns blows
			var r := 9.0 + sin(_t * 5.0) * 1.0
			_halo(at, 15.0, _spell_glow("ward", Color(0.8, 0.9, 1.0)), 0.6 + 0.25 * sin(_t * 3.1 + h))   # 0.68: a pale shimmer
			_glow.draw_arc(at, r, 0.0, TAU, 24, Color(0.55, 0.78, 1.0, 0.7), 1.5)
			_glow.draw_arc(at, r + 2.0, _t * 2.0, _t * 2.0 + 1.6, 8, Color(0.85, 0.95, 1.0, 0.8), 1.0)
		if world.time < int(e.keep_until):   # keep: slow pale motes about the pack
			_halo(at + Vector2(0, 3), 9.0, _spell_glow("keep", Color(0.75, 0.9, 1.0)), 0.5)
			for k in 3:
				var a := _t * 1.2 + k * TAU / 3.0
				_glow.draw_rect(Rect2(at + Vector2(cos(a) * 7.0, sin(a) * 3.0 + 3.0), Vector2(1, 1)), Color(0.75, 0.9, 1.0, 0.75))
		if e.ai.has("undead"):   # the risen: cold wisps (0.68: in the dark arts' sickly light)
			var dg := _spell_glow("raise_thrall", Color(0.6, 0.4, 0.75))
			_halo(at, 11.0, dg, 0.5)
			for k in 3:
				var p := fmod(_t * 0.4 + k * 0.33 + float(h % 40) / 40.0, 1.0)
				_glow.draw_rect(Rect2(at + Vector2(sin(p * 5.0 + k) * 5.0, 2.0 - p * 14.0), Vector2(2, 1)), Color(0.55, 0.75, 0.65, 0.6 * (1.0 - p)).lerp(dg, 0.5))
		if e.action != null and String(e.action.type) == "work" and _songs(String(e.action.get("process", ""))):   # 0.95: Oaksinging: a leafy shimmer rising off them
			_halo(at + Vector2(0, 2), 14.0, Color(0.62, 0.85, 0.38), 0.45 + 0.15 * sin(_t * 2.6 + h))
			for i in 6:
				var p := fmod(_t * 0.35 + float(i) * 0.618034 + float(h % 13) / 13.0, 1.0)
				var lp := (at + Vector2(sin(p * 6.0 + i * 1.9) * 7.0, 5.0 - p * 18.0)).round()
				_glow.draw_rect(Rect2(lp, Vector2(2, 1)), Color(0.55 + 0.3 * float(i % 2), 0.8, 0.32, 0.9 * (1.0 - p)))
		if e.action != null and String(e.action.type) == "experiment":   # 1.6 (experiment_glow)
			_draw_experiment(e, at, h)
		if e.action != null and String(e.action.type) == "channel":   # 0.58: tending the land (0.68: the rite glows green about them)
			_halo(at + Vector2(0, TEND_GROUND), 24.0, _spell_glow(String(e.action.get("spell", "tend_land")), TEND_GREEN), 0.8)
			_tend_motes(e, at, h)
		if e.ai.has("aura"):   # 0.68: an aura held: a faint ring on the ground about them, slowly breathing
			var ag := _spell_glow(String(e.ai.aura.get("spell", "")), Color(0.9, 0.85, 0.6))
			var br := 0.5 + 0.5 * sin(_t * 1.4 + h)
			_ground_ring(at, 13.0 + 1.5 * br, Color(ag.r, ag.g, ag.b, 0.35 + 0.25 * br), 1.0)
			_halo(at + Vector2(0, TEND_GROUND), 14.0, ag, 0.35 + 0.2 * br)
		var fy: Dictionary = e.ai.get("fyre", NO_FX)
		if not fy.is_empty() and world.time < int(fy.get("until", 0)):   # 0.90: witchfyre: the body aglow, little flames licking up off the hands
			var fg := _spell_glow(String(fy.get("s", "")), Color(1.0, 0.48, 0.16))
			var flick := 0.85 + 0.1 * sin(_t * 7.0 + h) + 0.05 * sin(_t * 17.0 + h)
			_halo(at + Vector2(0, -2), 18.0 * flick, fg, 0.9)
			for side in [-1.0, 1.0]:
				var hand := at + Vector2(side * 6.0, 1.0)
				for k in 3:
					var p := fmod(_t * 0.9 + k * 0.33 + float(h % 30) / 30.0 + (0.5 if side > 0.0 else 0.0), 1.0)
					var ex := hand + Vector2(sin(p * 9.0 + k * 2.1) * 1.5, -p * 9.0)
					_glow.draw_rect(Rect2(ex, Vector2(2, 2) if p < 0.4 else Vector2(1, 1)), Color(1.0, 0.85 - 0.55 * p, 0.3 - 0.25 * p, 0.95 * (1.0 - p)))
		var lt: Dictionary = e.ai.get("light", NO_FX)
		if String(lt.get("spell", "")) != "" and world.time < int(lt.get("until", 0)):   # 0.68: a glimmer's light about them
			var gg := _spell_glow(String(lt.spell), Color(1.0, 0.96, 0.8))
			_halo(at + Vector2(0, -6), 14.0, gg, 0.8 + 0.1 * sin(_t * 4.0 + h))
			_glow.draw_rect(Rect2(at + Vector2(sin(_t * 1.7 + h) * 5.0 - 1.0, -12.0 + cos(_t * 1.3) * 1.5), Vector2(2, 2)), Color(gg.r, gg.g, gg.b, 0.95))
		var ens := _enchanted(e)
		var pieces: Array = view.dress_glows(e.id) if view != null else NO_LIST
		if not pieces.is_empty():   # 0.73: an enchanted piece drawn on them (view/gear_art.gd) is lit where it is
			var flip := -1.0 if view.faces_left(e.id) else 1.0
			for i in mini(pieces.size(), 3):
				var pa: Vector2 = pieces[i][0]
				var pc: Color = pieces[i][1]
				var on := at + Vector2(pa.x * flip, pa.y)
				_halo(on, 7.0, pc, 0.55 + 0.15 * sin(_t * 1.3 + h + i))
				_glint(on + Vector2(flip * float((h + i) % 3 - 1), float((h >> 3) % 3) - 1.0), pc, h + i * 977)
		for i in mini(ens.size(), 2):   # 0.68: a faint glint on the carrier of an enchanted thing, in its colour (at their side: the sprite is drawn over this layer)
			if _lit_on(pieces, ens[i]):
				continue   # 0.73: already lit where it is drawn
			var gh := h + i * 977
			var side := -1.0 if i == 0 else 1.0
			_glint(at + Vector2(side * (8.0 + float(gh % 3)), -1.0 - float((gh >> 4) % 6) + sin(_t * 0.9 + gh) * 1.5), ens[i], gh)
	var kk := [world.time / 60, world.structures.size(), world.events.size()]   # 0.79.3 (speed): the kept stores listed when something may have changed, not every frame
	if kk != _kept_key:
		_kept_key = kk
		_kept = world.structures.filter(func(st): return world.time < int(st.get("keep_until", 0)))
	for s in _kept:   # a store a keep spell holds: motes over it
		if world.time < int(s.get("keep_until", 0)) and s.pos[0] >= x0 and s.pos[0] <= x1 and s.pos[1] >= y0 and s.pos[1] <= y1:
			var fp: Array = defs.get_def("structures", s.type).footprint
			var c := (Vector2(s.pos[0], s.pos[1]) + Vector2(fp[0], fp[1]) * 0.5) * T
			_halo(c + Vector2(0, -4), fp[0] * 9.0, _spell_glow("keep", Color(0.75, 0.9, 1.0)), 0.55 + 0.15 * sin(_t * 1.1 + int(s.pos[0])))   # 0.68: the kept store glows softly while it holds
			for k in 5:
				var a := _t * 0.8 + k * TAU / 5.0
				_glow.draw_rect(Rect2(c + Vector2(cos(a) * fp[0] * 7.0, sin(a) * fp[1] * 4.0 - 4.0), Vector2(1, 1)), Color(0.75, 0.9, 1.0, 0.7))
	var view_r := Rect2(Vector2(x0, y0) * T, Vector2(x1 - x0 + 1, y1 - y0 + 1) * T)
	_draw_flights(view_r)
	_draw_afters(view_r)   # 0.86
	var keep := []
	for b in _bursts:
		var age: float = _t - float(b.t0)
		var k: float = age / (TEND_BURST if String(b.kind) == "tend" else BURST_SECONDS)
		var splashing: bool = String(b.get("splash", "")) != "" and age < SPLASH_SECONDS
		if k >= 1.0 and not splashing:
			continue
		keep.append(b)
		if k < 0.0:
			continue   # 0.68: a bolt still on its way
		if splashing and view_r.grow(32.0).has_point(b.at):
			_splash(b, age)   # 0.86: the splash outlasts the burst
		if k >= 1.0:
			continue
		var at: Vector2 = b.at
		var fade := 1.0 - k
		var bg: Color = b.get("glow", Color(0, 0, 0, 0))
		if bg.a > 0.0:   # 0.68: the spell's light where it lands, flaring and fading
			_halo(at, (18.0 if String(b.kind) != "bolt" else 14.0) + (20.0 if String(b.kind) in ["tend", "sight", "calm"] else 8.0) * k, bg, fade * (1.0 + 0.5 * (1.0 - k)))
		match String(b.kind):
			"sung":   # 0.95: a sung weapon's blow: a short green-gold star and a few leaves
				for i in 6:
					var a := i * TAU / 6.0 + 0.4
					var r := 3.0 + 9.0 * k
					_glow.draw_rect(Rect2(at + Vector2(cos(a), sin(a) * 0.7) * r, Vector2(2, 1)), Color(0.85, 0.9, 0.45, fade) if i % 2 == 0 else Color(0.48, 0.75, 0.3, fade))
			"warmth":
				_glow.draw_circle(at, 4.0 + 14.0 * k, Color(1.0, 0.6, 0.2, 0.35 * fade))
				for i in 10:
					var a := i * TAU / 10.0
					_glow.draw_rect(Rect2(at + Vector2(cos(a), sin(a)) * (4.0 + 14.0 * k) - Vector2(0, 8.0 * k), Vector2(1, 1)), Color(1.0, 0.75, 0.3, fade))
			"mend", "knit":
				for i in 8:
					var p := fmod(k + i * 0.125, 1.0)
					_glow.draw_rect(Rect2(at + Vector2(sin(i * 2.1) * 7.0, 4.0 - p * 18.0), Vector2(2, 2)), Color(0.55, 0.95, 0.55, fade))
			"keep":
				for i in 8:
					var a := i * TAU / 8.0 + k * 4.0
					_glow.draw_rect(Rect2(at + Vector2(cos(a), sin(a) * 0.5) * (10.0 - 6.0 * k), Vector2(1, 1)), Color(0.75, 0.9, 1.0, fade))
			"light":
				_glow.draw_circle(at, 3.0 + 18.0 * k, Color(1.0, 0.98, 0.85, 0.4 * fade))
			"ward":
				_glow.draw_arc(at, 4.0 + 16.0 * k, 0.0, TAU, 28, Color(0.55, 0.78, 1.0, fade), 2.0)
			"raise":
				var rg: Color = bg if bg.a > 0.0 else Color(0.6, 0.4, 0.75)   # 0.68: the dark arts' sickly light through the smoke
				for i in 10:
					var p := fmod(k + i * 0.1, 1.0)
					var mp := at + Vector2(sin(i * 1.9 + k * 3.0) * 8.0, 4.0 - p * 16.0)
					_glow.draw_circle(mp, 2.0 + 2.0 * p, Color(0.3, 0.2, 0.35, 0.5 * fade))
					_glow.draw_rect(Rect2(mp - Vector2(0.5, 0.5), Vector2(1, 1)), Color(rg.r, rg.g, rg.b, fade))
			"bolt":
				var bc: Color = b.col if b.col.a > 0.0 else Color(1.0, 0.45, 0.2)   # 0.42: frost blue, stone brown, thunder yellow
				_glow.draw_circle(at, 3.0 + 8.0 * k, Color(bc.r, bc.g, bc.b, 0.6 * fade))
				if b.col.a > 0.0:   # shards flying out from the strike
					for i in 6:
						var a := i * TAU / 6.0 + 0.4
						_glow.draw_line(at + Vector2(cos(a), sin(a)) * (3.0 + 6.0 * k), at + Vector2(cos(a), sin(a)) * (6.0 + 12.0 * k), Color(bc.r, bc.g, bc.b, fade), 1.0)
			"quicken":   # 0.42: green shoots rising
				for i in 9:
					var p := fmod(k + i * 0.11, 1.0)
					var x := sin(i * 2.7) * 10.0
					_glow.draw_line(at + Vector2(x, 6.0), at + Vector2(x + sin(i) * 2.0, 6.0 - 4.0 - p * 14.0), Color(0.5, 0.85, 0.3, fade), 1.0)
			"calm":   # 0.42: slow rings drifting out, soft violet
				for i in 3:
					var r := 4.0 + 24.0 * fmod(k + i * 0.33, 1.0)
					_glow.draw_arc(at, r, 0.0, TAU, 32, Color(0.84, 0.66, 0.91, 0.6 * fade), 1.0)
			"sight":   # 0.42: a pale sweep going out a long way
				_glow.draw_arc(at, 6.0 + 60.0 * k, 0.0, TAU, 48, Color(0.78, 0.86, 1.0, 0.55 * fade), 1.5)
				_glow.draw_arc(at, 3.0 + 40.0 * k, _t * 3.0, _t * 3.0 + 1.2, 12, Color(0.9, 0.95, 1.0, 0.7 * fade), 1.0)
			"tend":   # 0.58: the land eased: a bright ring going out over the ground, motes thrown up from it
				var rr := 8.0 + 34.0 * k
				_ground_ring(at, rr, Color(TEND_GOLD.r, TEND_GOLD.g, TEND_GOLD.b, 0.6 * fade), 1.5)
				_ground_ring(at, rr * 0.68, Color(TEND_GREEN.r, TEND_GREEN.g, TEND_GREEN.b, 0.45 * fade), 1.0)
				for i in 16:
					var a := i * TAU / 16.0 + 0.2
					var p := fmod(k * 1.4 + i * 0.07, 1.0)
					var mp := (at + Vector2(cos(a) * rr * 0.8, sin(a) * rr * 0.36 + TEND_GROUND - p * 24.0)).round()
					var mc := TEND_GOLD if i % 2 == 0 else TEND_GREEN
					_glow.draw_rect(Rect2(mp + Vector2(0, 2), Vector2(2, 1)), Color(TEND_UNDER.r, TEND_UNDER.g, TEND_UNDER.b, 0.7 * fade))
					_glow.draw_rect(Rect2(mp, Vector2(2, 2)), Color(mc.r, mc.g, mc.b, fade))
			_:
				_glow.draw_circle(at, 3.0 + 12.0 * k, Color(1, 1, 1, 0.3 * fade))
	_bursts = keep


## 0.58 (playtest: "tend the land... is actually casting a spell - give it a cool animation"):
## someone tending the land: soft gold and green motes rising from the ground in a ring about them,
## the ring widening as the tending goes on, each mote drifting up and out as it fades; dull and
## sparse over strained land, brightening as the tending goes on (and the burst at its end, the
## land eased, bright). The ring's size is the tending's progress, the motes' going the view's
## clock; the land's severity is read once a game minute. About 60 small rects a caster a frame.
const TEND_GOLD := Color(0.96, 0.84, 0.42)
const TEND_GREEN := Color(0.74, 0.96, 0.5)
const TEND_DULL := Color(0.5, 0.46, 0.38)
const TEND_UNDER := Color(0.14, 0.18, 0.07)
const TEND_MOTES := 24
const TEND_GROUND := 6.0     # px below a person's middle: their feet
const TEND_BURST := 2.4      # seconds the burst at its end lasts
var _tend_sev := {}          # person id -> [game minute, the land's severity where they stand]

## 0.95: whether a process is a song of Oaksinging (its skill), kept per process id.
var _song_memo := {}
func _songs(pid: String) -> bool:
	if not _song_memo.has(pid):
		_song_memo[pid] = String(defs.get_def("processes", pid).get("skill", "")) == "oaksinging"
	return bool(_song_memo[pid])


func _tend_motes(e, at: Vector2, h: int) -> void:
	var since := int(e.action.get("since", world.time))
	var k := clampf(float(world.time - since) / maxf(1.0, float(int(e.action.get("until", since + 60)) - since)), 0.0, 1.0)
	var m := int(world.time) / 60
	var sv = _tend_sev.get(e.id)
	if sv == null or int(sv[0]) != m:
		if _tend_sev.size() > 32:
			_tend_sev.clear()
		sv = [m, Strain.severity_at(world, defs, e.pos)]
		_tend_sev[e.id] = sv
	var bright := lerpf(1.0 - 0.6 * float(sv[1]), 1.0, k * k)   # dull on strained land, bright as it is tended
	var tint := 0.35 + 0.65 * bright                             # (never so dull it reads as dust)
	var ring := 8.0 + 18.0 * k
	_ground_ring(at, ring * 0.62, Color(TEND_GOLD.r, TEND_GOLD.g, TEND_GOLD.b, 0.2 + 0.3 * bright), 1.0)
	for i in TEND_MOTES:
		var p := fmod(_t * 0.42 + float(i) * 0.618034 + float(h % 17) / 17.0, 1.0)   # (each its own phase, not by its place in the ring)
		var a := float(i) * TAU / TEND_MOTES + _t * 0.25
		var r := ring * (0.6 + 0.5 * p)
		var mp := (at + Vector2(cos(a) * r, sin(a) * r * 0.45 + TEND_GROUND - p * (14.0 + 14.0 * k))).round()
		var c := TEND_DULL.lerp(TEND_GOLD if i % 2 == 0 else TEND_GREEN, tint)
		var alpha := minf(1.0, 2.5 * sin(p * PI)) * (0.6 + 0.4 * bright)
		if i % 3 == 0:   # a soft halo on some, so they read at a phone's size
			_glow.draw_rect(Rect2(mp - Vector2(1, 1), Vector2(4, 4)), Color(c.r, c.g, c.b, 0.22 * alpha))
		_glow.draw_rect(Rect2(mp + Vector2(0, 2), Vector2(2, 1)), Color(TEND_UNDER.r, TEND_UNDER.g, TEND_UNDER.b, 0.7 * alpha))
		_glow.draw_rect(Rect2(mp, Vector2(2, 2)), Color(c.r, c.g, c.b, alpha))
		if i % 4 == 0 and bright > 0.8:   # a spark on the brightest
			_glow.draw_rect(Rect2(mp + Vector2(0, -1), Vector2(1, 1)), Color(1.0, 1.0, 0.86, alpha * (bright - 0.8) * 5.0))


## A ring on the ground about `at` (an ellipse: the ground seen from above at a slant).
func _ground_ring(at: Vector2, r: float, col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in 25:
		var a := i * TAU / 24.0
		pts.append(at + Vector2(cos(a) * r, sin(a) * r * 0.45 + TEND_GROUND))
	_glow.draw_polyline(pts, col, width)


# --- 0.57: the fields and young plantings: what wants a hand now, blight, a quickening ---------

## Playtest: "Ideally add a visual indicator for crops and plants that need tending now (not just
## soon)"; "Blight needs a visual indicator"; "Add an animation for Quicken, like the one for
## Keep. Maybe green dots instead of blue? They need to be visible against green crops".
## - A field or young planting that wants a hand now (the Do sheet offers it: Farming.
##   wants_tending_now, Saplings.tending_due) carries a little water drop over its corner, bobbing,
##   in a dark outline so it reads on green crops and grass; once it is past its time (counting
##   neglect) the drop turns a deeper blue (1.1; it was ember). Nothing for "soon".
## - A blighted crop shows rust-brown spots, more of them the further the blight has gone
##   (a continuous count from its per mille: two at the first touch, a dozen near the end).
## - A quickened field gives off pale lime motes, each with a dark green underside, spiralling up
##   over the whole field for QUICKEN_SECONDS (Keep's motes, in the quickening's colour).
## Read from the world once a game minute (`_crop_marks`), drawn every frame; nothing stored.
const QUICKEN_SECONDS := 4.0
const DROP := ["..o..", ".obo.", "obbbo", "owbbo", "obbbo", ".ooo."]   # 5 x 6, a pixel a letter
const DROP_LINE := Color(0.12, 0.16, 0.26)
const DROP_WATER := Color(0.42, 0.72, 0.98)
const DROP_LATE := Color(0.16, 0.36, 0.92)   # 1.1 (tend_icon_blue; the designer: "make the tend icons blue not red"): past its time, a deeper blue
const DROP_SHINE := Color(0.92, 0.97, 1.0)
# 1.0.1 (playtest: "make it a little (just a little) more obvious when snares have been sprung...
# maybe a tiny meat icon"): a snare of the player's household that has sprung carries a little
# drumstick over it, the drop's size, bobbing: meat-red holding a catch, grey when it sprang empty
# (a fox had it, the catch spoiled, or it broke) and only wants setting again.
const MEAT := [".ooo..", "ommmo.", "omrmo.", "ommmo.", ".oobo.", "...obo", "....o."]   # 6 x 7
const MEAT_RED := Color(0.74, 0.27, 0.22)
const MEAT_SHINE := Color(0.93, 0.52, 0.42)
const MEAT_EMPTY := Color(0.55, 0.53, 0.5)
const MEAT_BONE := Color(0.96, 0.93, 0.85)
# 1.1 (hf_fish_traps): a fish trap of the player's household holding fish carries a little silver
# fish over it the same way (grey when an otter had it, it spoiled, or it broke).
const FISH_ICON := ["...o..o", ".ooooo.", "ossswso", "osssss.", ".ooooo.", "...o..o"]   # 7 x 6
const FISH_SILVER := Color(0.78, 0.84, 0.9)
const FISH_EYE := Color(0.1, 0.12, 0.16)
# 1.1 (hf_tracks): the tracks the player read on the ground, a few paired prints from where they
# looked toward the game, darker and nearer the start, for the hour (systems/tracks.gd).
const PRINT := Color(0.18, 0.13, 0.08)
const Tracks := preload("res://sim/systems/tracks.gd")
# 0.69.1 (playtest: "the blight indicator on crops looks like berries: make it dark brown, not
# red"): the spots are rot, dark brown on a dull brown wilt, nothing orange or red in them.
const BLIGHT_DARK := Color(0.16, 0.1, 0.05)
const BLIGHT_RUST := Color(0.29, 0.18, 0.09)
const BLIGHT_WILT := Color(0.45, 0.35, 0.22)
const MOTE := Color(0.86, 1.0, 0.42)
const MOTE_UNDER := Color(0.12, 0.32, 0.08)
const Saplings := preload("res://sim/systems/saplings.gd")

var _marks: Array = []          # [[rect px, kind: "due"|"late"|"", blight per mille], ...]
var _marks_key := []
var _quick := []                # [{rect, t0}]: fields just quickened

const QUICKEN_LINGER := 6 * 3600   # game seconds a quickened field keeps a few slow motes after the burst, as a store Keep holds keeps its own

func quickened(r: Rect2) -> void:
	_quick.append({"rect": r, "t0": _t, "until": int(world.time) + QUICKEN_LINGER})


## 0.95 (playtest: "the little droplet icon for the planting i just tended stays there until I
## move, because the game pauses before clearing the icon"): the marks are read again at once,
## whatever the minute: main._stop_time calls it as time stops (a tend that ends the job ends it
## inside the minute the marks were read in, and a stopped clock never turns the minute over).
func refresh_marks() -> void:
	_marks_key = []


## The marks of the fields and plantings, worked out at most once a game minute or when the
## structures change.
const MARKS_REACH := 48   # tiles about the view's middle whose fields and plantings are read (a 4x world has thousands of structures)

func _crop_marks() -> Array:
	var mid := Vector2i(camera.global_position / T) if camera != null else Vector2i.ZERO
	var cell := mid / 16
	var key := [world.get_instance_id(), int(world.time) / 60, world.structures.size(), world.next_id, cell]
	if key == _marks_key:
		return _marks
	_marks_key = key
	_marks = []
	var near := Rect2i((cell * 16) - Vector2i(MARKS_REACH, MARKS_REACH), Vector2i(MARKS_REACH * 2 + 16, MARKS_REACH * 2 + 16))
	for s in world.structures:
		if not near.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			continue
		var d: Dictionary = defs.get_def("structures", String(s.type))
		var due := ""
		var bl := 0
		var quick := false   # 0.68: hurried by a quickening, while the crop stands (it glows)
		if s.has("crop"):
			if not Farming.is_field(defs, s):
				continue
			var crop: Dictionary = s.crop
			if String(crop.get("failed", "")) != "":
				continue
			bl = int(crop.get("blight", 0))
			quick = int(crop.get("quickened", 0)) > 0
			if Farming.wants_tending_now(world, defs, s):
				due = "late" if world.time > Farming.due_at(world, defs, crop) else "due"
		elif d.has("grows"):
			if Saplings.tending_due(world, defs, s):
				due = "late" if Saplings.overdue_days(world, defs, s) > 0.0 else "due"
		elif Snares.is_trap(s):   # 1.0.1: a sprung snare of the player's household (1.1: a fish trap's, a fish)
			var st := Snares.state(s)
			if st == "set" or not Snares.mine(world, world.pc_entity(), s):
				continue
			due = ("catch" if Snares.holds(s) else "sprung") if String(s.type) == Snares.TYPE else ("fish" if Snares.holds(s) else "fish_gone")
		else:
			continue
		if due == "" and bl <= 0 and not quick:
			continue
		var fp: Array = d.footprint
		_marks.append([Rect2(Vector2(int(s.pos[0]), int(s.pos[1])) * T, Vector2(int(fp[0]), int(fp[1])) * T), due, bl, _hash(int(s.pos[0]), int(s.pos[1])), quick])
	return _marks


func _draw_crops(x0: int, x1: int, y0: int, y1: int) -> void:
	var view_r := Rect2(Vector2(x0, y0) * T, Vector2(x1 - x0 + 1, y1 - y0 + 1) * T)
	_draw_tracks(view_r)   # 1.1: the tracks read on the ground, under the marks
	for m in _crop_marks():
		var r: Rect2 = m[0]
		if not r.intersects(view_r):
			continue
		var h: int = m[3]
		if int(m[2]) > 0:
			_blight(r, int(m[2]), h)
		if String(m[1]) != "":
			var bob := roundf(sin(_t * 2.6 + float(h % 31)) * 1.0)
			var at := Vector2(r.end.x - 7.0, r.position.y - 3.0 + bob) if r.size.x > T else Vector2(r.position.x + 5.0, r.position.y - 7.0 + bob)
			if String(m[1]) in ["catch", "sprung"]:
				_meat(Vector2(r.position.x + 5.0, r.position.y - 8.0 + bob), String(m[1]) == "catch")
			elif String(m[1]) in ["fish", "fish_gone"]:
				_fish_mark(Vector2(r.position.x + 4.0, r.position.y - 7.0 + bob), String(m[1]) == "fish")
			else:
				_drop(at, DROP_LATE if String(m[1]) == "late" else DROP_WATER)


## 0.57: a field just quickened, its motes (0.68: on the glow, so they read at night); and 0.68 (playtest:
## "...quicken"): a field whose crop a quickening has hurried glows faintly, a few lime motes over
## it, as long as the crop stands (`quickened` on the crop: read with the marks, once a game minute).
func _draw_quick(view_r: Rect2) -> void:
	QUICK_GLOW = _spell_glow("quicken", QUICK_GLOW)
	for m in _crop_marks():
		if m.size() < 5 or not bool(m[4]):
			continue
		var r: Rect2 = m[0]
		if not r.intersects(view_r):
			continue
		var c := r.get_center()
		var h: int = m[3]
		_halo(c, r.size.x * 0.35, QUICK_GLOW, 0.45 + 0.15 * sin(_t * 1.3 + float(h % 17)))
		for i in 3:
			var p := fmod(_t * 0.25 + i * 0.333 + float(h % 23) / 23.0, 1.0)
			var mote := (c + Vector2(sin(i * 2.3 + h) * r.size.x * 0.32, r.size.y * 0.25 - p * r.size.y * 0.6)).round()
			_glow.draw_rect(Rect2(mote, Vector2(1, 1)), Color(QUICK_GLOW.r, QUICK_GLOW.g, QUICK_GLOW.b, sin(p * PI)))
	var keep := []
	for q in _quick:
		var k: float = (_t - float(q.t0)) / QUICKEN_SECONDS
		if k >= 1.0 and int(world.time) >= int(q.until):
			continue
		keep.append(q)
		var r: Rect2 = q.rect
		if not r.intersects(view_r):
			continue
		var c := r.get_center()
		if k >= 1.0:   # the burst over: a few slow motes linger over the field (Keep's, in green)
			_halo(c, r.size.x * 0.4, QUICK_GLOW, 0.5)
			for i in 4:
				var a := _t * 0.9 + i * TAU / 4.0
				var mote := (c + Vector2(cos(a) * r.size.x * 0.38, sin(a) * r.size.y * 0.22 - 3.0)).round()
				_glow.draw_rect(Rect2(mote + Vector2(0, 2), Vector2(2, 1)), Color(MOTE_UNDER.r, MOTE_UNDER.g, MOTE_UNDER.b, 0.75))
				_glow.draw_rect(Rect2(mote, Vector2(2, 2)), MOTE)
			continue
		var fade := 1.0 - k * k
		_halo(c, r.size.x * 0.55, QUICK_GLOW, fade)
		for i in 20:
			var p := fmod(k * 2.0 + i / 20.0, 1.0)
			var a := _t * 1.6 + i * TAU / 7.0
			var at := (c + Vector2(cos(a) * r.size.x * (0.45 - 0.2 * p), sin(a) * r.size.y * 0.25 + r.size.y * 0.25 - p * (r.size.y * 0.5 + 10.0))).round()
			var alpha := fade * minf(1.0, 2.0 * sin(p * PI))
			_glow.draw_rect(Rect2(at + Vector2(0, 2), Vector2(2, 1)), Color(MOTE_UNDER.r, MOTE_UNDER.g, MOTE_UNDER.b, 0.8 * alpha))
			_glow.draw_rect(Rect2(at, Vector2(2, 2)), Color(MOTE.r, MOTE.g, MOTE.b, alpha))
			if i % 3 == 0:
				_glow.draw_rect(Rect2(at + Vector2(0, -1), Vector2(1, 1)), Color(1, 1, 0.85, alpha))
	_quick = keep


## 1.0.1: the sprung snare's drumstick, its top-left at `at`: meat-red with a catch, else grey.
func _meat(at: Vector2, catch: bool) -> void:
	for y in MEAT.size():
		var row: String = MEAT[y]
		for x in row.length():
			var ch := row[x]
			if ch == ".":
				continue
			var c: Color = DROP_LINE
			match ch:
				"m":
					c = MEAT_RED if catch else MEAT_EMPTY
				"r":
					c = MEAT_SHINE if catch else MEAT_EMPTY.lightened(0.25)
				"b":
					c = MEAT_BONE
			draw_rect(Rect2(at + Vector2(x, y), Vector2(1, 1)), c)


## 1.1: a fish trap's little fish, its top-left at `at`: silver holding fish, else grey.
func _fish_mark(at: Vector2, full: bool) -> void:
	for y in FISH_ICON.size():
		var row: String = FISH_ICON[y]
		for x in row.length():
			var ch := row[x]
			if ch == ".":
				continue
			var c: Color = DROP_LINE
			match ch:
				"s":
					c = FISH_SILVER if full else MEAT_EMPTY
				"w":
					c = FISH_EYE
			draw_rect(Rect2(at + Vector2(x, y), Vector2(1, 1)), c)


## 1.1: the player's tracks for the hour: paired prints along the way they lead, the nearest the
## darkest. A dictionary read a frame and at most Tracks.MARKS pairs drawn.
func _draw_tracks(view_r: Rect2) -> void:
	var t: Dictionary = Tracks.now(world, world.pc_entity())
	if t.is_empty():
		return
	var marks: Array = Tracks.marks(t)
	for i in marks.size():
		var q: Vector2i = marks[i][0]
		var dir: Vector2 = marks[i][1]
		var c := (Vector2(q) + Vector2(0.5, 0.5)) * T
		if not view_r.has_point(c):
			continue
		var side := Vector2(-dir.y, dir.x) * 2.5
		var a := 0.7 - 0.06 * float(i)
		for k in 2:
			var p := (c + side * (1.0 if k == 0 else -1.0) + dir * (2.0 if k == 0 else -2.0)).round()
			draw_rect(Rect2(p, Vector2(2, 2)), Color(PRINT.r, PRINT.g, PRINT.b, a))
			draw_rect(Rect2(p + dir.round() * 2.0, Vector2(1, 1)), Color(PRINT.r, PRINT.g, PRINT.b, a * 0.8))


## A water drop, its top-left at `at`, in `water`.
func _drop(at: Vector2, water: Color) -> void:
	for y in DROP.size():
		var row: String = DROP[y]
		for x in row.length():
			var ch := row[x]
			if ch == ".":
				continue
			draw_rect(Rect2(at + Vector2(x, y), Vector2(1, 1)), DROP_LINE if ch == "o" else (DROP_SHINE if ch == "w" else water))


## Blight on a crop: withered brown patches with dark rot spots (0.69.1: dark brown), 3 at the first touch, up to
## 14 as it nears the end, each a little leaf-shaped clump (so it reads as sick plants, not a mark).
func _blight(r: Rect2, per_mille: int, h: int) -> void:
	var n := 3 + int(11.0 * clampf(float(per_mille) / 1000.0, 0.0, 1.0))
	for i in n:
		var hh := _hash(h + i * 131, i * 17 + 3)
		var at := (r.position + Vector2(3 + hh % maxi(1, int(r.size.x) - 7), 3 + (hh >> 7) % maxi(1, int(r.size.y) - 7))).round()
		draw_rect(Rect2(at + Vector2(-1, 0), Vector2(4, 2)), BLIGHT_WILT)
		draw_rect(Rect2(at + Vector2(0, -1), Vector2(2, 4)), BLIGHT_WILT)
		draw_rect(Rect2(at, Vector2(2, 2)), BLIGHT_RUST)
		draw_rect(Rect2(at + Vector2(1 if hh % 2 == 0 else 0, 1), Vector2(1, 1)), BLIGHT_DARK)
