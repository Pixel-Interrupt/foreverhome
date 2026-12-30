extends RefCounted
## 1.5 (fine_clothes_social): how finely someone is dressed, a third thing clothes are for beside warmth and
## armour. The designer (2026-12-27): "Consider giving 'fancier' clothes a boost to social interactions? So
## there's a point to them other than just how warm/how protected I am. That third dimension (whatever we
## call it) gives us some more items to create down the line"; then "Put finery in 1.5 then".
##
## A piece's finery is the item's own (`finery`: a wool tunic 1, a lined cloak 2, sacking and armour none),
## DYED more when it is dyed, and one for each grade it was made to (good, fine). What someone wears adds up,
## to FULL. People hear the finely dressed as though they thought more of them, up to REGARD points of it: in
## what they'll do when asked (Social.honour_chance), what they want in a trade (Trade.appraise), and how
## fast they warm to them in talk (Social.chatted, up to CHAT more). It is how they strike people now, never
## kept: undressed it is gone, and what someone truly thinks (friends, partners, moving in) is not touched.
## The same for everyone, villagers and the player.
##
## Driven by: esteem. Being finely dressed is part of what esteem settles toward (`esteem_part`, with dyed
## clothes as since 1.3), so it is worth wearing for the wearer's own sake; of two pieces as warm, the finer
## is put on (Needs._slot_rank).
## Over-optimised: the finest clothes are rarely the most armoured, and robbers go for whoever looks worth it.
## Ties and cost: Needs.worn, Dyes, and Quality's grades; summed once and kept on the pack's memo.

const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const DYED := 2          # a dyed piece's finery over a plain one's
const FULL := 12         # the most that counts: fine dyed wool, a fine lined cloak, good boots and gloves
const REGARD := 12.0     # points of regard full finery is heard as
const CHAT := 0.3        # how much faster people warm to it in talk


## A piece's finery at grade `q` (0 for what isn't clothing).
static func piece(defs, item: String, q := 0) -> int:
	if _of_defs != defs.get_instance_id():
		_of_defs = defs.get_instance_id()
		_plain = {}
	var n: int = _plain.get(item, -2)
	if n == -2:
		n = _piece(defs, item)
		_plain[item] = n
	return 0 if n < 0 else n + q


## An item's finery as plainly made (-1 for what isn't clothing), kept: every pack's clothes are ranked by it
## (Needs._slot_rank), and it is the same for as long as the definitions are.
static var _plain := {}
static var _of_defs := 0

static func _piece(defs, item: String) -> int:
	var d: Dictionary = defs.get_def("items", item)
	if String(d.get("slot", "")) == "" or not "clothing" in d.get("tags", []):
		return -1
	return int(d.get("finery", 0)) + (DYED if Lazy.l("res://sim/systems/dyes.gd").is_dyed(defs, item) else 0)


## The finery of all `e` wears, to FULL.
static func of(defs, e) -> int:
	if defs == null or e == null or e.kind != "person":
		return 0
	var memo: Dictionary = Inventory.pack_memo(defs, e)
	var got = memo.get("finery")
	if got == null:
		got = 0
		var Needs = Lazy.l("res://sim/systems/needs.gd")
		var on: Dictionary = Needs.worn(defs, e)
		var grades: Dictionary = Needs.worn_grades(defs, e)
		for slot in on:
			if String(slot) != "" and on[slot] is String:
				got += piece(defs, String(on[slot]), int(grades.get(slot, 0)))
		got = mini(FULL, got)
		memo["finery"] = got
	return got


static func share(defs, e) -> float:
	return float(of(defs, e)) / float(FULL)


## The points of regard `e`'s dress is heard as.
static func regard(defs, e) -> float:
	return REGARD * share(defs, e)


static func chat_mult(defs, e) -> float:
	return 1.0 + CHAT * share(defs, e)


## Esteem's part for dress: dyed clothes (Dyes.esteem_part), and the rest of its finery (`per_finery` a
## point, to `finery_max`).
static func esteem_part(defs, e, c: Dictionary) -> float:
	var Dyes = Lazy.l("res://sim/systems/dyes.gd")
	var dyed: float = Dyes.esteem_part(defs, e, c)
	if defs == null or float(c.get("per_finery", 0.0)) <= 0.0 or e.kind != "person":
		return dyed
	var plain: int = maxi(0, of(defs, e) - DYED * Dyes.worn_colours(defs, e).size())
	return dyed + minf(float(c.finery_max), plain * float(c.per_finery))


## "Finery 5 of 12: people agree sooner, ask less in trade, and warm to you faster."
static func words(defs, e) -> String:
	var n := of(defs, e)
	return "Finery %d of %d. %s" % [n, FULL, "People agree sooner, ask less in a trade, and warm to you faster, the finer you're dressed." if n > 0
			else "Dyed, well-made, and good wool or leather clothes make people think better of you."]
