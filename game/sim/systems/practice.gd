extends RefCounted
## 1.6 (full_pack_home; docs/SKILLS_160_PLAN.md, part 4): somebody practising a gathering picks what home can use
## before what it has plenty of, and fills their pack before they walk back.
##
##  - **What** (`pick`, from AI.aim_process): of the skill's gatherings they could do now, the one whose next round is
##    worth most to their household for the time it takes, by the worth a trade would give it (Pricing.lot: short of
##    it, plenty of it, would turn first), if there's ground for it in reach. Looked at again every PICK_HOURS.
##  - **When they turn back** (`fills`, from AI's putting away and its gathering): at work further than NEAR tiles
##    from home, once another round wouldn't fit; by the store, at an armful, as ever. Anything home needs more takes
##    them off practising, and then an armful is enough to go home with.
##
## Driven by: a life's aim or a leaning (the practice), and what the household is short of (the pick).
## Over-optimised: a full pack is slow to carry, and the ground near the work is picked thin sooner; a home that
## only ever fetches what it lacks has nobody deep in any one craft.
## Ties and cost: Pricing's worth, Work.pack_full, Places.store; at most a lot a gathering, once in PICK_HOURS a person.
## State: `ai.practice` {s, p, at}. In the day step practice is as it was (Chronicle._practise).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Work := preload("res://sim/systems/work.gd")
const Places := preload("res://sim/systems/places.gd")

const KEY := "practice"
const PICK_HOURS := 6
const NEAR := 6

static var off := false   # tools: the before


## Which of `can` (the gatherings of skill `sk` they could do now, in listed order) `e` practises: "" for none.
static func pick(world, defs, e, sk: String, can: Array) -> String:
	if can.is_empty():
		return ""
	if can.size() == 1 or off or e.pos == null:
		if String(e.ai.get(KEY, {}).get("p", "")) != String(can[0]):
			e.ai[KEY] = {"s": sk, "p": String(can[0]), "at": 0}
		return String(can[0])
	var at: int = world.time / (PICK_HOURS * Clock.HOUR)
	var held: Dictionary = e.ai.get(KEY, {})
	if String(held.get("s", "")) == sk and int(held.get("at", -1)) == at and String(held.get("p", "")) in can:
		return String(held.p)
	var rows := []
	for i in can.size():
		rows.append([worth(world, defs, e, String(can[i])), -i, String(can[i])])
	rows.sort()
	rows.reverse()
	var got := String(can[0])
	var AI = Lazy.l("res://sim/systems/ai.gd")
	for r in rows:
		if AI._nearest_tag_spot(world, defs, e.pos, String(defs.get_def("processes", r[2]).requires.terrain_tag), r[2], e).x >= 0:
			got = r[2]
			break
	e.ai[KEY] = {"s": sk, "p": got, "at": at}
	return got


## An hour of gathering `pid`, as their household would value what it brings.
static func worth(world, defs, e, pid: String) -> float:
	var d: Dictionary = defs.get_def("processes", pid)
	var Pricing = Lazy.l("res://sim/systems/pricing.gd")
	var sum := 0.0
	for o in d.outputs:
		sum += float(Pricing.lot(world, defs, e, String(o.item), maxi(1, int(o.qty)), true, []).sum)
	return sum * 60.0 / maxf(1.0, float(d.labour_minutes))


## Whether `e`, practising, has room for more and is too far from home to go back with less.
static func fills(world, defs, e) -> bool:
	if off or e.tier != 1 or e.pos == null or String(e.ai.get("goal", "")) != "pursue_aim":
		return false
	var pid := String(e.ai.get(KEY, {}).get("p", ""))
	if not defs.has("processes", pid):
		return false
	var store = Places.store(world, defs, e, Places.home_area(world, e))
	if store == null or maxi(absi(int(store.pos[0]) - e.pos.x), absi(int(store.pos[1]) - e.pos.y)) <= NEAR:
		return false
	return not Work.pack_full(defs, e, defs.get_def("processes", pid))
