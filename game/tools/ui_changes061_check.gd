extends SceneTree
## 0.61 (playtest: "main menu - let's add a changelog. a few bullets for each release, and give
## each release a snappy name"): Menu → Changes, driven headless on a phone-wide screen.
##  1. the menu, 411 wide (the phone's width in the game's units) and 888 tall (as check_ui046):
##     it fits without scrolling, nothing runs past the right edge, every button's words fit it,
##     and it has Changes.
##  2. the changelog (view/changelog.gd): newest first, each release once, every minor from the
##     first on, a name of 1-4 words (each its own) and 1-6 bullets; the newest is no older than
##     export_presets.cfg's version/name and that version has an entry (a release that forgets its
##     entry fails here; the version is bumped at the build).
##  3. Changes opens the screen: a heading "0.NN · Name" for every release, the export's first;
##     "This version" by the running game's; it scrolls by touch (a deadzone, nothing on the page
##     stops a drag); nothing past the right edge; Close closes it.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_changes061_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Changelog := preload("res://view/changelog.gd")

const PHONE := Vector2(411, 888)

var m
var n := 0
var failed := 0


const NO_GAME := ["1.4"]   # releases with no build of the game: the pictures page and the studio

func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m._booting:
		return false
	match n:
		5:
			m._open_menu()
			_phone(m.menu)
		9:
			_menu()
			_entries()
			var b = _button(m.menu, "Changelog")   # (0.82: called the Changelog)
			if b != null:
				b.pressed.emit()
			_phone(m.changes_screen)
		13:
			_screen()
		16:
			var sc: ScrollContainer = m.changes_screen._scroll
			check("3: the page scrolls", sc.scroll_vertical >= 400, "at %d" % sc.scroll_vertical)
			var close = _button(m.changes_screen, "Close")
			check("3: the screen has Close", close != null)
			if close != null:
				close.pressed.emit()
			check("3: Close closes it", not m.changes_screen.visible)
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


## Lays a full-screen control out at the phone's size.
func _phone(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_TOP_LEFT)
	c.position = Vector2.ZERO
	c.size = PHONE


func _menu() -> void:
	var sc: ScrollContainer = m.menu._scroll
	var tall: float = sc.get_child(0).size.y
	check("1: the menu fits the screen", tall <= sc.size.y + 0.5, "%.0f > %.0f" % [tall, sc.size.y])
	check("1: nothing in the menu runs past the right edge", _over(m.menu) == "", _over(m.menu))
	var clipped := []
	for b in m.menu.find_children("*", "Button", true, false):
		if not b.is_visible_in_tree():
			continue
		var f: Font = b.get_theme_font("font")
		var sb: StyleBox = b.get_theme_stylebox("normal")
		var need: float = f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x + sb.get_minimum_size().x
		if need > b.size.x + 0.5:
			clipped.append("%s (%.0f of %.0f)" % [b.text, need, b.size.x])
	check("1: every menu button's words fit it", clipped.is_empty(), ", ".join(clipped))
	check("1: the menu has the Changelog", _button(m.menu, "Changelog") != null)


func _entries() -> void:
	var rel: Array = Changelog.RELEASES
	check("2: there are releases", rel.size() > 0)
	if rel.is_empty():
		return
	var bad := []
	var names := {}
	var versions := {}
	for i in rel.size():
		var r: Dictionary = rel[i]
		var v := String(r.get("version", ""))
		var nm := String(r.get("name", "")).strip_edges()
		var words := nm.split(" ", false).size()
		if not (v.split(".").size() == 2 and Changelog.minor_of(v) == v) and not (v.split(".").size() == 3 and versions.has(Changelog.minor_of(v)) == false and rel.any(func(o): return String(o.version) == Changelog.minor_of(v))):
			bad.append("%s: a version is major.minor (or a named patch above its own minor's entry)" % v)
		if versions.has(v):
			bad.append("%s: twice" % v)
		versions[v] = true
		if i > 0 and Changelog.compare_full(v, String(rel[i - 1].version)) >= 0:
			bad.append("%s: not newest first (after %s)" % [v, rel[i - 1].version])
		if words < 1 or words > 5:   # (0.79.1: the designer's "Cleaning House II: Electric Boogaloo")
			bad.append("%s: a name of 1-5 words (%s)" % [v, nm])
		if names.has(nm.to_lower()):
			bad.append("%s: the name %s is %s's" % [v, nm, names[nm.to_lower()]])
		names[nm.to_lower()] = v
		var bullets: Array = r.get("bullets", [])
		if bullets.size() < 1 or bullets.size() > 6:
			bad.append("%s: %d bullets (1-6)" % [v, bullets.size()])
		for b in bullets:
			if String(b).strip_edges() == "":
				bad.append("%s: an empty bullet" % v)
		var d := String(r.get("date", ""))
		if d != "" and Changelog.shown_date(d) == "":
			bad.append("%s: a date is YYYY-MM-DD (%s)" % [v, d])
	check("2: every entry is well formed", bad.is_empty(), "; ".join(bad))
	# Every minor from the oldest to the newest is there (patch releases fold into their minor).
	var oldest: PackedStringArray = String(rel[-1].version).split(".")
	var newest: PackedStringArray = String(rel[0].version).split(".")
	# 1.0: across a major: a major's minors run from 0 (the oldest's own from its first entry) to its
	# last entry (the newest's to the newest)
	var missing := []
	for ma in range(int(oldest[0]), int(newest[0]) + 1):
		var lo: int = int(oldest[1]) if ma == int(oldest[0]) else 0
		var hi: int = int(newest[1]) if ma == int(newest[0]) else -1
		if hi < 0:
			for v in versions:
				var parts: PackedStringArray = String(v).split(".")
				if int(parts[0]) == ma:
					hi = maxi(hi, int(parts[1]))
		for mi in range(lo, hi + 1):
			if not versions.has("%d.%d" % [ma, mi]) and not "%d.%d" % [ma, mi] in NO_GAME:
				missing.append("%d.%d" % [ma, mi])
	check("2: no release is left out", missing.is_empty(), ", ".join(missing))
	var preset := _preset_version()
	check("2: the export has a version", preset != "", "no version/name in export_presets.cfg")
	check("2: the newest entry (%s) is no older than the export's %s" % [rel[0].version, preset], Changelog.compare_full(String(rel[0].version), preset) >= 0 or String(rel[0].version) == Changelog.minor_of(preset))   # (0.83.1: an unnamed patch folds into its minor's entry)
	check("2: the export's version %s has an entry" % Changelog.minor_of(preset), versions.has(Changelog.minor_of(preset)))
	# 0.79.1: project.godot's application/config/version had stayed at 0.73.0 since 0.73, so the game
	# (the Arena's record, "This version") named the wrong release. It is set with the export's.
	var game_v := String(ProjectSettings.get_setting("application/config/version", ""))
	check("2: the game's own version (%s) is the export's (%s)" % [game_v, preset], game_v == preset)


func _screen() -> void:
	var s = m.changes_screen
	check("3: Changes opens the screen", s.visible)
	var rel: Array = Changelog.RELEASES
	var missing := []
	for r in rel:
		var l = s.headings.get(String(r.version))
		if l == null or not l.is_visible_in_tree() or String(l.text).get_slice("\n", 0) != "%s · %s" % [r.version, r.name]:   # (0.82: a fold's header, its date under it)
			missing.append(String(r.version))
	check("3: a heading for every release", missing.is_empty(), ", ".join(missing))
	var top = s.headings.get(String(rel[0].version))
	var all_heads: Array = s.headings.values()
	check("3: the newest is first", top != null and all_heads.all(func(h): return h.global_position.y >= top.global_position.y))
	var running := String(ProjectSettings.get_setting("application/config/version", ""))
	var tags: Array = s.headings.values().filter(func(h): return String(h.text).get_slice("\n", 1).contains("This version"))   # (0.82: inside the fold's header)
	if Changelog.entry_for(running) != "":
		var mine = s.headings[Changelog.entry_for(running)]
		check("3: \"This version\" marks %s, and only it" % Changelog.entry_for(running), tags.size() == 1 and tags[0] == mine, "%d tags" % tags.size())
	check("3: nothing on the screen runs past the right edge", _over(s) == "", _over(s))
	var sc: ScrollContainer = s._scroll
	check("3: the page touch-scrolls (a deadzone, no horizontal scroll)", sc.scroll_deadzone > 0 and sc.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED)
	var stops: Array = sc.find_children("*", "Control", true, false).filter(func(c): return c.mouse_filter == Control.MOUSE_FILTER_STOP and c.get_class() != "VScrollBar" and c.get_class() != "HScrollBar")
	check("3: nothing on the page stops a drag", stops.is_empty(), "%s" % [stops.map(func(c): return c.get_class())])
	var tall: float = sc.get_child(0).size.y
	check("3: there is more than a screen of it", tall > sc.size.y, "%.0f in %.0f" % [tall, sc.size.y])
	sc.scroll_vertical = 600


func versions_has(v: String) -> bool:
	return Changelog.RELEASES.any(func(r): return String(r.version) == v)


## version/name of the first export preset ("0.60.0"), or "".
func _preset_version() -> String:
	var cf := ConfigFile.new()
	if cf.load("res://export_presets.cfg") != OK:
		return ""
	for sec in cf.get_sections():
		if sec.ends_with(".options") and cf.has_section_key(sec, "version/name"):
			return String(cf.get_value(sec, "version/name"))
	return ""


func _over(under: Control) -> String:
	for c in under.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and not (c is ScrollBar) and c.get_global_rect().end.x > PHONE.x + 1.0:
			return "%s '%s' ends at %.0f of %.0f" % [c.get_class(), c.get("text") if c.get("text") != null else "", c.get_global_rect().end.x, PHONE.x]
	return ""


func _button(under: Node, text: String):
	for b in under.find_children("*", "Button", true, false):
		if String(b.text) == text and b.is_visible_in_tree():
			return b
	return null
