extends RefCounted
## 0.97: where silver lies on a made map (systems/mint.gd has the rest of minting). Pure: the map's
## terrain characters, its places, and its seed in; vein tiles out. No draw: a hash of the seed and
## the tile, so a map made today and an older map stamped on load get the same veins. Preloaded by
## Mapgen (on its worker thread: nothing here touches Lazy or the world).

const VEIN_CHAR := 36    # "$"
const ROCK_CHAR := 94    # "^"
const STREAM_CHAR := 126 # "~"
const STRIDE := 3        # every third tile each way looked at for a vein's first tile
const DEEP := 14         # rock tiles in the 5 x 5 about it: inside a hill, not a lone boulder
const BAND := 8          # tiles in from the map's edge
const NEAR8 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
const NEAR4 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


static func cfg(defs) -> Dictionary:
	return defs.config.get("mint", {})


## The vein tiles of a map, [[x, y], ...] (whole numbers): from its terrain `g` (a terrain character a
## tile, `w` x `h`), its places ({area: [x, y, w, h]}), and its seed. Pure: a hash, no draw.
static func sites(defs, g: PackedByteArray, w: int, h: int, places: Array, p_seed: int) -> Array:
	var c := cfg(defs)
	var n := veins_for(defs, p_seed)
	if n <= 0 or g.size() != w * h:
		return []
	var mids := []
	for p in places:
		var a = p.get("area") if p is Dictionary else null
		if a is Array and a.size() == 4:
			mids.append(Vector2i(int(a[0]) + int(a[2]) / 2, int(a[1]) + int(a[3]) / 2))
	var far := int(c.get("far", 60))
	var apart := int(c.get("apart", 120))
	var cands := []   # [score, x, y]
	for y in range(BAND, h - BAND, STRIDE):
		for x in range(BAND, w - BAND, STRIDE):
			if g[y * w + x] != ROCK_CHAR or not _face(g, w, h, x, y) or _rock_about(g, w, h, x, y) < DEEP:
				continue
			var d := 1 << 20
			for m in mids:
				d = mini(d, roundi(Vector2(m.x - x, m.y - y).length()))
			if d < far:
				continue
			cands.append([d + absi(hash([p_seed, x, y, "silver"])) % 40, x, y])
	cands.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and (a[1] < b[1] or (a[1] == b[1] and a[2] < b[2]))))
	var firsts := []
	var out := []
	for cd in cands:
		if firsts.size() >= n:
			break
		var p := Vector2i(int(cd[1]), int(cd[2]))
		if firsts.any(func(q): return Vector2(q - p).length() < apart):
			continue
		firsts.append(p)
		for t in _vein(g, w, h, p, int(c.get("vein_tiles", 4))):
			out.append([t.x, t.y])
	return out


## How many veins a map of this seed has (the `veins` weights: none, one, two...).
static func veins_for(defs, p_seed: int) -> int:
	var weights: Array = cfg(defs).get("veins", [1, 2, 1])
	var total := 0
	for x in weights:
		total += int(x)
	if total <= 0:
		return 0
	var roll := absi(hash([p_seed, "foreverhome silver"])) % total
	var acc := 0
	for i in weights.size():
		acc += int(weights[i])
		if roll < acc:
			return i
	return 0


static func _open(b: int) -> bool:
	return b != ROCK_CHAR and b != STREAM_CHAR and b != VEIN_CHAR


## Open ground beside it (N, E, S, or W): somewhere to stand and dig.
static func _face(g: PackedByteArray, w: int, h: int, x: int, y: int) -> bool:
	for o in NEAR4:
		var px: int = x + o.x
		var py: int = y + o.y
		if px >= 0 and py >= 0 and px < w and py < h and _open(g[py * w + px]):
			return true
	return false


static func _rock_about(g: PackedByteArray, w: int, h: int, x: int, y: int) -> int:
	var n := 0
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var px := x + dx
			var py := y + dy
			if px >= 0 and py >= 0 and px < w and py < h and g[py * w + px] == ROCK_CHAR:
				n += 1
	return n


## Up to `k` rock tiles from `p` along the face (each with open ground beside it), in a fixed order.
static func _vein(g: PackedByteArray, w: int, h: int, p: Vector2i, k: int) -> Array:
	var out := [p]
	var i := 0
	while i < out.size() and out.size() < k:
		for o in NEAR8:
			var q: Vector2i = out[i] + o
			if out.size() >= k:
				break
			if q.x < BAND or q.y < BAND or q.x >= w - BAND or q.y >= h - BAND or q in out:
				continue
			if g[q.y * w + q.x] == ROCK_CHAR and _face(g, w, h, q.x, q.y):
				out.append(q)
		i += 1
	return out


## Sets the vein tiles in `g`.
static func lay(g: PackedByteArray, w: int, sites_list: Array) -> void:
	for t in sites_list:
		g[int(t[1]) * w + int(t[0])] = VEIN_CHAR
