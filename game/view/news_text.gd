extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## What a piece of news says (0.38, sim/systems/news.gd), for toasts, the News sheet and the
## Prices tab. Places are named for the hearer: "the hermitage, a day's walk north-east".

const EventText := preload("res://view/event_text.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const News := preload("res://sim/systems/news.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Livestock := preload("res://sim/systems/livestock.gd")   # 1.6: a kind's name


static func place(world, id: String) -> String:
	if id == "":
		return "somewhere"
	if id.begins_with("far:"):
		for p in world.far.get("places", []):
			if "far:%d" % int(p.id) == id:
				return String(p.name)
		return "far away"
	var label := EventText._place(world, id)
	return "the" + label.substr(3) if label.begins_with("The ") else label   # mid-sentence


## 0.83.3 (playtest: "'come up the south road' there's no south road out of lindenthorpe, maybe you
## mean down the north road"): a far place's way in as this map has it: "the south road" when a road
## runs to that gate (Far.gate_pos: the map's gate, its road laid to the edge), else "the land's south
## edge". The gate's name is the side of the map it is on, not a road out of any one village:
## `gate_where` says where it lies from the hearer.
static func road(world, defs, gate: String) -> String:
	if gate == "":
		return "the road"
	if world == null or world.map == null or defs == null:
		return "the %s road" % gate
	var at: Vector2i = Lazy.l("res://sim/systems/far.gd").gate_pos(world, defs, gate)
	var paved: bool = at.x >= 0 and (world.map.terrain_at(at) == "path" or Lazy.l("res://sim/systems/paths.gd").at(world, at) != "")
	return ("the %s road" % gate) if paved else ("the land's %s edge" % gate)


## ", west of Sedgedale" (", west of here" without a home): where a gate lies from the hearer,
## when that isn't the way its name says ("" when it is, or close by).
static func gate_where(world, defs, hearer, gate: String) -> String:
	if gate == "" or world == null or world.map == null or defs == null or hearer == null:
		return ""
	var at: Vector2i = Lazy.l("res://sim/systems/far.gd").gate_pos(world, defs, gate)
	if at.x < 0:
		return ""
	var where := bearing(world, hearer, at)
	if where == "" or where == "close by" or where.begins_with(gate + " "):
		return ""
	return ", " + where


## "north-east of Sedgedale", "close by": from the hearer's home, by its name (1.6, the designer: of "home",
## said by somebody of another village, "I don't know if they mean my home or theirs"), else where they stand.
static func bearing(world, e, at: Vector2i) -> String:
	if at.x < 0 or e == null:
		return ""
	var r: Rect2i = Places.home_area(world, e)
	var from: Vector2i = r.position + r.size / 2 if r.size != Vector2i.ZERO else (e.pos if e.pos != null else at)
	var d := at - from
	if absi(d.x) <= 12 and absi(d.y) <= 12:
		return "close by"
	var ns := "north" if d.y < -absi(d.x) / 2 else "south" if d.y > absi(d.x) / 2 else ""
	var ew := "west" if d.x < -absi(d.y) / 2 else "east" if d.x > absi(d.y) / 2 else ""
	var dir := ns + ("-" if ns != "" and ew != "" else "") + ew
	return "%s of %s" % [dir, Places.mid(world, Places.home_id(world, e)) if r.size != Vector2i.ZERO else "here"]


## 1.6 (rumour_from_where): how far and which way in one: "6 hours east of Sedgedale", "close by".
static func way_to(world, defs, e, at: Vector2i) -> String:
	var b := bearing(world, e, at)
	if b == "" or b == "close by":
		return b
	var h := maxi(1, walk_hours(world, defs, e, at))
	return "%d hour%s %s" % [h, "" if h == 1 else "s", b]


## 0.40: how long a walk it is to `at` from the hearer's home: "about three hours' walk".
static func walk(world, defs, e, at: Vector2i) -> String:
	return walk_words(walk_hours(world, defs, e, at))


static func walk_hours(world, defs, e, at: Vector2i) -> int:
	var r: Rect2i = Places.home_area(world, e) if e != null else Rect2i()
	var from: Vector2i = r.position + r.size / 2 if r.size != Vector2i.ZERO else (e.pos if e != null and e.pos != null else at)
	var tiles_an_hour := 3600.0 / maxf(1.0, float(defs.config.clock.get("tile_walk_seconds", 60)))
	return roundi((at - from).length() * 1.3 / tiles_an_hour)   # roads wind


static func walk_words(hours: int) -> String:
	if hours <= 1:
		return "about an hour's walk"
	if hours >= 9:
		return "a long day's walk"
	return "about %s hours' walk" % ["", "", "two", "three", "four", "five", "six", "seven", "eight"][hours]


static func ago(world, t: int) -> String:
	var h: int = (int(world.time) - t) / Clock.HOUR
	if h < 2:
		return "just now"
	if h < 24:
		return "%d hours ago" % h
	var d: int = h / 24
	return "yesterday" if d == 1 else "%d days ago" % d


## The piece itself, as said.
static func words(world, defs, it: Dictionary, hearer) -> String:
	var at := place(world, String(it.get("p", "")))
	var nm := String(it.get("nm", ""))
	var s := String(it.get("s", ""))
	var n := int(it.get("n", 0))
	match String(it.k):
		"died":
			# 0.45: one of a band (or of nowhere) is told by where they died, not as of that place.
			var band := String(it.get("o", ""))
			if band != "":
				return "%s of %s has died near %s, of %s." % [nm, band, at, EventText.died_of(defs, s)]
			var dead = world.entities.get(int(it.get("a", -1)))
			var own := Places.home_id(world, dead) if dead != null and dead.kind == "person" else ""
			if own != "" and not Places.is_group_home(own) and own != String(it.get("p", "")):
				return "%s of %s has died near %s, of %s." % [nm, place(world, own), at, EventText.died_of(defs, s)]
			if int(it.get("u", 0)) == 1 or (own == "" and _raider(world, it)):
				return "%s, %s, has died near %s, of %s." % [nm, "a raider" if _raider(world, it) else "a stranger", at, EventText.died_of(defs, s)]
			return "%s of %s has died, of %s." % [nm, at, EventText.died_of(defs, s)]
		"fell_ill":
			return "%s at %s has fallen ill: %s." % [nm, at, EventText.disease_label(defs, s).to_lower()]
		"seeker":   # 0.96: a village sent someone to learn a skill it lacks (sim/systems/seek.gd)
			return "%s sent %s to learn %s." % [at.substr(0, 1).to_upper() + at.substr(1), nm, EventText._skill(defs, s)]
		"decided":   # 0.67: what a stand-in decided while the head was out with a band (sim/systems/trip.gd)
			var said: String = {"pay": "paid %s off" % _them(it), "refuse": "refused %s" % _them(it), "lapse": "let %s's asking go unanswered" % _them(it),
					"hand_over": "handed over the one %s hunted" % _them(it), "give": "gave %s food" % _them(it), "little": "gave %s a little food" % _them(it),
					"take_in": "took %s in" % _them(it)}.get(s, "answered %s" % _them(it))
			return "%s, minding %s while you were away, %s." % [nm, at, said]
		"trip":   # 0.67: a band's trip and what came of it (sim/systems/trip.gd)
			if String(it.get("o", "")) == "seek":   # 0.96: a teacher sought (sim/systems/seek.gd)
				return "%s of %s went to learn %s%s: %s." % [nm, at, EventText._skill(defs, String(it.get("sk", ""))),
						(" at " + EventText._place_or(world, it.get("wn", ""))) if String(it.get("wn", "")) != "" else "", EventText.trip_outcome_words(s, "seek")]
			if String(it.get("o", "")) == "prospect" and s in ["found", "nothing"]:   # 0.96: an ore tale looked into (sim/systems/prospect.gd)
				if s == "found":
					return "%s of %s went to look for the ore told of %s and found it." % [nm, at, String(it.get("wn", "out in the wilds"))]
				return "%s's prospector, %s, found nothing %s: the tale of ore was only a tale." % [at.substr(0, 1).to_upper() + at.substr(1), nm, String(it.get("wn", "out in the wilds"))]
			if s == "nothing" and String(it.get("o", "")) in ["explore", "patrol"]:   # 1.7 (explore_rumours)
				return "%s of %s led a band out to a tale's %s and found none there." % [nm, at, String(it.get("wn", "ruin"))]
			return "%s of %s led %s to %s: %s." % [nm, at, preload("res://sim/systems/trip.gd").kind_words(String(it.get("o", ""))),
					String(it.get("wn", "somewhere")), EventText.trip_outcome_words(s)]
		"sally":   # 0.66: out against a band (sim/systems/sally.gd)
			var band := String(it.get("o", "")) if String(it.get("o", "")) != "" else "a band"
			var what: String = {"beaten": "and beat them", "scattered": "and scattered them", "bloodied": "and bloodied them, but they held"}.get(s, "and came home with nothing done")
			return "%s of %s led %d out against %s %s." % [nm, at, n, band, what] if n > 0 else "%s of %s went out alone against %s %s." % [nm, at, band, what]
		"assault":   # 0.50.3: someone set on another unprovoked (Combat._assault)
			return "%s attacked %s near %s, unprovoked." % [nm, s, at]
		"master":   # 0.99: a master of an apprentice's skill (sim/systems/apprentice.gd)
			var Appr = preload("res://sim/systems/apprentice.gd")
			return "%s of %s knows %s well: a master to learn from." % [nm, at, Appr.label(defs, s).to_lower()]
		"repute":   # 0.59 (systems/repute.gd): what someone is known for
			return preload("res://view/repute_text.gd").piece_words(world, defs, it)
		"ways":   # 0.54 (systems/bent.gd): what a village is given to
			var Bent = preload("res://sim/systems/bent.gd")
			var folk := PackedStringArray()
			for th in s.split(","):
				folk.append(String(Bent.theme(defs, th).get("folk", th)))
			var warn := " They'll have no casters there." if "anti_magic" in s.split(",") else ""
			if n > 0:
				warn += " They've been grubbing out the woods about it."
			var gk := String(it.get("g", ""))
			var ck := String(it.get("c", ""))
			var Folk := at.substr(0, 1).to_upper() + at.substr(1)
			# 0.54.2 (playtest: "they're casters... folk say there's too much casting... folk welcome the
			# old ways. seems contradictory"): a grumble and a contentment over the same thing are a
			# village split over it, said as one line; otherwise each is said as some of its folk.
			if gk != "" and ck != "" and gk.split(":").size() == 3 and ck.split(":").size() == 3 and gk.split(":")[1] == ck.split(":")[1]:
				warn += " %s's folk are split: some %s, others %s." % [Folk, Bent.said_words(defs, "c", ck, 2), Bent.said_words(defs, "g", gk, 2)]
			else:
				for kk in ["g", "c"]:   # what its folk most grumble at, and love (Bent.main_sayings)
					var said: String = Bent.said_words(defs, kk, String(it.get(kk, "")), 2)
					if said != "":
						warn += " Some of %s's folk %s." % [at, said]
			# 2026-12-17 (designer: "haters of magic and hunters" read as hating hunters): the ways are
			# joined with a comma before the last "and", even two of them (Oxford commas are mandatory)
			var ways := Words.and_list(folk)
			return "At %s they're %s.%s" % [at, ways, warn]
		"raided":
			return "The store at %s was raided%s." % [at, (" by a band, %d strong" % n) if n > 1 else (" by " + nm) if nm != "" else ""]
		"waylaid":   # 1.6 (sim/systems/waylay.gd)
			var where := bearing(world, hearer, News.where(world, it))
			var by := String(it.get("o", "a band"))
			return "%s was %s on the road near %s%s by %s." % [nm if nm != "" else "Someone", "robbed" if n > 0 else "set on", at, (", " + where) if where != "" else "", by]
		"band":
			var where := bearing(world, hearer, News.where(world, it))
			return "A hungry band%s camps in the wilds near %s%s. They may raid." % [
					(", %d strong," % n) if n > 1 else "", at, (", " + where) if where != "" else ""]
		"far_band":   # 0.83.3 (playtest: "'come up the south road' there's no south road out of lindenthorpe"): where the road comes in, from the hearer's home
			if it.has("w"):   # 1.5 (systems/outlaws.gd)
				return "%d armed people from %s have come onto the land by %s%s, after the riches they've heard of." % [maxi(n, 2), nm, road(world, defs, s), gate_where(world, defs, hearer, s)]
			return "%d people driven out of %s by hunger have come onto the land by %s%s." % [maxi(n, 2), nm, road(world, defs, s), gate_where(world, defs, hearer, s)]
		"wolves":
			var where := bearing(world, hearer, News.where(world, it))
			var kind := String(defs.get_def("animals", s).get("label", "Wolf")).to_lower()
			var kinds := kind.substr(0, kind.length() - 1) + "ves" if kind.ends_with("f") else kind + "s"
			return "%s seen near %s%s." % [("A pack of %d %s" % [n, kinds]) if n > 1 else ("A " + kind), at, (", " + where) if where != "" else ""]
		"livestock_killed":
			return "Something killed a %s at %s." % [String(defs.get_def("animals", s).get("label", "beast")).to_lower(), at]
		"crop_failed":
			var crop := String(defs.get_def("crops", s).get("label", "crop")).to_lower()
			if nm == "soured":   # 0.50: the land worn thin by casting (systems/strain.gd)
				return "The %s at %s soured in the ground: the land there is worn by magic." % [crop, at]
			if nm == "blight":   # 1.5: how far the strain jumps
				return "Blight took the %s at %s%s." % [crop, at, ": it can jump %d tile%s now" % [n, "" if n == 1 else "s"] if n > 0 else ""]
			return "%s took the %s at %s." % ["Frost" if nm == "frost" else "Rot", crop, at]
		"strained":   # 0.50 (systems/strain.gd): word from someone who reads the land
			return "The land about %s is %s: more is taken from it than it can give%s." % [at, s, ". The dead are restless" if it.has("d") else ""]
		"resents":   # 1.5 (systems/outlaws.gd)
			return "People in %s grumble that %s has plenty and shares none of it. Food sent there, or gifts to its people, would mend it." % [at, nm]
		"border":   # 0.78 (systems/culture.gd): a bigger neighbour's border closing in
			return "%s's border is spreading: within %d day%s it will close around %s." % [nm, maxi(1, n), "" if n == 1 else "s", at]
		"old_ways":   # 0.86 (sim/systems/hollow.gd): word spread among the trusting
			return "They say the old ways keep %s fed: the willing there give a little to the hollow art, and nobody goes short." % at
		"restless":   # 0.50: the dead walked
			return "The dead walked at %s in the night%s." % [at, (", %d of them" % n) if n > 1 else ""]
		"born":
			return "A child, %s, was born to %s of %s." % [s, nm, at]
		"orphans":   # 0.84: an emptied village's children
			return ("%s, left alone at %s, %s taken in at %s." % [nm, at, "was" if n == 1 else "were", place(world, s)]) if s != "" else ("%s, left alone at %s, %s taken in by kin beyond the hills." % [nm, at, "was" if n == 1 else "were"])
		"joined":
			return "%s has come to live at %s%s." % [nm, at, (", from " + s) if s != "" else ""]
		"founded":   # 0.83: someone struck out on their own (sim/systems/strikeout.gd)
			var left := String(it.get("o", ""))
			return "%s has struck out on their own and founded a village, %s%s." % [nm, s if s != "" else at, (", leaving " + Places.mid(world, left)) if left != "" else ""]
		"store_empty":
			return "The store at %s is nearly empty." % at
		"trader":
			return "A trader from %s is on the road in." % s
		"far_hard":
			return "%s, beyond %s: %s." % [nm, road(world, defs, String(it.get("gate", ""))), EventText.far_word(defs, s)]
		"far_empty":
			return "%s, beyond %s: %s." % [nm, road(world, defs, s), EventText.far_word(defs, "store_empty")]
		"far_abandoned":
			return "%s, beyond %s: %s." % [nm, road(world, defs, s), EventText.far_word(defs, "abandoned")]
		"prices":
			return "What things cost at %s: %s" % [at, short_prices(defs, it)]
		"market":   # 1.3: a village's next market day (sim/systems/mercantile.gd)
			return market_words(world, it)
		"year":   # 0.50: the signs for the coming season (sim/systems/years.gd)
			return year_words(s, nm)
		# 0.39: the storyteller's word (sim/systems/story.gd)
		"greedy":
			var where := bearing(world, hearer, News.where(world, it))
			if s != "":
				return "Men from %s, %d strong, have made camp%s. They've come for the dues." % [s, maxi(n, 2), (" " + where) if where != "" else " near home"]
			return "Strangers, %d strong and well fed, have made camp%s. They're not hungry: they want something." % [maxi(n, 2), (" " + where) if where != "" else " near home"]
		"pursuers":
			var where := bearing(world, hearer, News.where(world, it))
			return "Riders, %d strong, have made camp%s, asking after %s." % [maxi(n, 2), (" " + where) if where != "" else " near home", s if s != "" else "someone"]
		"sighted" when s == "scout":   # 1.6 (sim/systems/scouts.gd)
			var from_b: String = Places.bearing(Places.area(world, String(it.p)), Vector2i(int(it.get("x", 0)), int(it.get("y", 0))))
			return "From %s watchtower: a stranger coming%s, alone, with an eye on the stores. There may be a band behind them." % [
					"the" if hearer != null and Places.home_id(world, hearer) == String(it.p) else at + "'s", "" if from_b == "middle" else " from the " + from_b]
		"sighted":   # 0.40: the watchtower (sim/systems/story.gd)
			# 0.83.3 (playtest: "Watchtower warning 'a day out' should also state direction"; and,
			# camped by Lindenthorpe while home was another land, its tower's word read "toward
			# home"): whose tower, and the way they're coming, from the place watched.
			var who_c := "riders" if s == "pursuers" else ("armed men" if s == "enforcers" else "strangers, a band of them,")
			var pid := String(it.get("p", ""))
			var ours: bool = hearer != null and pid != "" and Places.home_id(world, hearer) == pid
			var tower := "From the watchtower" if ours else "From %s's watchtower" % at
			var way := ""
			if int(it.get("x", -1)) >= 0 and pid != "":
				var b: String = Places.bearing(Places.area(world, pid), Vector2i(int(it.x), int(it.y)))
				way = "" if b == "middle" else " from the " + b
			if way == "":
				return "%s: %s on their way %s, a day out." % [tower, who_c, "here" if ours else "to " + at]
			return "%s: %s coming%s, a day out." % [tower, who_c, way]
		"tribute":
			return "A reeve from %s is on %s%s, collecting dues." % [nm, road(world, defs, s), gate_where(world, defs, hearer, s)]
		"plea":
			return "Someone from %s is on %s%s, begging food: hard times there." % [nm, road(world, defs, s), gate_where(world, defs, hearer, s)]
		"outbreak":
			return "%s at %s has %s. Keep away, or bring a healer." % [nm, at, EventText.disease_label(defs, s).to_lower()]
		"site":   # 0.40: a site in the wilds (sim/systems/explore.gd)
			var spot := News.where(world, it)
			var what := String(defs.get_def("structures", s).get("told_as", "an old ruin"))
			var where := bearing(world, hearer, spot)
			if where == "close by":
				return "There's %s close by. Nobody has been through it in years." % what
			return "There's %s, %s. Nobody has been through it in years." % [what, way_to(world, defs, hearer, spot)]
		"seam":   # 1.2: a new seam of silver struck in the hills (sim/systems/seams.gd)
			var spot := News.where(world, it)
			var where := bearing(world, hearer, spot)
			if where == "close by":
				return "A new seam of silver has turned up in the rock close by."
			return "A new seam of silver has turned up in the rock, %s." % way_to(world, defs, hearer, spot)
		"way":   # 1.6: where a village is, about (sim/systems/whereabouts.gd)
			var spot := News.where(world, it)
			var where := bearing(world, hearer, spot)
			if where == "close by":
				return "%s is close by." % at
			return "%s is %s." % [at, way_to(world, defs, hearer, spot)]
		"herd":   # 1.6: feral beasts seen (sim/systems/herd_tales.gd); how long ago, as they move
			var what := (("%s feral %s are" % [["", "", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"][n] if n <= 10 else str(n), Livestock.plural(defs, s)]) if n > 1 else "A feral %s is" % Livestock.label(defs, s)) + " running loose"
			var spot := News.where(world, it)
			var where := bearing(world, hearer, spot)
			var when := ago(world, int(it.get("t", world.time)))
			var old: String = " Last seen %s." % when if world.time - int(it.get("t", world.time)) >= Clock.DAY else ""
			if where == "close by":
				return "%s close by.%s" % [what, old]
			return "%s, %s.%s" % [what, way_to(world, defs, hearer, spot), old]
		"ore":   # 0.96: a tale of ore to be had (sim/systems/tales.gd), true or not
			var spot := News.where(world, it)
			var where := bearing(world, hearer, spot)
			if int(it.get("v", 0)) == 1:   # 0.96: a prospector found it true (sim/systems/prospect.gd)
				var finder := place(world, String(it.get("o", ""))) if String(it.get("o", "")) != "" else "a village"
				if where == "close by":
					return "There's ore in the ground close by: %s's prospector found it." % finder
				return "There's ore in the ground, %s: %s's prospector found it." % [way_to(world, defs, hearer, spot), finder]
			if where == "close by":
				return "They say there's ore in the ground close by. Nobody's sure."
			return "They say there's ore in the ground, %s. Nobody's sure." % way_to(world, defs, hearer, spot)
	return "Word of %s." % at


## 0.45: the dead one of a piece was raiding when they died (hostile, or out on a raid): told
## before 0.45 by the nearest village's name ("Merrit of the homestead"), read rightly now.
static func _raider(world, it: Dictionary) -> bool:
	var e = world.entities.get(int(it.get("a", -1)))
	return e != null and e.kind == "person" and not e.alive and (e.hostile or e.ai.has("raid"))


## Who told it, and how far it has come.
static func source(world, it: Dictionary) -> String:
	var by := int(it.get("by", -1))
	if by < 0:
		return "You saw it yourself." if int(it.get("h", 0)) == 0 else ""
	var h := int(it.get("h", 1))
	return "%s told you%s." % [EventText._name(world, by), "" if h <= 1 else "; it had passed through %s" % ("one other" if h == 2 else "%d others" % (h - 1))]


## 1.3: "Market day at Sedgeham, in two days." (tomorrow, today; a day gone by: every fifth day).
static func market_words(world, it: Dictionary) -> String:
	var at := place(world, String(it.get("p", "")))
	var cap := at.substr(0, 1).to_upper() + at.substr(1)
	var dd: int = int(it.get("d", 0)) - Clock.day(world.time)
	match dd:
		0:
			return "Market day at %s, today: anyone there will trade with you." % at
		1:
			return "Market day at %s, tomorrow." % at
	if dd > 1:
		return "Market day at %s, in %s days." % [at, ["", "", "two", "three", "four"][dd] if dd <= 4 else str(dd)]
	return "%s holds a market every fifth day." % cap


## 1.5 (market_notice): what MarketNotice.due found, as lines to tell: your own village's market, and
## tomorrow's (villages that keep the same day in one line).
static func market_notices(world, defs, rows: Array) -> PackedStringArray:
	var out := PackedStringArray()
	var far := []
	for r in rows:
		if bool(r.own):
			var pc = world.pc_entity()   # 1.6 (market_toast_place): which village's, and whether you're in it
			var here: bool = pc != null and pc.pos != null and String(world.map.place_at(pc.pos).get("id", "")) == String(r.p)
			out.append("Market day at %s today: anyone %s will trade with you, and for a little less." % [place(world, String(r.p)), "here" if here else "there"])
		else:
			far.append(String(r.p))
	if far.size() == 1:
		out.append("Market day at %s tomorrow, %s from here." % [place(world, far[0]), walk_words(roundi(Lazy.l("res://sim/systems/market_notice.gd").hours_to(world, defs, world.pc_entity(), far[0])))])
	elif far.size() > 1:
		out.append("Market day tomorrow at %s." % Words.and_list(far.map(func(p): return place(world, p))))
	return out


## 1.3 (carrying_trade): the gaps the price pieces `books` show: for each staple heard of at two
## places or more, where it is cheapest and where dearest, when the dear end fetches at least GAP_AT x
## the cheap. [label, cheap place, coin, dear place, coin], the widest first.
const GAP_AT := 1.3

static func gaps(world, defs, books: Array, cv := 0.0) -> Array:
	var coin := cv if cv > 0.0 else float(defs.config.trade.coin_value)
	var lo := {}
	var hi := {}
	for it in books:
		var w: Dictionary = it.get("w", {})
		for item in w:
			var v := float(w[item]) / 10.0
			if v <= 0.0:
				continue
			if not lo.has(item) or v < float(lo[item][1]):
				lo[item] = [String(it.p), v]
			if not hi.has(item) or v > float(hi[item][1]):
				hi[item] = [String(it.p), v]
	var rows := []
	for item in defs.config.get("news", {}).get("price_items", []):
		if not lo.has(item) or lo[item][0] == hi[item][0] or float(hi[item][1]) < float(lo[item][1]) * GAP_AT:
			continue
		if not Lazy.l("res://sim/systems/mercantile.gd").carriable(defs, String(item)):
			continue
		rows.append([String(defs.get_def("items", item).get("label", item)), place(world, String(lo[item][0])), float(lo[item][1]) / coin,
				place(world, String(hi[item][0])), float(hi[item][1]) / coin, float(hi[item][1]) / float(lo[item][1]), String(item)])
	rows.sort_custom(func(a, b): return float(a[5]) > float(b[5]))
	return rows


## A price against plenty, in words.
static func dearness(ratio: float) -> String:
	if ratio >= 2.2:
		return "very dear"
	if ratio >= 1.4:
		return "dear"
	if ratio <= 0.8:
		return "cheap"
	return "fair"


static func price_rows(defs, it: Dictionary, cv := 0.0) -> Array:
	var out := []   # [item label, coin, ratio]
	var coin := cv if cv > 0.0 else float(defs.config.trade.coin_value)   # 0.97: coin's worth now (Trade.coin_worth), less as coin is struck
	var w: Dictionary = it.get("w", {})
	for item in defs.config.get("news", {}).get("price_items", []):
		if not w.has(item):
			continue
		var v := float(w[item]) / 10.0
		var base := Trade.base_worth(defs, String(item))
		out.append([String(defs.get_def("items", item).get("label", item)), v / coin, v / base if base > 0.0 else 1.0, String(item)])
	return out


## 0.50: the old folk's reading of the signs for the coming season.
static func year_words(s: String, season: String) -> String:
	var when := ("the " + season) if season != "" else "the coming season"
	match s:
		"lean":
			return "The signs are bad for %s: the old folk say a lean one is coming. Put food by." % when if season != "winter" \
					else "The signs are bad: the old folk say a hard winter is coming. Put food and firewood by."
		"good":
			return "The signs are good for %s: the old folk say it will be a kind one." % when
	return ""


static func short_prices(defs, it: Dictionary) -> String:
	var bits := PackedStringArray()
	var food := float(it.get("f", 10)) / 10.0
	bits.append("food is %s" % dearness(food))
	for r in price_rows(defs, it):
		if r[2] >= 1.4 or r[2] <= 0.8:
			bits.append("%s %s" % [String(r[0]).to_lower(), dearness(r[2])])
	return Words.and_list(bits) + "."


## 0.67: who asked, for a stand-in's answer ("the Redbank band", "Brida", "them").
static func _them(it: Dictionary) -> String:
	var w := String(it.get("wn", ""))
	return w if w != "" else "them"
