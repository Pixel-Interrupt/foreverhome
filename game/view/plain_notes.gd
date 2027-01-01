extends RefCounted
## A definition's `notes` as the player reads them. The data's notes are written for both the
## builders and the player: they begin with the release that made the thing and often say whose
## note it answered ("0.57 (playtest: \"...\"): a tunic and leggings..."). The game carries no
## patch notes, so wherever a screen shows notes it shows `PlainNotes.of(notes)`: the release
## tags, and the brackets that are only provenance (a playtest's words, a file of the code, a
## Slice), are taken out; the description is left as it was written. tools/check_patch_notes.gd
## holds every shown note and Help page to it (tests/test_no_names.py).

static var _version: RegEx
static var _lead: RegEx
static var _name: RegEx   # 1.6.2: the code's own name for a thing (cut_hay, carry_mult), in a bracket


static func _init_rx() -> void:
	if _version != null:
		return
	_version = RegEx.create_from_string("^(0\\.\\d{2}|[1-9]\\.\\d{1,2})(\\.\\d)?\\+?")
	_name = RegEx.create_from_string("^[a-z0-9]+(_[a-z0-9]+)+\\s*([;,:]\\s*|$)")
	_lead = RegEx.create_from_string("^\\s*[:.;,]?\\s*")


## True when `s` from `at` begins with a release tag like 0.57, 0.54.2 or 0.31+.
static func _tag_at(s: String, at: int) -> int:
	_init_rx()
	if at > 0 and (s[at - 1].is_valid_int() or s[at - 1] == "."):
		return 0
	var m := _version.search(s.substr(at, 8))
	if m == null:
		return 0
	var n := m.get_end()
	var after := s.substr(at + n, 10)
	# A tag is followed by its colon, a bracket, or the end of a bracket: never by a word, so
	# "risk above 0.50 steadies" is a number, not a release.
	if after == "" or after[0] in [":", ";", ",", ")"] or after.begins_with(" (") or after.begins_with(" playtest"):
		return n
	if after.length() >= 3 and after.begins_with(". ") and after[2] == after[2].to_upper() and after[2] != after[2].to_lower():   # "0.40. A bench..."
		return n
	return 0


## Where the bracket opened at `at` closes (quotes may hold brackets), or -1.
static func _close(s: String, at: int) -> int:
	var depth := 0
	var quoted := false
	for i in range(at, s.length()):
		var c := s[i]
		if c == "\"":
			quoted = not quoted
		elif quoted:
			continue
		elif c == "(":
			depth += 1
		elif c == ")":
			depth -= 1
			if depth == 0:
				return i
	return -1


## Only provenance: a playtest, a file of the code, a Slice, or nothing but a tag.
static func _provenance(inner: String) -> bool:
	var t := inner.strip_edges()
	if t == "" or t.contains("playtest") or t.contains(".gd") or t.contains("systems/") or t.begins_with("Slice ") or t.begins_with("design ") or t.begins_with("piece "):
		return true
	return t.begins_with("it was ") or _name.sub(t, "") == ""


static func of(notes: String) -> String:
	var s := notes
	var out := ""
	var i := 0
	var sentence := true   # the next word starts a sentence
	while i < s.length():
		var n := _tag_at(s, i)
		if n > 0 and (i == 0 or s[i - 1] in [" ", "("]):
			# A release tag: drop it, a bracket of provenance after it, and its colon.
			var j := i + n
			while j < s.length() and s[j] == " ":
				j += 1
			if s.substr(j).begins_with("playtest"):
				j += "playtest".length()
				while j < s.length() and s[j] == " ":
					j += 1
			if j < s.length() and s[j] == "(":
				var k := _close(s, j)
				if k > 0:
					j = k + 1
			if i > 0 and s[i - 1] == "(":
				# "(0.42: an axe...)" -> "(an axe...)"; "(0.44)" or "(0.54.2; it was 8)" -> gone.
				var k2 := _close(s, i - 1)
				var rest := s.substr(j, k2 - j) if k2 > 0 else ""
				rest = _lead.sub(rest, "")
				if k2 > 0 and (rest == "" or _provenance(rest)):
					out = out.substr(0, out.length() - 1).rstrip(" ")
					i = k2 + 1
					continue
			while j < s.length() and s[j] in [":", ";", ",", "."]:
				j += 1
			while j < s.length() and s[j] == " ":
				j += 1
			i = j
			if out.ends_with("("):
				continue
			sentence = sentence or out.strip_edges() == "" or out.strip_edges().ends_with(".")
			continue
		var c := s[i]
		if c == "(":
			var k := _close(s, i)
			if k > 0 and _provenance(s.substr(i + 1, k - i - 1)):
				out = out.rstrip(" ")
				i = k + 1
				continue
			var named := _name.search(s.substr(i + 1, k - i - 1)) if k > 0 else null
			if named != null:   # "(tan_hide; a cow gives three hides)" -> "(a cow gives three hides)"
				out += "("
				i += 1 + named.get_end()
				continue
		if sentence and c != " ":
			c = c.to_upper()
			sentence = false
		out += c
		i += 1
	# Tidy what a removal leaves: doubled spaces, a colon left at the start.
	out = out.replace("  ", " ").strip_edges()
	while out.begins_with(":") or out.begins_with("."):
		out = out.substr(1).strip_edges()
	return out
