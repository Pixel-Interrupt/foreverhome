extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## 0.76: the words of a life's path (its rewards and steps), omens, dreams, the day's luck,
## hidden caches and maps (sim/systems/aims.gd, omens.gd, maps.gd). Calm words: an omen is a sign,
## never an order.

const Lazy := preload("res://sim/core/lazy.gd")
const Aims := preload("res://sim/systems/aims.gd")


static func _pct(m: float) -> int:
	return roundi(absf(m - 1.0) * 100.0)


static func _sk(defs, sk: String) -> String:
	return String(defs.get_def("skills", sk).get("label", sk)).to_lower() if defs.has("skills", sk) else "your craft"


## What reaching goal `id` gives, in short phrases: ["known as Master of smithing", "learn smithing
## 10% quicker", ...]. `skill` is the aim's.
static func reward_bits(defs, id: String, skill := "") -> PackedStringArray:
	var out := PackedStringArray()
	var r: Dictionary = Aims.reward_of(defs, id)
	if r.is_empty():
		return out
	var sk := skill if skill != "" else String(defs.get_def("goals", id).get("skill", ""))
	out.append("known as %s" % Aims.title_words(defs, id, skill))
	var rg := float(r.get("regard", 0.0))
	if rg > 0.0:
		out.append("+%d regard at home" % roundi(rg))
	elif rg < 0.0:
		out.append("people at home grow wary of you")
	for b in r.get("boons", []):
		var m := float(b.get("mult", 1.0))
		var bs := "everything" if bool(b.get("all", false)) else _sk(defs, String(b.get("skill", sk)))
		match String(b.kind):
			"learn":
				out.append("learn %s %d%% quicker" % [bs, _pct(m)])
			"yield":
				out.append("%s yields %d%% more" % [bs, _pct(m)] if bs != "everything" else "all work yields %d%% more" % _pct(m))
			"pace":
				out.append("%s goes %d%% faster" % [bs, _pct(m)] if bs != "everything" else "all work goes %d%% faster" % _pct(m))
			"need":
				out.append("%s wears %d%% slower" % [String(defs.get_def("needs", String(b.need)).get("label", b.need)).to_lower(), _pct(m)])
			"sight":
				out.append("see %d tiles further" % int(b.tiles))
	return out


## 0.79 (the designer: "living for 'A merchant's fortune' - after I click it, nowhere does it
## actually say what I have to do and how far along I am"): what an aim asks and how far along
## `e` is, in one plain line from the goal's data and the counts `Purpose.progress` reads:
## "100 coin of your own: 37 so far", "Smithing to 50: 31 now", "See a quarter of the land: 18% seen".
## `g` is an `ai.aim` dict (or a preview of one). Every kind in Vocab.GOAL_KINDS has its words.
static func asks(world, defs, e, g: Dictionary) -> String:
	var id := String(g.get("id", ""))
	if not defs.has("goals", id):
		return ""
	var Purpose = Lazy.l("res://sim/systems/purpose.gd")
	var d: Dictionary = defs.get_def("goals", id)
	var count := int(d.get("count", 1))
	var p: float = Purpose.progress(world, defs, e, g)
	var n := floori(p * float(count) + 0.0001)   # (the kinds that count things: progress is n / count)
	match String(d.kind):
		"skill_level", "skill":
			var sk := String(g.get("skill", ""))
			if sk == "" and String(d.kind) == "skill":
				sk = Purpose.theme_skill(defs, e, d)
			if sk == "" or not defs.has("skills", sk):
				return "A craft to level %d" % int(d.level)
			return "%s to %d: %d now" % [String(defs.get_def("skills", sk).get("label", sk)), int(d.level), floori(float(e.skills.get(sk, 0.0)))]
		"bond":
			var bd := String(d.get("bond", ""))
			if bd == "partner":
				return "A partner: %s" % ("found" if n >= 1 else "not yet")
			var what := "friend" if bd == "friend" else (String(defs.get_def("bonds", bd).get("label", bd)).to_lower() if defs.has("bonds", bd) else bd)
			return "%d %s%s: %d so far" % [count, what, "" if count == 1 else "s", n]
		"child":
			return "%s: %s" % ["A child" if count == 1 else "%d children" % count, _so_far(n)]
		"built":
			return "Raise %s: %s" % ["a building" if count == 1 else "%d buildings" % count, _so_far(n)]
		"spell":
			return "%s known: %s" % ["A spell" if count == 1 else "%d spells" % count, _so_far(n)]
		"wealth":
			return "%d coin of your own: %d so far" % [count, floori(Purpose.coin_of(world, defs, e))]
		"regard":
			return "%d who think warmly of you: %d so far" % [count, n]
		"worship":
			return "%d days of prayer kept: %d so far" % [count, floori(float(Lazy.l("res://sim/systems/worship.gd").quarters(e)) / 4.0)]
		"no_magic":
			return "Home turned against magic: %d%% of the way" % roundi(p * 100.0)
		"skills_at":
			return "%d skills at %d: %d so far" % [count, int(d.level), n]
		"spells_of":
			var names := PackedStringArray()
			for sp in d.get("spells", []):
				names.append(String(defs.get_def("spells", String(sp)).get("label", sp)) if defs.has("spells", String(sp)) else String(sp))
			var which := (Words.or_list(names) if count == 1 else Words.and_list(names)) if count == 1 or count >= names.size() else "%d of %s" % [count, ", ".join(names)]
			return "Know %s: %s" % [which, _so_far(n)]
		"explored":
			return "See %s of the land: %d%% seen" % [_share(count), floori(p * float(count))]
		"villages":
			return "Find %s: %d%% found" % ["every village" if count >= 100 else "%s of the villages" % _share(count), floori(p * float(count))]
		"caches":
			return "%s found: %s" % ["A hidden cache" if count == 1 else "%d hidden caches" % count, _so_far(n)]
		"almanac":
			if e.id != world.pc:
				return "Fill %s of the almanac" % _share(count)
			return "Fill %s of the almanac: %d%% filled" % [_share(count), floori(p * float(count))]
	return "%d%% of the way" % roundi(p * 100.0)


static func _so_far(n: int) -> String:
	return "none yet" if n <= 0 else "%d so far" % n


static func _share(pct: int) -> String:
	match pct:
		25:
			return "a quarter"
		50:
			return "half"
		75:
			return "three quarters"
		100:
			return "all"
	return "%d%%" % pct


## "Work stone and iron: Step 2 of 3" for goal `id` (a path's longest), "" for a road of one step. 1.5
## (step_says_what; the designer: "It also just says "Step 1 of 3" - it should say something like "Work
## stone and iron: Step 1 of 3""): the road goes by its first step's name, the one `e` came by.
static func step_words(defs, id: String, e = null) -> String:
	var t := Aims.tier(defs, id)
	var n := maxi(t, Aims.tiers_of(defs, id))
	return "%s: Step %d of %d" % [String(defs.get_def("goals", Aims.road_of(defs, id, e)).get("label", "")), t, n] if n > 1 else ""


## "north-east" from `from` to `to` ("here" when close).
static func dir(from: Vector2i, to: Vector2i) -> String:
	var d := to - from
	if absi(d.x) <= 2 and absi(d.y) <= 2:
		return "here"
	var ns := "north" if d.y < -absi(d.x) / 2 else "south" if d.y > absi(d.x) / 2 else ""
	var ew := "west" if d.x < -absi(d.y) / 2 else "east" if d.x > absi(d.y) / 2 else ""
	return ns + ("-" if ns != "" and ew != "" else "") + ew


static func _where(world, ev: Dictionary) -> String:
	var pc = world.pc_entity()
	var at := Vector2i(int(ev.data.get("x", 0)), int(ev.data.get("y", 0)))
	return dir(pc.pos if pc != null and pc.pos != null else at, at)


## An omen, for the toast: what is seen.
static func omen(world, ev: Dictionary) -> String:
	return _here(_omen(world, ev))


## 0.88: a sign within a couple of tiles is close by, not "to the here".
static func _here(t: String) -> String:
	return t.replace("somewhere to the here", "close by").replace(" to the here", " close by").replace(" from the here", " from close by")


static func _omen(world, ev: Dictionary) -> String:
	var w := _where(world, ev)
	var nm := String(ev.data.get("name", ""))
	match String(ev.data.get("what", "")):
		"village":
			return "A white stag stands at the edge of sight to the %s, then turns and goes that way." % w
		"land":
			return "A white stag watches you from the %s, then is gone into land you've never seen." % w
		"cache":
			return "Something glints on the ground to the %s, and is gone." % w
		"site":
			return "A glint to the %s, like light on old stone." % w
		"almanac":
			if w == "here":
				return "A hawk circles overhead, over something you've never seen close to."
			return "A hawk circles to the %s, over something you've never been close to." % w
		"person":
			# 0.88 (playtest: "'A hawk circles over to the here where Briony is' maybe make that circles
			# overhead"): someone within a couple of tiles is "here", not a direction
			var why := _omen_why(world, ev)   # 1.3 (omen_says_why): ", who fights better than you"
			if w == "here":
				return "A hawk circles overhead, over %s%s." % [nm, why] if nm != "" else "A hawk circles overhead."
			return "A hawk circles to the %s, over where %s is%s." % [w, nm, why] if nm != "" else "A hawk circles to the %s." % w
	return "A hawk circles overhead." if w == "here" else "A hawk circles to the %s." % w


## 1.3 (omen_says_why; the designer: "An omen says why it points at someone ('over Ghrask, who fights
## better than you')"): why the hawk is over them, after a comma, or "".
const OMEN_SKILL := {"melee": "fights better than you", "ranged": "shoots better than you", "magic": "knows more of magic than you",
		"smithing": "is a better smith than you", "medicine": "is a better healer than you", "farming": "farms better than you",
		"hunting": "hunts better than you", "fishing": "fishes better than you", "mining": "is a better miner than you", "forestry": "is a better forester than you", "cooking": "cooks better than you", "social": "has a better way with people than you"}

static func _omen_why(world, ev: Dictionary) -> String:
	if int(ev.data.get("fond", 0)) == 1:
		return ", who thinks well of you"
	var sk := String(ev.data.get("skill", ""))
	if sk == "":
		return ""
	if OMEN_SKILL.has(sk):
		return ", who " + String(OMEN_SKILL[sk])
	var defs = world._defs if world != null else null
	var label := String(defs.get_def("skills", sk).get("label", sk)).to_lower() if defs != null and defs.has("skills", sk) else sk.replace("_", " ")
	return ", who is better at %s than you" % label


## The bell's quieter line for an omen: what it may mean.
static func omen_bell(world, defs, ev: Dictionary) -> String:
	var pc = world.pc_entity()
	var aim := ""
	if pc != null and defs.has("goals", String(pc.ai.get("aim", {}).get("id", ""))):
		aim = String(defs.get_def("goals", String(pc.ai.aim.id)).label).to_lower()
	return "An omen: something to the %s, for %s." % [_where(world, ev), aim if aim != "" else "your road"]


## A dream, said on waking.
static func dream(world, defs, ev: Dictionary) -> String:
	return _here(_dream(world, defs, ev))


static func _dream(world, defs, ev: Dictionary) -> String:
	var gid := String(ev.data.get("goal", ""))
	if gid != "" and defs.has("goals", gid):
		var d: String = preload("res://sim/systems/omens.gd").dream_words(defs, gid, int(ev.data.get("v", 0)))   # 0.86: a variant
		if d != "":
			return "You dreamt of %s." % d
		return "You dreamt of the road ahead: %s." % String(defs.get_def("goals", gid).label).to_lower()
	var w := _where(world, ev)
	var nm := String(ev.data.get("name", ""))
	match String(ev.data.get("what", "")):
		"village":
			return "You dreamt of chimney smoke far to the %s." % w
		"land":
			return "You dreamt of a road running %s into land you've never walked." % w
		"cache":
			return "You dreamt of a cairn of stones somewhere to the %s, and something beneath it." % w
		"site":
			return "You dreamt of old stones to the %s, and something waiting in them." % w
		"almanac":
			return "You dreamt of a %s you have never seen close, somewhere %s." % [nm if nm != "" else "creature", w]
		"person":
			return "You dreamt of %s calling your name." % nm if nm != "" else "You dreamt of someone calling your name."
	return "You dreamt of a road, and of walking it."


## Beginner's luck: its one toast when an aim is taken up, then the Character sheet's line.
const BEGINNER := "Beginner's luck: the first days at it go a little better."


## The day's luck (the universe conspires), for the Character sheet (never a toast or the bell).
static func luck(defs, k: String, sk: String) -> String:
	var skw := String(defs.get_def("skills", sk).get("label", sk)).to_lower() if defs.has("skills", sk) else ""
	match k:
		"learn":
			return "Luck is with you today: lessons in %s come quicker." % skw if skw != "" else "Luck is with you today."
		"yield":
			return "Luck is with you today: %s gives a little more." % (skw if skw != "" else "the work")
		"offer":
			return "Luck is with you today: people are readier to offer you a hand."
	return ""


## What a cache held, in words ("9 coin and a fine knife").
static func made(defs, m: Dictionary) -> String:
	var bits := PackedStringArray()
	for it in m:
		var n := int(m[it])
		var d: Dictionary = defs.get_def("items", String(it))
		var lab := String(d.get("plural", d.get("label", it)) if n != 1 else d.get("label", it)).to_lower()
		bits.append("%d %s" % [n, lab] if n != 1 else ("a fine %s" % lab if String(it) != "coin" else "a coin"))
	return Words.and_list(bits) if not bits.is_empty() else "nothing"


## A cache, for the toast and the history.
static func cache(defs, ev: Dictionary, you := true) -> String:
	if int(ev.data.get("empty", 0)) != 0:
		return "%s a hidden cache under a cairn, but someone has already emptied it." % ("You found" if you else "Found")
	return "%s the cairn: %s." % ["You opened" if you else "Opened", made(defs, ev.data.get("made", {}))]
