extends SceneTree
## No patch notes in the game: every Help page, and the notes of every definition a screen
## shows (through view/plain_notes.gd), carry no release tag ("0.57", "0.54.2"), no "new in",
## no playtest provenance and no file of the code. The player's name is held out of everything
## by scripts/scrub_name.py; this holds out what the player reads.
## 0.61: the release history has one place, Menu → Changes (view/changelog.gd): a version and a
## name heading each release there, and its bullets are held to the same plain words (no tag,
## no provenance, no code), as is the name. Help still has no history and no versions.
##   godot --headless --path game --script res://tools/check_patch_notes.gd [-- --print]
## Prints each problem, then "ALL PASS" or "FAILED n"; --print lists every shown note as read.

const Defs := preload("res://sim/defs/defs.gd")
const Args := preload("res://tools/args.gd")
const Help := preload("res://view/help.gd")
const Changelog := preload("res://view/changelog.gd")
const PlainNotes := preload("res://view/plain_notes.gd")
const Traits := preload("res://sim/systems/traits.gd")

## The kinds whose notes the screens show (item cards and the almanac, stances, spells, peoples,
## sicknesses, needs, aims, building plans).
const SHOWN := ["items", "intents", "methods", "spells", "peoples", "diseases", "needs", "goals", "structures", "crops", "skills"]

var failed := 0


func _bad(text: String) -> String:
	# A tag as the data and Help write one: "0.57:", "(0.54.2;", "0.31+", "0.57 (", "[b]0.59.0[/b]".
	var rx := RegEx.create_from_string("(?<![\\d.])(0\\.\\d{2}|[1-9]\\.\\d{1,2})(\\.\\d)?(?=\\+|[:;,)]| \\(| playtest|\\[/b\\]|\\. [A-Z])|(?<![\\d.])0\\.\\d{1,2}\\.0\\b")
	var m := rx.search(text)
	if m != null:
		return "a release tag (%s)" % m.get_string()
	m = RegEx.create_from_string("[a-z]_[a-z]").search(text)   # 1.6.2 (npe_notes_tidied): "1.6 (gathering_purposes): mining to level 50."
	if m != null:
		return "a name from the code (%s)" % text.substr(maxi(0, m.get_start() - 12), 30)
	for w in ["playtest", "release note", "new in 0.", "Things to try", ".gd", "systems/"]:
		if text.contains(w):
			return "\"%s\"" % w
	return ""


func _initialize() -> void:
	var args := Args.parse()
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("FAILED: the data doesn't load")
		quit(1)
		return
	var shown := 0
	for g in Help.GROUPS:
		for k in g[1]:
			var why := _bad(Help.text(String(k), defs))
			if why != "":
				failed += 1
				print("FAIL Help %s has %s" % [k, why])
	if Help.TITLES.has("try"):
		failed += 1
		print("FAIL Help still has the release notes' topic")
	for k in Help.TITLES:   # (the history is Menu → Changes, not a Help page)
		var t := String(Help.TITLES[k]).to_lower()
		if t.contains("change") and (t.contains("log") or t.contains("what")) or t.contains("release") or t.contains("version"):
			failed += 1
			print("FAIL Help has a history topic: %s" % Help.TITLES[k])
	# The changelog's words: the version is the heading's alone, and no "who asked".
	var lines := 0
	for r in Changelog.RELEASES:
		for line in [String(r.name)] + Array(r.bullets):
			lines += 1
			var why := _bad(line)
			for w in ["asked for", "the player", "the designer", "requested", "by request"]:
				if why == "" and line.to_lower().contains(w):
					why = "\"%s\"" % w
			if why != "":
				failed += 1
				print("FAIL changelog %s has %s: %s" % [r.version, why, line.substr(0, 160)])
	var notes := []
	for kind in SHOWN:
		for id in defs.listed(kind):
			notes.append(["%s/%s" % [kind, id], String(defs.get_def(kind, id).get("notes", ""))])
	for t in Traits.list(defs):
		notes.append(["trait/%s" % t.id, String(t.get("notes", ""))])
	for n in notes:
		if n[1] == "":
			continue
		shown += 1
		var plain := PlainNotes.of(n[1])
		if args.has("print"):
			print("%s: %s" % [n[0], plain])
		var why := _bad(plain)
		if why != "":
			failed += 1
			print("FAIL %s shows %s: %s" % [n[0], why, plain.substr(0, 160)])
	# The cleaning itself, on the shapes the data uses.
	var cases := {
		"0.57 (playtest: \"more (and better) clothes\"): a tunic of wool.": "A tunic of wool.",
		"Hold ground (0.44, with allies about: the foe first). Then strike.": "Hold ground (with allies about: the foe first). Then strike.",
		"Reach level 50 (0.54.2; it was 10) in the skill. 0.54: its theme is the skill's.": "Reach level 50 in the skill. Its theme is the skill's.",
		"Takes up a club (0.42). Risk above 0.50 steadies the nerve.": "Takes up a club. Risk above 0.50 steadies the nerve.",
		"0.38 playtest (\"chickens (maybe)\"): a nest box.": "A nest box.",
		"A goat's day (Slice 5). Drink it.": "A goat's day. Drink it.",
		"0.40. A bench (0 scraping by .. 4 rich).": "A bench (0 scraping by .. 4 rich).",
		"1.6 (gathering_purposes): mining to level 50.": "Mining to level 50.",
		"A tanned hide (tan_hide; 1.6: a cow gives three hides): tougher.": "A tanned hide (a cow gives three hides): tougher.",
		"It lets you carry more (carry_mult). Quarter the speed (1.5 a day).": "It lets you carry more. Quarter the speed (1.5 a day).",
		"0.31+ (design 4.3 tier 2; systems/standing.gd). Settles toward a base.": "Settles toward a base.",
	}
	for c in cases:
		var got := PlainNotes.of(c)
		if got != cases[c]:
			failed += 1
			print("FAIL PlainNotes.of(%s) = %s" % [c, got])
	print("%d notes, %d Help pages and %d changelog lines read" % [shown, Help.TITLES.size(), lines])
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
