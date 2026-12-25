extends RefCounted
## 0.65 (phase 2): what the UI checks read off a compact row (view/rows.gd) and a fold: a row's
## chips and their tones, the small button at its end, whether it sits in a fold, opening one.


## A compact row's chips: [[stat id, words, tone], ...] ("" stat for a chip of words).
static func chips(b) -> Array:
	var out := []
	if b == null:
		return out
	for c in b.find_children("*", "HBoxContainer", true, false):
		if c.has_meta("chip"):
			out.append([String(c.get_meta("stat", "")), String(c.get_meta("chip")), String(c.get_meta("tone", ""))])
	return out


## Whether `b` has a chip with these words (and this stat picture, unless "") in this tone.
static func has_chip(b, stat: String, words: String, tone: String) -> bool:
	for c in chips(b):
		if (stat == "" or c[0] == stat) and c[1] == words and c[2] == tone:
			return true
	return false


## The small square button at a compact row's right end (Sheet.compact's `side`), or null.
static func side_of(b):
	var p = b.get_parent() if b != null else null
	while p != null and not p.has_meta("compact_line"):
		p = p.get_parent()
		if p is ScrollContainer:
			return null
	if p == null:
		return null
	for c in p.get_children():
		if c is Button and c.has_meta("side"):
			return c
	return null


## 0.82: a fold's header (Sheet.begin_fold, FoldStyle): the fold look, an arrow, no "+" / "−" in its words.
static func is_fold(b) -> bool:
	return b is Button and b.has_meta("fold")


static func fold_open(b) -> bool:
	return bool(b.get_meta("fold_open", false))


## Opens every closed fold of the sheet whose words contain `word`.
static func open_fold(sheet, word: String) -> void:
	for b in sheet._rows.find_children("*", "Button", true, false):
		if is_fold(b) and not fold_open(b) and String(b.text).contains(word):
			b.pressed.emit()


## The words of the fold `b` sits in ("" when it is in none).
static func fold_of(sheet, b) -> String:
	var p = b.get_parent() if b != null else null
	while p != null and p != sheet._rows:
		if p.get_parent() == sheet._rows and p is VBoxContainer and p.get_index() > 0:
			var head = sheet._rows.get_child(p.get_index() - 1)
			if head is Button and is_fold(head):
				return String(head.text)
		p = p.get_parent()
	return ""
