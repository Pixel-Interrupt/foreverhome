extends RefCounted
## What someone is doing, as words: a label's first word made its doing word ("Dig roots" ->
## "Digging roots"), for the floater over a worker's head (MapView._doing_words) and the chore
## board's "Hale is milking" (Chores._on_words). One rule for both.
## 0.72 (playtest: "When someone is casting warding the little pop notification is 'Wardinging'"):
## a word that is already a doing word stays as it is, and a spell worked over time says it is
## being cast ("Casting Warding") unless its name is itself a deed ("Tend the land").

## Short words that end consonant-vowel-consonant but are said on the first syllable: no doubling.
const NO_DOUBLE := ["open", "edit", "offer", "enter", "visit", "listen"]
## Words that end in "ing" and are verbs as they stand: these still take it ("Bringing").
const ING_VERBS := ["bring", "sing", "sling", "sting", "swing", "fling", "cling", "wring", "string", "spring", "ring", "ding", "ping", "wing", "king"]


## "dig" -> "digging", "make" -> "making", "tie" -> "tying", "see" -> "seeing", "warding" ->
## "warding". Lower case in, lower case out.
static func verb(word: String) -> String:
	var v := word.to_lower()
	if v == "":
		return v
	if v.ends_with("ing") and v.length() >= 5 and not v in ING_VERBS:
		return v   # already what someone is doing ("warding", "spinning")
	if v.ends_with("ie"):
		return v.left(v.length() - 2) + "ying"   # tie -> tying
	if v.ends_with("ee") or v.ends_with("oe") or v.ends_with("ye") or v == "be":
		return v + "ing"   # see, hoe, dye
	if v.ends_with("e") and v.length() > 2:
		return v.left(v.length() - 1) + "ing"   # make -> making
	if _doubles(v):
		return v + v[-1] + "ing"   # cut -> cutting, spin -> spinning
	return v + "ing"


## One syllable ending consonant-vowel-consonant (not w, x or y): the last letter doubles.
static func _doubles(v: String) -> bool:
	if v.length() < 3 or v.length() > 4 or v in NO_DOUBLE:
		return false
	const VOWELS := "aeiou"
	if v[-1] in "wxy" or v[-1] in VOWELS or not v[-2] in VOWELS or v[-3] in VOWELS:
		return false
	if v.length() == 4 and v[0] in VOWELS:
		return false   # (omit, edit: two syllables)
	return true


## "Dig roots" -> "Digging roots"; "Warding" -> "Warding"; "" stays "".
static func of_label(label: String) -> String:
	var words := label.split(" ", false)
	if words.is_empty():
		return label
	var v := verb(words[0])
	words[0] = v.left(1).to_upper() + v.substr(1)
	return " ".join(words)


## A spell being worked over time (Magic.begin_channel, Enchant: the `channel` action): an
## enchantment, or any spell whose name is a thing rather than a deed, is "Casting <its name>";
## one whose name is a deed reads as one ("Tend the land" -> "Tending the land").
static func spell(defs, id: String) -> String:
	if id == "" or not defs.has("spells", id):
		return "Casting"
	var d: Dictionary = defs.get_def("spells", id)
	var label := String(d.get("label", ""))
	if label == "":
		return "Casting"
	if String(d.get("kind", "")) == "enchant" or not is_deed(label):
		return "Casting %s" % label
	return of_label(label)


## Spell names that begin with a deed (a verb), as the data names them: the rest are things.
const SPELL_DEEDS := ["tend", "mend", "keep", "knit", "ward", "unweave", "dispel", "lay", "raise", "quicken", "calm"]


static func is_deed(label: String) -> bool:
	return label.get_slice(" ", 0).to_lower() in SPELL_DEEDS
