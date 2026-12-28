extends RefCounted
## 0.99 (apprentice): the apprenticeship on the screen (sim/systems/apprentice.gd). When a new
## character has been made (the new-world flow's Begin, "A new character arrives", a new land) and
## the dream has been woken from or turned down, `open` asks what they were apprenticed in: a modal
## card, a row an apprenticeship (every skill they have none of, then the hollow art), each with what
## it gives and its first use; "Choose for me" picks as a villager would (their leanings). The hollow
## art warns first (its lasting price, and their god leaving them). Taken, a card says the title, the
## first use, and where a master of it lives. Nothing is saved but through the `apprentice` command.
## 0.99 (npe_three_isles): chosen inside the tutorial dream, between its first night and its second
## (view/dream_view.gd): `open(real, done)` puts it on the real world (put aside while the dream is on
## screen), which is saved there and then, and `done` goes on to the next night.

const Apprentice := preload("res://sim/systems/apprentice.gd")
const Gods := preload("res://sim/systems/gods.gd")
const Pictures := preload("res://view/pictures.gd")
const Palette := preload("res://view/palette.gd")
const Places := preload("res://sim/systems/places.gd")
const Commands := preload("res://sim/core/commands.gd")

const TITLE := "Your apprenticeship"

var m   # view/main.gd
var target = null          # 0.99: the world it is chosen in (the real one, while dreaming); null: the one on screen
var on_done := Callable()  # 0.99: what follows once it is chosen (the dream's next night)


func _init(p_main) -> void:
	m = p_main


## The picture of an apprenticeship: the skill's, or the hollow art's own.
static func picture(defs, id: String) -> Texture2D:
	return Pictures.spell(defs, Apprentice.ART) if Apprentice.is_art(id) else Pictures.skill(defs, id)


static func _cap(s: String) -> String:
	return s if s.is_empty() else s.substr(0, 1).to_upper() + s.substr(1)


func _w():
	return target if target != null else m.world


## The card: modal (a tap beside it does nothing); a row a choice. `on`: the world to choose it in
## (0.99: the real one, from inside the dream), `done` what follows.
func open(on = null, done := Callable()) -> void:
	target = on
	on_done = done
	var pc = _w().pc_entity()
	if pc == null or not Apprentice.due(pc):
		_finish()
		return
	var defs = m.defs
	var opts: Array = Apprentice.choices(defs, pc)
	if opts.is_empty():
		pc.ai.erase(Apprentice.DUE)
		_finish()
		return
	m._stop_time()
	m.sheet.open(TITLE)
	m.sheet.note("Before all this, %s served an apprenticeship. In what? It gives you that skill at level %d, a first use of it, and word of a master who knows more." % [pc.name, int(Apprentice.LEVEL)], Palette.TEXT)
	for id in opts:
		var sid: String = id
		var more := "%s\n\n%s" % [Apprentice.gives_words(defs, pc, sid), "You'll hear where someone who knows it well lives."]
		if Apprentice.is_art(sid):
			more += "\n\nThe hollow art has its price: you'll be asked first."
		var b: Button = m.sheet.action(_cap(Apprentice.title_for(defs, sid)), Apprentice.gives_words(defs, pc, sid), true, func(): _pick(sid), more, picture(defs, sid))
		b.set_meta("appr", sid)
		if Apprentice.is_art(sid):
			# 0.99.1 (the designer, NPE notes: the name showed twice, the red copy over the words under
			# it): the button's own text stays hidden (its words are laid inside it); its title is red
			for t in b.find_children("*", "Label", true, false):
				if t.has_meta("inside_title"):
					t.add_theme_color_override("font_color", Palette.DANGER)
	m.sheet.back_to("Choose for me", func():
		var pick: String = Apprentice.choose(_w(), defs, pc, Apprentice.choices(defs, pc).filter(func(x): return not Apprentice.is_art(x)))
		if pick != "":
			_take(pick), false)
	m.sheet.fit(0.86)


func _pick(id: String) -> void:
	if Apprentice.is_art(id):
		_warn()
	else:
		_take(id)


## The hollow art's warning: what it costs, before it is taken.
func _warn() -> void:
	var pc = _w().pc_entity()
	var defs = m.defs
	m.sheet.open(TITLE + " · the hollow art")
	m.sheet.note("The hollow art lets you pay a spell's price from someone beside you instead of yourself. It can't be unlearned.", Palette.TEXT)
	var lines := PackedStringArray()
	lines.append("Every god holds it taboo: no god will have you while you live.")
	var lw := Gods.leave_words(_w(), defs, pc)
	if lw != "":
		lines.append(lw)
	lines.append("Knowing it, you long for company sooner, for good.")
	lines.append("Anyone who sees you draw on someone thinks much less of you.")
	m.sheet.note(" ".join(lines), Palette.DANGER)
	var b: Button = m.sheet.sure_action("Take up the hollow art", Apprentice.gives_words(defs, pc, Apprentice.ART), true, func(): _take(Apprentice.ART), "", picture(defs, Apprentice.ART))
	b.set_meta("appr", Apprentice.ART)
	m.sheet.back_to("Back", func(): open(), false)
	m.sheet.fit(0.86)


func _take(id: String) -> void:
	if target != null:
		var why: String = Commands.apply(target, m.defs, {"type": "apprentice", "skill": id})
		if why != "":
			m.hud.toast(why, Palette.TEXT)
			return
		m.store.flush()
		if m.store.save(target, m.defs, m.version) != OK:   # (the dream is never saved; the world it was dreamt from is, with this)
			m.hud.toast("Saving failed. It will try again on waking.", Palette.DANGER)
			m.set_meta("save_on_wake", true)
	elif not m._command({"type": "apprentice", "skill": id}):
		return
	_told(id)


## What it gave: the title, the first use, the master's word.
func _told(id: String) -> void:
	var pc = _w().pc_entity()
	var defs = m.defs
	m.sheet.open(_cap(Apprentice.title_for(defs, id)))
	m.sheet.note(Apprentice.gives_words(defs, pc, id, true, Apprentice.first_given(_w(), pc)), Palette.TEXT, picture(defs, id))
	var master := ""
	var piece := {}
	for it in pc.ai.get("news", []):
		if String(it.get("k", "")) == "master" and String(it.get("s", "")) == id:
			piece = it
	if not piece.is_empty():
		master = "Your old master spoke of %s of %s, who knows %s well: someone to learn more from. It's in your News." % [String(piece.nm), Places.label(_w(), String(piece.p)), Apprentice.label(defs, id).to_lower()]
	else:
		master = "Your old master knew of nobody near who knows it well: you'll have to look."
	m.sheet.note(master, Palette.MUTED)
	if target != null:
		m.sheet.note("You'll try it in the next dream.", Palette.MUTED)
		m.sheet.back_to("Dream on", func():
			m.sheet.close()
			_finish(), false)
	else:
		m.sheet.back_to("Into the world", func():
			m.sheet.close()
			m._first_day(), false)   # 1.3 (first_day): the new character's first page, as they go into the world
	m.sheet.fit()
	m._refresh_hud()


## 0.99: chosen (or nothing to choose) inside the dream: on to what follows.
func _finish() -> void:
	var done := on_done
	target = null
	on_done = Callable()
	if done.is_valid():
		done.call()
