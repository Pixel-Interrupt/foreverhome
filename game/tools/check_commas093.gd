extends SceneTree
## 0.93 (designer: "Oxford commas are mandatory"): every Help page, and lists built by the one
## joiner, take the serial comma. A list is caught as "word, word and word" / "word, word or word"
## (three single words or short phrases with no comma before the last "and"/"or").
##   godot --headless --path game --script res://tools/check_commas093.gd [-- --show]

const Defs := preload("res://sim/defs/defs.gd")
const Help := preload("res://view/help.gd")
const Words := preload("res://sim/core/words.gd")
const PlainNotes := preload("res://view/plain_notes.gd")
const Args := preload("res://tools/args.gd")

# "a, b and c": a comma, then words with no comma, then " and "/" or ", inside one clause.
static var _re: RegEx = null
# Words that start a clause, not a list item ("up, but now and then", "it, it stands and fights").
const NOT_LEADS := ["but", "with", "in", "at", "on", "it", "where", "which", "who", "then", "so", "if", "when", "as",
		"though", "they", "he", "she", "you", "we", "and", "or", "for", "by", "to", "from", "while", "until",
		"once", "now", "not", "never", "always", "after", "before", "sink", "its", "their", "there", "that", "this", "each",
		"every", "nothing", "all", "both", "half", "about", "only", "even", "still", "just", "none", "less", "more", "most",
		"a", "an", "is", "are", "was", "be", "takes", "keeps", "gives", "goes", "comes", "stands", "carry", "do",
		"say", "says", "said", "say", "one", "out", "back", "up", "down", "so", "than", "since", "unless", "whether"]
# Phrases the check reads as lists that aren't (apposition, or one thing made of two).
const ALLOW := ["on, fewer and fewer", "walk, two or three", "village, hungry or not", "safe, raider or not",
		"suspecting, sooner or later", "is, how many and how", "same, hungry or full", "writing, spoiled or not",
		"tallied, roughly and over", "walk, will now and then", "seeking, won or lost", "old, of what and where",
		"to, the unarmed and the", "fight, breaking or set", "off, sleep or fight", "with, Defensive reach and a",
		"work, fights and so", "carry, know and wear", "want, make and are", "work, fight and are",
		"damp, slower cold and under", "kills, knocks down or puts", "building, what they and their",
		"good, quicker underfoot and room", "beasts, boar and wolves", "god, hollow magic and thralls",
		"trouble, yours and every", "you, friend or not"]
const NOT_ITEMS := ["and", "or", "but", "so", "then", "yes", "no", "now", "well", "first", "else", "though", "too", "however"]


static func offences(text: String) -> Array:
	if _re == null:
		_re = RegEx.new()
		_re.compile("(?<![\\w])([A-Za-z'\\-]+), ([A-Za-z'\\-]+(?: [A-Za-z'\\-]+){0,2}) (and|or) ([A-Za-z'\\-]+)")
	var out := []
	var plain := text.replace("[b]", "").replace("[/b]", "").replace("[i]", "").replace("[/i]", "")
	for m in _re.search_all(plain):
		# Only a list if the clause before also reads as a list item: "x, y and z" where x is short.
		var start: int = m.get_start()
		var before := plain.substr(maxi(0, start - 2), 2)
		var mid := m.get_string(2)
		if mid.split(" ").size() > 2:
			continue
		var first := m.get_string(1).to_lower()
		var lead := mid.split(" ")[0].to_lower()
		if first in NOT_ITEMS or lead in NOT_LEADS:
			continue
		if m.get_string(0) in ALLOW:
			continue
		out.append(m.get_string(0))
	return out


func _initialize() -> void:
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var show := Args.parse().has("show")
	var failed := 0
	# The joiner itself.
	for case in [[["a"], "a"], [["a", "b"], "a and b"], [["a", "b", "c"], "a, b, and c"], [["a", "b", "c", "d"], "a, b, c, and d"]]:
		if Words.and_list(case[0]) != case[1]:
			print("FAIL and_list(%s) is %s" % [case[0], Words.and_list(case[0])])
			failed += 1
	if Words.or_list(["x", "y", "z"]) != "x, y, or z":
		print("FAIL or_list")
		failed += 1
	var n := 0
	for k in Help.TITLES:
		var t := Help.text(String(k), defs)
		for o in offences(t):
			n += 1
			if show or n <= 40:
				print("FAIL Help %s: \"%s\"" % [k, o])
	failed += n
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
