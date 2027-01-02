extends RefCounted
## 1.7 (explore_tabs, explore_rumours; the designer: "add some tabs to show the different kinds of exploration
## destinations. Group known ruins and rumours of ruins into a single 'ruins' tab"): where an exploring band could go
## (sim/systems/explore_trip.gd `targets`), a tab for each kind of place: Ruins (what somebody raised), Caves (what
## nobody did: `natural` on the site), Lands (beyond the gates). Each place with its own picture, the walk there, and
## how many searches it has left; one only heard of has the map's own question mark in place of that, true or not:
## nothing here knows which (the known first, then those, nearest first). A tap sets the trip, or moves the band set.

const Trip := preload("res://sim/systems/trip.gd")
const Palette := preload("res://view/palette.gd")
const Pictures := preload("res://view/pictures.gd")

const TABS := [["ruins", "Ruins", "You know of no ruins to go to."], ["caves", "Caves", "You know of no caves to go to."], ["lands", "Lands", "You know of no way out to another land."]]

var m   # view/main.gd
var tab := "ruins"   # the last looked at, for the session


func _init(main) -> void:
	m = main


static func kind_of(defs, t: Dictionary) -> String:
	if t.has("far") or t.has("days"):
		return "lands"
	return "caves" if bool(defs.get_def("structures", String(t.get("st", ""))).get("natural", false)) else "ruins"


func _picture(id: String) -> Texture2D:
	return Pictures.stat("realm") if id == "lands" else Pictures.of(m.defs, "structure:" + ("cave" if id == "caves" else "ruin"))


func draw(moving: bool) -> void:
	var defs = m.defs
	var world = m.world
	var pc = world.pc_entity()
	var by := {}
	for t in Trip.targets(world, defs, pc, "explore"):
		var id := kind_of(defs, t)
		if not by.has(id):
			by[id] = []
		by[id].append(t)
	if not by.has(tab):
		for row in TABS:
			if by.has(row[0]):
				tab = row[0]
				break
	m.sheet.tab_bar(TABS.map(func(row): return {"id": row[0], "word": row[1], "icon": _picture(row[0]), "why": "" if by.has(row[0]) else row[2],
			"act": func():
				tab = row[0]
				m._open_trip_targets("explore", moving)}), tab)
	var rows: Array = by.get(tab, [])
	rows.sort_custom(func(a, b):
		if a.has("rumour") != b.has("rumour"):
			return b.has("rumour")
		if int(a.d) != int(b.d):
			return int(a.d) < int(b.d)
		return int(a.x) < int(b.x) if int(a.x) != int(b.x) else int(a.y) < int(b.y))
	if rows.any(func(t): return t.has("rumour")):
		m.sheet.note("Only heard of: it may not be there.", Palette.TEXT, Pictures.rumour())
	elif rows.is_empty():
		m.sheet.note("You know of nowhere to explore.", Palette.TEXT)
	for t in rows:
		_row(t, pc, moving)


func _row(t: Dictionary, pc, moving: bool) -> void:
	var defs = m.defs
	var to := String(t.to)
	var chips := [m._trip_walk(t, "explore")]
	if t.has("rumour"):
		chips.append({"icon": Pictures.rumour(), "text": "", "tone": ""})
	elif t.has("left"):
		chips.append({"id": "store", "text": str(int(t.left)), "tone": ""})
	if t.has("days"):
		chips.append({"id": "time", "text": "%dd" % (2 * int(t.days) + Trip.STAY_DAYS), "tone": ""})
	var here := false
	var why := ""
	if moving:
		here = to == String(Trip.state(Trip.band_of(m.world, pc)).get("to", ""))
		why = "" if here else Trip.where_refusal(m.world, defs, pc, to)
		if here:
			chips.append({"text": "now", "tone": "good"})
	else:
		why = Trip.set_refusal(m.world, defs, pc, "explore", to)
	var more := "Only heard of: it may not be there."
	if t.has("left"):
		more = "It can be searched %d more time%s." % [int(t.left), "" if int(t.left) == 1 else "s"]
	elif t.has("days"):
		more = "Beyond the gate: there and back %d days. You see them off at the gate." % (2 * int(t.days) + Trip.STAY_DAYS)
	m.sheet.compact({"icon": Pictures.stat("realm") if t.has("days") or not t.has("st") else Pictures.of(defs, "structure:" + (String(t.st) if String(t.st) != "" else "ruin")),
			"words": m._cap(String(t.nm)), "chips": chips, "enabled": why == "", "note": why, "note_colour": Palette.WHY, "sub": why if why != "" else more,
			"act": func():
				if moving:
					if here or m._command({"type": "trip_where", "to": to}):
						m._open_band()
				elif m._command({"type": "trip_set", "k": "explore", "to": to}):
					m._trip_stand_in = -1
					m._open_band()})
