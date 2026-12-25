extends RefCounted
## A tools-only profiler for the simulation's insides (0.47): `on` false costs a bool test.
##   var t := Prof.t()   ...   t = Prof.lap("part", t)
static var on := false
static var acc := {}
static var calls := {}

static func t() -> int:
	return Time.get_ticks_usec() if on else 0

static func lap(name: String, t0: int) -> int:
	if not on:
		return 0
	var now := Time.get_ticks_usec()
	acc[name] = int(acc.get(name, 0)) + now - t0
	calls[name] = int(calls.get(name, 0)) + 1
	return now

static func report(n := 40) -> void:
	var ks: Array = acc.keys()
	ks.sort_custom(func(a, b): return int(acc[a]) > int(acc[b]))
	for k in ks.slice(0, n):
		print("  P %-40s %8.1f ms %7d calls %7.1f us" % [k, int(acc[k]) / 1000.0, int(calls[k]), float(acc[k]) / maxi(1, int(calls[k]))])
