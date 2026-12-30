extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## The chore board (0.38 playtest, playtest: "on each hut, a list of chores outside with when
## they need doing that I can read"). Tap a hut: its household's board.
##
## 0.43 (playtest: "limit it to: What needs doing right now / What needs doing in the future...
## tie this back to the intent/priority/etc base mechanics"): two lists, Now and Later, read
## from sim/systems/chore_list.gd, which asks the same job rules the villagers act on (the
## herd's milk and eggs, the fields' sow/tend/harvest grouped across fields, a fire under
## the villagers' own refuelling threshold). Who is at a chore now comes from the claims
## (systems/claims.gd); who did one last from the event log, counting only the household (and
## the player) at its own animals and fields. Then the household's priorities, and the table.
## Nothing here is saved or changes anything.
##
## `rows(world, defs, place_id)` -> [[kind, text, colour, picture?, chore?]], kind "head" or
## "row"; `picture` is a view/pictures.gd key; `chore` (a ChoreList id) marks a line the
## player may ask a housemate to see to (their own household's board only).

const Clock := preload("res://sim/core/clock.gd")
const DoingWords := preload("res://view/doing_words.gd")   # 0.72: "digging", not "diging"
const Places := preload("res://sim/systems/places.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Soil := preload("res://sim/systems/soil.gd")   # 0.70: a field's heart
const Livestock := preload("res://sim/systems/livestock.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Needs := preload("res://sim/systems/needs.gd")   # 0.39: Comfort's stage on the board
const ChoreList := preload("res://sim/systems/chore_list.gd")
const EventText := preload("res://view/event_text.gd")
const Palette := preload("res://view/palette.gd")
const FeedWords := preload("res://view/feed_words.gd")   # 0.54.2: the herd's feed
const Buildings := preload("res://sim/systems/buildings.gd")   # 0.58: where things are kept

const LOOK_BACK_DAYS := 6        # how far back the log is read for who did what
const WANTS := ChoreList.WANTS   # (moved to the sim in 0.43: the AI answers them)

## Each want's picture (0.39). "food" is the household's most plentiful food, found on the day.
const WANT_PICTURES := {"fuel": "item:firewood", "water": "item:water", "fields": "field:", "beds": "structure:hut",
		"keep": "spell:keep", "arms": "item:spear", "clothes": "item:wool_cloak", "garments": "item:wool_tunic", "pen": "structure:pen", "hemp": "item:hemp_stalks", "write": "item:written_plan"}   # (0.54: textiles; 0.57: another pen)


static func rows(world, defs, place_id: String) -> Array:
	var out := []
	var area := Places.area(world, place_id)
	if area.size == Vector2i.ZERO:
		return out
	var log := _who_did(world, defs, place_id)
	var people := Priorities.members(world, place_id)
	var mine: bool = Places.home_id(world, world.pc_entity()) == place_id
	out.append(["head", "Now", Palette.MUTED])
	var promised := ChoreList.promise_line(world, defs, place_id)   # 0.45: a hand you promised, first
	if promised != "":
		out.append(["row", promised, Palette.HEARTH])
	var now: Array = ChoreList.now(world, defs, place_id)
	if now.is_empty() and promised == "":
		out.append(["row", "Nothing needs doing just now.", Palette.GOOD])
	for c in now:
		var on: Array = ChoreList.on_it(world, defs, place_id, c)
		var colour: Color = Palette.TEXT if not on.is_empty() else (Palette.DANGER if String(c.tone) == "late" else Palette.HEARTH)
		out.append(["row", String(c.text) + _on_words(world, c, on), colour, String(c.get("pic", "")), String(c.id) if mine and bool(c.get("ask", true)) else ""])
	var rain := ChoreList.rain_note(world, defs, area)   # 0.45: rain waters the fields
	if rain != "":
		out.append(["row", rain, Palette.GOOD, "field:"])
	var later: Array = ChoreList.later(world, defs, place_id)
	if not later.is_empty():
		out.append(["head", "Later", Palette.MUTED])
		for c in later:
			var by := _by(world, log, _log_key(c))
			out.append(["row", String(c.text).trim_suffix(".") + ((" (last: %s)." % by) if by != "" else "."), Palette.MUTED, String(c.get("pic", ""))])
	_feed(world, defs, place_id, out)   # 0.54.2
	_wants(world, defs, place_id, mine, out)
	_project(world, defs, place_id, out)   # 1.0
	_trade(world, defs, place_id, out)   # 0.88
	_plantings(world, defs, place_id, out)   # 0.54
	_feast(world, defs, place_id, people, out)   # 0.39
	_share(world, defs, people, out)   # 0.50
	kept(world, defs, place_id, out)   # 0.58
	return out


## 0.58 (playtest: "I currently have to check three or four buildings to find something
## specific"): where each kind of thing is kept at home, a row a store, the crafts' stores
## first (Buildings.kept_where). Nothing for a home with one store.
static func kept(world, defs, place_id: String, out: Array) -> void:
	var area := Places.area(world, place_id)
	var rows: Array = Buildings.kept_where(world, defs, area)
	if rows.size() < 2:
		return
	out.append(["head", "Where things are kept", Palette.MUTED])
	for r in rows:
		var s: Dictionary = r[0]
		var label := String(defs.get_def("structures", s.type).label)
		out.append(["row", "%s (%s): %s." % [label, _where(area, s), String(r[1])], Palette.TEXT if not s.storage.is_empty() else Palette.MUTED, "structure:" + String(s.type)])


## 0.50 (sim/systems/share.gd): who carries the house and who has been idle, by the
## household's own reckoning. Nothing when everyone pulls their weight.
static func _share(world, defs, people: Array, out: Array) -> void:
	var Share = load("res://sim/systems/share.gd")
	var carry := []
	var idle := []
	for e in people:
		var st: Dictionary = Share.status(world, defs, e)
		match String(st.get("state", "")):
			"carries":
				carry.append("you" if e.id == world.pc else e.name)
			"idle":
				idle.append("you" if e.id == world.pc else e.name)
	if carry.is_empty() and idle.is_empty():
		return
	out.append(["head", "The work", Palette.MUTED])
	if not carry.is_empty():
		out.append(["row", "Carrying the house: %s." % _list(carry), Palette.GOOD])
	if not idle.is_empty():
		out.append(["row", "Idle lately, and the household has noticed: %s." % _list(idle), Palette.HEARTH])


## " Hale is milking." / " You and Hale are at it." / "": who is at a chore now.
static func _on_words(world, c: Dictionary, on: Array) -> String:
	if on.is_empty():
		return ""
	var names := on.map(func(e): return "you" if e.id == world.pc else e.name)
	var who: String = _cap(_list(names))
	var verb := _doing(String(c.text))
	return " %s %s %s." % [who, "is" if names.size() == 1 and names[0] != "you" else "are", verb]


## "Milk the goats: 3 ready." -> "milking"; a chore's first word as what someone is doing.
static func _doing(text: String) -> String:
	var w := text.get_slice(" ", 0).to_lower().trim_suffix(":")
	match w:
		"top", "light":
			return "seeing to it"
		"set":
			return "setting them"
		"cut":
			return "cutting it"
	return DoingWords.verb(w) if w != "" else "at it"


## The log key that says who last did what a Later line is about.
static func _log_key(c: Dictionary) -> String:
	var id := String(c.id)
	if id.begins_with("yield:"):
		return id
	if id == "tend":
		return "field"
	if id == "fire":
		return "fire"
	return ""


## 0.40: the home's purposeful buildings are described on their own sheets now (0.43: the
## board is for chores).


## 0.39: the home's last feast, and whether anyone is wanting for more (systems/comfort.gd).
static func _feast(world, defs, place_id: String, people: Array, out: Array) -> void:
	var Comfort = load("res://sim/systems/comfort.gd")
	var nid: String = Comfort.need_id(defs)
	if nid == "" or people.is_empty():
		return
	var last: int = Comfort.last_feast(world, place_id)
	var wanting := []
	for e in people:
		if not Needs.stage_of(defs, e, nid).is_empty():
			wanting.append("you" if e.id == world.pc else e.name)
	if last < 0 and wanting.is_empty():
		return
	out.append(["head", "The table", Palette.MUTED])
	out.append(["row", ("Last feast: %s." % _ago(world, last)) if last >= 0 else "No feast here yet.", Palette.TEXT])
	if not wanting.is_empty():
		out.append(["row", "Wanting for more: %s. A feast at the hearth would cheer them." % _list(wanting), Palette.HEARTH])


# --- who did what, lately -------------------------------------------------------------------

## Who last did each kind of chore at `place_id`, from the log: {key: [who, t]}. Only the
## household and the player count, and animal work only on this place's own animals (0.43:
## a Brackenford drover caring for Brackenford's goats read as caring for the homestead's,
## because the key was the animal's kind alone).
static func _who_did(world, defs, place_id: String) -> Dictionary:
	var out := {}
	var since: int = world.time - LOOK_BACK_DAYS * Clock.DAY
	var yields := {}
	for kind in defs.ids("animals"):
		var pid := Livestock.process_for(defs, kind, "yield")
		if pid != "":
			yields[pid] = kind
	var ours := {world.pc: true}
	for e in Priorities.members(world, place_id):
		ours[e.id] = true
	var area := Places.area(world, place_id)
	var fires := {}
	for f in Places.fires_in_use(world, defs, area):
		fires[int(f.id)] = true
	var fields := {}
	for f in Farming.fields_in(world, defs, area):
		fields[int(f.id)] = true
	for i in range(world.events.size() - 1, -1, -1):
		var ev: Dictionary = world.events[i]
		if int(ev.t) < since:
			break
		var who: Array = ev.who
		if who.is_empty() or not ours.has(int(who[0])):
			continue
		var k := ""
		match String(ev.kind):
			"tended":
				var fid := int(ev.data.get("field", -1))
				if fields.has(fid):
					k = "field"
					if not out.has("field:%d" % fid):
						out["field:%d" % fid] = [int(who[0]), int(ev.t)]
			"fed_fire":
				if fires.has(int(ev.data.get("fire", -1))):
					k = "fire"
			"made":
				var pid := String(ev.data.get("process", ""))
				var worker = world.entities.get(int(who[0]))
				if yields.has(pid) and worker != null and Places.home_id(world, worker) == place_id:   # (the made event names no animal: the worker's own home's)
					k = "yield:%s" % String(yields[pid])
		if k != "" and not out.has(k):
			out[k] = [int(who[0]), int(ev.t)]
	return out


static func _by(world, log: Dictionary, k: String) -> String:
	if k == "" or not log.has(k):
		return ""
	var who: int = log[k][0]
	var name: String = "you" if who == world.pc else EventText._name(world, who)
	return "%s, %s" % [name, _ago(world, int(log[k][1]))]


static func _ago(world, t: int) -> String:
	var h: int = (int(world.time) - t) / Clock.HOUR
	if h < 1:
		return "just now"
	if h < 24:
		return "%d hour%s ago" % [h, "" if h == 1 else "s"]
	var d: int = h / 24
	return "yesterday" if d == 1 else "%d days ago" % d


static func _in(hours: float) -> String:
	if hours < 1.0:
		return "within the hour"
	if hours < 24.0:
		return "in %d hour%s" % [roundi(hours), "" if roundi(hours) == 1 else "s"]
	var d := roundi(hours / 24.0)
	return "tomorrow" if d == 1 else "in %d days" % d


# --- a field's own line (a tap on the field) ---------------------------------------------------

## One field's line, for a tap on the field itself: [kind, text, colour, picture].
static func field_line(world, defs, f: Dictionary) -> Array:
	var place := String(world.map.place_at(Vector2i(int(f.pos[0]), int(f.pos[1]))).get("id", ""))
	var area: Rect2i = Places.area(world, place) if place != "" else Rect2i(Vector2i(int(f.pos[0]), int(f.pos[1])), Vector2i.ONE)
	var fields: Array = Farming.fields_in(world, defs, area) if place != "" else [f]
	var n := fields.find(f)
	var row := _field_words(world, defs, area, fields if n >= 0 else [f], maxi(n, 0), _who_did(world, defs, place) if place != "" else {})
	var crop := Farming.crop_of(f)
	var held: String = load("res://sim/systems/blight.gd").ground_words(defs, f)   # 1.5
	if held != "":
		row[1] = String(row[1]) + " " + held
	row[1] = String(row[1]) + " Ground: %s." % Soil.words(f)   # 0.70 (systems/soil.gd): the field's heart
	row.append("field:" if crop.is_empty() else ("field:failed" if String(crop.get("failed", "")) != "" else "crop:" + String(crop.id)))
	return row


static func _field_words(world, defs, area: Rect2i, fields: Array, n: int, log: Dictionary) -> Array:
	var f: Dictionary = fields[n]
	var name := ("Field %d (%s)" % [n + 1, _where(area, f)]) if fields.size() > 1 else "The field"
	var crop := Farming.crop_of(f)
	var by := _by(world, log, "field:%d" % int(f.id))
	if crop.is_empty():
		var sow := ""
		var later := ""
		for pid in Farming.sow_processes(defs):
			if Farming.in_season(world, defs, pid):
				sow = String(defs.get_def("processes", pid).label).to_lower()
				break
			elif later == "":
				var seasons: Array = defs.get_def("processes", pid).get("requires", {}).get("season", [])
				later = String(seasons[0]) if not seasons.is_empty() else ""
		if sow != "":
			return ["row", "%s is bare: %s now." % [name, sow], Palette.HEARTH]
		return ["row", "%s is bare%s." % [name, (": nothing to sow until " + later) if later != "" else ""], Palette.MUTED]
	var what := Farming.label(defs, String(crop.id))
	if String(crop.get("failed", "")) != "":
		return ["row", "%s: the %s died (%s). Clear it to sow again." % [name, what, String(crop.failed)], Palette.DANGER]
	if Farming.is_ripe(defs, crop):
		return ["row", "%s: the %s %s ripe. Harvest it." % [name, what, Farming.is_are(defs, String(crop.id))], Palette.HEARTH]
	if int(crop.get("blight", 0)) > 0:   # 0.50 (systems/blight.gd)
		return ["row", "%s: the %s has %s." % [name, what, load("res://sim/systems/blight.gd").words(crop)], Palette.DANGER]
	if Farming.tending_due(world, defs, crop):
		return ["row", "%s: the %s wants tending now.%s" % [name, what, (" Last tended by %s." % by) if by != "" else ""],
				Palette.DANGER if int(crop.get("neglect", 0)) > 0 else Palette.HEARTH]
	var due_h: float = float(Farming.due_at(world, defs, crop) - Clock.DAY - world.time) / float(Clock.HOUR)   # 0.45: the rain's watering counts
	var tended := (("tended by " + by) if by != "" else "tended") + (", watered by the rain" if Farming.watered_by_rain(world, defs, crop) else "")
	return ["row", "%s: the %s, %s. Tending again %s; ripe in about %d days." % [name, what,
			tended, _in(due_h), ceili(Farming.days_to_ripe(defs, crop))], Palette.GOOD]


## 0.54.2 (view/feed_words.gd): how long the feed put by lasts the herd, and from late summer
## through winter what the winter wants against what is in.
static func _feed(world, defs, place_id: String, out: Array) -> void:
	var d: Array = FeedWords.days(world, defs, place_id)
	if String(d[0]) == "":
		return
	var pic := "item:" + String(Livestock.feed_pools(world, defs, place_id).pools[0].items[0])
	out.append(["head", "The animals' feed", Palette.MUTED])
	out.append(["row", "At home: %s." % String(d[0]), d[1], pic])
	var w: Array = FeedWords.winter(world, defs, place_id)
	if String(w[0]) != "":
		out.append(["row", String(w[0]), w[1], pic])


# --- the household's priorities ---------------------------------------------------------------

static func _wants(world, defs, place_id: String, mine: bool, out: Array) -> void:
	var ws: Array = ChoreList.wants(world, defs, place_id)
	if ws.is_empty():
		return
	out.append(["head", "The household is seeing to", Palette.MUTED])
	for c in ws:
		var k := String(c.k)
		var pri: Dictionary = c.pri
		var on := ChoreList.on_it(world, defs, place_id, c).filter(func(e): return e.id != world.pc).map(func(e): return e.name)
		var have := ""
		if pri.has("have") and pri.has("want") and k == "food":
			have = " (%d%% of it put by)" % roundi(100.0 * float(pri.have) / maxf(1.0, float(pri.want)))
		elif pri.has("have") and pri.has("want"):
			have = " (%d of %d)" % [roundi(float(pri.have)), roundi(float(pri.want))]
		var pic := String(WANT_PICTURES.get(k, ""))
		if k == "building" and defs.has("structures", String(pri.get("type", ""))):   # 0.40
			pic = "structure:" + String(pri.type)
		if k == "food":
			pic = _most_food(defs, Places.stock(world, defs, Places.area(world, place_id)))
		out.append(["row", "%s%s: %s." % [String(c.text), have, ("%s on it" % ", ".join(on)) if not on.is_empty() else "nobody on it just now"],
				Palette.TEXT if not on.is_empty() else Palette.HEARTH, pic, String(c.id) if mine else ""])


## 0.88 (sim/systems/rounds.gd): trade with the neighbours: one of the household away trading, or
## what it lacks and who in reach has it to spare.
## 1.0 (sim/systems/projects.gd): what the village is working toward once its chores are done.
static func _project(world, defs, place_id: String, out: Array) -> void:
	var line: String = load("res://sim/systems/projects.gd").words(world, defs, place_id)
	if line != "":
		out.append(["head", "Project", Palette.MUTED])
		out.append(["row", line, Palette.TEXT])


static func _trade(world, defs, place_id: String, out: Array) -> void:
	var line: String = load("res://sim/systems/rounds.gd").board_line(world, defs, place_id)
	if line != "":
		out.append(["head", "Trade", Palette.MUTED])
		out.append(["row", line, Palette.TEXT])


## 0.54 (sim/systems/saplings.gd): what the household has growing about home, and what it means
## to plant (berry bushes where the thickets are few, the felled woods replanted).
static func _plantings(world, defs, place_id: String, out: Array) -> void:
	var Saplings = load("res://sim/systems/saplings.gd")
	var c: Dictionary = Saplings.count_about(world, defs, place_id)
	var wt: Dictionary = Saplings.want(world, defs, place_id)
	var fruit: Array = load("res://sim/systems/orchard.gd").cfg(defs).kinds.keys()   # 1.5
	if int(c.young_berries) + int(c.young_woods) == 0 and wt.is_empty() and fruit.all(func(f): return int(c["young_" + f]) == 0):
		return
	out.append(["head", "Planting", Palette.MUTED])
	if int(c.young_berries) > 0:
		out.append(["row", "%d young berry bush%s growing about home." % [int(c.young_berries), "" if int(c.young_berries) == 1 else "es"], Palette.TEXT, "structure:young_bush"])
	if int(c.young_woods) > 0:
		out.append(["row", "%d young tree%s growing about home." % [int(c.young_woods), "" if int(c.young_woods) == 1 else "s"], Palette.TEXT, "structure:young_tree"])
	for f in fruit:   # 1.5 (systems/orchard.gd)
		var young := int(c["young_" + f])
		if young > 0:
			var type := String(Saplings.cfg(defs).kinds[f].type)
			out.append(["row", "%d %s%s growing about home." % [young, String(defs.get_def("structures", type).label).to_lower(), "" if young == 1 else "s"], Palette.TEXT, "structure:" + type])
	# 0.54.1: what the household wants (Saplings.target: its eating, its hearths, its ways), and what wants tending
	if String(wt.get("kind", "")) == "berries":
		out.append(["row", "Too few berry thickets about home for the household: bushes to plant, in spring.", Palette.HEARTH, "structure:young_bush"])
	elif String(wt.get("kind", "")) == "woods":
		out.append(["row", "Too few trees about home for its hearths and work: saplings to plant, in spring.", Palette.HEARTH, "structure:young_tree"])
	elif String(wt.get("kind", "")) in fruit:
		out.append(["row", "Room for more %s about home: grafts to plant, in spring." % (String(defs.get_def("terrain", String(defs.get_def("structures", String(wt.type)).grows.into)).label) + "s").to_lower(), Palette.HEARTH, "structure:" + String(wt.type)])
	var late := 0
	for s in Saplings.of_home(world, defs, place_id):
		if Saplings.overdue_days(world, defs, s) > 0.0 and Saplings.wants_tending(world, defs, s):
			late += 1
	if late > 0:
		out.append(["row", "%s past its time for tending: it grows slowly and may wither." % ("One is" if late == 1 else "%d are" % late), Palette.DANGER, "structure:young_bush"])


## The food a household has most of, as a picture key ("item:dried_berries"), or "".
static func _most_food(defs, stacks: Array) -> String:
	var best := ""
	var most := 0
	var by := {}
	for st in stacks:
		if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			by[st.item] = int(by.get(st.item, 0)) + int(st.qty)
	var ids: Array = by.keys()
	ids.sort()
	for id in ids:
		if int(by[id]) > most:
			most = int(by[id])
			best = String(id)
	return ("item:" + best) if best != "" else ""


## "to the north-west": where a field lies from the middle of home.
static func _where(area: Rect2i, s: Dictionary) -> String:
	return Places.bearing(area, Vector2i(int(s.pos[0]), int(s.pos[1])))   # (0.45: in the sim, for the offers too)


static func _list(names: Array) -> String:
	if names.size() <= 1:
		return "".join(names)
	return Words.and_list(names)


static func _cap(s: String) -> String:
	return s if s.is_empty() else s.substr(0, 1).to_upper() + s.substr(1)
