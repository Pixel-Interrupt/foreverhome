extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## 0.43: a household's chores, read off the rules that move its people (the player, on the chore
## board: "wherever possible, tie this back to the intent/priority/etc base mechanics").
## Nothing here is a second opinion: a chore is on the list when the AI's own job rules would
## offer it (Livestock's yield/fodder/eggs/cull, Farming's sow/tend/harvest, the home
## fire under AI.FIRE_LOW_HOURS, Priorities' wants), and who's on it is read from the claims
## (systems/claims.gd) and the AI's goals. The chore board (view/chores.gd) shows it; asking a
## housemate to see to one (`ask_chore`) makes it their priority in AI.choose (`ai.asked`).
##
## A chore is {id, text, pic, keys: [claim keys], goals: [AI goals], tone: "now" | "late" |
## "short", ask?: false for a line nobody can be asked to see to}; ids: "yield:<kind>", "fodder",
## "eggs", "sow", "tend", "harvest", "clear", "fire", "want:<priority>", "bury:<body id>" (0.45),
## "tend_plantings" (0.54.1), "cull:<kind>" (0.70), "hungry:<kind>" (0.79: the herd hungry with
## nothing it eats in the stores at home; not askable: the animals eat from the stores by
## themselves, so the answer is fodder, not a pair of hands).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Social := preload("res://sim/systems/social.gd")

const ASKED_HOURS := 8           # an agreed chore is their priority this long at most
const ASKED_SCORE := 0.5         # in AI.choose: above the day's chores and wants, below a pressing need
const ASK_REACH := 16            # tiles: within call of the board
const ASK_WARMTH := 0.25         # a housemate is that much likelier to take on the household's own work
const DONE_WARMTH := 2.0         # what seeing it through does for their regard of the asker, and the asker's of them

## The household's wants (Priorities) in words, and the AI goals that answer them.
const WANTS := {
	"food": ["Putting food by for the winter", ["gather_food"]],
	"fuel": ["Stocking firewood", ["stock_firewood"]],
	"water": ["Water for the store", ["stock_water"]],
	"fields": ["A new field for the spare seed", ["plan_build", "build"]],
	"beds": ["Another bed: a house to build", ["plan_build", "build"]],
	"nest": ["A nest beside the pen", ["plan_build", "build"]],
	"pen": ["Another pen: the animals want more pasture", ["plan_build", "build"]],   # 0.57 (systems/pens.gd)
	"plan": ["Materials for the building planned", ["supply_plan", "build"]],
	"keep": ["Keep cast on the store (food starting to go off)", ["keep_store"]],
	"arms": ["Arming before the wolves", ["arm"]],   # (1.3.2, arming_words: no list; what they take is whatever suits them best)
	"building": ["A building to raise", ["plan_build", "build", "supply_plan"]],
	"clothes": ["Clothes to make: spinning, weaving, sewing", ["textiles"]],   # 0.54 (systems/textiles.gd)
	"garments": ["Better clothes to make", ["tailor"]],   # 0.74 (systems/tailoring.gd): the words say which (`want_words`)
	"tools": ["A tool to make", ["make_tool", "smith"]],   # 0.54.2 (systems/tools.gd): the words say which (`_want_words`)
	"cart": ["A handcart for the hauling", ["make_cart"]],   # 0.65 (systems/carts.gd): to make, or to buy (`want_words`)
	"hemp": ["Hemp to lay in the water, or lift out", ["ret_hemp"]],   # 0.68 (systems/hemp.gd)
	"write": ["A plan for the scribe to write", ["write_plan"]],   # 0.68 (systems/calligraphy.gd): the scribe's alone
	"dyes": ["Woad, madder, and weld for the dye vat", ["gather_dye"]],   # 1.3 (systems/dyes.gd)
	"maps": ["Maps to write and post on the watchtower", ["cartographer"]],   # 1.3 (systems/cartography.gd): the cartographer's alone
	"sward": ["Fescue to sow in the pen, for the winter's hay", ["sow_sward"]],   # 0.68 (systems/sward.gd)
	"game": ["Game loose at home, to hunt", ["hunt_game"]],   # 0.86 (systems/hunt_chore.gd): the words name the beast (`wants`)
}


static func _livestock():
	return Lazy.l("res://sim/systems/livestock.gd")


static func _farming():
	return Lazy.l("res://sim/systems/farming.gd")


static func _ai():
	return Lazy.l("res://sim/systems/ai.gd")


## Someone of the household who isn't the player (the AI's view of it), or null.
static func _someone(world, place_id: String):
	for e in Lazy.l("res://sim/systems/priorities.gd").members(world, place_id):
		if e.id != world.pc:
			return e
	return null


static func _cap(s: String) -> String:
	return s if s.is_empty() else s.substr(0, 1).to_upper() + s.substr(1)


## 0.95 (the designer: "can't find the burial ground"): "14 tiles north-east of the village's
## middle", from the middle of the board's household's area (the board stands among its huts).
static func where_words(area: Rect2i, at: Vector2i) -> String:
	var mid := area.position + area.size / 2
	var n := maxi(absi(at.x - mid.x), absi(at.y - mid.y))
	var b := Places.bearing(area, at)
	if b == "middle" or n <= 2:
		return "in the middle of the village"
	return "%d tiles %s of the village's middle" % [n, b]


# --- now ---------------------------------------------------------------------------------------

## 0.45 (playtest: "Once I've agreed to help someone it should show up in the chore list"):
## the player's promise to help someone of `place_id` (or anyone, with ""), in words: "You
## said you'd help Bree: sowing Field 3 (west of home), by 14:00 tomorrow. A flag marks it.",
## or "".
static func promise_line(world, defs, place_id := "") -> String:
	var pc = world.pc_entity()
	var p: Dictionary = pc.ai.get("promise", {})
	if p.is_empty() or String(p.get("kind", "")) != "help":
		return ""
	var who = world.entities.get(int(p.get("for", -1)))
	if who == null:
		return ""
	var Offers = Lazy.l("res://sim/systems/offers.gd")
	var r: Rect2i = Offers.promise_rect(world, defs, pc)
	if place_id != "" and Places.home_id(world, who) != place_id and not (r.size != Vector2i.ZERO and Places.on_outskirts(world, Places.area(world, place_id), r.position)):
		return ""
	var left: float = float(int(p.get("until", world.time)) - world.time) / Clock.HOUR
	return "You said you'd help %s: %s, %s.%s" % [who.name, Offers.job_words(world, defs, p), "within the hour" if left < 1.0 else "by %s" % _when(world, int(p.until)),
			" A flag marks it." if r.size != Vector2i.ZERO else ""]


## "14:00 tomorrow", "16:00 today".
static func _when(world, t: int) -> String:
	var day := "today" if Clock.day(t) == Clock.day(world.time) else "tomorrow" if Clock.day(t) == Clock.day(world.time) + 1 else "in %d days" % (Clock.day(t) - Clock.day(world.time))
	return "%02d:%02d %s" % [(t % Clock.DAY) / Clock.HOUR, (t % Clock.HOUR) / Clock.MINUTE, day]

## What needs doing now at a place, most pressing first.
static func now(world, defs, place_id: String) -> Array:
	var out := []
	var area := Places.area(world, place_id)
	if area.size == Vector2i.ZERO:
		return out
	_graves_now(world, defs, place_id, area, out)   # 0.45: the dead first
	_mend_now(world, defs, area, out)   # 0.47: what wants mending (systems/wear.gd)
	_fire_now(world, defs, area, out)
	_animals_now(world, defs, place_id, area, out)
	_fields_now(world, defs, area, out)
	_plantings_now(world, defs, place_id, out)   # 0.54.1: the young trees and bushes of home that want a hand
	_smelter_now(world, defs, area, out)   # 1.5 (smelter_heat)
	_char_now(world, defs, place_id, area, out)   # 1.3: the smelter loaded with the spare firewood to char
	return out


## 1.5 (smelter_heat): "Feed the smelter: about 5 hours of fire left, and hot it makes more." While one of
## home is warm, or there is ore to smelt, and its fire is low.
static func _smelter_now(world, defs, area: Rect2i, out: Array) -> void:
	var Heat = Lazy.l("res://sim/systems/smelter_heat.gd")
	var s = Heat.low(world, defs, area)
	if s == null or (Heat.share(defs, s) <= 0.0 and not Heat.ore_at(world, defs, area)):
		return
	var h: float = Lazy.l("res://sim/systems/fire.gd").hours_left(defs, s, world)
	var name := String(defs.get_def("structures", s.type).label).to_lower()
	out.append({"id": "smelter", "text": ("Feed the %s: it's out. " % name if h <= 0.0 else "Feed the %s: %s of fire left. " % [name, _hours(h)]) + "Hot, it makes more iron.",
			"pic": "structure:" + String(s.type), "keys": [], "goals": [Heat.GOAL], "tone": "now"})


## 1.3 (charcoal_unattended; the designer: "a chore or a project I can give to villagers so they do it
## for me"): "Make charcoal: load the smelter with the 12 firewood to spare." While a smelter of the
## player's household stands free and the stores hold a round's firewood past what the hearths want.
## Only the player's own household: a villager household chars by its own want (HomeCrafts), which
## the player's never has (make_charcoal is not_pc_home). Asked of a housemate, it is theirs to do
## (option_for "char": HomeCrafts' oven job, the very loading a villager household does); done once
## the smelter is charring. No keys: the player loads it with a tap themselves.
static func _char_now(world, defs, place_id: String, area: Rect2i, out: Array) -> void:
	var pc = world.pc_entity() if world.entities.has(int(world.pc)) else null
	if pc == null or Places.home_id(world, pc) != place_id:
		return
	var put_in := char_load(world, defs, place_id, area)
	if put_in.is_empty():
		return
	var oven: Dictionary = put_in.oven
	out.append({"id": "char", "text": "Make charcoal: load the %s with the %s to spare." % [String(defs.get_def("structures", oven.type).label).to_lower(), defs.count_words(String(put_in.item), int(put_in.n))],
			"pic": "item:charcoal", "keys": [], "goals": ["home_craft"], "tone": "now"})


## 1.3: {oven, pid, item (the input), n (what could go in, counting what it holds), load (from the
## stores)} for the household's first free smelter with a round's firewood to spare, else {}.
static func char_load(world, defs, place_id: String, area: Rect2i, e = null) -> Dictionary:
	var Ch = Lazy.l("res://sim/systems/charring.gd")
	var who = e if e != null else _someone(world, place_id)
	for oven in Ch.ovens(world, defs, area):
		var pid: String = Ch.process_of(defs, String(oven.type))
		if Ch.charring(oven) or Ch.worker_at(world, defs, oven) != null:
			continue
		var r: Array = Ch.round_of(defs, pid)
		var have := Inventory.count(oven.storage, String(r[0]))
		var put_in: int = Ch.load_for(world, defs, who, area, oven, 1 << 20) if who != null else 0
		if have + put_in >= int(r[1]):
			return {"oven": oven, "pid": pid, "item": String(r[0]), "n": have + put_in, "load": put_in}
	return {}


## 0.54.1 (systems/saplings.gd): "Tend the young plantings: 3 want a hand. 1 untended: it may
## wither." Late once one is overdue.
static func _plantings_now(world, defs, place_id: String, out: Array) -> void:
	var S = Lazy.l("res://sim/systems/saplings.gd")
	var due := 0
	var late := 0
	var pic := ""
	for s in S.of_home(world, defs, place_id):
		if S.tending_due(world, defs, s):
			due += 1
			if pic == "":
				pic = "structure:" + String(s.type)
			if S.overdue_days(world, defs, s) > 0.0:
				late += 1
	if due == 0:
		return
	out.append({"id": "tend_plantings", "text": "Tend the young plantings: %s.%s" % ["one wants a hand" if due == 1 else "%d want a hand" % due,
			"" if late == 0 else (" Untended: it may wither." if due == 1 else " %d untended: they may wither." % late)],
			"pic": pic, "keys": [], "goals": ["tend_planting"], "tone": "late" if late > 0 else "now"})


## 0.45 (playtest: "make digging graves a chore"): each grave the household is raising (its plan,
## laid at the day's turn after a death: systems/graves.gd). Late once they have lain a few days.
static func _graves_now(world, defs, place_id: String, area: Rect2i, out: Array) -> void:
	var G = Lazy.l("res://sim/systems/graves.gd")
	var Building = Lazy.l("res://sim/systems/building.gd")
	var mv = G.move_plan_of(world, place_id)   # 0.97: the burial ground being moved, worked as a plan
	if mv != null:
		out.append({"id": "regrave:%d" % int(mv.id), "text": "Move the burial ground to its new ground (%s): %s of work left." % [where_words(area, Vector2i(int(mv.pos[0]), int(mv.pos[1]))), _hours(Building.hours_left(defs, mv))],
				"pic": "structure:" + String(mv.type), "keys": ["plan:%d" % int(mv.id)], "goals": ["build"], "tone": "now"})
	for pl in world.plans:
		if not pl.has("of") or not Building.of_home(world, pl, area):
			continue
		var b = world.entities.get(int(pl.of))
		if not G.lying(b):
			continue
		var d: Dictionary = defs.get_def("structures", String(pl.type))
		var missing: Dictionary = Building.missing(defs, pl)
		out.append({"id": "bury:%d" % int(b.id), "text": "Bury %s: a %s in the burial ground (%s), %s of work.%s" % [b.name, String(d.label).to_lower(), where_words(area, Vector2i(int(pl.pos[0]), int(pl.pos[1]))), _hours(Building.hours_left(defs, pl)),
				"" if missing.is_empty() else " Still needs %s." % Building.materials_words(defs, missing)],
				"pic": "structure:" + String(pl.type), "keys": ["plan:%d" % int(pl.id)], "goals": ["build"],
				"tone": "late" if world.time - int(b.died) >= G.BURY_AFTER_DAYS * Clock.DAY else "now"})


## 0.47 (playtest: "buildings should require repair over time"): each building at home in need of
## repair, with what mending it takes, and the mend once it's laid (claimed as any plan); late
## once it's failing. And a ruin being cleared.
static func _mend_now(world, defs, area: Rect2i, out: Array) -> void:
	var Wear = Lazy.l("res://sim/systems/wear.gd")
	var Building = Lazy.l("res://sim/systems/building.gd")
	for st in Places.in_area(world, area):
		var t := String(st.type)
		var label := String(defs.get_def("structures", t).label).to_lower()
		var pl = Wear.plan_on(world, int(st.id))
		if pl != null and pl.has("clear"):
			out.append({"id": "mend:%d" % int(st.id), "text": "Clear the %s: %s of work left, and nothing comes of it but the ground." % [label, _hours(Building.hours_left(defs, pl))],
					"pic": "structure:" + t, "keys": ["plan:%d" % int(pl.id)], "goals": ["build"], "tone": "now"})
			continue
		if not Wear.wears(defs, t) or (Wear.condition(st) >= Wear.MEND_AT and pl == null):
			continue
		var c: int = Wear.condition(st)
		var text := "Mend the %s (%s): %s, %s of work." % [label, Wear.words(c), Wear.mend_words(defs, t), _hours(Wear.mend_hours(defs, t))]
		var keys := []
		if pl != null:
			var missing: Dictionary = Building.missing(defs, pl)
			text = "Mend the %s (%s): %s of work left%s." % [label, Wear.words(c), _hours(Building.hours_left(defs, pl)),
					"" if missing.is_empty() else ", still needs %s" % Building.materials_words(defs, missing)]
			keys = ["plan:%d" % int(pl.id)]
			for item in missing:
				keys.append("supply:%d:%s" % [int(pl.id), String(item)])
		out.append({"id": "mend:%d" % int(st.id), "text": text, "pic": "structure:" + t, "keys": keys, "goals": ["supply_plan", "build"],
				"tone": "late" if c < Wear.FAILING else "now"})


static func _fire_now(world, defs, area: Rect2i, out: Array) -> void:
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	var low: float = _ai().FIRE_LOW_HOURS   # the villagers' own: below it, someone goes to feed it
	for f in Places.fires_in_use(world, defs, area):
		var h: float = Fire.hours_left(defs, f)
		if h >= low:
			continue
		var name := fire_name(world, defs, f)
		out.append({"id": "fire", "text": ("Light %s: it's out." % name) if h <= 0.0 else ("Top up %s: %s of fuel left." % [name, _hours(h)]),
				"pic": "structure:" + String(f.type), "keys": [], "goals": ["tend_fire"], "tone": "late" if h < 4.0 else "now"})


static func _animals_now(world, defs, place_id: String, area: Rect2i, out: Array) -> void:
	var L = _livestock()
	var herds := herds_of(world, place_id)
	var stock: Array = Places.stock(world, defs, area)
	var someone = _someone(world, place_id)
	for kind in herds.keys():
		var herd: Array = herds[kind]
		var plural: String = L.plural(defs, kind) if herd.size() > 1 else "the " + L.label(defs, kind)
		var them: String = ("the " + plural) if herd.size() > 1 else plural
		var hungry := herd.filter(func(a): return L.hungry(a)).size()
		if hungry > 0:   # 0.79: they eat from the stores by themselves; a line only when there is nothing there for them
			var fed := false
			for pid in L.feed_processes(defs, kind):
				if defs.get_def("processes", pid).inputs.all(func(i): return Inventory.count(stock, i.item) >= int(i.qty)):
					fed = true
			if not fed:
				out.append({"id": "hungry:" + kind, "text": "%s: %d of %d hungry, and nothing they eat in the stores at home (%s)." % [_cap(them), hungry, herd.size(), L.food_words(defs, kind)],
						"pic": "animal:" + kind, "keys": [], "goals": [], "tone": "late", "ask": false})
		var ready := herd.filter(func(a): return L.yield_ready(world, defs, a)).size()
		var ypid: String = L.process_for(defs, kind, "yield")
		if ready > 0 and ypid != "":
			out.append({"id": "yield:" + kind, "text": "%s: %d ready." % [String(defs.get_def("processes", ypid).label), ready],
					"pic": "animal:" + kind, "keys": ["yield:%s:%s" % [place_id, kind]], "goals": ["tend_animals"], "tone": "now"})
	if someone == null:
		return
	var store = Places.store(world, defs, someone, area)
	for j in L.fodder_jobs(world, defs, someone, area, store):
		out.append({"id": "fodder", "text": "%s for the winter: %d short." % [String(defs.get_def("processes", String(j.pid)).get("label", "Gather " + String(j.item))), int(j.short)],
				"pic": "item:" + String(j.item), "keys": ["fodder:%s:%s" % [place_id, String(j.item)]], "goals": ["tend_animals"], "tone": "now"})
		break
	var eggs: Dictionary = L.egg_job(world, defs, someone, area, store)
	if not eggs.is_empty():
		out.append({"id": "eggs", "text": "Set %s in the nest to hatch." % defs.count_words(String(eggs.item), int(eggs.qty)),
				"pic": "item:" + String(eggs.item), "keys": ["eggs:" + place_id], "goals": ["tend_animals"], "tone": "now"})
	var Cattle = Lazy.l("res://sim/systems/cattle.gd")   # 0.70: the autumn's killing
	var ca = Cattle.cull_target(world, defs, place_id, L.owned(world, place_id), someone)
	if ca != null:
		var ck: String = L.label(defs, String(ca.animal))
		out.append({"id": "cull:" + String(ca.animal), "text": ("Slaughter the starving %s, while there is meat on it." % ck) if ca.ai.has("starving_since") else ("Slaughter a %s: the stores won't feed them all through the winter." % ck),
				"pic": "animal:" + String(ca.animal), "keys": ["cull:%s:%s" % [place_id, String(ca.animal)]], "goals": ["tend_animals"], "tone": "now"})


## The living, grown-or-young animals a place keeps, by kind (sorted kinds).
static func herds_of(world, place_id: String) -> Dictionary:
	var by := {}
	for a in _livestock().owned(world, place_id):
		if a.alive:
			if not by.has(a.animal):
				by[a.animal] = []
			by[a.animal].append(a)
	var out := {}
	var kinds: Array = by.keys()
	kinds.sort()
	for k in kinds:
		out[k] = by[k]
	return out


static func _fields_now(world, defs, area: Rect2i, out: Array) -> void:
	var F = _farming()
	var fields: Array = F.fields_in(world, defs, area)
	if fields.is_empty():
		return
	var g := field_groups(world, defs, area)
	var stock: Array = Places.stock(world, defs, area)
	if not g.sow.is_empty():
		var sow := ""
		var seed := false
		for pid in F.sow_processes(defs):
			if F.in_season(world, defs, pid):
				if sow == "":
					sow = String(defs.get_def("processes", pid).label).to_lower()
				if defs.get_def("processes", pid).inputs.all(func(i): return Inventory.count(stock, i.item) >= int(i.qty)):
					seed = true
		out.append({"id": "sow", "text": "Sow %s: %s.%s" % [_fields(g.sow.size()), sow, "" if seed else " No seed at home."],
				"pic": "field:", "keys": _keys(g.sow), "goals": ["farm"], "tone": "now"})
	if not g.harvest.is_empty():
		out.append({"id": "harvest", "text": "Harvest %s." % _fields(g.harvest.size()), "pic": "crop:" + String(F.crop_of(g.harvest[0]).id),
				"keys": _keys(g.harvest), "goals": ["farm"], "tone": "now"})
	if not g.tend.is_empty():
		var neglected: bool = g.tend.any(func(f): return int(F.crop_of(f).get("neglect", 0)) > 0)
		out.append({"id": "tend", "text": "Tend %s.%s" % [_fields(g.tend.size()), " Neglected: the crop suffers." if neglected else ""],
				"pic": "crop:" + String(F.crop_of(g.tend[0]).id), "keys": _keys(g.tend), "goals": ["farm"], "tone": "late" if neglected else "now"})
	if not g.clear.is_empty():
		out.append({"id": "clear", "text": "Clear %s (the crop died)." % _fields(g.clear.size(), "dead field"), "pic": "field:failed",
				"keys": _keys(g.clear), "goals": ["farm"], "tone": "now"})


## 0.45: "The rain has watered the fields today: ..." when it rained on a growing field of
## the household's today (or watered them lately enough to hold off their tending), else "".
static func rain_note(world, defs, area: Rect2i) -> String:
	var F = _farming()
	var today := 0
	var spared := 0
	for f in F.fields_in(world, defs, area):
		var crop: Dictionary = F.crop_of(f)
		if crop.is_empty() or String(crop.get("failed", "")) != "" or F.is_ripe(defs, crop):
			continue
		if F.rained_on_today(world, crop):
			today += 1
		if F.watered_by_rain(world, defs, crop) and not F.tending_due(world, defs, crop):
			spared += 1
	if today > 0:
		return "The rain has watered the fields today: no tending wanted for %d days." % F.RAIN_DAYS
	if spared > 0:
		return "The rain has watered %s lately: tending can wait." % ("the field" if spared == 1 else "%d fields" % spared)
	return ""


## A household's fields by what each wants now: {sow, tend, harvest, clear, growing, bare}
## (bare: empty, nothing to sow in this season).
static func field_groups(world, defs, area: Rect2i) -> Dictionary:
	var F = _farming()
	var g := {"sow": [], "tend": [], "harvest": [], "clear": [], "growing": [], "bare": []}
	var sowing := false
	var ash := []   # 0.86: ash crops in season sow only on hollowed ground (Hollow.sow_refusal): field by field
	var Hollow = Lazy.l("res://sim/systems/hollow.gd")
	for pid in F.sow_processes(defs):
		if F.in_season(world, defs, pid):
			var crop_id := String(defs.get_def("processes", pid).get("plants", ""))
			if Hollow.is_ash(defs, crop_id):
				ash.append(crop_id)
			else:
				sowing = true
	for f in F.fields_in(world, defs, area):
		var crop: Dictionary = F.crop_of(f)
		var dead: bool = not crop.is_empty() and String(crop.get("failed", "")) != ""
		if crop.is_empty() or dead:
			if sowing or ash.any(func(c): return Hollow.sow_refusal(world, defs, f, c) == ""):
				g.sow.append(f)
			elif dead:
				g.clear.append(f)
			else:
				g.bare.append(f)
		elif defs.get_def("crops", String(crop.id)).is_empty():
			continue
		elif F.is_ripe(defs, crop):
			g.harvest.append(f)
		elif F.tending_due(world, defs, crop):
			g.tend.append(f)
		else:
			g.growing.append(f)
	return g


static func _keys(fields: Array) -> Array:
	return fields.map(func(f): return "field:%d" % int(f.id))


static func _fields(n: int, what := "field") -> String:
	return ("a " + what) if n == 1 else "%d %ss" % [n, what]


# --- later -------------------------------------------------------------------------------------

## What comes up next, with when: [{id, text, pic}].
static func later(world, defs, place_id: String) -> Array:
	var out := []
	var area := Places.area(world, place_id)
	if area.size == Vector2i.ZERO:
		return out
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	var low: float = _ai().FIRE_LOW_HOURS
	for f in Places.fires_in_use(world, defs, area):
		var h: float = Fire.hours_left(defs, f)
		if h >= low and h - low < 24.0:
			out.append({"id": "fire", "text": "Top up %s %s." % [fire_name(world, defs, f), _in(h - low)], "pic": "structure:" + String(f.type)})
	var G = Lazy.l("res://sim/systems/graves.gd")   # 0.45: the dead not yet seen to, until the day's turn
	for b in G.waiting_at(world, place_id):
		out.append({"id": "bury:%d" % int(b.id), "text": "Bury %s: the household lays the grave at the day's turn." % b.name, "pic": "structure:grave_marker"})
	var L = _livestock()
	var herds := herds_of(world, place_id)
	for kind in herds.keys():
		var herd: Array = herds[kind]
		var them: String = ("the " + L.plural(defs, kind)) if herd.size() > 1 else "the " + L.label(defs, kind)
		var ypid: String = L.process_for(defs, kind, "yield")
		if ypid != "" and herd.all(func(a): return not L.yield_ready(world, defs, a)) and herd.any(func(a): return not L.young(world, a) and not L.hungry(a)):
			var tomorrow: int = L.next_yield_at(world, defs, kind)   # 0.54: tomorrow; a fleece, next shearing season
			out.append({"id": "yield:" + kind, "text": "%s again %s." % [String(defs.get_def("processes", ypid).label), _in(float(tomorrow - world.time) / Clock.HOUR)], "pic": "animal:" + kind})
	_fields_later(world, defs, area, out)
	return out


static func _fields_later(world, defs, area: Rect2i, out: Array) -> void:
	var F = _farming()
	var g := field_groups(world, defs, area)
	if not g.bare.is_empty():
		var soonest := -1
		var season := ""
		for pid in F.sow_processes(defs):
			var seasons: Array = defs.get_def("processes", pid).get("requires", {}).get("season", [])
			for s in seasons:
				var d := days_to_season(world, defs, String(s))
				if d >= 0 and (soonest < 0 or d < soonest):
					soonest = d
					season = String(s)
		if soonest >= 0:
			out.append({"id": "sow", "text": "Sowing opens in %s: %s (%s)." % [season, _in(float(soonest) * 24.0), _fields(g.bare.size())], "pic": "field:"})
	if not g.growing.is_empty():
		var due := INF
		var ripe := INF
		for f in g.growing:
			var crop: Dictionary = F.crop_of(f)
			due = minf(due, float(F.due_at(world, defs, crop) - Clock.DAY - world.time) / float(Clock.HOUR))   # 0.45: the rain's watering counts
			ripe = minf(ripe, F.days_to_ripe(defs, crop))
		out.append({"id": "tend", "text": "Tend fields again %s." % _in(maxf(due, 0.0)), "pic": "field:"})
		out.append({"id": "harvest", "text": "The first harvest in about %d days." % ceili(ripe), "pic": "crop:" + String(F.crop_of(g.growing[0]).id)})


## Whole days until a season next begins (0 if it is that season now; -1 if no such season).
static func days_to_season(world, defs, s: String) -> int:
	var cal: Dictionary = defs.config.calendar
	var i: int = cal.seasons.find(s)
	if i < 0:
		return -1
	if Clock.season(world.time, cal) == s:
		return 0
	var n: int = cal.seasons.size()
	var sd := int(cal.season_days)
	var day_of_year: int = Clock.day(world.time) % (sd * n)
	var start: int = i * sd
	return (start - day_of_year + sd * n) % (sd * n)


# --- the household's wants ---------------------------------------------------------------------

## The household's priorities (Priorities.of), most pressing first: [{id: "want:<k>", k, text, pri}].
static func wants(world, defs, place_id: String) -> Array:
	var out := []
	var someone = _someone(world, place_id)
	if someone == null:
		return out
	var pri: Dictionary = Lazy.l("res://sim/systems/priorities.gd").of(world, defs, someone)
	var keys: Array = pri.keys().filter(func(k): return WANTS.has(k))
	keys.sort_custom(func(a, b): return float(pri[a].get("u", 0.0)) > float(pri[b].get("u", 0.0)) or (float(pri[a].get("u", 0.0)) == float(pri[b].get("u", 0.0)) and String(a) < String(b)))
	for k in keys:
		var label: String = WANTS[k][0]
		if k == "building" and defs.has("structures", String(pri[k].get("type", ""))):
			label = "A %s to raise" % String(defs.get_def("structures", String(pri[k].type)).label).to_lower()
			var raised = Lazy.l("res://sim/systems/upgrades.gd").structure(world, int(pri[k].get("on", -1))) if pri[k].has("on") else null
			if raised != null:   # 0.46: a hut raised to a stone house
				label = "The %s raised to a %s" % [String(defs.get_def("structures", String(raised.type)).label).to_lower(), String(defs.get_def("structures", String(pri[k].type)).label).to_lower()]
		if k == "tools" and defs.has("items", String(pri[k].get("tool", ""))):   # 0.54.2: "Make a pickaxe (stone will do)" / "An iron hoe for the stone one"
			label = Lazy.l("res://sim/systems/tools.gd").want_words(defs, pri[k])
		if k == "cart":   # 0.65: "A handcart to make: 120 kg to haul"
			label = Lazy.l("res://sim/systems/carts.gd").want_words(defs, pri[k])
		if k == "game" and defs.has("animals", String(pri[k].get("animal", ""))):   # 0.86: "A rabbit loose at home, to hunt"
			var al := String(defs.get_def("animals", String(pri[k].animal)).label).to_lower()
			label = "%s %s loose at home, to hunt" % ["An" if "aeiou".contains(al.substr(0, 1)) else "A", al]
		if k == "garments":   # 0.74: "Winter clothes to make: felt boots, mittens"
			label = Lazy.l("res://sim/systems/tailoring.gd").want_words(defs, pri[k])
		out.append({"id": "want:" + String(k), "k": String(k), "text": label, "pri": pri[k], "keys": [], "goals": WANTS[k][1]})
	return out


# --- who's on it -----------------------------------------------------------------------------

## The people of a place on a chore now: by its claims (the player too), else by their AI goal.
static func on_it(world, defs, place_id: String, chore: Dictionary) -> Array:
	var Claims = Lazy.l("res://sim/systems/claims.gd")
	var out := []
	for e in Lazy.l("res://sim/systems/priorities.gd").members(world, place_id):
		var k: String = Claims.job_of(world, defs, e)
		var asked = e.ai.get("asked")
		var on := false
		if k != "" and k in chore.get("keys", []):
			on = true
		elif asked is Dictionary and String(asked.get("c", "")) == String(chore.id) and world.time < int(asked.get("until", 0)):
			on = true
		elif chore.get("keys", []).is_empty() and e.id != world.pc and String(e.ai.get("goal", "")) in chore.get("goals", []) \
				and (e.action == null or String(e.action.type) != "sleep"):
			on = true
		if on:
			out.append(e)
	return out


# --- asking someone to see to it ---------------------------------------------------------------

## Whether chore `cid` still wants doing at a place.
static func wanted(world, defs, place_id: String, cid: String) -> bool:
	for c in (wants(world, defs, place_id) if cid.begins_with("want:") else now(world, defs, place_id)):
		if String(c.id) == cid:
			return true
	return false


## The AI option that sees to chore `cid` for `e`, as their own job rules give it ({} if
## none now: nothing they could do toward it). `options` are those already weighed.
static func option_for(world, defs, e, cid: String, options: Array, home: Rect2i, store, board) -> Dictionary:
	if cid.begins_with("want:"):
		var goals: Array = WANTS.get(cid.trim_prefix("want:"), ["", []])[1]
		for o in options:
			if String(o.name) in goals:
				return o
		return {}
	match cid.get_slice(":", 0):
		"yield", "fodder", "eggs", "cull":   # (0.70: cull; 0.79: feeding, care and mucking out are gone)
			var j: Dictionary = _livestock().next_job(world, defs, e, home, store, board, cid)
			return {} if j.is_empty() else {"name": "tend_animals", "job": j, "score": float(j.score)}
		"sow", "tend", "harvest", "clear":
			var j: Dictionary = _farming().next_job(world, defs, e, home, store, board, cid)
			return {} if j.is_empty() else {"name": "farm", "job": j, "score": float(j.score)}
		"bury":   # 0.45: the grave's plan, if there are hands for it
			var pl = Lazy.l("res://sim/systems/graves.gd").plan_for(world, int(cid.get_slice(":", 1)))
			var Building = Lazy.l("res://sim/systems/building.gd")
			if pl != null and Building.of_home(world, pl, home) and Building.missing(defs, pl).is_empty() \
					and not Lazy.l("res://sim/systems/claims.gd").full(board, "plan:%d" % int(pl.id), Building.hours_left(defs, pl)):
				return {"name": "build", "plan": int(pl.id), "score": Lazy.l("res://sim/systems/graves.gd").BURY_SCORE, "claim": "plan:%d" % int(pl.id)}
		"regrave":   # 0.97: the burial ground's move, if there are hands for it (systems/graves.gd)
			var Building = Lazy.l("res://sim/systems/building.gd")
			var pl = Building.get_plan(world, int(cid.get_slice(":", 1)))
			if pl != null and Building.of_home(world, pl, home) and not Lazy.l("res://sim/systems/claims.gd").full(board, "plan:%d" % int(pl.id), Building.hours_left(defs, pl)):
				return {"name": "build", "plan": int(pl.id), "score": 0.29, "claim": "plan:%d" % int(pl.id)}
		"mend":   # 0.47: the mend laid over it: its materials brought, then the work (systems/wear.gd)
			var Wear = Lazy.l("res://sim/systems/wear.gd")
			var pl = Wear.plan_on(world, int(cid.get_slice(":", 1)))
			if pl == null:   # not laid yet (a player alone, or before the day's turn): lay it
				var ws = Wear.structure(world, int(cid.get_slice(":", 1)))
				if ws == null or Wear.mend_refusal(world, defs, e, ws) != "":
					return {}
				return {"name": "plan_build", "type": String(ws.type), "on": int(ws.id), "mend": true, "score": 0.3}
			var Building = Lazy.l("res://sim/systems/building.gd")
			var Claims = Lazy.l("res://sim/systems/claims.gd")
			var missing: Dictionary = Building.missing(defs, pl)
			for item in missing:
				var skey := "supply:%d:%s" % [int(pl.id), String(item)]
				if _ai().can_supply(world, defs, e, String(item), home) and not Claims.full(board, skey, Claims.gather_hours(defs, String(item), int(missing[item])), Claims.SUPPLY_HANDS):   # (0.98: one supplier)
					return {"name": "supply_plan", "plan": int(pl.id), "item": String(item), "score": 0.3, "claim": skey}
			if missing.is_empty() and not Claims.full(board, "plan:%d" % int(pl.id), Building.hours_left(defs, pl)):
				return {"name": "build", "plan": int(pl.id), "score": 0.29, "claim": "plan:%d" % int(pl.id)}
		"tend_plantings":   # 0.54.1 (systems/saplings.gd)
			return Lazy.l("res://sim/systems/saplings.gd").tend_chore(world, defs, e)
		"smelter":   # 1.5 (smelter_heat)
			var Heat = Lazy.l("res://sim/systems/smelter_heat.gd")
			if Heat.low(world, defs, home) != null and Inventory.count(Places.stock(world, defs, home), Heat.WOOD) + Inventory.count(e.inventory, Heat.WOOD) > 0:
				return {"name": Heat.GOAL, "score": 0.3}
		"char":   # 1.3 (charcoal_unattended): the smelter loaded with the spare firewood and set charring
			var cl := char_load(world, defs, Places.home_id(world, e), home, e)
			if not cl.is_empty():
				var r: Array = Lazy.l("res://sim/systems/charring.gd").round_of(defs, String(cl.pid))
				return {"name": "home_craft", "job": {"pid": String(cl.pid), "item": String(r[2]), "oven": int(cl.oven.id), "load": int(cl.load)}, "score": 0.3}
		"fire":
			var fire = Places.fire(world, defs, home)
			if fire != null and Lazy.l("res://sim/systems/fire.gd").hours_left(defs, fire) < _ai().FIRE_LOW_HOURS:
				return {"name": "tend_fire", "score": 0.4}
	return {}


## Why `target` can't be asked by `asker` to see to chore `cid` at `place_id` ("" if they can:
## then it's what they're doing and a roll on their regard).
static func refusal(world, defs, asker, target, place_id: String, cid: String) -> String:
	var Requests = Lazy.l("res://sim/systems/requests.gd")
	if not target.alive:
		return "%s is dead." % target.name
	if Places.home_id(world, target) != place_id:
		return "%s doesn't live here." % target.name
	var free: String = Requests._availability(asker, target)
	if free != "":
		return free
	if target.tier != 1 or target.pos == null or asker.pos == null or maxi(absi(target.pos.x - asker.pos.x), absi(target.pos.y - asker.pos.y)) > ASK_REACH:
		return "%s is too far off to ask." % target.name
	var regard: float = Social.opinion(world, target.id, asker.id)
	if regard < 0.0:
		return "%s won't take that from you (regard %d)." % [target.name, roundi(regard)]
	var asked = target.ai.get("asked")
	if asked is Dictionary and String(asked.get("c", "")) == cid and world.time < int(asked.get("until", 0)):
		return "%s is seeing to it already." % target.name
	if not wanted(world, defs, place_id, cid):
		return "That's done."
	if cid.begins_with("want:"):
		return _can_want(world, defs, target, cid.trim_prefix("want:"))
	var home := Places.home_area(world, target)
	var store = Places.store(world, defs, target, home)
	if option_for(world, defs, target, cid, [], home, store, Lazy.l("res://sim/systems/claims.gd").board(world, defs, target)).is_empty():
		return "%s can't do anything toward that just now: it has all the hands it takes, or nothing to do it with." % target.name
	return ""


## Whether `e` could work toward a household want (their own part of the AI's rule for it).
static func _can_want(world, defs, e, k: String) -> String:
	var P = Lazy.l("res://sim/systems/priorities.gd")
	match k:
		"keep":
			if not P.KEEP in e.spells:
				return "%s doesn't know Keep." % e.name
			if not P.can_keep(e):
				return "%s can't spare Keep's price just now (water and food above %d)." % [e.name, int(P.KEEP_WATER_ABOVE)]
		"arms":
			var ahome := Places.home_area(world, e)
			var store = Places.store(world, defs, e, ahome)
			if Lazy.l("res://sim/systems/arms.gd").want(defs, e, Places.stock_from(world, defs, ahome, store) if store != null else [], Lazy.l("res://sim/core/clock.gd").season(world.time, defs.config.calendar)).is_empty():   # 0.58: every store at home
				return "%s is armed already: each makes their own." % e.name
		"game":   # 0.86: a weapon, fit to fight, no covenant against it kept (systems/hunt_chore.gd)
			var why: String = Lazy.l("res://sim/systems/hunt_chore.gd").refusal(world, defs, e)
			if why != "":
				return why
		"tools":   # 0.54.2: the tool's craft, by hand or at the forge, with what it takes to hand
			var home := Places.home_area(world, e)
			var st = Places.store(world, defs, e, home)
			var T = Lazy.l("res://sim/systems/tools.gd")
			if T.job(world, defs, e, home, st, "need") == "" and T.job(world, defs, e, home, st, "better") == "":
				return "%s can't make it just now: not the stone and a pole to hand, or for iron, the forge, the skill and the iron." % e.name
		"cart":   # 0.65: the craft's skill, and the makings at home or to be cut (systems/carts.gd)
			var KC = Lazy.l("res://sim/systems/carts.gd")
			if String(P.of(world, defs, e).get("cart", {}).get("kind", "")) != "make":
				return "Nobody here can make one: it wants crafting %d and the makings. A trader may sell one." % int(defs.get_def("processes", KC.pid(defs)).get("requires", {}).get("skill_level", 0))
			if KC.job(world, defs, e, P.of(world, defs, e)).is_empty():
				return "%s can't make it: it wants crafting %d, and the makings to hand." % [e.name, int(defs.get_def("processes", KC.pid(defs)).get("requires", {}).get("skill_level", 0))]
		"hemp":   # 0.68: anyone of the household
			if Lazy.l("res://sim/systems/hemp.gd").job(world, defs, e, P.of(world, defs, e)).is_empty():
				return "%s can't see to it just now." % e.name
		"write":   # 0.68: the scribe whose want it is
			if Lazy.l("res://sim/systems/calligraphy.gd").job(world, defs, e, P.of(world, defs, e)).is_empty():
				return "Only the household's scribe writes plans: %s has no hand for it, or nothing to write on." % e.name
		"dyes":   # 1.3: anyone of the household, in season
			if Lazy.l("res://sim/systems/dyes.gd").job(world, defs, e, P.of(world, defs, e)).is_empty():
				return "%s can't see to it just now." % e.name
		"maps":   # 1.3: the cartographer whose want it is
			if Lazy.l("res://sim/systems/cartography.gd").job(world, defs, e, P.of(world, defs, e)).is_empty():
				return "Only the household's cartographer writes and posts its maps."
		"clothes":   # 0.54: a step of the chain they could take (the skill, the loom, the wool or flax to hand)
			if Lazy.l("res://sim/systems/textiles.gd").job(world, defs, e, P.of(world, defs, e)).is_empty():
				return "%s can't do anything toward that just now: not the skill, the loom, or the wool or flax for it." % e.name
		"garments":   # 0.74: the same, for the better clothes (systems/tailoring.gd)
			if Lazy.l("res://sim/systems/tailoring.gd").job(world, defs, e, P.of(world, defs, e)).is_empty():
				return "%s can't do anything toward that just now: not the recipe or the skill, or the makings for it." % e.name
	return ""


## `asker` asks `target` to make chore `cid` their priority. "" or why not (a decline is a reply).
static func ask(world, defs, asker, target, cid: String) -> String:
	var Requests = Lazy.l("res://sim/systems/requests.gd")
	var place_id := Places.home_id(world, target)
	var no := refusal(world, defs, asker, target, place_id, cid)
	if no != "":
		return no
	var busy: String = Requests.busy_words(world, defs, target)
	if busy != "":
		return Requests._reply(world, target, asker, "declined", busy)
	var chance: float = minf(0.97, Social.honour_chance(world, target.id, asker.id) + ASK_WARMTH)
	if world.rng.randf() >= chance:
		return Requests._reply(world, target, asker, "declined", "%s: \"I've my own work to get on with.\"" % target.name)
	target.ai["asked"] = {"c": cid, "by": asker.id, "until": world.time + ASKED_HOURS * Clock.HOUR}
	target.ai["next_think"] = 0
	target.ai["idle_until"] = 0
	if target.action != null and String(target.action.type) in ["work", "walk", "build"]:
		target.action = null
	return Requests._reply(world, target, asker, "agreed", "%s will see to it: %s" % [target.name, _lower_first(chore_words(world, defs, place_id, cid))])


## A chore's words as the list has them now ("Milk the goats: 3 ready.").
static func chore_words(world, defs, place_id: String, cid: String) -> String:
	for c in (wants(world, defs, place_id) if cid.begins_with("want:") else now(world, defs, place_id)):
		if String(c.id) == cid:
			return String(c.text)
	return cid


static func _lower_first(s: String) -> String:
	return s if s.is_empty() else s.substr(0, 1).to_lower() + s.substr(1)


## In AI.choose: someone who agreed to see to a chore weighs it at ASKED_SCORE until it's done
## (then their word is kept) or the time runs out. Returns the option, or {}.
static func asked_option(world, defs, e, options: Array, home: Rect2i, store, board) -> Dictionary:
	var a = e.ai.get("asked")
	if not a is Dictionary:
		return {}
	if world.time >= int(a.get("until", 0)):
		e.ai.erase("asked")
		world.record("asked_lapsed", [e.id, int(a.get("by", -1))], {"chore": String(a.get("c", ""))})
		return {}
	var cid := String(a.get("c", ""))
	var o := option_for(world, defs, e, cid, options, home, store, board)
	if o.is_empty():
		if not wanted(world, defs, Places.home_id(world, e), cid):
			e.ai.erase("asked")
			var by := int(a.get("by", -1))
			if world.entities.has(by):
				Social.shift(world, by, e.id, DONE_WARMTH)
				Social.shift(world, e.id, by, DONE_WARMTH)
			world.record("kept_word", [e.id, by], {"kind": "chore", "chore": cid})
		return {}
	var out := o.duplicate()
	out["score"] = maxf(float(out.get("score", 0.0)), ASKED_SCORE)
	out["asked"] = true
	return out


# --- words ---------------------------------------------------------------------------------------

## "the hut fire where Hale sleeps" / "the campfire".
static func fire_name(world, defs, f: Dictionary) -> String:
	var label := String(defs.get_def("structures", f.type).label).to_lower()
	var fp: Array = defs.get_def("structures", f.type).get("footprint", [1, 1])
	var r := Rect2i(int(f.pos[0]), int(f.pos[1]), int(fp[0]), int(fp[1]))
	var who := []
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if e.kind == "person" and e.alive and e.bed != null and r.has_point(e.bed):
			who.append("you" if e.id == world.pc else e.name)
	if who.is_empty():
		return "the " + label
	var names: String = who[0] if who.size() == 1 else Words.and_list(who)
	return "the %s fire where %s sleep%s" % [label, names, "s" if who.size() == 1 and who[0] != "you" else ""]


static func _hours(h: float) -> String:
	if h < 1.0:
		return "under an hour"
	if h < 24.0:
		return "%d hour%s" % [roundi(h), "" if roundi(h) == 1 else "s"]
	var d := int(h / 24.0)
	return "%d day%s" % [d, "" if d == 1 else "s"]


static func _in(hours: float) -> String:
	if hours < 1.0:
		return "within the hour"
	if hours < 24.0:
		return "in %d hour%s" % [roundi(hours), "" if roundi(hours) == 1 else "s"]
	var d := roundi(hours / 24.0)
	return "tomorrow" if d == 1 else "in %d days" % d


# --- 0.95: a chore the player takes on themselves ---------------------------------------------
## (the designer: "Can't find the burial ground. Should be able to pick up chores for myself and get
## a flag"): `pc.ai.chore` {id, p, t, until, x, y, keys} (whole numbers and words). Its claim keys are
## the player's on the board (Claims.board counts them full), so housemates leave it; a flag marks
## where (Flags.asked). It goes when done (the chore no longer on the list), given up, or a day on.

const TAKEN_HOURS := 24

## Why the player can't take chore `cid` of `place_id` on, or "".
static func take_refusal(world, defs, pc, place_id: String, cid: String) -> String:
	if Places.home_id(world, pc) != place_id:
		return "Only your own household's chores."
	var c := _chore(world, defs, place_id, cid)
	if c.is_empty():
		return "That's done already."
	if not bool(c.get("ask", true)) or c.get("keys", []).is_empty():
		return "Nobody can take that on: the household sees to it as it can."
	var mine: Dictionary = pc.ai.get("chore", {})
	if String(mine.get("id", "")) == cid and String(mine.get("p", "")) == place_id:
		return "You're seeing to it already."
	return ""


static func _chore(world, defs, place_id: String, cid: String) -> Dictionary:
	for c in now(world, defs, place_id):
		if String(c.id) == cid:
			return c
	return {}


## Takes chore `cid` on for the player (one at a time: another taken replaces it). "" or why not.
static func take(world, defs, pc, place_id: String, cid: String) -> String:
	var why := take_refusal(world, defs, pc, place_id, cid)
	if why != "":
		return why
	var c := _chore(world, defs, place_id, cid)
	var at := spot(world, defs, place_id, c)
	pc.ai["chore"] = {"id": cid, "p": place_id, "t": world.time, "until": world.time + TAKEN_HOURS * Clock.HOUR, "x": at.x, "y": at.y, "keys": c.get("keys", []).duplicate()}
	world.record("chore_taken", [pc.id], {"chore": cid, "place": place_id})
	return ""


static func drop(world, pc, why := "given_up") -> void:
	var mine: Dictionary = pc.ai.get("chore", {})
	if mine.is_empty():
		return
	pc.ai.erase("chore")
	world.record("chore_dropped", [pc.id], {"chore": String(mine.get("id", "")), "place": String(mine.get("p", "")), "why": why})


## The player's chore's claim keys while it stands ([] when none or run out).
static func taken_keys(world, pc) -> Array:
	var mine = pc.ai.get("chore")
	if not (mine is Dictionary) or world.time >= int(mine.get("until", 0)):
		return []
	return mine.get("keys", [])


## Hourly (Sim): the player's chore done (off the list) or a day old goes.
static func player_hour(world, defs) -> void:
	var pc = world.pc_entity() if world.entities.has(int(world.pc)) else null
	if pc == null or not pc.ai.has("chore"):
		return
	settle(world, defs, pc)


static func settle(world, defs, pc) -> void:
	var mine: Dictionary = pc.ai.get("chore", {})
	if mine.is_empty():
		return
	if not pc.alive or world.time >= int(mine.get("until", 0)):
		drop(world, pc, "stale")
	elif _chore(world, defs, String(mine.p), String(mine.id)).is_empty():
		drop(world, pc, "done")


## Where a chore is to be done: its plan, field, or herd, else the middle of the household's area.
static func spot(world, defs, place_id: String, c: Dictionary) -> Vector2i:
	var area := Places.area(world, place_id)
	for k in c.get("keys", []):
		var bits := String(k).split(":")
		match bits[0]:
			"plan":
				var pl = Lazy.l("res://sim/systems/building.gd").get_plan(world, int(bits[1]))
				if pl != null:
					return Vector2i(int(pl.pos[0]), int(pl.pos[1]))
			"field":
				for st in world.structures:
					if int(st.id) == int(bits[1]):
						return Vector2i(int(st.pos[0]), int(st.pos[1]))
			"yield", "cull":
				var herd: Array = herds_of(world, place_id).get(bits[2], [])
				if not herd.is_empty() and herd[0].pos != null:
					return herd[0].pos
	return area.position + area.size / 2


static func chore_flag_words(world, defs, mine: Dictionary) -> String:
	var t := String(chore_words(world, defs, String(mine.get("p", "")), String(mine.get("id", ""))))
	return t.get_slice(":", 0).get_slice(".", 0) if t != String(mine.get("id", "")) else "Your chore"
