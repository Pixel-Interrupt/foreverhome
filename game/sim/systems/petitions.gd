extends RefCounted
## Petitions (0.39; docs/STORY_PLAN.md piece S): a choice brought to the player that waits
## longer than an offer (a day or more), answered from a sheet (opened from the top of Talk;
## the `petition {choice}` command). Letting it lapse is an answer too: it counts as refusal.
## The storyteller (`story.gd`) makes them and carries out what comes of them.
##
## `pc.ai.petition`: {kind, from (an entity id or -1), nm (who brings it), t, until, + what
## the kind needs: on (a band under way), want (worth), food (nutrition), far, far_name,
## fid, born, log}. Whole numbers and words only. The options (`options`) are worked out
## when asked, from the petition and the stores as they stand: [{id, label, sub, can}].

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Trade := preload("res://sim/systems/trade.gd")

const HOURS := 36          # how long a petition waits
const FUGITIVE_HOURS := 24 # someone on the run can't wait long


static func _story():
	return Lazy.l("res://sim/systems/story.gd")


static func _asks():   # 0.50: people asking for help (systems/asks.gd) bring petitions of kind "help"
	return Lazy.l("res://sim/systems/asks.gd")


static func _pacts():   # 0.69: a village's head asks a pact of the player's (systems/pacts.gd): kind "pact"
	return Lazy.l("res://sim/systems/pacts.gd")
static func _defend():   # 0.69: a pact partner under attack calls on the player (systems/defend.gd), kind "defend"
	return Lazy.l("res://sim/systems/defend.gd")


static func _rounds():   # 0.88: the player's village asks to send someone to trade (systems/rounds.gd), kind "round"
	return Lazy.l("res://sim/systems/rounds.gd")


static func _culture():   # 0.78: a village's border closed round another (systems/culture.gd), kind "culture"
	return Lazy.l("res://sim/systems/culture.gd")


static func _strike():   # 0.90: join a village founded on ground the player built, or stay (systems/strikeout.gd): kind "join"
	return Lazy.l("res://sim/systems/strikeout.gd")


static func _trouble():   # 0.93: a head stepping down would hand the player the headship (systems/trouble.gd): kind "headship"
	return Lazy.l("res://sim/systems/trouble.gd")


static func _expel():   # 0.96: the player, as head, says whether a breaker goes (systems/expel.gd): kind "expel"
	return Lazy.l("res://sim/systems/expel.gd")


static func _welcome():   # 0.96: someone asks the player, as head, to come and live there (systems/welcome.gd): kind "settle"
	return Lazy.l("res://sim/systems/welcome.gd")


static func _trip_end():   # 1.2: the player's band, its errand done, asks what next (systems/trip_end.gd): kind "trip_end"
	return Lazy.l("res://sim/systems/trip_end.gd")


static func _escort():   # 1.6: a village asks the player to guard its load (systems/escort.gd): kind "guard"
	return Lazy.l("res://sim/systems/escort.gd")


static func _waylay():   # 1.6: robbers on the road ask for the load (systems/waylay.gd): kind "waylay"
	return Lazy.l("res://sim/systems/waylay.gd")


static func _answered(world, defs, p: Dictionary, choice: String) -> void:
	if _waylay().owns(String(p.get("kind", ""))):
		_waylay().answered(world, defs, p, choice)
	elif _escort().owns(String(p.get("kind", ""))):
		_escort().answered(world, defs, p, choice)
	elif _trip_end().owns(String(p.get("kind", ""))):
		_trip_end().answered(world, defs, p, choice)
	elif _welcome().owns(String(p.get("kind", ""))):
		_welcome().answered(world, defs, p, choice)
	elif _expel().owns(String(p.get("kind", ""))):
		_expel().answered(world, defs, p, choice)
	elif _trouble().owns_headship(String(p.get("kind", ""))):
		_trouble().headship_answered(world, defs, p, choice)
	elif _strike().owns(String(p.get("kind", ""))):
		_strike().answered(world, defs, p, choice)
	elif _rounds().owns(String(p.get("kind", ""))):
		_rounds().answered(world, defs, p, choice)
	elif _culture().owns(String(p.get("kind", ""))):
		_culture().answered(world, defs, p, choice)
	elif _pacts().owns(String(p.get("kind", ""))):
		_pacts().answered(world, defs, p, choice)
	elif _asks().owns(String(p.get("kind", ""))):
		_asks().answered(world, defs, p, choice)
	elif _defend().owns(String(p.get("kind", ""))):
		_defend().answered(world, defs, p, choice)
	else:
		_story().answered(world, defs, p, choice)


static func pending(world) -> Dictionary:
	var pc = world.pc_entity()
	return pc.ai.get("petition", {}) if pc != null else {}


## 0.72: why a petition has gone stale ("" while it stands): an ask for help whose need has
## passed (Asks.stale). Such a petition lapses by itself with nothing owed either way.
static func stale(world, defs, p: Dictionary) -> String:
	if _waylay().owns(String(p.get("kind", ""))):
		return _waylay().stale(world, defs, p)
	if _escort().owns(String(p.get("kind", ""))):
		return _escort().stale(world, defs, p)
	if _trip_end().owns(String(p.get("kind", ""))):
		return _trip_end().stale(world, defs, p)
	if _asks().owns(String(p.get("kind", ""))):
		return _asks().stale(world, defs, p)
	if _rounds().owns(String(p.get("kind", ""))):
		return _rounds().stale(world, defs, p)
	if _strike().owns(String(p.get("kind", ""))):
		return _strike().stale(world, p)
	if _trouble().owns_headship(String(p.get("kind", ""))):
		return _trouble().headship_stale(world, defs, p)
	if _welcome().owns(String(p.get("kind", ""))):
		return _welcome().stale(world, defs, p)
	if _expel().owns(String(p.get("kind", ""))):
		return _expel().stale(world, defs, p)
	return ""


## Someone comes to the player with a petition. False when it had gone stale on the way (0.72:
## someone who walked over to ask, and the need passed meanwhile): it isn't brought.
static func arrive(world, defs, p: Dictionary) -> bool:
	var pc = world.pc_entity()
	var why := stale(world, defs, p)
	if why != "":
		world.record("petition_passed", [pc.id, int(p.get("from", -1))], {"kind": String(p.kind), "nm": String(p.get("nm", "")), "need": String(p.get("need", "")), "why": why, "unbrought": 1})
		return false
	var pet := p.duplicate(true)
	pet["t"] = world.time
	pet["until"] = world.time + int(p.get("hours", FUGITIVE_HOURS if String(p.kind) == "fugitive" else HOURS)) * Clock.HOUR
	pc.ai["petition"] = pet
	var who := [pc.id]
	if int(p.get("from", -1)) >= 0:
		who.append(int(p.from))
	world.record("petitioned", who, {"kind": String(p.kind), "nm": String(p.get("nm", "")), "far_name": String(p.get("far_name", "")),
			"want": int(p.get("want", 0)), "group": String(p.get("group", "")), "need": String(p.get("need", "")), "for": int(p.get("who", -1))}, true)
	return true


## The answers open to the player now: [{id, label, sub, can}].
static func options(world, defs, p: Dictionary) -> Array:
	var place: String = _story()._place_of(world, p)   # 0.50: the place it was brought to
	var area := Places.area(world, place) if place != "" else Rect2i()
	var out := []
	if _waylay().owns(String(p.get("kind", ""))):
		return _waylay().options(world, defs, p)
	if _escort().owns(String(p.get("kind", ""))):
		return _escort().options(world, defs, p)
	if _trip_end().owns(String(p.get("kind", ""))):
		return _trip_end().options(world, defs, p)
	if _asks().owns(String(p.get("kind", ""))):
		return _asks().options(world, defs, p)
	if _trouble().owns_headship(String(p.get("kind", ""))):
		return _trouble().headship_options(world, defs, p)
	if _welcome().owns(String(p.get("kind", ""))):
		return _welcome().options(world, defs, p)
	if _expel().owns(String(p.get("kind", ""))):
		return _expel().options(world, defs, p)
	if _strike().owns(String(p.get("kind", ""))):
		return _strike().options(world, defs, p)
	if _rounds().owns(String(p.get("kind", ""))):
		return _rounds().options(world, defs, p)
	if _culture().owns(String(p.get("kind", ""))):
		return _culture().options(world, defs, p)
	if _pacts().owns(String(p.get("kind", ""))):
		return _pacts().options(world, defs, p)
	if _defend().owns(String(p.get("kind", ""))):
		return _defend().options(world, defs, p)
	match String(p.get("kind", "")):
		"greedy":
			var plan: Array = _story().goods_for(world, defs, area, int(p.want)) if place != "" else []
			out.append({"id": "pay", "label": "Pay them off", "can": not plan.is_empty(),
					"sub": ("Goods worth %d from the stores: %s. They go." % [int(p.want), _plan_words(defs, plan)]) if not plan.is_empty() else "The stores at home don't hold goods worth %d." % int(p.want)})
			out.append({"id": "refuse", "label": "Refuse", "can": true, "sub": "They'll come for the stores, and may put a building to the torch. The village will post a watch."})
		"revenge":   # 0.50: a band back for what was done to them (systems/grudges.gd)
			var plan: Array = _story().goods_for(world, defs, area, int(p.want)) if place != "" else []
			out.append({"id": "pay", "label": "Pay the blood price", "can": not plan.is_empty(),
					"sub": ("Goods worth %d: %s. They'll call it settled." % [int(p.want), _plan_words(defs, plan)]) if not plan.is_empty() else "The stores don't hold goods worth %d." % int(p.want)})
			out.append({"id": "refuse", "label": "Refuse", "can": true, "sub": "They'll come, %d of them. The village will post a watch." % int(p.get("n", 2))})
		"pursuers":
			var f = world.entities.get(int(p.get("fid", -1)))
			var nm: String = f.name if f != null else "them"
			out.append({"id": "hand_over", "label": "Hand %s over" % nm, "can": f != null and f.alive,
					"sub": "They take %s away. Your household will think less of you." % nm})
			out.append({"id": "refuse", "label": "Refuse", "can": true, "sub": "They'll come for them. The village will post a watch."})
		"tribute":
			var plan: Array = _story().goods_for(world, defs, area, int(p.want)) if place != "" else []
			out.append({"id": "pay", "label": "Pay the dues", "can": not plan.is_empty(),
					"sub": ("Goods worth %d: %s. %s will think the better of you." % [int(p.want), _plan_words(defs, plan), String(p.far_name)]) if not plan.is_empty() else "The stores at home don't hold goods worth %d." % int(p.want)})
			out.append({"id": "refuse", "label": "Refuse", "can": true, "sub": "%s will think less of you, and may send men for it." % String(p.far_name)})
		"plea":
			var have: float = Places.food_at(world, defs, area) if place != "" else 0.0
			var food := float(p.food)
			var per := Raids.per_day_food(defs)
			out.append({"id": "give", "label": "Give food", "can": have >= food,
					"sub": ("About %d days' food for one, from the stores. %s will remember it." % [roundi(food / per), String(p.far_name)]) if have >= food else "The stores don't hold that much."})
			out.append({"id": "little", "label": "Give a little", "can": have >= food * 0.5,
					"sub": "About %d days' food for one." % roundi(food * 0.5 / per)})
			out.append({"id": "refuse", "label": "Turn them away", "can": true, "sub": "%s will think less of you." % String(p.far_name)})
		"fugitive":
			out.append({"id": "take_in", "label": "Take them in", "can": place != "",
					"sub": "They'll live here and work. Whoever is after them won't be far behind."})
			out.append({"id": "refuse", "label": "Turn them away", "can": true, "sub": "They move on."})
	return out


static func _plan_words(defs, plan: Array) -> String:
	var items := {}
	for row in plan:
		items[String(row[1])] = int(items.get(String(row[1]), 0)) + int(row[2])
	return Trade.items_words(defs, items)


## The player's answer (the `petition` command). "" or why not.
static func answer(world, defs, choice: String) -> String:
	var p := pending(world)
	if p.is_empty():
		return "Nobody is waiting on an answer."
	var opt := {}
	for o in options(world, defs, p):
		if String(o.id) == choice:
			opt = o
	if opt.is_empty():
		return "That isn't one of the answers."
	if not bool(opt.can):
		return String(opt.sub)
	world.pc_entity().ai.erase("petition")
	world.record("petition_answered", [world.pc], {"kind": String(p.kind), "choice": choice})
	_answered(world, defs, p, choice)
	return ""


## Once an hour (Story.hour): an unanswered petition lapses, and that is a refusal. 0.72: an ask
## whose need has passed lapses first, with nothing owed (`stale`).
static func hour(world, defs) -> void:
	var p := pending(world)
	if p.is_empty():
		_strike().ask_join(world, defs)   # 0.90: a join-or-stay held while another petition waited
		if pending(world).is_empty():
			_trouble().ask_headship(world, defs)   # 0.93: a headship held likewise
		if pending(world).is_empty():
			_expel().ask_held(world, defs)   # 0.96: a head's card about a breaker, likewise
		return
	var why := stale(world, defs, p)
	if why != "":
		world.pc_entity().ai.erase("petition")
		world.record("petition_passed", [world.pc, int(p.get("from", -1))], {"kind": String(p.kind), "nm": String(p.get("nm", "")), "need": String(p.get("need", "")), "why": why}, true)
		return
	if world.time < int(p.until):
		return
	world.pc_entity().ai.erase("petition")
	world.record("petition_lapsed", [world.pc], {"kind": String(p.kind), "nm": String(p.get("nm", "")), "need": String(p.get("need", ""))}, true)
	_answered(world, defs, p, "lapse")


## The petition in words.
static func words(world, defs, p: Dictionary) -> String:
	if _waylay().owns(String(p.get("kind", ""))):
		return _waylay().words(world, defs, p)
	if _escort().owns(String(p.get("kind", ""))):
		return _escort().words(world, defs, p)
	if _trip_end().owns(String(p.get("kind", ""))):
		return _trip_end().words(world, defs, p)
	if _asks().owns(String(p.get("kind", ""))):
		return _asks().words(world, defs, p)
	if _trouble().owns_headship(String(p.get("kind", ""))):
		return _trouble().headship_words(world, defs, p)
	if _welcome().owns(String(p.get("kind", ""))):
		return _welcome().words(world, defs, p)
	if _expel().owns(String(p.get("kind", ""))):
		return _expel().words(world, defs, p)
	if _strike().owns(String(p.get("kind", ""))):
		return _strike().words(world, defs, p)
	if _rounds().owns(String(p.get("kind", ""))):
		return _rounds().words(world, defs, p)
	if _culture().owns(String(p.get("kind", ""))):
		return _culture().words(world, defs, p)
	if _pacts().owns(String(p.get("kind", ""))):
		return _pacts().words(world, defs, p)
	if _defend().owns(String(p.get("kind", ""))):
		return _defend().words(world, defs, p)
	var nm := String(p.get("nm", "Someone"))
	match String(p.get("kind", "")):
		"greedy":
			if String(p.get("far_name", "")) != "":
				return "%s has come with men from %s for the dues you refused: goods worth %d, or they take what they please." % [nm, String(p.far_name), int(p.want)]
			if p.has("rb"):   # 0.77: a band of the map's, with a name and a memory (systems/bands.gd)
				return Lazy.l("res://sim/systems/bands.gd").demand_words(world, defs, p)
			return "%s, who leads the %d strangers camped near home, wants goods worth %d to leave you be. Refuse, and they'll take what they want." % [nm, int(p.get("n", 2)), int(p.want)]
		"revenge":
			return "%s is back, with %d at their back, for what was done to them here. They want a blood price: goods worth %d, or they'll take it out of you." % [nm, int(p.get("n", 2)), int(p.want)]
		"pursuers":
			var f = world.entities.get(int(p.get("fid", -1)))
			return "%s and the others camped near home are hunting %s, and know they're with you. Hand them over, or they'll come for them." % [nm, f.name if f != null else "someone"]
		"tribute":
			return "%s, reeve of %s, asks %s's dues: goods worth %d. %s's goodwill rides on it." % [nm, String(p.far_name), Places.label(world, _story()._place_of(world, p)), int(p.want), String(p.far_name)]
		"plea":
			var why := String(defs.config.far.conditions.get(String(p.get("cond", "")), {}).get("word", "their store is empty"))
			return "%s of %s has walked the road to beg food: %s. They ask about %d days' food for one, or whatever you can spare." % [nm, String(p.far_name), why, roundi(float(p.food) / Raids.per_day_food(defs))]
		"fugitive":
			return "%s, ragged and out of breath, asks for shelter: someone is hunting them." % nm
	return "%s asks something of you." % nm


## 0.78: what leaving it unanswered means ("" for the usual: a refusal).
static func lapse_words(p: Dictionary) -> String:
	if _waylay().owns(String(p.get("kind", ""))):
		return _waylay().lapse_words(p)
	if _escort().owns(String(p.get("kind", ""))):
		return _escort().lapse_words(p)
	if _trip_end().owns(String(p.get("kind", ""))):
		return _trip_end().lapse_words(p)
	if _trouble().owns_headship(String(p.get("kind", ""))):
		return _trouble().headship_lapse_words(p)
	if _welcome().owns(String(p.get("kind", ""))):
		return _welcome().lapse_words(p)
	if _expel().owns(String(p.get("kind", ""))):
		return _expel().lapse_words(p)
	if _strike().owns(String(p.get("kind", ""))):
		return _strike().lapse_words(p)
	if _culture().owns(String(p.get("kind", ""))):
		return _culture().lapse_words(p)
	if _rounds().owns(String(p.get("kind", ""))):
		return "Leave it unanswered and nothing goes."
	return ""


## How long it still waits, in words: "a day and 4 hours".
static func left_words(world, p: Dictionary) -> String:
	var h: int = maxi(0, (int(p.get("until", world.time)) - world.time) / Clock.HOUR)
	return "less than an hour" if h < 1 else (("1 hour" if h == 1 else "%d hours" % h) if h < 24 else "a day and %d hours" % (h - 24))
