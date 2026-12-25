extends RefCounted
## The history screens (M6), each filling the shared bottom sheet: the obituaries, one
## person's story with their recent events, the homestead's history and the fights. Reading, not
## doing, so the sheet may grow taller than the Do list does.
## 0.82 UI (the designer: these "load slowly"; "text and info go inside the button"): the
## obituaries and the fights are a fold each (view/fold_style.gd), the who, when and how in the
## fold's header and the long text built only when it is opened; the history keeps only the main
## points (sim/systems/history.gd) under a heading a year; a story is told in parts.

const Clock := preload("res://sim/core/clock.gd")
const Palette := preload("res://view/palette.gd")
const EventText := preload("res://view/event_text.gd")
const LifeStory := preload("res://view/life_story.gd")
const FightText := preload("res://view/fight_text.gd")
const FoldStyle := preload("res://view/fold_style.gd")   # 0.82
const Villages := preload("res://sim/systems/villages.gd")   # 0.51
const Places := preload("res://sim/systems/places.gd")
const History := preload("res://sim/systems/history.gd")   # 0.82
const Lazy := preload("res://sim/core/lazy.gd")
const Lands := preload("res://sim/systems/lands.gd")   # 0.84: the other lands' digests (view/lands_digest.gd)
const Sheet := preload("res://view/sheet.gd")   # 0.97: tint for the obituaries filter
const Kin := preload("res://sim/systems/kin.gd")   # 0.98: an obituary's family
const UI := preload("res://view/ui_theme.gd")   # 0.98: the search box
const Words := preload("res://sim/core/words.gd")

const RECENT := 25      # events shown under a person's story
const TALL := 0.8       # reading screens may take this much of the screen


## A fold on the sheet that re-fits the sheet when it opens or closes.
static func _fold(sheet, title: String, sub: String, fill: Callable, open := false) -> VBoxContainer:
	var f := FoldStyle.make(title, sub, open, fill, func(_f): sheet.fit(TALL))
	sheet.add(f)
	return f


## Everyone who has died, newest first: a fold each with the name, the age at death, the cause and
## the village or band they were of; the lifespan and life story only once it is opened.
## 0.84 (lands): with the dead of the other lands the player has been to, from each land's digest
## (view/lands_digest.gd), in among these by when they died, the land's name at the end of the line;
## their life story stays with their land (the lifespan is told).
## 0.97 (playtest: "allow filter obituaries to show only player characters"): a toggle at the top,
## kept while the game runs; on, only the characters you have been (`world.lineage`) are listed.
static var only_yours := false
## 0.98 (obit_search; the designer: "search obituaries by name"): a search box under the filter (Help's
## styling): what is typed narrows the list to the dead whose name has it, as typed, without redrawing
## the sheet (so the keyboard stays up); kept while the game runs, with the filter, so both narrow at
## once. An opened obituary also tells its family: partners, then children and theirs after them, a
## line a person (Kin: parent bonds and born events, kept for good). Ties and cost: the folds the
## screen already makes, shown or hidden; the family read only when one is opened.
static var query := ""
static var search: LineEdit = null   # (the checks type into it)
const FAMILY_DEPTH := 4     # children, grandchildren, and two generations more
const FAMILY_MOST := 40     # descendants told at most

static func obituaries(sheet, world, defs) -> void:
	sheet.open("Obituaries")
	var away := []   # [died, land, [died, title, sub, life, id]]
	for ld in Lands.other_lands(world):
		for ob in ld[1].get("obits", []):
			away.append([int(ob[0]), String(ld[1].get("name", "")), ob, away.size()])
	if world.obituaries.is_empty() and away.is_empty():
		sheet.note("No one has died here. May that stay true a long while.", Palette.TEXT)
		sheet.fit(TALL)
		return
	var yours := {}
	for l in world.lineage:
		yours[int(l.id)] = true
	var b: Button = sheet.action(("● " if only_yours else "") + "Only your characters", "Show only the people you have played.", true, func():
		only_yours = not only_yours
		obituaries(sheet, world, defs), "", null)
	b.set_meta("obit_filter", true)
	if only_yours:
		Sheet.tint(b, Palette.HEARTH)
		away = []   # (another land's dead are told by name only: none of them were played here)
	search = _search_box()
	sheet.add(search)
	var none := Label.new()   # "No one by that name": shown when the search leaves nothing
	away.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[3] < b[3]))
	var bands := _bands_of_the_dead(world)
	var j := 0
	var shown := 0
	for i in range(world.obituaries.size() - 1, -1, -1):
		var ob: Dictionary = world.obituaries[i]
		if only_yours and not yours.has(int(ob.id)):
			continue
		shown += 1
		while j < away.size() and int(away[j][0]) > int(ob.died):
			_away_obituary(sheet, away[j])
			j += 1
		var f := _fold(sheet, obituary_title(world, defs, ob), obituary_sub(world, defs, ob, bands), func(body: VBoxContainer): _obituary_text(body, world, defs, ob))
		f.set_meta("obituary", int(ob.id))
		f.set_meta("name", String(ob.name))
	while j < away.size():
		_away_obituary(sheet, away[j])
		j += 1
	if only_yours and shown == 0:
		sheet.note("None of the people you have played have died.", Palette.MUTED)
	none.text = "No one of that name has died."
	none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # (a long line on a narrow phone wraps, as every sheet's words do)
	none.add_theme_font_size_override("font_size", UI.px(13))
	none.add_theme_color_override("font_color", Palette.MUTED)
	none.set_meta("obit_none", true)
	sheet.add(none)
	var narrow := func(text: String) -> void:
		query = text
		var q := text.strip_edges().to_lower()
		var any := false
		for f in none.get_parent().get_children():
			if f.has_meta("obituary"):
				f.visible = q == "" or String(f.get_meta("name", "")).to_lower().contains(q)
				any = any or f.visible
		none.visible = not any and q != ""
		sheet.fit(TALL)
	search.text = query
	search.text_changed.connect(narrow)
	search.text_submitted.connect(func(_t): search.release_focus())
	narrow.call(query)


## One of another land's dead: "slain by Orrin · Zug's band · Broadwold".
static func _away_obituary(sheet, it: Array) -> void:
	var ob: Array = it[2]
	var land := String(it[1])
	var f := _fold(sheet, String(ob[1]), "%s · %s" % [String(ob[2]), land] if String(ob[2]) != "" else land, func(body: VBoxContainer):
		body.add_child(_words(String(ob[3]), Palette.TEXT))
		body.add_child(_words("Their story is kept in %s, where they lived." % land, Palette.MUTED)))
	f.set_meta("obituary", int(ob[4]) if ob.size() > 4 else -1)
	f.set_meta("land", land)
	f.set_meta("name", String(ob[1]).get_slice(" · ", 0))


## "Sorrel · 41": the name and the age they died at.
static func obituary_title(world, defs, ob: Dictionary) -> String:
	var age: int = (int(ob.died) - int(ob.born)) / Clock.year_seconds(defs.config.calendar)
	return "%s · %d" % [String(ob.name), age]


## "slain by Orrin · Zug's band": how they died, and where they were of (if known).
static func obituary_sub(world, defs, ob: Dictionary, bands := {}) -> String:
	var how := EventText.end_words(defs, ob)
	if how.begins_with("died of "):
		how = how.substr(8)
	var of := home_of_dead(world, defs, ob, bands)
	return how if of == "" else "%s · %s" % [how, of]


## The opened obituary: the lifespan and the life story, in parts; then their family (0.98).
static func _obituary_text(body: VBoxContainer, world, defs, ob: Dictionary) -> void:
	body.add_child(_words(LifeStory.lifespan(world, defs, ob), Palette.TEXT))
	var lines := PackedStringArray()
	for sec in LifeStory.sections(world, defs, int(ob.id)):
		lines.append(" ".join(sec[1]))
	body.add_child(_words("\n\n".join(lines), Palette.TEXT))
	var fam := family_lines(world, int(ob.id))
	if not fam.is_empty():
		body.add_child(FoldStyle.heading("Family"))
		var l := _words("\n".join(fam), Palette.TEXT)
		l.set_meta("family", true)
		body.add_child(l)


## 0.98: a small family tree for `id`: "Partners: Hale and Tamsin (died)." then each descendant on
## a line, indented a step a generation ("Bree", "   Corwen, died"), oldest first, at most
## FAMILY_MOST of them; [] when there is nobody.
static func family_lines(world, id: int) -> PackedStringArray:
	var out := PackedStringArray()
	var partners := PackedStringArray()
	for p in Kin.partners(world, id):
		partners.append(String(p.name) + (" (died)" if p.dead else ""))
	if not partners.is_empty():
		out.append("%s: %s." % ["Partner" if partners.size() == 1 else "Partners", Words.and_list(partners)])
	var kids := PackedStringArray()
	_descend(world, id, 0, kids, {id: true})
	if not kids.is_empty():
		out.append("Children and theirs:")
		out.append_array(kids)
	return out


static func _descend(world, id: int, depth: int, out: PackedStringArray, seen: Dictionary) -> void:
	if depth >= FAMILY_DEPTH:
		return
	for c in Kin.children(world, id):
		if out.size() >= FAMILY_MOST:
			return
		var cid := int(c.id)
		if cid >= 0:
			if seen.has(cid):
				continue
			seen[cid] = true
		var how := ", still a child" if c.pending else (", died" if c.dead else "")
		out.append("%s%s%s" % ["   ".repeat(depth), String(c.name), how])
		if cid >= 0:
			_descend(world, cid, depth + 1, out, seen)


## 0.98: the obituaries' search box, styled as Help's.
static func _search_box() -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = "Search by name"
	e.clear_button_enabled = true
	e.custom_minimum_size = Vector2(0, 44)
	e.add_theme_font_size_override("font_size", UI.px(15))
	var field := UI.frame(Palette.PANEL)
	field.set_content_margin_all(8)
	field.shadow_size = 0
	for state in ["normal", "focus", "read_only"]:
		e.add_theme_stylebox_override(state, field)
	e.add_theme_color_override("font_color", Palette.TEXT)
	e.add_theme_color_override("font_placeholder_color", Palette.MUTED)
	e.add_theme_color_override("caret_color", Palette.HEARTH)
	e.add_theme_color_override("clear_button_color", Palette.MUTED)
	e.set_meta("obit_search", true)
	return e


## The band each of the dead was of, by id, from the deaths in the event log (a band's death says
## its band: Needs.die). Read once for the whole screen.
static func _bands_of_the_dead(world) -> Dictionary:
	var out := {}
	for ev in world.events:
		if ev.kind == "died" and not ev.who.is_empty() and ev.data.has("band"):
			out[int(ev.who[0])] = String(ev.data.band)
	return out


## The village or band someone who has died was of, in words ("" if nothing says): their band,
## the far place they had gone home to or came from, the village their bed was in, their home.
static func home_of_dead(world, defs, ob: Dictionary, bands := {}) -> String:
	var id := int(ob.id)
	if bands.has(id):
		return String(bands[id])
	var e = world.entities.get(id)
	if e == null or e.ai.has("undead"):
		return ""
	if e.ai.get("left") is Dictionary:
		var left: Dictionary = e.ai.left
		if String(left.get("home", "")) != "":
			return String(left.home)
		if String(left.get("from", "")) != "":
			return _cap(Places.label(world, String(left.from)))
	var pid := ""
	if e.bed is Vector2i:
		pid = History.place_at(world, e.bed)
	if pid == "":
		pid = Places.home_id(world, e)
	if pid != "":
		return _cap(Places.label(world, pid))
	if String(e.ai.get("from_far", "")) != "":
		return String(e.ai.from_far)
	return ""


static func _words(text: String, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", load("res://view/ui_theme.gd").px(13))
	l.add_theme_color_override("font_color", colour)
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	return l


## One person's story in its parts (a heading each), the wounds they carry, then what they have
## been up to lately (newest first, folded).
static func person(sheet, world, defs, entity_id: int, on_family := Callable()) -> void:
	var e = world.entities.get(entity_id)
	sheet.open("%s's story" % (e.name if e != null else "Someone"))
	if on_family.is_valid() and e != null and e.kind == "person":   # 0.45: the family tree
		sheet.nav("%s's family" % e.name, "", true, on_family)
	for sec in LifeStory.sections(world, defs, entity_id):
		sheet.add(FoldStyle.heading(String(sec[0])))
		sheet.note(" ".join(sec[1]), Palette.TEXT)
	if e != null and not e.injuries.is_empty():  # slice 3: the wounds they carry
		sheet.add(FoldStyle.heading("Wounds"))
		for inj in e.injuries:
			sheet.note(EventText.injury_words(world, defs, inj), Palette.TEXT if inj.get("treated", false) else Palette.DANGER)
	# 0.45: stepping out of home and back (dozens a day for anyone who works the land) told
	# nothing and read as leaving: Lately leaves them out.
	var home_id: String = Places.home_id(world, e) if e != null else ""
	var evs := LifeStory.events_of(world, entity_id).filter(func(ev): return not (ev.kind in ["left_place", "entered_place"] and home_id != "" and String(ev.data.get("place", "")) == home_id))
	if not evs.is_empty():
		var n := mini(evs.size(), RECENT)
		_fold(sheet, "Lately", "%d" % n, func(body: VBoxContainer):
			var lines := PackedStringArray()
			for i in range(evs.size() - 1, maxi(-1, evs.size() - RECENT - 1), -1):
				lines.append(EventText.line(evs[i], world, defs))
			body.add_child(_words("\n".join(lines), Palette.TEXT)))
	sheet.fit(TALL)


## What the world remembers of the player's line and their village (0.51: headed with the village
## the line calls home): 0.82, only the main points (sim/systems/history.gd), newest first, under
## a heading a year.
## 0.84 (lands): the other lands' main points in among these by when they happened, each ending with
## its land's name (" · Broadwold"), from each land's digest (view/lands_digest.gd).
static func homestead(sheet, world, defs) -> void:
	sheet.open("History · %s" % _cap(Villages.name_of(world, Villages.line_home(world))))
	var h: Array = world.homestead_history
	var all := []   # [t, this map's event's index (its words made as shown) or another land's sentence, land, order]
	for i in h.size():
		all.append([int(h[i].t), i, "", all.size()])
	for ld in Lands.other_lands(world):
		for it in ld[1].get("history", []):
			all.append([int(it[0]), String(it[1]), String(ld[1].get("name", "")), all.size()])
	if all.is_empty():
		sheet.note("Nothing is written yet.", Palette.TEXT)
		sheet.fit(TALL)
		return
	all.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[3] < b[3]))
	var cal: Dictionary = defs.config.calendar
	var year := -1
	var lines := PackedStringArray()
	for i in range(all.size() - 1, -1, -1):
		var t := int(all[i][0])
		var y := Clock.year(t, cal)
		if y != year:
			if not lines.is_empty():
				sheet.note("\n".join(lines), Palette.TEXT)
				lines = PackedStringArray()
			sheet.add(FoldStyle.heading("Year %d" % y))
			year = y
		var said := ""
		if all[i][1] is int:
			var ev: Dictionary = h[int(all[i][1])]
			said = ("A fight: " + FightText.sides_line(world, defs, ev)) if ev.kind == "fight" else EventText.sentence(ev, world, defs)
		else:
			said = "%s · %s" % [String(all[i][1]), String(all[i][2])]
		lines.append("%s %d  %s" % [_cap(Clock.season(t, cal)), Clock.day_of_season(t, cal), said])
	if not lines.is_empty():
		sheet.note("\n".join(lines), Palette.TEXT)
	sheet.fit(TALL)


static func _cap(s: String) -> String:
	return s if s.is_empty() else s.substr(0, 1).to_upper() + s.substr(1)


## 0.43: every fight written down (sim/systems/fights.gd), newest first: the homestead's own
## from its history, and any others the world still remembers. 0.82: a fold each, who fought
## whom in its header ("Orrin and Brida against a wolf"), when and where under it; who did what
## only once it is opened.
## 0.84 (lands): with the other lands' fights (each land's digest: view/lands_digest.gd) in among these
## by when they were, the land's name after when and where.
static func fights(sheet, world, defs) -> void:
	sheet.open("Fights")
	var all := []   # [t, the event, or [t, summary, heading, story], its land, order]
	for ev in fights_of(world):
		all.append([int(ev.t), ev, "", all.size()])
	for ld in Lands.other_lands(world):
		for it in ld[1].get("fights", []):
			all.append([int(it[0]), it, String(ld[1].get("name", "")), all.size()])
	all.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[3] < b[3]))
	if all.is_empty():
		sheet.note("No fights yet.", Palette.TEXT)
		sheet.fit(TALL)
		return
	for it in all:
		if it[1] is Dictionary:
			var ev: Dictionary = it[1]
			var f := _fold(sheet, fight_summary(world, defs, ev), FightText.heading(world, defs, ev), func(body: VBoxContainer):
				body.add_child(_words(" ".join(FightText.story(world, defs, ev)), Palette.TEXT)))
			f.set_meta("fight", int(ev.data.get("start", ev.t)))
		else:
			var d: Array = it[1]
			var f := _fold(sheet, String(d[1]), "%s · %s" % [String(d[2]), String(it[2])], func(body: VBoxContainer):
				body.add_child(_words(String(d[3]), Palette.TEXT)))
			f.set_meta("fight", int(d[0]))
			f.set_meta("land", String(it[2]))
	sheet.fit(TALL)


## Every fight written down on this map, newest first: the homestead's own from its history, and any
## others the world still remembers (one each).
static func fights_of(world) -> Array:
	var all := []
	var seen := {}
	for list in [world.homestead_history, world.events]:
		for ev in list:
			if ev.kind != "fight":
				continue
			var key := "%d|%s" % [int(ev.data.get("start", ev.t)), str(ev.who)]
			if seen.has(key):
				continue
			seen[key] = true
			all.append(ev)
	all.sort_custom(func(a, b): return int(a.t) > int(b.t))
	return all


## "Orrin and Brida against a wolf" (the sides, without the full stop).
static func fight_summary(world, defs, ev: Dictionary) -> String:
	var s := FightText.sides_line(world, defs, ev)
	return s.substr(0, s.length() - 1) if s.ends_with(".") else s
