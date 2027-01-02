extends RefCounted
## Flags on the map (0.67 "Bands"; the designer: "long-press the minimap to place a flag with a
## short note, like 'Left raft here'", then "tap to read or delete; the flag also shows on the big
## map as a small pennant with its note. No colours, no edge arrow").
##
## A flag is the player's own mark on the land: a tile and a few words. It is the household's (the
## line's, like the explored map: a new character after a skip still has them), kept on the
## homestead entity's `ai.flags` as [{id, x, y, note, t}] (whole numbers and words: no format
## change; a world from before has none). Commands `flag {x, y, note}` and `unflag {id}`; nothing
## in the simulation reads them, and nobody else places them. The flags of what the player said yes
## to (`asked`, below) are worked out, never kept.
##
## 0.94 (the designer: "i lost yara's map vision but kept her flags, probably shouldn't have those
## either"): a flag is the character's who placed it, `by` (their id) on it. `all` and everything that
## reads it (the minimap, the big map, the 40, `unflag`) see only the player's own, so a new character
## (or an heir) starts with none; the one before's stay in the list, unseen: kept, not lost. A flag
## from before has no `by`: `claim` (once, at load: Codec.from_dict) gives it to whoever was the
## player when it was placed (the first new_character or succeeded after its time names who was, else
## the world's player). A land's file left before is claimed as it is loaded, by its own log.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")

const MOST := 40          # flags kept at once
const NOTE_MOST := 40     # letters in a note
const NONE := []


static func _home(world):
	return world.entities.get(int(world.homestead))


## Every flag of the player's, oldest first (a copy of none when there are none). 0.94: their own
## (`by`); the list itself when every flag is theirs (no copy on the screen's frames).
static func all(world) -> Array:
	var h = _home(world)
	if h == null:
		return NONE
	var list: Array = h.ai.get("flags", NONE)
	for f in list:
		if not _mine(world, f):
			return list.filter(func(g): return _mine(world, g))
	return list


## 0.94: a flag of the player's: placed by them (one with no `by` is unclaimed, from an older save
## before `claim`: anyone's).
static func _mine(world, f: Dictionary) -> bool:
	return int(f.get("by", world.pc)) == int(world.pc)


## 0.94: every flag kept, the player's and those of the characters before (the save's list).
static func kept(world) -> Array:
	var h = _home(world)
	return NONE if h == null else h.ai.get("flags", NONE)


## 0.94: once a world, at load: each flag with no `by` given to who was the player when it was placed.
## The number claimed.
static func claim(world) -> int:
	var h = _home(world)
	if h == null or not h.ai.has("flags"):
		return 0
	var list: Array = h.ai.flags
	if list.all(func(f): return f.has("by")):
		return 0
	var changes := []   # [t, the one who was the player until then]
	for ev in world.events:
		if (ev.kind == "new_character" or ev.kind == "succeeded") and ev.who.size() >= 2:
			changes.append([int(ev.t), int(ev.who[1])])
	var n := 0
	var out := []
	for f in list:
		if f.has("by"):
			out.append(f)
			continue
		var by := int(world.pc)
		for c in changes:
			if int(c[0]) > int(f.get("t", 0)):
				by = int(c[1])
				break
		out.append({"by": by, "id": int(f.id), "note": String(f.note), "t": int(f.get("t", 0)), "x": int(f.x), "y": int(f.y)})   # (keys in sorted order, as `place` writes them)
		n += 1
	h.ai["flags"] = out
	return n


## A note as kept: one line, no control letters, trimmed, at most NOTE_MOST letters.
static func clean(note: String) -> String:
	var out := ""
	for ch in note:
		var c := ch.unicode_at(0)
		out += " " if c < 32 or c == 127 else ch
	out = " ".join(out.split(" ", false)).strip_edges()
	return out.substr(0, NOTE_MOST).strip_edges()


## Why a flag can't go there ("" if it can).
static func refusal(world, x: int, y: int, note: String) -> String:
	if _home(world) == null:
		return "There's no household to keep it."
	if not world.map.in_bounds(Vector2i(x, y)):
		return "That's off the map."
	if clean(note) == "":
		return "Write a few words for it."
	if all(world).size() >= MOST:
		return "That's %d flags already: take one away first." % MOST
	return ""


## Puts a flag at (x, y) with its note. Returns its id, or -1 if refused.
static func place(world, x: int, y: int, note: String) -> int:
	if refusal(world, x, y, note) != "":
		return -1
	var h = _home(world)
	var list: Array = h.ai.get("flags", []).duplicate(true)
	var id := 1
	for f in list:   # (over every character's: ids stay unique in the one list)
		id = maxi(id, int(f.id) + 1)
	list.append({"by": int(world.pc), "id": id, "note": clean(note), "t": int(world.time), "x": x, "y": y})   # (keys in a sorted order: a save's text is the same before and after loading; 0.94: `by`, whose it is)
	h.ai["flags"] = list
	return id


## Takes a flag away. False if there was none with that id. The key goes with the last one.
static func remove(world, id: int) -> bool:
	var h = _home(world)
	if h == null:
		return false
	var list: Array = h.ai.get("flags", [])
	for i in list.size():
		if int(list[i].id) == id and _mine(world, list[i]):   # 0.94: only the player's own
			list = list.duplicate(true)
			list.remove_at(i)
			if list.is_empty():
				h.ai.erase("flags")
			else:
				h.ai["flags"] = list
			return true
	return false


static func by_id(world, id: int) -> Dictionary:
	for f in all(world):
		if int(f.id) == id:
			return f
	return {}


# --- the flags of what the player said yes to ---------------------------------------------------------

## The flags of what the player has said yes to (playtest: "people want me to build shit and I can't
## find it, if I accept a request put a flag on the minimap as well as the main map"). Worked out from
## the promise or pledge as it stands, never kept: each shows while the word is open and is gone the
## moment it is kept, broken, released or lapses, follows the plan or the person it is about (someone
## in sight where they stand, else their home), and is no flag of the player's (`all`, their 40, the
## `unflag` command and the save are untouched). [{id (ASKED_ID down), x, y, note, t, ask: 1}]:
##  - the promise of a hand with someone's plan or field (offers.gd): the plan's or field's middle;
##  - the pledge of an ask (asks.gd): the sick or hurt one, or the first of a quarrel;
##  - the pledge of a service (services.gd): the patient, the plan, the threat, else the village;
##  - "I'll come" to a call to defend (defend.gd), until it is judged: where those called wait;
##  - a task from an employer or a band's leader (requests.gd): the one it is handed to;
##  - in the tutorial dream (1.7), what its step asks for on the ground (dreaming.gd `spot`).
const ASKED_ID := -1000   # (the first asked flag's id, the next one below: never a placed flag's)
const _NO := {}


static func asked(world, defs) -> Array:
	var pc = world.pc_entity() if world.entities.has(int(world.pc)) else null
	if pc == null or not pc.alive:
		return NONE
	var out := []
	var p: Dictionary = pc.ai.get("promise", _NO)
	if not p.is_empty():
		_promise_flag(world, defs, pc, p, out)
	var pl: Dictionary = pc.ai.get("pledge", _NO)
	if not pl.is_empty():
		_pledge_flag(world, defs, pl, out)
	for c in Lazy.l("res://sim/systems/defend.gd").calls(world):
		if int(c.get("pc", 0)) == 1 and String(c.get("res", "")) == "":
			var Pl = Lazy.l("res://sim/systems/places.gd")
			_add(out, Lazy.l("res://sim/systems/defend.gd").spot(world, defs, String(c.p)), "Defend %s" % Pl.label(world, String(c.p)), int(c.get("t", world.time)))
	var ch: Dictionary = pc.ai.get("chore", _NO)   # 0.95: a chore the player took on
	if not ch.is_empty() and world.time < int(ch.get("until", 0)):
		_add(out, Vector2i(int(ch.get("x", -1)), int(ch.get("y", -1))), Lazy.l("res://sim/systems/chore_list.gd").chore_flag_words(world, defs, ch), int(ch.get("t", world.time)))
	var job: Array = Lazy.l("res://sim/systems/requests.gd").employment(world, pc)
	if not job.is_empty() and job[0].get("state", _NO).has("task"):
		var need: Dictionary = Lazy.l("res://sim/systems/requests.gd").task_items(defs, job[0].state.task)
		_add(out, _where(world, job[1]), "Bring %s to %s" % [defs.count_words(String(need.item), int(need.qty)), job[1].name], int(job[0].state.task.get("due", world.time)) - Clock.DAY)
	if not world.dreaming.is_empty():   # 1.7 (npe_arrow_to_things): the tutorial dream's step, what it asks for
		var sp: Array = Lazy.l("res://sim/systems/dreaming.gd").spot(world, defs)
		if not sp.is_empty():
			_add(out, sp[0], String(sp[1]), 0)
			if sp.size() > 2 and not out.is_empty():
				out[-1]["over"] = 1   # (a beast: the flag over its head, which has its name already)
	return out


## An asked flag by its id ({} if there is none now).
static func asked_by_id(world, defs, id: int) -> Dictionary:
	for f in asked(world, defs):
		if int(f.id) == id:
			return f
	return {}


static func _add(out: Array, at: Vector2i, note: String, t: int) -> void:
	if at.x < 0 or at.y < 0:
		return
	out.append({"ask": 1, "id": ASKED_ID - out.size(), "note": note, "t": t, "x": at.x, "y": at.y})


## Where someone is to be found: where they stand if in sight, else the middle of their home.
static func _where(world, e) -> Vector2i:
	if e == null or not e.alive:
		return Vector2i(-1, -1)
	return Lazy.l("res://sim/systems/sight.gd").where(world, e)


static func _name(world, id: int, none := "them") -> String:
	var e = world.entities.get(id)
	return String(e.name) if e != null else none


static func _promise_flag(world, defs, pc, p: Dictionary, out: Array) -> void:
	var Offers = Lazy.l("res://sim/systems/offers.gd")
	var r: Rect2i = Offers.promise_rect(world, defs, pc)
	if r.size == Vector2i.ZERO:
		return   # (the plan or field gone: the promise lapses within the hour, and its flag goes now)
	var job := "with their work"
	if p.has("field"):
		job = "%s the field" % {"sow": "sow", "tend": "tend", "harvest": "harvest", "clear": "clear"}.get(String(p.get("work", "")), "work")
	else:
		var pl = Lazy.l("res://sim/systems/building.gd").get_plan(world, int(p.get("plan", -1)))
		if pl != null:
			var label := String(defs.get_def("structures", pl.type).get("label", "plan")).to_lower()
			if Lazy.l("res://sim/systems/farming.gd").is_field(defs, {"type": pl.type}):
				job = "dig the new field"
			else:
				job = "%s the %s" % ["mend" if pl.has("mend") else "build", label]
	_add(out, r.position + r.size / 2, "Help %s %s" % [_name(world, int(p.get("for", -1))), job], int(p.get("since", world.time)))


static func _pledge_flag(world, defs, pl: Dictionary, out: Array) -> void:
	var Pl = Lazy.l("res://sim/systems/places.gd")
	var pid := String(pl.get("place", ""))
	var village: String = Pl.label(world, pid) if pid != "" and world.place_ids.has(pid) else "them"
	var middle: Vector2i = Pl.area(world, pid).get_center() if pid != "" and world.place_ids.has(pid) else Vector2i(-1, -1)
	var who := int(pl.get("who", -1))
	var t := int(pl.get("t", world.time))
	if pl.has("svc"):   # a service offered to a village (services.gd)
		match String(pl.get("task", "")):
			"heal":
				_add(out, _where(world, world.entities.get(who)), "Heal %s at %s" % [_name(world, who), village], t)
			"labour":
				var plan = Lazy.l("res://sim/systems/building.gd").get_plan(world, int(pl.get("plan", -1)))
				if plan != null:
					var fp: Array = defs.get_def("structures", plan.type).get("footprint", [1, 1])
					_add(out, Vector2i(int(plan.pos[0]) + int(fp[0]) / 2, int(plan.pos[1]) + int(fp[1]) / 2),
							"Help %s build the %s" % [village, String(defs.get_def("structures", plan.type).get("label", "plan")).to_lower()], t)
			"bring":
				_add(out, middle, "Bring game to %s" % village, t)
			"forge":
				_add(out, middle, "Bring %s to %s" % ["arms" if String(pl.get("goods", "")) == "arms" else "a tool", village], t)
			"tend":
				_add(out, middle, "Tend the land at %s" % village, t)
			"guard":
				_add(out, Vector2i(int(pl.x), int(pl.y)) if pl.has("x") else middle, "Guard %s" % village, t)
		return
	var aid := int(pl.get("for", -1))
	match String(pl.get("kind", "")):
		"quarrel":
			_add(out, _where(world, world.entities.get(int(pl.get("a", -1)))), "Talk with %s and %s" % [_name(world, int(pl.get("a", -1))), _name(world, int(pl.get("b", -1)))], t)
		"sick", "hurt", "wounded":
			var e = world.entities.get(who)
			var at := _where(world, e)
			var what := "sick" if String(pl.kind) == "sick" else "hurt"
			var note := ("%s is %s and asked for help" % [_name(world, who), what]) if aid == who else ("%s asked for help: %s is %s" % [_name(world, aid, "Someone"), _name(world, who), what])
			_add(out, at if at.x >= 0 else middle, note, t)
		_:
			_add(out, _where(world, world.entities.get(who)) if who >= 0 else middle, "%s asked for help" % _name(world, aid, village), t)
