extends RefCounted
## 0.92 the permanent band (sim/systems/camp_band.gd): its rows on the screen.
##  - the Band sheet, a trip band gathering: "Make it permanent" (a second tap: you leave home);
##  - the Band sheet of a band you lead for good: the band in a row (people, food days, name), the
##    trips from camp two to a row, the camp's actions (Move camp here, Found a village here, Join
##    <village>, Ask <village> for tribute), what can't be done now in the red fold at the foot,
##    then the band, a row each;
##  - Talk: "Join my band?" (they leave home for it), and, of a band you don't lead, "Challenge for
##    the lead";
##  - Band status: the camp's state (where, land, food, grumbling) and everyone of the band.
## The founding card is found_card.gd's look: a name to type, "Suggest another", "Found <name>".

const CampBand := preload("res://sim/systems/camp_band.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Bands := preload("res://sim/systems/bands.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Villages := preload("res://sim/systems/villages.gd")
const Strikeout := preload("res://sim/systems/strikeout.gd")
const Settlers := preload("res://sim/systems/settlers.gd")
const Oxcart := preload("res://sim/systems/oxcarts.gd")
const Words := preload("res://sim/core/words.gd")
const FoundCard := preload("res://view/found_card.gd")
const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const Pictures := preload("res://view/pictures.gd")

var m   # view/main.gd
var k := 0
var edit: LineEdit = null
var found_button: Button = null
var settle := false   # 1.7: the card up is a settling band's


func _init(main) -> void:
	m = main


## The Band sheet of a trip band the player leads, gathering: the row that makes it permanent.
func permanent_row(g) -> void:
	var world = m.world
	var defs = m.defs
	var pc = world.pc_entity()
	if not bool(Groups.kind_of(defs, g).get("trip", false)):
		return
	var why: String = CampBand.permanent_refusal(world, defs, pc)
	var n: int = Groups.members(world, g).size()
	m.sheet.sure_compact({"icon": Pictures.stat("leave_home"), "words": "Make it permanent", "chips": [{"id": "people", "text": str(n), "tone": ""}],
			"enabled": why == "", "note": why, "note_colour": Palette.WHY, "title": "Make it permanent",
			"sub": why if why != "" else "You and the band leave home for good, for a camp in the wild. Partners and grown children are asked to come too.",
			"act": func():
				if m._command({"type": "band_permanent"}):
					var ev: Dictionary = m._last_event("band_permanent")
					var cg = CampBand.led_by(world, defs, world.pc_entity())
					m.hud.toast("%s camps in the wild now: %d strong." % [String(cg.name) if cg != null else "The band", int(ev.get("data", {}).get("n", n))], Palette.GOOD, 6.0)
					m._open_band()})


## The Band sheet of the band the player leads for good, with no trip set.
func camp_sheet(g) -> void:
	var world = m.world
	var defs = m.defs
	var pc = world.pc_entity()
	var people: Array = Groups.members(world, g)
	var others := people.filter(func(e): return e != pc)
	var fd: float = CampBand.food_days(world, defs, people)
	var bare: bool = not CampBand.land_left(world, defs, g)
	var chips := [{"id": "people", "text": str(people.size()), "tone": ""},
			{"id": "food", "text": "%dd" % int(fd), "tone": "bad" if fd < 2.0 else ""},
			{"id": "esteem", "text": str(int(Bands.renown(world, g))), "tone": "", "title": "Renown", "body": "What the band's name is worth: the discontented come to it for that."}]
	if bare:
		chips.append({"id": "food", "text": "bare", "tone": "bad", "title": "Bare land", "body": "Nothing to gather about the camp this season: the band grumbles each day."})
	m.sheet.compact({"icon": Pictures.stat("people"), "words": String(g.name), "chips": chips, "title": String(g.name),
			"sub": "Camped %s. Tap for the band's status." % _where(g), "act": func(): m._open_band_status()})
	# Trips from the camp: no muster, whoever is about the camp goes.
	m.sheet.begin_pairs()
	for kind in Trip.KINDS:
		if kind == Settlers.KIND:
			continue   # (1.7: a camp founds where it stands)
		var kk: String = kind
		var n: int = Trip.targets(world, defs, pc, kind).size()
		m.sheet.compact({"icon": m._trip_icon(kind), "words": String(m.TRIP_NAMES.get(kind, kind)), "chips": [{"id": "realm", "text": m._count_words(n, "place"), "tone": ""}],
				"enabled": n > 0, "note": "" if n > 0 else "Nowhere to go", "note_colour": Palette.WHY,
				"sub": String(m.TRIP_WHAT.get(kind, "")) if n > 0 else "Nowhere to go for it.", "title": String(m.TRIP_NAMES.get(kind, kind)),
				"act": func(): m._open_trip_targets(kk)})
	m.sheet.end_pairs()
	# The camp's actions: what can be done on top, what can't in the red fold at the foot.
	var rows := _camp_actions(g)
	var can := rows.filter(func(r): return String(r.why) == "")
	var cant := rows.filter(func(r): return String(r.why) != "")
	if not can.is_empty():
		m.sheet.begin_pairs()
		for r in can:
			_action_row(r)
		m.sheet.end_pairs()
	for e in others:
		var eid: int = e.id
		var rg := roundi(Social.opinion(world, e.id, pc.id))
		m.sheet.compact({"icon": Pictures.figure(world, defs, e), "words": e.name,
				"chips": [{"id": "belonging", "text": str(rg), "tone": "bad" if rg < 0 else ""}], "sub": m._doing_words(e),
				"act": func(): m._open_talk(world.entities[eid])})
	if others.is_empty():
		m.sheet.note("Just you. Talk → Join my band? to ask someone.", Palette.TEXT)
	if not cant.is_empty():
		m.sheet.begin_fold("Can't do here (%d)" % cant.size(), "camp:no", false, true)
		for r in cant:
			_action_row(r)
		m.sheet.end_fold()


func _where(g) -> String:
	var pc = m.world.pc_entity()
	if pc == null or pc.pos == null or g.pos == null:
		return "in the wild"
	var d: int = preload("res://sim/systems/combat.gd").dist(pc.pos, g.pos)
	return "here" if d <= 4 else "%d tiles off" % d


## The camp's four actions with why not: [{icon, words, why, title, sub, act, sure}].
func _camp_actions(g) -> Array:
	var world = m.world
	var defs = m.defs
	var pc = world.pc_entity()
	var out := []
	out.append({"icon": Pictures.stat("rest"), "words": "Move camp here", "why": CampBand.move_refusal(world, defs, pc), "title": "Move camp here",
			"sub": "The camp comes to where you stand, or the nearest ground outside every village's border. On bare land the band grumbles.", "act": func():
				if m._command({"type": "camp_move"}):
					var ev: Dictionary = m._last_event("camp_moved")
					m.hud.toast("Camp moved." + (" The band grumbles: the land here is bare." if int(ev.get("data", {}).get("bare", 0)) == 1 else ""), Palette.TEXT, 5.0)
					m._open_band()})
	var r: Dictionary = CampBand.reckon(world, defs, g)
	out.append({"icon": Pictures.of(defs, "structure:hut"), "words": "Found a village here", "why": CampBand.found_refusal(world, defs, pc, r),
			"chips": [{"id": "people", "text": "%d/%d" % [int(r.draw), Strikeout.FOUND_DRAW], "tone": ""}], "title": "Found a village here",
			"sub": "The camp becomes a village, you its head, the band its people.", "act": func(): open_found()})
	var place: String = CampBand.place_at(world, pc.pos)
	var pl: String = Places.label(world, place) if place != "" else "a village"
	out.append({"icon": Pictures.stat("belonging"), "words": "Join %s" % pl, "why": CampBand.join_refusal(world, defs, pc, place), "sure": true,
			"title": "Join %s" % pl, "sub": "The band gives up the road: everyone lives at %s from then on." % pl, "act": func():
				if m._command({"type": "band_join", "place": place}):
					m.hud.toast("The band joins %s." % pl, Palette.GOOD, 6.0)
					m.sheet.close()})
	out.append({"icon": Pictures.of(defs, "item:coin"), "words": "Ask %s for tribute" % pl, "why": CampBand.demand_refusal(world, defs, pc, place), "sure": true,
			"title": "Ask for tribute", "sub": "Goods to let them be, by the band's strength and your name. Asking is an affront, paid or not.", "act": func():
				if m._command({"type": "band_demand", "place": place}):
					var ev: Dictionary = m._last_event("band_demand")
					var paid: bool = String(ev.get("data", {}).get("choice", "")) == "paid"
					m.hud.toast(("%s paid." % pl) if paid else ("%s refused, and keeps a watch." % pl), Palette.GOOD if paid else Palette.DANGER, 6.0)
					m._open_band()})
	return out


func _action_row(r: Dictionary) -> void:
	var why := String(r.why)
	var spec := {"icon": r.icon, "words": String(r.words), "chips": r.get("chips", []), "enabled": why == "", "note": why, "note_colour": Palette.WHY,
			"title": String(r.title), "sub": why if why != "" else String(r.sub), "act": r.act}
	if bool(r.get("sure", false)) and why == "":
		m.sheet.sure_compact(spec)
	else:
		m.sheet.compact(spec)


# --- 1.7: a band that strikes out (sim/systems/settlers.gd) ---------------------------------------------

## Talk → Band → Strike out: what it takes, each a picture, and Gather a band.
func open_settle() -> void:
	var world = m.world
	var defs = m.defs
	var pc = world.pc_entity()
	m._stop_time()
	m.sheet.open("Strike out")
	var cart = Oxcart.at_hand(world, defs, pc)
	m.sheet.reading(Pictures.of(defs, "structure:oxcart"), "An oxcart", [{"text": "beside you" if cart != null else "none by you", "tone": "good" if cart != null else ""}], "Your own, a cow hitched to it.")
	m.sheet.reading(Pictures.stat("food"), "Food in it", [{"id": "time", "text": "%dd each" % int(Settlers.FOOD_DAYS), "tone": ""}], "Timber and thatch for a hut are worth their room too.")
	m.sheet.reading(Pictures.stat("band"), "Whoever will come", [], "Ask each of them, your partner too. They leave home for good.")
	m.sheet.reading(Pictures.stat("realm"), "New land", [{"id": "time", "text": "%dd to find it" % Settlers.MOST_DAYS, "tone": ""}], "Past every village's border, with room for a hut.")
	_kids_row([pc])
	var why: String = Trip.set_refusal(world, defs, pc, Settlers.KIND, Settlers.TO)
	m.sheet.compact({"icon": Pictures.stat("band"), "words": "Gather a band", "enabled": why == "", "note": why, "note_colour": Palette.WHY, "title": "Gather a band",
			"sub": why if why != "" else "Then ask people on their Talk sheets.", "act": func():
				if m._command({"type": "trip_set", "k": Settlers.KIND, "to": Settlers.TO}):
					m._trip_stand_in = -1
					m._open_band()})
	m.sheet.back_to("Back", func(): m._open_band())
	m.sheet.fit()


## The young children of `people`: who turns up at the new village, and who stays with a parent at home.
func _kids_row(people: Array) -> void:
	var c: Dictionary = Settlers.children(m.world, people)
	for side in ["come", "stay"]:
		if not c[side].is_empty():
			m.sheet.reading(Pictures.figure(m.world, m.defs, c[side][0]), Words.and_list(c[side].map(func(ch): return String(ch.name))), [],
					"Will turn up there once it's founded." if side == "come" else "Staying at home with their other parent.")


## The band's sheet: what they have for it, in pictures: the cart, its food, who is there, and the ground underfoot.
func settle_head(g, out: bool) -> void:
	var world = m.world
	var defs = m.defs
	var pc = world.pc_entity()
	var people: Array = Settlers.party(world, pc) if out else Trip.people(world, g)
	var cart = Oxcart.at_hand(world, defs, pc)
	var f: Array = Settlers.food(defs, cart, people.size())
	var enough: bool = float(f[0]) >= float(f[1])
	m.sheet.reading(Pictures.of(defs, "structure:oxcart"), "Striking out", [
			{"id": "people", "text": str(people.size()), "tone": ""},
			{"id": "food", "text": "%d of %d days" % [floori(float(f[0])), ceili(float(f[1]))] if cart != null else "no oxcart by you", "tone": "good" if enough else "bad"}])
	_kids_row(people)


## Out: the ground here, and the way to the card.
func settle_row() -> void:
	var why: String = Settlers.refusal(m.world, m.defs, m.world.pc_entity())
	m.sheet.compact({"nav": true, "icon": Pictures.of(m.defs, "structure:hut"), "words": "Found a village here", "enabled": why == "", "note": why, "note_colour": Palette.WHY,
			"title": "Found a village here", "sub": why if why != "" else "You head it, and everyone with you lives there.", "act": func(): open_found(true)})


## The founding card: a name for the village at the camp (found_card.gd's look). 1.7: or for the one a band strikes
## out to found (`settling`).
func open_found(settling := false) -> void:
	var world = m.world
	var defs = m.defs
	var pc = world.pc_entity()
	var g = Trip.band_of(world, pc) if settling else CampBand.led_by(world, defs, pc)
	if g == null:
		return
	settle = settling
	var suggested := func() -> String: return Settlers.suggest(world, defs, pc, k) if settling else CampBand.suggest(world, defs, g, k)
	m._stop_time()
	m.sheet.open("A village here?" if settling else "A village at the camp?")
	m.sheet.half()   # 1.5 (sheet_two_sizes)
	var why := ""
	if settling:
		why = Settlers.refusal(world, defs, pc)
		settle_head(g, true)
		var suits: String = Strikeout.suits(world, defs, pc.pos)
		if suits != "" and why == "":
			m.sheet.note(suits, Palette.MUTED)
	else:
		var r: Dictionary = CampBand.reckon(world, defs, g)
		m.sheet.bar_row(Pictures.stat("people"), "Draw", float(r.draw), float(Strikeout.FOUND_DRAW), Palette.GOOD)
		m.sheet.chip_line(FoundCard._part_chips(defs, r.parts))
		why = CampBand.found_refusal(world, defs, pc, r)
	if why != "":
		m.sheet.note(why, Palette.DANGER)
		m.sheet.back_to("Back", func(): m._open_band())
		m.sheet.fit()
		return
	edit = LineEdit.new()
	edit.text = suggested.call()
	edit.placeholder_text = "A name for it"
	edit.max_length = Villages.NAME_MAX
	edit.custom_minimum_size = Vector2(0, 44)
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.add_theme_font_size_override("font_size", UI.px(15))
	FoundCard.dress(edit)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	line.add_child(edit)
	var another := UI.button("Suggest another", func():
		k += 1
		edit.text = suggested.call()
		_relabel())
	another.custom_minimum_size.x = 150
	line.add_child(another)
	m.sheet.add(line)
	found_button = m.sheet.sure_action(_found_words(), "", true, func(): _found())
	edit.text_changed.connect(func(_t): _relabel())
	m.sheet.back_to("Back", func(): m._open_band(), false)
	m.sheet.fit()


func _found_words() -> String:
	var n := Villages.clean_name(edit.text) if edit != null else ""
	return ("Found %s" % n) if n != "" else "Found it"


func _relabel() -> void:
	if found_button != null and is_instance_valid(found_button) and not found_button.has_meta("sure_was"):
		found_button.text = _found_words()


func _found() -> void:
	if edit != null and is_instance_valid(edit):
		edit.release_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()
	if m._command({"type": "settle_found" if settle else "band_found", "name": edit.text if edit != null else ""}):
		var home := Places.home_id(m.world, m.world.pc_entity())
		m.sheet.close()
		if settle:
			var kids: Array = m._last_event("founded_village").get("data", {}).get("kids", [])
			var there := Words.and_list(kids.map(func(id): return String(m.world.entities[int(id)].name)))
			m.hud.toast("%s stands. You head it.%s" % [Places.label(m.world, home), (" %s %s." % [there, "is here already" if kids.size() == 1 else "are here already"]) if not kids.is_empty() else ""], Palette.GOOD, 7.0)
			k = 0
			return
		m.hud.toast("%s stands, where the band camped. You head it." % Places.label(m.world, home), Palette.GOOD, 7.0)
		k = 0


## Talk: ask `who` to leave home for the band you lead; or, of a band you follow, challenge its leader.
func talk_rows(who, near: bool) -> void:
	var world = m.world
	var defs = m.defs
	var pc = world.pc_entity()
	if who == null or who == pc or not who.alive or who.kind != "person":
		return
	var who_id: int = who.id
	var mine = CampBand.led_by(world, defs, pc)
	if mine != null and not mine.ai.has("trip"):
		if Groups.group_of(world, who) == mine:
			m.sheet.note("Of your band.", Palette.GOOD, Pictures.stat("people"))
			return
		var why: String = CampBand.ask_refusal(world, defs, pc, who)
		m.sheet.sure_compact({"icon": Pictures.of(m.defs, "item:tent"), "words": "Join my band?", "chips": [{"id": "belonging", "text": "%d" % roundi(Social.opinion(world, who.id, pc.id)), "tone": ""}],
				"enabled": why == "", "note": why, "note_colour": Palette.WHY, "title": "Ask %s to join %s" % [who.name, mine.name],
				"sub": why if why != "" else "They'd leave home for the camp, their partner and grown children asked too.",
				"act": func():
					if m._command({"type": "band_ask", "of": who_id}):
						var ev: Dictionary = m._last_event("band_asked")
						var yes: bool = int(ev.get("data", {}).get("yes", 0)) == 1
						m.hud.toast("%s says %s · %s" % [world.entities[who_id].name, "yes" if yes else "no", String(ev.get("data", {}).get("why", ""))], Palette.GOOD if yes else Palette.TEXT, 5.0)
					m._open_talk(world.entities[who_id])})
		return
	var theirs = CampBand.band_of(world, defs, pc)
	if theirs != null and Groups.leader_id(theirs) == who.id:
		var why2: String = CampBand.challenge_refusal(world, defs, pc)
		if why2 == "" and not near:
			why2 = "Walk over first."
		m.sheet.sure_compact({"icon": Pictures.stat("melee"), "words": "Challenge for the lead", "enabled": why2 == "", "note": why2, "note_colour": Palette.WHY,
				"title": "Challenge %s for the lead" % who.name,
				"sub": why2 if why2 != "" else "The band stands with whoever it thinks better of; the leader has the edge. Lose, and they think the less of you.",
				"act": func():
					if m._command({"type": "band_challenge"}):
						var ev: Dictionary = m._last_event("band_challenged")
						var won: bool = bool(ev.get("data", {}).get("won", false))
						m.hud.toast("You lead %s now." % theirs.name if won else "The band stands with %s." % world.entities[who_id].name, Palette.GOOD if won else Palette.TEXT, 6.0)
					m._open_talk(world.entities[who_id])})


## Band status, for a band the player leads for good: the camp's state and everyone of it.
func status_rows(g) -> void:
	var world = m.world
	var defs = m.defs
	var pc = world.pc_entity()
	var people: Array = Groups.members(world, g)
	var fd: float = CampBand.food_days(world, defs, people)
	var bare: bool = not CampBand.land_left(world, defs, g)
	m.sheet.heading("Camp")
	m.sheet.chip_line([{"id": "people", "text": str(people.size())}, {"id": "food", "text": "%dd" % int(fd)},
			{"id": "esteem", "text": str(int(Bands.renown(world, g)))}] + ([{"id": "food", "text": "bare"}] if bare else []))
	if bare:
		m.sheet.note("The land about the camp is bare this season: the band grumbles at you each day.", Palette.WHY)
	elif int(g.ai.get("lean", 0)) > 0:
		m.sheet.note("The band is going hungry: they grumble at you each day.", Palette.WHY)
	if not m._leading_out(pc):
		m.sheet.heading("The band (%d)" % (people.size() - 1))
		for e in people:
			if e == pc:
				continue
			var eid: int = e.id
			var chips := []
			for need in ["food", "water", "rest"]:
				if e.needs.has(need):
					chips.append({"id": need, "text": "%d" % int(float(e.needs[need])), "tone": ""})
			chips.append({"id": "belonging", "text": "%d" % roundi(Social.opinion(world, e.id, pc.id)), "tone": ""})
			m.sheet.compact({"icon": Pictures.figure(world, defs, e), "words": e.name, "chips": chips, "sub": m._doing_words(e),
					"act": func(): m._open_talk(world.entities[eid])})
