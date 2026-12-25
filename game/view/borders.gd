extends RefCounted
## 0.72: every village's ground outlined, borders the way a map of kingdoms draws them (playtest:
## "Other villages areas outlined too... yes. Let's get some civ culture war type shit going on").
## View only. Each map place (Places.area: the map's rect grown over what its household builds)
## has a colour of its own; the player's home keeps the parchment it had before. The main map
## (MapView._draw_home_line) and the land map (Minimap._draw_home) read the same colours and the
## same rule for which villages show.
##
## Which show (`shown`): the land map's rule for a place's name (the middle of its area seen,
## Explore.seen_in), and the player's home always. Bands' camps (Places.is_group_home) never: they
## aren't map places and have no ground of their own.
##
## The colour (`colour_of`): from the place's id alone, a pick of BANNERS by the id's hash; a
## place whose pick an earlier place in the map's order already holds takes the next one free,
## so neighbours never share a colour while there are banners to go round. Every place is given
## one, the home too, so another village's colour doesn't change when the player moves house;
## the home is simply drawn in HOME instead. With more places than banners, the rest keep their
## hash's pick.

const Places := preload("res://sim/systems/places.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Culture := preload("res://sim/systems/culture.gd")   # 0.78: each village's border (its reach past its ground)

## Strong colours that read over grass, forest, water and village earth: no greens (the land is
## green), no parchment (that is home's), none too dark for the forest.
const BANNERS := [
	Color("e0383f"),   # crimson
	Color("3f74e6"),   # royal blue
	Color("f28c28"),   # orange
	Color("a554e0"),   # violet
	Color("2ec6dc"),   # sky
	Color("e64aa6"),   # magenta
	Color("f2d22e"),   # gold
	Color("8e9cff"),   # periwinkle
	Color("ff7f6e"),   # coral
	Color("c2547a"),   # mulberry
]
const HOME := Color(1.0, 0.95, 0.8)   # the player's home: parchment, as it was drawn first

static var _memo_key := ""
static var _memo := {}


## The colour each map place is drawn in (place id -> Color), the home's banner included.
static func colours(world) -> Dictionary:
	var ids := PackedStringArray()
	for p in world.map.places:
		ids.append(String(p.id))
	var key := ",".join(ids)
	if key == _memo_key:
		return _memo
	var out := {}
	var taken := {}
	for id in ids:
		var at := absi(id.hash()) % BANNERS.size()
		var pick := at
		for k in BANNERS.size():
			if not taken.has((at + k) % BANNERS.size()):
				pick = (at + k) % BANNERS.size()
				break
		taken[pick] = true
		out[id] = BANNERS[pick]
	_memo_key = key
	_memo = out
	return out


## A place's border colour: its banner, or HOME for the player's home.
## 0.78: a quarter is drawn in the colours of the village that took it in.
static func colour_of(world, id: String, home: String) -> Color:
	var of := Culture.quarter_of(world, id)
	if of != "" and of != id:
		id = of
	if id == home:
		return HOME
	return colours(world).get(id, BANNERS[absi(id.hash()) % BANNERS.size()])


## The map places whose ground may be drawn: [{id, area, label, border}] in the map's order (0.78:
## `border` is its ground grown by its reach, sim/systems/culture.gd; the area itself with none). `b` is
## Explore.grid (passed in by a caller that has it already).
static func shown(world, defs, home: String, b := PackedByteArray()) -> Array:
	if b.is_empty():
		b = Explore.grid(world, defs)
	var out := []
	for p in world.map.places:
		var id := String(p.id)
		var a: Rect2i = p.area
		if Places.is_group_home(id) or a.size == Vector2i.ZERO:
			continue
		if id != home and not Explore.seen_in(b, world.map, a.position + a.size / 2):
			continue
		out.append({"id": id, "area": a, "label": Places.label(world, id), "border": Culture.shown_border(world, id)})   # 0.78: the border, the area when it has no reach (0.96: pushed back where a neighbour's meets it)
	return out


## 0.85 (the designer: "wildling bands need an influence border like villages, they just don't get a
## land border, and it never grows. that way you can tell what is and isn't 'band ground'"): every
## camping band whose camp has been seen, [{id, area, label, border, band}]: `id` the band's home id
## (Places.GROUP_HOME + its id, so a band the player is of reads as home), `area` its camp, `border`
## its ground (Places.band_ground: the camp and the outskirts it claims, a fixed reach), drawn as a
## village's influence is (the dotted line, in a banner of its own by its id) and never a land line.
static func bands_shown(world, defs, b := PackedByteArray()) -> Array:
	var out := []
	var Bands = Lazy.l("res://sim/systems/bands.gd")
	for g in Bands.bands(world, defs):
		if g.pos == null or g.ai.has("trip"):
			continue
		if b.is_empty():
			b = Explore.grid(world, defs)
		if not Explore.seen_in(b, world.map, Vector2i(g.pos)):
			continue
		out.append({"id": Places.GROUP_HOME + str(g.id), "area": Places.camp_rect(g), "label": String(g.name), "border": Places.band_ground(g), "band": true})
	return out

