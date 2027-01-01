extends RefCounted
## 1.6 (regard_why, kindness_ideas): a regard's reasons, and what would raise it, in words
## (sim/systems/regard.gd gives both). One short line each, for the card a hold on the number shows and
## the top of Kindness.

const Words := preload("res://sim/core/words.gd")
const Places := preload("res://sim/systems/places.gd")
const Quality := preload("res://sim/systems/quality.gd")
const Regard := preload("res://sim/systems/regard.gd")
const Repute := preload("res://sim/systems/repute.gd")
const Kindness := preload("res://sim/systems/kindness.gd")

const BROUGHT := {"food": "food", "water": "water", "fuel": "firewood"}


## The two or three reasons that count for most, the biggest first, one line each; [] when nothing has.
static func reasons(world, defs, who, pc) -> Array:
	var out := []
	for p in Regard.reasons(world, defs, who, pc):
		var w := reason(world, defs, who, pc, p)
		if w != "":
			out.append(w)
	return out


static func reason(world, defs, who, pc, p: Dictionary) -> String:
	var mine := Places.mid(world, Places.home_id(world, pc))
	var theirs := Places.mid(world, Places.home_id(world, who))
	var good: bool = float(p.v) > 0.0
	var n := int(p.get("n", 1))
	var d: Dictionary = p.get("ev", {}).get("data", {})
	match String(p.k):
		"theirs":
			return "%s %s's way of life." % ["Likes" if good else "Dislikes", mine]
		"yours":
			return ("You fit in with %s's ways." if good else "You don't fit in with %s's ways.") % theirs
		"woods":
			return "%s cleared its woods." % _cap(mine)
		"gift":
			var thing := thing_words(defs, String(d.get("item", "")), int(d.get("q", 0)))
			return "You gave them %s." % thing if n == 1 else "You gave them %s, among other gifts." % thing
		"favour":
			if String(d.get("what", "")) == "food" and bool(d.get("short", false)):
				return "You fed them when they were going hungry."
			return "You brought them %s." % BROUGHT.get(String(d.get("what", "")), "what they needed")
		"chat":
			return "You had a good talk." if n == 1 else "You've had some good talks."
		"hand":
			return "You worked for %s." % theirs if n == 1 else "You've often worked for %s." % theirs
		"built":
			var type := String(d.get("type", ""))
			return "You helped build %s's %s." % [theirs, String(defs.get_def("structures", type).label).to_lower()] if defs.has("structures", type) else "You helped %s build." % theirs
		"healed":
			return "You treated them."
		"healed_kin":
			return "You treated someone they live with."
		"theft":
			return "You stole from %s." % theirs
		"suspect":
			return "They think you stole from %s." % theirs
		"blow":
			return "You attacked them."
		"blow_kin":
			return "You attacked someone they live with."
		"blow_seen":
			return "They saw you attack someone."
		"raid":
			return "You raided %s." % theirs
		"foiled":
			return "You saw a raider off from %s." % theirs
		"kept":
			return "You kept your word."
		"broke":
			return "You broke your word."
		"helped":
			return "You said yes when they asked for help."
		"refused":
			return "You said no when they asked for help."
		"unanswered":
			return "They asked for help, and you never answered."
		"taught":
			return "You taught them."
		"learned":   # 1.6 (sim/systems/gratitude.gd)
			return "You taught them something they didn't know."
		"lesson":
			return "You practised well with them."
		"dark":
			return "They saw you work hollow magic."
		"traded":
			return "You traded with them." if n == 1 else "You often trade with them."
		"visit":
			return "You've called on each other."
		"hosted":
			return "Your home took them in."
		"feast":
			return "You've feasted together."
		"meat":
			return "You brought home meat for everyone."
		"grudge":
			return "They hold a grudge against you."
		"partner":
			return "You're partners."
		"family":
			return "You're family."
		"friend":
			return "You're friends."
		"home":
			return "You live together."
		"heard":
			var deed := Repute.deed_def(defs, String(p.get("deed", "")))
			return "They've heard that you %s." % String(deed.verb) if deed.has("verb") else ""
	return ""


## The two or three things that would do most for `who`'s regard now, one line each. `skip` (item, grade)
## says what the player wouldn't give away (worn or in hand).
static func ideas(world, defs, pc, who, skip := Callable(), most := 3) -> Array:
	var out := []
	for i in Regard.ideas(world, defs, pc, who, skip):
		if out.size() >= most:
			break
		out.append({"k": String(i.k), "v": float(i.v), "text": idea(world, defs, pc, who, i), "item": String(i.get("item", "")), "what": String(i.get("what", i.get("id", "")))})
	return out


static func idea(world, defs, pc, who, i: Dictionary) -> String:
	var place := _cap(Places.mid(world, String(i.get("place", ""))))
	match String(i.k):
		"asked":
			return "They've asked for your help: say yes, and see it done."
		"pledged":
			return "You've promised to help: see it done."
		"treat":
			return "They need treating, and you know how."
		"favour":
			for f in Kindness.favours(world, defs, pc, who):
				if String(f.id) == String(i.id):
					var now := String(f.sub).get_slice(" Yours, ", 0)
					return "%s %s" % [now, "You carry what would help." if bool(i.have) else "Bring some."]
		"gift":
			return "Give them the %s you carry." % Quality.words(defs, String(i.item), int(i.q), 1)
		"chat":
			return "Have a chat."
		"build":
			return "%s is building %s: lend a hand." % [place, _a(String(defs.get_def("structures", String(i.type)).label).to_lower())]
		"short":
			return "%s is short of %s: put some in its store." % [place, String(i.what)]
		"fire":
			return "%s's fire is low: feed it." % place
		"harvest":
			return "%s has fields to harvest: lend a hand." % place
	return ""


## How much a gift would mean, short enough for a half-width button (gift_words_fit).
static func gift_words(warmth: float) -> String:
	return "A meaningful gift" if warmth >= 3.0 else "A small gift" if warmth >= 1.0 else "Hardly a gift"


## "a fine wool cloak", "a pair of hide boots", "salt".
static func thing_words(defs, item: String, q := 0) -> String:
	if not defs.has("items", item):
		return "something"
	var w := Quality.words(defs, item, q, 1)
	return w if bool(defs.get_def("items", item).get("mass", false)) else _a(w)


static func _a(w: String) -> String:
	return ("an " if "aeiou".contains(w.left(1)) else "a ") + w


static func _cap(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)
