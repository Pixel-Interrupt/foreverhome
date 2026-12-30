extends RefCounted
## Stacks of items: in a person's pack or a structure's storage. A stack is
## {item, qty, spoil}: `spoil` is how many hours of spoiling it has been through
## (conditions speed it up or slow it down, so it isn't the same as its age).
## Stacks of the same item merge, their spoil averaged by quantity.
##
## 0.30: a made thing that is used rather than used up (systems/quality.gd) carries a
## grade on its stack as `q` (1 good, 2 fine; absent = 0, plain). Stacks of one item with
## different grades stay apart. `count` counts every grade; `take` takes the plainest
## first unless told otherwise, so a craft that eats a spear doesn't eat the fine one.
## Moving things is `move` (or `take` then `give`), which keeps each unit's grade.
##
## 0.64 (systems/enchant.gd): an enchanted thing carries its enchantment on its stack as `en`
## {id (the spell), until (whole game seconds)}, the way `q` is carried. Stacks merge only with
## the same enchantment (the same spell and the same end). `take` takes the unenchanted first
## within a grade (the finest first: the enchanted first), and its `parts` carry each unit's
## enchantment, so `give` / `move` keep it; `en` on take/move picks which (see `en_matches`).
##
## 0.68 (systems/calligraphy.gd): a written plan carries what it teaches on its stack as `plan`, a
## Knowledge key ("structure:stone_bridge", "process:make_pike"), the way `en` is carried: stacks
## merge only with the same plan, `take`'s parts carry it (a fifth part), `give` / `move` keep it,
## and `plan` on take/move picks which (null any; a key that one). Trade keys end "#<plan>".

const LOWEST := -1   # take: the plainest first
const BEST := -2     # take: the finest first
const NO_EN := {}
const NO_PLAN := ""


static func grade(s: Dictionary) -> int:
	return int(s.get("q", 0))


## A stack's enchantment ({} none).
static func en_of(s: Dictionary) -> Dictionary:
	var en = s.get("en")
	return en if en is Dictionary else NO_EN


static func same_en(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty():
		return a.is_empty() and b.is_empty()
	return String(a.get("id", "")) == String(b.get("id", "")) and int(a.get("until", 0)) == int(b.get("until", 0))


## Format 16 (0.64): an enchantment as saved and loaded, {id, until} whole, or {} (none, or a
## spell the data no longer has: the thing is kept, plain).
static func en_form(v, defs) -> Dictionary:
	if not v is Dictionary or not v.has("id") or not v.has("until"):
		return NO_EN
	var id := String(v.id)
	if not defs.has("spells", id):
		return NO_EN
	return {"id": id, "until": int(v.until)}


## Whether a stack's enchantment `have` answers a take's `want`: null any; "" none; a spell id
## that spell (any end); a Dictionary exactly that one ({} none).
static func en_matches(have: Dictionary, want) -> bool:
	if want == null:
		return true
	if want is String:
		return have.is_empty() if want == "" else String(have.get("id", "")) == want
	if want is Dictionary:
		return same_en(have, want)
	return false


## 0.68: a stack's written plan's key ("" none).
static func plan_of(s: Dictionary) -> String:
	var p = s.get("plan")
	return String(p) if p is String else NO_PLAN


## Whether a stack's plan `have` answers a take's `want`: null any; else exactly that key.
static func plan_matches(have: String, want) -> bool:
	return want == null or (want is String and have == want)


## Adds items to a list of stacks (0.64: `en`, an enchantment on them: they merge only with the same;
## 0.68: `plan`, a written plan's key, likewise).
static func add(stacks: Array, item: String, qty: int, spoil := 0.0, q := 0, en: Dictionary = NO_EN, plan := NO_PLAN) -> void:
	if qty <= 0:
		return
	for s in stacks:
		if s.item == item and int(s.get("q", 0)) == q and same_en(en_of(s), en) and plan_of(s) == plan:
			s.spoil = (s.spoil * s.qty + spoil * qty) / float(s.qty + qty)
			s.qty += qty
			return
	var stack := {"item": item, "qty": qty, "spoil": spoil}
	if q > 0:
		stack["q"] = q
	if not en.is_empty():
		stack["en"] = {"id": String(en.id), "until": int(en.until)}
	if plan != NO_PLAN:
		stack["plan"] = plan
	stacks.append(stack)


static func count(stacks: Array, item: String) -> int:
	var n := 0
	for s in stacks:
		if s.item == item:
			n += s.qty
	return n


## How many of one grade.
static func count_grade(stacks: Array, item: String, q: int) -> int:
	var n := 0
	for s in stacks:
		if s.item == item and int(s.get("q", 0)) == q:
			n += s.qty
	return n


## The best grade of an item in the stacks (-1 when there is none).
static func best_grade(stacks: Array, item: String) -> int:
	var best := -1
	for s in stacks:
		if s.item == item and int(s.qty) > 0:
			best = maxi(best, int(s.get("q", 0)))
	return best


## Takes up to qty of an item: the plainest first (`which` LOWEST), the finest first
## (BEST), or only one grade (0, 1, 2). Returns {qty, spoil (of what was taken, for moving
## it), parts: [[grade, qty, spoil, en], ...]}: hand it to `give` to put it down elsewhere.
## 0.64: `en` (en_matches) narrows it to an enchantment, or to none; without it, within a grade
## the unenchanted go first (BEST: the enchanted first).
static func take(stacks: Array, item: String, qty: int, which := LOWEST, en = null, plan = null) -> Dictionary:
	var got := 0
	var spoil := 0.0
	var parts := []
	var order := []
	var any_en := false
	for s in stacks:
		if s.item == item and (which < 0 or int(s.get("q", 0)) == which) and en_matches(en_of(s), en) and plan_matches(plan_of(s), plan):
			order.append(s)
			any_en = any_en or s.has("en")
	if order.size() > 1:
		if not any_en:   # (as before 0.64, exactly)
			if which == BEST:
				order.sort_custom(func(a, b): return int(a.get("q", 0)) > int(b.get("q", 0)))
			else:
				order.sort_custom(func(a, b): return int(a.get("q", 0)) < int(b.get("q", 0)))
		elif which == BEST:
			order.sort_custom(func(a, b): return int(a.get("q", 0)) > int(b.get("q", 0)) or (int(a.get("q", 0)) == int(b.get("q", 0)) and a.has("en") and not b.has("en")))
		else:
			order.sort_custom(func(a, b): return int(a.get("q", 0)) < int(b.get("q", 0)) or (int(a.get("q", 0)) == int(b.get("q", 0)) and b.has("en") and not a.has("en")))
	for s in order:
		if got >= qty:
			break
		var n := mini(qty - got, s.qty)
		if n <= 0:
			continue
		spoil = (spoil * got + s.spoil * n) / float(got + n)
		got += n
		s.qty -= n
		parts.append([int(s.get("q", 0)), n, s.spoil, en_of(s), plan_of(s)])
	var i := stacks.size() - 1
	while i >= 0:
		if stacks[i].qty <= 0:
			stacks.remove_at(i)
		i -= 1
	return {"qty": got, "spoil": spoil, "parts": parts}


## Puts down what a `take` returned, each unit with the grade it had.
static func give(stacks: Array, item: String, got: Dictionary) -> void:
	for p in got.get("parts", []):
		add(stacks, item, int(p[1]), float(p[2]), int(p[0]), p[3] if p.size() > 3 else NO_EN, String(p[4]) if p.size() > 4 else NO_PLAN)


## Moves up to qty of an item from one list of stacks to another, grades (0.64: and
## enchantments) kept. Returns what `take` returned (so `.qty` is how many moved).
static func move(from: Array, to: Array, item: String, qty: int, which := LOWEST, en = null, plan = null) -> Dictionary:
	var got := take(from, item, qty, which, en, plan)
	give(to, item, got)
	return got


## How many of one grade with exactly this enchantment ({} none).
static func count_exact(stacks: Array, item: String, q: int, en: Dictionary, plan := NO_PLAN) -> int:
	var n := 0
	for s in stacks:
		if s.item == item and int(s.get("q", 0)) == q and same_en(en_of(s), en) and plan_of(s) == plan:
			n += s.qty
	return n


## 0.68: how many written plans of one key.
static func count_plan(stacks: Array, item: String, plan: String) -> int:
	var n := 0
	for s in stacks:
		if s.item == item and plan_of(s) == plan:
			n += s.qty
	return n


## A grade as part of a name, for dictionaries keyed by item (a trade's give and take):
## "spear" plain, "spear+2" fine. `key_item` / `key_grade` read it back. 0.64: an enchantment
## after an "@": "axe@tireless:1234567" (`key_en` reads it back).
## 0.68: a written plan's key after a "#": "written_plan#structure:stone_bridge" (`key_plan` reads it back).
static func key(item: String, q: int, en: Dictionary = NO_EN, plan := NO_PLAN) -> String:
	var k := item if q <= 0 else "%s+%d" % [item, q]
	k = k if en.is_empty() else "%s@%s:%d" % [k, String(en.id), int(en.until)]
	return k if plan == NO_PLAN else "%s#%s" % [k, plan]


## 0.68: a stack's whole key: its item, grade, enchantment and plan.
static func stack_key(s: Dictionary) -> String:
	return key(String(s.item), int(s.get("q", 0)), en_of(s), plan_of(s))


static func key_item(k: String) -> String:
	return k.get_slice("#", 0).get_slice("@", 0).get_slice("+", 0)


static func key_grade(k: String) -> int:
	var g := k.get_slice("#", 0).get_slice("@", 0)
	return int(g.get_slice("+", 1)) if g.contains("+") else 0


static func key_en(k: String) -> Dictionary:
	var h := k.get_slice("#", 0)
	if not h.contains("@"):
		return NO_EN
	var t := h.get_slice("@", 1)
	return {"id": t.get_slice(":", 0), "until": int(t.get_slice(":", 1))}


static func key_plan(k: String) -> String:
	return k.substr(k.find("#") + 1) if k.contains("#") else NO_PLAN


static func weight(defs, stacks: Array) -> float:
	var w := 0.0
	for s in stacks:
		w += float(defs.get_def("items", s.item).get("weight", 0.0)) * s.qty
	return w


## 0.72.1 (speed; the phone walking: the pace asked every tick and the warmth every minute, each a
## pass over the pack and the definitions): answers that read only someone's pack and what they
## have chosen to wear and hold (`ai.wear`, `ai.hand`), being armed up (`ai.armed_up`, Needs.ARMED),
## their stance, attributes and spells known, kept per person while all of those are equal to a
## copy taken when the answers were (a deep compare, Arms.hand's way: any change at all, a spoil
## count too, starts them afresh). `pack_memo` is the person's answers as they stand now, {} after
## any change: a caller reads its own key or works its answer out and puts it there.
static var _pack_memo := {}

static func pack_memo(defs, e) -> Dictionary:
	var key: int = e.get_instance_id()
	var m = _pack_memo.get(key)
	var wear = e.ai.get("wear")
	var held = e.ai.get("hand")
	var armed: bool = e.ai.has("armed_up")
	if m != null and is_same(m[0], defs) and m[1] == e.inventory and m[2] == e.stance and m[3] == wear and m[4] == held \
			and m[5] == armed and m[6] == e.attributes and m[7] == e.spells and m[8] == e.kind:
		return m[9]
	var answers := {}
	_pack_memo[key] = [defs, e.inventory.duplicate(true), e.stance.duplicate(true) if e.stance is Dictionary else e.stance,
			wear.duplicate(true) if (wear is Dictionary or wear is Array) else wear, held.duplicate(true) if (held is Dictionary or held is Array) else held,
			armed, e.attributes.duplicate(true), e.spells.duplicate(), e.kind, answers]
	return answers


## What a person can carry, kg: config person.carry_weight at Strength 10, scaled by Strength.
## 1.5: person id -> kg their oxcart bears for them while they deal out of it (Oxcarts.open, shut): never
## set between commands.
static var extra := {}

static func carry_limit(defs, e) -> float:
	var base: float = float(defs.config.person.carry_weight) * float(e.attributes.get("strength", 10)) / 10.0
	# 0.35 (playtest: nothing NPCs have that the player can't): what a trader carried more by
	# (0.25: "couldn't trade much with Floris") is now the handcart in their kit, and anyone
	# with one carries as much.
	return base * carry_mult(defs, e.inventory) + float(extra.get(int(e.id), 0.0))


## The best `carry_mult` among what's carried (1 without a cart).
static func carry_mult(defs, stacks: Array) -> float:
	var m := 1.0
	for st in stacks:
		m = maxf(m, float(defs.get_def("items", st.item).get("carry_mult", 1.0)))
	return m


## 0.38 playtest ("using a handcart should slow me down proportional to how much I'm
## carrying, being able to zip around carrying 125 kilos seems wrong"): how full the cart
## is, 0 (nothing but the cart) to 1 (all it lets you carry), or -1 with no cart. The cart's
## own weight is not its load. One pass over the pack (walking asks every tick).
## 1.2: the cart is the load-carrier with the best `carry_mult` (a handcart before a sumpter pack:
## only one counts, `carrier`).
static func cart_load(defs, e) -> float:
	return _load(defs, e)[0]


## [how full the best load-carrier is (-1 none), how much a full one slows (its `load_slows`)].
static func _load(defs, e) -> Array:
	var mult := 1.0
	var cart_w := 0.0
	var slows := 1.0
	var total := 0.0
	for st in e.inventory:
		var d: Dictionary = defs.get_def("items", st.item)
		var w := float(d.get("weight", 0.0))
		total += w * st.qty
		var m := float(d.get("carry_mult", 1.0))
		if m > mult:
			mult = m
			cart_w = w
			slows = float(d.get("load_slows", 1.0))
	if mult <= 1.0:
		return [-1.0, 1.0]
	var limit: float = float(defs.config.person.carry_weight) * float(e.attributes.get("strength", 10)) / 10.0 * mult
	var room := limit - cart_w
	if room <= 0.0:
		return [1.0, slows]
	return [clampf((total - cart_w) / room, 0.0, 1.0), slows]


## 1.2: the load-carrier that counts among `stacks` (the best `carry_mult`, ties by id): "handcart",
## "sumpter_pack", or "" with none.
static func carrier(defs, stacks: Array) -> String:
	var best := ""
	var m := 1.0
	for st in stacks:
		var c := float(defs.get_def("items", st.item).get("carry_mult", 1.0))
		if c > m or (c == m and c > 1.0 and String(st.item) < best):
			m = c
			best = String(st.item)
	return best


## How many times as long a step takes for the cart: 1 + its load, so an empty cart is full
## pace and a full one half pace; 1 without a cart (what you carry on your back doesn't
## slow you: that limit is the carry limit itself). Everyone who walks: Movement, a fight's
## steps, and the hour-at-a-time roads away from the player (`Movement.tiles_an_hour`).
## 1.2: x the carrier's `load_slows` (a sumpter pack, 0.25: x1.25 full; a handcart 1).
static func pace_mult(defs, e) -> float:
	var l := _load(defs, e)
	return 1.0 if float(l[0]) < 0.0 else 1.0 + float(l[0]) * float(l[1])


## How many of an item a person can add before reaching their limit. 0.45 (playtest: "Pack
## too full to take the handcart - apply the weight bonus first"): an item that carries more
## (a handcart) is weighed against the limit it brings, not the one without it.
static func room_for(defs, e, item: String) -> int:
	var d: Dictionary = defs.get_def("items", item)
	var w: float = d.get("weight", 0.0)
	if w <= 0.0:
		return 1 << 30
	var limit := limit_with(defs, e, [item])
	return maxi(0, int(floor((limit - weight(defs, e.inventory)) / w + 1e-9)))


## 0.45: what `e` could carry with `items` added to what they have (a cart among them counts
## at once): the carry limit by the best `carry_mult` of the pack and those items.
static func limit_with(defs, e, items: Array) -> float:
	var m := carry_mult(defs, e.inventory)
	for it in items:
		m = maxf(m, float(defs.get_def("items", String(it)).get("carry_mult", 1.0)))
	return float(defs.config.person.carry_weight) * float(e.attributes.get("strength", 10)) / 10.0 * m + float(extra.get(int(e.id), 0.0))


## 0.45: the carry limit for a pack as it would be (`stacks`: the cart may be in it or gone).
static func limit_of(defs, e, stacks: Array) -> float:
	return float(defs.config.person.carry_weight) * float(e.attributes.get("strength", 10)) / 10.0 * carry_mult(defs, stacks)
