extends RefCounted
## 1.5 (good_seed; the designer: "let's do Good and Fine, same way we've done with items. Each year it
## slowly gets better, same strain as blight"): the grade of seed.
##
## Seed is plain, good or fine as gear is (`q` on its stack, systems/quality.gd: worth a quarter more a
## grade), and nobody makes it so but by farming. A crop remembers the seed it grew from (`crop.sq`, the
## mean grade of what was sown, in thousandths: 0 plain, 1000 good, 2000 fine), and:
##
## * it **yields** `yield_per_grade` more a grade (a slide: half good seed is half the gain);
## * the seed it **gives back** is what was sown, moved a little: up by `gain` and `gain_per_level` a
##   level of the reaper's farming for a crop never neglected (they keep back the best heads),
##   less `slip` a grade it already has (so good seed comes to anyone who tends, and fine only to a
##   skilled farmer), and down by as much as `neglect_loss` for one left to itself half its growing days. The seeds come in grades
##   that average to that.
##
## A sower takes the best seed they have, and what a household lets go of beyond its reserve is its
## plainest (Farming.keep_seed), so a farm that tends its crops has good seed in some years and fine in
## some more, and one bad year costs a little of it. Driven by hunger, through the fields a household
## wants. Over-optimised: seed that is all one fine line is what blight carries best through
## (systems/blight.gd, `line`), so a land sown to one crop of it loses most to a strain that has learned it.
## Whole numbers on the crop's own dict; no pass of its own.

const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Quality := preload("res://sim/systems/quality.gd")

const MOST := 2000


static func cfg(defs) -> Dictionary:
	return defs.config.soil.seed_line


## The mean grade, in thousandths, of the best `n` of `item` in `stacks`.
static func best(stacks: Array, item: String, n: int) -> int:
	var by := [0, 0, 0]
	for s in stacks:
		if String(s.item) == item:
			by[clampi(int(s.get("q", 0)), 0, 2)] += int(s.qty)
	return mean([by[2], by[1], by[0]], n)


## The mean of the first `n` of [fine, good, plain], in thousandths.
static func mean(by: Array, n: int) -> int:
	var left := n
	var sum := 0
	for i in 3:
		var k := mini(left, int(by[i]))
		sum += k * (2 - i) * 1000
		left -= k
	return sum / maxi(1, n - left)


## The mean grade, in thousandths, of what a `take` (or several) brought.
static func of_parts(parts: Array) -> int:
	var sum := 0
	var n := 0
	for p in parts:
		sum += int(p[0]) * int(p[1]) * 1000
		n += int(p[1])
	return sum / maxi(1, n)


## What the seed a crop grew from does to its yield.
static func yield_mult(defs, crop: Dictionary) -> float:
	return 1.0 + float(cfg(defs).yield_per_grade) * float(crop.get("sq", 0)) / 1000.0


## The mean grade of the seed this crop gives back when `e` reaps it, in thousandths.
static func back(defs, e, cd: Dictionary, crop: Dictionary) -> int:
	var c := cfg(defs)
	var level: float = Work.effective_level(defs, float(e.skills.get("farming", 0.0)))
	var gain: float = float(c.gain) + float(c.gain_per_level) * level
	var left: float = minf(1.0, float(crop.get("neglect", 0)) / (float(cd.get("grow_days", 1.0)) * 0.5))
	gain -= float(c.slip) * float(crop.get("sq", 0)) / 1000.0
	return clampi(int(crop.get("sq", 0)) + roundi(lerpf(gain, -float(c.neglect_loss), left)), 0, MOST)


## `n` seeds of mean grade `at`, put into `stacks`: some of the grade below it and some of the one above,
## the odd one by the world's dice (no draw when it comes out even). The best grade among them.
static func put(world, stacks: Array, item: String, n: int, at: int) -> int:
	var low := mini(at / 1000, Quality.FINE)
	var x := float(n) * float(at - low * 1000) / 1000.0
	var up := int(floor(x + 1e-9))
	if x - up > 1e-6 and world.rng.randf() < x - up:
		up += 1
	Inventory.add(stacks, item, n - up, 0.0, low)
	Inventory.add(stacks, item, up, 0.0, mini(low + 1, Quality.FINE))
	return low + 1 if up > 0 else low


## "" for plain seed, else how good what's sown is: "partly good", "good", "good to fine", "fine".
static func words(sq: int) -> String:
	if sq < 100:
		return ""
	return "partly good" if sq < 900 else ("good" if sq < 1100 else ("good to fine" if sq < 1900 else "fine"))
