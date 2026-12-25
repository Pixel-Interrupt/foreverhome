extends RefCounted
## 0.99 (nature_jitter; the designer: "if I light three glow lamps at the same time, it's kind of annoying
## that they all go out at exactly the same time - vary it a bit. same with planting, tending, growing,
## etc. bit of randomness to reflect chaos and nature", and only if it costs nothing noticeable).
## A fixed multiplier near 1 for one thing (a fire's id, a crop's sowing), worked out from a hash:
## no draw on world.rng (nothing else in the world moves for it), the same after a reload, and a
## few integer operations a call. `salt` keeps one kind of spread apart from another on the same id.

const BURN := 0.12      # a fire's or lamp's burn: +/-12% (lit together, they go out hours apart)
const GROW := 0.10      # a planting's growing time, a crop's daily growth: +/-10%
const TEND := 0.15      # the days before a crop or planting wants tending again: +/-15%, each time

## Checks that count exact calendar days (a bush planted in spring a thicket on day 60, the second
## spring) set this: no spread. check_nature099 holds the spread itself.
static var even := false

static func mult(key: int, salt: int, spread: float) -> float:
	if even:
		return 1.0
	var h: int = hash([key, salt]) & 0xFFFF
	return 1.0 + spread * (float(h) / 32767.5 - 1.0)
