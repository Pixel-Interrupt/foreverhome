extends RefCounted
## The map's art, cut from two CC0 sheets by Kenney: the land and everything built on it
## from the Roguelike/RPG pack (art/tiles/roguelike.png), the people from its companion,
## Roguelike Characters (art/tiles/people.png). Both are 16 x 16 tiles with a 1 px gap, so
## tile (col, row) is at (col * 17, row * 17). The animals are drawn here, a pixel a letter.
##
## Which tile is what is THE TABLE just below: nothing further down names a coordinate.
## Content is data, so a terrain, structure or animal the table doesn't know still draws:
## a terrain by its tags (TERRAIN_BY_TAG), and failing that everything falls back to the
## art generated from its definition (colour + a motif from its tags), kept at the end of
## this file. The same fallback draws the whole map if a sheet can't be read.

const Assets := preload("res://view/assets.gd")   # 1.4: an artist's picture in place of ours
const TILE := 16
const VARIANTS := 8          # looks per terrain, chosen by a hash of the tile's position
const PITCH := 17            # a sheet tile plus its 1 px gap
const LAND := "res://art/tiles/roguelike.png"

const BARK := Color("5a3a22")
const STONE := Color("8d877c")

# ============================== THE TABLE ==============================================
# Tiles of the land sheet, by (col, row).
const G0 := Vector2i(5, 0)             # grass
const G1 := Vector2i(5, 1)
const FLOOR := Vector2i(3, 16)         # darker grass: the forest floor
const W0 := Vector2i(0, 0)             # open water
const W1 := Vector2i(1, 0)
const W2 := Vector2i(3, 1)
const D0 := Vector2i(8, 10)            # trodden earth
const D1 := Vector2i(6, 0)
const D2 := Vector2i(6, 1)
const S0 := Vector2i(8, 16)            # bare stone
const S1 := Vector2i(7, 0)
const LEAVES := Vector2i(28, 10)
const TUFT := Vector2i(22, 10)
const TALL := Vector2i(22, 11)         # a taller plant: reeds, and the crops
const FLOWER_BLUE := Vector2i(28, 9)
const FLOWER_RED := Vector2i(29, 9)
const DAISY := Vector2i(25, 11)
const LILY := Vector2i(26, 11)
const TREE := Vector2i(13, 9)
const TREE_DARK := Vector2i(15, 9)
const PINE := Vector2i(16, 9)
const PINE_DARK := Vector2i(18, 9)
const BUSH_DARK := Vector2i(21, 9)
const MUSHROOM := Vector2i(48, 4)
const BERRIES := Vector2i(24, 9)       # a bush with red berries
const BERRIES_TALL := Vector2i(23, 10)
const BERRIES_DARK := Vector2i(24, 11)
const ROCK_A := Vector2i(54, 21)       # grey boulders; the mossy ones on the row below
const ROCK_B := Vector2i(55, 21)
const ROCK_C := Vector2i(56, 21)
const ROCK_MOSS_A := Vector2i(54, 22)
const ROCK_MOSS_B := Vector2i(56, 22)
const ORE_A := Vector2i(54, 19)        # brown, rusty rocks: the ore
const ORE_B := Vector2i(55, 19)
const ORE_C := Vector2i(56, 19)
const WET_STONE_A := Vector2i(54, 24)  # stones standing in water (drawn on water: keyed out)
const WET_STONE_B := Vector2i(55, 24)
const WET_STONE_C := Vector2i(56, 24)
const O := Vector2i.ZERO

## Terrain id -> its looks. "v" is VARIANTS looks, each a list of layers drawn in order: a
## tile, or [tile, pixel offset], or [tile, pixel offset, "key"] (the tile's own background
## colour, its top-left pixel, is left out). "blob" names a BLOBS family: such a terrain
## runs together with its family and gets a bank where it meets anything else.
const TERRAIN := {
	"grass": {"v": [[G0], [G1], [G0], [G1], [G0], [G1], [G0, LEAVES], [G1]]},
	"meadow": {"v": [[G0, TUFT], [G1], [G0, [TUFT, Vector2i(-3, -5)]], [G1, FLOWER_RED], [G0], [G1, [TUFT, Vector2i(3, -3)]], [G0, DAISY], [G1, TUFT, [TUFT, Vector2i(-4, -7)]]]},
	# 0.68 (sim/systems/sward.gd): fescue sown in a pen, the raked ground with its first blades; then
	# the grown sward, thick with tufts and no flowers (a hay meadow, not a wild one)
	"fescue_sown": {"v": [[D1, [TUFT, Vector2i(-3, -2)]], [D0], [D1, [TUFT, Vector2i(3, -4)]], [D0, [TUFT, Vector2i(-4, -6)]], [D1], [D0, [TUFT, Vector2i(2, -1)]], [D1, [TUFT, Vector2i(-1, -5)]], [D0]]},
	# 0.72 (playtest: "New tile icon for Fescue. Think long wavy grass."): the grown sward is long
	# blades that wave, a few in seed ("fescue", drawn: `_fescue`), on the sheet's grass
	"fescue": {"v": [[G1, "fescue"], [G0, "fescue"], [G1, "fescue"], [G0, "fescue"], [G1, "fescue"], [G0, "fescue"], [G1, "fescue"], [G0, "fescue"]]},
	"forest": {"v": [[FLOOR, TREE], [FLOOR, TREE_DARK], [FLOOR, PINE_DARK], [FLOOR, TREE_DARK], [FLOOR, PINE], [FLOOR, TREE], [FLOOR, BUSH_DARK], [FLOOR, MUSHROOM]]},
	# 0.95 (systems/wilding.gd: "the same colour as the darker green of tiles that have been grubbed
	# out"): the floor between trees, leaf-strewn here and there; the grubbed-out look's own tiles
	"forest_floor": {"v": [[FLOOR], [FLOOR, LEAVES], [FLOOR], [FLOOR, [LEAVES, Vector2i(-4, -3)]], [FLOOR], [FLOOR, LEAVES], [FLOOR, [LEAVES, Vector2i(3, 2)]], [FLOOR]]},
	"berry_thicket": {"v": [[FLOOR, BERRIES], [FLOOR, BERRIES_TALL], [FLOOR, BERRIES], [FLOOR, BERRIES_DARK], [FLOOR, BERRIES], [FLOOR, BERRIES_TALL], [FLOOR, BERRIES], [FLOOR, BERRIES]]},
	"reeds": {"blob": "water", "v": [
		[W0, [TALL, Vector2i(-4, -2)], [TALL, Vector2i(3, 0)]], [W1, [TALL, Vector2i(2, -1)], LILY], [W0, [TALL, Vector2i(-3, 0)], [TALL, Vector2i(4, -3)]], [W1, [TALL, Vector2i(-1, -1)]],
		[W0, [TALL, Vector2i(4, -1)], [TALL, Vector2i(-4, 0)]], [W1, [TALL, Vector2i(0, 0)], [TALL, Vector2i(-5, -4)]], [W0, [TALL, Vector2i(-2, -3)], [TALL, Vector2i(3, 0)]], [W1, [TALL, Vector2i(1, 0)]]]},
	"stream": {"blob": "water", "v": [[W0], [W1], [W2], [W0], [W1], [W2], [W0], [W1]]},
	"ford": {"blob": "water", "v": [
		[W0, [WET_STONE_A, O, "key"]], [W0, [WET_STONE_B, O, "key"]], [W0, [WET_STONE_C, O, "key"]], [W0, [WET_STONE_B, Vector2i(-2, -1), "key"]],
		[W0, [WET_STONE_A, O, "key"]], [W0, [WET_STONE_B, O, "key"]], [W0, [WET_STONE_C, O, "key"]], [W0, [WET_STONE_B, Vector2i(2, 1), "key"]]]},
	"path": {"blob": "dirt", "v": [[D0], [D1], [D0], [D2], [D0], [D1], [D0], [D2]]},
	"village_ground": {"blob": "dirt", "v": [[D0], [D1], [D0], [D2], [D0], [D1], [D0], [D2]]},
	"rock": {"v": [[G0, ROCK_A], [G1, ROCK_B], [G0, ROCK_MOSS_A], [G1, ROCK_C], [G0, ROCK_A], [G1, ROCK_MOSS_B], [G0, ROCK_B], [G1, ROCK_A]]},
	# 1.2 (ground_wreck, systems/spoil.gd): ground dug out. 1.3 (pit_look; the designer: "look more like
	# a pit... one big pit instead of lots of tiny single tile holes"): the "pit" family, drawn (`_pit`):
	# each tile's piece picked from its eight neighbours as any blob's is (edges, corners, the floor; a
	# lone tile a small pit), over the variant's grass (1.3 pit_scar: bruised at its scarred rim)
	"spoil": {"blob": "pit", "v": [[G0], [G1], [G0], [G1], [G0], [G1], [G0], [G1]]},   # (1.3 pit_scar: over grass, bruised at the rim)
	"rubble": {"v": [[G0, "rubble"], [G1, "rubble"], [G0, "rubble"], [G1, "rubble"], [G0, "rubble"], [G1, "rubble"], [G0, "rubble"], [G1, "rubble"]]},   # 0.35: a quarried rock, for good ("rubble" is drawn, as in SPENT)
	# 0.54.2 (playtest: "I haven't obviously seen any iron"): every variant is veined ("ore": warmer
	# stone with rust and ochre seams, `_ore`), the rusty pebbles over half of them as before.
	"ore_outcrop": {"blob": "stone", "v": [[S0, "ore", ORE_A], [S0, "ore"], [S0, "ore", ORE_C], [S1, "ore"], [S0, "ore", ORE_B], [S0, "ore"], [S0, "ore", [ORE_C, Vector2i(-3, -2)]], [S1, "ore"]]},
	# 1.5 (fruit_trees, systems/orchard.gd): a grown fruit tree in fruit, drawn (`_fruit_tree`); SHOWS has
	# it without its fruit, in blossom, and bare
	"apple_tree": {"v": [[G0, "apple"], [G1, "apple"], [G0, LEAVES, "apple"], [G1, "apple"], [G0, "apple"], [G1, "apple"], [G0, LEAVES, "apple"], [G1, "apple"]]},
	"plum_tree": {"v": [[G0, "plum"], [G1, "plum"], [G0, "plum"], [G1, LEAVES, "plum"], [G0, "plum"], [G1, "plum"], [G0, "plum"], [G1, LEAVES, "plum"]]},
	# 0.97 (sim/systems/mint.gd): a silver vein in a hill's face: the hill's own boulders, cooled and
	# seamed with grey-white, glinting ("silver", drawn: `_silver`)
	"silver_vein": {"v": [[G0, ROCK_A, "silver"], [G1, ROCK_B, "silver"], [G0, ROCK_C, "silver"], [G1, ROCK_A, "silver"], [G0, ROCK_B, "silver"], [G1, ROCK_C, "silver"], [G0, ROCK_A, "silver"], [G1, ROCK_B, "silver"]]},
}

## 0.16 (playtest): a worked-out source looks it until it grows back. Terrain look -> "by":
## the processes whose depletion shows there, "v": what's left (layers as above; "stump"
## and "rubble" are drawn, not cut from the sheet). A forest keeps its trees while there
## are still mushrooms to find: only the axe leaves a stump.
const SPENT := {
	"berry_thicket": {"by": ["forage_berries"], "v": [[FLOOR, BUSH_DARK], [FLOOR, [BUSH_DARK, Vector2i(1, -1)]]]},
	"forest": {"by": ["chop_firewood", "cut_poles", "fell_timber"], "v": [[FLOOR, "stump"], [FLOOR, "stump", LEAVES]]},
	"rock": {"by": ["quarry_stone"], "v": [[G0, "rubble"], [G1, "rubble"]]},
	"ore_outcrop": {"blob": "stone", "by": ["mine_ore"], "v": [[S0, "rubble"], [S1, "rubble"]]},
	"silver_vein": {"by": ["mine_silver"], "v": [[G0, ROCK_A], [G1, ROCK_B]]},   # 0.97: the face dug, plain rock till it is worth digging again
	"reeds": {"blob": "water", "by": ["cut_thatch"], "v": [[W0], [W1, LILY]]},
	"meadow": {"by": ["cut_hay", "dig_roots"], "v": [[G0], [G1]]},
	"fescue": {"by": ["cut_hay"], "v": [[G0], [G1]]},   # 0.68: mown
}

## 0.91.1 (playtest: "Grubbed out stump tiles without a path are plain green, give them the same
## seasonal texture as the tree tiles (without the stump obvs)"): ground the stumps (or a bush) were
## grubbed out of is grass to the world (`clears_to`), but is drawn as the wood's own floor, a few
## leaves on some: no tree, no stump. Two looks in the atlas's extra rows (`CLEARED_T` marks them),
## so the season's recolouring of the atlas (`dress`) reaches them as it reaches the trees'.
const CLEARED := {"v": [[FLOOR], [FLOOR, LEAVES]]}
const CLEARED_T := -1

## 0.29 (playtest: "mushrooms still display on tiles with no mushroom foraging left; berries
## look like they're there in winter"). What a terrain look shows only while a gathering
## is to be had: "by" is the process, "v" what the tile looks like without it, "only" the
## variants that show it at all (none given: all of them). Out of the process's season the
## map's own tiles are redrawn (`dress`); a picked spot gets the same look from `bare`.
const SHOWS := {
	"berry_thicket": {"by": "forage_berries", "v": [[FLOOR, BUSH_DARK], [FLOOR, [BUSH_DARK, Vector2i(1, -1)]]]},
	"forest": {"by": "forage_mushrooms", "only": [7], "v": [[FLOOR, TREE_DARK]]},
	# 0.31+ (playtest: "still can't tell from the tiles if there's thatch to cut"): reeds cut
	# are open water (and SPENT draws that where picked); out of season they stand dead and brown.
	"reeds": {"by": "cut_thatch", "v": [[W0], [W1, LILY]], "withers": true},
	# 1.5 (fruit_trees): a fruit tree picked, or not in fruit yet, is in plain leaf. "seasons": how it stands in
	# a season whatever is picked: in blossom in spring (a tree whose blossom the frost took stands in leaf), bare in winter.
	"apple_tree": {"by": "pick_apples", "v": [[G0, "leafy"], [G1, "leafy"]], "seasons": {
		"spring": [[G0, "apple_blossom"], [G1, "apple_blossom"]], "winter": [[G0, "leafless"], [G1, "leafless"]]}},
	"plum_tree": {"by": "pick_plums", "v": [[G0, "leafy"], [G1, "leafy"]], "seasons": {
		"spring": [[G0, "plum_blossom"], [G1, "plum_blossom"]], "winter": [[G0, "leafless"], [G1, "leafless"]]}},
}

## 1.5 (fruit_trees): the colours of a fruit tree's picture (DRAWN's "fruit_tree") by its layer's name: the crown's
## outline, leaf, light, and shade, "f" the specks where fruit hangs, or "fruit" the fruit itself. "holds" keeps
## them as they are here through the season's recolouring (HELD_A): an apple tree still in leaf under its red apples; a crown not held turns with the woods.
## (blossom_green; the designer, of crowns wholly pink or white: "look like candyfloss, make the leaves green") In
## blossom the leaves are spring green, with "flowers" [lit, itself, shade] at FLOWERS_AT, four pixels each.
const FLOWERS_AT := [[4, 3], [9, 3], [6, 6], [11, 6], [3, 8], [8, 9], [12, 9], [6, 11]]
const FRUIT_LOOKS := {
	"apple": {"g": "2f5a3a", "G": "4f8a52", "L": "7db56e", "d": "3d7048", "fruit": "d8352c", "holds": true},
	"plum": {"g": "2f4f3c", "G": "467a52", "L": "6fa468", "d": "376446", "fruit": "8f3fc4", "holds": true},
	"leafy": {"g": "2f5a42", "G": "4a865a", "L": "68b070", "d": "3a6e50"},
	"apple_blossom": {"g": "3f8a3c", "G": "62b446", "L": "86d05c", "d": "4f9c40", "flowers": ["fff0f4", "f6b9cc", "e58fae"], "holds": true},
	"plum_blossom": {"g": "3f8a3c", "G": "62b446", "L": "86d05c", "d": "4f9c40", "flowers": ["ffffff", "f1f3ea", "cdd4c2"], "holds": true},
	"leafless": {"rows": "fruit_tree_bare", "holds": true},
}

## 1.3.2 (dye_plants_seen; the designer: "Dyes should have visual gathering indicators for what's available on
## the tiles around the player. Doesn't need to be 1:1 but indicative would be good"): the wild dye plants, by
## the gathering each is a sign of: what is drawn (DRAWN), and whether it keeps to the wood's edge. One tile in
## each small block of ground is looked at (`WILD_BLOCK`), so a few show about you and never one a tile; a sign
## stands only on ground that gives the plant, in its season, and not where it was picked.
const WILD := [
	{"by": "gather_woad", "look": "wild_woad", "edge": false},
	{"by": "gather_weld", "look": "wild_weld", "edge": false},
	{"by": "dig_madder", "look": "wild_madder", "edge": true},
]
const WILD_BLOCK := 3

## 1.5 (fruit_trees): a wild fruit tree among the woods is seen in blossom, in spring, when its graft is to
## be had: at its own tile (Orchard.wild_at), over the wood's floor. By the gathering, the look's layers.
## 1.6 (wild_fruit_bears): and in fruit, until it is picked.
const WILD_TREES := {
	"take_wild_apple_graft": [FLOOR, "apple_blossom"],
	"take_wild_plum_graft": [FLOOR, "plum_blossom"],
	"pick_wild_apples": [FLOOR, "apple"],
	"pick_wild_plums": [FLOOR, "plum"],
}

static func wild_tree(pid: String, season: String) -> ImageTexture:
	var key := "wild tree %s %s" % [pid, season]
	if not _cache.has(key):
		_cache[key] = ImageTexture.create_from_image(seasonal(_terrain_image({"v": [WILD_TREES[pid]]}, 0, 0), season)) if has_sheets() else null
	return _cache[key]


## The one tile of the block at `b` (blocks of WILD_BLOCK tiles) that may carry a sign, and a number to choose
## the plant by: the same for a place every time.
static func wild_spot(b: Vector2i) -> Array:
	var h := hash(b * Vector2i(7919, 104729))
	return [b * WILD_BLOCK + Vector2i(h % WILD_BLOCK, (h / 7) % WILD_BLOCK), (h / 97) % 1000]


## A terrain the table doesn't name borrows a look by its first tag found here. (Water
## and rock go by whether they can be walked on: see _look.)
const TERRAIN_BY_TAG := [["berries", "berry_thicket"], ["forest", "forest"], ["reeds", "reeds"], ["ore", "ore_outcrop"], ["meadow", "meadow"]]

## Families of terrain with rounded edges: "slice" is the top-left of the 3 x 3 block
## (corners, edges, middle), the four others are the tiles holding each inside corner,
## "under" is what shows through outside the edge.
const BLOBS := {
	"water": {"slice": Vector2i(2, 0), "nw": Vector2i(1, 2), "ne": Vector2i(0, 2), "sw": Vector2i(1, 1), "se": Vector2i(0, 1), "under": G0},
	"dirt": {"slice": Vector2i(7, 9), "nw": Vector2i(6, 10), "ne": Vector2i(5, 10), "sw": Vector2i(6, 9), "se": Vector2i(5, 9), "under": G0},
	"stone": {"slice": Vector2i(7, 15), "nw": Vector2i(6, 16), "ne": Vector2i(5, 16), "sw": Vector2i(6, 15), "se": Vector2i(5, 15), "under": G0},
	"pit": {"drawn": true, "under": G0},   # 1.3 (pit_look): no sheet pieces; drawn by `_pit` from the mask
}

## Structure id -> the tiles that make it, each [tile, pixel offset] or [tile, pixel
## offset, the part of the tile to take]. "size" is the footprint the block was composed
## for (a definition with another footprint falls back to generated art); "lit" and
## "unlit" are added over "all" by whether its fire burns; "swap" recolours (hex -> hex).
const STRUCTURES := {
	"hut": {"size": [3, 3], "chimney": HUT_CHIMNEY,   # a tiled roof over a plastered wall, a door, two windows: glowing when the hearth burns
		"all": [[Vector2i(24, 21), Vector2i(0, 0)], [Vector2i(25, 21), Vector2i(16, 0)], [Vector2i(26, 21), Vector2i(32, 0)],
			[Vector2i(24, 23), Vector2i(0, 16)], [Vector2i(25, 23), Vector2i(16, 16)], [Vector2i(26, 23), Vector2i(32, 16)],
			[Vector2i(17, 18), Vector2i(0, 32)], [Vector2i(17, 18), Vector2i(16, 32)], [Vector2i(17, 18), Vector2i(32, 32)],
			[Vector2i(23, 22), Vector2i(0, 4)], [Vector2i(23, 22), Vector2i(16, 4)], [Vector2i(23, 22), Vector2i(32, 4)],   # the ridge
			[Vector2i(25, 18), Vector2i(34, 0), Rect2i(4, 3, 6, 8)],   # a stone chimney
			[Vector2i(32, 0), Vector2i(16, 32)]],
		"lit": [[Vector2i(46, 4), Vector2i(0, 32)], [Vector2i(46, 4), Vector2i(32, 32)]],
		"unlit": [[Vector2i(42, 1), Vector2i(0, 32)], [Vector2i(42, 1), Vector2i(32, 32)]]},
	"stone_house": {"size": [3, 3], "chimney": HUT_CHIMNEY,   # 0.35: the hut's shape, its plaster turned to grey stone
		"all": [[Vector2i(24, 21), Vector2i(0, 0)], [Vector2i(25, 21), Vector2i(16, 0)], [Vector2i(26, 21), Vector2i(32, 0)],
			[Vector2i(24, 23), Vector2i(0, 16)], [Vector2i(25, 23), Vector2i(16, 16)], [Vector2i(26, 23), Vector2i(32, 16)],
			[Vector2i(17, 18), Vector2i(0, 32)], [Vector2i(17, 18), Vector2i(16, 32)], [Vector2i(17, 18), Vector2i(32, 32)],
			[Vector2i(23, 22), Vector2i(0, 4)], [Vector2i(23, 22), Vector2i(16, 4)], [Vector2i(23, 22), Vector2i(32, 4)],   # the ridge
			[Vector2i(25, 18), Vector2i(34, 0), Rect2i(4, 3, 6, 8)],   # a stone chimney
			[Vector2i(32, 0), Vector2i(16, 32)]],
		"lit": [[Vector2i(46, 4), Vector2i(0, 32)], [Vector2i(46, 4), Vector2i(32, 32)]],
		"unlit": [[Vector2i(42, 1), Vector2i(0, 32)], [Vector2i(42, 1), Vector2i(32, 32)]],
		"swap": STONE_SWAP},   # and a slate roof
	"campfire": {"size": [1, 1], "all": [], "lit": [[Vector2i(14, 8), O]], "unlit": [[Vector2i(13, 8), O]]},
	"standing_torch": {"size": [1, 1], "all": [], "lit": [[Vector2i(17, 7), O]], "unlit": [[Vector2i(16, 7), O]]},   # 0.37
	"standing_lantern": {"size": [1, 1], "all": [], "lit": [["draw", O, "lantern_post_lit"]], "unlit": [["draw", O, "lantern_post"]]},   # 0.77
	# 0.84 (art; the designer: "like wrought-iron street lamps, but grown from living wood (elf-grown),
	# curling up around a glowing globe"): a tile taller than its footprint, like a street lamp
	# (0.77's staff in a ring of stones, `glow_staff`, is kept in DRAWN, unused).
	"glow_lantern": {"size": [1, 1], "rise": 1, "all": [], "lit": [["draw", O, "glow_lamp_lit"]], "unlit": [["draw", O, "glow_lamp"]]},
	"sung_lantern": {"size": [1, 1], "rise": 1, "all": [], "lit": [["draw", O, "glow_lamp_lit"]], "unlit": [["draw", O, "glow_lamp"]]},   # 0.98 (oak_lantern): drawn as the glow-lantern (a staff between stones)
	# 0.77: a stone wall: the palisade raised in stone, coursed blocks with merlons along the top
	"stone_wall": {"size": [3, 1], "rise": 1, "snow": "tops",
		"all": [["draw", Vector2i(0, 8), "wall_ew"], ["draw", Vector2i(16, 8), "wall_ew"], ["draw", Vector2i(32, 8), "wall_ew"]]},
	"stone_wall_ns": {"size": [1, 3], "rise": 1, "snow": "tops",
		"all": [["draw", Vector2i(2, 2), "wall_ns"], ["draw", Vector2i(2, 18), "wall_ns"], ["draw", Vector2i(2, 34), "wall_ns"], ["draw", Vector2i(2, 48), "wall_ns_face"]]},
	# 0.40 (playtest: "the hut, fences, etc are all a little bit isometric... the well looks
	# entirely 2d"): Tiny Town's well, a shingled roof over a stone shaft, seen from the same
	# three-quarter angle as the huts; its outer pixel column each side left off (its lines
	# are two pixels wide, the land sheet's one) and its colours brought to the land sheet's:
	# the hut's roof wood, the stone house's grey, the streams' water, a soft brown line.
	"well": {"size": [1, 1], "all": [["draw", O, "well"]]},
	"dye_vat": {"size": [1, 1], "all": [["draw", O, "dye_vat"]]},   # 1.3 (dyes): a stone vat of dye over a fire pit
	"drying_rack": {"size": [2, 1],   # a line between two posts; what hangs on it recoloured from teal to meat
		"all": [[Vector2i(51, 13), Vector2i(0, 0)], [Vector2i(52, 13), Vector2i(16, 0)]],
		"swap": {"287d79": "8a3b2e", "44bbb6": "d07a5a", "37aaa5": "b5533c"}},
	# 0.62 (playtest: "Need vertical palisades... Also need to differentiate the art from pens"): a
	# palisade is a row of tall dark stakes, sharpened, lashed twice, their feet in the bank thrown
	# up from the ditch, standing above the footprint (`rise`); the pen keeps its low pale rail.
	# East-west, the stakes side by side; north-south (palisade_ns), one behind another, the nearer
	# (south) drawn over the farther.
	# 0.95: gates in a wall's line: a plank gate between two stakes (wooden), an oak door under a stone
	# arch (stone); one tile, standing above it as the walls do (`rise`).
	"wooden_gate": {"size": [1, 1], "rise": 1, "snow": "tops", "all": [["draw", Vector2i(0, 8), "gate_wood"]]},
	"stone_gate": {"size": [1, 1], "rise": 1, "snow": "tops", "all": [["draw", Vector2i(0, 4), "gate_stone"]]},
	# 1.1 (thornwall, systems/oaksong.gd): a standing tree sung into a hedge of knotted trunks, thick with
	# leaf, thorns, and red haws, edge to edge so the tiles of a line run on as one; its gate two trunks
	# leaning together over a door of woven boughs. Standing above the tile, as the walls do (`rise`).
	"thornwall": {"size": [1, 1], "rise": 1, "snow": "tops", "all": [["draw", Vector2i(0, 4), "thornwall"]]},
	"thorn_gate": {"size": [1, 1], "rise": 1, "snow": "tops", "all": [["draw", Vector2i(0, 8), "thorn_gate"]]},
	# 1.5 (wall_end_caps): the posts a wall ends in, or stands along it; the map draws them in their turn, far to near (map_view `_over_walls`)
	"palisade_post": {"size": [1, 1], "rise": 1, "snow": "tops", "all": [["draw", O, "post_wood"]]},
	"stone_turret": {"size": [1, 1], "rise": 1, "snow": "tops", "all": [["draw", O, "post_stone"]]},
	# 1.6 (systems/trench.gd): a ditch, its earth thrown up along both lips, a little water in the bottom; flat to the ground
	"trench": {"size": [3, 1], "all": [["draw", O, "trench_ew"]]},
	"trench_ns": {"size": [1, 3], "all": [["draw", O, "trench_ns"]]},
	"palisade": {"size": [3, 1], "rise": 1, "snow": "tops",
		"all": [["draw", Vector2i(0, 7), "stake"], ["draw", Vector2i(6, 8), "stake"], ["draw", Vector2i(12, 7), "stake"], ["draw", Vector2i(18, 8), "stake"], ["draw", Vector2i(24, 7), "stake"], ["draw", Vector2i(30, 8), "stake"], ["draw", Vector2i(36, 7), "stake"], ["draw", Vector2i(42, 8), "stake"]]},
	"palisade_ns": {"size": [1, 3], "rise": 1, "snow": "tops",
		"all": [["draw", Vector2i(2, 3), "stake"], ["draw", Vector2i(6, 7), "stake"], ["draw", Vector2i(2, 11), "stake"], ["draw", Vector2i(6, 15), "stake"], ["draw", Vector2i(2, 19), "stake"], ["draw", Vector2i(6, 23), "stake"], ["draw", Vector2i(2, 27), "stake"], ["draw", Vector2i(6, 31), "stake"], ["draw", Vector2i(2, 35), "stake"], ["draw", Vector2i(6, 39), "stake"]]},
	"pen": {"size": [3, 3],   # a ring of fence with a gate at the bottom
		"all": [[Vector2i(48, 23), Vector2i(0, 0)], [Vector2i(53, 23), Vector2i(16, 0)], [Vector2i(49, 23), Vector2i(32, 0)],
			[Vector2i(45, 23), Vector2i(0, 16), Rect2i(0, 0, 4, 16)], [Vector2i(45, 23), Vector2i(44, 16), Rect2i(12, 0, 4, 16)],
			[Vector2i(48, 23), Vector2i(0, 32)], [Vector2i(46, 23), Vector2i(16, 32)], [Vector2i(49, 23), Vector2i(32, 32)]]},
	"headstone": {"size": [1, 1], "all": [["draw", O, "headstone"]]},   # 0.45: a grey stone, rounded, on a low mound
	"tent": {"size": [1, 1], "all": [["draw", O, "tent"]]},   # 0.62: a pitched tent (systems/tents.gd)
	"raft": {"size": [1, 1], "snow": "tops", "all": [["draw", O, "raft"]]},   # 0.62: a raft left at the water's edge (systems/rafts.gd)
	"longship": {"size": [1, 1], "snow": "tops", "all": [["draw", O, "longship"]]},   # 0.77: a longship, striped sail and shields (systems/rafts.gd)
	"oxcart": {"size": [1, 1], "snow": "tops", "all": [["draw", O, "oxcart"]]},   # 1.5: an oxcart as Build shows it (systems/oxcarts.gd; standing or driven: `long_cart`)
	"coracle": {"size": [1, 1], "snow": "tops", "all": [["draw", O, "coracle"]]},   # 0.77: a coracle, hides over a round of poles
	"grave_marker": {"size": [1, 1], "all": [["draw", O, "grave_cross"]]},
	"burial_marker": {"size": [1, 1], "all": [["draw", O, "burial_marker"]]},   # 0.96: a burial ground's marker (systems/graves.gd)
	"shrine": {"size": [1, 1], "all": [["draw", O, "standing_stones"]]},
	"god_sticks": {"size": [1, 1], "all": [["draw", O, "god_sticks"]]},   # 0.81 (systems/gods.gd)
	"god_shrine": {"size": [1, 1], "all": [["draw", O, "god_shrine"]]},
	"god_temple": {"size": [3, 3], "rise": 1, "all": [["draw", O, "god_temple"]]},   # 0.94: 3x3 (it was 2x2); 1.2: the map draws TEMPLE_LOOKS[TEMPLE_LOOK] instead, this kept as the "" look
	"young_tree": {"size": [1, 1], "all": [["draw", O, "young_tree"]]},   # 0.54 (systems/saplings.gd)
	"young_bush": {"size": [1, 1], "all": [["draw", O, "young_bush"]]},
	"young_apple_tree": {"size": [1, 1], "all": [["draw", O, "young_apple_tree"]]},
	"young_plum_tree": {"size": [1, 1], "all": [["draw", O, "young_plum_tree"]]},
	# 0.52 (systems/training.gd): a training yard: the pen's fence along the back and sides, a
	# straw pell on its post, a rack of wooden practice weapons; the archery butts: a turf bank
	# with two straw targets on stakes.
	"training_yard": {"size": [2, 2],
		"all": [[Vector2i(48, 23), Vector2i(0, 0)], [Vector2i(49, 23), Vector2i(16, 0)],
			[Vector2i(45, 23), Vector2i(0, 12), Rect2i(0, 0, 4, 16)], [Vector2i(45, 23), Vector2i(28, 12), Rect2i(12, 0, 4, 16)],
			["draw", Vector2i(3, 18), "practice_rack"], ["draw", Vector2i(16, 7), "pell"]]},
	"archery_butts": {"size": [2, 1], "all": [["draw", O, "butts"]]},
	"loom": {"size": [2, 1], "all": [["draw", O, "loom"]]},   # 0.54 (textiles)   # 0.50: standing stones (systems/strain.gd)   # 0.45: a wooden cross on a mound
	"nest": {"size": [1, 1],   # 0.38 playtest: the heap of gold recoloured to a mound of straw
		"all": [[Vector2i(42, 11), O]],
		"swap": {"c69900": "7a5a2a", "ffc90e": "c8a05a", "f0ba00": "b08a48", "ffe88a": "e2c98a"}},
	# 0.54.1 (playtest: "the forge looks pretty average, the rounded corners are weird": its
	# floor was the stone blob's four corner tiles): a squared floor of sooty flags; a coursed
	# stone hearth, its chimney standing a tile above the footprint (map_fx's smoke rises from
	# it while the fire burns), the fire in its arched mouth; the bellows at its side, an anvil
	# on a stump, tongs in a quench tub, a heap of charcoal.
	"forge": {"size": [2, 2], "rise": 1, "chimney": Vector2i(11, 0),
		"all": [["draw", Vector2i(0, 18), "forge_floor"], ["draw", Vector2i(0, 0), "forge_hearth"], ["draw", Vector2i(19, 24), "bellows"],
			["draw", Vector2i(1, 31), "tongs"], ["draw", Vector2i(1, 37), "quench_tub"], ["draw", Vector2i(14, 31), "anvil_stump"],
			["draw", Vector2i(22, 40), "charcoal_heap"]],
		"lit": [["draw", Vector2i(6, 27), "forge_fire"]],
		"unlit": [["draw", Vector2i(6, 27), "forge_ash"]]},
	# 0.54.1: the themed villages' two (data/structures/themed.json), drawn. The quarry works:
	# a dressing floor pale with stone dust, shear-legs lifting a block over a cart on its
	# track (running off to the face), dressed blocks stacked, a great block with a row of
	# wedges driven in to split it, a sledge, chips.
	"quarry": {"size": [2, 2], "rise": 1, "snow": "tops",
		"all": [["draw", Vector2i(0, 20), "quarry_floor"], ["draw", Vector2i(3, 34), "cart_track"],
			["draw", Vector2i(17, 22), "stone_block"], ["draw", Vector2i(24, 22), "stone_block"], ["draw", Vector2i(20, 14), "stone_block"],
			["draw", Vector2i(2, 34), "stone_cart"], ["draw", Vector2i(0, 4), "shear_legs"],
			["draw", Vector2i(19, 34), "great_block"], ["draw", Vector2i(20, 33), "wedges"], ["draw", Vector2i(18, 43), "sledge"],
			["draw", Vector2i(22, 31), "stone_chips"], ["draw", Vector2i(13, 42), "stone_chips"]]},
	# The market stall: a striped awning on posts over a plank counter, goods set out on it.
	"market_stall": {"size": [2, 1], "rise": 1, "snow": "tops", "all": [["draw", O, "market_stall"]]},
	"lean_to": {"size": [2, 2],   # a tent, its fire at the mouth
		"all": [[Vector2i(48, 10), Vector2i(0, 0)], [Vector2i(49, 10), Vector2i(16, 0)], [Vector2i(48, 11), Vector2i(0, 16)], [Vector2i(49, 11), Vector2i(16, 16)]],
		"lit": [[Vector2i(14, 8), Vector2i(8, 17)]],
		"unlit": [[Vector2i(13, 8), Vector2i(8, 17)]]},
	"camp": {"size": [2, 2],   # 0.53: the founders' camp (systems/exodus.gd): a band's lean-to, as they live while they build
		"all": [[Vector2i(48, 10), Vector2i(0, 0)], [Vector2i(49, 10), Vector2i(16, 0)], [Vector2i(48, 11), Vector2i(0, 16)], [Vector2i(49, 11), Vector2i(16, 16)]],
		"lit": [[Vector2i(14, 8), Vector2i(8, 17)]],
		"unlit": [[Vector2i(13, 8), Vector2i(8, 17)]]},
	# 0.40: the buildings found by exploring (agent B's data; looks by id, each composed for
	# the footprint in the plan). Stone versions are their wooden ones in the stone house's
	# grey and slate.
	"storehouse": {"size": [3, 3],   # a timber barn: a low roof over tall plank walls, big braced doors, a barrel, crates
		"all": BARN_ROOF + [[Vector2i(38, 18), Vector2i(0, 20), Rect2i(0, 0, 16, 12)], [Vector2i(38, 18), Vector2i(16, 20), Rect2i(0, 0, 16, 12)],
			[Vector2i(38, 18), Vector2i(32, 20), Rect2i(0, 0, 16, 12)]] + TIMBER_3 + BARN_FRONT},
	"stone_storehouse": {"size": [3, 3],
		"all": BARN_ROOF + [[Vector2i(17, 18), Vector2i(0, 20), Rect2i(0, 0, 16, 12)], [Vector2i(17, 18), Vector2i(16, 20), Rect2i(0, 0, 16, 12)],
			[Vector2i(17, 18), Vector2i(32, 20), Rect2i(0, 0, 16, 12)]] + PLASTER_3 + BARN_FRONT,
		"swap": STONE_SWAP},
	"warehouse": {"size": [3, 3],   # 1.3: the stone storehouse built up, under a red tile roof
		"all": BARN_ROOF + [[Vector2i(17, 18), Vector2i(0, 20), Rect2i(0, 0, 16, 12)], [Vector2i(17, 18), Vector2i(16, 20), Rect2i(0, 0, 16, 12)],
			[Vector2i(17, 18), Vector2i(32, 20), Rect2i(0, 0, 16, 12)]] + PLASTER_3 + BARN_FRONT + [["draw", Vector2i(4, 41), "crate"]],
		"swap": WAREHOUSE_SWAP},
	"granary": {"size": [3, 3],   # a thatched store up on staddle stones, steps to its door, sacks at the foot
		"all": GRANARY_ROOF + [[Vector2i(38, 18), Vector2i(0, 24)], [Vector2i(38, 18), Vector2i(16, 24)], [Vector2i(38, 18), Vector2i(32, 24)]] + GRANARY_FRONT,
		"swap": THATCH_SWAP},
	"stone_granary": {"size": [3, 3],
		"all": GRANARY_ROOF + [[Vector2i(17, 18), Vector2i(0, 24)], [Vector2i(17, 18), Vector2i(16, 24)], [Vector2i(17, 18), Vector2i(32, 24)]] + GRANARY_FRONT,
		"swap": STONE_SWAP},
	"infirmary": {"size": [3, 3], "chimney": HUT_CHIMNEY,   # a whitewashed house under a moss-green roof: the healer's sign, herbs by the door
		"all": ROOF_3 + PLASTER_3 + [[Vector2i(32, 0), Vector2i(16, 32)], ["draw", Vector2i(35, 34), "cross_sign"], ["draw", Vector2i(34, 41), "herbs"],
			[Vector2i(25, 18), Vector2i(34, 0), Rect2i(4, 3, 6, 8)]],
		"lit": [[Vector2i(46, 4), Vector2i(0, 32)]],
		"unlit": [[Vector2i(42, 1), Vector2i(0, 32)]],
		"swap": {"d9caa9": "eee6d6", "cdc0a4": "e0d6c2", "e6dabf": "f7f1e4", "b4a78c": "c9bea6",
			"c58f5c": "7f9a64", "8d6640": "4f6440", "bd8958": "748e5b", "e0ab79": "a3bb85", "d29d6c": "92ab76", "b88453": "6b8453"}},
	"root_cellar": {"size": [2, 2],   # a grassed mound, a stone face and a door into it
		"all": [[Vector2i(7, 9), Vector2i(0, 0)], [Vector2i(9, 9), Vector2i(16, 0)], [Vector2i(7, 11), Vector2i(0, 16)], [Vector2i(9, 11), Vector2i(16, 16)],
			["draw", Vector2i(5, 13), "cellar_face"]],
		"swap": {"8f673f": "4f7a2a", "c58f5c": "a2d066", "b48355": "79b041", "a07247": "679a36"}},   # the earth blob turned to turf, lit along its top
	"smokehouse": {"size": [2, 2], "rise": 1, "chimney": Vector2i(25, 9),   # a timber shed, a stone chimney smoking, hams in the hatch
		"all": [[Vector2i(24, 21), Vector2i(0, 16), Rect2i(0, 0, 16, 8)], [Vector2i(26, 21), Vector2i(16, 16), Rect2i(0, 0, 16, 8)],
			[Vector2i(24, 23), Vector2i(0, 24), Rect2i(0, 8, 16, 8)], [Vector2i(26, 23), Vector2i(16, 24), Rect2i(0, 8, 16, 8)],
			[Vector2i(38, 18), Vector2i(0, 32)], [Vector2i(38, 18), Vector2i(16, 32)],
			[Vector2i(25, 18), Vector2i(22, 10), Rect2i(4, 3, 6, 10)],   # (0.46: its smoke rises, map_fx, while the place is lived in)
			[Vector2i(32, 0), Vector2i(1, 32)], ["draw", Vector2i(18, 35), "smoke_hatch"]]},
	"workshop": {"size": [2, 2], "chimney": Vector2i(25, 0),   # an open-fronted shed: a bench, tools on the back wall; 0.46: a stove's chimney
		"all": [[Vector2i(24, 21), Vector2i(0, 0), Rect2i(0, 0, 16, 6)], [Vector2i(26, 21), Vector2i(16, 0), Rect2i(0, 0, 16, 6)],
			[Vector2i(24, 23), Vector2i(0, 6), Rect2i(0, 8, 16, 8)], [Vector2i(26, 23), Vector2i(16, 6), Rect2i(0, 8, 16, 8)],
			[Vector2i(17, 18), Vector2i(0, 14), Rect2i(0, 0, 16, 2)], [Vector2i(17, 18), Vector2i(16, 14), Rect2i(0, 0, 16, 2)],
			[Vector2i(17, 18), Vector2i(0, 16)], [Vector2i(17, 18), Vector2i(16, 16)],
			["draw", Vector2i(8, 15), "tools"], [Vector2i(19, 6), Vector2i(8, 20), Rect2i(0, 4, 16, 12)],
			["draw", Vector2i(0, 13), "post"], ["draw", Vector2i(28, 13), "post"],
			[Vector2i(25, 18), Vector2i(22, 0), Rect2i(4, 3, 6, 6)]],   # 0.46 (playtest: "Animate the workshop chimney like the huts"): a stone chimney on the roof
		"swap": {"d9caa9": "6b5240", "cdc0a4": "62493a", "e6dabf": "7a5e48", "b4a78c": "564032", "908570": "4a3a2c"}},   # the back wall in shadow
	# 0.58: the armoury, stone like the forge: a slate roof low over thick grey walls, a
	# barred and iron-studded door, a shield hung beside it and spears racked by the wall.
	"armoury": {"size": [2, 2],
		"all": [[Vector2i(24, 21), Vector2i(0, 0), Rect2i(0, 0, 16, 10)], [Vector2i(26, 21), Vector2i(16, 0), Rect2i(0, 0, 16, 10)],
			[Vector2i(24, 23), Vector2i(0, 10), Rect2i(0, 10, 16, 6)], [Vector2i(26, 23), Vector2i(16, 10), Rect2i(0, 10, 16, 6)],
			[Vector2i(17, 18), Vector2i(0, 16)], [Vector2i(17, 18), Vector2i(16, 16)],
			["draw", Vector2i(11, 18), "armoury_door"], ["draw", Vector2i(1, 19), "shield_hung"], ["draw", Vector2i(24, 16), "spear_rack"]],
		"swap": STONE_SWAP},
	# 0.97 (sim/systems/mint.gd): the mint, the armoury's stone walls and slate, its iron-banded
	# door, a silver coin hung on a bracket by it, and ingots stacked under the eaves.
	"mint": {"size": [2, 2],
		"all": [[Vector2i(24, 21), Vector2i(0, 0), Rect2i(0, 0, 16, 10)], [Vector2i(26, 21), Vector2i(16, 0), Rect2i(0, 0, 16, 10)],
			[Vector2i(24, 23), Vector2i(0, 10), Rect2i(0, 10, 16, 6)], [Vector2i(26, 23), Vector2i(16, 10), Rect2i(0, 10, 16, 6)],
			[Vector2i(17, 18), Vector2i(0, 16)], [Vector2i(17, 18), Vector2i(16, 16)],
			["draw", Vector2i(11, 18), "armoury_door"], ["draw", Vector2i(1, 17), "coin_sign"], ["draw", Vector2i(23, 23), "ingot_stack"]],
		"swap": STONE_SWAP},
	# 1.2 (smelter): a smelter, where smithing villages smelt two blooms of iron a round. 1.3
	# (smelter_frame; the designer: "Smelter building art looks a bit weird, it needs a wooden frame
	# around the front or something maybe a few mockups", and of three: "C: bloomery"): a round stone
	# stack rising through a timber shed's shingled roof, the shed's front planked between its posts,
	# the furnace mouth glowing (or grey with ash) at the stack's foot, charcoal heaped by one post and
	# bars of iron by the other. A tile taller than its footprint, like the forge.
	"smelter": {"size": [2, 2], "rise": 1, "chimney": Vector2i(15, 0),
		"all": [["draw", O, "smelter_c"], ["draw", Vector2i(0, 37), "charcoal_heap"], ["draw", Vector2i(23, 39), "ingot_stack"]],
		"lit": [["draw", Vector2i(11, 35), "forge_fire"]], "unlit": [["draw", Vector2i(11, 35), "forge_ash"]]},
	# 0.44 (systems/bridges.gd): a section a tile, drawn by bridge() for the way it runs and
	# where its banks are: planks on posts, or a stone arch with parapets.
	"timber_bridge": {"size": [1, 1], "bridge": "timber", "all": []},
	"stone_bridge": {"size": [1, 1], "bridge": "stone", "all": []},
	"watchtower": {"size": [2, 2], "rise": 2,   # a lookout on tall legs, a ladder up, a roof over the platform
		"all": [[Vector2i(24, 21), Vector2i(0, 0)], [Vector2i(26, 21), Vector2i(16, 0)],
			[Vector2i(24, 23), Vector2i(0, 8), Rect2i(0, 8, 16, 8)], [Vector2i(26, 23), Vector2i(16, 8), Rect2i(0, 8, 16, 8)],
			[Vector2i(38, 18), Vector2i(0, 16), Rect2i(0, 0, 16, 10)], [Vector2i(38, 18), Vector2i(16, 16), Rect2i(0, 0, 16, 10)],
			["draw", Vector2i(4, 18), "lookout"], ["draw", Vector2i(0, 26), "tower_legs"]]},
	# 0.72 (playtest: "Stone Watchtower as a thing"): the same lookout under slate, walled in
	# grey stone, on a round shaft of coursed stone with arrow slits and an iron-banded door.
	"stone_watchtower": {"size": [2, 2], "rise": 2,
		"all": [[Vector2i(24, 21), Vector2i(0, 0)], [Vector2i(26, 21), Vector2i(16, 0)],
			[Vector2i(24, 23), Vector2i(0, 8), Rect2i(0, 8, 16, 8)], [Vector2i(26, 23), Vector2i(16, 8), Rect2i(0, 8, 16, 8)],
			[Vector2i(17, 18), Vector2i(0, 16), Rect2i(0, 0, 16, 10)], [Vector2i(17, 18), Vector2i(16, 16), Rect2i(0, 0, 16, 10)],
			["draw", Vector2i(4, 18), "lookout_stone"], ["draw", Vector2i(0, 26), "tower_stone"]],
		"swap": STONE_SWAP},
}

## 0.84 (art; the designer: the forge drawn in keeping with the other buildings, picked from
## mockups: tools/mock_art084.gd draws them to build/logs/art084/forge_mockups.png): which of
## FORGE_LOOKS the map draws the forge as. "" keeps STRUCTURES.forge (0.54.1's); "A", "B" or "C"
## is the one-line change that wires the designer's pick in.
const FORGE_LOOK := "A"
const FORGE_LOOKS := {
	# A: a stone smithy: slate low over coursed walls, a broad chimney stack behind standing above
	# the footprint, the hearth's arched mouth in the front wall (its fire's light in it), a plank door.
	"A": {"size": [2, 2], "rise": 1, "chimney": Vector2i(23, 0),
		"all": [["draw", O, "forge_a_smithy"]],
		"lit": [["draw", Vector2i(4, 33), "forge_a_glow"], ["draw", Vector2i(6, 36), "forge_fire"]],
		"unlit": [["draw", Vector2i(6, 36), "forge_ash"]]},
	# B: an open-sided smithy: a shingled roof on corner posts over sooty flags, a low stone hearth
	# at the back with its chimney up through the roof, the bellows beside it, the anvil out front,
	# tongs in the quench tub.
	"B": {"size": [2, 2], "rise": 1, "chimney": Vector2i(9, 0),
		"all": [["draw", Vector2i(0, 18), "forge_floor"], ["draw", Vector2i(3, 19), "forge_b_hearth"], ["draw", Vector2i(0, 21), "forge_b_shade"],
			["draw", Vector2i(17, 21), "bellows"], ["draw", Vector2i(7, 31), "tongs"], ["draw", Vector2i(4, 37), "quench_tub"],
			["draw", Vector2i(17, 33), "anvil_stump"], ["draw", Vector2i(0, 20), "forge_b_post"], ["draw", Vector2i(28, 20), "forge_b_post"],
			["draw", O, "forge_b_roof"]],
		"lit": [["draw", Vector2i(5, 25), "forge_fire"]],
		"unlit": [["draw", Vector2i(5, 25), "forge_ash"]]},
	# C: a squat round furnace in an anvil yard: a beehive of daub on a stone foot at the back, a
	# short flue on its crown, the bellows at its side, ore waiting, the anvil and quench tub in
	# the beaten-earth yard before it.
	"C": {"size": [2, 2], "rise": 1, "chimney": Vector2i(10, 6), "snow": "tops",
		"all": [["draw", Vector2i(0, 18), "forge_c_yard"], ["draw", Vector2i(21, 15), "ore_heap"], ["draw", Vector2i(0, 5), "forge_c_furnace"],
			["draw", Vector2i(18, 22), "bellows"], ["draw", Vector2i(5, 32), "tongs"], ["draw", Vector2i(3, 37), "quench_tub"],
			["draw", Vector2i(17, 33), "anvil_stump"]],
		"lit": [["draw", Vector2i(6, 24), "furnace_fire"]],
		"unlit": [["draw", Vector2i(6, 24), "furnace_ash"]]},
}

## 1.2 (shrine_art; the designer: "the giant pillared building looks out of place beside the rest of
## the map"): which of TEMPLE_LOOKS the map draws the god's temple as. "" keeps STRUCTURES.god_temple
## (0.94's portico); "A", "B", or "C" is the one-line change that wires the designer's pick in.
## tools/mock_temple120.gd draws them in a village street, summer and winter.
const TEMPLE_LOOK := "B"
const TEMPLE_LOOKS := {
	# A: a timber hall, its shingled gable to the front, the bargeboards crossing above it in carved
	# horns, a gilt sun in the gable, double doors between carved posts, shuttered windows lit.
	"A": {"size": [3, 3], "rise": 1, "all": [["draw", O, "god_temple_a"]],
		"winter": [["draw", O, "god_temple_a_snow"]]},
	# B: a stone temple under a hipped thatch roof: coursed rough stone, a round-headed door with a
	# gilt sun over it, fire bowls either side, a gilt sun on the ridge.
	"B": {"size": [3, 3], "rise": 1, "all": [["draw", O, "god_temple_b"]],
		"winter": [["draw", O, "god_temple_b_snow"]]},
	# C: a ring of standing stones round a small round sanctum: coursed stone under a cone of thatch,
	# a gilt sun on its point and over its door, trodden earth inside the ring, the ring open to the front.
	"C": {"size": [3, 3], "rise": 1, "snow": "tops", "all": [["draw", O, "god_temple_c"]],
		"winter": [["draw", O, "god_temple_c_snow"]]},
}

## 0.84 (roof; the designer: the wooden house's roof beam "is the same colour as the brown ground
## path, and it blends in and makes the isometric look weird... Maybe make it look a bit thatchy"):
## which of ROOF_LOOKS the hut's ridge is drawn as. "" keeps the sheet's ridge tile (23, 22), five
## rows of b88453 against the path's b48355 (within 4 a channel); "A", "B" or "C" is the one-line
## change that wires the designer's pick in. tools/mock_roof084.gd draws them to
## build/logs/roof084/roof_mockups.png. Only the hut: the stone house, the infirmary and the
## granary lay the same tile but recolour it (slate, moss, straw), and keep it.
const ROOF_LOOK := "A"
## Each "ridge" replaces HUT_RIDGE in the hut's parts, in its place (so the chimney is still laid
## over it): a strip the hut's width from its row 2 to row 12, the apex at rows 4-8 as the tile's.
## "winter" is the snow along its top (`winter_dress`): `snowcapped` only patches warm dark pixels,
## so it would leave a straw or green ridge bare between snowy slopes.
const ROOF_LOOKS := {
	"A": {"ridge": [["draw", Vector2i(0, 2), "ridge_a_thatch"]], "winter": [["draw", Vector2i(0, 2), "ridge_a_thatch_snow"]]},   # thatched: a bound straw cap, ragged over the roof
	"B": {"ridge": [["draw", Vector2i(0, 2), "ridge_b_beam"]], "winter": [["draw", Vector2i(0, 2), "ridge_b_beam_snow"]]},       # a weathered timber beam, silvered on top, dark beneath
	"C": {"ridge": [["draw", Vector2i(0, 2), "ridge_c_turf"]], "winter": [["draw", Vector2i(0, 2), "ridge_c_turf_snow"]]},       # turf and moss laid over the ridge
}
## The hut's ridge as the sheet gives it (STRUCTURES.hut), and the rows its apex fills.
const HUT_RIDGE := [[Vector2i(23, 22), Vector2i(0, 4)], [Vector2i(23, 22), Vector2i(16, 4)], [Vector2i(23, 22), Vector2i(32, 4)]]
const RIDGE_ROWS := Rect2i(0, 4, 48, 5)

## 0.46: where smoke leaves a hut's stone chimney (the tile's part at (34, 0)), in pixels.
const HUT_CHIMNEY := Vector2i(37, 1)

## Pieces the buildings above share.
const ROOF_3 := [[Vector2i(24, 21), Vector2i(0, 0)], [Vector2i(25, 21), Vector2i(16, 0)], [Vector2i(26, 21), Vector2i(32, 0)],
	[Vector2i(24, 23), Vector2i(0, 16)], [Vector2i(25, 23), Vector2i(16, 16)], [Vector2i(26, 23), Vector2i(32, 16)],
	[Vector2i(23, 22), Vector2i(0, 4)], [Vector2i(23, 22), Vector2i(16, 4)], [Vector2i(23, 22), Vector2i(32, 4)]]
const TIMBER_3 := [[Vector2i(38, 18), Vector2i(0, 32)], [Vector2i(38, 18), Vector2i(16, 32)], [Vector2i(38, 18), Vector2i(32, 32)]]
const PLASTER_3 := [[Vector2i(17, 18), Vector2i(0, 32)], [Vector2i(17, 18), Vector2i(16, 32)], [Vector2i(17, 18), Vector2i(32, 32)]]
## A storehouse: the hut's roof cut low (20 px), so the walls stand 28 px tall over the doors.
const BARN_ROOF := [[Vector2i(24, 21), Vector2i(0, 0), Rect2i(0, 0, 16, 10)], [Vector2i(25, 21), Vector2i(16, 0), Rect2i(0, 0, 16, 10)], [Vector2i(26, 21), Vector2i(32, 0), Rect2i(0, 0, 16, 10)],
	[Vector2i(24, 23), Vector2i(0, 10), Rect2i(0, 6, 16, 10)], [Vector2i(25, 23), Vector2i(16, 10), Rect2i(0, 6, 16, 10)], [Vector2i(26, 23), Vector2i(32, 10), Rect2i(0, 6, 16, 10)]]
const BARN_FRONT := [["draw", Vector2i(12, 24), "barn_doors"], [Vector2i(23, 0), Vector2i(2, 37), Rect2i(3, 5, 9, 11)],
	["draw", Vector2i(34, 41), "crate"], ["draw", Vector2i(40, 41), "crate"], ["draw", Vector2i(37, 34), "crate"]]
## A granary: the roof a little shallower, the walls raised over staddles.
const GRANARY_ROOF := [[Vector2i(24, 21), Vector2i(0, 0)], [Vector2i(25, 21), Vector2i(16, 0)], [Vector2i(26, 21), Vector2i(32, 0)],
	[Vector2i(24, 23), Vector2i(0, 12), Rect2i(0, 4, 16, 12)], [Vector2i(25, 23), Vector2i(16, 12), Rect2i(0, 4, 16, 12)], [Vector2i(26, 23), Vector2i(32, 12), Rect2i(0, 4, 16, 12)],
	[Vector2i(23, 22), Vector2i(0, 3)], [Vector2i(23, 22), Vector2i(16, 3)], [Vector2i(23, 22), Vector2i(32, 3)]]
const GRANARY_FRONT := [["draw", Vector2i(0, 39), "granary_base"], ["draw", Vector2i(17, 25), "granary_door"], ["draw", Vector2i(30, 39), "sacks"]]
## The stone house's: plaster to grey stone, the roof to slate.
const STONE_SWAP := {"d9caa9": "a3a39c", "cdc0a4": "96968f", "e6dabf": "b8b8b1", "b4a78c": "7f7f78", "908570": "62625d",
	"c58f5c": "6e7a86", "8d6640": "48525c", "bd8958": "66717c", "e0ab79": "8d98a3", "d29d6c": "7d8893", "b88453": "5f6a75"}
## 1.3: stone walls under a red tile roof (the warehouse).
const WAREHOUSE_SWAP := {"d9caa9": "a3a39c", "cdc0a4": "96968f", "e6dabf": "b8b8b1", "b4a78c": "7f7f78", "908570": "62625d",
	"c58f5c": "a8503a", "8d6640": "6e2f22", "bd8958": "9a4834", "e0ab79": "c46a50", "d29d6c": "b65d45", "b88453": "8c4130"}
## The roof to straw.
const THATCH_SWAP := {"c58f5c": "d6b25e", "8d6640": "94742f", "bd8958": "c7a24f", "e0ab79": "ead08a", "d29d6c": "dfbf6d", "b88453": "b8913f"}

## A field: its soil is the "dirt" blob shaped to the footprint, furrowed; its crop is one
## plant tile set out in rows ("gap" px apart), recoloured by stage ("" is bare soil).
const FIELD := {
	"soil": "dirt", "gap": 8,
	"sprouting": {"plant": TUFT},
	"growing": {"plant": TALL},
	"ripe": {"plant": TALL, "swap": {"648c32": "a8802a", "88bd32": "f6dc6a", "7bad2c": "e0b440"}},
	"failed": {"plant": TALL, "swap": {"648c32": "2a2420", "88bd32": "5a4a3a", "7bad2c": "43362c"}},
}

## 0.40: parts of buildings the sheets have no tile for, drawn here a pixel a letter in the
## land sheet's manner (one-pixel lines a shade darker than the fill, light from the top
## left) and its colours. "." is nothing; every letter is a colour in "pal". A structure's
## placement ["draw", offset, name] puts one down.
const DRAWN := {
	# 1.3.2 (dye_plants_seen): the dye plants growing wild: woad's rosette of blue-green leaves under its
	# yellow sprays, weld's tall yellow spikes, and madder scrambling low, its red roots showing.
	"wild_woad": {"pal": {"y": "e8d050", "Y": "f4e88a", "g": "5f8a5a", "b": "8ac0c0", "B": "4a8a92", "d": "2f5a60"}, "rows": [
		"................",
		"................",
		"................",
		"................",
		"......y..y......",
		".....yYy.Yy.....",
		"......y.yy......",
		"..b....gg....b..",
		"..Bb...gg...bB..",
		"...Bb..gg..bB...",
		".bb.Bb.gg.bB.bb.",
		".BBbbBbggbBbbBB.",
		"...BBBbbbbBBB...",
		".....dBBBBd.....",
		"......dddd......",
		"................"]},
	"wild_weld": {"pal": {"y": "d8c838", "Y": "f2e878", "g": "6a8a34", "l": "8aa844", "d": "4a6a28"}, "rows": [
		"................",
		"....y......y....",
		"...yY......Yy...",
		"....Yy....yY....",
		"...yY......Yy...",
		"....Yy....yY....",
		"...yYy....yYy...",
		"...yYy....yYy...",
		"....g..y...g....",
		"....g.yYy..g....",
		"..l.g.yY...g.l..",
		"...lg..Yy.lgl...",
		"....g..g.l.g....",
		"...lgl.g..lgl...",
		"....dd.dd.dd....",
		"................"]},
	"wild_madder": {"pal": {"l": "9ac05a", "g": "5f8a34", "r": "c8482f", "R": "8f2a20"}, "rows": [
		"................",
		"................",
		"................",
		"................",
		"......l.........",
		".....lgl...l....",
		"..l...g...lgl...",
		".lgl..gl...g.l..",
		"..g.r.gg.r.ggl..",
		"..gg..g...gg....",
		"...g.gg.g.g.r...",
		"..rggggggggg....",
		"...RrgRrgRrR....",
		"..Rr.R.r.R.rR...",
		".....r...R......",
		"................"]},
	# 0.77: a stone wall's stretch, east-west: merlons along its top, coursed grey blocks, its foot in the turned earth
	"wall_ew": {"pal": {"o": "2a2a2e", "L": "c2c0b6", "S": "8e8c86", "s": "6e6c68", "m": "4a4a46", "e": "4a3622", "E": "6b5238"}, "rows": [
		"ooooo...ooooo...",
		"oLLLo...oLLLo...",
		"oSSSo...oSsSo...",
		"oSsSooooosSSoooo",
		"LLLLLLLLLLLLLLLL",
		"SSSSSSSmSSSsSSSm",
		"SsSSSSSmSSSSSSSm",
		"SSSSSsSmSSSSSsSm",
		"mmmmmmmmmmmmmmmm",
		"SSSmSSSSSsSmSSSS",
		"SSSmSsSSSSSmSSsS",
		"SsSmSSSSSSSmSSSS",
		"mmmmmmmmmmmmmmmm",
		"SSSSSSSmSSSSSSSm",
		"SSSsSSSmSSsSSSSm",
		"SSSSSSSmSSSSSSSm",
		"mmmmmmmmmmmmmmmm",
		"SSSmSSSSSSSmSsSS",
		"SsSmSSSsSSSmSSSS",
		"SSSmSSSSSSSmSSSS",
		"ssssssssssssssss",
		"eEEEEEEEEEEEEEEe",
		"eEEEEEEEEEEEEEEe",
		"eeeeeeeeeeeeeeee"]},
	# 0.77: a north-south stone wall seen from above: its walk, the joints between the blocks
	"wall_ns": {"pal": {"o": "2a2a2e", "L": "c2c0b6", "S": "8e8c86", "s": "6e6c68", "m": "4a4a46", "e": "4a3622", "E": "6b5238"}, "rows": [
		"oLLLLLLLLLLo",
		"oLLLLLLLLLLo",
		"oLLLLLmLLLLo",
		"oLLLLLmLLLLo",
		"oLLLLLmLLLLo",
		"oLLLLLmLLLLo",
		"ommmmmmmmmmo",
		"oLLLmLLLLLLo",
		"oLLLmLLLLLLo",
		"oLLLmLLLLLLo",
		"oLLLmLLLLLLo",
		"ommmmmmmmmmo",
		"oLLLLLLLmLLo",
		"oLLLLLLLmLLo",
		"oLLLLLLLmLLo",
		"ommmmmmmmmmo"]},
	# ...and its south end, the face of the blocks
	"wall_ns_face": {"pal": {"o": "2a2a2e", "L": "c2c0b6", "S": "8e8c86", "s": "6e6c68", "m": "4a4a46", "e": "4a3622", "E": "6b5238"}, "rows": [
		"oLLLLLLLLLLo",
		"oooooooooooo",
		"SSSSSmSSSSSS",
		"SsSSSmSSSsSS",
		"SSSSSmSSSSSS",
		"mmmmmmmmmmmm",
		"SSmSSSSSSmSS",
		"SSmSSsSSSmSS",
		"SSmSSSSSSmSS",
		"mmmmmmmmmmmm",
		"SSSSSmSSSSSS",
		"SsSSSmSSSSSS",
		"ssssssssssss",
		"eEEEEEEEEEEe",
		"eEEEEEEEEEEe",
		"eeeeeeeeeeee"]},
	# 0.77: a standing lantern: a lantern hung from a post's arm, dark
	"lantern_post": {"pal": {"o": "1e140c", "W": "4a3a2a", "P": "6e5338", "p": "4e3a28", "G": "5a5a4a", "g": "7a7a62", "e": "4a3622", "E": "6b5238"}, "rows": [
		".........ooooo..",
		"....oo..oPPPPo..",
		"...oWWo.ooooPo..",
		"...oooo....oPo..",
		"..oGgGGo...oPo..",
		"..oGggGo...oPo..",
		"..oGgGGo...oPo..",
		"...oooo....oPo..",
		"....oo.....oPo..",
		"...........oPo..",
		"...........oPo..",
		"...........oPo..",
		"...........oPo..",
		"..........opPpo.",
		".........eEEEEEe",
		".........eeeeeee"]},
	# ...and lit
	# (0.88, playtest: "Lantern doesn't actually appear to be lit when it's lit (i.e. the tile icon)":
	# the flame shows white-hot through the glass, the frame's bars catch the glow, and a halo of
	# light spills round it, so it reads as burning at a glance)
	"lantern_post_lit": {"pal": {"o": "1e140c", "W": "4a3a2a", "P": "6e5338", "p": "4e3a28", "y": "ffd36a", "Y": "fff2b0", "F": "ffffff", "h": "ffb43c", "e": "4a3622", "E": "6b5238"}, "rows": [
		".........ooooo..",
		"..h.oo.hoPPPPo..",
		"...oyyo.ooooPo..",
		".h.oooo.h..oPo..",
		"h.oyYYyo.h.oPo..",
		"..oYFFYo...oPo..",
		"h.oyYYyo.h.oPo..",
		".h.oooo.h..oPo..",
		"..h.yy.h...oPo..",
		"...........oPo..",
		"...........oPo..",
		"...........oPo..",
		"...........oPo..",
		"..........opPpo.",
		".........eEEEEEe",
		".........eeeeeee"]},
	# 0.77: a glow-lantern: a staff stood in a ring of stones, its head dull
	"glow_staff": {"pal": {"o": "1e1a24", "d": "5e5a6a", "W": "7a5a3a", "w": "9a9aa8", "S": "8e8c86", "s": "6e6c68"}, "rows": [
		"......oooo......",
		".....oddddo.....",
		".....oddddo.....",
		".....oddddo.....",
		"......oooo......",
		".......oWo......",
		".......oWo......",
		".......oWo......",
		".......owo......",
		".......oWo......",
		".......oWo......",
		".......oWo......",
		"....ooooWoooo...",
		"...oSSsoWoSsSo..",
		"...oSSSooosSSo..",
		"....oooo.oooo..."]},
	# ...and glowing with the cast in it
	"glow_staff_lit": {"pal": {"o": "1e1a24", "c": "ffd98a", "C": "fff6d8", "W": "7a5a3a", "w": "9a9aa8", "S": "8e8c86", "s": "6e6c68"}, "rows": [
		"......oooo......",
		".....ocCCco.....",
		".....oCCCCo.....",
		".....ocCCco.....",
		"......oooo......",
		".......oWo......",
		".......oWo......",
		".......oWo......",
		".......owo......",
		".......oWo......",
		".......oWo......",
		".......oWo......",
		"....ooooWoooo...",
		"...oSSsoWoSsSo..",
		"...oSSSooosSSo..",
		"....oooo.oooo..."]},
	# 0.62: a palisade's stake (STRUCTURES.palisade, palisade_ns): weathered dark wood, the point
	# cut, two lashings of rope, its foot in the turned earth of the ditch.
	"gate_wood": {"pal": {"o": "1e140c", "W": "6e5338", "w": "4e3a28", "d": "33251a", "P": "a07a4c", "p": "7a5a36", "L": "a48a5a"}, "rows": [
		".oo..........oo.",
		"oWdo........oWdo",
		"oWdooooooooooWdo",
		"oWdoPPpPPpPPoWdo",
		"oWdoPpLppPPpoWdo",
		"oWdoPPpLpPPpoWdo",
		"oWdoPPpPLpPpoWdo",
		"oWdoPPpPpLPpoWdo",
		"oWdoPPpPpPLpoWdo",
		"oWdoPPpPpPPLoWdo",
		"oWdoLLLLLLLLoWdo",
		"oWdoPLpPpPPpoWdo",
		"oWdoPpLPpPPpoWdo",
		"oWdoPPpLpPPpoWdo",
		"oWdoPPpPLPPpoWdo",
		"oWdoPPpPpLPpoWdo",
		"oWdoPPpPpPLpoWdo",
		"oWdoPPpPpPPLoWdo",
		"oWdoLLLLLLLLoWdo",
		"oWdoPPpPPpPPoWdo",
		"oWdoPPpPPpPPoWdo",
		"oWdooooooooooWdo",
		"oWwo........oWwo",
		"oooo........oooo"]},
	# 1.5 (gate_side_on; the designer's pick of the mockups, pixel for pixel): the gate of a wall running
	# north and south: a post either side of the way through, and the door standing open off the far one.
	"gatepost_wood": {"pal": {"o": "1e140c", "W": "6e5338", "w": "4e3a28", "d": "33251a", "L": "a48a5a"}, "rows": [
		"..oooo..",
		".oLLLLo.",
		".oWWwdo.",
		".oWWwdo.",
		".oWWwdo.",
		".oLLLLo.",
		".oWWwdo.",
		".oWWwdo.",
		".oWWwdo.",
		".oWWwdo.",
		".oWWwdo.",
		".oWWwdo.",
		".oWWwdo.",
		".oWWwdo.",
		".oLLLLo.",
		".oWWwdo.",
		".oWWwdo.",
		".oWWwdo.",
		".oWWwdo.",
		".oooooo."]},
	"gatepost_stone": {"pal": {"o": "2a2a2e", "W": "c2c0b6", "w": "8e8c86", "d": "6e6c68"}, "rows": [
		"oooooooooo",
		"oWWWWWWWWo",
		"oWWWWWWWWo",
		"oooooooooo",
		".owwwwwdo.",
		".owwwwwdo.",
		".oddddddo.",
		".owwwwwdo.",
		".owwwwwdo.",
		".owwwwwdo.",
		".oddddddo.",
		".owwwwwdo.",
		".owwwwwdo.",
		".owwwwwdo.",
		".oddddddo.",
		".owwwwwdo.",
		".owwwwwdo.",
		".owwwwwdo.",
		".oddddddo.",
		".oooooooo."]},
	"gatepost_thorn": {"pal": {"o": "1a2614", "G": "3f6b2c", "g": "2a4a1e", "L": "6e9a44", "h": "d8c89a", "r": "b8342a", "T": "5a3d22", "t": "3b2814"}, "rows": [
		"..oooo..",
		".oGLGGo.",
		"oGGLGGgo",
		"GLGrGGgG",
		"GGGGhGgG",
		"gGGGGGgg",
		".ogTTgo.",
		".oTTTto.",
		".oTtTto.",
		"hoTTttoh",
		".oTTTto.",
		".oTtTto.",
		".oTTTto.",
		".oTTtto.",
		"hoTtTtoh",
		".oTTTto.",
		".oTTtto.",
		".oTtTto.",
		".oTTTto.",
		".oooooo."]},
	"gate_leaf_wood": {"pal": {"o": "1e140c", "P": "a07a4c", "p": "7a5a36", "L": "a48a5a", "i": "2a2622", "g": "c8a040"}, "rows": [
		"ooooooooooooo",
		"oPPpPPpPPpPPo",
		"oiiiiiiiiiPPo",
		"oPPpPPpPPpPPo",
		"oPPpPPpPPpPPo",
		"oPPpPPpPPpPPo",
		"oLPpPPpPPpPPo",
		"oPLpPPpPPpPPo",
		"oPPLPPpPggpPo",
		"oPPpLPpPggpPo",
		"oPPpPLpPPpPPo",
		"oPPpPPLPPpPPo",
		"oPPpPPpLPpPPo",
		"oPPpPPpPLpPPo",
		"oiiiiiiiiiPPo",
		"oPPpPPpPPpPPo",
		"oPPpPPpPPpPPo",
		"ooooooooooooo"]},
	"gate_leaf_stone": {"pal": {"o": "2a2a2e", "P": "8a6238", "p": "6b4a2c", "L": "a8804c", "i": "2e2a28", "g": "c8a040"}, "rows": [
		"ooooooooooooo",
		"oPPpPPpPPpPPo",
		"oiiiiiiiiiPPo",
		"oPPpPPpPPpPPo",
		"oPPpPPpPPpPPo",
		"oPPpPPpPPpPPo",
		"oLPpPPpPPpPPo",
		"oPLpPPpPPpPPo",
		"oPPLPPpPggpPo",
		"oPPpLPpPggpPo",
		"oPPpPLpPPpPPo",
		"oPPpPPLPPpPPo",
		"oPPpPPpLPpPPo",
		"oPPpPPpPLpPPo",
		"oiiiiiiiiiPPo",
		"oPPpPPpPPpPPo",
		"oPPpPPpPPpPPo",
		"ooooooooooooo"]},
	"gate_leaf_thorn": {"pal": {"o": "1a2614", "T": "5a3d22", "t": "3b2814", "P": "8a6a3e", "p": "5e4426"}, "rows": [
		"ooooooooooooo",
		"oPpPpPpPpPpPo",
		"oPPpPPpPPpPPo",
		"opPpPpPpPpPpo",
		"oPpPPpPPpPPpo",
		"oPpPpPpPpPpPo",
		"oPPpPPpPPpPPo",
		"opPpPpPpPpPpo",
		"oPpPpTTTpPpPo",
		"opPpPTtTPpPpo",
		"oPPpPPpPPpPPo",
		"opPpPpPpPpPpo",
		"oPpPPpPPpPPpo",
		"oPpPpPpPpPpPo",
		"oPPpPPpPPpPPo",
		"opPpPpPpPpPpo",
		"oPpPPpPPpPPpo",
		"ooooooooooooo"]},
	# 1.5 (wall_end_caps; the designer's pick of the mockups, pixel for pixel): the post a wall ends in, a
	# small roofed lookout of stakes and planks, and a crenellated turret of the wall's own stone.
	"post_wood": {"pal": {"o": "1e140c", "T": "a8744a", "t": "8a5a34", "W": "6e5338", "k": "2c1e14", "d": "33251a", "P": "a07a4c", "p": "7a5a36", "w": "4e3a28", "L": "a48a5a", "l": "7a6440", "e": "4a3622", "E": "6b5238"}, "rows": [
		".......oo.......",
		".....ooTToo.....",
		"...ooTTtTTtoo...",
		".ooTTtTTtTTttoo.",
		"oTTtTTtTTtTTttto",
		"oooooooooooooooo",
		".oWkkkkkkkkkkdo.",
		".oWkkkkkkkkkkdo.",
		".oWkkkkkkkkkkdo.",
		".oWkkkkkkkkkkdo.",
		"oooooooooooooooo",
		"oPPpPPpPPpPPpPpo",
		"oPPpPPpPPpPPpPpo",
		"oPPpPPpPPpPPpPpo",
		"oooooooooooooooo",
		"oWWWwwwwwwwwwddo",
		"oWWWwwwwwwwwwddo",
		"oLLLLLLLLLLLLLLo",
		"olLLlLlLllLlLllo",
		"oWWWwwwwwwwwwddo",
		"oWWWwdwdwwwwwddo",
		"oWWWwdwdwwwwwddo",
		"oWWWwwwwwwwwwddo",
		"oWWWwwwwwwwdwddo",
		"oWWWwwwwwwwdwddo",
		"oLLLLLLLLLLLLLLo",
		"olLLlLlLllLlLllo",
		"oWWWwwwwwwwwwddo",
		"oWWWwwwwwwwwwddo",
		"oeEEEEEEEEEEEEeo",
		"eEEEEEEEEEEEEEEe",
		".eeeeeeeeeeeeee."]},
	"post_stone": {"pal": {"o": "2a2a2e", "L": "c2c0b6", "S": "8e8c86", "s": "6e6c68", "m": "4a4a46", "e": "4a3622", "E": "6b5238"}, "rows": [
		"oooo..oooo..oooo",
		"oLLo..oLLo..oLLo",
		"oSso..oSso..oSso",
		"oSsoooosSoooosso",
		"oLLLLLLLLLLLLLLo",
		"oSSSSSSSSSSSSsso",
		"omSmSmSmSmSmSmmo",
		".oooooooooooooo.",
		".oLSSSSmSSSSsso.",
		".oLSSSoooSSSsso.",
		".oLSmSoooSSmsso.",
		".ommmmooommmmmo.",
		".oLSSSoooSSSsso.",
		".oLSSSSmSSSSsso.",
		".oLSSsSmSSSSsso.",
		".ommmmmmmmmmmmo.",
		".oLSmSSSSSSmsso.",
		".oLSmSSSsSSmsso.",
		".oLSmSSSSSSmsso.",
		".ommmmmmmmmmmmo.",
		".oLSSSSmSSSSsso.",
		".oLSsSSmSSSSsso.",
		".oLSSSSmSSsSsso.",
		".ommmmmmmmmmmmo.",
		".oLSmSSSSSSmsso.",
		".oLSmSSSSSSmsso.",
		".oLSmSsSSSSmsso.",
		".ommmmmmmmmmmmo.",
		".oLSSSSmSSSSsso.",
		"oeEEEEEEEEEEEEeo",
		"eEEEEEEEEEEEEEEe",
		".eeeeeeeeeeeeee."]},
	# 1.1 (thornwall): the living hedge (STRUCTURES.thornwall) and its gate (thorn_gate)
	"thornwall": {"pal": {"o": "1a2614", "G": "3f6b2c", "g": "2a4a1e", "L": "6e9a44", "h": "d8c89a", "r": "b8342a", "T": "5a3d22", "t": "3b2814", "e": "4a3622", "E": "6b5238"}, "rows": [
		"....oooo..ooo...",
		"..ooGGLGooGLGoo.",
		".oGGLLGGGGGLLGGo",
		"oGGLGGGrGGGGGGgo",
		"GGGGGhGGGGGGrGgG",
		"GLGGGGGgGGhGGGgG",
		"GGGrGGGGGLGGGGgG",
		"GGGGGGhGGGGgGrgG",
		"gGhGGGGGGGGGGGhg",
		"GGGGgGGLGGGrGGgG",
		"GLGGGGGGGGGGGGgG",
		"gGGrGGhGGgGGhGgg",
		"GGGGGGGGGGGGGGgG",
		"gGhGGgGGrGGGGGhg",
		"GGGGGGGGGGGgGGgG",
		"gGGGrGGhGGGGGrgg",
		"ggGGGGGGGGhGGGgg",
		"gGgGhGGgGGGGgGgg",
		"gggGGgGGGgGGGggg",
		"ggTgggTgggTggTgg",
		"ghTgghTghgTghTgh",
		".oTt.oTt.oTt.oTt",
		".oTt.oTt.oTt.oTt",
		"eeeeeeeeeeeeeeee",
		"eEeEEeEEeEEeEEeE",
		"EeEEeEEeEEeEEeEE",
		"eEEeEEeEEeEEeEEe",
		"eeeeeeeeeeeeeeee",]},
	"thorn_gate": {"pal": {"o": "1a2614", "G": "3f6b2c", "g": "2a4a1e", "L": "6e9a44", "h": "d8c89a", "r": "b8342a", "T": "5a3d22", "t": "3b2814", "P": "8a6a3e", "p": "5e4426", "e": "4a3622", "E": "6b5238"}, "rows": [
		"...ooooooooooo..",
		".ooGGLGGGLGGGGo.",
		"oGGLLGGrGGGLLGgo",
		"GGLGGhGGGGhGGGgG",
		"GGGGooooooooGGgG",
		"GrGoPpPpPpPpoGrg",
		"GGToPpPpPpPpoTgG",
		"gGToPPpPPpPPoTGg",
		".oToPpPpPpPpoTo.",
		".oTopPpPpPpPoTo.",
		".oToPpPpPpPpoTo.",
		"hoTtPPpPPpPPotTh",
		".oToPpPpPpPpoTo.",
		".oTopPpPpPpPoTo.",
		".oToPpPpPpPpoTo.",
		"hoTtPPpPPpPPotTh",
		".oToPpPpPpPpoTo.",
		".oTopPpPpPpPoTo.",
		".oTtoooooooootTo",
		"eeeeeeeeeeeeeeee",
		"eEeEEeEEeEEeEEeE",
		"EeEEeEEeEEeEEeEE",
		"eEEeEEeEEeEEeEEe",
		"eeeeeeeeeeeeeeee",]},
	"gate_stone": {"pal": {"t": "e2e0d8", "f": "bcbab2", "s": "9a988f", "o": "64625c", "D": "6b4a2c", "d": "4a3220", "i": "c8a040"}, "rows": [
		"..oooooooooooo..",
		".offttttttttffo.",
		"offsoooooooosffo",
		"ofsodddddddddsfo",
		"ofsoDDDdDDDdosfo",
		"ftsoDDDdDDDdostf",
		"ffsoDDDdDDDdosff",
		"ofsoDDDdDDDdosfo",
		"ofsoDDDdDDDdosfo",
		"ftsoDDDdDDiDostf",
		"ffsoDDDdDDiDosff",
		"ofsoDDDdDDDdosfo",
		"ofsoDDDdDDDdosfo",
		"ftsoDDDdDDDdostf",
		"ffsoDDDdDDDdosff",
		"ofsoDDDdDDDdosfo",
		"ofsoDDDdDDDdosfo",
		"ftsoDDDdDDDdostf",
		"ffsoDDDdDDDdosff",
		"ofsoDDDdDDDdosfo",
		"ofsoDDDdDDDdosfo",
		"ftsoDDDdDDDdostf",
		"ffsoDDDdDDDdosff",
		"ofsoDDDdDDDdosfo",
		"ofsoooooooooosfo",
		"ffssssssssssssff",
		"oooooooooooooooo"]},
	"trench_ew": {"pal": {"o": "2a1d13", "d": "35261a", "m": "4d3826", "e": "7a5b3c", "l": "987650", "w": "5f7078"}, "rows": [
		"................................................",
		"...e..............e.....................e.......",
		".....ll.el.e.lelle.lllee.ell.ll.el.llll.leel....",
		"..llleeleeleleeeeeleeeeeeeeeeeeeeeeeeeeeeeee.l..",
		".leeeooeooeoeoooooeoooooeoooeooeooeooooeoooolee.",
		"leoooddoddododddddodddddodddoddoddoddddoddddeoee",
		"leodddddddddddddddddddddddddddddddddddddddddooel",
		"eeoddddddmdmdmddmmddddmmddmmdmmdmddmmdmdmmdddoel",
		"leodmmddmmmmmmmmmmdmmddmmmdddddmmdmmddmmdmmmdoee",
		"leomdddddwwwwdmmmwwdddmwwmmmmmmmmwwmdddmmdddmoel",
		"eeommmmmmmmddmmdmmdmmdddmmmmmmmmmdmmmmddmdmmmoee",
		".ememmmdmdmmdmmdmmdmmmmmdmdmmmmmmmmmmmmmdmmmlme.",
		"..e.lemmmmmememmemmeemmememmmmelemmemlmmmmmm.l..",
		"......lllee.e.le.ll..le.l.elee...le.e.eeleee....",
		"..e...e..e......................................",
		"................................................"]},
	"trench_ns": {"pal": {"o": "2a1d13", "d": "35261a", "m": "4d3826", "e": "7a5b3c", "l": "987650", "w": "5f7078"}, "rows": [
		".....eleele.....",
		"....eeeeeeee....",
		"...leooooooml...",
		"...leoddmdme....",
		"..leodddddmmml..",
		"..eeodddmmmmme..",
		"...eeoddmdmmme..",
		"..eeoddmdmmmml..",
		"...eeoddwwddme..",
		"..leodddmmmdme..",
		"..leodddmmmdme..",
		"..leodddmdddml..",
		"...eeodddmmme...",
		"..eeodddmmdme...",
		".e.leoddmmmme.e.",
		"...eeoddmmmmmle.",
		"..leoddmdmmmme..",
		"...leodddmmmme..",
		"...leoddmddml...",
		"...leoddmmmdme..",
		".eeeoddmwwdmml..",
		"...leoddddmmme..",
		"..leoddmmdmml...",
		"..leoddmmmmdmle.",
		"..leodddmmdmme..",
		"..leoddmmmdme.e.",
		"...leoddmmmdml..",
		"..eeodddmmmdme..",
		"..eeoddmmmddml..",
		"...eeoddwwmdme..",
		"..eeoddmmmmmml..",
		"...leoddmmddme..",
		"..leoddddmmdme..",
		"..leoddmwwdmme..",
		"..eeoddmmdddml..",
		"..leodddmmmmme..",
		"...leodddddmml..",
		"...eeoddwwdml...",
		"..leoddmmmdml...",
		"...eeoddmdmmme..",
		"..leoddddmmmme..",
		"...leoddmddmml..",
		"...eeoddmmmmml..",
		"..eeoddddmdme...",
		"...eeoddmmmml...",
		"...leoddmmdml...",
		"....lemmmmme....",
		".....leeeel....."]},
	"stake": {"pal": {"o": "1e140c", "W": "6e5338", "w": "4e3a28", "d": "33251a", "L": "a48a5a", "l": "7a6440",
			"e": "4a3622", "E": "6b5238"}, "rows": [
		"...oo...",
		"..oWdo..",
		"..oWdo..",
		".oWWwdo.",
		".oWwwdo.",
		".oWwwdo.",
		".oWwwdo.",
		".oLLLLo.",
		".olLlLo.",
		".oWwwdo.",
		".oWwwdo.",
		".oWwdwo.",
		".oWwwdo.",
		".oWwwdo.",
		".oWwwdo.",
		".oWwwdo.",
		".oLLLLo.",
		".olLlLo.",
		".oWwwdo.",
		".oWwwdo.",
		".oWwwdo.",
		".oWwwdo.",
		"oeEEEEeo",
		"eEEEEEEe",
		"eeeeeeee"]},
	# 0.54 (textiles): a warp-weighted loom: a beam on two posts, woven wool at the top, the warp
	# hanging through the heddle bar to a row of stone weights.
	"loom": {"pal": {"o": "5e4128", "w": "b98b5e", "W": "8f673f", "t": "efe6cf", "c": "8a4a3a", "C": "a35e48", "s": "8a8a84", "S": "6e6e68"}, "rows": [
		".oooooooooooooooooooooooooooooo.",
		"owwwwwwwwwwwwwwwwwwwwwwwwwwwwwwo",
		"oWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWo",
		".owoCcCcCcCcCcCcCcCcCcCcCcCcowo.",
		".owocCcCcCcCcCcCcCcCcCcCcCcCowo.",
		".owoCcCcCcCcCcCcCcCcCcCcCcCcowo.",
		".owottttttttttttttttttttttttowo.",
		".owo.t.t.t.t.t.t.t.t.t.t.t.towo.",
		".owoooooooooooooooooooooooooowo.",
		".owo.t.t.t.t.t.t.t.t.t.t.t.towo.",
		".owo.t.t.t.t.t.t.t.t.t.t.t.towo.",
		".owo.t.t.t.t.t.t.t.t.t.t.t.towo.",
		".owo.S.S.S.S.S.S.S.S.S.S.S.Sowo.",
		".owo.s.s.s.s.s.s.s.s.s.s.s.sowo.",
		".owo........................owo.",
		"oWWWo......................oWWWo"]},
	# 1.3 (dyes): a round stone vat of blue dye, a stirring stick in it, over a fire pit's embers.
	"dye_vat": {"pal": {"o": "4a4a45", "s": "c9c9c2", "S": "a3a39c", "d": "7f7f78", "k": "2f4f8a", "b": "4f74c0", "w": "b98b5e",
			"e": "3a2a1e", "f": "e07a2e", "F": "f2c14e"}, "rows": [
		"................",
		"...........w....",
		"..........w.....",
		"..ooooooowoooo..",
		".osssssswssssso.",
		".osdkkkkwkkkdso.",
		".osdkbbbbbbkdso.",
		".ossddddddddsso.",
		".oSSSSdSSSSdSSo.",
		".oSdSSSSSdSSSSo.",
		".oSSSdSSSSSdSSo.",
		"..oooooooooooo..",
		"...eFfeFfeFfe...",
		"..eefFfeefFfee..",
		"...eeeeeeeeee...",
		"................"]},
	# Playtest: "the hut, fences, etc are all a little bit isometric... The well looks entirely
	# 2d". A shingled roof on two posts, the windlass and its bucket, over a round stone
	# shaft seen from the same three-quarter angle as the huts: the rim's top, dark water,
	# the coursed front.
	"well": {"pal": {"o": "8d6640", "h": "e0ab79", "r": "c58f5c", "R": "bd8958", "p": "d29d6c", "a": "a87e54", "c": "c8a480", "b": "b98b5e",
			"l": "62625d", "s": "c9c9c2", "S": "a3a39c", "d": "7f7f78", "k": "3f8f98", "w": "63c5cf"}, "rows": [
		"...oooooooooo...",
		"..ohhhhhhhhhho..",
		".ohrrrrrrrrrrro.",
		"oRRRRRRRRRRRRRRo",
		"oooooooooooooooo",
		"..opoaaaaaaopoa.",
		"..opo...c..opo.a",
		"..opo.obbo.opo..",
		"..lssssssssssl..",
		".lsdkkkkkkkkdsl.",
		".lsdkwwwwwwkdsl.",
		".lssddddddddssl.",
		".lSSSSdSSSSdSSl.",
		".lSdSSSSSdSSSSl.",
		".lSSSdSSSSSdSSl.",
		"..llllllllllll.."]},
	# 0.40, the new buildings' small parts. A root cellar's face: a stone arch set into the
	# mound, a plank door in it.
	"cellar_face": {"pal": {"l": "62625d", "s": "b8b8b1", "S": "96968f", "o": "8d6640", "w": "b98b5e", "W": "a87e54", "a": "5d5d5d"}, "rows": [
		"........llllll........",
		".....lllssssSslll.....",
		"....lsSsssssSssssl....",
		"...lSSSSSSSSSSSSSSl...",
		"..lSsssssSsssssSsssl..",
		".lsSsssssSsssssSssssl.",
		".lsSsssssoooossSssssl.",
		".lSSSSSooWwwwooSSSSSl.",
		"lsssssowwWwwwWwossSssl",
		"lsssssowwWwwwWwossSssl",
		"lssssowwwWwwwWwwosSssl",
		"lSSSSowwwWwwwWwwoSSSSl",
		"lssSsowwwWwwwWawossssl",
		"lssSsowwwWwwwWwwossssl",
		"lssSsowwwWwwwWwwossssl",
		"lSSSSowwwWwwwWwwoSSSSl",
		"lssssowwwWwwwWwwosSssl",
		"lssssowwwWwwwWwwosSssl",
		"llllllllllllllllllllll"]},
	# A storehouse's doors: two tall leaves, railed and X-braced, barn fashion.
	"barn_doors": {"pal": {"o": "8f673f", "b": "c8a480", "a": "9c7650", "w": "b98b5e", "W": "a87e54"}, "rows": [
		"oooooooooooooooooooooo",
		"obbbbbbbbboobbbbbbbbbo",
		"oaaaaaaaaaooaaaaaaaaao",
		"obbwwWwwbboobbwwWwwbbo",
		"owbbwWwbbwoowbbwWwbbwo",
		"owwbbWbbwwoowwbbWbbwwo",
		"owwWbbbWwwoowwWbbbWwwo",
		"owwWbbbWwwoowwWbbbWwwo",
		"owwbbWbbwwoowwbbWbbwwo",
		"owbbwWwbbwoowbbwWwbbwo",
		"obbwwWwwbboobbwwWwwbbo",
		"obbbbbbbbboobbbbbbbbbo",
		"oaaaaaaaaaooaaaaaaaaao",
		"obbwwWwwbboobbwwWwwbbo",
		"owbbwWwbbwoowbbwWwbbwo",
		"owwbbWbbwwoowwbbWbbwwo",
		"owwWbbbWwwoowwWbbbWwwo",
		"owwWbbbWwwoowwWbbbWwwo",
		"owwbbWbbwwoowwbbWbbwwo",
		"owbbwWwbbwoowbbwWwbbwo",
		"obbwwWwwbboobbwwWwwbbo",
		"obbbbbbbbboobbbbbbbbbo",
		"oaaaaaaaaaooaaaaaaaaao",
		"oooooooooooooooooooooo"]},
	# A crate, X-braced.
	"crate": {"pal": {"o": "8f673f", "a": "c8a480", "w": "b98b5e"}, "rows": [
		"ooooooo",
		"oawwwao",
		"owawawo",
		"owwawwo",
		"owawawo",
		"oawwwao",
		"ooooooo"]},
	# Two sacks of grain, tied at the neck (their colours a hair off the plaster's, so the
	# stone swap leaves them sacking).
	"sacks": {"pal": {"o": "918570", "b": "dacaa8", "B": "cec0a3", "y": "a87e54"}, "rows": [
		"..oo....oo..",
		".oyyo..oyyo.",
		"..ob....bo..",
		".obbo..obbo.",
		"obbbbooobbbo",
		"obbBbbobBbbo",
		"obbbBbobbbBo",
		"obbbbbobbbbo",
		".oooooooooo."]},
	# A smokehouse's hatch: hams and fish hanging in the dark.
	"smoke_hatch": {"pal": {"o": "8f673f", "k": "3a2e26", "a": "a87e54", "m": "8a3b2e", "M": "b5533c", "h": "d07a5a", "f": "9fa6a8"}, "rows": [
		"oooooooooooo",
		"okakkakkakko",
		"okakkakkakko",
		"omMmkfkkmMmo",
		"omhMkffkmhMo",
		"omMmkffkmMmo",
		"okmkkfkkkmko",
		"okkkkkkkkkko",
		"oooooooooooo"]},
	# An upright: a post holding up an open shed's roof.
	"post": {"pal": {"o": "8f673f", "p": "c8a480", "P": "b98b5e"}, "rows": [
		"oooo", "opPo", "opPo", "opPo", "opPo", "opPo", "opPo", "opPo", "opPo", "opPo", "opPo", "opPo", "opPo", "opPo", "opPo", "opPo", "opPo", "opPo", "oooo"]},
	# The underside of a granary: its shade on the ground, staddles at the corners, steps up
	# to the door.
	"granary_base": {"pal": {"k": "00000059", "l": "62625d", "s": "b8b8b1", "S": "96968f", "o": "8f673f", "w": "c8a480"}, "rows": [
		".kkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkk.",
		".klllllkkkkkkkkkkkkkooooooookkkkkkkkkkkkklllllk.",
		".lssssSlkkkkkkkkkkkkowwwwwwokkkkkkkkkkkklssssSl.",
		".kllSllkkkkkkkkkkkkooooooooookkkkkkkkkkkkllSllk.",
		"...lSl.............owwwwwwwwo.............lSl...",
		"...lSl............oooooooooooo............lSl...",
		"...lSl............owwwwwwwwwwo............lSl...",
		"..lSSSl..........oooooooooooooo..........lSSSl..",
		".lSSSSSl.........owwwwwwwwwwwwo.........lSSSSSl."]},
	# A granary's door, open: sacks stacked in the dark inside.
	"granary_door": {"pal": {"o": "8f673f", "f": "b98b5e", "k": "3a2e26", "b": "dacaa8", "B": "cec0a3", "s": "918570", "y": "a87e54"}, "rows": [
		"..oooooooooo..",
		".offffffffffo.",
		"ofokkkkkkkkofo",
		"ofkkkkkkkkkkfo",
		"ofkkkkkkkkkkfo",
		"ofkkksykkkkkfo",
		"ofkksbbskkkkfo",
		"ofkksbBbsykkfo",
		"ofksbbbbsbskfo",
		"ofksbBbbbbbsfo",
		"ofsbbbbbbBbbso",
		"ofsbBbbbbbbbso",
		"oossssssssssso",
		"oooooooooooooo"]},
	# 0.45: a headstone: rounded grey stone, lit from the top left, lines cut across it, on a
	# low grassy mound of turned earth.
	"headstone": {"pal": {"l": "5d5d58", "s": "c9c9c2", "S": "a3a39c", "d": "85857e", "e": "6b5238", "E": "8a6a48", "g": "4f7d36"}, "rows": [
		"................",
		"......llll......",
		".....lssssl.....",
		"....lsssssSl....",
		"....lsSSSSSl....",
		"....lssssSSl....",
		"....lsdddSSl....",
		"....lssssSSl....",
		"....lsddSSSl....",
		"....lssssSSl....",
		"....lsSSSSSl....",
		"...lllllllllll..",
		"..eEEEEEEEEEEEe.",
		".eEEEgEEEEgEEEEe",
		".eeeeeeeeeeeeeee",
		"................"]},
	# 0.96: a burial ground's marker: a tall carved stone cross with a ring about its head, on a plinth
	# with a speck of moss, on the same mound a headstone has (fancier than any grave's stone).
	"burial_marker": {"pal": {"l": "4f4f4a", "s": "d6d6ce", "S": "a8a8a0", "d": "86867f", "r": "8f8f87", "m": "6f8f4a", "e": "6b5238", "E": "8a6a48", "g": "4f7d36"}, "rows": [
		"................",
		"......lllll.....",
		".....rlssSlr....",
		"....r.lssSl.r...",
		"...llllssSllll..",
		"...lsssssSSSSl..",
		"...lllldsSllll..",
		"....r.lssSl.r...",
		".....rlsdSlr....",
		"......lssSl.....",
		"......lsdSl.....",
		"......lssSl.....",
		"....llllllllll..",
		"....lsmsssSSSl..",
		"..eEEEgEEEEgEEe.",
		".eeeeeeeeeeeeeee"]},
	# 0.45: a grave marker: a cross of two lashed poles on the same mound.
	# 0.62 (sim/systems/tents.gd): a pitched tent: a linen ridge tent from the front, its lit side and
	# its shaded side, the dark of the door between, the pole's tip above, pegs and a shadow below.
	"tent": {"pal": {"o": "5e4128", "w": "efe6cf", "W": "c9b98f", "d": "3e2c1b", "p": "8a6a48", "s": "3f6b2c"}, "rows": [
		"................",
		".......pp.......",
		"......owwo......",
		".....owwWWo.....",
		"....owwwWWWo....",
		"....owwwdWWo....",
		"...owwwddWWWo...",
		"...owwwddWWWo...",
		"..owwwwdddWWWo..",
		"..owwwwdddWWWo..",
		".owwwwwddddWWWo.",
		".owwwwwddddWWWo.",
		"owwwwwwddddWWWWo",
		"oooooooooooooooo",
		".pp..ssssss..pp.",
		"................"]},
	# 0.62 (sim/systems/rafts.gd): a raft: poles lashed side by side with rope at both ends, a deck of
	# bundled thatch in the middle, a ripple at its foot.
	"raft": {"pal": {"o": "3e2c1b", "l": "a0703a", "L": "6b4523", "r": "d9c79a", "t": "d6b25e", "T": "a8873c", "q": "9fd3e6"}, "rows": [
		"................",
		"................",
		"................",
		".oooooooooooooo.",
		"ollrlllllllrlllo",
		"oLLrLLLLLLLrLLLo",
		"ollrlltTtTlrlllo",
		"oLLrLLTtTtLrLLLo",
		"ollrlltTtTlrlllo",
		"oLLrLLTtTtLrLLLo",
		"ollrlllllllrlllo",
		"oLLrLLLLLLLrLLLo",
		".oooooooooooooo.",
		"..qqqq....qqqq..",
		"................",
		"................"]},
	# 0.77 (sim/systems/rafts.gd): a longship side on: a red-and-white striped sail on its mast, a
	# planked hull curling up at prow and stern, round shields along the side, a wake at its foot.
	"longship": {"pal": {"o": "3e2c1b", "h": "8a5a2b", "H": "6b4523", "s": "ece2c8", "S": "b03a2e", "m": "5a3a1e", "y": "d6b25e", "q": "9fd3e6"}, "rows": [
		"................",
		"......mm........",
		"...SSsSSsSSs....",
		"...SsSSsSSsS....",
		"...SSsSSsSSs....",
		"...SsSSsSSsS....",
		"...SSsSSsSSs....",
		"o.....mm.......o",
		"ho....mm......oh",
		"hhoooooooooooohh",
		".hHhyhHhyhHhyhh.",
		".ohHHHHHHHHHHho.",
		"..oooooooooooo..",
		"...qqqq..qqqq...",
		"................",
		"................"]},
	# 0.82: the three-tile longship's sail (long_hull), set: red and white stripes on a yard; and
	# furled on its yard while the boat is moored. 0.84 (boats; the designer: "the sail is still its
	# original size and looks wrong on the 3-tile hull"): 24 px wide (was 16), about half the hull's
	# length as a longship's square sail is, and a little deeper (12 rows of cloth, was 9).
	"longship_sail": {"pal": {"o": "3e2c1b", "s": "ece2c8", "S": "b03a2e"}, "rows": [
		"oooooooooooooooooooooooo",
		"oSSssSSssSSssSSssSSssSSo",
		"oSSssSSssSSssSSssSSssSSo",
		"oSSssSSssSSssSSssSSssSSo",
		"oSSssSSssSSssSSssSSssSSo",
		"oSSssSSssSSssSSssSSssSSo",
		"oSSssSSssSSssSSssSSssSSo",
		"oSSssSSssSSssSSssSSssSSo",
		"oSSssSSssSSssSSssSSssSSo",
		"oSSssSSssSSssSSssSSssSSo",
		"oSSssSSssSSssSSssSSssSSo",
		".oSssSSssSSssSSssSSssSo.",
		"..oooooooooooooooooooo.."]},
	"longship_furled": {"pal": {"o": "3e2c1b", "s": "ece2c8", "S": "b03a2e", "m": "5a3a1e"}, "rows": [
		"oooooooooooooooooooooooo",
		"ommmmmmmmmmmmmmmmmmmmmmo",
		".oSsSSsSSsSSSSsSSsSSsSo.",
		"..oooooooooooooooooooo.."]},
	# 1.5 (sim/systems/oxcarts.gd; oxcart_long, the designer: "First tile is the cow, second tile is the driver
	# and passenger seat, third tile is the covered wagon bit. Give it four wheels"): the wagon on its own,
	# as Build shows it; then the whole cart facing right, down, and up the screen (`long_cart`), the cow's
	# tile left to her but for the shafts.
	"oxcart": {"pal": {"o": "3e2c1b", "l": "a0703a", "d": "8a5a2b", "w": "4f331b", "s": "c9a26a", "c": "eee4cc", "C": "cdbf9e", "k": "a99a78"}, "rows": [
		"................",
		"..oooooooooo....",
		".occkcccckcCo...",
		".occkcccckcCo...",
		"occckcccckccCo..",
		"occckcccckccCo..",
		"occckcccckccCo..",
		"occckcccckccCo..",
		"oCCCCCCCCCCCCo..",
		"olllllllllllloo.",
		"oddddddddddddooo",
		"oooooooooooooo..",
		".owwwo..owwwo...",
		".wsosw..wsosw...",
		".owwwo..owwwo...",
		"..ooo....ooo...."]},
	"oxcart_side": {"pal": {"o": "3e2c1b", "l": "a0703a", "L": "6b4523", "d": "8a5a2b", "w": "4f331b", "s": "c9a26a", "c": "eee4cc", "C": "cdbf9e", "k": "a99a78", "m": "7a7a80"}, "rows": [
		".....oooooooo................................",
		"...ookcccccckoo..............................",
		".oocckcccccckccoo............................",
		"occcckcccccckcCcco...........................",
		"occcckcccccckcCCCo...........................",
		"occcckcccccckcCCCo...........................",
		"occcckcccccckcCCCo...........................",
		"occcckcccccckcCCCo...........................",
		"occcckcccccckcCCCo...........................",
		"occcckcccccckcCCCo...........................",
		"occcckcccccckcCCCo...........................",
		"occcckcccccckcCCCo...........................",
		"occcckcccccckcCCCo...........................",
		"occcckcccccckcCCCo...........................",
		"occcckcccccckcCCCo...........................",
		"occcckcccccckcCCCoooooo......................",
		"oooooooooooooooooolllll.......oo.............",
		"olllllllllllllllllLLL.........lo.............",
		"olllllllllllllllllLLL.........lo.............",
		"oLLLLLoooooLLLLLLLlllllooooolllo.............",
		"oddddowwwwwoddddddddddowwwwwodllllllllllllllo",
		"odddowsososwoddddddddowsososwooooooooooooooo.",
		"ooooowosssowoooooooooowosssowoo..............",
		"....owssmsswo........owssmsswo...............",
		"....owosssowo........owosssowo...............",
		"....owsososwo........owsososwo...............",
		".....owwwwwo..........owwwwwo................",
		"......ooooo............ooooo................."]},
	"oxcart_south": {"pal": {"o": "3e2c1b", "l": "a0703a", "L": "6b4523", "d": "8a5a2b", "w": "4f331b", "c": "eee4cc", "C": "cdbf9e", "i": "2a1f16", "m": "7a7a80"}, "rows": [
		".......oooo.......",
		"......occCCo......",
		"....occccccCCo....",
		"....occccccCCo....",
		"...occciiiicCCo...",
		"...occiiiiiiCCo...",
		"..occiiiiiiiiCCo..",
		"..ociiiiiiiiiiCo..",
		"..ociiiiiiiiiiCo..",
		"..ociiiiiiiiiiCo..",
		"..ociiiiiiiiiiCo..",
		"ooociiiiiiiiiiCooo",
		"wwociiiiiiiiiiCoww",
		"wwociiiiiiiiiiCoww",
		"wwociiiiiiiiiiCoww",
		"wwociiiiiiiiiiCoww",
		"wwocLLLLLLLLLLCoww",
		"wwocLLLLLLLLLLCoww",
		"wwocLLLLLLLLLLCoww",
		"wwocLLLLLLLLLLCoww",
		"wwolllllllllllloww",
		"oooooooooooooooooo",
		"..oooooooooooooo..",
		"...oddddddddddo...",
		"...oLLLLLLLLLLo...",
		"...oddddddddddo...",
		"...oddddddddddo...",
		"oo.oLLLLLLLLLLo.oo",
		"ww.oddddddddddo.ww",
		"ww.oddddddddddo.ww",
		"ww.oLLLLLLLLLLo.ww",
		"ww.oddddddddddo.ww",
		"wwmoddddddddddomww",
		"ww.oLLLLLLLLLLo.ww",
		"ww.oddddddddddo.ww",
		"ww.oddddddddddo.ww",
		"ww.oLLLLLLLLLLo.ww",
		"oo.oddddddddddo.oo",
		"...ollllllllllo...",
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo..."]},
	"oxcart_north": {"pal": {"o": "3e2c1b", "l": "a0703a", "L": "6b4523", "d": "8a5a2b", "w": "4f331b", "c": "eee4cc", "C": "cdbf9e", "k": "a99a78", "i": "2a1f16", "m": "7a7a80"}, "rows": [
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo...",
		"...ol........lo...",
		"...oloooooooolo...",
		"...oddddddddddo...",
		"...oddddddddddo...",
		"oo.oLLLLLLLLLLo.oo",
		"ww.oddddddddddo.ww",
		"ww.oddddddddddo.ww",
		"ww.oLLLLLLLLLLo.ww",
		"ww.oddddddddddo.ww",
		"wwmodddoooodddomww",
		"ww.oLLoccCCoLLo.ww",
		"ww.ooccccccCCoo.ww",
		"ww.ooccccccCCoo.ww",
		"ww.occccccccCCo.ww",
		"oo.occccccccCCo.oo",
		"..occccckkcccCCo..",
		"..occcckiikccCCo..",
		"..occcckkkkccCCo..",
		"..occccckccccCCo..",
		"..occccckccccCCo..",
		"oooccccckccccCCooo",
		"wwoccccckccccCCoww",
		"wwoccccckccccCCoww",
		"wwoccccccccccCCoww",
		"wwoccccccccccCCoww",
		"wwooooooooooooooww",
		"wwolllllllllllloww",
		"wwolllllllllllloww",
		"wwoLLLLLLLLLLLLoww",
		"wwoddddddddddddoww",
		"oooooooooooooooooo",
		"..oooooooooooooo.."]},
	# 0.77: a coracle from above: hides stretched over a round of bent poles, a ripple at its foot.
	"coracle": {"pal": {"o": "3e2c1b", "h": "b08a5a", "L": "6b4523", "q": "9fd3e6"}, "rows": [
		"................",
		"................",
		"................",
		".....oooooo.....",
		"...ooLhhhhLoo...",
		"..oLhhhhhhhhLo..",
		"..ohhhLhhLhhho..",
		".oLhhhhhhhhhhLo.",
		".ohhhLhhhhLhhho.",
		"..oLhhhhhhhhLo..",
		"..ooLhhhhhhLoo..",
		"....oooooooo....",
		"...qqq....qqq...",
		"................",
		"................",
		"................"]},
	"grave_cross": {"pal": {"o": "5e4128", "w": "b98b5e", "W": "8f673f", "r": "d9c79a", "e": "6b5238", "E": "8a6a48", "g": "4f7d36"}, "rows": [
		"................",
		".......oo.......",
		"......owWo......",
		"......owWo......",
		"...oooowWoooo...",
		"..owwwwrrwwwWo..",
		"..oWWWWrrWWWWo..",
		"...oooowWoooo...",
		"......owWo......",
		"......owWo......",
		"......owWo......",
		"...eeeowWoeee...",
		"..eEEEEEEEEEEEe.",
		".eEEEgEEEEgEEEEe",
		".eeeeeeeeeeeeeee",
		"................"]},
	# 0.50: standing stones: three grey uprights on a grassy mound, the middle one tallest.
	"standing_stones": {"pal": {"o": "3c3c40", "s": "9a9aa2", "S": "73737c", "l": "c4c4cc", "e": "6b5238", "E": "8a6a48", "g": "4f7d36", "G": "6a9a48"}, "rows": [
		"................",
		".......oo.......",
		"......olso......",
		"......olSo......",
		"..oo..osSo..oo..",
		".olso.olSo.olso.",
		".olSo.osSo.olSo.",
		".osSo.olSo.osSo.",
		".olSo.osSo.olSo.",
		".osSo.olSo.osSo.",
		".olSo.osSo.olSo.",
		".gooGgooooGgoog.",
		"..eEEEEGEEEEEEe.",
		".eEEgEEEEEEgEEEe",
		".eeeeeeeeeeeeeee",
		"................"]},
	# 0.81 (systems/gods.gd): a god's shrine at three levels. Sticks: poles lashed into a little
	# frame with a red cloth, an offering bowl at its foot; a shrine: a stone niche under a red
	# roof, a lamp inside; a temple: a stone portico of four columns under a pediment, a gilt sign.
	"god_sticks": {"pal": {"o": "3f2c1c", "P": "8a6a48", "r": "8a2a22", "R": "b5433c", "e": "6b5238", "E": "8a6a48", "g": "4f7d36", "y": "d9b64e", "Y": "a8862e"}, "rows": [
		"................",
		"................",
		"......o..o......",
		".....oPo.oPo....",
		"......oP.Po.....",
		".......oPo......",
		".......oPo......",
		"......rRPoR.....",
		"......orPor.....",
		".......oPo......",
		".......oPo......",
		"....o..oPo..o...",
		"...oPo.oPo.oPo..",
		"..eEoEEyYyEEoEe.",
		".eEEgEEEEEEEgEEe",
		"................"]},
	"god_shrine": {"pal": {"K": "3c3c40", "R": "8a3b2e", "r": "b5533c", "s": "c4c4cc", "S": "9a9aa2", "d": "3a2e26", "D": "2a201a", "b": "ffd84a", "B": "d9b64e", "y": "d9b64e", "Y": "a8862e", "e": "6b5238", "E": "8a6a48", "g": "4f7d36"}, "rows": [
		"................",
		"......KKKK......",
		".....KRRRRK.....",
		"....KRrrrrRK....",
		"...KRrrrrrrRK...",
		"..KRRRRRRRRRRK..",
		"...KsssssssSK...",
		"...KsKKKKKKSK...",
		"...KsKdddDKSK...",
		"...KsKdbBDKSK...",
		"...KsKdddDKSK...",
		"...KsSSSSSSSK...",
		"..KssssyYsssSK..",
		"..KSSSSSSSSSSK..",
		".eEEgEEEEEEgEEEe",
		"................"]},
	"god_temple": {"pal": {"K": "3c3c40", "s": "c4c4cc", "S": "9a9aa2", "l": "e0e0e6", "w": "6e6e78", "d": "3a2e26", "D": "2a201a", "b": "ffd84a", "B": "d9b64e", "y": "d9b64e", "Y": "a8862e"}, "rows": [   # 0.94 (the designer chose a 3x3 temple, the shrine truly centred): 48 x 64, a wider gable with a gold sun, six columns before a shaded wall, the door in the middle
		"................................................",
		"................................................",
		"................................................",
		".......................KK.......................",
		".....................KsllSK.....................",
		"...................KssllllSSK...................",
		".................KssllllllllSSK.................",
		"...............KssllllllllllllSSK...............",
		".............KsslllllllbBlllllllSSK.............",
		"...........KssllllllllbbBBllllllllSSK...........",
		".........KssllllllllllBbBBllllllllllSSK.........",
		".......KsslllllllllllllBYlllllllllllllSSK.......",
		".....KssllllllllllllllllllllllllllllllllSSK.....",
		"...KssllllllllllllllllllllllllllllllllllllSSK...",
		"KSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSK",
		"KssssssssssssssssssssssssssssssssssssssssssssssK",
		"KSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSK",
		"KssyYssssyYssssyYssssyYssssyYssssyYssssyYssssyYK",
		"KSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSK",
		".KKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKK.",
		".KKKKKKKKKKKKKKKKKKwwwwwwwwwwKKKKKKKKKKKKKKKKKK.",
		".KslsSwwslsSwwslsSwwwwwwwwwwwwslsSwwslsSwwslsSK.",
		".KKlsKwwKlsKwwKlsKKyyyyyyyyyyKKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKKKKKKKKKKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddbdDdbdKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKlsKwwKlsKwwKlsKwKddddDdddKwKlsKwwKlsKwwKlsKK.",
		".KKKKKKKKKKKKKKKKKKKddddDdddKKKKKKKKKKKKKKKKKKK.",
		"KSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSK",
		"KssssssssssssssssssssssyYssssssssssssssssssssssK",
		"KSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSK",
		"KKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKK",
		"..ssssssssssssssssssssssssssssssssssssssssssss..",
		".SSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSS.",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................"]},
	# ---- 1.2 (shrine_art): the temple options (TEMPLE_LOOKS), drawn by scripts/temple120_rows.py ----
	# Option A: a timber hall, its shingled gable to the front, the bargeboards crossing above it in carved horns, a gilt sun in the gable, the double doors between carved posts (TEMPLE_LOOKS.A)
	"god_temple_a": {"pal": {"h": "e0ab79", "H": "d29d6c", "i": "c58f5c", "I": "bd8958", "j": "b88453", "J": "8d6640", "s": "a3a39c", "S": "b8b8b1", "m": "96968f", "n": "7f7f78", "N": "62625d", "K": "4e4f4a", "a": "b98b5e", "A": "c8a480", "b": "9c7650", "B": "8f673f", "o": "5e4128", "O": "3e2c1b", "p": "a87e54", "y": "ffd84a", "Y": "d9b64e", "z": "a8862e", "d": "3a2e26", "D": "2a201a", "f": "e2701c", "F": "ffd84a", "r": "c0302a"}, "rows": [
		"................................................",
		"................................................",
		".......................JJ.......................",
		"......................JJiJ......................",
		".....................JhJijJ.....................",
		"....................JhHJiJjJ....................",
		"...................JhHHJiIJjJ...................",
		"..................JhHHhJijIJjJ..................",
		".................JhHHhHJiJjIJjJ.................",
		".............ooOpoHHhHHJiIJjIJopOoo.............",
		".............oYHOpohHHhJijIJjopOIYo.............",
		".............oohHOpoHhHJiJjIopOJjoo.............",
		".............JhHHhOpoHHJiIJopOjIJjJ.............",
		"............JhHHhHHOpohJijopOIJjIJjJ............",
		"...........JhHHhHHhHOpoJiopOJjIJjIJjJ...........",
		"..........JhHHhHHhHHhOpoopOjIJjIJjIJjJ..........",
		".........JhHHhHHhHHhHHOYYOIJjIJjIJjIJjJ.........",
		"........JhHHhHHhHHhHHhoooojIJjIJjIJjIJjJ........",
		".......JhHHhHHhHHhHHhopoopojIJjIJjIJjIJjJ.......",
		"......JhHHhHHhHHhHHhoAoBBoAojIJjIJjIJjIJjJ......",
		".....JhHHhHHhHHhHHhopoBaaBopojIJjIJjIJjIJjJ.....",
		"....JhHHhHHhHHhHHhopoBAaabBopojIJjIJjIJjIJjJ....",
		"...JhHHhHHhHHhHHhoAoBbAaabABoAojIJjIJjIJjIJjJ...",
		"..JhHHhHHhHHhHHhopoBabAaabAaBopojIJjIJjIJjIJjJ..",
		".JhHHhHHhHHhHHhopoBaabAaabAaaBopojIJjIJjIJjIJjJ.",
		"JhHHhHHhHHhHHhoAoBAaabAaabAaabBoAojIJjIJjIJjIJjJ",
		"JHHhHHhHHhHHhopoBbAaabAaabAaabABopojIJjIJjIJjIJJ",
		"JHhHHhHHhHHhopoBabAaabAaYbAaabAaBopojIJjIJjIJjIJ",
		"JhHHhHHhHHhoAoBaabAaaYAYYbYaabAaaBoAojIJjIJjIJjJ",
		"JHHhHHhHHhopoBAaabAaabYyYYAaabAaabBopojIJjIJjIJJ",
		"JHhHHhHHhopoBbAaabAaaYyyyYYaabAaabABopojIJjIJjIJ",
		"JhHHhHHhoAoBabAaabAaYYYYYzYYabAaabAaBoAojIJjIJjJ",
		"JHHhHHhopoBaabAaabAaabYYzzAaabAaabAaaBopojIJjIJJ",
		"JHhHHhopoBAaabAaabAaaYAYYbYaabAaabAaabBopojIJjIJ",
		"JhHHhoAoBbAaabAaabAaabAaYbAaabAaabAaabABoAojIJjJ",
		"JHHhopoBabAaabAaabAaabAaabAaabAaabAaabAaBopojIJJ",
		"JHhopoBaabAaabAaabAaabAaabAaabAaabAaabAaaBopojIJ",
		"JhoAoBAaabAaabAaabAaabAaabAaabAaabAaabAaabBoAojJ",
		"JopoBbAaabAaabAaabAaabAaabAaabAaabAaabAaabABopoJ",
		"JpoBabAaabAaabAaabAaabAaabAaabAaabAaabAaabAaBopJ",
		"JoBaabAaabAaabAaabAaabAaabAaabAaabAaabAaabAaaBoJ",
		"JBAaabAaabAaabAaabAaabAaabAaabAaabAaabAaabAaabBJ",
		"JJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJ",
		"JOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOJ",
		".OOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOO.",
		".OBobapbapbaBoapOOOOOOOOOOOOOOOOapbBobapbapbaBO.",
		".OBobOOOOOOaBoapoAooooooooooooAoapbBoOOOOOObaBO.",
		".OBobaddddbaBoapoooBbBBOoBbBBoooapbBobddddpbaBO.",
		".OBobadFfdbaBoapoooBbBBOoBbBBoooapbBobdFfdpbaBO.",
		".OBobadffdbaBoapoAoBbBBOoBbBBoAoapbBobdffdpbaBO.",
		".OBobaddddbaBoapoooBbBBOoBbBBoooapbBobddddpbaBO.",
		".OBobOOOOOOaBoapoooOOOOOOOOOOoooapbBoOOOOOObaBO.",
		".OBBBBBBBBBBBBBBoAoBbBBOoBbBBoAoBBBBBBBBBBBBBBO.",
		".OBobapbapbaBoapoooBbBBOoBbBBoooapbBobapbapbaBO.",
		".OBobapbapbaBoapoooBbBYOoYbBBoooapbBobapbapbaBO.",
		".OBobapbapbaBoapoAoBbBBOoBbBBoAoapbBobapbapbaBO.",
		".OBobapbapbaBoapoooBbBBOoBbBBoooapbBobapbapbaBO.",
		".OBobapbapbaBoapoooOOOOOOOOOOoooapbBobapbapbaBO.",
		".OBobapbapbaBoapoAoBbBBOoBbBBoAoapbBobapbapbaBO.",
		".OBobapbapbaBoapoooBbBBOoBbBBoooapbBobapbapbaBO.",
		".OBobapbapbaBoapoooBbBBOoBbBBoooapbBobapbapbaBO.",
		".SSSSSSSSSSSSSSSoooBbBBOoBbBBoooSSSSSSSSSSSSSSS.",
		".ssssssssssssssssSSSSSSSSSSSSSSssssssssssssssss.",
		".KKKKKKKKKKKKKKKKmmmmmmmmmmmmmmKKKKKKKKKKKKKKKK."]},
	# ...its snow in winter (TEMPLE_LOOKS.A's "winter")
	"god_temple_a_snow": {"pal": {"c": "f0f5ff", "C": "d8dee8", "k": "b8c0cc"}, "rows": [
		"................................................",
		"................................................",
		".......................cc.......................",
		"......................cccC......................",
		".....................ccccCC.....................",
		"....................cccccCCC....................",
		"...................ccccccCCCC...................",
		"..................cccccccCCCCC..................",
		".................ccccccccCCCCCC.................",
		"..................CccccccCCCCk..................",
		"...............c...CcccccCCCk...C...............",
		"...............Cc...CccccCCk...Ck...............",
		".............ccccc...CcccCk...CCCCC.............",
		"............ccccccc...Ccck...CCCCCCC............",
		"...........ccccccccc...CC...CCCCCCCCC...........",
		"..........ccccccccccc......CCCCCCCCCCC..........",
		".........ccccccccccccc....CCCCCCCCCCCCC.........",
		"........cccccccccccccC....kCC.CCCCCCCCCC........",
		".......ccccccccCcc.cC......kCCCCCCCCCCCCC.......",
		"......c.ccccccc.cccC........kCCCCCCCCCCCCk......",
		".....Cccccccc.c.Cck..........CkCCCCCCCkCk.C.....",
		"......cCCcccccC..k.............CCCCC.k.k..CC....",
		"......C..ccccc.................kCCCCC......CC...",
		"..C......ccCCc..................kkkCk.....kCkk..",
		".c.......cc..C.....................C.......C..C.",
		".C.......Cc........................k.......k..C.",
		"..........c...................................C.",
		"..........C...................................k.",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................"]},
	# Option B: a stone temple under a hipped thatch roof, a gilt sun on the ridge and over the round-headed door, fire bowls either side (TEMPLE_LOOKS.B)
	"god_temple_b": {"pal": {"t": "d6b25e", "T": "ead08a", "u": "dfbf6d", "v": "c7a24f", "w": "b8913f", "x": "94742f", "X": "6e5422", "s": "a3a39c", "S": "b8b8b1", "m": "96968f", "n": "7f7f78", "N": "62625d", "K": "4e4f4a", "a": "b98b5e", "A": "c8a480", "b": "9c7650", "B": "8f673f", "o": "5e4128", "O": "3e2c1b", "p": "a87e54", "y": "ffd84a", "Y": "d9b64e", "z": "a8862e", "d": "3a2e26", "D": "2a201a", "f": "e2701c", "F": "ffd84a", "r": "c0302a"}, "rows": [
		"......................YyYY......................",
		"......................zYYz......................",
		".......................oz.......................",
		"..........XXXXXXXXXXXXXozXXXXXXXXXXXXX..........",
		".........XwwxwwwxwwwxwwwxwwwxwwwxwwwxX..........",
		".........XwwxwwwxwwwxwwwxwwwxwwwxwwwxX..........",
		"........XttwwttttttttttttttttttttttwvvX.........",
		"........XvvwvvvvvvvvvvvvvvvvvvvvvvvwwwX.........",
		"........XuuwuuuTuuuuuuuuuuTuuuuuuuuwvvX.........",
		".......XtttwttttttttttttttttttwttttwvvvX........",
		".......XtttwttwttttttttttttttttttttwvvvX........",
		".......XvvvwvvvvvvvvvvvvvvvvvvvvvvvwwwwX........",
		"......XuuuuwuuuuuTuuuuuuuuuuTuuuuuuwvvvvX.......",
		"......XttttwttttttttttttttttttttwtttwvvvX.......",
		"......XttttwttttwtttttttttttttttttttwvvvX.......",
		"......XvvvwvvvvvvvvvvvvvvvvvvvvvvvvvwwwwwX......",
		".....XuuTuwuuuuuuuuTuuuuuuuuuuTuuuuuwvvvvX......",
		".....XttttwtttttttttttttttttttttttwtwvvvvX......",
		".....XttttwtttttttwtttttttttttttttttwvvvvvX.....",
		"....XvvvvvwvvvvvvvvvvvvvvvvvvvvvvvvvwwwwwwX.....",
		"....XuuuuuwuuuuuuuuuuTuuuuuuuuuuTuuuwvvvvvX.....",
		"....XtttttwtttttttttttttttttttttttttwvvvvvvX....",
		"...XttttttwtttttttttwttttttttttttttttwvvvvvX....",
		"...XvvvvvvwvvvvvvvvvvvvvvvvvvvvvvvvvvwwwwwwX....",
		"...XuuuuuuwuTuuuuuuuuuuTuuuuuuuuuuTuuwvvvvvX....",
		"...XtwtttwtttttttttttttttttttttttttttwwvvvvvX...",
		"..XttttttwttttttttttttwttttttttttttttwvvvvvvX...",
		"..XvvvvvvwvvvvvvvvvvvvvvvvvvvvvvvvvvvwwwwwwwX...",
		"..XTuuuuuwuuuuTuuuuuuuuuuTuuuuuuuuuuTwvvvvvvvX..",
		".XtttttwtwtttttttttttttttttttttttttttwvvwvvvvX..",
		".XtttttttwttttttttttttttwtttttttttttttwvvvvvvX..",
		".XvvvvvvvwvvvvvvvvvvvvvvvvvvvvvvvvvvvvwwwwwwwwX.",
		"XuuuuTuuuwuuuuuuTuuuuuuuuuuTuuuuuuuuuuwvvvvvvvX.",
		"XwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwX",
		"XxxwxxwxxwxxwxxwxxwxxwxxYxxwxxwxxwxxwxxwxxwxxwxX",
		".KNNNNNNNNNNNNNNNNNNNYNYYNYNNNNNNNNNNNNNNNNNNNK.",
		".KnnnnnnnnnnnnnnnnnnnnYyYYnnnnnnnnnnnnnnnnnnnnK.",
		".KSSSSSSSSSSSSSSSSSnsYyyyYYnsSSSSSSSSSSSSSSnsSK.",
		".KSSSssssssddssssssnYYYYYzYYsssssssddssssssnsnK.",
		".KnnnnnnnnnfrnnnnnnnnnYYzznnnnnnnnnfrnnnnnnmmmK.",
		".KsSSSnsSSSfdsSSSSSSnYSYYSYSnsSSSSSfdsSSSSSmmmK.",
		".KSSSsnssssfdsssssssnSSSYSSnnssssssfdsssssssnnK.",
		".KSSSsnssssfdsssSSSSSSSooSSSSSSSsssfdssssssmnnK.",
		".KnnnnnnnnnfdnnnSnSSSooapooSSSnSnnnfdnnnnnnmmmK.",
		".KsssSSSSnsddSSSSSSSobpapbpoSSSSSnsddSSSSnsmmmK.",
		".KSSSssssnnnnnssSSSopbpoobpaoSSSsnnnnnsssnsssnK.",
		".KSSSnnnnnnnnnnnSSoapbpoobpapoSSnnnnnnnnnnnnnnK.",
		".KsSSSSSnFSSSSnsnSoapbpoobpapoSnSSSSSFnsSSSmmmK.",
		".KssssssfFfsssnsSSoapbpoobpapoSSssssfFfssssmmmK.",
		".KSSSssfFFFfssnsSSoOOOOooOOOOoSSsssfFFFfsssssnK.",
		".KSSSnnrfFfrnnnnSSoapbpoobpapoSSnnnrfFfrnnnnnnK.",
		".KsssoYYYYYYYYoSSSoapbpoobpYpoSSSoYYYYYYYYommmK.",
		".KssssoBBBBBBossSSoapbpoobpzpoSSssoBBBBBBosmmmK.",
		".KSSSn.oooooo.nnSSoapbpoobpapoSSnn.oooooo.nnnnK.",
		".KSSSSnKSmmmKsSSSSoapbpoobpapoSSSSSKSmmmKSSSnnK.",
		".KssssnKSmmmKsssSSoOOOOooOOOOoSSsssKSmmmKssmmmK.",
		".KssssnKSmmmKsssSSoapbpoobpapoSSsssKSmmmKssmmmK.",
		".KSSSnnKSmmmKnnnSSoapbpoobpapoSSnnnKSmmmKnnnnnK.",
		".KSSSSSKSmmmKSSSSSoapbpoobpapoSSSnsKSmmmKnsSSSK.",
		".KsssssKSmmmKsssSSoapbpoobpapoSSmnsKSmmmKnsmmmK.",
		"KssssssKSmmmKsssSSoapbpoobpapoSSsssKSmmmKssmmmsK",
		"KNmmmmmNmmmmmNKSSSSSSSSSSSSSSSSSSKmmmNmmmmmNmmmK",
		"KNmmmmmNmmmmmNKmmmmmmmmmmmmmmmmmmKmmmNmmmmmNmmmK",
		"KKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKK"]},
	# ...its snow in winter (TEMPLE_LOOKS.B's "winter")
	"god_temple_b_snow": {"pal": {"c": "f0f5ff", "C": "d8dee8", "k": "b8c0cc"}, "rows": [
		"................................................",
		"................................................",
		"................................................",
		"..........ccccccccccccc..ccccccccccccC..........",
		".........cccccccccccccccccccccccccccck..........",
		".........Cccccccccccccccccccccccccccck..........",
		"........cccccccccccccccccccccccccccccCC.........",
		"........CccccccccccccccccccccccccccccCk.........",
		"........CccccccccccccccccccccccccccccCk.........",
		".......ccccccccccccccccccccccccccccccCCC........",
		".......CcccccccccccccccccccccccccccccCCk........",
		".......CcccccccccccccccccccccccccccccCCk........",
		"......cccccccccccccccccccccccccccccccCCCC.......",
		"......CccccccccccccccccccccccccccccccCCCk.......",
		"......CccccccccccccccccccccccccccccccCCCk.......",
		"......CccccccccccccccccccccccccccccccCCCCC......",
		".....ccccccccccccccccccccccccccccccccCCCCk......",
		".....Cccccccccccccccccccc.cccccccccccCCCCk......",
		".....Ccccccccc.ccccccccccccccccccccccCCCCCC.....",
		"....ccccccccccccccccccccccccccccccccc.CCCCk.....",
		"....Cccccccccccccccccccccc.ccccccccccCCCCCk.....",
		"....Ccccccccccc.cccccccccccccccc.ccccCCCCCCC....",
		"...C.cccccccccCcccccc.cccCccccccccccCC.CCCCk....",
		"....cccccc.ccC.cccccccccc.c.cccccccc.kCCCCCk....",
		"....Ccccccccc..c.Cccccccc.CcCcccc.cC..CkkCCk....",
		".....CccccCCc..cC.CccCCcc..C.Cccccc...k..CCCC...",
		"......CCcc..C..C...cc..CC.....ccCcC......CCkC...",
		"........cC.........cC.........CC.c.......kC.....",
		"........C..........C.............C........C.....",
		"..........................................k.....",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................"]},
	# Option C: a ring of standing stones round a small round sanctum, coursed stone under a cone of thatch, a gilt sun on its point and over its door (TEMPLE_LOOKS.C)
	"god_temple_c": {"pal": {"t": "d6b25e", "T": "ead08a", "u": "dfbf6d", "v": "c7a24f", "w": "b8913f", "x": "94742f", "X": "6e5422", "s": "a3a39c", "S": "b8b8b1", "m": "96968f", "n": "7f7f78", "N": "62625d", "K": "4e4f4a", "a": "b98b5e", "A": "c8a480", "b": "9c7650", "B": "8f673f", "o": "5e4128", "O": "3e2c1b", "p": "a87e54", "y": "ffd84a", "Y": "d9b64e", "z": "a8862e", "d": "3a2e26", "D": "2a201a", "g": "4f7d36", "G": "79b041", "e": "8a6a48", "E": "a08a62", "q": "7d6b4d"}, "rows": [
		".......................yYY......................",
		".......................YYz......................",
		"........................o.......................",
		"........................o.......................",
		"........................o.......................",
		"........................o.......................",
		".......................XX.......................",
		".......................XX.......................",
		"......................XvwX......................",
		"......................XuuX......................",
		".....................XtttvX.....................",
		".....................XwttvX.....................",
		".....................XvvvwX.....................",
		"....................XuuuuttX....................",
		"....................XttttvvX....................",
		"...................XttttwtvvX...................",
		"...................XvvvvvvwwX...................",
		"..................XuuuuuuutttX..................",
		"..................XtwtttttvvvX..................",
		"..................XtttttttwvvX..................",
		".................XvvvvvvvvwwwwX.................",
		".................XuuuuuuuuttttX.................",
		"................XtttttwttttvvvvX................",
		"................XwtttttttttvwvvX.KK.............",
		"..............KXvvvvvvvvvvvwwwwwXSnK............",
		".............KSXuuuuuuuuuuutttttXSnK............",
		".............KXtttttttttwttvvvvvvXnnK...........",
		"............KSXttttwtttttttvvvwvvXnnK...........",
		"............KSXvvvvvvvvvvvvvwwwwwXmnK...........",
		"............KXuuuuuuuuuuuuuuttttttXnK...........",
		"...........KSxtwttttttttttwtvvvvvvxnK...........",
		"...........KSsxxxxxxxxxxxxxxxxxxxxgnK...........",
		"...........KSsGgKKNNNNNNNNNNNNKKSsnnK...........",
		"...........KSsnnKKnnnnYyYYnnNNKKSsnnK.......K...",
		"....K......KSsnnKKSSSYyyyYYSssKKSsnnK......KSK..",
		"...KSK....EKSsnnKKssYYYYYzYYmmKKSsnnKe....KSnnK.",
		"..KSnnK.EEEKSsnnKKnsssYYzzssNmKKSsnnKEEE.KSssnnK",
		".KSssnnKEEENNNNNNKnnnYnYYnYnNNKNNNNNNEeEEKSssnnK",
		".KSssnnKEEEEEEEEEKnSSSSnYSSSNsKEeEEEEEEEEKSsmnnK",
		".KGmsnnKEEEEEeEEEKnssssnssssNmKEEEEEEEKeEKSssnnK",
		".KSGgnnKEEEEEEEEEKssnsoooossmmKEEeEEEKSKEKSGgnnK",
		"KSssnnKSKEEEEEeEEKnnnoooooonNNKEEEEEKSnnKKSsGgnK",
		"KSssnKSnnKEEEEEEEKSSnooooooSssKEEEeKSssnnKSssnnK",
		"KSssKSssnnKEEEEeEKssnoooooosmmKEEEEKSssnnKSssnnK",
		"KSssKSssnnKEEEEEEKsssoooooonmmKEEEEKSssnGgSssnnK",
		"KSssKSssmnKEEEEEeKnnnoooooonNNKEEEEKSssmnKSssnnK",
		"KSssKSssnnKEEEEEEKSSSoooooonssKEEEEKSssnnKSssnnK",
		"KSssKSssnnKEEEEEEKsssoooooonmmKEEEEEKSGgnnKssnnK",
		"NNNNNKSsGgnKEEEEEKsnsooooYosmNKEEEEEKSssnnKNNNNN",
		"..EEEKSssnnKEEEEEKnnnoooooonNNKeEEEEKSssnnKEeE..",
		"...EEKSGgnnKeEEEEKSnSooooooSsNKEEEEEKSssnnKEE...",
		"...EEKSssnnKEEEEEKsnsoooooosmNKEeEEEKSssnnKEE...",
		"....EKSssnnKEeEEEKsssoooooosmmKEEEEEKSssnnKE....",
		"....EKSssnnKEEEEEKnnnoooooonNNKEEeEEKSssnnKE....",
		".....KSssnnKEEeEEEKKKKKKKKKKKKEEEEEEKSssnnK.....",
		".....KSssnnKEEEEEEEESSSSSSSSEEEEEEeEKSssnnK.....",
		".....NNNNNNNEEEeEEEEmmmmmmmmeEEEEEEENNNNNNN.....",
		"........EeEEEEEEEEEEEEeEEEEEEEEEEEEeEEEE........",
		"..........EEEEEEeEEEEEEEEEEEEeEEEEEEEE..........",
		"............EEEEEEEEEEEeEEEEEEEEEEEE............",
		"..............EEEeEEEEEEEEEEEEeEEE..............",
		"..................EEEEEEeEEEEE..................",
		"................................................",
		"................................................"]},
	# ...its snow in winter (TEMPLE_LOOKS.C's "winter")
	"god_temple_c_snow": {"pal": {"c": "f0f5ff", "C": "d8dee8", "k": "b8c0cc"}, "rows": [
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		".......................cc.......................",
		".......................CC.......................",
		"......................cccc......................",
		"......................CccC......................",
		".....................cccccc.....................",
		".....................CccccC.....................",
		".....................CccccC.....................",
		"....................cccccccC....................",
		"....................Ccccccck....................",
		"...................ccccccccCC...................",
		"...................CcccccccCk...................",
		"..................ccc.cccccCCC..................",
		"..................CcccccCcc.Ck..................",
		"..................CccccC.ccCCk..................",
		".................ccccc...CckCCC.................",
		".................CcccCC...C.kCk.................",
		".................Cccc........CC.................",
		"..................cCC........Ck.................",
		"..................C.............................",
		".............................C..................",
		".............................k..................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................"]},
	# ---- end shrine_art ----
	# ---- 1.3 (smelter_frame): the smelter, the designer's pick of three (C), drawn by scripts/smelter130_rows.py ----
	# Option C: a bloomery, a round stone stack rising through a timber shed's shingled roof, its front planked, the mouth at the stack's foot (STRUCTURES.smelter)
	"smelter_c": {"pal": {"D": "5e4630", "K": "3a3430", "L": "a87e54", "M": "7a5a3c", "S": "6a4e34", "l": "2a2624", "o": "a1a3a3", "p": "949797", "r": "4a2a1e", "s": "b6b8b8", "t": "7d7f7f", "u": "606262", "v": "b8b8b1", "w": "7f7f78", "x": "62625d"}, "rows": [
		"...........uuuuuuuuuu...........",
		"...........ullllllllu...........",
		"...........ssssssssss...........",
		"............usoooopu............",
		"............utpppppu............",
		"............usoooopu............",
		"............usopoopu............",
		"............usoooopu............",
		"............utpppppu............",
		"............usoooopu............",
		"............usoopopu............",
		"............usoooopu............",
		"...........utpppppppu...........",
		"...........usoooooopu...........",
		"...........uspoopoopu...........",
		"...........usoooooopu...........",
		"MKKKKKKKKKKutpppppppuKKKKKKKKKKM",
		"KLLLLLLLLLLusoooooopuLLLLLLLLLLK",
		"KMMMMSMMMMSusopoopopuMMMMSMMMMSK",
		"KLLLLLLLLLLusoooooopuLLLLLLLLLLK",
		"KMMSMMMMSMMutpppppppuMMSMMMMSMMK",
		"KLLLLLLLLLLusoooooopuLLLLLLLLLLK",
		"KSMMMMSMMMMusoopooppuSMMMMSMMMMK",
		"KLLLLLLLLLLusoooooopuLLLLLLLLLLK",
		"KMMMSMMMMSutpppppppppuMMSMMMMSMK",
		"KLLLLLLLLLusoooooooopuLLLLLLLLLK",
		"KMSMMMMSMMuspoopoopopuSMMMMSMMMK",
		"KLLLLLLLLLusoooooooopuLLLLLLLLLK",
		"KMMMMSMMMDDDDDDDDDDDDDDMMSMMMMSK",
		"LLLLLLLLLLusoooooooopuLLLLLLLLLL",
		"MKMMMMMMMMusopoopooppuMMMMMMMMKM",
		"DDDDDDDDDDusoooooooopuDDDDDDDDDD",
		"KLDKKKKKKKutpppppppppuKKKKKKKLDK",
		"KLDDDDDDDDusoooooooopuDDDDDDDLDK",
		"KLDSMMSMMSusoopoopoopuMMSMMSMLDK",
		"KLDSMMSMMSusoxxxxxxopuMMSMMSMLDK",
		"KLDSMMSMMSuxxllllllxxuMMSMMSMLDK",
		"KLDSMMSMMSxllllllllllxMMSMMSMLDK",
		"KLDSMMSMMSxlrrrrrrrrlxMMSMMSMLDK",
		"KLDSMMSMMSxllllllllllxMMSMMSMLDK",
		"KLDSMMSMMSxllllllllllxMMSMMSMLDK",
		"KLDSMMSMMSxllllllllllxMMSMMSMLDK",
		"KLDSMMSMMSxllllllllllxMMSMMSMLDK",
		"KLDvvvvvvvvvvvvvvvvvvvvvvvvvvLDK",
		"KLDwwwwwwwwwwwwwwwwwwwwwwwwwwLDK",
		"wwwwwwwwwwwwwwwwwwwwwwwwwwwwwwww",
		"wwwwwwwwwwwwwwwwwwwwwwwwwwwwwwww",
		"xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx",
	]},
	# ---- end smelter_frame ----
	# 0.54 (systems/saplings.gd): a young tree: a thin staked trunk and a small round crown, lit
	# from the top left, on a ring of turned earth (smaller than the woods' trees about it).
	"young_tree": {"pal": {"g": "2f4a22", "G": "4f7d36", "L": "7aa84e", "d": "3d6229", "t": "7a5532", "T": "4a321c",
			"s": "b98b5e", "e": "6b5238", "E": "8a6a48"}, "rows": [
		"................",
		".......gg.......",
		".....ggGGgg.....",
		"....gGLGGGGg....",
		"...gGLLGGGGdg...",
		"...gGLGGGGGdg...",
		"...gGGGGGGddg...",
		"....gGGGGddg....",
		".....gddddg.....",
		"......gtTg......",
		".......tT.s.....",
		".......tT.s.....",
		".......tT.s.....",
		"....eEEtTEsEe...",
		"...eEEEEEEEEEe..",
		"................"]},
	# 1.5 (fruit_trees): a grown fruit tree: a broad, low crown on a short trunk, rounder and paler than the
	# woods' trees, standing on grass; "f" is where its fruit hangs. And the same tree bare in winter.
	# `_fruit_tree` colours them by the season and the fruit (FRUIT_LOOKS).
	"fruit_tree": {"pal": {}, "rows": [
		"................",
		".....gggggg.....",
		"...ggGGGGGGgg...",
		"..gGLLGGfGGGdg..",
		".gGLLLGGGGGGGdg.",
		".gGLfLGGGGGfGdg.",
		"gGGLGGGGfGGGGddg",
		"gGGGGGGGGGGGGddg",
		"gGfGGGfGGGGfGddg",
		"gGGGGGGGGGGGdddg",
		".gdGGGGGfGGdddg.",
		"..gdfGGGGGdddg..",
		"...gggdddgggg...",
		"......tTTk......",
		"......tTTk......",
		"....kktTTTkk...."]},
	"fruit_tree_bare": {"pal": {}, "rows": [
		"................",
		"......t...t.....",
		"...t..t..t..t...",
		"....t.tt.t.t....",
		"..t.tt.t.tt..t..",
		"...t.tt.tt..t...",
		".tt.t.ttt.ttt.t.",
		"...ttt.tT.t..t..",
		"..t..tttTtt.tt..",
		".tt.t..tTT.tt...",
		"...ttt.tTtTt.tt.",
		".....tttTTt.t...",
		".......tTTt.....",
		"......tTTk......",
		"......tTTk......",
		"....kktTTTkk...."]},
	# 1.5: a young fruit tree: a whip tied to a stake, a few leaves, on turned earth; the plum's darker.
	"young_apple_tree": {"pal": {"g": "3a6b45", "G": "5f9e64", "t": "7a5532", "s": "b98b5e", "e": "6b5238", "E": "8a6a48", "f": "f2b8c8"}, "rows": [
		"................",
		"................",
		"........g.......",
		".......gGg......",
		"......gGGG.g....",
		".....gG.tGgG....",
		"......g.tG.s....",
		"....gGG.t..s....",
		".....gGtt.gs....",
		".......tGGGs....",
		"........tG.s....",
		"........t..s....",
		"........ttts....",
		"....eEEEtEEsEe..",
		"...eEEEEEEEEEEe.",
		"................"]},
	"young_plum_tree": {"pal": {"g": "3b4a3e", "G": "5b7a5c", "t": "4f3a34", "s": "b98b5e", "e": "6b5238", "E": "8a6a48"}, "rows": [
		"................",
		"................",
		".......g........",
		"......gGg.g.....",
		".......GtGG.....",
		".....g.tt..s....",
		"....gGGtG..s....",
		"......Gt.g.s....",
		".......tGG.s....",
		".....gGt..gs....",
		"......gt.G.s....",
		".......tG..s....",
		".......tttts....",
		"....eEEtEEEsEe..",
		"...eEEEEEEEEEEe.",
		"................"]},
	# 0.54: a young berry bush: a low clump of leafy canes, a few berries, on turned earth.
	"young_bush": {"pal": {"g": "2f4a22", "G": "4f7d36", "L": "7aa84e", "d": "3d6229", "r": "b03048", "R": "e05a6a",
			"e": "6b5238", "E": "8a6a48"}, "rows": [
		"................",
		"................",
		"................",
		"................",
		"......g...g.....",
		".....gLg.gGg....",
		"....gGLGgGLGg...",
		"...gGLGGGGGGdg..",
		"..gGLGGRGGGGdg..",
		"..gGGrGGGGRGdg..",
		"..gGGGGGGGrddg..",
		"...gdGGRGGddg...",
		"....gggggggg....",
		"...eEEEEEEEEe...",
		"..eEEEEEEEEEEe..",
		"................"]},
	# 0.52: a pell: a straw-stuffed sack bound with rope on a post, arms on a crossbar.
	"pell": {"pal": {"o": "5e4128", "w": "b98b5e", "W": "8f673f", "y": "d9b64e", "Y": "b08a30", "r": "7a5a2a", "k": "00000059"}, "rows": [
		".....oooo.....",
		"....oyyyYo....",
		"....oyyYYo....",
		".....oYYo.....",
		"oooooowWoooooo",
		"owwwwwwWwwwwWo",
		"ooooyyyyYYoooo",
		"...oyyyyYYo...",
		"...orrrrrro...",
		"...oyyyyYYo...",
		"...oyyyyYYo...",
		"...oyyyyYYo...",
		"...orrrrrro...",
		"...oyyyyYYo...",
		"....oooooo....",
		".....owWo.....",
		".....owWo.....",
		".....owWo.....",
		".....owWo.....",
		".....owWo.....",
		"...kkowWokk...",
		"..kkkkkkkkkk.."]},
	# 0.52: a rack of wooden practice swords and staves.
	"practice_rack": {"pal": {"o": "5e4128", "w": "b98b5e", "W": "8f673f", "p": "e0c89a"}, "rows": [
		".o...o...o..",
		"opo.opo.opo.",
		"opo.opo.opo.",
		"oooooooooooo",
		"owwwwwwwwwWo",
		"oooooooooooo",
		"opo.opo.opo.",
		"opo.opo.opo.",
		"opo.opo.opo.",
		"ooo.ooo.ooo.",
		"oWo......oWo",
		"ooo......ooo"]},
	# 0.52: the archery butts: a turf bank, two straw targets ringed white, blue and red, on stakes.
	"butts": {"pal": {"o": "3a2e1e", "g": "4f7d36", "G": "6a9a48", "e": "6b5238", "E": "8a6a48", "W": "8f673f",
			"y": "d9b64e", "Y": "b08a30", "w": "f1e6cf", "b": "3e5f8a", "r": "b5533c"}, "rows": [
		"......oooooo........oooooo......",
		".....oyyyyyYo......oyyyyyYo.....",
		"....oyywwwwyYo....oyywwwwyYo....",
		"...oyywbbbbwyYo..oyywbbbbwyYo...",
		"...oywbbrrbbwYooooywbbrrbbwYo...",
		"..ooywbrrrrbwYoGGoywbrrrrbwYoo..",
		".oGoywbrrrrbwYoGGoywbrrrrbwYoGo.",
		"oggoywbbrrbbwYoggoywbbrrbbwYogGo",
		"oggoyywbbbbwyYoggoyywbbbbwyYoggo",
		"ogggoyywwwwyYogGggoyywwwwyYogggo",
		"ogGggoyyyyyYoGgggggoyyyyyYoggggo",
		"ogggggooooooggggggggoooooogggggo",
		"oEEEEEEEoWoEEEEEEEEEEEoWoEEEEEEo",
		"oEEEEEEEoWoEEEEEEEEEEEoWoEEEEEEo",
		"oeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeo",
		"oooooooooooooooooooooooooooooooo"]},
	# The healer's sign: a green cross on a pale board (green, not red: red is the teeth).
	"cross_sign": {"pal": {"o": "8f673f", "w": "f1e6cf", "g": "3e7d2e", "G": "5fa04a"}, "rows": [
		"oooooooooo",
		"owwwwwwwwo",
		"owwwGgwwwo",
		"owwwGgwwwo",
		"owGGGgggwo",
		"owgggggggo",
		"owwwGgwwwo",
		"owwwggwwwo",
		"owwwwwwwwo",
		"oooooooooo"]},
	# A trough of herbs: leaves, a sprig of lavender and one of yarrow.
	"herbs": {"pal": {"o": "8f673f", "b": "b98b5e", "g": "3e7d2e", "G": "6fae4a", "v": "a98bd0", "y": "f1e6cf"}, "rows": [
		"...v.....y..",
		"..vGv.G.yGy.",
		".gGgGgGgGgG.",
		"gGgGgGgGgGgg",
		"oooooooooooo",
		"obbbbbbbbbbo",
		"oooooooooooo"]},
	# 0.58, the armoury's parts: its door, oak boards under iron bands and studs.
	"armoury_door": {"pal": {"k": "3a3430", "o": "5e4630", "w": "7a5a3c", "W": "6a4e34", "i": "4a4e52", "I": "8a9096"}, "rows": [
		"kkkkkkkkkk",
		"kowwWwwWok",
		"kiIiiIiiik",
		"kowwWwwWok",
		"kowwWwwWok",
		"kowwWIwWok",
		"kiIiiIiiik",
		"kowwWwwWok",
		"kowwWwwWok",
		"kiIiiIiiik",
		"kowwWwwWok",
		"kowwWwwWok",
		"kkkkkkkkkk"]},
	# A round shield on a peg: a painted face, an iron boss and rim.
	"shield_hung": {"pal": {"k": "3a3430", "r": "a83a2a", "R": "c85a3a", "y": "d8b04a", "i": "6a7076", "I": "aab0b6"}, "rows": [
		"..kkkkk..",
		".kRRrrrk.",
		"kRRyrrrrk",
		"kRryIirrk",
		"kryIIIyrk",
		"krriIiyrk",
		"krrrryrrk",
		".krrrrrk.",
		"..kkkkk.."]},
	# 0.97: the mint's sign, a silver coin with a stamped mark, hung from an iron bracket.
	"coin_sign": {"pal": {"k": "2e3236", "i": "4a4e52", "s": "aab4bc", "S": "d8e0e6", "w": "ffffff", "d": "6c7680"}, "rows": [
		"iiiiiii..",
		"...k.....",
		"..kkkkk..",
		".kSSsssk.",
		"kSSwssssk",
		"kSsdddssk",
		"ksdSwSdsk",
		"kssdddsdk",
		".kssssdk.",
		"..kkkkk.."]},
	# 0.97: silver ingots stacked by the mint's wall, three over two.
	"ingot_stack": {"pal": {"k": "2e3236", "s": "aab4bc", "S": "d8e0e6", "d": "6c7680"}, "rows": [
		"..kkkkk.",
		".kSSSsdk",
		"kkkkkkkk",
		"kSSsdSsk",
		"kssddssk",
		"kkkkkkkk"]},
	# Spears stood in a rack: shafts, iron heads above, a rail.
	"spear_rack": {"pal": {"s": "c2c8ce", "S": "8a9096", "a": "a87e54", "o": "6a4e34"}, "rows": [
		".s..s..s",
		"sSssSssS",
		".a..a..a",
		".a..a..a",
		".a..a..a",
		".a..a..a",
		"oooooooo",
		".a..a..a",
		".a..a..a",
		".a..a..a",
		".a..a..a",
		".a..a..a",
		"oooooooo"]},
	# Tools on a workshop's back wall: a hammer, a saw, an axe.
	"tools": {"pal": {"o": "8f673f", "a": "a87e54", "l": "5d5d5d", "s": "c2c2c2", "S": "909090"}, "rows": [
		"lll....a.....a..",
		"lsl...sss...lla.",
		".a....sSs...lsa.",
		".a....sSs...lla.",
		".a....sSs.....a.",
		".a....sSs.....a.",
		".o.....s......o."]},
	# A watchtower's lookout: the open band under its roof.
	"lookout": {"pal": {"k": "4a3a2c", "K": "5f4a36", "o": "8f673f", "p": "d29d6c"}, "rows": [
		"oooooooooooooooooooooooo",
		"okkkkkkopokkkkkkopokkkko",
		"oKkkkkkopoKkkkkkopoKkkko",
		"oKKKKKKopoKKKKKKopoKKKKo",
		"oooooooooooooooooooooooo"]},
	# 0.72: the stone watchtower's lookout: openings between stone piers.
	"lookout_stone": {"pal": {"k": "2a2624", "K": "3e3834", "o": "62625d", "p": "a3a39c"}, "rows": [
		"oooooooooooooooooooooooo",
		"okkkkkkopokkkkkkopokkkko",
		"oKkkkkkopoKkkkkkopoKkkko",
		"oKKKKKKopoKKKKKKopoKKKKo",
		"oooooooooooooooooooooooo"]},
	# 0.72: its shaft: coursed grey stone, lit from the left, two arrow slits and one above, an
	# iron-banded door at its foot on a wider plinth.
	"tower_stone": {"pal": {"k": "3e3c38", "s": "b8b8b1", "S": "a3a39c", "d": "7f7f78", "D": "62625d", "x": "1e1c1a",
			"w": "6a4e34", "W": "7a5a3c", "i": "4a4e52", "I": "8a9096"}, "rows": [
		"...ksssssdsssssdsSSSSdSSSDDDk...",
		"...ksssssdsssssdsSSSSdSSSDDDk...",
		"...ksssssdsssssdsSSSSdSSSDDDk...",
		"...kddddddddddddddddddddddddk...",
		"...kssdsssssdssxxSdSSSSSdDDDk...",
		"...kssdsssssdssxxSdSSSSSdDDDk...",
		"...kssdsssssdssxxSdSSSSSdDDDk...",
		"...kdddddddddddxxdddddddddddk...",
		"...ksssssdsssssxxSSSSdSSSDDDk...",
		"...ksssssdsssssxxSSSSdSSSDDDk...",
		"...ksssssdsssssSSSSSSdSSSDDDk...",
		"...kddddddddddddddddddddddddk...",
		"...kssdsssssdssssSdSSSSSdDDDk...",
		"...kssdsssssdssssSdSSSSSdDDDk...",
		"...kssdsdsssdssssSdSSSSddDDDk...",
		"...kddddxddddddddddddddxddddk...",
		"...kssssxdsssssdsSSSSdSxSDDDk...",
		"...kssssxdsssssdsSSSSdSxSDDDk...",
		"...kssssxdsssssdsSSSSdSxSDDDk...",
		"...kddddxddddddddddddddxddddk...",
		"...kssdsxsssdssssSdSSSSxdDDDk...",
		"...kssdsSsssdssssSdSSSSSdDDDk...",
		"...kssdsssssdssssSdSSSSSdDDDk...",
		"...kddddddddddddddddddddddddk...",
		"...ksssssdsssssdsSSSSdSSSDDDk...",
		"...ksssssdsssssdsSSSSdSSSDDDk...",
		"...ksssssdsskkkkkkkkdSSSSDDDk...",
		"...kdddddddkkwwWwwWkkdddddddk...",
		"...kssdsssskWwwWwwWwkSSSdDDDk...",
		"...kssdsssskWwwWwwWwkSSSdDDDk...",
		"...kssdsssskiiiiiiiikSSSdDDDk...",
		"...kdddddddkWwwWwwWwkdddddddk...",
		"...ksssssdskWwwWwwIwkdSSSDDDk...",
		"...ksssssdskWwwWwwWwkdSSSDDDk...",
		".kdddddddddkiiiiiiiikdddddddddk.",
		".kssssdsssskWwwWwwWwkSSSdSSDDDk.",
		".kssdsssssdkWwwWwwWwkSdSSSSDDDk.",
		".kkkkkkkkkkkkkkkkkkkkkkkkkkkkkk."]},
	# Its legs: four posts (two seen), braces, the ladder, the platform's edge at the top.
	"tower_legs": {"pal": {"o": "8d6640", "p": "d29d6c", "P": "b98b5e", "a": "a87e54", "w": "c8a480", "W": "b98b5e"}, "rows": [
		"oooooooooooooooooooooooooooooooo",
		"owwwwwwwwwwwwwwwwwwwwwwwwwwwwwwo",
		"oWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWo",
		"oooooooooooooooooooooooooooooooo",
		"..opPoa.....oa....ao.....aopPo..",
		"..opPo.a....oa....ao....a.opPo..",
		"..opPo..a...oawwwwao...a..opPo..",
		"..opPo...a..oaooooao..a...opPo..",
		"..opPo....a.oa....ao.a....opPo..",
		"..opPo.....aoa....aoa.....opPo..",
		"..opPo......oawwwwao......opPo..",
		"..opPo......oaooooao......opPo..",
		"..opPo......oa....ao......opPo..",
		"..opPo......oa....ao......opPo..",
		"..opPo......oawwwwao......opPo..",
		"..opPo......oaooooao......opPo..",
		"..opPo......oa....ao......opPo..",
		"..opPo......oa....ao......opPo..",
		"..opPo......oawwwwao......opPo..",
		"..opPo......oaooooao......opPo..",
		"..opPo......oa....ao......opPo..",
		"..opPo......oa....ao......opPo..",
		"..opPo......oawwwwao......opPo..",
		"..opPo......oaooooao......opPo..",
		"..opPo......oa....ao......opPo..",
		"..opPo......oa....ao......opPo..",
		"..opPo......oawwwwao......opPo..",
		"..opPo......oaooooao......opPo..",
		"..opPo......oa....ao......opPo..",
		"..opPo......oa....ao......opPo..",
		"..opPo......oawwwwao......opPo..",
		"..opPo......oaooooao......opPo..",
		"..opPo......oa....ao......opPo..",
		"..opPo......oa....ao......opPo..",
		"..opPo......oawwwwao......opPo..",
		"..opPo......oaooooao......opPo..",
		"..opPo......oa....ao......opPo..",
		"..oooo......oa....ao......oooo.."]},
	# ---- 0.84 (art): the forge options and the glow lamp (FORGE_LOOKS, STRUCTURES.glow_lantern) ----
	# 0.84 (art), forge option A: a stone smithy under slate, its chimney stack rising behind, the hearth's arched mouth in the front wall, a plank door (FORGE_LOOKS.A)
	"forge_a_smithy": {"pal": {"o": "4e4f4a", "L": "c9c9c2", "s": "b0b0a8", "S": "9a9a92", "d": "84847c", "j": "6c6c66", "r": "48525c", "R": "6e7a86", "t": "7d8893", "T": "8d98a3", "q": "5f6a75", "k": "2a2624", "K": "3e3834", "w": "8f673f", "W": "b98b5e", "v": "a87e54", "i": "4a4a52"}, "rows": [
		"...................oookkkkooo...",
		"...................dddddddddd...",
		"....................ojjjjjjo....",
		"....................ojLssjSo....",
		"....................ojLssjSo....",
		"....................ojjjjjjo....",
		".rrrrrrrrrrrrrrrrrrroLLjsSSorrr.",
		".rqqqqqqqqqqqqqqqqqqoLLjsSSoqqr.",
		".rqqqqqqqqqqqqqqqqqqojjjjjjoqqr.",
		".rTTTTTTTTTTTTTTTTTTojLssjSoTTr.",
		".rttttttttttttttttttojLssjSottr.",
		".rRRRRqRRRRRqRRRRRqRojjjjjjoRRr.",
		".rqqqqqqqqqqqqqqqqqqjjjjjjjjqqr.",
		".rttttttttttttttttttttttttttttr.",
		".rRqRRRRRqRRRRRqRRRRRqRRRRRqRRr.",
		".rqqqqqqqqqqqqqqqqqqqqqqqqqqqqr.",
		".rttttttttttttttttttttttttttttr.",
		".rRRRRqRRRRRqRRRRRqRRRRRqRRRRRr.",
		".rqqqqqqqqqqqqqqqqqqqqqqqqqqqqr.",
		".rttttttttttttttttttttttttttttr.",
		".rRqRRRRRqRRRRRqRRRRRqRRRRRqRRr.",
		".rqqqqqqqqqqqqqqqqqqqqqqqqqqqqr.",
		".rttttttttttttttttttttttttttttr.",
		".rRRRRqRRRRRqRRRRRqRRRRRqRRRRRr.",
		".rqqqqqqqqqqqqqqqqqqqqqqqqqqqqr.",
		".rttttttttttttttttttttttttttttr.",
		".rRqRRRRRqRRRRRqRRRRRqRRRRRqRRr.",
		"rrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrr",
		"okkkkkkkkkkkkkkkkkkkkkkkkkkkkkko",
		"osLsLLjsLssLjLsLssjLLLsSjSSSSSjo",
		"osSsSSjSSSssjsSsSSjSssSSjSSSSSjo",
		"ojjjjjLLLLLLLLLLjjjjjjjjjjjjjjjo",
		"ossjsLkkkkkkkkkkLssLLjLSSSSjSSSo",
		"oSsjLkkkkkkkkkkkkLSsSwwwwwwwSSSo",
		"ojjLkkkkkkkkkkkkkkdjjwvWvWvwjjjo",
		"osLLkkkkkkkkkkkkkkdsswvWvWvwSSjo",
		"osSLkkkkkkkkkkkkkkdsswiiiiiwSSjo",
		"ojjLkkkkkkkkkkkkkkdjjwvWvWvwjjjo",
		"ossLkkkkkkkkkkkkkkdsswvWvWiwSSSo",
		"ossLkkkkkkkkkkkkkkdSSwvWvWvwSSSo",
		"ojjLkkkkkkkkkkkkkkdjjwvWvWvwjjjo",
		"oLsLkkkkkkkkkkkkkkdLswiiiiiwSSjo",
		"oSsLkkkkkkkkkkkkkkdSSwvWvWvwSSjo",
		"ojjLKKKKKKKKKKKKKKdjjwvWvWvwjjjo",
		"oddddddddddddddddddddddddddddddo",
		"oooooooooooooooooooooooooooooooo",
		"................................",
		"................................"]},
	# ...the light of its fire inside the arch
	"forge_a_glow": {"pal": {"a": "e2701c99", "b": "c0302a66", "c": "8a2a1a40"}, "rows": [
		"..............",
		".....cccc.....",
		"...cccccccc...",
		"..ccccbbcccc..",
		".cccbbbbbbccc.",
		".ccbbbbbbbbcc.",
		"ccbbbaaaabbbcc",
		"ccbbaaaaaabbcc",
		"cbbbaaaaaabbbc",
		"cbbaaaaaaaabbc",
		"cbbaaaaaaaabbc"]},
	# Option B: an open-sided smithy: a shingled roof on posts, a stone chimney up through it (FORGE_LOOKS.B)
	"forge_b_roof": {"pal": {"r": "8d6640", "R": "c58f5c", "t": "d29d6c", "T": "e0ab79", "q": "b88453", "u": "bd8958", "o": "5e4128", "w": "a87e54", "l": "5b5d58", "L": "d2d4ce", "S": "a6a8a2", "j": "72746e", "k": "2a2624"}, "rows": [
		".....llkkkkll...................",
		"......lLSjSl....................",
		"......ljjjjl....................",
		"......ljSSSl....................",
		"rrrrrrljSSSlrrrrrrrrrrrrrrrrrrrr",
		"rqqqqqljjjjlqqqqqqqqqqqqqqqqqqqr",
		"rqqqqqlLSjSlqqqqqqqqqqqqqqqqqqqr",
		"rTTTTTlLSjSlTTTTTTTTTTTTTTTTTTTr",
		"rtttttljjjjltttttttttttttttttttr",
		"rRRRuRljSSSluRRRuRRRuRRRuRRRuRRr",
		"rqqqqqljSSSlqqqqqqqqqqqqqqqqqqqr",
		"rttttttttttttttttttttttttttttttr",
		"rRuRRRuRRRuRRRuRRRuRRRuRRRuRRRur",
		"rqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqr",
		"rttttttttttttttttttttttttttttttr",
		"rRRRuRRRuRRRuRRRuRRRuRRRuRRRuRRr",
		"rqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqr",
		"rrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrr",
		"oooooooooooooooooooooooooooooooo",
		".wwwwwwwwwwwwwwwwwwwwwwwwwwwwww.",
		"oooooooooooooooooooooooooooooooo"]},
	# ...its low stone hearth at the back, the fire's mouth in it
	"forge_b_hearth": {"pal": {"l": "5b5d58", "L": "d2d4ce", "s": "c0c2bc", "S": "a6a8a2", "d": "888a84", "j": "72746e", "k": "2a2624"}, "rows": [
		"llllllllllllll",
		"lLLLLLLLLLLLLl",
		"lssssssssssssl",
		"lSSSjSSSSjSddl",
		"lSSSjSSSSjSddl",
		"ljjjjjjjjjjjjl",
		"lSjSSSSjSSSdjl",
		"lSjkkkkkkkkdjl",
		"ljkkkkkkkkkkjl",
		"lSkkkkkkkkkkdl",
		"lSkkkkkkkkkkdl",
		"ljkkkkkkkkkkjl",
		"lSkkkkkkkkkkjl",
		"lSkkkkkkkkkkjl",
		"llllllllllllll"]},
	# ...the roof's shade on the floor under it
	"forge_b_shade": {"pal": {"k": "0000004d", "K": "00000026"}, "rows": [
		".kkkkkkkkkkkkkkkkkkkkkkkkkkkkkk.",
		".kkkkkkkkkkkkkkkkkkkkkkkkkkkkkk.",
		".kkkkkkkkkkkkkkkkkkkkkkkkkkkkkk.",
		".kkkkkkkkkkkkkkkkkkkkkkkkkkkkkk.",
		".kkkkkkkkkkkkkkkkkkkkkkkkkkkkkk.",
		".KKKKKKKKKKKKKKKKKKKKKKKKKKKKKK.",
		".KKKKKKKKKKKKKKKKKKKKKKKKKKKKKK.",
		".KKKKKKKKKKKKKKKKKKKKKKKKKKKKKK."]},
	# ...a corner post
	"forge_b_post": {"pal": {"o": "5e4128", "p": "c8a480", "P": "a87e54"}, "rows": [
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"opPo",
		"oooo"]},
	# Option C: a squat round furnace, daub laid in rings over a stone foot, a short flue on its crown, its mouth at the front (FORGE_LOOKS.C)
	"forge_c_furnace": {"pal": {"o": "5a3220", "L": "e0a878", "c": "c98a5a", "C": "b0734a", "d": "8e5636", "D": "6e3e26", "b": "d89a68", "k": "2a1a14", "s": "b0b0a8", "S": "8a8a82", "j": "66665f"}, "rows": [
		"........ooooo........",
		".......oDkkkDo.......",
		".......obbCddo.......",
		".......obbCddo.......",
		".......obbCddo.......",
		".......obbCddo.......",
		".......obbCddo.......",
		".......obbCddo.......",
		"......oLbbCddCo......",
		".....oLLLbbbccCo.....",
		"....oLLLLbbbccCCo....",
		"...obbbdccccdCCddo...",
		"...oLLLdbbbbdccCCo...",
		"..oLLLLbbbbbcccCCCo..",
		"..oLLLbbbbbccccCCCo..",
		"..oLLbbbbbbcccCCCCo..",
		".obbccccccddCCdddddo.",
		".oLbbbbbssssscCCCCCo.",
		".obbbbbskkkkksdCCCCo.",
		".obbbbskkkkkkksCCCCo.",
		"obbbbSkkkkkkkkkSCCddo",
		"occccSkkkkkkkkkSddDDo",
		"obbbbSkkkkkkkkkSCCddo",
		"obbbbSkkkkkkkkkSCdddo",
		"obbbbSkkkkkkkkkSddddo",
		"sssssSkkkkkkkkkSsssss",
		"sjsssSkkkkkkkkkSSjSSS",
		"sssjsssjsssjSSSjSSSjS",
		"sjsssjsssjsSSjSSSjSSS",
		"jjjjjjjjjjjjjjjjjjjjj",
		"ooooooooooooooooooooo"]},
	# ...its yard of beaten earth and cinders, squared like the forge's floor
	"forge_c_yard": {"pal": {"f": "9a7650", "F": "a88560", "g": "86643f", "c": "3e3430", "e": "6e5238", "E": "4a3622"}, "rows": [
		"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee",
		"eFFgfcffFfFcFFfcffffFgffffFFcffe",
		"effFfFfffffFffgfFFFFgfgfcffFfFfe",
		"efffFFfFccgFcffFgFffffgcfFfffcFe",
		"effgcfFfFfffgffgggfFfgFFfffffFfe",
		"egffffFFFffcfffFcffffFffffcffcfe",
		"efffgcffggfFfffgfffffFcFfcfFcffe",
		"efFffFFfffFFcgfFFFfffFffgffffffe",
		"efgffFffggFccfcgffFFggffgfFffffe",
		"egfgcfFfcgFFfffFfgfFfffgffffcfce",
		"eFFgFFfffFggfgFffffFffcgffffffge",
		"efffFggcgfgffFgffcfffffgfffffFFe",
		"efgFffcggffgFffFfgFfFffFffFfgfce",
		"egFffcfgcffgfffcfffgffgfffffggfe",
		"effffFFfgcFffgffccFgFffffffFfgFe",
		"effffffFffFffFfgfcffFfFffFFfffFe",
		"eFFfFFFffgFfgffcfffFFFffgfgffFfe",
		"eFffgfffFgfgffFfFFfggFffgFffffce",
		"efFfffffgfFfFFFfffFfcffffgFfFgge",
		"ecFFgffgfFcfFfffFfFgfgFcfffFfffe",
		"eFfFffffFfgFfFffffFgfFffffffFffe",
		"effggfffgFfffffFfFfffFfFfFFFgFfe",
		"effffgffgfFfFfffffcgFfFfffffcFFe",
		"efFfFFffgFFffgfffffFcFfgfgffcffe",
		"efffgfFcfgfgffFfcfffffFFcFfFcgfe",
		"efFFffFffffcfffffFFFgffcfffFfFfe",
		"effFfgFcFfffFfffffFggFFfgfffFFFe",
		"egfffgffFgcfFgffffFFFfFcfFfFFffe",
		"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee",
		"eEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEe"]},
	# ...a heap of ore waiting for the furnace
	"ore_heap": {"pal": {"o": "4a2e22", "r": "8a5a3e", "R": "b8744a"}, "rows": [
		"...oo.....",
		"..oRro.o..",
		".oRrrroRo.",
		"oRrrRrrrro",
		"orrrrrRrro",
		".oooooooo."]},
	# ...its mouth alight
	"furnace_fire": {"pal": {"r": "e2701c", "y": "ffc90e", "w": "fff2b0", "o": "c0302a", "R": "8a2a1a"}, "rows": [
		"...r....",
		"..ryr...",
		"..ywyr..",
		".rywwyr.",
		"rywwwwyr",
		"ryywwyyr",
		"RroyyorR",
		"RRrRRrRR",
		"RRRRRRRR"]},
	# ...and out
	"furnace_ash": {"pal": {"g": "6e6a64", "G": "54504a", "a": "8a3a22"}, "rows": [
		"........",
		"........",
		"........",
		"........",
		"........",
		"...gg...",
		".gGggGa.",
		"gGGgGGgG",
		"GGGGGGGG"]},
	# 0.84 (art; the designer: like a wrought-iron street lamp, but grown from living wood, elf-grown, curling up round a glowing globe): a sapling's twisted stem on its roots, its whips scrolling up and over a globe, a leaf or two still on them; the globe dull
	"glow_lamp": {"pal": {"W": "6b4a2c", "w": "4a3220", "g": "6f9a3c", "G": "9cc45a", "d": "4e5a52", "D": "8aa08e", "m": "6c7e72"}, "rows": [
		".....G.Ww.G.....",
		"....g.WWww.g....",
		".....W....w.....",
		"....W..dd..w....",
		"....WdDDDmdw....",
		"...W.DDDmmm.w...",
		"...WdDDmmmmdw...",
		"...WdDmmmmmdw...",
		"...WWdmmmmdww...",
		"...W..dmmd..w...",
		".WW.WW....ww.ww.",
		".WW..WW..ww..ww.",
		"..w...WWww...w..",
		".......Ww.......",
		".......Ww.......",
		".......wW.......",
		".......wW.......",
		".......wW.G.....",
		".......Ww.gG....",
		".......Www......",
		".......Ww.......",
		"......wwW.......",
		"......WWWW......",
		".....G.wWw......",
		"....Gg.Ww.......",
		"......wWw.......",
		".......Ww.......",
		".......wW.......",
		".......wW.......",
		"......WWWW......",
		"...w...Ww..Ww...",
		"....wwwwwwww...."]},
	# ...and alight with the cast in it, a faint halo round the globe
	"glow_lamp_lit": {"pal": {"W": "6b4a2c", "w": "4a3220", "g": "6f9a3c", "G": "9cc45a", "c": "ffd98a", "C": "fff6d8", "y": "ffeaa8", "h": "ffe9a040", "H": "ffe9a01c"}, "rows": [
		".....G.Ww.G.....",
		"....gHWWwwHg....",
		"....HWhhhhwH....",
		"...HWhhcchhwH...",
		"..HHWcCCCCcwHH..",
		"..HWhCCCCCyhwH..",
		"..HWcCCCCyycwH..",
		"..HWcCCCyyycwH..",
		"..HWWcCyyycwwH..",
		"...Whhcyychhw...",
		".WWHWWhhhhwwHww.",
		".WW.HWWHHwwH.ww.",
		"..w...WWww...w..",
		".......Ww.......",
		".......Ww.......",
		".......wW.......",
		".......wW.......",
		".......wW.G.....",
		".......Ww.gG....",
		".......Www......",
		".......Ww.......",
		"......wwW.......",
		"......WWWW......",
		".....G.wWw......",
		"....Gg.Ww.......",
		"......wWw.......",
		".......Ww.......",
		".......wW.......",
		".......wW.......",
		"......WWWW......",
		"...w...Ww..Ww...",
		"....wwwwwwww...."]},
	# ---- (0.84 art ends) ----
	# ---- 0.84 (roof): the hut's ridge options (ROOF_LOOKS), each a strip the hut's width laid over its apex ----
	# 0.84 (roof), option A: a thatched ridge: a bound straw cap, hazel spars pegged in points along a ligger, straw hanging ragged over the roof (ROOF_LOOKS.A)
	"ridge_a_thatch": {"pal": {"o": "6e5222", "l": "ead08a", "h": "dfbf6d", "S": "d6b25e", "s": "c7a24f", "d": "b8913f", "t": "94742f", "r": "8a6a2c", "b": "5a3a22", "B": "8a5a2b", "w": "a2703f"}, "rows": [
		".................tt...t.t....t...............t..",
		".oooooooooooooooollooololoooolooooooooooooooolo.",
		"ollllllllllllllllllllllllllllllllllllllllllllllo",
		"oShhSSSShhhhSSShhSSShhSSSSShShhShSSShSShSSSShhSo",
		"ohrSSrSSSSrSSrhSShrhSrhhShrShrhSShrhSrhShSrhSrSo",
		"orSSSSrSSrSSSSrsSrSsSSrSSrSSSsrSSrSSsSrSSrSSSsro",
		"oSSSssSrrSSSssSrrsSsSSsrrSSsssSrrssSSsSrrSSssSso",
		"bbbbbbbBBbbbbbbBBbbbbbbBBbbbbbbBBbbbbbbBBbbbbbbb",
		"odddsddddddddddddddssdsssddsdddsssdddsdsdsdsdddo",
		"tttdtttwtttttttdwwdddtwwwwtwwwttdddtddwwwwdtwwdd",
		"wwwtwww.wwwwwwwt..tttw....w...wwtttwtt....tw..tt"]},
	# ...and the snow that lies along its top in winter (ROOF_LOOKS's "winter")
	"ridge_a_thatch_snow": {"pal": {"n": "f0f5ff", "N": "d4dbe6"}, "rows": [
		".................nn...n.n....n...............n..",
		".nnnnnnnnnnnnnnnnNNnnnNnnnnnnnnnnnnnnnnnnnnnnnn.",
		"NNNNnnnnnnnnNNNNN..NNN.NNnNNnNNNnnnnNNNNNNnnnNnN",
		"....NNNNNNNN.............N..N...NNNN......NNN.N.",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................"]},
	# Option B: a weathered timber ridge beam: silvered on top, dark beneath, scarfed and pegged, crossed gable boards at its ends (ROOF_LOOKS.B)
	"ridge_b_beam": {"pal": {"o": "2e2016", "n": "8a6a48", "G": "b8ae94", "g": "958a76", "M": "7a5a3a", "m": "6b4e33", "e": "5a4230", "k": "45311f", "p": "c9bfa8", "w": "a2703f"}, "rows": [
		".go.og....................................go.og.",
		"oooooooooooooooooooooooooooooooooooooooooooooooo",
		"onGggGGgGGGGGgGGGGgGgGgGGgGGgGGGGGGGgGGGggGGGGno",
		"onggggggggggggggegggggggggggggggegggggggggggggno",
		"omMMMMMMMMMMeeepepMMMMMMMMMMMMMpepMMMMMeeeMMMMmo",
		"oneemmmmmmmmmmmmeeeemmmmmmmmeeeeemmmeeeemmmmmmno",
		"onkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkno",
		"oooooooooooooooooooooooooooooooooooooooooooooooo",
		"wwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwww",
		"................................................",
		"................................................"]},
	# ...and the snow that lies along its top in winter (ROOF_LOOKS's "winter")
	"ridge_b_beam_snow": {"pal": {"n": "f0f5ff", "N": "d4dbe6"}, "rows": [
		".nn.nn....................................nn.nn.",
		"NnNnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnNNnNNN",
		".N.NNNnnnnNNNNnnNNNNnnnnnnnnnnNNnnNNNNnnnn..N...",
		"......NNNN....NN....NNNNNNNNNN..NN....NNNN......",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................"]},
	# Option C: turf laid over the ridge: moss and grass, a flower or two, the sod's cut edge and a fringe hanging over (ROOF_LOOKS.C)
	"ridge_c_turf": {"pal": {"o": "2f4a1c", "L": "a2d066", "l": "79b041", "G": "679a36", "g": "4f7a2a", "y": "e6db74", "f": "f0e8d8", "e": "4a3622", "E": "6b5238", "w": "a2703f"}, "rows": [
		"...........G....G.....G.....G.G...G..........G..",
		".oooooooGooloooolooGoolooooololoooloooooooooolo.",
		"oLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLo",
		"oLlLLlLlLllllllllLLLllLlllllLllLllLllllllllllllo",
		"ollllGGGGGGGlGGfGGGGGGGGlGlllGGlGGlGlGlGGGGGGGlo",
		"ogGGGgGGGGGGGgGGGGggGGGggggGgGGgGgGGGGGGgGGgGGgo",
		"ogggGggggGGggGgggGgggggggggGgGGGgGggGGgGggGgGggo",
		"eeEEeEggeeEEEEeEggeeEEggEEEeeeggEEeEeEEEggggEeEe",
		"wwwwwwgGwwwweewwgGwwwwGGeewwwwggwwwwwwwwGgGGwwww",
		"......ww....ww..ww....wwww....ww........wwww....",
		"................................................"]},
	# ...and the snow that lies along its top in winter (ROOF_LOOKS's "winter")
	"ridge_c_turf_snow": {"pal": {"n": "f0f5ff", "N": "d4dbe6"}, "rows": [
		"...........n....n.....n.....n.n...n..........n..",
		".nnnnnnnnnnnnnnnnnnnnnNnnnnnNnnnnnnnnnnnnnnnnNn.",
		"NnNNnnNNNNnNnnNNNnnnNN.NNNNN.NNnNNNnNNnnnnnnN.nN",
		".N..NN....N.NN...NNN...........N...N..NNNNNN..N.",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................",
		"................................................"]},
	# ---- (0.84 roof ends) ----
	# 0.54.1, the forge's parts (STRUCTURES.forge). Its hearth: squared coursed stone, the
	# chimney rising from its back, the fire's arched mouth (what burns there is forge_fire or
	# forge_ash, by whether it's lit).
	"forge_hearth": {"pal": {"l": "5b5d58", "L": "d2d4ce", "s": "c0c2bc", "S": "a6a8a2", "d": "888a84", "j": "72746e", "k": "2a2624", "K": "3e3834", "t": "4a4a46"}, "rows": [
		".....lllkkkkkklll.....",
		".....lLLLLLLLLLLl.....",
		".....lsssssssssdl.....",
		".....llllllllllll.....",
		"......lsSStjSSdl......",
		"......lsSStjSSdl......",
		"......lsSSSjSSdl......",
		"......ljjjjjjjjl......",
		"......lsSjSSjSdl......",
		"......lsSjSSjSdl......",
		"......lsSjSSjSdl......",
		"......lsSjSSjSdl......",
		"......ljjjjjjjjl......",
		"......lsSSSjSSdl......",
		"......lsSSSjSSdl......",
		"......lsSSSjSSdl......",
		"......lsSSSjSSdl......",
		"......ljjjjjjjjl......",
		"......lsSjSSjSdl......",
		"lllllllsSjSSjSdlllllll",
		"lLLLLLlsSjSSjSdlLLLLLl",
		"lLLLLLllllllllllLLLLLl",
		"lLLLLLLLLLLLLLLLLLLLLl",
		"llllllllllllllllllllll",
		"lsssjsssllllllssjsssdl",
		"lSSSjSSlkkkkkklSjSSSdl",
		"lSSSjSlkKKKKKKkljSSSdl",
		"ljjjjjlkKkkkkKkljjjjjl",
		"lsssslkkkkkkkkkklsjsdl",
		"lSSSSlkkkkkkkkkklSjSdl",
		"lSSSSlkkkkkkkkkklSjSdl",
		"ljjjjlkkkkkkkkkkljjjjl",
		"lsssjlkkkkkkkkkklsssdl",
		"lSSSjlkkkkkkkkkklSSSdl",
		"lSSSjllllllllllllSSSdl",
		"ljjlssssssssssssssljjl",
		"lsslddddddddddddddlsdl",
		"llllllllllllllllllllll"]},
	# Coals and flame in the forge's mouth.
	"forge_fire": {"pal": {"r": "e2701c", "y": "ffc90e", "w": "fff2b0", "o": "c0302a", "R": "8a2a1a"}, "rows": [
		"..........",
		"....r.....",
		"...ryr..r.",
		"..rywyr.ry",
		".ryywwyryr",
		"ryywwwyyyr",
		"RroyrroyrR",
		"RRrRRrRrRR"]},
	# The forge out: grey ash, an ember.
	"forge_ash": {"pal": {"g": "6e6a64", "G": "54504a", "a": "8a3a22"}, "rows": [
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"...gg.....",
		".gGggGgag.",
		"GgGGgGGgGG"]},
	# A smith's bellows on a trestle, its nozzle into the hearth's side.
	"bellows": {"pal": {"o": "5e4128", "w": "c8a480", "W": "8f673f", "L": "8a5a3a", "l": "6a4428", "i": "4a4a52"}, "rows": [
		"..........oo.",
		".....ooooowo.",
		"...oowwwwwwoo",
		"iiowwwwwwwwwo",
		"iiooLlLlLlLlo",
		"...oLlLlLlLlo",
		"....ooooooooo",
		".....oW...oW.",
		".....oW...oW.",
		".....oW...oW.",
		".....oo...oo."]},
	# An anvil on its stump: the horn to the left, its face lit.
	"anvil_stump": {"pal": {"a": "3c3c42", "t": "b4b4bc", "m": "7c7c86", "d": "5c5c66", "o": "5e4128", "w": "b98b5e", "W": "8f673f", "c": "c8a480", "C": "a87e54"}, "rows": [
		"....aaaaaaaaa.",
		".aaattttttttta",
		"atttttttttttma",
		".aammmmmmmmdda",
		"...aaammmmdaa.",
		".....ammmda...",
		"..ooaammmdaoo.",
		".oCaaaaaaaaaCo",
		".occCccCccCcco",
		".owwWwwwWwwWwo",
		".owwWwwwWwwWwo",
		".owwWwwwWwwWwo",
		".oowWwwwWwwWoo",
		"..oooooooooo.."]},
	# A quench tub: a half barrel of dark water, hooped.
	"quench_tub": {"pal": {"o": "5e4128", "w": "b98b5e", "W": "8f673f", "q": "2f5a66", "Q": "6aa8b4", "i": "4a4a52"}, "rows": [
		"..oooooooo..",
		".owwwwwwwwo.",
		"owqqqqqqqqwo",
		"owqQQqqQqqwo",
		"owqqqqqqqqwo",
		"oowwwwwwwwoo",
		"oWwwWwwWwwWo",
		"oiiiiiiiiiio",
		"oWwwWwwWwwWo",
		".oooooooooo."]},
	# A heap of charcoal.
	"charcoal_heap": {"pal": {"k": "2a2624", "K": "5a5450"}, "rows": [
		"....kk.....",
		"..kkKkk.k..",
		".kKkkkkkKk.",
		"kkkkKkkkkkk",
		"kKkkkkKkkKk",
		".kkkkkkkkk."]},
	# The forge's floor: square flags worn and sooty, a lip along the front (no rounded blob).
	"forge_floor": {"pal": {"f": "8f8a7e", "F": "a09a8c", "g": "7a756a", "j": "6c685e", "e": "55514a", "E": "403d38"}, "rows": [
		"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee",
		"effFFFfFjFFFFfjFFFFffFjfFFFjFFfe",
		"efffffffjfffffjfffgfffjffffjfffe",
		"efffffffjfffffjfffffffjffffjfffe",
		"efffffffjfffffjfffffffjffffjfffe",
		"ejjjjjjjjjjjjjjjjjjjjjjjjjjjjjje",
		"eFFfFFfffjFFFFffjFfFFjFFFfFjFfFe",
		"effffffffjffffffjfgffjfffffjffge",
		"effffffgfjffffffjffffjfffffjfffe",
		"effffffffjffgfgfjfgffjfffffjfffe",
		"ejjjjjjjjjjjjjjjjjjjjjjjjjjjjjje",
		"effFFFjFFFFFFFjffFFFFFjfFfFjFFfe",
		"efffffjfffffffjfffffffjffffjfffe",
		"efffffjfgfffffjfgffffgjffffjfffe",
		"efffffjggfffffjfffffffjffffjfffe",
		"ejjjjjjjjjjjjjjjjjjjjjjjjjjjjjje",
		"efFFFFFfFjFFFFFFFjfFFfjFFFFjFFFe",
		"effffffffjfffffffjffffjffffjfffe",
		"efgffffffjgffffggjffffjffffjfffe",
		"effffffffjfgfffffjffffjffffjfffe",
		"ejjjjjjjjjjjjjjjjjjjjjjjjjjjjjje",
		"eFFFFFjFffFffFjFfFFjFFFFFjFfFFje",
		"efffffjffffffgjffffjfffffjfgffje",
		"efffffjgffffffjffffjfffffjffffje",
		"efffffjfffffffjffffjfffffjgfffje",
		"ejjjjjjjjjjjjjjjjjjjjjjjjjjjjjje",
		"eFFFFffFfFFjFFffFFfjffFFfjfFFFje",
		"efffffffffgjffgffffjfffffjfffgje",
		"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee",
		"EEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEE"]},
	# Tongs standing in the quench tub.
	"tongs": {"pal": {"i": "3c3c42", "I": "8a8a94"}, "rows": [
		"I...I",
		"i...i",
		".i.i.",
		".iIi.",
		"..i..",
		".i.i.",
		".i.i.",
		".i.i."]},
	# 0.54.1, the quarry works' parts (STRUCTURES.quarry). Its dressing floor, pale with stone
	# dust and chips, squared like the forge's.
	"quarry_floor": {"pal": {"d": "cbc4b0", "D": "aea692", "c": "e6e2d6", "E": "8f8878"}, "rows": [
		"DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD",
		"DddddddddddcdcddDdddddDdDddDdddD",
		"DdddddddddddddcddddddDdddddcdddD",
		"DcdddcdcDddddddddcdddddddddddcdD",
		"DdddddccddddddddddddddddddddddcD",
		"DDdddddddddDdddddddDddDddddddddD",
		"DdddDDdddDdddddcdddddddddddddddD",
		"DddddcdddddddddcdDddddddddDddddD",
		"DddddddddddddddddddddddddddddddD",
		"DddcDdDddddDddDdddDddddddddddDdD",
		"DdddddddddddcddcdddddddddddddddD",
		"DddddddddddcddddDdDddddddddddddD",
		"DdcdddddddddddddddddddddDddddddD",
		"DdDddddddcddddddddcdDddddddcdcdD",
		"DdddddddddddddddddddddddddddddcD",
		"DdddcddDddddcdddddccDdddddddddcD",
		"DDddddddddDdddddddddDddddddddddD",
		"DdddddddddddddcddDdddddddddddddD",
		"DdddDddddDddcdddddddddcddDdddddD",
		"DdDdddddddddddDdDdddddDddcdddddD",
		"DdddddddcdddDdcddddddddddddcdddD",
		"DddddddddddddDDdddcdccdddddddddD",
		"DccddddddddddddddddcdccdddddcddD",
		"DcddddddddcddddddddddddddddddddD",
		"DddddddddDddddddDddccddcdddddddD",
		"DddddddddddddddddddddddddddddddD",
		"DddddDdcdddDdddDcddddddddddddddD",
		"DEEEEEEEEEEEEEEEEEEEEEEEEEEEEEED"]},
	# Shear-legs: two tall poles lashed at the top, a pulley, the rope down to a block.
	"shear_legs": {"pal": {"o": "5e4128", "w": "b98b5e", "r": "c8b48a", "i": "3e3e44", "I": "7c7c86", "t": "e2e0d8", "f": "bcbab2", "F": "cac8c0", "s": "9a988f", "b": "64625c"}, "rows": [
		".......oooo.......",
		".......orro.......",
		".......orro.......",
		".......oiio.......",
		".......iIIi.......",
		".......oiio.......",
		"......owrowo......",
		"......owrowo......",
		"......owrowo......",
		"......owrowo......",
		"......owrowo......",
		"......owr.owo.....",
		".....owor.owo.....",
		".....owor.owo.....",
		".....owor.owo.....",
		".....owor..owo....",
		".....owor..owo....",
		"....owo.i..owo....",
		"....owo.ii.owo....",
		"....obbbbbbbbo....",
		"....obttttttbwo...",
		"....obttttttbwo...",
		"....obbbbbbbbwo...",
		"...owbFFFFFsbwo...",
		"...owbfffffsbwo...",
		"...owbbbbbbbbowo..",
		"...owo.......owo..",
		"...owo.......owo..",
		"..owo........owo..",
		"..owo........owo..",
		"..owo.........owo.",
		"..owo.........owo.",
		"..owo.........owo.",
		".owo..........owo.",
		".owo...........owo",
		".owo...........owo",
		".owo...........owo",
		".owo...........owo",
		".owo...........owo",
		"owo.............ow",
		"owo.............ow",
		"owo.............ow"]},
	# A dressed block of stone, lit from the top left.
	"stone_block": {"pal": {"t": "e2e0d8", "f": "bcbab2", "F": "cac8c0", "s": "9a988f", "o": "64625c"}, "rows": [
		"oooooooo",
		"otttttto",
		"otttttto",
		"otttttto",
		"oooooooo",
		"oFFFFFso",
		"offfffso",
		"offfffso",
		"oooooooo"]},
	# A great block on the dressing floor, being split.
	"great_block": {"pal": {"t": "e2e0d8", "f": "bcbab2", "F": "cac8c0", "s": "9a988f", "o": "64625c"}, "rows": [
		"oooooooooooo",
		"otttttttttto",
		"otttttttttto",
		"otttttttttto",
		"oooooooooooo",
		"oFFFFFFFFFso",
		"offfffffffso",
		"offfffffffso",
		"oooooooooooo"]},
	# A low cart on the track, under the shear-legs, waiting for the block.
	"stone_cart": {"pal": {"o": "5e4128", "w": "b98b5e", "W": "8f673f", "i": "3e3e44", "I": "7c7c86", "k": "3a2e26"}, "rows": [
		"oooooooooooo",
		"owwwwwwwwwwo",
		"oWkkkkkkkkWo",
		"oowwwwwwwwoo",
		"oWWwWWWWwWWo",
		"oooooooooooo",
		".oio....oio.",
		".iIi....iIi.",
		".oio....oio."]},
	# The cart track out to the face: rails on sleepers.
	"cart_track": {"pal": {"e": "6b5238", "a": "5a5a60", "A": "8a8a92"}, "rows": [
		".aA....aA.",
		"eaAeeeeaAe",
		".aA....aA.",
		".aA....aA.",
		"eaAeeeeaAe",
		".aA....aA.",
		".aA....aA.",
		"eaAeeeeaAe",
		".aA....aA.",
		".aA....aA.",
		"eaAeeeeaAe",
		".aA....aA.",
		".aA....aA.",
		"eaAeeeeaAe"]},
	# A row of iron wedges driven into a block's top, to split it.
	"wedges": {"pal": {"i": "3e3e44", "I": "7c7c86"}, "rows": [
		".I..I..I.",
		"iIiiIiiIi",
		".i..i..i.",
		".i..i..i."]},
	# A sledge, the quarryman's hammer, lying on the floor.
	"sledge": {"pal": {"o": "5e4128", "w": "b98b5e", "i": "3e3e44", "I": "7c7c86"}, "rows": [
		".........oo.",
		"........oIIo",
		"oooooooooIIi",
		"owwwwwwwoIIi",
		"ooooooooooii"]},
	# Chips struck off in the dressing.
	"stone_chips": {"pal": {"c": "e6e2d6", "C": "8d877c"}, "rows": [
		"c.....C..",
		"..C.c...c",
		".c...C.c.",
		"C..c....C"]},
	# 0.54.1: a market stall: a striped awning on posts over a plank counter, goods set out
	# on it (a basket of apples, a crock and a jar, a crate of cabbages, a cheese).
	"market_stall": {"pal": {"R": "a35422", "r": "c66527", "q": "b45c24", "W": "b4a78c", "w": "e6dabf", "v": "e0d1af", "k": "3a2e26", "K": "2a201a", "P": "5e4128", "o": "8f673f", "p": "b98b5e", "b": "c8a480", "c": "b98b5e", "a": "a87e54", "y": "d9b64e", "Y": "b08a30", "t": "c8704a", "T": "a85a38", "J": "3f8f98", "j": "2f6a72", "g": "79b742", "G": "639535", "U": "f0ba00", "u": "ffd84a"}, "rows": [
		".RRRWWWWRRRRWWWWRRRRWWWWRRRRWWW.",
		"rRrrwwwwrrrrwwwwrrrrwwwwrrrrwwWw",
		"rRrrwwwwrrrrwwwwrrrrwwwwrrrrwwWw",
		"rRrrwwwwrrrrwwwwrrrrwwwwrrrrwwWw",
		"rRrrwwwwrrrrwwwwrrrrwwwwrrrrwwWw",
		"rRrrwwwwrrrrwwwwrrrrwwwwrrrrwwWw",
		"rRrrwwwwrrrrwwwwrrrrwwwwrrrrwwWw",
		"qqqqvvvvqqqqvvvvqqqqvvvvqqqqvvvv",
		"RRRRWWWWRRRRWWWWRRRRWWWWRRRRWWWW",
		"qqqqvvvvqqqqvvvvqqqqvvvvqqqqvvvv",
		"RqqRWvvWRqqRWvvWRqqRWvvWRqqRWvvW",
		"oRRKKWWKKRRKKWWKKRRKKWWKKRRKKWWo",
		"opoKKPKKKKKKKKKKKKKKKKKKKKPKKopo",
		"opokkPkkkkkkkkkkkkkkkkkkkkPkkopo",
		"opokkPkkkkkkkkkkkkkkkkkkkkPkkopo",
		"opokkPkkkkkkookkkkkkkgkGkkPkkopo",
		"opokkokokkkottokkkkkgGgGGgPkkopo",
		"opokoaRoRokoTTToookoGgGgGgokkopo",
		"opooRrRrrRootTToJJooooooooookopo",
		"opooyYyYyYooTTToJjooccacaoUuoopo",
		"opooYyYyYyootTToJjooccacaoUUbopo",
		"opoboooooobboooboobooooooooobopo",
		"opoooooooooooooooooooooooooooopo",
		"opocccccacccccacccccacccccaccopo",
		"opocccccacccccacccccacccccaccopo",
		"opocccccacccccacccccacccccaccopo",
		"opocccccacccccacccccacccccaccopo",
		"opocccccacccccacccccacccccaccopo",
		"opocccccacccccacccccacccccaccopo",
		"opocccccacccccacccccacccccaccopo",
		"opoaaaaaaaaaaaaaaaaaaaaaaaaaaopo",
		"opoooooooooooooooooooooooooooopo"]},
}

## 0.26 (the player asked for the people to be redrawn; the animals came from the same dark-lined
## sheet): each animal is drawn here, a pixel a letter, facing right, in the manner of the
## folk: soft lines in a darker shade of the creature's own colour, never black. "." is
## nothing, "o" the line (a darkened "b"); every other letter is a colour in "pal".
const ANIMALS := {
	# 0.54 (textiles): a sheep: a cream fleece in curls, a dark face and legs, facing right like the goat.
	"sheep": {"pal": {"b": "d8cfb8", "B": "e2dac6", "w": "f2ede0", "f": "4a403a", "e": "c8b89a", "n": "2a2420"}, "rows": [
		"................",
		"................",
		"................",
		"................",
		"...ooo.ooo......",
		"..owwwowwwoooo..",
		".owwBwwwwBwofffo",
		"owwwwwwBwwwofefn",
		"owBwwwwwwwBoffo.",
		"owwwwBwwwwwwoo..",
		"obwwwwwwBwwwo...",
		".obwBwwwwwwbo...",
		"..obbbbbbbbo....",
		"..of.of.of.fo...",
		"..of.of.of.fo...",
		"..oo.oo.oo.oo..."]},
	"wolf": {"pal": {"b": "8a8a8a", "B": "6f6f6f", "w": "d9d9d4", "e": "2e2a26", "n": "3a3432"}, "rows": [
		"................",
		"................",
		"...........o.o..",
		"..........obobo.",
		".oo.......obbbbo",
		"obbo.....obbebbo",
		"obbboooooobbbwwn",
		".obbbbbbbbbbbwo.",
		"..obBBBBBBbbbo..",
		"..obbBBBBbbbo...",
		"..obbbwwwwbbo...",
		"..obbo...obbo...",
		"..obo.....obo...",
		"..obo.....obo...",
		"..oo......oo....",
		"................"]},
	"dog": {"pal": {"b": "9a6a3a", "B": "7a522c", "w": "e8d2a8", "e": "2e2a26", "n": "2e2a26", "t": "6a4826"}, "rows": [
		"................",
		"................",
		"................",
		"...........oo...",
		"..........obbo..",
		"..........obbbo.",
		".t........obebbn",
		".to.......obbwo.",
		"..tooooooobbbo..",
		"..obbbbbbbbbo...",
		"..obBBBBBBbbo...",
		"..obbwwwwbbo....",
		"..obo....obo....",
		"..obo....obo....",
		"..oo.....oo.....",
		"................"]},
	"deer": {"pal": {"b": "b08650", "B": "96703f", "w": "f1e6cf", "e": "2e2a26", "a": "d9c7a3", "n": "4a3528"}, "rows": [
		"..........a..a..",
		"..........aa.aa.",
		"...........a.a..",
		"...........obbo.",
		"..........obbbbo",
		".o........obebbn",
		"owo......obbbbo.",
		"owbooooooobbbo..",
		".obbbbbbbbbbo...",
		".obbBBBBBBbbo...",
		".obbbwwwwbbo....",
		".obbo...obbo....",
		".obo.....obo....",
		".obo.....obo....",
		".obo.....obo....",
		".oo......oo....."]},
	"goat": {"pal": {"b": "e3d6b8", "B": "cdbd98", "w": "faf5e6", "e": "2e2a26", "h": "9a8463", "n": "8a6a55"}, "rows": [
		"................",
		"................",
		"..........h..h..",
		"..........hh.h..",
		"..........obbbo.",
		".o.......obbebbo",
		"obo......obbbbbn",
		"obboooooobbbbbo.",
		".obbbbbbbbbbbow.",
		".obbBBBBBBbbbow.",
		".obbbBBBBbbbo...",
		".obbbooooobbo...",
		".obbo....obbo...",
		".obo......obo...",
		".oo.......oo....",
		"................"]},
	"hen": {"pal": {"b": "c9743f", "B": "a85a2c", "w": "e8a26a", "e": "2e2a26", "r": "c0302a", "y": "e6b422"}, "rows": [
		"................",
		"................",
		"................",
		"................",
		"..........rr....",
		".........orro...",
		"..oo.....obbbo..",
		".obbo...obbebyy.",
		".obbboooobbbbo..",
		".obBBbbbbbbbbr..",
		"..obBBBBbbbbo...",
		"..obbBBBbwwbo...",
		"...obbbbbwwo....",
		"....ooooooo.....",
		".....y...y......",
		"....yy..yy......"]},
	# 0.48 (playtest: "add rabbits"): small and low, long ears laid back, a white scut.
	"rabbit": {"pal": {"b": "9a8a74", "B": "7e6f5a", "w": "efe8dc", "e": "2e2a26", "p": "d9a3a0", "n": "5a4a3c"}, "rows": [
		"................",
		"................",
		"................",
		"................",
		"................",
		"...........oo...",
		"..........obpo..",
		"..........obbo..",
		"..........obbbo.",
		"....oooooobbebo.",
		"..oobbbbbbbbbbn.",
		".owbbbBBBbbbbo..",
		".owbbBBBBBbbo...",
		"..obbbbbbbbbo...",
		"...obbo..obbo...",
		"...ooo...ooo...."]},
	# 0.50: a cat: a tabby sitting up, ears pricked, tail curled round.
	"cat": {"pal": {"b": "a07850", "B": "7a5634", "w": "efe2c8", "e": "6fae3a", "p": "d99a9a"}, "rows": [
		"................",
		"................",
		"................",
		"................",
		"..........o...o.",
		".........obo.obo",
		".........obbobbo",
		".........obebebo",
		"..........obpbo.",
		"....oooooobwwo..",
		"...obBbBbbbbbo..",
		"..obbBbBbbbbbo..",
		".obbBbBbbbbbbo..",
		"ob.obbbbbbbbbo..",
		"obbbobbo.obbo...",
		".ooooooo.ooo...."]},
	# 0.48: a wild boar: low and heavy, a bristled ridge, tusks.
	# 0.70: a cow: big and brown with white patches, short horns, an udder, facing right like the goat.
	"cow": {"pal": {"b": "8a5a3a", "B": "eee4d2", "w": "f8f2e6", "e": "241a14", "h": "dcd0b4", "n": "c98a80", "u": "e6a9a0"}, "rows": [
		"................",
		"................",
		"................",
		"............h.h.",
		"...........obbbo",
		"o..........obebo",
		"obooooooooobbbbn",
		".obBBbbbbbbBbbbn",
		".obBBBbbbbBBBbo.",
		".obbBbbbbbbBbbo.",
		".obbbbbbbbbbbbo.",
		".obbbuuoooobbbo.",
		".obo.......obo..",
		".obo.......obo..",
		".obo.......obo..",
		".oo........oo..."]},
	# 1.5 (cow_up_and_down): the same cow in the shafts of a cart going down the screen, and up it (`in_harness`).
	"cow:front": {"pal": {"b": "8a5a3a", "B": "eee4d2", "e": "241a14", "h": "dcd0b4", "n": "c98a80"}, "rows": [
		"................",
		"......oooo......",
		"....oobbbboo....",
		"...obbBBbbbbo...",
		"...obBBBbbbbo...",
		"...obBBbbbBbo...",
		"..h.obbbbbBo.h..",
		"..hhobbbbbbohh..",
		"..oobbbBBbbboo..",
		"...ooebBBbeoo...",
		"....obbBBbbo....",
		"....obnnnnbo....",
		"....obennebo....",
		".....onnnno.....",
		"....ob.oo.bo....",
		"....oo....oo...."]},
	"cow:back": {"pal": {"b": "8a5a3a", "B": "eee4d2", "h": "dcd0b4", "t": "5a3a24", "u": "e6a9a0"}, "rows": [
		"................",
		"....h......h....",
		"....hooooooh....",
		"...oobbbbbboo...",
		"....obbbbbbo....",
		"...obbbbbbbbo...",
		"...obBBbbbbbo...",
		"...obBBBbbBbo...",
		"...obbBBbbBbo...",
		"...obbbbbbbbo...",
		"...obbbttbbbo...",
		"...obbbttbbbo...",
		"...obbbttbbbo...",
		"...obbuttubbo...",
		"...obo.tt.obo...",
		"...oo......oo..."]},
	# 0.70: a pig: round and pink, a snout, a curled tail, little legs.
	"pig": {"pal": {"b": "e3a593", "B": "cc8a7a", "e": "241a14", "n": "b8685c", "t": "cc8a7a"}, "rows": [
		"................",
		"................",
		"................",
		"................",
		"................",
		"...........oo...",
		"..........obbo..",
		".t..oooooobbbbo.",
		"t.toobbbbbbbbebo",
		".tobbbbbbbbbbbnn",
		"..obbbbbbbbbbbnn",
		"..obBBbbbbbbbbo.",
		"..obBBBbbbbbbo..",
		"...obbooooobbo..",
		"...obo.....obo..",
		"...oo......oo..."]},
	"boar": {"pal": {"b": "5a4636", "B": "463627", "r": "2f241b", "w": "e8e0cc", "e": "1e1a16", "n": "8a6a5a"}, "rows": [
		"................",
		"................",
		"................",
		"................",
		"...rrrrrr.......",
		"..rrbbbbbrr.rr..",
		".obbbbbbbbbbrro.",
		"obbbbbbbbbbbbbo.",
		"obbBBBbbbbbbebo.",
		"obbBBBBBbbbbbbbo",
		".obbBBBBbbbbbbbn",
		".obbbbbbbbbbbwwn",
		"..obbbooooobbow.",
		"..obbo....obbo..",
		"..obo......obo..",
		"..oo.......oo..."]},
}


## Everyone else. The sheet is monsters and beasts with few plain folk, so villagers are
## three of its figures (the square-headed man, the girl, the bearded elder) re-dressed:
## each "ops" entry is [sheet colour or "*", the pixels it applies to, what it becomes]:
## "skin", "skin_dark", "hair", "tunic", "tunic_dark", "tunic_light", "outline", "clear"
## or a hex colour. The tunic is the person's own colour, as before; which figure, hair
## and skin they get is a stable hash of who they are, so each keeps their look.
# 0.24 (playtest: "they don't match the vibe and still have bits of dark outline"): people
# are now put together from Kenney's Roguelike Characters (CC0), the companion to the land
# sheet: a body, trousers, a shirt and hair, each a 16 x 16 layer on FOLK (17 px pitch, like
# LAND). Soft brown lines, no black. Which of each someone gets is a stable hash of who
# they are; the shirt is recoloured to their own colour (FOLK_SHIRT_MID is the grey of the
# family used as the pattern).
const FOLK := "res://art/tiles/people.png"
const FOLK_BODIES := [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2)]   # the first column: the ones with faces
const FOLK_LEGS := [Vector2i(3, 0), Vector2i(3, 1)]                     # dark and brown: working clothes
const FOLK_SHIRT_AT := Vector2i(10, 5)      # top-left of the pale family: 4 cuts across, 4 styles down
const FOLK_HAIR_BLOCKS := [Vector2i(19, 0), Vector2i(23, 0), Vector2i(19, 4), Vector2i(23, 4)]   # brown, red, fair, dark
const FOLK_HAIR_WHITE := Vector2i(19, 8)
const LAYER := Vector2i(-1, 0)                # the sheet draws clothes and hair a pixel right of the bodies
# 0.35 (playtest: "Wren is a HER? She needs a different character model"): long brown hair
# with a braid (the brown block's second row); `hair_block` is the block it comes from (a
# people's beard is cut from there).
const FOLK_PLAYER := {"body": Vector2i(0, 1), "legs": Vector2i(3, 1), "shirt": Vector2i(1, 0), "hair": Vector2i(20, 1), "hair_block": Vector2i(19, 0), "tunic": "3f8f8a"}
# 0.45 (playtest: "Orrin and Perrin have the same model, let's randomise them a bit more"):
# everyone else's look is picked from a hash of their entity id (`folk_look`), feature by
# feature, each from its own salt: not from world.rng and not from their colour (every
# newcomer, migrant and child shared the config's one blue, so the colour was no help).
# The face column (two faces a skin), a shirt dyed from FOLK_TUNICS, trousers dyed from
# FOLK_TROUSERS, eight cuts of hair in four colours (grey once they're old), and now and
# then a hat from the sheet's hat column, dyed.
const FOLK_FACES := 2                          # the body column and the one beside it: two faces a skin
const FOLK_TUNICS := ["4f6b8a", "8a4f4a", "6b8a4f", "a0763a", "5a4a7a", "3f7a78", "8a7a5a", "7a3a5a",
		"9a8a5a", "4a5a3a", "b06a3a", "c8b88a", "5a5a62", "2f4a6a", "8a5a8a", "a84a3a", "6a7a3a", "3a5a5a"]   # woad, madder, weld-and-woad, ochre, ... undyed, slate
const FOLK_TROUSERS := ["3a3632", "5a4632", "6a6460", "8a7458", "3f4a3a", "3a4256", "5a3a30", "4a4038"]
const FOLK_HAT_KINDS := [Vector2i(28, 8), Vector2i(31, 3)]   # a wide-brimmed hat, a peaked cap
const FOLK_HAT_COLOURS := ["c8a860", "6a5040", "8a7a5a", "4a4a4a", "7a4a3a"]          # straw, felt, undyed, black, russet
# Cuts within a hair block (4 x 4): short, long, cropped, long with braids (three ways), a
# bowl. The block's moustaches and beards are left out: the game gives nobody a sex or
# pronouns, and the player's housemates are "she" (a people's `beard` still adds one).
const FOLK_HAIR_CUTS := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(2, 2)]
const FOLK_HAIR_SHARE := [0, 0, 0, 3, 3, 3, 2, 2, 1]   # indexes into FOLK_HAIR_BLOCKS: brown and dark most, fair, red least
const FOLK_HAT_ONE_IN := 4
const FOLK_OLD_YEARS := 55                     # grey from then on
# ============================== end of the table =======================================


## 1.4: the parts people are made of, each one picture an artist can redraw ("folk:hair"): the sheet's
## cells side by side, left to right as listed. What dyes and dresses them stays as it is.
const FOLK_PARTS := {"bodies": [Rect2i(0, 0, 2, 3)], "trousers": [Rect2i(3, 0, 2, 2)], "shirts": [Rect2i(10, 5, 4, 4)],
		"hair": [Rect2i(19, 0, 8, 12)], "hats": [Rect2i(28, 8, 1, 1), Rect2i(31, 3, 1, 1)]}

## A part's picture as the game has it now.
static func folk_part(part: String) -> Image:
	var size := Vector2i.ZERO
	for r: Rect2i in FOLK_PARTS[part]:
		size = Vector2i(size.x + r.size.x, maxi(size.y, r.size.y))
	var out := Image.create(size.x * TILE, size.y * TILE, false, Image.FORMAT_RGBA8)
	_each_folk_cell(part, func(cell: Vector2i, at: Vector2i): out.blit_rect(_sheet(FOLK), _region(cell), at))
	return out


static func _each_folk_cell(part: String, what: Callable) -> void:
	var x0 := 0
	for r: Rect2i in FOLK_PARTS[part]:
		for y in r.size.y:
			for x in r.size.x:
				what.call(r.position + Vector2i(x, y), Vector2i(x0 + x, y) * TILE)
		x0 += r.size.x


static var _sheets: Dictionary = {}     # path -> Image, or null when it can't be read
static var _cache: Dictionary = {}      # key -> ImageTexture / Image: everything is cut once


## A sheet as an RGBA image, or null. From the PNG itself where the project's files are
## there (the desktop, the tests: no import step needed); from the imported resource in
## an exported build (the .import files import these as Image, not as textures).
static func _sheet(path: String) -> Image:
	if _sheets.has(path):
		return _sheets[path]
	var img: Image = null
	if FileAccess.file_exists(path):
		img = Image.new()
		if img.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
			img = null
	if img == null and ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Image:
			img = res
		elif res is Texture2D:
			img = (res as Texture2D).get_image()
	if img != null and not img.is_empty():
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		if path == FOLK:   # 1.4: an artist's parts, in the sheet's own cells
			for part: String in FOLK_PARTS:
				var theirs := Assets.image("folk:" + part)
				if theirs != null:
					var sheet: Image = img.duplicate()
					_each_folk_cell(part, func(cell: Vector2i, at: Vector2i): sheet.blit_rect(theirs, Rect2i(at, Vector2i(TILE, TILE)), cell * PITCH))
					img = sheet
	else:
		img = null
	_sheets[path] = img
	return img


## Whether the sheets are there: if not, everything is drawn the generated way.
static func has_sheets() -> bool:
	return _sheet(LAND) != null and _sheet(FOLK) != null


static func _region(at: Vector2i) -> Rect2i:
	return Rect2i(at * PITCH, Vector2i(TILE, TILE))


## One sheet tile as its own image (a copy: safe to change).
static func _cut(path: String, at: Vector2i) -> Image:
	return _sheet(path).get_region(_region(at))


## A tile with colours swapped (hex -> hex), cached.
static func _swapped(path: String, at: Vector2i, swap: Dictionary) -> Image:
	var key := "swap %s %s %s" % [path, at, swap]
	if not _cache.has(key):
		var img := _cut(path, at)
		for y in TILE:
			for x in TILE:
				var c := img.get_pixel(x, y)
				if c.a > 0.0:
					var to: String = swap.get(c.to_html(false), "")
					if to != "":
						img.set_pixel(x, y, Color(to))
		_cache[key] = img
	return _cache[key]


## A tile without its background (the colour of its top-left pixel), cached.
static func _keyed(at: Vector2i) -> Image:
	var key := "key %s" % at
	if not _cache.has(key):
		var img := _cut(LAND, at)
		var bg := img.get_pixel(0, 0)
		for y in TILE:
			for x in TILE:
				if img.get_pixel(x, y).is_equal_approx(bg):
					img.set_pixel(x, y, Color(0, 0, 0, 0))
		_cache[key] = img
	return _cache[key]


## Draws one layer of a look onto `img` at `o`: a tile, [tile, offset] or [tile, offset, "key"].
static func _layer(img: Image, o: Vector2i, layer) -> void:
	if layer is Vector2i:
		img.blend_rect(_sheet(LAND), _region(layer), o)
		return
	var a: Array = layer
	var at: Vector2i = a[0]
	var off: Vector2i = a[1] if a.size() > 1 else Vector2i.ZERO
	if a.size() > 2:
		img.blend_rect(_keyed(at), Rect2i(0, 0, TILE, TILE), o + off)
	else:
		img.blend_rect(_sheet(LAND), _region(at), o + off)


# --- terrain ---------------------------------------------------------------------------

## The look of a terrain definition: the table's by id, else by tag, else {} (generated).
static func _look(t: Dictionary) -> Dictionary:
	var look := _own_look(t)
	if look.is_empty() or Assets.rows().is_empty():
		return look
	var lid := look_id(t)   # 1.4: tiles an artist made ("terrain:<look>:<variant>"), its edges still ours
	if not Assets.has("terrain:%s:0" % lid):
		return look
	var key := "made look " + lid
	if not _cache.has(key):
		var with := look.duplicate()
		with["made"] = lid
		_cache[key] = with
	return _cache[key]


static func _own_look(t: Dictionary) -> Dictionary:
	if not has_sheets():
		return {}
	if TERRAIN.has(t.id):
		return TERRAIN[t.id]
	var tags: Array = t.get("tags", [])
	for pair in TERRAIN_BY_TAG:
		if pair[0] in tags:
			return TERRAIN[pair[1]]
	if "water" in tags:
		return TERRAIN["ford"] if t.walkable else TERRAIN["stream"]
	if "rock" in tags and not t.walkable:
		return TERRAIN["rock"]
	return {}


## The TERRAIN key a terrain definition is drawn as ("" when generated): _look, by name.
static func look_id(t: Dictionary) -> String:
	if not has_sheets():
		return ""
	if TERRAIN.has(t.id):
		return t.id
	var tags: Array = t.get("tags", [])
	for pair in TERRAIN_BY_TAG:
		if pair[0] in tags:
			return pair[1]
	if "water" in tags:
		return "ford" if t.walkable else "stream"
	if "rock" in tags and not t.walkable:
		return "rock"
	return ""


static var _fam_of = null   # terrain index -> blob family index (-1: none), for spent()

## The tile drawn over a worked-out source at `p` (see SPENT), banks and all; null when
## that ground has no spent look.
static func spent(defs, map, p: Vector2i, season := "summer") -> ImageTexture:
	var ids: Array = defs.ids("terrain")
	var lid := look_id(defs.get_def("terrain", map.terrain_at(p)))
	if not SPENT.has(lid):
		return null
	var sp: Dictionary = SPENT[lid]
	var v: int = variant(p.x, p.y) % sp.v.size()
	var mask := 0
	if sp.has("blob"):
		if _fam_of == null:
			_fam_of = PackedInt32Array()
			var families: Array = BLOBS.keys()
			for i in ids.size():
				var look := _look(defs.get_def("terrain", ids[i]))
				_fam_of.append(families.find(look.blob) if look.has("blob") else -1)
		mask = _mask(map.cells, _fam_of, map.width, map.height, p.x, p.y, BLOBS.keys().find(sp.blob))
	var key := "spent %s %d %d %s" % [lid, v, mask, season]   # 0.32+: in its season (stumps under snow)
	if _cache.has(key):
		return _cache[key]
	var layers: Array = sp.v[v]
	var look := {"v": [layers.filter(func(l): return not l is String)]}
	if sp.has("blob"):
		look["blob"] = sp.blob
	var img := _terrain_image(look, 0, mask)
	if "stump" in layers:
		_stump(img)
	if "rubble" in layers:
		_rubble(img, v)
	img = seasonal(img, season)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


## The tile for a spot of `lid` ground whose SHOWS gathering is not to be had; null when
## that tile never showed it (a forest tile with no mushrooms drawn).
static func bare(lid: String, p: Vector2i, season := "summer") -> ImageTexture:
	if not SHOWS.has(lid) or not has_sheets():
		return null
	var sh: Dictionary = SHOWS[lid]
	var v := variant(p.x, p.y)
	if sh.has("only") and not v in sh.only:
		return null
	var key := "bare %s %d %s" % [lid, v % sh.v.size(), season]
	if not _cache.has(key):
		var left: Array = sh.v
		if season.begins_with("winter") and sh.has("seasons"):   # 1.5: a fruit tree is as bare picked as not
			left = sh.seasons.get("winter", left)
		_cache[key] = ImageTexture.create_from_image(seasonal(_terrain_image({"v": left}, v, 0), season))
	return _cache[key]


## 0.53 (systems/paths.gd): path id -> how it is drawn over the ground: the BLOBS family whose
## pieces make it (rounded where it meets ground without a path, so a run of tiles joins up like
## the map's roads), the middles to vary it by, and how much of the ground shows through
## ("alpha": a trodden path is ground worn thin, not a road). A path the table doesn't name is
## drawn as earth, or as trodden earth if it is worn (data has a `wear` block).
const PATHS := {
	"earth_path": {"blob": "dirt", "mid": [D0, D1, D0, D2], "alpha": 1.0},
	"stone_path": {"blob": "stone", "mid": [S0, S1, S0, S0], "alpha": 1.0},
	"worn_path": {"blob": "dirt", "mid": [D0, D0, D1, D0], "alpha": 0.62},
	"forest_path": {"forest": true, "mid": [D0, D1, D0, D2]},   # 0.95: forest floor with a trodden track down it (`_forest_path`)
}

static func path_look(defs, kind: String) -> Dictionary:
	if PATHS.has(kind):
		return PATHS[kind]
	return PATHS["worn_path"] if defs.get_def("paths", kind).has("wear") else PATHS["earth_path"]


## 1.4: a path as one picture an artist can redraw ("path:stone_path"), 4 x 4 tiles, see-through where
## the ground shows: its piece from the top left to the bottom right (corners, sides, and the middle),
## three more middles down the right, and the four inside corners along the bottom (north-west,
## north-east, south-west, and south-east). A forest path's is its tile for each way it can join: a
## closed side counts north 1, east 2, south 4, and west 8, and the sum is the tile's place, row by row.
const SHEET_MIDS := [Vector2i(1, 1), Vector2i(3, 0), Vector2i(3, 1), Vector2i(3, 2)]

static func path_sheet(defs, kind: String) -> Image:
	var out := Image.create(4 * TILE, 4 * TILE, false, Image.FORMAT_RGBA8)
	if bool(path_look(defs, kind).get("forest", false)):
		for m in 16:
			out.blit_rect(source_image(path_tile(defs, kind, Vector2i(1, 3), m)), Rect2i(0, 0, TILE, TILE), Vector2i(m % 4, m / 4) * TILE)
		return out
	var spots := []   # a spot of the map for each variant
	for v in 4:
		var x := 0
		while variant(x, 0) % 4 != v:
			x += 1
		spots.append(Vector2i(x, 0))
	spots[variant(1, 3) % 4] = Vector2i(1, 3)   # 1.6: (a stone path's flags go by the spot: the sheet is all of one, where it can be)
	var at := {Vector2i(0, 0): 9, Vector2i(1, 0): 1, Vector2i(2, 0): 3, Vector2i(0, 1): 8, Vector2i(2, 1): 2, Vector2i(0, 2): 12, Vector2i(1, 2): 4,
			Vector2i(2, 2): 6, Vector2i(0, 3): 128, Vector2i(1, 3): 16, Vector2i(2, 3): 64, Vector2i(3, 3): 32}
	for c: Vector2i in at:
		out.blit_rect(source_image(path_tile(defs, kind, Vector2i(1, 3), at[c])), Rect2i(0, 0, TILE, TILE), c * TILE)
	for v in 4:
		out.blit_rect(source_image(path_tile(defs, kind, spots[v], 0)), Rect2i(0, 0, TILE, TILE), SHEET_MIDS[v] * TILE)
	return out


## The tile an artist's sheet gives for `mask`, each quarter from the piece with the right edge there.
static func _path_from(sheet: Image, forest: bool, v: int, mask: int) -> Image:
	if forest:
		return sheet.get_region(Rect2i(Vector2i(mask & 3, (mask & 15) >> 2) * TILE, Vector2i(TILE, TILE)))
	var body := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	for q in 4:
		var right := q % 2 == 1
		var low := q >= 2
		var side := (mask & (2 if right else 8)) != 0
		var up := (mask & (4 if low else 1)) != 0
		var from: Vector2i = SHEET_MIDS[v % 4]
		if side or up:
			from = Vector2i((2 if right else 0) if side else 1, (2 if low else 0) if up else 1)
		elif mask & int([128, 16, 64, 32][q]):
			from = Vector2i(q, 3)
		var qo := Vector2i(8 if right else 0, 8 if low else 0)
		body.blit_rect(sheet, Rect2i(from * TILE + qo, Vector2i(8, 8)), qo)
	return body


## One path tile, 16 x 16 and see-through outside it, for the tile at `p`: `mask` is _mask's
## (a bit per neighbour without a path or a road), in its season (snow over it in winter, as
## on the ground's own earth). Cut once a look, variant, mask and season.
## 0.54.2: `solid` (N 1, E 2, S 4, W 8) names the sides where solid earth (a road, an earth path)
## meets a see-through (trodden) path: it firms up toward them over half a tile, so the desire
## line runs out of the road instead of stopping short at a line.
## 1.6 (stone_path_worn): `wear` (Paths.worn_smooth) is how smooth feet have worn a stone path, 0 to 3.
static func path_tile(defs, kind: String, p: Vector2i, mask: int, season := "summer", solid := 0, wear := 0) -> ImageTexture:
	if not has_sheets():
		return null
	var look := path_look(defs, kind)
	if Assets.has("path:" + kind):   # 1.4: an artist's
		var vm := variant(p.x, p.y) % 4
		var mk := "made path %s %d %d %s %d" % [kind, vm, mask, season, wear]
		if not _cache.has(mk):
			var made := _path_from(Assets.image("path:" + kind), bool(look.get("forest", false)), vm, mask)
			if wear > 0:   # (theirs, worn: less colour in it, and less told apart)
				made.adjust_bcs(1.0 - 0.03 * wear, 1.0 - 0.12 * wear, 1.0 - 0.25 * wear)
			_cache[mk] = _kept(seasonal(made, season))
		return _cache[mk]
	if bool(look.get("forest", false)):
		return _forest_path(look, p, mask, season)
	if String(look.blob) == "stone":
		return _flag_path(p, mask, season, solid, wear)
	var mids: Array = look.mid
	# 1.7: its edge tiles are spots of the pattern too, as a stone path's are (no atlas of the land's to keep
	# small). The seasons but winter leave bare earth as it is, so there the body is made once, its season on
	# it, and a spot only lays its own few pixels over that. Under snow (or greyed) it is four variants.
	var plain := season in ["spring", "summer", "autumn"]
	var v := earth_variant(p, 0 if plain else 1)
	var a: float = float(look.get("alpha", 1.0))
	if a >= 1.0 and String(look.blob) == "dirt":
		solid = 0   # (an earth path is the road's own earth: one tile whatever meets it)
	var mid: Vector2i = mids[v % mids.size()]
	var key := "path %s %d %d %s %d" % [kind, v, mask, season, solid]
	if _cache.has(key):
		return _cache[key]
	if plain:
		var bare := "path body %s %s %d %s %d" % [kind, mid, mask, season, solid]
		if not _cache.has(bare):
			_cache[bare] = seasonal(_path_bare(String(look.blob), mid, mask, a, solid), season)
		var img: Image = (_cache[bare] as Image).duplicate()
		_earth(img, v)
		_cache[key] = _kept(img)
		return _cache[key]
	var body := _path_bare(String(look.blob), mid, mask, a, solid)
	_earth(body, v)
	var tex := _kept(seasonal(body, season))
	_cache[key] = tex
	return tex


## A path's tile in summer, before its spot of the pattern: cut out, and as see-through as its kind is (`a`),
## firmer toward its `solid` sides.
static func _path_bare(blob: String, mid: Vector2i, mask: int, a: float, solid: int) -> Image:
	var b: Dictionary = BLOBS[blob]
	var body := _path_body(b, mid, mask)
	# The blob's pieces carry the ground they were drawn on (grass) outside their rounded edge:
	# keyed out, so the tile's own ground (a forest floor, a meadow) shows there instead.
	var under := _cut(LAND, b.under)
	for y in TILE:
		for x in TILE:
			var c: Color = body.get_pixel(x, y)
			var g: Color = under.get_pixel(x, y)
			if absf(c.r - g.r) + absf(c.g - g.g) + absf(c.b - g.b) < 0.06:
				body.set_pixel(x, y, Color(0, 0, 0, 0))
			elif a < 1.0:
				var k := a
				if solid != 0:   # how near a solid side: 1 at its edge, `a` from half a tile in
					var near := 0
					if solid & 1:
						near = maxi(near, PATH_FIRM - y)
					if solid & 2:
						near = maxi(near, x - (TILE - 1 - PATH_FIRM))
					if solid & 4:
						near = maxi(near, y - (TILE - 1 - PATH_FIRM))
					if solid & 8:
						near = maxi(near, PATH_FIRM - x)
					k = lerpf(a, 1.0, clampf(float(near) / float(PATH_FIRM), 0.0, 1.0))
				body.set_pixel(x, y, Color(c.r, c.g, c.b, c.a * k))
			elif solid != 0 and (y == 0 and solid & 1 or x == TILE - 1 and solid & 2 or y == TILE - 1 and solid & 4 or x == 0 and solid & 8):
				body.set_pixel(x, y, Color(c.r * KERB, c.g * KERB, c.b * KERB, c.a))   # a laid path's kerb where it meets earth
	return body


## 1.7 (assets_in_that_look; the designer, of the cobbled paths: "looks great too. Feel free to continue that
## theme"): trodden earth, a little different from tile to tile, as the cobbles are: pebbles, an old paving
## stone or two half sunk in it, a few blades of grass, and specks where it is trodden darker or dried paler.
## Its variants past the sheet's own are spots of a pattern that comes round only every FLAGS tiles, like the
## cobbles'; the land's own tiles with an edge have the four any bank has (so its atlas stays small). Roads,
## village ground, and earth and trodden paths all take it from here, so they still run together. What each
## variant has on it is worked out once, and then only those pixels are touched.
static func _earth(img: Image, v: int) -> void:
	for d in _earth_lie(v):
		var c := img.get_pixel(d[0], d[1])
		if c.a < 0.5 or c.r < c.b * 1.3 or c.r < c.g * 1.1 or c.r < 0.6:   # (the bank's line, and the grass beyond it)
			continue
		var to: Color = d[2]
		if int(d[3]) == 0 and to.r < 0.9 and c.r < 0.66:
			continue   # (a shadow on a grain dark already would be a roof ridge's brown: tools/check_roof084.gd)
		img.set_pixel(d[0], d[1], Color(c.r * to.r, c.g * to.g, c.b * to.b, c.a) if int(d[3]) == 0 else Color(to, c.a))


## The variant of earth at `p`: a spot of the pattern in the open, one of four at an edge.
static func earth_variant(p: Vector2i, mask: int) -> int:
	return variant(p.x, p.y) & 3 if mask != 0 else VARIANTS + posmod(p.y, FLAGS) * FLAGS + posmod(p.x, FLAGS)


## Whether a terrain's open ground is drawn by that pattern: our own earth, and not an artist's.
static func _patterned(t: Dictionary) -> bool:
	var look := _look(t)
	return String(look.get("blob", "")) == "dirt" and not look.has("made") and made_run("winter:" + look_id(t)) == 0


const EARTH_STONE := Color("a39480")

## [[x, y, colour, 1 as it is or 0 a tint], ...] for variant `v`.
static func _earth_lie(v: int) -> Array:
	var key := "earth lie %d" % v
	if _cache.has(key):
		return _cache[key]
	var at := {}
	var open := v >= VARIANTS
	if open:   # patches, specked and not solid, so one that ends at a tile with an edge has no line down it
		var o := Vector2i((v - VARIANTS) % FLAGS, (v - VARIANTS) / FLAGS) * TILE
		var n := 0.0
		for i in 96:   # (six to a block of four by four, whose lie is asked once)
			var block := Vector2i(i / 6 % 4, i / 24) * 4
			if i % 6 == 0:
				n = _round_noise(o.x + block.x, o.y + block.y, 12, 71)
			if n > 0.38 and n < 0.64:
				continue
			var at_r := _h2(o.x + block.x + i % 6, o.y + block.y, 70) * 16.0
			at[block + Vector2i(int(at_r) % 4, int(at_r) / 4)] = [Color(0.945, 0.94, 0.935) if n <= 0.38 else Color(1.045, 1.045, 1.04), 0]
	for i in 2 + int(_h2(v, 1, 72) * 4.0):   # pebbles, each with its shade
		var p := Vector2i(1 + int(_h2(i, v, 73) * 14.0), 1 + int(_h2(i, v, 74) * 13.0))
		at[p] = [Color(1.12, 1.13, 1.16), 0]
		at[p + Vector2i(0, 1)] = [Color(0.84, 0.82, 0.80), 0]
	if open and _h2(v, 2, 75) < 0.42 or v == 1 or v == 2:   # old paving, half sunk: one stone, or two or three together
		var q: Vector2i = Vector2i(1 + int(_h2(v, 3, 76) * 8.0), 1 + int(_h2(v, 4, 76) * 8.0)) if open else [Vector2i(9, 5), Vector2i(4, 8)][v - 1]
		for i in (1 + int(_h2(v, 5, 76) * 3.0) if open else v):
			var size := Vector2i(2 + int(_h2(v, 6 + i, 77) * 3.0), 2 + int(_h2(v, 9 + i, 77) * 2.0))
			var r := Rect2i(q + [Vector2i(0, 0), Vector2i(4, 1), Vector2i(1, 4)][i], size)
			var tone := 1.01 + 0.02 * _h2(v, i, 78)   # (kept between a stone ridge's two greys: tools/check_roof084.gd)
			for y in size.y:
				for x in size.x:
					if size.x > 2 and (x == 0 or x == size.x - 1) and y == (i + v) % 2 * (size.y - 1):
						continue   # (its corners rounded, above or below)
					var c := EARTH_STONE * (tone + (0.04 if y == 0 else 0.0))
					at[r.position + Vector2i(x, y)] = [Color(c.r, c.g, c.b), 1]
			for x in size.x:
				at[Vector2i(r.position.x + x, r.end.y)] = [Color(0.83, 0.81, 0.79), 0]
	elif open and _h2(v, 2, 75) > 0.84 or v == 3:   # a few blades of grass
		var o := Vector2i(2 + int(_h2(v, 3, 79) * 10.0), 3 + int(_h2(v, 4, 79) * 10.0))
		for b in [[0, 0], [1, 1], [2, 0], [1, -1]]:
			at[o + Vector2i(b[0], b[1])] = [Color("93a04a") if int(b[1]) < 1 else Color("7a8a3c"), 1]
	var out := []
	for p: Vector2i in at:
		if p.x < TILE and p.y < TILE:
			out.append([p.x, p.y, at[p][0], at[p][1]])
	_cache[key] = out
	return out


## A path tile's four quarters, each from the blob's piece with the right edge there (as _terrain_image).
static func _path_body(b: Dictionary, mid: Vector2i, mask: int) -> Image:
	var body := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	var s: Vector2i = b.slice
	var sheet := _sheet(LAND)
	for q in 4:
		var right := q % 2 == 1
		var low := q >= 2
		var side := (mask & (2 if right else 8)) != 0
		var up := (mask & (4 if low else 1)) != 0
		var diag: bool = (mask & int([128, 16, 64, 32][q])) != 0
		var from: Vector2i = mid
		if side and up:
			from = s + Vector2i(2 if right else 0, 2 if low else 0)
		elif side:
			from = s + Vector2i(2 if right else 0, 1)
		elif up:
			from = s + Vector2i(1, 2 if low else 0)
		elif diag:
			from = b[["nw", "ne", "sw", "se"][q]]
		var qo := Vector2i(8 if right else 0, 8 if low else 0)
		body.blit_rect(sheet, Rect2i(from * PITCH + qo, Vector2i(8, 8)), qo)
	return body


## 1.6 (stone_path_varied; the designer: "most ground tiles have some randomness, but stone path is the same
## tile endlessly"; stone_path_worn: "as if it's worn"): a stone path is flags of many shapes and shades, laid
## across its tiles (no seam between two), the same again only every FLAGS tiles; and by how far feet have
## worn it (`wear` 0..3) from rough, with moss in the joints, to grey and smooth. Its edge is the blob's, as it
## was. The flags are cut once a spot of the pattern, a wear, and a season, the edge once a mask, and a tile
## laid together from the two by the engine.
const FLAGS := 6                 # tiles before the pattern comes round
const FLAG_W := 8                # pixels a flag is across, about, and
const FLAG_H := 6                # ...high
const FLAG_NEW := Color(0.67, 0.71, 0.70)
const FLAG_WORN := Color(0.60, 0.61, 0.62)
const MOSS := Color(0.47, 0.58, 0.40)

static func _flag_path(p: Vector2i, mask: int, season: String, solid: int, wear: int) -> ImageTexture:
	var at := Vector2i(posmod(p.x, FLAGS), posmod(p.y, FLAGS))
	var key := "flags %d %d %d %s %d %d" % [at.x, at.y, mask, season, solid, wear]
	if not _cache.has(key):
		var edge: Array = _flag_edge(mask, solid, season)
		var img: Image = edge[0].duplicate()
		img.blit_rect_mask(_flags(at, wear, season), edge[1], Rect2i(0, 0, TILE, TILE), Vector2i.ZERO)
		_cache[key] = _kept(img)
	return _cache[key]


## The edge a mask gives, and where within it the flags go: [picture, mask].
static func _flag_edge(mask: int, solid: int, season: String) -> Array:
	var key := "flag edge %d %d %s" % [mask, solid, season]
	if _cache.has(key):
		return _cache[key]
	var b: Dictionary = BLOBS.stone
	var body := _path_body(b, S0, mask)
	var under := _cut(LAND, b.under)
	var clear := PackedByteArray()
	clear.resize(TILE * TILE)
	for y in TILE:
		for x in TILE:
			var c: Color = body.get_pixel(x, y)
			var g: Color = under.get_pixel(x, y)
			if c.a < 0.5 or absf(c.r - g.r) + absf(c.g - g.g) + absf(c.b - g.b) < 0.06:
				body.set_pixel(x, y, Color(0, 0, 0, 0))
				clear[y * TILE + x] = 1
			elif y == 0 and solid & 1 or x == TILE - 1 and solid & 2 or y == TILE - 1 and solid & 4 or x == 0 and solid & 8:
				body.set_pixel(x, y, Color(c.r * KERB, c.g * KERB, c.b * KERB, c.a))   # its kerb where it meets earth
				clear[y * TILE + x] = 2
	var inner := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	for y in TILE:
		for x in TILE:
			if clear[y * TILE + x] != 0:
				continue
			var rim := false
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q := Vector2i(x, y) + d
				if q.x < 0 or q.y < 0 or q.x >= TILE or q.y >= TILE:
					rim = rim or (q.y < 0 and mask & 1) or (q.x >= TILE and mask & 2) or (q.y >= TILE and mask & 4) or (q.x < 0 and mask & 8)
				elif q / 8 == Vector2i(x, y) / 8:   # (by quarters, as an artist's sheet is put together)
					rim = rim or clear[q.y * TILE + q.x] == 1
			if not rim:
				inner.set_pixel(x, y, Color.WHITE)
	_cache[key] = [seasonal(body, season), inner]
	return _cache[key]


## One spot of the flags' pattern.
static func _flags(at: Vector2i, wear: int, season: String) -> Image:
	var key := "flag spot %d %d %d %s" % [at.x, at.y, wear, season]
	if _cache.has(key):
		return _cache[key]
	var lie: PackedInt32Array = _flag_lie(at)
	var k := float(wear) / 3.0
	var ground := FLAG_NEW.lerp(FLAG_WORN, k)
	var joint := lerpf(0.80, 0.93, k)
	var shade := lerpf(0.11, 0.05, k)
	var lit := lerpf(0.05, 0.02, k)
	var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	for y in TILE:
		for x in TILE:
			var n: int = lie[y * TILE + x]
			var who := n >> 2
			var f := 1.0 + (_h2(who, 3, 61) - 0.5) * 2.0 * shade
			var c := ground
			match n & 3:
				0:
					f = joint
					if wear < 2 and _h2(at.x * TILE + x, at.y * TILE + y, 62) > (0.80 if wear == 0 else 0.93):
						c = MOSS
						f = 1.0
				2:
					f += lit
				_:
					if wear == 0 and _h2(at.x * TILE + x, at.y * TILE + y, 63) > 0.93:
						f -= 0.06   # a chip
			img.set_pixel(x, y, Color(c.r * f, c.g * f, c.b * f))
	_cache[key] = seasonal(img, season)
	return _cache[key]


## One spot of the flags not painted yet this season, painted while the screen has nothing to do, so a paved
## village coming into sight has them ready. False when all are.
static func warm_flags(season: String) -> bool:
	if _flags_warm == season or not has_sheets():
		return false
	for wear in 4:
		for i in FLAGS * FLAGS:
			var at := Vector2i(i % FLAGS, i / FLAGS)
			if not _cache.has("flag spot %d %d %d %s" % [at.x, at.y, wear, season]):
				_flags(at, wear, season)
				return true
	_flags_warm = season
	return false

static var _flags_warm := ""


## Each pixel's flag (x 4) and what of it: 0 the joint round it, 1 its face, 2 its lit edge.
static func _flag_lie(at: Vector2i) -> PackedInt32Array:
	var key := "flag lie %d %d" % [at.x, at.y]
	if _cache.has(key):
		return _cache[key]
	var out := PackedInt32Array()
	out.resize(TILE * TILE)
	var cols := FLAGS * TILE / FLAG_W
	var rows := FLAGS * TILE / FLAG_H
	var o := at * TILE
	for y in TILE:
		var gy := (o.y + y) / FLAG_H
		for x in TILE:
			var gx := (o.x + x) / FLAG_W
			var best := 1e9
			var next := 1e9
			var who := 0
			var from := Vector2.ZERO
			for j in range(gy - 1, gy + 2):
				var row := posmod(j, rows)
				for i in range(gx - 1, gx + 2):
					var id := row * cols + posmod(i, cols)
					var dx: float = o.x + x - (i + 0.5 * (row & 1) + 0.15 + 0.6 * _h2(id, 1, 64)) * FLAG_W
					var dy: float = (o.y + y - (j + 0.25 + 0.5 * _h2(id, 2, 65)) * FLAG_H) * 1.25
					var d := sqrt(dx * dx + dy * dy)
					if d < best:
						next = best
						best = d
						who = id
						from = Vector2(dx, dy)
					elif d < next:
						next = d
			var part := 1
			if next - best < 1.0:
				part = 0
			elif next - best < 2.3 and from.x + from.y < 0.0:
				part = 2
			out[y * TILE + x] = who * 4 + part
	_cache[key] = out
	return out


## 1.6 (soot_and_noise): the soot a working smelter leaves on the ground, one stain for a building `size` tiles
## big, `reach` tiles out from it all round: blackest at its walls, thin and speckled at the edge. (In 2 x 2 clumps.)
static func soot_stain(size: Vector2i, reach: int) -> ImageTexture:
	var key := "soot %s %d" % [size, reach]
	if not _cache.has(key):
		var half := TILE / 2
		var w := (size.x + 2 * reach) * half
		var h := (size.y + 2 * reach) * half
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		var rx := float(reach * half)
		for y in h:
			for x in w:
				var dx := maxf(0.0, maxf(rx - x, x - (w - 1 - rx)))
				var dy := maxf(0.0, maxf(rx - y, y - (h - 1 - rx)))
				var near := 1.0 - sqrt(dx * dx + dy * dy) / rx + 0.35 * (_smooth(x, y, 6.0, 71) - 0.5)
				if near <= 0.0:
					continue
				var a := 0.62 * near
				var speck := _h2(x, y, 72)
				if speck > 0.93:
					a += 0.2   # a cinder
				elif speck < 0.25 * (1.0 - near):
					a = 0.0
				img.set_pixel(x, y, Color(0.12, 0.10, 0.10, clampf(a, 0.0, 0.72)))
		_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


## 1.6 (land_shows_kind): grass kept short by beasts, over the ground's own; `bare` 0 to 3, how much of it is
## eaten down to the earth. The patches run on from tile to tile, and come round every FLAGS tiles.
static func turf_tile(p: Vector2i, bare: int, season := "summer") -> ImageTexture:
	var at := Vector2i(posmod(p.x, FLAGS), posmod(p.y, FLAGS))
	var key := "turf %d %d %d %s" % [at.x, at.y, bare, season]
	if not _cache.has(key):
		var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
		var dirt := _cut(LAND, D0)
		for y in TILE:
			for x in TILE:
				var gx := at.x * TILE + x
				var gy := at.y * TILE + y
				var h := _h2(gx, gy, 73)
				var c := Color(0.60, 0.72, 0.36, 0.45)
				if h > 0.90:
					c = Color(0.70, 0.78, 0.44, 0.75)   # a cropped tuft
				elif h < 0.05:
					c = Color(0.45, 0.58, 0.28, 0.6)
				if bare > 0:
					var e := _round_noise(gx, gy, 12, 74) * 0.7 + _round_noise(gx, gy, 6, 75) * 0.3 + (h - 0.5) * 0.08
					if e > 0.74 - 0.11 * bare:
						c = dirt.get_pixel(x, y)
						c.a = 0.92
				img.set_pixel(x, y, c)
		_cache[key] = _kept(seasonal(img, season))
	return _cache[key]


## 1.6 (land_shows_kind): what has come up by itself, two or three stalks to a tile, over the ground's own:
## stem, leaf, and flower [lit, itself], and how tall it stands. `v` 0 to 3 sets where on the tile.
const WILD_LOOKS := {
	"woundwort": {"stem": "4f7a3a", "leaf": "6a9a4a", "flower": ["d79ad0", "a45fa8"], "tall": 6},
	"woad": {"stem": "5b7f3e", "leaf": "7fa650", "flower": ["ffe96a", "e0bd2e"], "tall": 7},
	"weld": {"stem": "6f8a3c", "leaf": "8aa64a", "flower": ["e9ee9a", "bcc65a"], "tall": 8},
	"madder": {"stem": "3f6a34", "leaf": "5a8a44", "flower": ["c8503c", "8a2c2a"], "tall": 4},
	"field": {"stem": "5b8a40", "leaf": "7cae54", "flower": ["ffffff", "e2574a"], "tall": 4},
	"glow": {"stem": "e4e9dc", "leaf": "9fb8b4", "flower": ["b4fff0", "46b8bc", "2a7f8c"], "tall": 3},
}

static func wild_tile(kind: String, v: int, season := "summer") -> ImageTexture:
	var key := "wild %s %d %s" % [kind, v, season]
	if not _cache.has(key):
		var look: Dictionary = WILD_LOOKS[kind]
		var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
		for k in 2 + v % 2:
			var x := 2 + int(_h2(v * 7 + k, 3, 81) * (TILE - 5))
			var foot := TILE - 2 - int(_h2(k, v * 5 + 1, 82) * (TILE - 4 - int(look.tall)))
			var tall: int = int(look.tall) - int(_h2(k, v, 83) * 2.0)
			for i in tall:
				img.set_pixel(x, foot - i, Color(String(look.stem)))
			if kind == "glow":   # a cap, and its light on the ground
				var cap := foot - tall + 1
				for q in [[-1, -2, 0], [0, -2, 0], [1, -2, 1], [-2, -1, 1], [-1, -1, 0], [0, -1, 1], [1, -1, 1], [2, -1, 2], [-2, 0, 2], [-1, 0, 2], [1, 0, 2], [2, 0, 2]]:
					img.set_pixel(clampi(x + q[0], 0, TILE - 1), maxi(0, cap + q[1]), Color(String(look.flower[q[2]])))
				for dx in [-2, -1, 1, 2]:
					img.set_pixel(clampi(x + dx, 0, TILE - 1), foot, Color(String(look.flower[0]), 0.4))
				continue
			img.set_pixel(x - 1, foot - 1, Color(String(look.leaf)))
			img.set_pixel(x + 1, foot - (2 if tall > 3 else 1), Color(String(look.leaf)))
			var top := foot - tall
			if kind == "field":
				img.set_pixel(x, top, Color(String(look.flower[(v + k) % 2])))
				img.set_pixel(x + 1, top, Color(String(look.flower[(v + k) % 2])).darkened(0.12))
				continue
			for i in maxi(2, tall / 2 + 1):   # (a head of small flowers, a pixel at its tip and three across below)
				img.set_pixel(x, top + i, Color(String(look.flower[i % 2])))
				if i > 0:
					img.set_pixel(x - 1, top + i, Color(String(look.flower[(i + 1) % 2])))
					img.set_pixel(x + 1, top + i, Color(String(look.flower[1])))
		_cache[key] = _kept(seasonal(img, season))
	return _cache[key]


## _smooth's noise, in lumps `size` pixels across (a divisor of the pattern), the same again every FLAGS tiles.
static func _round_noise(x: int, y: int, size: int, salt: int) -> float:
	var n := FLAGS * TILE / size
	var i := x / size
	var j := y / size
	var u := smoothstep(0.0, 1.0, float(x % size) / size)
	var v := smoothstep(0.0, 1.0, float(y % size) / size)
	var i1 := (i + 1) % n
	var j1 := (j + 1) % n
	return lerpf(lerpf(_h2(i, j, salt), _h2(i1, j, salt), u), lerpf(_h2(i, j1, salt), _h2(i1, j1, salt), u), v)


## 0.95: a forest path's tile: the forest floor, whole (it hides the ground under it), with a narrow
## track of trodden earth from the middle out to each side that has a path beside it (`mask`: a bit
## for a side without one), wandering a pixel by the tile's variant, its edges ragged, leaves on it.
## Unlike the forest floor beside it, and unlike an earth path's broad brown.
const TRACK_HALF := 2

static func _forest_path(look: Dictionary, p: Vector2i, mask: int, season: String) -> ImageTexture:
	var mids: Array = look.mid
	var v: int = variant(p.x, p.y) % mids.size()
	var key := "forest path %d %d %s" % [v, mask & 15, season]
	if _cache.has(key):
		return _cache[key]
	var img := _cut(LAND, FLOOR)
	var dirt := _cut(LAND, mids[v])
	var c := 7 + v % 3
	var sides := [(mask & 1) == 0, (mask & 2) == 0, (mask & 4) == 0, (mask & 8) == 0]   # N E S W joined
	for y in TILE:
		for x in TILE:
			var dx := absi(x - c)
			var dy := absi(y - c)
			var d := 99
			if dx <= TRACK_HALF + 1 and dy <= TRACK_HALF + 1:
				d = maxi(dx, dy) - 1
			if sides[0] and y <= c:
				d = mini(d, dx)
			if sides[2] and y >= c:
				d = mini(d, dx)
			if sides[3] and x <= c:
				d = mini(d, dy)
			if sides[1] and x >= c:
				d = mini(d, dy)
			var hh := _h2(x, y, 95 + v)
			if d < TRACK_HALF or (d == TRACK_HALF and hh > 0.45):
				var col := dirt.get_pixel(x, y)
				if hh > 0.9:
					col = col.darkened(0.25)   # a leaf, a root
				img.set_pixel(x, y, col)
	var tex := _kept(seasonal(img, season))
	_cache[key] = tex
	return tex


const PATH_FIRM := 8   # 0.54.2: pixels over which a trodden path firms up to meet solid earth
const KERB := 0.8      # 0.54.2: a stone path's edge where it meets earth, darkened by this


## 0.54.2: a tile of the map's own banked earth (a road, village earth) at `p` drawn again with
## `mask` (a path beside it counted as more of it, so no bank toward the path), in its season:
## the map view lays it over the terrain's tile. Cut once a terrain, variant, mask and season.
static func joined_tile(defs, map, p: Vector2i, mask: int, season := "summer") -> ImageTexture:
	if not has_sheets():
		return null
	var t: int = map.cells[p.y * map.width + p.x]
	var look := _look(defs.get_def("terrain", map.terrain_ids[t]))
	if not look.has("blob"):
		return null
	var v := variant(p.x, p.y)
	if mask != 0:
		v &= 3   # (as `plan` picks a banked tile's variant)
	elif _patterned(defs.get_def("terrain", map.terrain_ids[t])):
		v = earth_variant(p, 0)   # 1.7
	var key := "joined %d %d %d %s" % [t, v, mask, season]
	if not _cache.has(key):
		_cache[key] = _kept(seasonal(_terrain_image(look, v, mask), season))
	return _cache[key]


## 1.0 (perf_final: Hearthfold drew ~450 of its ~670 draw calls a frame in its paths, a texture a
## tile): the image a path, forest path, or joined road tile was made from, kept beside its texture
## so the map view can copy it into one atlas and draw the whole layer from a single texture.
static var _src := {}   # ImageTexture -> Image

static func _kept(img: Image) -> ImageTexture:
	var tex := ImageTexture.create_from_image(img)
	_src[tex] = img
	return tex


## The image `tex` was made from (null for a texture not made by `_kept`).
static func source_image(tex) -> Image:
	return _src.get(tex)


## A path's picture for a button: a tile of grass with a run of the path down it.
static func path_picture(defs, kind: String) -> ImageTexture:
	var key := "path picture " + kind
	if _cache.has(key):
		return _cache[key]
	if not has_sheets():
		return null
	var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	_layer(img, Vector2i.ZERO, G0)
	var run: ImageTexture = path_tile(defs, kind, Vector2i(1, 3), 2 | 8)
	img.blend_rect(run.get_image(), Rect2i(0, 0, TILE, TILE), Vector2i.ZERO)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


## Redraws the map's own tiles for the season: every SHOWS look whose process is in
## `out_of_season` loses what it shows, the others get it back. Cheap (a few tiles of the
## atlas), so the map calls it whenever the season's list changes.
## 0.42 (start-up: the season's recolouring of the whole atlas is ~1 s on the dev PC, in one frame
## of the loading screen): with `cache_dir`, the dressed atlas is kept as a PNG keyed by the
## game's version, the data's fingerprint, the season and what's out of season, the atlas's
## banked tiles and this file's ART_VERSION; a later start loads it instead. Bump ART_VERSION
## when a change here alters how the land is drawn without a version or data change.
const ART_VERSION := 12   # 0.43: autumn trees without their blue-green; 3 (0.54.2): ore veined; 4 (1.3): spoil drawn as pits; 5 (1.3): pits scarred, on rubble; 6 (1.3): rubble and pits show under snow; 7 (1.3.2): dead reeds, and pits in winter; 12 (1.7): earth varied


static func dress(ts: TileSet, defs, out_of_season: Array, season := "summer", cache_dir := "") -> void:
	if ts == null or not has_sheets() or ts.get_source_count() == 0:
		return
	var src := ts.get_source(0) as TileSetAtlasSource
	var tex := src.texture as ImageTexture
	if tex == null or not ts.has_meta("img"):
		return
	if not ts.has_meta("base"):
		ts.set_meta("base", (ts.get_meta("img") as Image).duplicate())
	# 0.86: the grey's band is a cheap pass over the season's image, kept on the tile set (and the disk
	# cache holds the season without it), so walking toward a hollow village re-greys (~3 ms on the dev PC)
	# rather than recolouring the season (~180 ms).
	var band := int(season.get_slice("~", 1)) if season.contains("~") else 0
	var plain := season.get_slice("~", 0)
	var kept_key := "%s|%s|%s" % [plain, str(out_of_season), str(ts.get_meta("extra", []))]
	if ts.get_meta("seasoned_key", "") == kept_key and ts.has_meta("seasoned"):
		_show_dressed(ts, tex, ts.get_meta("seasoned"), kept_key, band)
		return
	var cache_path := ""
	if cache_dir != "":
		var key := "%s|%s|%s|%s|%s|%d%s" % [String(ProjectSettings.get_setting("application/config/version", "")), String(defs.fingerprint),
				plain, str(out_of_season), str(ts.get_meta("extra", [])), ART_VERSION, Assets.stamp()]
		cache_path = cache_dir.path_join("atlas_%s.png" % key.sha256_text().substr(0, 24))
		if FileAccess.file_exists(cache_path):
			var cached := Image.load_from_file(cache_path)
			if cached != null and cached.get_size() == (ts.get_meta("base") as Image).get_size():
				if cached.get_format() != (ts.get_meta("base") as Image).get_format():
					cached.convert((ts.get_meta("base") as Image).get_format())
				_show_dressed(ts, tex, cached, kept_key, band)
				return
	var img: Image = (ts.get_meta("base") as Image).duplicate()   # 0.31+: from the pristine atlas each time, then the season
	var ids: Array = defs.ids("terrain")
	for i in ids.size():
		var look := _look(defs.get_def("terrain", ids[i]))
		var lid := look_id(defs.get_def("terrain", ids[i]))
		if not SHOWS.has(lid) or look.is_empty():
			continue
		var sh: Dictionary = SHOWS[lid]
		var off: bool = String(sh.by) in out_of_season
		for v in VARIANTS:
			if sh.has("only") and not v in sh.only:
				continue
			var tile := _terrain_image({"v": sh.v}, v, 0) if off else _terrain_image(look, v, 0)
			if off and sh.get("seasons", {}).has(plain):   # 1.5: a fruit tree in blossom, or bare
				tile = _terrain_image({"v": sh.seasons[plain]}, v, 0)
			if off and sh.get("withers", false):
				tile = _withered(look, v, 0)
			img.blit_rect(tile, Rect2i(0, 0, TILE, TILE), Vector2i(v * TILE, i * TILE))
		if off and sh.get("withers", false) and ts.has_meta("extra"):   # the banked ones too (a reed bed's edges)
			var extra: Array = ts.get_meta("extra")
			for k in extra.size():
				if int(extra[k][0]) != i:
					continue
				var tile := _withered(look, int(extra[k][1]), int(extra[k][2]))
				img.blit_rect(tile, Rect2i(0, 0, TILE, TILE), Vector2i((k % VARIANTS) * TILE, (ids.size() + k / VARIANTS) * TILE))
	img = _seasonal(img, plain)
	if plain == "winter" and not Assets.rows().is_empty():
		_made_winter(img, defs)
	_show_dressed(ts, tex, img, kept_key, band)
	if cache_path != "":
		DirAccess.make_dir_recursive_absolute(cache_dir)
		img.save_png(cache_path)


## 1.4: the ground an artist made for winter ("winter:<look>:<variant>"), in place of ours under snow;
## its edges are still ours, as in the other seasons.
static func _made_winter(img: Image, defs) -> void:
	var ids: Array = defs.ids("terrain")
	for i in ids.size():
		var lid := look_id(defs.get_def("terrain", ids[i]))
		var n := made_run("winter:" + lid)
		for v in (VARIANTS if n > 0 else 0):
			img.blit_rect(Assets.image("winter:%s:%d" % [lid, v % n]), Rect2i(0, 0, TILE, TILE), Vector2i(v * TILE, i * TILE))


## How many of a ground's tiles an artist has made, counted from the first ("terrain:grass" -> 2 for :0 and
## :1): past them it goes round again from the first.
static func made_run(ground: String) -> int:
	var n := 0
	while n < VARIANTS and Assets.has("%s:%d" % [ground, n]):
		n += 1
	return n


static func _show_dressed(ts: TileSet, tex: ImageTexture, seasoned: Image, kept_key: String, band: int) -> void:
	ts.set_meta("seasoned", seasoned)
	ts.set_meta("seasoned_key", kept_key)
	var img := hollowed(seasoned, band)
	ts.set_meta("img", img)
	tex.update(img)


## Reeds out of season: the plants dead straw-brown. 1.3.2 (reeds_in_winter; the designer: "the winter
## tiles for reeds etc look a bit weird"): the plants only, so the bank keeps its own ground (it takes the
## season's colours like any other); no lily pads (browned, they read as stones); and the stalks marked as
## broken stone is (`_worked`), so snow dusts them and doesn't wash them out.
static func _withered(look: Dictionary, v: int, mask: int) -> Image:
	var layers: Array = look.v[v % look.v.size()]
	var water := look.duplicate()
	water["v"] = [[layers[0]]]
	var reeds := look.duplicate()
	reeds["v"] = [layers.filter(func(l): return not (l is Vector2i and l == LILY))]
	var bare := _terrain_image(water, 0, mask)
	var out := _terrain_image(reeds, 0, mask)
	for y in out.get_height():
		for x in out.get_width():
			var c: Color = out.get_pixel(x, y)
			if c.is_equal_approx(bare.get_pixel(x, y)):
				continue
			if c.g > c.r * 1.05 and c.g > c.b * 1.05:
				var lum: float = 0.3 * c.r + 0.59 * c.g + 0.11 * c.b
				c = Color(0.5 + lum * 0.45, 0.38 + lum * 0.4, 0.2 + lum * 0.2, c.a)
			out.set_pixel(x, y, _worked(c))
	return out


## 0.31+ (playtest: "tilesets for seasons would be awesome... snowdrifts... PRIORITISE THIS"):
## the land recoloured for the season, pixel by pixel, from the summer atlas. Leaves (dark
## greens) turn orange, red and gold in autumn, and grass goes to straw; in winter snow lies
## in drifts over grass, earth and paths (patchy, so the ground shows through), caps the
## trees and the rocks, and the water freezes pale with glints; in spring the trees are
## brighter and blossom here and there. Summer is the atlas as drawn. Positions are hashed,
## so it's the same every time; cached per image and season.
static var _season_cache := {}

static func _h2(x: int, y: int, salt: int) -> float:
	var h := ((x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 0xffff) / 65535.0


## Smooth value noise, 0..1, cells `size` pixels across (bilinear between hashed corners).
static func _smooth(x: int, y: int, size: float, salt: int) -> float:
	var fx := float(x) / size
	var fy := float(y) / size
	var x0 := int(floor(fx))
	var y0 := int(floor(fy))
	var tx := fx - x0
	var ty := fy - y0
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var a := lerpf(_h2(x0, y0, salt), _h2(x0 + 1, y0, salt), tx)
	var b := lerpf(_h2(x0, y0 + 1, salt), _h2(x0 + 1, y0 + 1, salt), tx)
	return lerpf(a, b, ty)


## 0.86 (sim/systems/hollow.gd): a season may carry the land's grey round the player as a
## suffix, "winter~2" (bands 1..4 of Hollow.view_band): the season's colours first, then drained
## toward a cold ash grey by the band (`hollowed`). Every cache that keys on the season keys on
## the band with it, so the map redraws only when the band changes.
const HOLLOW_GREY := 0.8   # how far the colour is drained at band 4


static func seasonal(base: Image, season: String) -> Image:
	if season.contains("~"):
		return hollowed(_seasonal(base, season.get_slice("~", 0)), int(season.get_slice("~", 1)))
	return _seasonal(base, season)


## The land's grey: the colour drained toward ash and the land a little dimmed, by `band` of 4.
## Engine-side (`Image.adjust_bcs`, ~1 ms on the dev PC): a per-pixel pass in script was 40-60 ms,
## a hitch each time the band changed on the walk toward a hollow village.
static func hollowed(base: Image, band: int) -> Image:
	if band <= 0:
		return base
	var img := base.duplicate()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var k := HOLLOW_GREY * clampf(float(band) / 4.0, 0.0, 1.0)
	img.adjust_bcs(1.0 - 0.15 * k, 1.0, 1.0 - k)
	return img


static func _seasonal(base: Image, season: String) -> Image:
	if season == "summer" or season == "":
		return base
	var img := base.duplicate()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var data: PackedByteArray = img.get_data()
	var snow := Color(0.93, 0.95, 0.99)
	for y in h:
		for x in w:
			var i := (y * w + x) * 4
			var a := data[i + 3]
			if a == 0:
				continue
			var r := data[i] / 255.0
			var g := data[i + 1] / 255.0
			var b := data[i + 2] / 255.0
			if a == HELD_A and season != "winter":
				data[i + 3] = 255
				continue
			if a == WORKED_A or a == HELD_A:   # 1.3 (rubble_in_snow): broken stone and a dug pit, marked by `_worked`
				data[i + 3] = 255
				if season == "winter":   # only a dusting: a stone's lit top, here and there
					var wc := Color(r, g, b).lerp(Color(0.93, 0.95, 0.99), 0.55 if _h2(x >> 1, y >> 1, 7) > 0.82 else 0.08)
					data[i] = clampi(roundi(wc.r * 255.0), 0, 255)
					data[i + 1] = clampi(roundi(wc.g * 255.0), 0, 255)
					data[i + 2] = clampi(roundi(wc.b * 255.0), 0, 255)
					continue
			var lum := 0.3 * r + 0.59 * g + 0.11 * b
			if a == PIT_A:   # 1.3.2 (pit_in_winter): snow on the tops of a pit's stones; the gaps, the walls, and the rim stay dark
				data[i + 3] = 255
				if season == "winter":
					var pc := Color(r, g, b).lerp(snow, 0.8 * smoothstep(0.46, 0.66, lum))
					data[i] = clampi(roundi(pc.r * 255.0), 0, 255)
					data[i + 1] = clampi(roundi(pc.g * 255.0), 0, 255)
					data[i + 2] = clampi(roundi(pc.b * 255.0), 0, 255)
					continue
			var green := g > r * 1.05 and g > b * 1.05
			var leaf := green and b > r   # tree canopies are blue-green; grass is yellow-green
			var water := b > r * 1.15 and b >= g * 0.95
			var earth := r > b * 1.15 and r >= g * 0.9
			var grey := absf(r - g) < 0.06 and absf(g - b) < 0.06
			var n1 := _h2(x, y, 1)
			# Small features only: an atlas tile sits beside any other on the map, so anything
			# wider than a few pixels would show the tiles' seams.
			var drift := _h2(x >> 1, y >> 1, 2)   # 2 x 2 clumps: a fallen leaf, a tuft through the snow
			var c := Color(r, g, b)
			match season:
				"autumn":
					if leaf:   # leaves
						var pick := _h2(x >> 1, y >> 1, 4)
						var to := Color(0.86, 0.5, 0.17) if pick < 0.45 else (Color(0.74, 0.22, 0.14) if pick < 0.7 else (Color(0.88, 0.74, 0.25) if pick < 0.9 else Color(0.5, 0.3, 0.14)))   # 0.43 (playtest: "the blue in the autumn tree tiles looks weird"): the last tenth was left its summer blue-green; now brown, and less of the green kept under every colour
						c = c.lerp(to, 0.84) * (0.75 + lum)
					elif green:   # grass to straw, with russet patches of fallen leaves
						c = c.lerp(Color(0.74, 0.64, 0.34), 0.45)
						if drift < 0.05:
							c = c.lerp(Color(0.74, 0.38, 0.16), 0.65) if n1 < 0.6 else c.lerp(Color(0.86, 0.62, 0.2), 0.6)   # fallen leaves
				"winter":
					if water:
						c = c.lerp(Color(0.74, 0.86, 0.96), 0.6)
						if n1 > 0.94:
							c = snow
					elif leaf:   # trees: snow on the lit side of each canopy, the shade dark and evergreen
						c = snow * (0.9 + 0.1 * n1) if lum > 0.46 else c.lerp(Color(0.16, 0.28, 0.25), 0.55)
					elif earth:   # paths and bare earth: trodden snow, the way still plain
						c = snow * (0.95 + 0.05 * n1) if drift > 0.74 else c.lerp(Color(0.86, 0.85, 0.84), 0.62)   # 1.3.2 (old_road): snow lying on it too, not bare brown
					elif green:   # grass: deep snow, the odd tuft or hollow showing through
						if drift > 0.04:
							c = snow * (0.95 + 0.05 * n1)
						elif lum < 0.42:
							c = c.lerp(Color(0.3, 0.36, 0.32), 0.5)   # tufts poking through
						else:
							c = c.lerp(Color(0.72, 0.74, 0.7), 0.55)
					elif grey:   # rock: frosted, snow on its tops
						c = snow if drift > 0.62 else c.lerp(snow, 0.35)
				"dry":   # 1.0 (climate_rows): the equator's parched summer, for the world map's pictures only
					if leaf:   # canopies dusty olive
						c = c.lerp(Color(0.58, 0.55, 0.24), 0.5)
					elif green:   # grass sun-baked to straw, with bare cracked patches
						c = c.lerp(Color(0.86, 0.72, 0.38), 0.72)
						if drift < 0.06:
							c = c.lerp(Color(0.72, 0.52, 0.3), 0.6)
					elif earth:
						c = c.lerp(Color(0.9, 0.76, 0.5), 0.45)
				"spring":
					if leaf:
						c = c.lerp(Color(0.5, 0.78, 0.36), 0.25)
						if n1 > 0.965:
							c = Color(0.98, 0.78, 0.86) if _h2(x, y, 5) < 0.6 else Color(0.99, 0.97, 0.94)
					elif green:
						c = c.lerp(Color(0.62, 0.84, 0.4), 0.2)
			data[i] = clampi(roundi(c.r * 255.0), 0, 255)
			data[i + 1] = clampi(roundi(c.g * 255.0), 0, 255)
			data[i + 2] = clampi(roundi(c.b * 255.0), 0, 255)
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)


## Snow on whatever's uppermost of a sprite (a roof, a fence, a stump): in winter, each
## opaque pixel with open air above it, and the one below that, turn to snow. Cached.
## 0.54.1: `roofed` false (a look with "snow": "tops": the quarry's poles and stacked blocks,
## the market stall's awning) lays snow only on the tops, not in patches over the upper part
## as on a roof.
static func snowcapped(tex: Texture2D, roofed := true) -> Texture2D:
	if tex == null:
		return tex
	var key := "snowcap %d %s" % [tex.get_instance_id(), roofed]
	if _season_cache.has(key):
		return _season_cache[key]
	var img := tex.get_image()
	if img == null:
		return tex
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var out := img.duplicate()
	var snow := Color(0.94, 0.96, 1.0)
	var roof_rows := int(img.get_height() * 0.45)
	for x in img.get_width():
		var depth := 0   # pixels of snow laid down this column from its top surface
		for y in img.get_height():
			var px := img.get_pixel(x, y)
			if px.a < 0.5:
				depth = 0
				continue
			var lum := 0.3 * px.r + 0.59 * px.g + 0.11 * px.b
			var top := y == 0 or img.get_pixel(x, y - 1).a < 0.5
			if top:
				depth = 3 + int(_h2(x, y, 6) * 2.0)
			# Snow lies thick on the uppermost pixels, and over a roof (the upper part of a
			# building, warm and dark), in soft patches.
			if depth > 0:
				out.set_pixel(x, y, snow.darkened(0.05 * (3 - depth)) if depth < 3 else snow)
				depth -= 1
			elif roofed and y < roof_rows and px.r >= px.g and px.g >= px.b and lum < 0.62 and _smooth(x, y, 4.0, 8) > 0.3:
				out.set_pixel(x, y, snow.darkened(0.04 * _smooth(x, y, 3.0, 9)))
	var t := ImageTexture.create_from_image(out)
	_season_cache[key] = t
	return t


## 0.43 (playtest: "make ruins bigger... the size of huts or stone huts so I can stand in the
## ruins and not just beside them"): a ruin is a hut's footprint with its roof gone: broken
## walls round a floor you can walk onto, in the hut's three-quarter view (a wall along the
## back and the front shows its top and its face; the sides show their tops), a gap for the
## door. `style` "plaster" takes the hut's plaster and timber (a farmstead, a lodge, a
## healer's hut: charred beams and broken roof tiles on the floor), "stone" the stone
## house's greys (the old ruins, the mill, the tower, the mason's). Hashed, never random.
const RUIN_PLASTER := {"cap": "e6dabf", "face": "d9caa9", "shade": "b4a78c", "dark": "908570", "floor": "9c8361", "joint": "7d6849"}
const RUIN_TIMBER := {"cap": "9a7a52", "face": "7a5c3c", "shade": "5e452c", "dark": "3e2c1b", "floor": "7d6b4d", "joint": "5f5139"}   # 0.47: a fallen timber building (systems/wear.gd)
const RUIN_STONE := {"cap": "b8b8b1", "face": "a3a39c", "shade": "7f7f78", "dark": "62625d", "floor": "8f8a7e", "joint": "6c685e"}

## 0.95: a cairn, pixel by pixel: a heap of grey stones, the big ones at the foot, a small capstone,
## lichen on a few, a dark line under each; one that still holds something (`holds`) has a pale blue
## gleam in the chinks, one opened its capstone off at its foot.
const CAIRN_STONES := [[3, 13, 4, 2], [8, 13, 5, 2], [5, 10, 4, 3], [9, 10, 3, 3], [6, 7, 4, 3], [7, 4, 3, 3]]

## 0.96 (systems/snares.gd): a snare, pixel by pixel, small on its tile: a springy pole bent over
## from a peg, a rope noose hanging from its tip. Set: the pole bowed, the noose open on the ground.
## Sprung: the pole straight up, the noose drawn tight; with a catch ("rabbit") a small grey-brown
## rabbit hangs in it; broken ("broke"): the pole snapped, lying in two.
static func snare_image(state := "set") -> Image:
	var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	var wood := Color("8a6a3a")
	var dark := Color("5a4022")
	var rope := Color("d8c48e")
	var peg := Color("6b5030")
	img.fill_rect(Rect2i(3, 14, 10, 1), Color(0, 0, 0, 0.22))   # its shadow
	img.fill_rect(Rect2i(4, 11, 1, 4), peg)                      # the peg it springs from
	img.set_pixel(4, 10, dark)
	match state:
		"set":
			for i in 7:   # the pole bowed over toward the noose
				var x := 4 + i
				var y := 10 - int(round(sin(float(i) / 6.0 * PI) * 4.0))
				img.set_pixel(x, y, wood)
				img.set_pixel(x, y + 1, dark)
			for q in [Vector2i(10, 11), Vector2i(10, 12), Vector2i(9, 13), Vector2i(11, 13), Vector2i(10, 14), Vector2i(12, 14), Vector2i(8, 14)]:
				img.set_pixel(q.x, q.y, rope)   # the noose laid open
		"broke":
			img.fill_rect(Rect2i(5, 13, 4, 1), wood)   # snapped: two lengths on the ground
			img.fill_rect(Rect2i(9, 12, 4, 1), wood)
			img.set_pixel(9, 13, dark)
			img.set_pixel(12, 13, rope)
			img.set_pixel(13, 14, rope)
		_:
			for y in range(2, 11):   # sprung: the pole straight up
				img.set_pixel(4, y, wood)
				img.set_pixel(5, y, dark)
			for x in range(5, 9):
				img.set_pixel(x, 2, rope)
			for y in range(3, 8):
				img.set_pixel(8, y, rope)   # the noose drawn up
			if state == "rabbit":
				var fur := Color("8f8170")
				var pale := Color("cfc4b0")
				img.fill_rect(Rect2i(7, 8, 3, 5), fur)       # hanging by the neck
				img.fill_rect(Rect2i(6, 9, 1, 3), fur)
				img.set_pixel(7, 7, fur)
				img.set_pixel(9, 7, fur)                      # the ears
				img.set_pixel(8, 12, pale)                    # the tail
				img.set_pixel(7, 13, fur)
				img.set_pixel(9, 13, fur)                     # the hind legs
				img.set_pixel(9, 9, Color("2a2420"))          # the eye
			else:
				img.set_pixel(8, 8, rope)                     # empty, swinging
	return img


static var _snare_tex := {}

## The map's picture of a snare in `state` (Snares.state), made once.
static func snare(state: String) -> ImageTexture:
	if not _snare_tex.has(state):
		_snare_tex[state] = ImageTexture.create_from_image(snare_image(state))
	return _snare_tex[state]


## 1.1 (hf_fish_traps, systems/snares.gd): a fish trap, pixel by pixel: a woven basket of withies
## lying on its side at the water's edge, its funnel mouth dark, a stake through it, a ripple at its
## foot. Holding fish ("fish"): a silver tail at the mouth; emptied by an otter or spoiled: the mouth
## bare and a wet mark beside; broken ("broke"): the weave burst, staves splayed.
static func fish_trap_image(state := "set") -> Image:
	var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	var withy := Color("b09458")
	var dark := Color("6e5630")
	var mouth := Color("2e2618")
	var stake := Color("5a4022")
	var ripple := Color(0.75, 0.88, 0.95, 0.7)
	img.fill_rect(Rect2i(2, 13, 12, 1), Color(0, 0, 0, 0.22))   # its shadow
	img.fill_rect(Rect2i(3, 14, 10, 1), ripple)                  # the water lapping at its foot
	if state == "broke":
		for i in 5:   # the staves splayed, the weave burst open
			img.set_pixel(3 + i * 2, 12 - (i % 2), withy)
			img.set_pixel(3 + i * 2, 13 - (i % 2), dark)
		img.fill_rect(Rect2i(5, 10, 4, 1), withy)
		img.set_pixel(10, 9, withy)
		img.fill_rect(Rect2i(8, 4, 1, 8), stake)
		return img
	for y in range(7, 13):   # the basket on its side: a barrel of withies narrowing to the tail
		var half := 3 if y in [7, 12] else 4
		for x in range(3, 13):
			var w := half - (1 if x > 10 else 0)
			if absi(y - 9) > w and absi(y - 10) > w:
				continue
			img.set_pixel(x, y, withy if (x + y) % 2 == 0 else dark)
	for y in range(8, 12):   # the hoops round it
		img.set_pixel(6, y, dark)
		img.set_pixel(10, y, dark)
	img.fill_rect(Rect2i(3, 8, 2, 4), mouth)                     # the funnel mouth, dark
	img.fill_rect(Rect2i(8, 4, 1, 4), stake)                     # the stake through it
	img.set_pixel(8, 3, dark)
	match state:
		"fish":
			var silver := Color("c9d3dc")
			var scale := Color("8fa0ae")
			img.fill_rect(Rect2i(1, 9, 3, 2), silver)            # a fish's tail out of the mouth
			img.set_pixel(0, 8, scale)
			img.set_pixel(0, 11, scale)
			img.set_pixel(2, 9, scale)
		"otter", "spoiled", "fox":
			img.fill_rect(Rect2i(1, 12, 2, 1), Color(0.3, 0.26, 0.2, 0.6))   # a wet mark where it was had
	return img


static var _fish_trap_tex := {}

## The map's picture of a fish trap in `state`, made once.
static func fish_trap(state: String) -> ImageTexture:
	if not _fish_trap_tex.has(state):
		_fish_trap_tex[state] = ImageTexture.create_from_image(fish_trap_image(state))
	return _fish_trap_tex[state]


## 1.1: a trap of `type` (a snare or a fish trap) in `state`.
static func trap(type: String, state: String) -> ImageTexture:
	return fish_trap(state) if type == "fish_trap" else snare(state)


static func _cairn_image(holds := true) -> Image:
	var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	var face := Color("9a968c")
	var top := Color("bdb8ac")
	var dark := Color("4e4b45")
	var moss := Color("6f8a4a")
	var gleam := Color("bfeaff")
	img.fill_rect(Rect2i(2, 15, 12, 1), Color(0, 0, 0, 0.28))   # its shadow
	var n := CAIRN_STONES.size() if holds else CAIRN_STONES.size() - 1
	for k in n:
		var st: Array = CAIRN_STONES[k]
		var r := Rect2i(int(st[0]), int(st[1]), int(st[2]), int(st[3]))
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var corner := (x == r.position.x or x == r.end.x - 1) and (y == r.position.y or y == r.end.y - 1)
				if corner:
					continue
				var col := top if y == r.position.y else face
				if _h2(x, y, 31 + k) > 0.85:
					col = moss
				img.set_pixel(x, y, col)
		for x in range(r.position.x + 1, r.end.x - 1):
			img.set_pixel(x, r.end.y - 1 if r.size.y > 2 else r.end.y - 1, dark if r.size.y > 2 else face.darkened(0.3))
	if holds:
		for q in [Vector2i(8, 10), Vector2i(7, 12), Vector2i(9, 7)]:
			img.set_pixel(q.x, q.y, gleam)
	else:
		img.fill_rect(Rect2i(12, 14, 3, 2), face)   # the capstone off, at its foot
		img.set_pixel(12, 14, top)
	return img


static func _ruin_image(w: int, h: int, style := "stone", salt := 0) -> Image:
	var pal: Dictionary = RUIN_PLASTER if style == "plaster" else (RUIN_TIMBER if style == "timber" else RUIN_STONE)
	var cap := Color(String(pal.cap))
	var face := Color(String(pal.face))
	var shade := Color(String(pal.shade))
	var dark := Color(String(pal.dark))
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	# The floor: flagstones (or trodden earth) with joints, cracks and weeds coming through.
	var floor_c := Color(String(pal.floor))
	var joint := Color(String(pal.joint))
	for y in range(5, h - 3):
		for x in range(3, w - 3):
			var c := floor_c.darkened(0.08 * _h2(x >> 2, y >> 2, 40 + salt))
			if style == "stone" and (y % 7 == 0 or (x + (y / 7) * 3) % 8 == 0):
				c = joint
			img.set_pixel(x, y, c)
	for k in 18:   # weeds and moss through the floor
		var x := 5 + int(_h2(k, 1, 41 + salt) * float(w - 10))
		var y := 9 + int(_h2(k, 2, 42 + salt) * float(h - 16))
		img.set_pixel(x, y, Color("6f9e3c"))
		img.set_pixel(x, y - 1, Color("86b84a"))
		if k % 3 == 0:
			img.set_pixel(x + 1, y, Color("5f8f3d"))
	# The walls, broken: [x0, x1) runs along the back and the front, each with its height.
	var face_h := 7
	var back_y := 2
	var x := 2
	while x < w - 2:   # the back wall: a top and a face, broken to stubs of different heights
		var run := 4 + int(_h2(x, 3, 43 + salt) * 6.0)
		var stand := 2 + int(_h2(x, 4, 44 + salt) * float(face_h))
		if _h2(x, 5, 45 + salt) < 0.22:
			stand = 0   # fallen right down
		if stand > 0:
			_wall_run(img, x, mini(x + run, w - 2), back_y + face_h - stand, stand, cap, face, shade, dark)
		x += run
	for side in [2, w - 5]:   # the side walls: their tops, broken in places
		var y := back_y + 2
		while y < h - 9:
			var run := 4 + int(_h2(side, y, 46 + salt) * 8.0)
			if _h2(y, side, 47 + salt) > 0.25:
				img.fill_rect(Rect2i(side, y, 3, mini(run, h - 9 - y)), cap)
				img.fill_rect(Rect2i(side + 2, y, 1, mini(run, h - 9 - y)), shade)
			y += run
	var front_y := h - 9
	var door := Rect2i(w / 2 - 6, front_y, 12, 9)
	x = 2
	while x < w - 2:   # the front wall: lower, with the doorway's gap
		var run := 3 + int(_h2(x, 6, 48 + salt) * 6.0)
		var x1 := mini(x + run, w - 2)
		var stand := 2 + int(_h2(x, 7, 49 + salt) * 4.0)
		if not (x1 > door.position.x and x < door.end.x) and _h2(x, 8, 50 + salt) > 0.15:
			_wall_run(img, x, x1, front_y + 6 - stand, stand, cap, face, shade, dark)
		x = x1
	# What fell: blocks inside and out, and in a plastered house its roof's timbers and tiles.
	for k in 6:
		var bx := 6 + int(_h2(k, 9, 51 + salt) * float(w - 14))
		var by := 12 + int(_h2(k, 10, 52 + salt) * float(h - 24))
		img.fill_rect(Rect2i(bx, by, 4, 3), face.darkened(0.05))
		img.fill_rect(Rect2i(bx, by, 4, 1), cap)
		img.fill_rect(Rect2i(bx, by + 2, 4, 1), dark)
	if style == "timber":   # 0.47: fallen poles and thatch gone to straw
		for k in 3:
			var bx := 6 + int(_h2(k, 14, 56 + salt) * float(w - 24))
			var by := 12 + k * 9
			for t in 14:
				img.set_pixel(bx + t, mini(h - 1, by + t / 4), Color("5a3d22"))
				img.set_pixel(bx + t, mini(h - 1, by + t / 4 + 1), Color("3b2a1e"))
		for k in 9:
			var tx := 6 + int(_h2(k, 15, 57 + salt) * float(w - 12))
			var ty := 9 + int(_h2(k, 16, 58 + salt) * float(h - 20))
			img.fill_rect(Rect2i(tx, ty, 3, 1), Color("b89a52"))
			img.set_pixel(tx + 1, ty + 1, Color("8a7038"))
	if style == "plaster":
		for k in 2:   # charred beams across the floor
			var bx := 8 + int(_h2(k, 11, 53 + salt) * float(w - 26))
			var by := 14 + k * 12
			for t in 16:
				img.set_pixel(bx + t, by + t / 3, Color("3b2a1e"))
				img.set_pixel(bx + t, by + t / 3 + 1, Color("5a3a22"))
		for k in 7:   # roof tiles
			var tx := 7 + int(_h2(k, 12, 54 + salt) * float(w - 14))
			var ty := 10 + int(_h2(k, 13, 55 + salt) * float(h - 22))
			img.fill_rect(Rect2i(tx, ty, 3, 2), Color("c58f5c"))
			img.set_pixel(tx, ty + 1, Color("8d6640"))
	return img


## A run of wall from x0 to x1: its top (cap, 2 px) at y, then `stand` px of face below it
## with a course line, its foot dark.
static func _wall_run(img: Image, x0: int, x1: int, y: int, stand: int, cap: Color, face: Color, shade: Color, dark: Color) -> void:
	if x1 <= x0:
		return
	img.fill_rect(Rect2i(x0, y, x1 - x0, 2), cap)
	img.fill_rect(Rect2i(x0, y + 2, x1 - x0, stand), face)
	for yy in range(y + 4, y + 2 + stand, 3):
		img.fill_rect(Rect2i(x0, yy, x1 - x0, 1), shade)
	img.fill_rect(Rect2i(x0, y + 1 + stand, x1 - x0, 1), dark)
	img.fill_rect(Rect2i(x1 - 1, y, 1, stand + 2), shade)


## 0.47: a fallen building, the size of its footprint: broken walls (the ruins' own drawing) in
## stone for what was stone ("stone" in its id), else timber, poles down and thatch gone to
## straw; a small one drawn a hut's size and brought down to its ground; a choked well a ring
## of tumbled stones round a dark, filled-in mouth.
static func fallen_image(def: Dictionary) -> Image:
	var fw := int(def.footprint[0])
	var fh := int(def.footprint[1])
	var id := String(def.get("id", ""))
	if fw == 1 and fh == 1:
		var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
		for k in 14:
			var ang := TAU * float(k) / 14.0
			var p := Vector2(7.5, 8.5) + Vector2(cos(ang), sin(ang)) * 5.5
			var c := Color(String(RUIN_STONE.face)).darkened(0.12 * _h2(k, 3, 71))
			if _h2(k, 4, 72) < 0.25:
				continue   # stones fallen out of the ring
			img.fill_rect(Rect2i(int(p.x) - 1, int(p.y) - 1, 2, 2), c)
			img.set_pixel(int(p.x) - 1, int(p.y) - 1, Color(String(RUIN_STONE.cap)))
		img.fill_rect(Rect2i(6, 7, 4, 3), Color("4a4136"))   # the mouth, filled with rubble
		img.set_pixel(7, 8, Color("6f6656"))
		img.set_pixel(12, 13, Color(String(RUIN_STONE.dark)))
		img.set_pixel(3, 12, Color("6f9e3c"))
		img.set_pixel(13, 4, Color("86b84a"))
		return img
	var style := "stone" if id.contains("stone") else "timber"
	var w := maxi(3, fw) * TILE
	var h := maxi(3, fh) * TILE
	var img := _ruin_image(w, h, style, absi(id.hash()) % 97)
	if w != fw * TILE or h != fh * TILE:
		img.resize(fw * TILE, fh * TILE, Image.INTERPOLATE_NEAREST)
	return img


## 0.40: the sites in the wilds (systems/explore.gd), each a touch on the ruin so it reads
## as what it was. 0.43: each a walk-in ruin a hut's size (above): plaster and timber for a
## farmstead, lodge or healer's hut (herbs gone wild in the last), stone for the rest; a
## broken wheel at the mill, the stub of the tower standing tall in its corner, cut blocks
## at the mason's, and for the cave a ring of rock round a dark floor, its mouth at the front.
static func _site_image(id: String, w: int, h: int) -> Image:
	if id == "cave":
		var cave := Image.create(w, h, false, Image.FORMAT_RGBA8)
		var rock := Color("8d877c")
		var inner := Rect2(8, 9, w - 16, h - 14)
		for y in range(1, h - 1):
			for x in range(1, w - 1):
				var dx := (x - w * 0.5) / (w * 0.5 - 1.0)
				var dy := (y - h * 0.55) / (h * 0.5 - 1.0)
				if dx * dx + dy * dy > 1.0:
					continue
				var in_floor := inner.has_point(Vector2(x, y)) and (x - w * 0.5) * (x - w * 0.5) / ((w * 0.5 - 8.0) * (w * 0.5 - 8.0)) + (y - h * 0.58) * (y - h * 0.58) / ((h * 0.5 - 8.0) * (h * 0.5 - 8.0)) <= 1.0
				var mouth := y > h * 0.62 and absf(x - w * 0.5) < 7.0
				if in_floor or mouth:
					cave.set_pixel(x, y, Color("3a322b").lightened(0.06 * _h2(x >> 1, y >> 1, 61)))
				else:
					cave.set_pixel(x, y, rock.darkened(0.14 * _smooth(x, y, 3.0, 21)).lightened(0.18 if y < h * 0.3 else 0.0))
		for k in 8:   # stones on the cave floor
			var sx := 14 + int(_h2(k, 1, 62) * float(w - 28))
			var sy := 16 + int(_h2(k, 2, 63) * float(h - 30))
			cave.fill_rect(Rect2i(sx, sy, 2, 2), Color("5a524a"))
		return cave
	var plaster: bool = id in ["abandoned_farmstead", "hunters_lodge", "healers_hut"]
	var img := _ruin_image(w, h, "plaster" if plaster else "stone", absi(id.hash()) % 97)
	match id:
		"old_mill":   # a broken wheel against the right wall
			for k in 32:
				var ang := TAU * k / 32.0
				var px := Vector2(w - 11, h - 18) + Vector2(cos(ang), sin(ang)) * 7.0
				if k % 8 != 7:
					img.fill_rect(Rect2i(int(px.x), int(px.y), 2, 2), BARK)
			for k in 4:
				var ang := TAU * k / 4.0 + 0.4
				for t in 7:
					var p := Vector2(w - 11, h - 18) + Vector2(cos(ang), sin(ang)) * t
					img.set_pixel(int(p.x), int(p.y), BARK.lightened(0.15))
		"fallen_watchtower":   # the stub of the tower stands tall in the back corner
			img.fill_rect(Rect2i(2, 0, 12, 22), Color("a3a39c"))
			img.fill_rect(Rect2i(2, 0, 12, 2), Color("b8b8b1"))
			for yy in range(4, 22, 3):
				img.fill_rect(Rect2i(2, yy, 12, 1), Color("7f7f78"))
			img.fill_rect(Rect2i(13, 0, 1, 22), Color("62625d"))
			img.fill_rect(Rect2i(6, 6, 3, 5), Color("2a2622"))
		"healers_hut":   # herbs gone wild
			for k in 16:
				img.set_pixel(8 + int(_h2(k, 7, 31) * float(w - 16)), 14 + int(_h2(k, 9, 32) * float(h - 24)), Color("6fae4a"))
		"masons_ruin":   # cut blocks stacked
			for b in [[14, 26, 6, 5], [21, 26, 6, 5], [17, 21, 6, 5]]:
				img.fill_rect(Rect2i(b[0], b[1], b[2], b[3]), Color("c9c3b4"))
				img.fill_rect(Rect2i(b[0], b[1] + b[3] - 1, b[2], 1), Color("8f8a7d"))
	return img


## A cut stump: bark sides, a pale ringed top, a little shadow.
## 1.5: a fruit tree over a tile, in the colours of `look` (FRUIT_LOOKS): the other way round on every other
## one, so a row of them isn't one tree stamped out.
static func _fruit_tree(img: Image, v: int, look: Dictionary) -> void:
	var rows: Array = DRAWN[look.get("rows", "fruit_tree")].rows
	for y in TILE:
		for x in TILE:
			var k: String = rows[y][TILE - 1 - x if (v / 2 + v) % 2 == 1 else x]
			if k == ".":
				continue
			if k == "k":
				img.set_pixel(x, y, img.get_pixel(x, y).darkened(0.3))   # its shade on the grass
				continue
			var c: Color = BARK if k == "T" else BARK.darkened(0.25) if k == "t" else Color(String(look.get(k, look.get("G", ""))))
			img.set_pixel(x, y, Color(c, float(HELD_A) / 255.0) if bool(look.get("holds", false)) else c)
	for at in FLOWERS_AT if look.has("flowers") else []:
		for q in 4:
			var fx: int = int(at[0]) + q % 2
			var fy: int = int(at[1]) + q / 2
			if rows[fy][fx] in "GLdf":   # (on the leaves, never on the crown's edge)
				img.set_pixel(TILE - 1 - fx if (v / 2 + v) % 2 == 1 else fx, fy, Color(Color(String(look.flowers[[0, 1, 1, 2][q]])), float(HELD_A) / 255.0))
	if look.has("fruit"):   # (a fruit is four pixels, lit from the top left: one was lost in the leaves)
		var lit := Color(String(look.fruit))
		for y in range(1, TILE - 1):
			for x in range(1, TILE - 1):
				if rows[y][TILE - 1 - x if (v / 2 + v) % 2 == 1 else x] == "f":
					for q in 4:
						img.set_pixel(x + q % 2, y + q / 2, Color([lit.lightened(0.35), lit, lit, lit.darkened(0.3)][q], float(HELD_A) / 255.0))


static func _stump(img: Image) -> void:
	var shadow := Color(0, 0, 0, 0.22)
	for x in range(4, 13):
		img.set_pixel(x, 13, img.get_pixel(x, 13).blend(shadow))
	img.fill_rect(Rect2i(5, 8, 6, 5), BARK)
	img.fill_rect(Rect2i(5, 9, 1, 4), BARK.darkened(0.25))
	img.fill_rect(Rect2i(5, 6, 6, 3), Color("d9b77f"))
	img.fill_rect(Rect2i(6, 5, 4, 1), Color("d9b77f"))
	img.fill_rect(Rect2i(6, 9, 4, 1), Color("d9b77f"))
	img.fill_rect(Rect2i(7, 7, 2, 1), Color("b08a55"))
	img.set_pixel(11, 12, BARK.darkened(0.25))
	img.set_pixel(4, 12, BARK)


## 1.3 (rubble_in_snow; the designer: "Stone rubble tiles don't really show up in the snow, only way to
## find them is to check the minimap and then when I start walking slowly"): winter's recolour
## (`_seasonal`) went by colour alone, so broken stone read as rock (frosted near white) and a pit's
## scarred rim as bare earth (trodden snow), and both sank into the snow on the grass. Their pixels are
## drawn with this alpha, one short of opaque: `_seasonal` gives them only a dusting in winter and
## makes them opaque again in every season but summer, whose image is the one drawn (a 1/255 step
## of alpha on the bottom layer shows nothing).
const WORKED_A := 254

static func _worked(c: Color) -> Color:
	return Color(c.r, c.g, c.b, float(WORKED_A) / 255.0)


## 1.3.2 (pit_in_winter; the designer: "I think the pit tiles might need a winter version"): a dug pit's
## own mark, a step below: the dusting speckled it all over and left its bruised edge summer green.
const PIT_A := 253
const HELD_A := 252   # 1.5 (fruit_trees): keeps the colours it is drawn in, whatever the season; a dusting of snow in winter

static func _pit_mark(c: Color) -> Color:
	return Color(c.r, c.g, c.b, float(PIT_A) / 255.0)


## Broken stone: a scatter of small pieces where the rock was worked.
static func _rubble(img: Image, v: int) -> void:
	var bits := [[3, 9, 3, 2], [8, 5, 3, 2], [10, 10, 3, 2], [5, 12, 2, 2], [6, 7, 2, 1], [12, 7, 2, 1], [2, 5, 2, 1]]
	for i in bits.size():
		var b: Array = bits[(i + v * 3) % bits.size()] if i < 5 else bits[i]
		var r := Rect2i(int(b[0]), int(b[1]), int(b[2]), int(b[3]))
		img.fill_rect(r, _worked(STONE))
		img.fill_rect(Rect2i(r.position.x, r.position.y + r.size.y - 1, r.size.x, 1), _worked(STONE.darkened(0.3)))
		img.set_pixel(r.position.x, r.position.y, _worked(STONE.lightened(0.25)))


## 1.3 (pit_look): a piece of a dug-out pit, drawn over the variant's grass. `mask` is _mask's
## (N 1, E 2, S 4, W 8 for a side that isn't pit; NE 16, SE 32, SW 64, NW 128 for an inside corner),
## so the piece follows its neighbours: the floor in the middle of a pit (mask 0), a wall along each
## open side, rounded where two meet, a curve round an inside corner, and with all four open a lone
## tile's small pit. Each pixel goes by how far it lies in from the nearest open side (a rounded
## corner's arc, an inside corner's point; `pit_zone`): a rim, then the wall, then the floor. The
## wall is seen from the map's three-quarter view: tallest along the north side (its face toward the
## viewer), a narrow slope east and west, only a dark lip along the south. The same distance gives
## the same pixel on both sides of a tile's border, so the pieces join; each side's distance wobbles
## along it (`_pit_wob`, repeating every tile, so the wobble joins too) and the hole isn't ruled.
## pit_scar (the designer, of three mockups: "The light brown of B and C makes it look raised, not
## deep. Go with A"): a scar, not a bank. The rim is churned black earth and bruised grass, ragged
## into the grass; the wall a sooty grey cut; the floor grey broken stone (`_pit_rubble`), in the far
## wall's shadow along the north. Drawn once a variant and mask, in the atlas, as every banked tile is.
const PIT_RIM := 3.0       # pixels of scarred earth round the hole
const PIT_ROUND := 5.0     # an outside corner's radius
const PIT_WOB := 1.4       # how far a side's edge wanders, in pixels
const PIT_WALL_N := 4.0    # the wall's width: along the north side (its face seen)...
const PIT_WALL_SIDE := 2.0 # ...east and west...
const PIT_WALL_S := 1.2    # ...and the south lip
const PIT_SCAR := Color("2b241e")      # churned black earth
const PIT_SCAR_LIGHT := Color("3d322a")
const PIT_THROWN := Color("6d6a64")    # a stone thrown up
const PIT_CUT := Color("5a5248")       # the north wall's face, sooty grey, in bands
const PIT_CUT_BAND := Color("4a433b")
const PIT_LIP := Color("1c1814")       # the far rim's shadow
const PIT_RUBBLE := Color("78756e")    # the floor's bed of grit...
const PIT_RUBBLE_DARK := Color("67645e")
const PIT_RUBBLE_SHADOW := Color("4f4c47")
const PIT_STONES := [Color("a8a49b"), Color("948f86"), Color("827d75"), Color("b3aea3"), Color("8f8378")]   # ...and its stones

const PIT_RIM_ZONE := 0
const PIT_WALL_ZONE := 1
const PIT_FLOOR_ZONE := 2


## A side's wobble at `t` pixels along it, -1..1: the same at 0 and 16, so neighbouring pieces join.
static func _pit_wob(t: float, salt: float) -> float:
	return 0.6 * sin(TAU * t / 16.0 + salt) + 0.4 * sin(TAU * t / 8.0 + salt * 2.3)


## Where pixel (x, y) of a pit piece with `mask` lies: [zone, depth past the rim, the wall's inward
## normal x, y]. Zones: PIT_RIM_ZONE (outside the hole), PIT_WALL_ZONE, PIT_FLOOR_ZONE.
static func _pit_at(mask: int, x: int, y: int) -> Array:
	var n := (mask & 1) != 0
	var e := (mask & 2) != 0
	var so := (mask & 4) != 0
	var w := (mask & 8) != 0
	var px := float(x) + 0.5
	var py := float(y) + 0.5
	var d := 99.0
	var nm := Vector2.ZERO   # the wall's inward normal: which way it faces
	if n and py + PIT_WOB * _pit_wob(px, 1.0) < d:
		d = py + PIT_WOB * _pit_wob(px, 1.0)
		nm = Vector2(0, 1)
	if so and 16.0 - py + PIT_WOB * _pit_wob(px, 2.0) < d:
		d = 16.0 - py + PIT_WOB * _pit_wob(px, 2.0)
		nm = Vector2(0, -1)
	if w and px + PIT_WOB * _pit_wob(py, 3.0) < d:
		d = px + PIT_WOB * _pit_wob(py, 3.0)
		nm = Vector2(1, 0)
	if e and 16.0 - px + PIT_WOB * _pit_wob(py, 4.0) < d:
		d = 16.0 - px + PIT_WOB * _pit_wob(py, 4.0)
		nm = Vector2(-1, 0)
	# an outside corner (two open sides meeting) rounded
	for c in [[n, w, PIT_ROUND, PIT_ROUND], [n, e, 16.0 - PIT_ROUND, PIT_ROUND], [so, w, PIT_ROUND, 16.0 - PIT_ROUND], [so, e, 16.0 - PIT_ROUND, 16.0 - PIT_ROUND]]:
		if not (c[0] and c[1]):
			continue
		var cx: float = c[2]
		var cy: float = c[3]
		if (px < cx) != (cx < 8.0) or (py < cy) != (cy < 8.0):
			continue   # (only the quarter toward the corner)
		var r := Vector2(cx - px, cy - py)
		var dd := PIT_ROUND - r.length()
		if dd < d:
			d = maxf(dd, 0.0)
			nm = r.normalized()
	# an inside corner: the pit goes on both sides, but not across the corner
	for c in [[16, 16.0, 0.0], [32, 16.0, 16.0], [64, 0.0, 16.0], [128, 0.0, 0.0]]:
		if (mask & int(c[0])) == 0:
			continue
		var r := Vector2(px - float(c[1]), py - float(c[2]))
		if r.length() < d:
			d = r.length()
			nm = r.normalized()
	if d < PIT_RIM:
		return [PIT_RIM_ZONE, d, nm.x, nm.y]
	var wall := PIT_WALL_SIDE + ((PIT_WALL_N - PIT_WALL_SIDE) * nm.y if nm.y > 0.0 else (PIT_WALL_SIDE - PIT_WALL_S) * nm.y)
	var k := d - PIT_RIM
	if k < wall:
		return [PIT_WALL_ZONE, k, nm.x, nm.y]
	return [PIT_FLOOR_ZONE, k - wall, nm.x, nm.y]


## Which part of a pit piece pixel (x, y) is (the checks read the shape by it): PIT_RIM_ZONE,
## PIT_WALL_ZONE or PIT_FLOOR_ZONE.
static func pit_zone(mask: int, x: int, y: int) -> int:
	return int(_pit_at(mask, x, y)[0])


static func _pit(img: Image, v: int, mask: int) -> void:
	for y in TILE:
		for x in TILE:
			var at := _pit_at(mask, x, y)
			var k: float = at[1]
			var nx: float = at[2]
			var ny: float = at[3]
			var h := _h2(x, y, 131 + v)
			var g := img.get_pixel(x, y)
			match int(at[0]):
				PIT_RIM_ZONE:
					var t := k / PIT_RIM   # (k is the distance in from the open side here)
					var col := _pit_mark(PIT_SCAR.lerp(PIT_SCAR_LIGHT, h))
					if t < 0.45 and h > 0.45:
						col = g.darkened(0.3 + 0.2 * h)   # bruised grass at the ragged outer edge (unmarked: it takes the season as grass does)
					elif t < 0.2 and h > 0.2:
						col = g.darkened(0.25)
					if h > 0.94:
						col = _pit_mark(PIT_THROWN)
					img.set_pixel(x, y, col)
				PIT_WALL_ZONE:
					var col: Color
					if ny > 0.5:   # the face toward the viewer: bands of raw stone and soot
						col = (PIT_CUT if int(k) % 2 == 0 else PIT_CUT_BAND).darkened(0.08 * k)
					elif ny < -0.5:
						col = PIT_LIP
					else:   # a side slope: lit from the west a little
						col = PIT_CUT_BAND.darkened(0.2 - 0.1 * nx + 0.08 * k)
					img.set_pixel(x, y, _pit_mark(col))
				_:
					var col := _pit_rubble(x, y, v)
					if ny > 0.5 and k < 3.0:
						col = col.darkened(0.38 - 0.11 * k)   # in the far wall's shadow
					elif absf(nx) > 0.5 and k < 1.2:
						col = col.darkened(0.15)
					img.set_pixel(x, y, _pit_mark(col))


## A pit's floor: grey broken stone. Rounded stones of mixed size and grey, scattered (a jittered
## point in each 4 x 4 cell, the cells wrapping every tile so the pieces join), lit from the top left,
## each with a shadow, on a speckled bed of grit.
static func _pit_rubble(x: int, y: int, v: int) -> Color:
	var bed := PIT_RUBBLE.lerp(PIT_RUBBLE_DARK, _h2(x, y, 77 + v))
	var best := 99.0
	var stone := Color()
	var shade := false
	for oy in [-1, 0, 1]:
		for ox in [-1, 0, 1]:
			var cx: int = x / 4 + int(ox)
			var cy: int = y / 4 + int(oy)
			var wx := posmod(cx, 4)
			var wy := posmod(cy, 4)
			if _h2(wx, wy, 211 + v) > 0.8:
				continue   # (an empty cell)
			var sx := float(cx * 4) + 0.5 + _h2(wx, wy, 5 + v) * 3.0
			var sy := float(cy * 4) + 0.5 + _h2(wx, wy, 9 + v) * 3.0
			var r := 0.9 + _h2(wx, wy, 13 + v) * 1.4
			var dx := float(x) + 0.5 - sx
			var dy := float(y) + 0.5 - sy
			var dist := sqrt(dx * dx + dy * dy)
			if dist < r and dist / r < best:
				best = dist / r
				var base: Color = PIT_STONES[int(_h2(wx, wy, 17 + v) * 5.0) % PIT_STONES.size()]
				stone = base.lightened(0.12) if dx + dy < -0.6 else (base.darkened(0.18) if dx + dy > 0.6 else base)
			elif dist < r + 1.0 and dx + dy > 0.4:
				shade = true
	if best < 99.0:
		return stone
	return PIT_RUBBLE_SHADOW if shade else bed


## 0.54.2: iron in the stone, drawn over a stone tile (only on its stone: a bank's grass and its
## outline are left alone). The stone warmed a little (still grey enough for winter's frost to
## read it as rock), then clusters of rust flecks, each with an ochre glint and a dark underside,
## placed by the variant and kept inside the tile so none is cut by its neighbour's edge.
const ORE_RUST := Color("a24a24")
const ORE_DARK := Color("5e2c1a")
const ORE_OCHRE := Color("d8923a")
const ORE_GLINT := Color("f4d67e")
## A fleck cluster: [dx, dy, colour] with r rust, o ochre, g glint, d dark.
const ORE_FLECKS := [
	[[1, 0, "o"], [0, 1, "r"], [1, 1, "g"], [2, 1, "r"], [1, 2, "d"], [2, 2, "d"]],
	[[0, 0, "r"], [1, 0, "g"], [0, 1, "o"], [1, 1, "r"], [2, 1, "o"], [1, 2, "d"]],
	[[1, 0, "g"], [2, 0, "o"], [0, 1, "r"], [1, 1, "r"], [0, 2, "d"], [3, 1, "r"], [3, 2, "d"]],
	[[0, 0, "o"], [1, 0, "r"], [0, 1, "g"], [1, 1, "r"], [0, 2, "d"], [1, 2, "d"]],
]
const ORE_SPOTS := [   # where a variant's clusters sit: [x, y, which cluster]
	[[2, 2, 0], [9, 4, 1], [4, 9, 3], [11, 11, 2]], [[8, 1, 2], [2, 6, 1], [10, 9, 0], [4, 12, 3]],
	[[3, 3, 1], [10, 2, 3], [6, 8, 2], [12, 12, 0]], [[1, 9, 0], [6, 2, 2], [11, 6, 1], [7, 12, 3]],
	[[9, 2, 0], [2, 4, 3], [11, 10, 1], [4, 11, 2]], [[5, 1, 3], [12, 5, 0], [1, 10, 2], [8, 9, 1]],
	[[2, 1, 2], [10, 6, 3], [5, 7, 0], [11, 12, 1]], [[7, 3, 1], [1, 7, 2], [10, 11, 3], [3, 12, 0]],
]

static func _ore(img: Image, v: int) -> void:
	var stone := func(x: int, y: int) -> bool:
		if x < 0 or y < 0 or x >= TILE or y >= TILE:
			return false
		var c := img.get_pixel(x, y)
		return c.a > 0.9 and absf(c.r - c.g) < 0.07 and absf(c.g - c.b) < 0.07 and c.r + c.g + c.b > 1.05
	for y in TILE:
		for x in TILE:
			if stone.call(x, y):
				var c := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(c.r + 0.03, c.g + 0.005, c.b - 0.025, c.a))
	var cols := {"r": ORE_RUST, "o": ORE_OCHRE, "g": ORE_GLINT, "d": ORE_DARK}
	for spot in ORE_SPOTS[v % ORE_SPOTS.size()]:
		for f in ORE_FLECKS[int(spot[2])]:
			var x: int = int(spot[0]) + int(f[0])
			var y: int = int(spot[1]) + int(f[1])
			if stone.call(x, y):
				img.set_pixel(x, y, cols[f[2]])


## 0.97: a silver vein: the boulder's grey cooled toward blue, and ORE_SPOTS' clusters in pale
## silver, lead-grey, and white glints (the ore's own pattern: only the colours differ).
const SILVER_PALE := Color("c9d2da")
const SILVER_LEAD := Color("6c7680")
const SILVER_GLINT := Color("ffffff")
const SILVER_DARK := Color("3e454c")

static func _silver(img: Image, v: int) -> void:
	var stone := func(x: int, y: int) -> bool:
		if x < 0 or y < 0 or x >= TILE or y >= TILE:
			return false
		var c := img.get_pixel(x, y)
		return c.a > 0.9 and absf(c.r - c.g) < 0.07 and absf(c.g - c.b) < 0.07 and c.r + c.g + c.b > 1.05
	for y in TILE:
		for x in TILE:
			if stone.call(x, y):
				var c := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(c.r - 0.02, c.g, c.b + 0.03, c.a))
	var cols := {"r": SILVER_LEAD, "o": SILVER_PALE, "g": SILVER_GLINT, "d": SILVER_DARK}
	for spot in ORE_SPOTS[v % ORE_SPOTS.size()]:
		for f in ORE_FLECKS[int(spot[2])]:
			var x: int = int(spot[0]) + int(f[0])
			var y: int = int(spot[1]) + int(f[1])
			if stone.call(x, y):
				img.set_pixel(x, y, cols[f[2]])


## 0.72 (playtest: "New tile icon for Fescue. Think long wavy grass."): meadow fescue grown long, a
## stand of tall blades that lean and wave (each a column of pixels whose sideways swing grows up the
## blade, as a sine of its height), dark at the root, lighter up the blade, a pale tip; a few heads
## gone to seed (straw drooping off the tip). Placed by the variant, every blade inside the tile so
## none is cut by a neighbour's edge, and the shades yellow-green, so the seasons treat them as grass.
const FESCUE_ROOT := Color("2a5e26")
const FESCUE_MID := Color("3d7a2c")
const FESCUE_HI := Color("4f9232")
const FESCUE_TIP := Color("cfe88a")
const FESCUE_SEED := Color("d8c27a")
const FESCUE_SEED_DARK := Color("a8904e")
## A blade: [root x, height, lean (-1 left, 1 right), phase (quarter turns), seeded]
const FESCUE_BLADES := [
	[[2, 11, 1, 0, 0], [5, 13, 1, 1, 1], [8, 10, -1, 2, 0], [11, 12, 1, 3, 0], [13, 9, -1, 0, 0]],
	[[1, 10, 1, 2, 0], [4, 12, -1, 3, 0], [7, 14, 1, 0, 1], [10, 11, 1, 1, 0], [13, 12, -1, 2, 1]],
	[[2, 13, 1, 3, 1], [6, 10, 1, 0, 0], [9, 12, -1, 1, 0], [12, 11, 1, 2, 0]],
	[[1, 12, 1, 1, 0], [4, 9, 1, 2, 0], [7, 11, -1, 3, 1], [10, 13, 1, 0, 0], [13, 10, -1, 1, 0]],
	[[3, 12, -1, 0, 0], [6, 14, 1, 2, 1], [9, 10, 1, 3, 0], [12, 12, -1, 0, 0]],
	[[1, 11, 1, 3, 0], [4, 13, 1, 0, 0], [8, 11, -1, 1, 1], [11, 9, 1, 2, 0], [13, 13, -1, 3, 0]],
	[[2, 10, 1, 1, 0], [5, 12, -1, 2, 1], [8, 13, 1, 3, 0], [11, 11, 1, 0, 0], [14, 9, -1, 1, 0]],
	[[2, 12, 1, 2, 0], [5, 10, 1, 3, 0], [9, 14, -1, 0, 1], [12, 11, 1, 1, 0]],
]

static func _fescue(img: Image, v: int) -> void:
	var shade := Color(0, 0, 0, 0.18)
	for blade in FESCUE_BLADES[v % FESCUE_BLADES.size()]:
		var x0 := int(blade[0])
		var h := int(blade[1])
		var lean := int(blade[2])
		var phase := float(int(blade[3])) * PI * 0.5
		var last := Vector2i(x0, TILE - 1)
		for k in h:
			var y := TILE - 1 - k
			var up := float(k) / float(maxi(1, h - 1))
			var x := clampi(x0 + roundi(lean * up * 1.5 + sin(phase + k * 0.75) * up * 2.2), 0, TILE - 1)
			var c := FESCUE_ROOT if up < 0.3 else (FESCUE_MID if up < 0.7 else (FESCUE_HI if k < h - 1 else FESCUE_TIP))
			img.set_pixel(x, y, c)
			if up < 0.25 and x + 1 < TILE:   # (thick at the root)
				img.set_pixel(x + 1, y, FESCUE_MID)
			elif up >= 0.45 and up < 0.85 and k % 3 == 1 and x - lean >= 0 and x - lean < TILE:   # (light catching the blade's edge)
				img.set_pixel(x - lean, y, FESCUE_TIP.darkened(0.15))
			if absi(x - last.x) > 1:   # (a sharp bend: the pixel between, so the blade stays whole)
				img.set_pixel((x + last.x) / 2, y, c)
			if k == 0 and x0 - 1 >= 0:
				img.set_pixel(x0 - 1, y, img.get_pixel(x0 - 1, y).blend(shade))
			last = Vector2i(x, y)
		if int(blade[4]) == 1:   # gone to seed: the head droops off the tip
			var dx := 1 if lean >= 0 else -1
			for s in [[dx, 0, FESCUE_SEED], [dx, 1, FESCUE_SEED_DARK], [dx * 2, 1, FESCUE_SEED], [dx * 2, 2, FESCUE_SEED_DARK]]:
				var p := last + Vector2i(int(s[0]), int(s[1]))
				if p.x >= 0 and p.x < TILE and p.y >= 0 and p.y < TILE:
					img.set_pixel(p.x, p.y, s[2])


## One tile of a terrain as a picture (the almanac's): its first look, no banks; the
## generated tile for a terrain the table doesn't know.
static func terrain_picture(defs, id: String) -> ImageTexture:
	var key := "terrain picture %s" % id
	if _cache.has(key):
		return _cache[key]
	var tex := ImageTexture.create_from_image(terrain_image(defs, id))
	_cache[key] = tex
	return tex


## A terrain's picture as an Image (0.92: the world map's little lands are made of these; an
## Image, not a texture's, so it works headless too).
static func terrain_image(defs, id: String, v := 0) -> Image:
	var t: Dictionary = defs.get_def("terrain", id)
	var look := _look(t)
	if look.is_empty():
		var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
		_terrain_tile(img, Vector2i.ZERO, t, 3)
		return img
	return _terrain_image(look, v, 0)


## Which of a terrain's variants a tile uses: fixed per position, so the map doesn't
## shimmer, and well mixed, so the ground isn't a wallpaper.
static func variant(x: int, y: int) -> int:
	var h := ((x * 73856093) ^ (y * 19349663)) & 0xffffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff
	return (h ^ (h >> 16)) & (VARIANTS - 1)


## One terrain tile, 16 x 16: variant `v` of a look, with the banks `mask` asks for (see
## _mask: bits N E S W NE SE SW NW set where the neighbour is another kind of ground).
static func _terrain_image(look: Dictionary, v: int, mask: int) -> Image:
	if mask == 0 and look.has("made"):   # 1.4: an artist's tile: this variant's, else round again from their first
		return Assets.image("terrain:%s:%d" % [look.made, v % made_run("terrain:" + String(look.made))])
	var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	var layers: Array = look.v[v % look.v.size()]
	var first := 0
	if look.has("blob") and BLOBS[look.blob].has("drawn"):   # 1.3 (pit_look): a dug-out pit's piece
		_layer(img, Vector2i.ZERO, layers[0])
		_pit(img, v, mask)
		first = 1
	elif look.has("blob"):
		var b: Dictionary = BLOBS[look.blob]
		_layer(img, Vector2i.ZERO, b.under)
		var body := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
		var mid: Vector2i = layers[0]
		var s: Vector2i = b.slice
		var sheet := _sheet(LAND)
		# Each quarter of the tile comes from the piece that has the right edge there.
		for q in 4:
			var right := q % 2 == 1
			var low := q >= 2
			var side := (mask & (2 if right else 8)) != 0
			var up := (mask & (4 if low else 1)) != 0
			var diag: bool = (mask & int([128, 16, 64, 32][q])) != 0
			var from: Vector2i = mid
			if side and up:
				from = s + Vector2i(2 if right else 0, 2 if low else 0)
			elif side:
				from = s + Vector2i(2 if right else 0, 1)
			elif up:
				from = s + Vector2i(1, 2 if low else 0)
			elif diag:
				from = b[["nw", "ne", "sw", "se"][q]]
			var qo := Vector2i(8 if right else 0, 8 if low else 0)
			body.blit_rect(sheet, Rect2i(from * PITCH + qo, Vector2i(8, 8)), qo)
		if String(look.blob) == "dirt":
			_earth(body, v)   # 1.7
		img.blend_rect(body, Rect2i(0, 0, TILE, TILE), Vector2i.ZERO)
		first = 1
	for i in range(first, layers.size()):
		if layers[i] is String:   # 0.35: drawn layers ("rubble", "stump") in a terrain's own look
			if layers[i] == "rubble":
				_rubble(img, v)
			elif layers[i] == "stump":
				_stump(img)
			elif layers[i] == "ore":
				_ore(img, v)
			elif layers[i] == "silver":
				_silver(img, v)
			elif layers[i] == "fescue":
				_fescue(img, v)
			elif FRUIT_LOOKS.has(layers[i]):
				_fruit_tree(img, v, FRUIT_LOOKS[layers[i]])
			continue
		_layer(img, Vector2i.ZERO, layers[i])
	return img


## The banks a tile of blob family `f` needs at (x, y): a bit per neighbour that isn't of
## the family (N 1, E 2, S 4, W 8, NE 16, SE 32, SW 64, NW 128). A diagonal only counts
## when both tiles beside it are family (an inside corner). Off the map counts as family.
static func _mask(cells, fam: PackedInt32Array, w: int, h: int, x: int, y: int, f: int) -> int:
	var n := y > 0 and fam[cells[(y - 1) * w + x]] != f
	var s := y < h - 1 and fam[cells[(y + 1) * w + x]] != f
	var e := x < w - 1 and fam[cells[y * w + x + 1]] != f
	var wst := x > 0 and fam[cells[y * w + x - 1]] != f
	var m := (1 if n else 0) | (2 if e else 0) | (4 if s else 0) | (8 if wst else 0)
	if not n and not e and y > 0 and x < w - 1 and fam[cells[(y - 1) * w + x + 1]] != f:
		m |= 16
	if not s and not e and y < h - 1 and x < w - 1 and fam[cells[(y + 1) * w + x + 1]] != f:
		m |= 32
	if not s and not wst and y < h - 1 and x > 0 and fam[cells[(y + 1) * w + x - 1]] != f:
		m |= 64
	if not n and not wst and y > 0 and x > 0 and fam[cells[(y - 1) * w + x - 1]] != f:
		m |= 128
	return m


## The atlas: VARIANTS tiles a terrain in definition order (tile v of terrain i is at
## (v, i)), then one tile per entry of `extra` ([terrain index, variant, mask]: the banked
## tiles a particular map needs), eight to a row.
static func _atlas(defs, extra: Array) -> TileSet:
	var ids: Array = defs.ids("terrain")
	var rows := ids.size() + (extra.size() + VARIANTS - 1) / VARIANTS
	var img := Image.create(TILE * VARIANTS, TILE * maxi(rows, 1), false, Image.FORMAT_RGBA8)
	var looks: Array = []
	for i in ids.size():
		var t: Dictionary = defs.get_def("terrain", ids[i])
		var look := _look(t)
		looks.append(look)
		for v in VARIANTS:
			var o := Vector2i(v * TILE, i * TILE)
			if look.is_empty():
				_terrain_tile(img, o, t, i * 101 + (v % 4) * 7 + 3)
			else:
				img.blit_rect(_terrain_image(look, v, 0), Rect2i(0, 0, TILE, TILE), o)
	for k in extra.size():
		var e: Array = extra[k]
		var o := Vector2i((k % VARIANTS) * TILE, (ids.size() + k / VARIANTS) * TILE)
		img.blit_rect(_terrain_image(CLEARED if int(e[0]) == CLEARED_T else looks[e[0]], e[1], e[2]), Rect2i(0, 0, TILE, TILE), o)
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE, TILE)
	var src := TileSetAtlasSource.new()
	src.texture = ImageTexture.create_from_image(img)
	src.texture_region_size = Vector2i(TILE, TILE)
	for y in rows:
		for x in VARIANTS:
			src.create_tile(Vector2i(x, y))
	ts.add_source(src, 0)
	ts.set_meta("img", img)  # kept so `dress` can redraw a few tiles without reading the texture back
	return ts


## A tile set with every terrain's variants and no banks (paint() makes the one the map uses).
static func tileset(defs) -> TileSet:
	return _atlas(defs, [])


## Paints a whole map onto a layer: each tile its terrain's variant for that position;
## water, earth and stone get banks where they meet other ground. Only the banked tiles
## this map has are made (a few hundred), so it costs little more than the plain fill.
static func paint(layer: TileMapLayer, defs, map) -> void:
	var pl := plan(defs, map)
	layer.clear()
	layer.tile_set = pl.tile_set
	paint_rows(layer, pl, map, 0, map.height)


## 0.42 (start-up: painting all 122,880 tiles at once, and laying them all out for the first
## draw, froze the loading screen for over a second on the phone): where every tile's look
## sits in the atlas, worked out in one pass with nothing painted, and the atlas itself. The
## map view paints from this a band of rows at a time (`paint_rows`): around the player first.
## {coords: PackedInt32Array (x | y << 16 per cell), tile_set}
## 0.55: `coords` from `plan_coords` made earlier (on the loading thread: main._load_world), when
## given for this map; else worked out here.
static func plan(defs, map, made := {}) -> Dictionary:
	if made.is_empty() or made.get("map") != map.get_instance_id() or made.get("cells") != map.cells.size():
		made = plan_coords(defs, map)
	var extra: Array = made.extra.duplicate()
	if has_sheets():   # 0.91.1: the cleared ground's two looks, always at hand (`cleared_coord`)
		for v in CLEARED.v.size():
			extra.append([CLEARED_T, v, 0])
	var ts := _atlas(defs, extra)
	ts.set_meta("extra", extra)   # 0.31+: the banked tiles, so dress() can redraw them too
	return {"coords": made.coords, "tile_set": ts}


## 0.91.1: where the cleared ground's look for tile `p` sits in a plan's atlas (packed as the plan's
## coords are), or -1 when the atlas has none (no sheets).
static func cleared_coord(pl: Dictionary, defs, p: Vector2i) -> int:
	if pl.is_empty():
		return -1
	var extra: Array = pl.tile_set.get_meta("extra", [])
	var v: int = variant(p.x, p.y) % CLEARED.v.size()
	var n: int = defs.ids("terrain").size()
	for k in extra.size():
		if int(extra[k][0]) == CLEARED_T and int(extra[k][1]) == v:
			return (k % VARIANTS) | ((n + k / VARIANTS) << 16)
	return -1


## 0.55: the plan's data alone (where each tile's look sits, and the banked tiles the atlas needs
## in the order first met): no images, no nodes, so it can be worked out on a worker thread.
static func plan_coords(defs, map) -> Dictionary:
	var ids: Array = defs.ids("terrain")
	var families: Array = BLOBS.keys()
	var fam := PackedInt32Array()
	var patterned := PackedByteArray()   # 1.7: the kinds whose open tiles are spots of the earth's pattern
	for i in ids.size():
		var look := _look(defs.get_def("terrain", ids[i]))
		fam.append(families.find(look.blob) if look.has("blob") else -1)
		patterned.append(int(_patterned(defs.get_def("terrain", ids[i]))))
	var w: int = map.width
	var h: int = map.height
	var cells = map.cells
	var banked := {}          # terrain, variant and mask packed -> index into extra
	var extra: Array = []
	var n := ids.size()
	var coords := PackedInt32Array()
	coords.resize(w * h)
	for y in h:
		var row := y * w
		var hy := y * 19349663
		for x in w:
			var t: int = cells[row + x]
			var hh := ((x * 73856093) ^ hy) & 0xffffffff   # variant(x, y), written out: a call a tile is a third of the time
			hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
			var v := (hh ^ (hh >> 16)) & (VARIANTS - 1)
			var f := fam[t]
			if f >= 0:
				var m := _mask(cells, fam, w, h, x, y, f)
				if m != 0 or patterned[t] == 1:
					v = v & 3 if m != 0 else VARIANTS + y % FLAGS * FLAGS + x % FLAGS   # (`earth_variant`, written out)
					var key := (t << 16) | (v << 8) | m
					if not banked.has(key):
						banked[key] = extra.size()
						extra.append([t, v, m])
					var k: int = banked[key]
					coords[row + x] = (k % VARIANTS) | ((n + k / VARIANTS) << 16)
					continue
			coords[row + x] = v | (t << 16)
	return {"coords": coords, "extra": extra, "map": map.get_instance_id(), "cells": map.cells.size()}


## Paints rows [y0, y1) of the map from a `plan`.
static func paint_rows(layer: TileMapLayer, pl: Dictionary, map, y0: int, y1: int) -> void:
	var w: int = map.width
	var coords: PackedInt32Array = pl.coords
	for y in range(maxi(0, y0), mini(map.height, y1)):
		var row := y * w
		for x in w:
			var c: int = coords[row + x]
			layer.set_cell(Vector2i(x, y), 0, Vector2i(c & 0xffff, c >> 16))


## 0.55: paints a rect of the map from a `plan` (a chunk of the map view's).
static func paint_rect(layer: TileMapLayer, pl: Dictionary, map, r: Rect2i) -> void:
	var w: int = map.width
	var coords: PackedInt32Array = pl.coords
	for y in range(maxi(0, r.position.y), mini(map.height, r.end.y)):
		var row := y * w
		for x in range(maxi(0, r.position.x), mini(w, r.end.x)):
			var c: int = coords[row + x]
			layer.set_cell(Vector2i(x, y), 0, Vector2i(c & 0xffff, c >> 16))


## 0.55: whether a terrain's tiles have banks (a blob look), which a single tile's repaint can't redraw.
static func has_banks(defs, terrain_id: String) -> bool:
	return _look(defs.get_def("terrain", terrain_id)).has("blob")


## 0.73 (playtest: "Breaking up the ford doesn't change the icons to water, it should"): the plan's
## looks for `cells` (a changed tile and its neighbours) worked out again as `plan_coords` would,
## banks and all. A banked look the atlas doesn't have yet is added to the plan's `extra` and the
## atlas made again (`pl.tile_set` replaced): returns true then, so the caller re-dresses and
## re-sets its layers. Rare (a ford broken, a bank changed), so the atlas's remaking is affordable.
static func replan_cells(pl: Dictionary, defs, map, cells: Array) -> bool:
	var ids: Array = defs.ids("terrain")
	var families: Array = BLOBS.keys()
	var fam := PackedInt32Array()
	var patterned := PackedByteArray()   # 1.7: the kinds whose open tiles are spots of the earth's pattern
	for i in ids.size():
		var look := _look(defs.get_def("terrain", ids[i]))
		fam.append(families.find(look.blob) if look.has("blob") else -1)
		patterned.append(int(_patterned(defs.get_def("terrain", ids[i]))))
	var extra: Array = pl.tile_set.get_meta("extra", [])
	var n := ids.size()
	var w: int = map.width
	var coords: PackedInt32Array = pl.coords
	var grew := false
	for p in cells:
		if not map.in_bounds(p):
			continue
		var t: int = map.cells[p.y * w + p.x]
		var v := variant(p.x, p.y) & (VARIANTS - 1)
		var c := v | (t << 16)
		if fam[t] >= 0:
			var m := _mask(map.cells, fam, w, map.height, p.x, p.y, fam[t])
			if m != 0 or patterned[t] == 1:
				v = v & 3 if m != 0 else earth_variant(p, 0)
				var k := -1
				for i in extra.size():
					if int(extra[i][0]) == t and int(extra[i][1]) == v and int(extra[i][2]) == m:
						k = i
						break
				if k < 0:
					k = extra.size()
					extra.append([t, v, m])
					grew = true
				c = (k % VARIANTS) | ((n + k / VARIANTS) << 16)
		coords[p.y * w + p.x] = c
	pl["coords"] = coords
	if grew:
		var ts := _atlas(defs, extra)
		ts.set_meta("extra", extra)
		pl["tile_set"] = ts
	return grew


## 0.35: one tile whose terrain the world changed (a quarried rock now rubble), redrawn in
## place. Only for terrain without banks (a blob's edges would need its neighbours too).
static func paint_cell(layer: TileMapLayer, defs, map, p: Vector2i) -> void:
	var t: int = map.cells[p.y * map.width + p.x]
	if _look(defs.get_def("terrain", map.terrain_ids[t])).has("blob"):
		return
	layer.set_cell(p, 0, Vector2i(variant(p.x, p.y) & (VARIANTS - 1), t))


# --- structures ------------------------------------------------------------------------

## Draws a recipe's placements: [tile, offset] or [tile, offset, part of the tile]; or
## ["draw", offset, a DRAWN name]; or ["smoke", offset], a still wisp, left out when the
## structure `burns` (map_fx's smoke then rises from the look's "chimney" while it's lit).
static func _place(img: Image, list: Array, swap: Dictionary, burns := false) -> void:
	for p in list:
		if p[0] is String:
			if p[0] == "smoke" and not burns:
				_smoke(img, p[1])
			elif p[0] == "draw":
				var d := _drawn(p[2])
				img.blend_rect(d, Rect2i(Vector2i.ZERO, d.get_size()), p[1])
			continue
		var at: Vector2i = p[0]
		var off: Vector2i = p[1]
		var part: Rect2i = p[2] if p.size() > 2 else Rect2i(0, 0, TILE, TILE)
		if swap.is_empty():
			img.blend_rect(_sheet(LAND), Rect2i(at * PITCH + part.position, part.size), off)
		else:
			img.blend_rect(_swapped(LAND, at, swap), part, off)


## 0.40: a still wisp of smoke from a chimney top at `at`, drifting up and to the right.
static func _smoke(img: Image, at: Vector2i) -> void:
	var puffs := [[Vector2i(0, -2), 1], [Vector2i(0, -5), 2], [Vector2i(2, -9), 2], [Vector2i(4, -12), 1]]
	for k in puffs.size():
		var c: Vector2i = at + puffs[k][0]
		var r: int = puffs[k][1]
		var fill := Color(0.86, 0.87, 0.88, 1.0 - 0.12 * k)
		var shade := Color(0.64, 0.65, 0.67, 1.0 - 0.12 * k)
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				var q := c + Vector2i(x, y)
				if x * x + y * y > r * r + r or q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height():
					continue
				img.set_pixel(q.x, q.y, img.get_pixel(q.x, q.y).blend(shade if y == r or (y >= 0 and x == r) else fill))


## One of DRAWN as an image, cached.
static func _drawn(name: String) -> Image:
	var key := "drawn " + name
	if not _cache.has(key):
		var d: Dictionary = DRAWN[name]
		var rows: Array = d.rows
		var img := Image.create(String(rows[0]).length(), rows.size(), false, Image.FORMAT_RGBA8)
		for y in rows.size():
			var row := String(rows[y])
			for x in row.length():
				if row[x] != ".":
					img.set_pixel(x, y, Color(String(d.pal[row[x]])))
		_cache[key] = img
	return _cache[key]


## 1.3.2: the same as a texture, cached.
static func drawn_texture(name: String) -> ImageTexture:
	var key := "drawn texture " + name
	if not _cache.has(key):
		_cache[key] = ImageTexture.create_from_image(_drawn(name))
	return _cache[key]


## The table's look for a structure definition, or {} (drawn the generated way): known,
## the sheets there, and composed for this footprint.
static func _structure_look(def: Dictionary) -> Dictionary:
	var r: Dictionary = STRUCTURES.get(def.get("id", ""), {})
	if String(def.get("id", "")) == "forge" and FORGE_LOOK != "":   # 0.84 (art): the designer's pick
		r = FORGE_LOOKS.get(FORGE_LOOK, r)
	if String(def.get("id", "")) == "hut" and ROOF_LOOK != "":   # 0.84 (roof): the designer's pick
		r = hut_look(ROOF_LOOK)
	if String(def.get("id", "")) == "god_temple" and TEMPLE_LOOK != "":   # 1.2 (shrine_art): the pick
		r = TEMPLE_LOOKS.get(TEMPLE_LOOK, r)
	if r.is_empty() or not has_sheets() or def.has("finds"):
		return {}
	if int(r.size[0]) != int(def.footprint[0]) or int(r.size[1]) != int(def.footprint[1]):
		return {}
	return r


## 0.84 (roof): STRUCTURES.hut with its ridge (HUT_RIDGE) as ROOF_LOOKS[look], in the ridge's place;
## "" or an unknown look is the hut as it is. Made once a look.
static func hut_look(look: String) -> Dictionary:
	if not ROOF_LOOKS.has(look):
		return STRUCTURES.hut
	var key := "hut look " + look
	if not _cache.has(key):
		var r: Dictionary = STRUCTURES.hut.duplicate(true)
		var parts := []
		var put := false
		for p in r.all:
			if p in HUT_RIDGE:
				if not put:
					parts.append_array(ROOF_LOOKS[look].ridge)
					put = true
				continue
			parts.append(p)
		r.all = parts
		r.winter = ROOF_LOOKS[look].get("winter", [])
		_cache[key] = r
	return _cache[key]


## 0.84 (roof): a structure's picture with its look's own snow (its "winter" parts) laid on, for
## the map to snowcap in winter; a look without any (every look but a picked ridge's) is `tex` itself.
static func winter_dress(def: Dictionary, tex: Texture2D) -> Texture2D:
	var r := _structure_look(def)
	if tex == null or r.get("winter", []).is_empty():
		return tex
	var key := "winter dress %d" % tex.get_instance_id()
	if not _season_cache.has(key):
		var img := tex.get_image().duplicate() as Image
		img.convert(Image.FORMAT_RGBA8)
		_season_cache[key] = ImageTexture.create_from_image(winter_image(r, img))
	return _season_cache[key]


## A look's "winter" parts laid over its picture `img` (changed and returned).
static func winter_image(r: Dictionary, img: Image) -> Image:
	_place(img, r.get("winter", []), {})
	return img


## 0.40: how many tiles a structure's sprite stands above its footprint (a watchtower is
## drawn tall): the map draws it that much higher, so its foot stays on the footprint.
static func rise(def: Dictionary) -> int:
	var made := Assets.row("structure:" + String(def.get("id", "")))   # 1.4: a made picture is as tall as it is
	if made.has("size"):
		return int(made.size[1]) / TILE - int(def.footprint[1])
	return int(_structure_look(def).get("rise", 0))


## 0.40: whether a structure's look names its chimney, and where smoke leaves it, in pixels
## from its footprint's top-left (map_fx draws the smoke while a fire burns there; 0.46: a
## chimney without a fire of its own, the smokehouse's and the workshop's, smokes while the
## place is lived in).
## 0.54.1: whether snow lies on a structure as on a roof (patches over its upper part), or
## only on its tops (a look with "snow": "tops": the quarry works' shear-legs would vanish
## under the patches, and the stall's awning come out piebald, red stripes white, cream not).
static func roofed(def: Dictionary) -> bool:
	return String(_structure_look(def).get("snow", "")) != "tops"


static func has_chimney(def: Dictionary) -> bool:
	return _structure_look(def).has("chimney")


static func chimney(def: Dictionary) -> Vector2:
	var r := _structure_look(def)
	var c: Vector2i = r.get("chimney", Vector2i.ZERO)
	return Vector2(c.x, c.y - int(r.get("rise", 0)) * TILE)


## 1.4 (view/assets.gd): the picture an artist made for a structure ("unlit", "winter"; "" as it is),
## falling back to their plain one for "unlit"; null for none.
static func _made_structure(def: Dictionary, how: String) -> Image:
	var id := "structure:" + String(def.get("id", ""))
	if not Assets.has(id):
		return null
	return Assets.image(id + ":" + how if how != "" and Assets.has(id + ":" + how) else id)


## Whether the map draws a structure under snow: not a pile, nor an open fire (0.54.1: the forge's
## chimney and hearth take it).
static func takes_snow(def: Dictionary) -> bool:
	return not bool(def.get("loose", false)) and not (def.has("burns") and def.get("capacity", 0) == 0 and not has_chimney(def))


## A structure's picture in winter: the artist's own where they made one, else `tex` with snow on it
## (0.31+; 0.84: a picked ridge's own snow first).
static func in_winter(def: Dictionary, tex: Texture2D) -> Texture2D:
	var id := "structure:%s:winter" % def.get("id", "")
	if Assets.has(id):
		if not _cache.has(id):
			_cache[id] = ImageTexture.create_from_image(Assets.image(id))
		return _cache[id]
	return snowcapped(winter_dress(def, tex), roofed(def))


## A structure's sprite, the size of its footprint (and its `rise` above that): the table's
## block of tiles, with its fire lit or out; anything the table doesn't know (or of another
## size) is generated.
static func structure(def: Dictionary, lit := true) -> ImageTexture:
	var key := "structure %s %s %s" % [def.get("id", ""), def.footprint, lit]
	if _cache.has(key):
		return _cache[key]
	var tex: ImageTexture = null
	var made := _made_structure(def, "" if lit else "unlit")   # 1.4: an artist's (its fire out only where they drew it)
	if made != null:
		_cache[key] = ImageTexture.create_from_image(made)
		return _cache[key]
	var r := _structure_look(def)
	if def.has("bridge"):   # 0.44: a section running east-west, banks both sides (the Build tab's picture)
		tex = bridge(def, "x", true, true)
		_cache[key] = tex
		return tex
	if String(def.get("id", "")) == "snare_trap":   # 0.96: a snare, set (lit) or sprung empty (`snare_image`)
		tex = ImageTexture.create_from_image(snare_image("set" if lit else "fox"))
		_cache[key] = tex
		return tex
	if String(def.get("id", "")) == "fish_trap":   # 1.1: a fish trap (`fish_trap_image`)
		tex = ImageTexture.create_from_image(fish_trap_image("set" if lit else "otter"))
		_cache[key] = tex
		return tex
	if String(def.get("id", "")) == "cairn":   # 0.95: a cairn of stones (`_cairn_image`), its glow the map's own
		tex = ImageTexture.create_from_image(_cairn_image(lit))
		_cache[key] = tex
		return tex
	if def.has("finds"):   # 0.34: a ruin, drawn here
		tex = ImageTexture.create_from_image(_site_image(String(def.get("id", "")), int(def.footprint[0]) * TILE, int(def.footprint[1]) * TILE))
		_cache[key] = tex
		return tex
	if bool(def.get("fallen", false)):   # 0.47: a building nobody mended (systems/wear.gd)
		tex = ImageTexture.create_from_image(fallen_image(def))
		_cache[key] = tex
		return tex
	if not r.is_empty():
		tex = ImageTexture.create_from_image(look_image(r, lit, def.has("burns")))
	else:
		tex = _gen_structure(def, lit)
	_cache[key] = tex
	return tex


## 1.7 (assets_in_that_look): the part of a structure's picture that is its fire's own light (a hut's window
## panes, the forge's fire, the flames of a campfire): what is bright in its lit picture and not so in its
## picture with the fire out. {tex: that part alone, spots: [[its middle, how wide], ...] a window or a fire
## each, in pixels from the picture's top left}; {} for a kind that looks the same lit and out. Made once a kind.
static func fire_light(def: Dictionary) -> Dictionary:
	var key := "fire light " + String(def.get("id", ""))
	if _cache.has(key):
		return _cache[key]
	_cache[key] = {}
	var a := _fire_image(def, true)
	var b := _fire_image(def, false)
	if a == null or b == null or a.get_size() != b.get_size():
		return {}
	var img := Image.create(a.get_width(), a.get_height(), false, Image.FORMAT_RGBA8)
	var cols := {}   # column -> [pixels, the sum of their rows]
	for y in a.get_height():
		for x in a.get_width():
			var c := a.get_pixel(x, y)
			if c.a > 0.5 and c.r > 0.6 and c.r - c.b > 0.45 and c != b.get_pixel(x, y):
				img.set_pixel(x, y, c)
				var k: Array = cols.get(x, [0, 0])
				cols[x] = [int(k[0]) + 1, int(k[1]) + y]
	var spots := []
	var from := -1
	var last := -1
	var sum := [0, 0]
	for x in range(0, a.get_width() + 8):
		if cols.has(x):
			if from < 0:
				from = x
			last = x
			sum = [int(sum[0]) + int(cols[x][0]), int(sum[1]) + int(cols[x][1])]
		elif from >= 0 and x - last > 6:
			spots.append([Vector2((from + last + 1) * 0.5, float(sum[1]) / float(sum[0]) + 0.5), last - from + 1])
			from = -1
			sum = [0, 0]
	if not spots.is_empty():
		_cache[key] = {"tex": ImageTexture.create_from_image(img), "spots": spots}
	return _cache[key]


## `structure`'s picture as an image, without asking the screen for it back.
static func _fire_image(def: Dictionary, lit: bool) -> Image:
	var made := _made_structure(def, "" if lit else "unlit")
	if made != null:
		return made
	var r := _structure_look(def)
	return look_image(r, lit, true) if not r.is_empty() else structure(def, lit).get_image()


## A look of the table (STRUCTURES, FORGE_LOOKS) composed as an image, its fire lit or out
## (0.84: apart from `structure`, so tools/mock_art084.gd can draw a look that isn't wired in).
static func look_image(r: Dictionary, lit := true, burns := false) -> Image:
	var img := Image.create(int(r.size[0]) * TILE, (int(r.size[1]) + int(r.get("rise", 0))) * TILE, false, Image.FORMAT_RGBA8)
	var swap: Dictionary = r.get("swap", {})
	_place(img, r.all, swap, burns)
	_place(img, r.get("lit" if lit else "unlit", []), swap, burns)
	return img


# --- 0.82: the longship three tiles long (sim/systems/rafts.gd `long`, `hull_tiles`) ---------------
## The designer: "Make it three tiles long and pivot around the center tile... people stand one on
## each tile." One picture a facing (8), drawn here pixel by pixel rather than turning a side-on
## picture (a 45-degree turn of pixel art smears it): a long narrow hull seen from above at the
## map's slant, its dark deck crossed by thwarts between light gunwales, round shields red and gold
## along both rails, its near side's planks showing below it (the deck dropped HULL_SIDE px down
## the screen, so every facing has the same 3/4 look and the light from the top left), a stem at
## each end, the prow's curled into a head; and, upright whatever the facing, the mast and the
## striped sail (`longship_sail`) over the centre tile, or the sail furled on its yard while it is
## moored (`longship_furled`). Each is made once and kept.
## 0.82b: the mast and sail are their own picture (`long_rig`, the rig, HULL_RIG_SIZE at HULL_RIG_AT
## on the hull's canvas) so the map can draw a ridden boat's sail among its riders (the one behind
## the mast under it, the rest over it), over the hull without them (`long_hull_bare`); the whole
## picture (`long_hull`, moored) is the bare hull with the rig laid on it, the same pixels as before.
## The canvas is HULL_SIZE with the centre tile at (16..32, 32..48): its centre, HULL_PIVOT, is the
## boat's place, and the point the map turns it about.
const HULL_SIZE := Vector2i(48, 64)
const HULL_PIVOT := Vector2(24, 40)
const HULL_MID := Vector2(24, 41)    # the hull's middle: a pixel below the tile's, so feet stand in it
const HULL_HALF := 4.6               # half the deck's width
const HULL_HALF_LEN := 23.0          # half its length, along a side (three tiles less a pixel at each end)
const HULL_HALF_LEN_DIAG := 27.0     # and on a diagonal (the tiles' centres are further apart that way)
const HULL_SIDE := 3                 # px of the near side's planks below the deck
const HULL_PAL := {"o": "3e2c1b", "h": "8a5a2b", "H": "6b4523", "l": "a8743c", "d": "5a3c20", "t": "9a6834",
		"m": "5a3a1e", "y": "d6b25e", "r": "b03a2e", "e": "f0d890"}
const HULL_HAS := ["longship", "oxcart"]   # the boats drawn so (1.5: and the oxcart, `long_cart`) (any other long boat is drawn as before)
const HULL_RIG_AT := Vector2i(10, 16)   # 0.82b: the rig's top-left on the hull's canvas (0.84: x 10, for the wider sail)
const HULL_RIG_SIZE := Vector2i(28, 25) # the mast (canvas x 23-24, its cap at y 16, its foot at y 40) and the sail on its yard (0.84: 28 wide for the 24 px sail, was 16)
const HULL_SEAT_DIAG := 12           # 0.82b: on a diagonal a rider stands this many px along each axis from the helm,
const HULL_SEAT_LIFT := 3            # and this many higher, so their feet are on the deck's middle line where the
                                     # hull narrows (at a tile's centre they stood half off its end, in the water)
const HULL_SEAT_BEHIND := 20         # 0.82b: facing north or south, the rider at the far end stands this far up (not 16), so their head shows over the sail

## 1.5 (oxcart_long): an oxcart lying along `face`, three tiles on the hulls' canvas, its middle the driver's
## seat: the wagon on the tile behind, and on the tile ahead the shafts its cow stands between.
const CART_AT := {"oxcart_side": Vector2i(0, 20), "oxcart_south": Vector2i(15, 9), "oxcart_north": Vector2i(15, 21)}
const CART_LIFT := 6   # px a driver sits above the ground, on the bed

static func long_cart(face: Vector2i) -> Texture2D:
	var key := "long cart %s" % face
	if not _cache.has(key):
		var part := "oxcart_side" if face.x != 0 else ("oxcart_south" if face.y > 0 else "oxcart_north")
		var cut := _drawn(part)
		var img := Image.create(HULL_SIZE.x, HULL_SIZE.y, false, Image.FORMAT_RGBA8)
		img.blit_rect(cut, Rect2i(Vector2i.ZERO, cut.get_size()), CART_AT[part])
		if face.x < 0:
			img.flip_x()
		_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


# --- 1.5 (gate_side_on): a gate in a wall running north and south ----------------------------------
## The designer: "Need to make it obvious it's a gate though so players aren't thinking they're stuck
## when they aren't." The way through is open to the eye: the gate's picture is its two posts in the
## wall's line with the door standing open off the far one (`gate_ns`), and whatever stands next to the
## south, which would hide it, is drawn from GATE_OPEN px lower (`beside_gate`).
const GATE_NS := {   # by the gate: its post, its door, and how far in from the tile's west side the post stands
	"wooden_gate": ["gatepost_wood", "gate_leaf_wood", 4],
	"stone_gate": ["gatepost_stone", "gate_leaf_stone", 3],
	"thorn_gate": ["gatepost_thorn", "gate_leaf_thorn", 4],
}
const GATE_NS_AT := Vector2i(0, -20)   # the picture's place from its tile's corner
const GATE_OPEN := 12


static func has_gate_ns(def: Dictionary) -> bool:
	return GATE_NS.has(String(def.get("id", "")))


## `far` and `near`: whether it has its post on that side (gates side by side are one wide one).
static func gate_ns(def: Dictionary, far := true, near := true, winter := false) -> Texture2D:
	var key := "gate ns %s %s %s %s" % [def.id, far, near, winter]
	if not _cache.has(key):
		var g: Array = GATE_NS[String(def.id)]
		var post := _drawn(g[0])
		var leaf := _drawn(g[1])
		var img := Image.create(TILE * 2, 48, false, Image.FORMAT_RGBA8)
		if far:
			img.blend_rect(leaf, Rect2i(Vector2i.ZERO, leaf.get_size()), Vector2i(int(g[2]) + post.get_width() - 2, 5))
			img.blend_rect(post, Rect2i(Vector2i.ZERO, post.get_size()), Vector2i(g[2], 3))
		if near:
			img.blend_rect(post, Rect2i(Vector2i.ZERO, post.get_size()), Vector2i(g[2], 28))
		var tex: Texture2D = ImageTexture.create_from_image(img)
		_cache[key] = snowcapped(tex, false) if winter else tex
	return _cache[key]


## A wall or a post with the way through gates left clear. `rows`: the gates' tiles down its footprint,
## -1 for the one just north of it.
static func beside_gate(def: Dictionary, rows: Array, winter := false) -> Texture2D:
	var key := "beside gate %s %s %s" % [def.id, rows, winter]
	if _cache.has(key):
		return _cache[key]
	var tex: Texture2D = structure(def)
	var own := winter and Assets.has("structure:%s:winter" % def.id)   # (an artist's winter is cut as it is; ours falls on the cut wall)
	if own:
		tex = in_winter(def, tex)
	var full: Image = tex.get_image()
	var tall := int(def.footprint[1])
	if full.get_size() == Vector2i(TILE, (tall + 1) * TILE):   # (an artist's of another height stays whole)
		full = full.duplicate()
		full.convert(Image.FORMAT_RGBA8)
		tex = ImageTexture.create_from_image(_opened(def, full, rows) if tall > 1 else _shorter(full, 8, 14) if not def.has("caps") else _shorter(full, GATE_OPEN, 15))
	_cache[key] = snowcapped(tex, false) if winter and not own else tex
	return _cache[key]


## A one-tile picture made `by` px shorter: its top `keep` px moved down over its middle.
static func _shorter(full: Image, by: int, keep: int) -> Image:
	var out := Image.create(full.get_width(), full.get_height(), false, Image.FORMAT_RGBA8)
	out.blit_rect(full, Rect2i(0, 0, TILE, keep), Vector2i(0, by))
	out.blit_rect(full, Rect2i(0, keep + by, TILE, full.get_height() - keep - by), Vector2i(0, keep + by))
	return out


## A north-south wall with gates in it: each stretch between them has a whole wall's top and its foot.
static func _opened(def: Dictionary, full: Image, rows: Array) -> Image:
	var tall := int(def.footprint[1])
	var cut := full.duplicate()   # the wall from GATE_OPEN down
	var look := _structure_look(def)
	if Assets.row("structure:" + String(def.id)).is_empty() and String(look.all[0][2]) == "stake":   # (stakes stand whole: the first ones left out, not sawn through)
		look = look.duplicate()
		look["all"] = look["all"].filter(func(e): return int(e[1].y) >= GATE_OPEN + 3)
		cut = look_image(look)
	cut.fill_rect(Rect2i(0, 0, TILE, GATE_OPEN), Color(0, 0, 0, 0))
	if String(look.all[0][2]) == "wall_ns":
		cut.fill_rect(Rect2i(2, GATE_OPEN, 12, 1), Color(String(DRAWN.wall_ns.pal.o)))
	var out := Image.create(full.get_width(), full.get_height(), false, Image.FORMAT_RGBA8)
	var a := 0
	while a < tall:
		if a in rows:
			a += 1
			continue
		var b := a
		while b + 1 < tall and not (b + 1) in rows:
			b += 1
		var from: Image = cut if (a - 1) in rows else full
		var high := (b - a + 2) * TILE   # (with the row it rises over)
		out.blit_rect(from, Rect2i(0, 0, TILE, high - TILE), Vector2i(0, a * TILE))
		out.blit_rect(full, Rect2i(0, tall * TILE, TILE, TILE), Vector2i(0, a * TILE + high - TILE))
		a = b + 1
	return out


static func has_long_hull(def: Dictionary) -> bool:
	return String(def.get("id", "")) in HULL_HAS


## The three-tile picture of a long boat lying along `face`, its sail set (`sail`) or furled: the
## bare hull with the rig laid on it.
static func long_hull(face: Vector2i, sail := true) -> ImageTexture:
	var key := "long hull %d %d %s" % [face.x, face.y, sail]
	if not _cache.has(key):
		var img := _long_hull_image(face)
		var rig := _long_rig_image(sail)
		img.blend_rect(rig, Rect2i(Vector2i.ZERO, HULL_RIG_SIZE), HULL_RIG_AT)
		_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


## 0.82b: the hull alone, with no mast or sail (a ridden longship: its rig is drawn among the riders).
static func long_hull_bare(face: Vector2i) -> ImageTexture:
	var key := "long hull bare %d %d" % [face.x, face.y]
	if not _cache.has(key):
		_cache[key] = ImageTexture.create_from_image(_long_hull_image(face))
	return _cache[key]


## 0.82b: the mast and the sail set (or furled), upright whatever the facing: HULL_RIG_SIZE, to be
## drawn with its top-left at HULL_RIG_AT on the hull's canvas (its mast's foot on the deck's middle).
static func long_rig(sail := true) -> ImageTexture:
	var key := "long rig %s" % sail
	if not _cache.has(key):
		_cache[key] = ImageTexture.create_from_image(_long_rig_image(sail))
	return _cache[key]


## 0.82b: where a rider at the bow (`end` 1) or the stern (-1) stands from the helm, in px, so that
## their feet (as the helm's: the sprite's bottom rows, a few px below its place) are on the deck.
## Along a side, a tile's centre (the deck is wide there, and the helm's feet are as low), but the
## far end's rider facing north or south a little further out, so their head shows over the sail; on a
## diagonal the hull narrows toward its ends, so a little in from the tile's centre and raised onto
## the deck's middle line.
static func hull_seat(face: Vector2i, end: int) -> Vector2:
	if face.x == 0 and face.y * end < 0:   # north or south, the end up the screen: behind the sail, so a little further out, the head over it
		return Vector2(0, -HULL_SEAT_BEHIND)
	if face.x == 0 or face.y == 0:
		return Vector2(face) * 16.0 * float(end)
	return Vector2(face) * float(HULL_SEAT_DIAG * end) - Vector2(0, HULL_SEAT_LIFT)


static func _hull_width(u: float, half_len: float) -> float:
	if absf(u) >= half_len:
		return -1.0
	return HULL_HALF * pow(1.0 - (u / half_len) * (u / half_len), 0.55)


## [u along toward the bow, v across, the half-width there] for a pixel on the deck, else [].
static func _on_deck(x: int, y: int, along: Vector2, half_len: float) -> Array:
	var p := Vector2(x + 0.5, y + 0.5) - HULL_MID
	var u := p.dot(along)
	var v := p.dot(Vector2(-along.y, along.x))
	var w := _hull_width(u, half_len)
	return [u, v, w] if w > 0.0 and absf(v) <= w else []


static func _long_hull_image(face: Vector2i) -> Image:
	var along := Vector2(face).normalized()
	var half_len := HULL_HALF_LEN if face.x == 0 or face.y == 0 else HULL_HALF_LEN_DIAG
	var g := []   # letters, as DRAWN's rows
	for y in HULL_SIZE.y:
		var row := []
		row.resize(HULL_SIZE.x)
		row.fill(".")
		g.append(row)
	for y in HULL_SIZE.y:
		for x in HULL_SIZE.x:
			var d := _on_deck(x, y, along, half_len)
			if not d.is_empty():
				var u: float = d[0]
				if absf(d[1]) > float(d[2]) - 1.15:
					g[y][x] = "l"   # the gunwale
				elif posmod(floori(u + 100.0), 5) == 0 and absf(u) < half_len - 5.0:
					g[y][x] = "t"   # a thwart
				else:
					g[y][x] = "d"
				continue
			for k in range(1, HULL_SIDE + 1):
				if not _on_deck(x, y - k, along, half_len).is_empty():
					g[y][x] = "h" if k < HULL_SIDE else "H"
					break
	var lined := []
	for y in HULL_SIZE.y:
		lined.append(g[y].duplicate())
	for y in HULL_SIZE.y:
		for x in HULL_SIZE.x:
			if g[y][x] != ".":
				continue
			for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q := Vector2i(x, y) + o
				if q.x >= 0 and q.y >= 0 and q.x < HULL_SIZE.x and q.y < HULL_SIZE.y and g[q.y][q.x] != ".":
					lined[y][x] = "o"
					break
	g = lined
	for i in range(-3, 4):   # the shields, along both rails
		var u := i * 5.5
		for side in [-1, 1]:
			var w := _hull_width(u, half_len) - 0.6
			var at := HULL_MID + along * u + Vector2(-along.y, along.x) * float(side) * w
			for oy in [-1, 0]:
				for ox in [-1, 0]:
					_put(g, floori(at.x + ox + 0.5), floori(at.y + oy + 0.5), "r" if posmod(i + side, 2) == 1 else "y")
	for end in [1, -1]:   # the stems: the prow's tall and curled into a head, the stern's short
		var tall := 7 if end == 1 else 4
		var tip := HULL_MID + along * float(end) * (half_len - 1.0)
		var x0 := floori(tip.x)
		var y0 := floori(tip.y)
		for k in tall:
			_put(g, x0, y0 - k, "h")
			for xx in [x0 - 1, x0 + 1]:
				if xx >= 0 and xx < HULL_SIZE.x and y0 - k >= 0 and g[y0 - k][xx] == ".":
					g[y0 - k][xx] = "o"
		var c := signi(face.x * end) if face.x != 0 else 1   # the way it curls on the screen
		var top := y0 - tall
		var bits: Array = [[0, 0, "h"], [c, -1, "h"], [2 * c, -1, "h"], [2 * c, 0, "e"], [0, -1, "o"], [c, -2, "o"], [2 * c, -2, "o"], [3 * c, -1, "o"], [3 * c, 0, "o"], [c, 0, "o"], [2 * c, 1, "o"]] if end == 1 \
				else [[0, 0, "h"], [0, -1, "o"], [-c, 0, "h"], [-c, -1, "o"], [-2 * c, 0, "o"], [-c, 1, "o"]]
		for b in bits:
			_put(g, x0 + int(b[0]), top + int(b[1]), String(b[2]))
	var img := Image.create(HULL_SIZE.x, HULL_SIZE.y, false, Image.FORMAT_RGBA8)
	for y in HULL_SIZE.y:
		for x in HULL_SIZE.x:
			if g[y][x] != ".":
				img.set_pixel(x, y, Color(String(HULL_PAL[g[y][x]])))
	return img


## The rig: the mast upright from the deck's middle (canvas x 23-24, y 17-40, capped at 16) and the
## sail on its yard from canvas y 18, in the rig's own frame (HULL_RIG_AT less).
static func _long_rig_image(sail: bool) -> Image:
	var img := Image.create(HULL_RIG_SIZE.x, HULL_RIG_SIZE.y, false, Image.FORMAT_RGBA8)
	var mast := Color(String(HULL_PAL.m))
	for y in range(17, int(HULL_MID.y)):
		img.set_pixel(23 - HULL_RIG_AT.x, y - HULL_RIG_AT.y, mast)
		img.set_pixel(24 - HULL_RIG_AT.x, y - HULL_RIG_AT.y, mast)
	var top_c := Color(String(HULL_PAL.o))
	img.set_pixel(23 - HULL_RIG_AT.x, 16 - HULL_RIG_AT.y, top_c)
	img.set_pixel(24 - HULL_RIG_AT.x, 16 - HULL_RIG_AT.y, top_c)
	var cloth := _drawn("longship_sail" if sail else "longship_furled")
	img.blend_rect(cloth, Rect2i(Vector2i.ZERO, cloth.get_size()), Vector2i(24 - cloth.get_width() / 2, 18) - HULL_RIG_AT)
	return img


static func _put(g: Array, x: int, y: int, ch: String) -> void:
	if x >= 0 and y >= 0 and x < HULL_SIZE.x and y < HULL_SIZE.y:
		g[y][x] = ch


## 0.45: a little flag on a pole, planted in the middle of the field or plan the player has
## promised to help with (MapView): the pole's foot is the image's bottom row at FLAG_POLE_X.
const FLAG_POLE_X := 2

static func flag() -> ImageTexture:
	if _cache.has("flag"):
		return _cache["flag"]
	var img := Image.create(10, 14, false, Image.FORMAT_RGBA8)
	var pole := Color("5a3d22")
	var cloth := Color("d8432f")
	var light := Color("f06a4f")
	var dark := Color("27160c")
	for y in range(1, 14):
		img.set_pixel(FLAG_POLE_X, y, pole)
		img.set_pixel(FLAG_POLE_X - 1, y, dark)
	img.set_pixel(FLAG_POLE_X, 0, Color("e8c860"))   # the knob
	for y in range(1, 7):
		var w := 7 - absi(y - 3)
		for x in range(FLAG_POLE_X + 1, mini(10, FLAG_POLE_X + 1 + w)):
			img.set_pixel(x, y, light if y < 3 else cloth)
	for x in range(FLAG_POLE_X - 1, FLAG_POLE_X + 2):
		img.set_pixel(x, 13, dark)   # a little earth at its foot
	var tex := ImageTexture.create_from_image(img)
	_cache["flag"] = tex
	return tex


## 0.45: a pen with the hurdles left out where it opens onto a pen beside it
## (Livestock.open_edges: [[side, i]]). The rail along a side still runs to the corner where
## the side across it is fenced, so the joined pens read as one ring of fence.
static func pen(def: Dictionary, open: Array) -> ImageTexture:
	if open.is_empty():
		return structure(def)
	var key := "pen %s %s" % [def.get("id", ""), open]
	if _cache.has(key):
		return _cache[key]
	var img: Image = structure(def).get_image().duplicate()
	var w := int(def.footprint[0])
	var h := int(def.footprint[1])
	var opened := {}
	for o in open:
		opened["%s%d" % [o[0], int(o[1])]] = true
	var post := 4   # the side hurdles' width in pixels (the pen's look)
	for o in open:
		var side := String(o[0])
		var i := int(o[1])
		var r := Rect2i()
		match side:
			"n", "s":
				r = Rect2i(i * TILE, 0 if side == "n" else (h - 1) * TILE, TILE, TILE)
				if i == 0 and not opened.has("w%d" % (0 if side == "n" else h - 1)):
					r = Rect2i(r.position.x + post, r.position.y, r.size.x - post, r.size.y)
				if i == w - 1 and not opened.has("e%d" % (0 if side == "n" else h - 1)):
					r.size.x -= post
			"w", "e":
				r = Rect2i(0 if side == "w" else w * TILE - post, i * TILE, post, TILE)
				if i == 0 and not opened.has("n%d" % (0 if side == "w" else w - 1)):
					r = Rect2i(r.position.x, r.position.y + TILE, r.size.x, 0)
				if i == h - 1 and not opened.has("s%d" % (0 if side == "w" else w - 1)):
					r.size.y = 0
		if r.size.x > 0 and r.size.y > 0:
			img.fill_rect(r, Color(0, 0, 0, 0))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


## 0.44: a bridge section, a tile: `axis` "x" runs east-west, "y" north-south; `lo` and `hi`
## say whether the bank is at its west/north and east/south edge (an end post or the arch's
## pier there). Seen from the south and a little above, as the huts are: an east-west
## bridge shows its south face (the beam and posts into the water; the arch and its
## shadow), a north-south one its parapets and the shade it throws east on the water.
## 1.7 (assets_in_that_look): and by where it is (`at`) one of BRIDGES, its planks' or flags' tones in another
## order, one weathered grey or with a knot in it, so a long one isn't the same section over and over.
const BRIDGES := 4

static func bridge(def: Dictionary, axis: String, lo := false, hi := false, at := Vector2i.ZERO) -> ImageTexture:
	var look := String(STRUCTURES.get(def.get("id", ""), {}).get("bridge", "stone" if float(def.get("bridge", {}).get("move_cost", 1.0)) < 1.0 else "timber"))
	var v := posmod(at.x + 2 * at.y if axis == "x" else at.y + 2 * at.x, BRIDGES)
	var key := "bridge %s %s %s %s %d" % [look, axis, lo, hi, v]
	if _cache.has(key):
		return _cache[key]
	var img := _bridge_image(look, axis, lo, hi, v)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


const BRIDGE_WOOD := ["e0ab79", "d29d6c", "c58f5c", "bd8958", "b88453"]   # the huts' timber
const BRIDGE_OLD := Color("b3a088")
const BRIDGE_STONE := ["c4c4bd", "b8b8b1", "a3a39c", "96968f"]             # the stone house's grey


static func _bridge_image(look: String, axis: String, lo: bool, hi: bool, v := 0) -> Image:
	var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	var line := Color("3d2a1a") if look == "timber" else Color("4a4843")
	var px := func(x: int, y: int, c: Color) -> void:
		if x >= 0 and y >= 0 and x < TILE and y < TILE:
			img.set_pixel(x, y, c)
	var shade := Color(0.05, 0.12, 0.18, 0.45)   # what the bridge throws on the water
	if look == "timber":
		var gap := Color("7a5432")      # between planks
		var post := Color("5e4127")
		var rail := Color("c58f5c")
		var rail_lo := Color("9a6a40")
		var beam := Color("8d6640")
		var plank_at := func(i: int) -> Color:   # planks of a few tones, as laid
			if v > 0 and i == [0, 3, 1, 4][v]:
				return BRIDGE_OLD   # (1.7: one gone grey)
			return Color(BRIDGE_WOOD[(i * 7 + 3 + v * 2) % BRIDGE_WOOD.size()])
		var knot: Vector2i = [Vector2i(10, 6), Vector2i(4, 5), Vector2i(13, 7), Vector2i(7, 4)][v]   # (along the way, across it from the deck's edge)
		if axis == "x":
			# The deck (rows 3-10): planks laid across the way, a gap every third pixel.
			for y in range(3, 11):
				for x in TILE:
					var c: Color = plank_at.call(x / 3)
					if x % 3 == 2:
						c = gap
					elif y == 3:
						c = c.darkened(0.25)   # in the north rail's shade
					elif y == 10:
						c = c.darkened(0.1)
					elif Vector2i(x, y - 1) == knot:
						c = c.darkened(0.3)
					px.call(x, y, c)
			# The south face: the edge beam, its line, the shade it throws on the water.
			for x in TILE:
				px.call(x, 11, beam)
				px.call(x, 12, beam.darkened(0.3))
				px.call(x, 13, Color(shade, 0.5))
				px.call(x, 14, Color(shade, 0.25))
			for x in [4, 12]:   # piles down into the water, a ripple at each
				for y in range(11, 15):
					px.call(x, y, post if y < 14 else post.darkened(0.2))
				px.call(x - 1, 15, Color("cfe8ef", 0.8))
				px.call(x + 1, 15, Color("cfe8ef", 0.8))
			# Rails: the north one behind the deck, the south one before it; posts at the ends
			# where it meets a bank, and one midway.
			for x in TILE:
				px.call(x, 1, rail)
				px.call(x, 2, rail_lo)
				px.call(x, 8, rail)
				px.call(x, 9, rail_lo)
			var posts := [8]
			if lo:
				posts.append(1)
			if hi:
				posts.append(TILE - 2)
			for x in posts:
				for y in range(0, 4):
					px.call(x, y, post.lightened(0.25) if y == 0 else post)
				for y in range(7, 12):
					px.call(x, y, post.lightened(0.25) if y == 7 else post)
		else:
			# Running north-south: planks across (east-west), rails each side, shade to the east.
			for y in TILE:
				for x in range(3, 13):
					var c: Color = plank_at.call(y / 3)
					if y % 3 == 2:
						c = gap
					elif x == 3:
						c = c.darkened(0.2)   # under the west rail's lee
					elif Vector2i(y, x - 2) == knot:
						c = c.darkened(0.3)
					px.call(x, y, c)
				px.call(1, y, rail)
				px.call(2, y, rail_lo)
				px.call(12, y, rail)
				px.call(13, y, beam.darkened(0.3))   # the east edge, seen a little from the south
				px.call(14, y, Color(shade, 0.5))
				px.call(15, y, Color(shade, 0.25))
			var rows := [8]
			if lo:
				rows.append(0)
			if hi:
				rows.append(TILE - 2)
			for y in rows:
				for x in [1, 12]:
					px.call(x, y, post.lightened(0.25))
					px.call(x, y + 1, post)
					px.call(x + 1, y + 1, post.darkened(0.2))
		return img
	# stone: flagged deck, parapets of blocks, an arch below
	var flag := func(x: int, y: int) -> Color:
		var c := Color(BRIDGE_STONE[(x / 4 + (y / 3) * 3 + v * (1 + (y / 3) % 2)) % BRIDGE_STONE.size()])
		if (y % 3 == 2) or ((x + (y / 3) * 2) % 4 == 3):
			c = c.darkened(0.18)   # the joints
			if _h2(x + v * 16, y, 85) > 0.86:
				c = MOSS   # (1.7: moss in them, as in a stone path's)
		return c
	var cap := Color("d7d6cf")
	var face := Color("a3a39c")
	var face_dark := Color("7f7f78")
	if axis == "x":
		for y in range(4, 10):
			for x in TILE:
				px.call(x, y, flag.call(x, y))
		for x in TILE:   # the north parapet: a cap and a face, blocks every four
			px.call(x, 0, line)
			px.call(x, 1, cap)
			px.call(x, 2, face if x % 4 != 0 else face_dark)
			px.call(x, 3, face_dark)
			px.call(x, 10, cap)   # the south parapet, its face below
			px.call(x, 11, face if (x + 2) % 4 != 0 else face_dark)
		var arch_l := 2 if not lo else 4
		var arch_r := 13 if not hi else 11
		for x in TILE:   # the south face and the arch through it
			for y in range(12, 16):
				var c := face if (x + (y / 2) * 2) % 5 != 0 else face_dark
				if y == 15:
					c = face_dark
				px.call(x, y, c)
		var mid := (arch_l + arch_r) / 2.0
		var half := (arch_r - arch_l) / 2.0
		for x in range(arch_l, arch_r + 1):
			var dx := (x - mid) / maxf(1.0, half)
			var top := 13 + int(round(2.5 * dx * dx))   # the arch's curve
			for y in range(mini(top, 15), 16):
				px.call(x, y, Color("1f3a48") if y > top else Color("2e5566"))
			px.call(x, mini(top, 15) - 1, line)   # the voussoirs' edge
		for end in [[lo, 0], [hi, TILE - 2]]:   # where it meets the bank, the parapets end in a block
			if end[0]:
				for x in range(end[1], end[1] + 2):
					for y in [0, 9]:
						px.call(x, y, line)
						px.call(x, y + 1, cap)
						px.call(x, y + 2, face)
						px.call(x, y + 3, face_dark)
	else:
		for y in TILE:   # shade east, parapets west and east, flags between
			px.call(15, y, shade)
			for x in range(4, 12):
				px.call(x, y, flag.call(x, y))
			px.call(0, y, line)
			px.call(1, y, face_dark)
			px.call(2, y, cap if y % 4 != 0 else face)
			px.call(3, y, face if y % 4 != 0 else face_dark)
			px.call(12, y, face if y % 4 != 1 else face_dark)
			px.call(13, y, cap if y % 4 != 1 else face)
			px.call(14, y, line)
		for end in [[lo, 0], [hi, TILE - 3]]:   # the parapets end in a block at the bank
			if end[0]:
				for x in [0, 1, 2, 3, 11, 12, 13, 14]:
					px.call(x, end[1], line if x in [0, 14] else cap)
					px.call(x, end[1] + 1, cap if x not in [0, 14] else line)
					px.call(x, end[1] + 2, face_dark if x not in [0, 14] else line)
	return img


## A field, the size of its footprint: turned soil with rounded corners (the ground shows
## round it), furrowed, and its crop by stage (Farming.stage): "" bare; "sprouting" small
## shoots; "growing" green plants; "ripe" the same gone gold; "failed" blackened.
## 1.7 (assets_in_that_look): no two side by side alike: by where it stands (`at`, its corner's tile) it is one of
## FIELDS, its clods, its furrows' wandering, and each plant's shade, lean, and place a little its own.
const FIELDS := 4

static func field(def: Dictionary, stage: String, at := Vector2i.ZERO) -> ImageTexture:
	var fp: Array = def.footprint
	var v := posmod(floori(float(at.x) / float(fp[0])) + 2 * floori(float(at.y) / float(fp[1])), FIELDS)
	var key := "field %s %s %d" % [fp, stage, v]
	if _cache.has(key):
		return _cache[key]
	var made := Assets.image("field:" + (stage if stage != "" else "bare"))   # 1.4: an artist's, a tile square, set over the whole of it
	if made != null:
		var whole := Image.create(int(fp[0]) * TILE, int(fp[1]) * TILE, false, Image.FORMAT_RGBA8)
		for y in int(fp[1]):
			for x in int(fp[0]):
				whole.blit_rect(made, Rect2i(0, 0, TILE, TILE), Vector2i(x, y) * TILE)
		_cache[key] = ImageTexture.create_from_image(whole)
		return _cache[key]
	if not has_sheets():
		return _gen_field(def, stage)
	var tw := int(fp[0])
	var th := int(fp[1])
	var img := Image.create(tw * TILE, th * TILE, false, Image.FORMAT_RGBA8)
	var b: Dictionary = BLOBS[FIELD.soil]
	var s: Vector2i = b.slice
	var sheet := _sheet(LAND)
	for ty in th:
		for tx in tw:
			for q in 4:   # quarter by quarter, so a field one tile wide still has both its edges
				var right := q % 2 == 1
				var low := q >= 2
				var px := (0 if tx == 0 else 1) if not right else (2 if tx == tw - 1 else 1)
				var py := (0 if ty == 0 else 1) if not low else (2 if ty == th - 1 else 1)
				var qo := Vector2i(8 if right else 0, 8 if low else 0)
				img.blit_rect(sheet, Rect2i((s + Vector2i(px, py)) * PITCH + qo, Vector2i(8, 8)), Vector2i(tx, ty) * TILE + qo)
	for y in range(4, th * TILE - 2, 4):   # furrows
		for x in range(1, tw * TILE - 1):
			var fy := y + (1 if _smooth(x + v * 41, y, 7.0, 81) > 0.62 else 0)   # (wandering a pixel)
			var c := img.get_pixel(x, fy)
			if c.a > 0.0:
				img.set_pixel(x, fy, c.darkened(0.14))
	for i in 9 * tw * th:   # clods, a lit one and its shade
		var p := Vector2i(2 + int(_h2(i, v, 82) * (tw * TILE - 5)), 2 + int(_h2(i, v, 83) * (th * TILE - 5)))
		var c := img.get_pixelv(p)
		if c.a > 0.0 and img.get_pixelv(p + Vector2i(1, 1)).a > 0.0:
			img.set_pixelv(p, c.lightened(0.13))
			img.set_pixelv(p + Vector2i(1, 0), img.get_pixelv(p + Vector2i(1, 0)).lightened(0.07))
			img.set_pixelv(p + Vector2i(0, 1), img.get_pixelv(p + Vector2i(0, 1)).darkened(0.16))
	if FIELD.has(stage):
		var st: Dictionary = FIELD[stage]
		if not _cache.has("plants " + stage):   # as it is, a shade darker, a shade lighter, and each leaning the other way
			_cache["plants " + stage] = []
			for shade: float in [1.0, 0.9, 1.07]:
				var plant := _swapped(LAND, st.plant, st.get("swap", {})).duplicate() as Image
				plant.adjust_bcs(shade, 1.0, 1.0)
				_cache["plants " + stage].append(plant)
				plant = plant.duplicate()
				plant.flip_x()
				_cache["plants " + stage].append(plant)
		var plants: Array = _cache["plants " + stage]
		var gap: int = FIELD.gap
		var row := 0
		for y in range(0, th * TILE - gap + 1, gap):
			for x in range(2 if row % 2 == 0 else -2, tw * TILE - gap + 1, gap):
				if x >= 0:
					var n := int(_h2(x + v * 64, y, 84) * 60.0)
					var off := Vector2i((n / 6) % 3 - 1, (n / 18) % 2)
					img.blend_rect(plants[n % 6], Rect2i(0, 0, TILE, TILE), Vector2i(x - 4, y - 8) + off)
			row += 1
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


# --- people and animals ----------------------------------------------------------------

## A person, 16 x 16: one of the table's figures in a tunic of their own colour. `who`
## (their name) and the colour pick the figure, hair and skin, the same every time.
## `look` (the peoples): their people's definition, whose `skin`, `hair` (colours: one by
## the same hash), `beard` and `short` (rows taken out of the legs) dress the figure.
static func person(tunic: Color, who := "", look := {}) -> ImageTexture:
	var key := "person %s %s %s" % [tunic.to_html(false), who, look.get("id", "")]
	if _cache.has(key):
		return _cache[key]
	var tex: ImageTexture = null
	if has_sheets() and _sheet(FOLK) != null:
		var h := absi((who + "/" + tunic.to_html(false)).hash())
		var hair: Vector2i = FOLK_HAIR_BLOCKS[(h / 31) % FOLK_HAIR_BLOCKS.size()]
		if (h / 977) % 9 == 0:
			hair = FOLK_HAIR_WHITE
		tex = ImageTexture.create_from_image(_folk(FOLK_BODIES[h % FOLK_BODIES.size()], FOLK_LEGS[(h / 7) % FOLK_LEGS.size()],
				Vector2i((h / 13) % 4, (h / 53) % 4), hair + Vector2i((h / 101) % 4, (h / 211) % 2), tunic, bool(look.get("beard", false)), hair, look, h / 409))
	else:
		tex = _gen_person(tunic)
	_cache[key] = tex
	return tex


## 0.45: what someone looks like, from a hash of their entity id alone (the same every
## time, in every build, for old worlds too: nothing is saved). Each feature has its own
## salt, so two people who share one rarely share the next.
static func folk_look(id: int) -> Dictionary:
	var hair_block: Vector2i = FOLK_HAIR_BLOCKS[FOLK_HAIR_SHARE[_pick(id, "hair colour", FOLK_HAIR_SHARE.size())]]
	var hat := {}
	if _pick(id, "hat", FOLK_HAT_ONE_IN) == 0:
		hat = {"at": FOLK_HAT_KINDS[_pick(id, "hat kind", FOLK_HAT_KINDS.size())],
			"colour": FOLK_HAT_COLOURS[_pick(id, "hat colour", FOLK_HAT_COLOURS.size())]}
	return {
		"body": Vector2i(_pick(id, "face", FOLK_FACES), (FOLK_BODIES[_pick(id, "skin", FOLK_BODIES.size())] as Vector2i).y),
		"legs": FOLK_LEGS[_pick(id, "legs", FOLK_LEGS.size())],
		"trousers": FOLK_TROUSERS[_pick(id, "trousers", FOLK_TROUSERS.size())],
		"shirt": Vector2i(_pick(id, "cut", 4), _pick(id, "style", 4)),
		"hair_block": hair_block,
		"hair": FOLK_HAIR_CUTS[_pick(id, "hair cut", FOLK_HAIR_CUTS.size())],
		"tunic": FOLK_TUNICS[_pick(id, "tunic", FOLK_TUNICS.size())],
		"hat": hat,
		"pick": _pick(id, "people's hair", 997),
	}


## A number in [0, n) from the id and a salt: deterministic, no draw. The salt's
## String.hash and the id go through an integer mixer (String.hash of "id/salt" alone
## left neighbouring ids with the same hair and shirt).
static func _pick(id: int, salt: String, n: int) -> int:
	var x: int = (salt.hash() ^ (id * 0x9E3779B1)) & 0xFFFFFFFF
	x = ((x ^ (x >> 16)) * 0x45d9f3b) & 0xFFFFFFFF
	x = ((x ^ (x >> 16)) * 0x45d9f3b) & 0xFFFFFFFF
	x = x ^ (x >> 16)
	return x % maxi(1, n)


## 0.45: a villager's sprite, by their entity id (`folk_look`); `look` is their people's
## definition (skin, hair colours, beard, short), as for `person`; `old` greys their hair;
## `tunic` (a hex colour) overrides the dyed shirt: the map's own cast keep their colours.
static func villager(id: int, look := {}, old := false, tunic := "", hollow := 0) -> ImageTexture:
	var key := "villager %d %s %s %s" % [id, look.get("id", ""), old, tunic] + (" h%d" % hollow if hollow > 0 else "")
	if _cache.has(key):
		return _cache[key]
	var tex := ImageTexture.create_from_image(villager_image(id, look, old, tunic, {"hollow": hollow} if hollow > 0 else {}))
	_cache[key] = tex
	return tex


## 0.73: the villager's figure as an image (not cached), with `inner` (view/gear_art.gd): a
## `body_layer` laid over the shirt and a `head_layer` over the hair (in place of a hat), each a
## 16 x 16 layer on the folk sheet's grid, drawn before the figure is slimmed.
static func villager_image(id: int, look := {}, old := false, tunic := "", inner := {}) -> Image:
	var f := folk_look(id)
	if tunic != "":
		f.tunic = tunic
	if has_sheets() and _sheet(FOLK) != null:
		var block: Vector2i = FOLK_HAIR_WHITE if old else f.hair_block
		var extra := {"trousers": f.trousers, "hat": f.hat, "old": old}
		extra.merge(inner)
		return _folk(f.body, f.legs, f.shirt, block + f.hair, Color(String(f.tunic)), bool(look.get("beard", false)), block, look, int(f.pick), extra)
	return _gen_person(Color(String(f.tunic))).get_image()


## One of the folk: the layers laid over each other. `shirt` is the cut and style within
## the pale family, recoloured to `tunic`; `beard` adds one from the hair colour's block.
## `extra` (0.45): `trousers` dyes the legs (not the shoes), `hat` {at, colour} goes on
## top, `old` keeps a people's hair colours from tinting grey hair back.
static func _folk(body: Vector2i, legs: Vector2i, shirt: Vector2i, hair: Vector2i, tunic: Color, beard: bool, hair_block: Vector2i, look := {}, pick := 0, extra := {}) -> Image:
	var img := _cut(FOLK, body)
	if look.has("skin"):   # the peoples: an orc's green-grey, an elf's pale (0.99: or a tone chosen, PLAYER_SKINS)
		_tint(img, Color(String(look.skin)))
	if extra.has("eyes") and String(extra.eyes).is_valid_html_color():   # 0.99 (npe_eye_colour): the eyes' two pixels, before the hollow greys them
		for at in EYES_AT:
			img.set_pixel(at.x, at.y, Color(String(extra.eyes)))
	var hb := int(extra.get("hollow", 0))   # 0.86 (sim/systems/hollow.gd): the skin greyed by the hollow, band 1..4 (0.99: the eyes with it)
	if hb > 0:
		_ashen(img, hb)
	var whole := Rect2i(0, 0, TILE, TILE)
	var trousers := _cut(FOLK, legs)
	if extra.has("trousers"):
		_tint(trousers, Color(String(extra.trousers)))
	img.blend_rect(trousers, whole, LAYER)
	img.blend_rect(_cut(FOLK, legs + Vector2i(1, 0)), whole, LAYER)   # the shoes that go with them
	var cloth := _cut(FOLK, FOLK_SHIRT_AT + shirt)
	# The pale shirt is a pattern: its mid tone becomes the person's colour exactly, its
	# shades darker and lighter by how far they stand from it.
	var mid := 0.0
	var n := 0
	for y in TILE:
		for x in TILE:
			var c := cloth.get_pixel(x, y)
			if c.a > 0.5:
				mid += c.get_luminance()
				n += 1
	mid = mid / maxf(1.0, n)
	for y in TILE:
		for x in TILE:
			var c := cloth.get_pixel(x, y)
			if c.a <= 0.5:
				continue
			var l := c.get_luminance()
			var to := tunic if absf(l - mid) < 0.08 else (tunic.darkened(clampf((mid - l) * 1.6, 0.0, 0.5)) if l < mid else tunic.lightened(clampf((l - mid) * 1.4, 0.0, 0.45)))
			cloth.set_pixel(x, y, Color(to, c.a))
	img.blend_rect(cloth, whole, LAYER)
	if extra.has("body_layer"):   # 0.73: armour over the shirt, under the hair (view/gear_art.gd)
		img.blend_rect(extra.body_layer, whole, LAYER)
	var hairs: Array = look.get("hair", [])
	var hair_to = null if hairs.is_empty() or bool(extra.get("old", false)) else Color(String(hairs[absi(pick) % hairs.size()]))
	if beard:
		var b := _cut(FOLK, hair_block + Vector2i(1, 3))
		if hair_to != null:
			_tint(b, hair_to)
		if hb > 0:
			_ashen(b, hb)
		img.blend_rect(b, whole, LAYER)
	var top := drawn_hair(String(extra.hair_cut), hair_block) if extra.has("hair_cut") else _cut(FOLK, hair)   # 0.99: a cut drawn here (HAIR_DRAWN)
	if hair_to != null:
		_tint(top, hair_to)
	if hb > 0:
		_ashen(top, hb)   # 0.86: and the hair
	img.blend_rect(top, whole, LAYER)
	var hat: Dictionary = extra.get("hat", {})
	if extra.has("head_layer"):   # 0.73: what is worn on the head goes on in place of their own hat
		img.blend_rect(extra.head_layer, whole, LAYER)
		hat = {}
	if not hat.is_empty():
		var cap := _cut(FOLK, hat.at)
		_tint(cap, Color(String(hat.colour)))
		img.blend_rect(cap, whole, LAYER)
	var out := _slim(img)
	return _short(out, int(look.get("short", 0))) if int(look.get("short", 0)) > 0 else out


## 0.86: a layer drained toward a cold ash grey, a fifth of the way a band (four: most of it).
static func _ashen(layer: Image, band: int) -> void:
	var k := clampf(0.2 * float(band), 0.0, 0.85)
	for y in layer.get_height():
		for x in layer.get_width():
			var c := layer.get_pixel(x, y)
			if c.a <= 0.0:
				continue
			var l := c.get_luminance()
			layer.set_pixel(x, y, Color(c.lerp(Color(l * 0.95, l * 0.97, l * 1.06), k), c.a))


## The peoples: a layer recoloured about its own middle tone, as the shirt is to a tunic.
static func _tint(layer: Image, to: Color) -> void:
	var mid := 0.0
	var n := 0
	for y in layer.get_height():
		for x in layer.get_width():
			var c := layer.get_pixel(x, y)
			if c.a > 0.5:
				mid += c.get_luminance()
				n += 1
	mid = mid / maxf(1.0, n)
	for y in layer.get_height():
		for x in layer.get_width():
			var c := layer.get_pixel(x, y)
			if c.a <= 0.5:
				continue
			var l := c.get_luminance()
			var col := to if absf(l - mid) < 0.08 else (to.darkened(clampf((mid - l) * 1.6, 0.0, 0.5)) if l < mid else to.lightened(clampf((l - mid) * 1.4, 0.0, 0.45)))
			layer.set_pixel(x, y, Color(col, c.a))


## The peoples: a shorter figure (a dwarf): `rows` taken out of the legs (rows 11 and up),
## everything above moved down so the feet stay where they stand.
const SHORT_FROM_ROW := 11
static func _short(img: Image, rows: int) -> Image:
	var out := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	out.blit_rect(img, Rect2i(0, 0, TILE, SHORT_FROM_ROW), Vector2i(0, rows))
	out.blit_rect(img, Rect2i(0, SHORT_FROM_ROW + rows, TILE, TILE - SHORT_FROM_ROW - rows), Vector2i(0, SHORT_FROM_ROW + rows))
	return out


## 0.27 (playtest: "a bit too wide, everyone looks stocky as hell"): the sheet's bodies fill
## all sixteen pixels across. From the shoulders down the figure is drawn twelve wide
## instead (four columns are dropped, evenly, and the rest closed up about the middle); the
## head, eight wide, is left as it is.
const SLIM_FROM_ROW := 7
const SLIM_KEEP := [0, 1, 3, 4, 5, 7, 8, 10, 11, 12, 14, 15]

static func _slim(img: Image) -> Image:
	var out := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	out.blit_rect(img, Rect2i(0, 0, TILE, SLIM_FROM_ROW), Vector2i.ZERO)
	var left: int = (TILE - SLIM_KEEP.size()) / 2
	for x in TILE:  # the row above (the chin, and a shirt's collar and shoulder line): trimmed to the new width, not squeezed
		if x < left or x >= left + SLIM_KEEP.size():
			out.set_pixel(x, SLIM_FROM_ROW - 1, Color(0, 0, 0, 0))
	for y in range(SLIM_FROM_ROW, TILE):
		for i in SLIM_KEEP.size():
			out.set_pixel(left + i, y, img.get_pixel(int(SLIM_KEEP[i]), y))
	return out


## The player's character: one of the folk, with a look nobody else is given (`look`: their
## people's, as for `person`).
## 0.51: `mine` is the look chosen in the new-world flow (the entity's `ai.look`: `tunic` hex,
## `hair` "cut:shade" from PLAYER_CUTS and PLAYER_SHADES or a people's own hair colour as
## "#hex", `skin` a row of FOLK_BODIES); anything it doesn't say is FOLK_PLAYER's, so {} is
## the player as always drawn.
static func player(look := {}, mine := {}, hollow := 0) -> ImageTexture:
	var key := "player %s %s" % [look.get("id", ""), JSON.stringify(mine) if not mine.is_empty() else ""] + (" h%d" % hollow if hollow > 0 else "")
	if not _cache.has(key):
		if has_sheets() and _sheet(FOLK) != null:
			_cache[key] = ImageTexture.create_from_image(player_image(look, mine, {"hollow": hollow} if hollow > 0 else {}))
		else:
			_cache[key] = _gen_person(Color(String(mine.tunic)) if mine.has("tunic") and String(mine.tunic).is_valid_html_color() else Color("6a8a3a"))
	return _cache[key]


## 0.73: the player's figure as an image (not cached), with `inner` as for `villager_image`.
static func player_image(look := {}, mine := {}, inner := {}) -> Image:
	if not (has_sheets() and _sheet(FOLK) != null):
		return _gen_person(Color(String(mine.tunic)) if mine.has("tunic") and String(mine.tunic).is_valid_html_color() else Color("6a8a3a")).get_image()
	var p: Dictionary = player_parts(mine)
	var lk: Dictionary = look
	if p.has("hair_colour"):   # a people's own hair colour, chosen: that one, not one by the hash
		lk = look.duplicate()
		lk["hair"] = [p.hair_colour]
	# 0.99: a tone chosen (a people's own skin is still theirs: 1.2.1, unless the look says
	# `skin_over`, a skin chosen over it, in which case a tone or a skin of the sheet is drawn instead)
	var over: bool = int(mine.get("skin_over", 0)) == 1 and mine.has("skin")
	if p.has("skin_tone") and (over or not look.has("skin")):
		if lk == look:
			lk = look.duplicate()
		lk["skin"] = p.skin_tone
	elif over and look.has("skin"):   # one of the sheet's own skins, untinted
		if lk == look:
			lk = look.duplicate()
		lk.erase("skin")
	var ex: Dictionary = inner
	for k in ["eyes", "hair_cut"]:   # 0.99: the eyes chosen, a cut drawn here
		if p.has(k):
			if ex == inner:
				ex = inner.duplicate()
			ex[k] = p[k]
	return _folk(p.body, p.legs, p.shirt, p.hair, Color(String(p.tunic)), bool(look.get("beard", false)), p.get("hair_block", p.hair), lk, 0, ex)


## 0.51: the choices the new-world flow offers for the player's look, drawn from the folk
## sheet's own cuts and shades: [id, label, cut within a hair block, words] and [id, label, block].
## 0.99 (npe_hair_styles; the designer: "a braid and braids is just one braid on either side. Let's add
## shaved and Mohawk to hair options. And wild hair"): "braid" is the one braid (left), "braids" the
## sheet's two, one each side (it was the right-hand braid alone; "plaits", the two, is folded into it
## and kept only so an older look still reads: PLAYER_CUTS_OLD); shaved, mohawk and wild are drawn here
## (HAIR_DRAWN, a cut of NO_CUT).
const NO_CUT := Vector2i(-1, -1)
const PLAYER_CUTS := [["short", "Short", Vector2i(0, 0), "cut short"], ["long", "Long", Vector2i(1, 0), "worn long"], ["cropped", "Cropped", Vector2i(0, 1), "cropped"],
		["braid", "A braid", Vector2i(1, 1), "in a braid"], ["braids", "Braids", Vector2i(3, 1), "in two braids"], ["bowl", "Bowl", Vector2i(2, 2), "in a bowl cut"],
		["shaved", "Shaved", NO_CUT, "shaved close"], ["mohawk", "Mohawk", NO_CUT, "in a mohawk"], ["wild", "Wild", NO_CUT, "worn wild"]]
const PLAYER_CUTS_OLD := [["plaits", "Plaits", Vector2i(3, 1), "in two braids"]]
## The drawn cuts, a hair layer on the folk sheet's grid (drawn a pixel left, as the sheet's): "a" the
## block's dark line, "b" its colour, "o" and "s" the same thinly (stubble, the skin showing through).
## The face (x 6-11, rows 4-6 here) is left clear so the eyes show.
const HAIR_DRAWN := {
	"shaved": ["................", "................", "......oooooo....", ".....osssssso...", ".....s......s...",
		"................"],
	"mohawk": ["........aa......", ".......abba.....", ".......abba.....", "........bb......", "................"],
	"wild": ["......a..a.a....", "....a.abaabaa...", "...aabbbbbbbaa..", "..abbbbbbbbbbba.", "..abbb......bba.",
		".abba.......abba", "..abb.......bba.", ".abba.......abba", "..aba.......aba.", "...a.........ba.",
		".............a.."],
}
const HAIR_THIN := {"o": 0.75, "s": 0.6}   # the stubble's alpha (above _tint's half, so a people's colour still tints it)
const PLAYER_SHADES := [["brown", "Brown", Vector2i(19, 0)], ["red", "Red", Vector2i(23, 0)], ["fair", "Fair", Vector2i(19, 4)],
		["dark", "Dark", Vector2i(23, 4)], ["grey", "Grey", Vector2i(19, 8)]]
const PLAYER_HAIR := "braid:brown"   # FOLK_PLAYER's: (19, 0) + (1, 1)
## 0.99 (npe_skin_colour; the designer: "more options for skin colour - think BG3 (greys, purples,
## greens)"): `skin` past FOLK_BODIES is one of these tones, the lightest body tinted to it (as a
## people's own skin is): greys, purples, greens, and blues. The hollow greys it as it greys the rest.
const PLAYER_SKINS := ["b4b2ac", "8e9096", "6a6d76", "a88cc0", "7a5a96", "92ae72", "5f8048", "86a2c4", "4f6a96"]
## 0.99 (npe_eye_colour; the designer: "Let me pick eye colour (purples, pinks, gold, along with the
## normal colours)"): [id, label, colour], laid on the face's two eye pixels (EYES_AT, the body tile's:
## the sheet draws them in its line colour). None chosen (every look before 0.99): as the sheet draws.
const PLAYER_EYES := [["brown", "Brown", "6b4423"], ["hazel", "Hazel", "8f6e2c"], ["blue", "Blue", "4a7cc4"], ["green", "Green", "4a8c3c"],
		["grey", "Grey", "8c949c"], ["dark", "Dark", "2a201c"], ["purple", "Purple", "7a3aac"], ["violet", "Violet", "a070e0"],
		["pink", "Pink", "e46aa8"], ["gold", "Gold", "e2b22e"]]
const EYES_AT := [Vector2i(6, 5), Vector2i(9, 5)]
const PLAYER_EYE := "brown"   # the creation's first choice


## A skin choice's words-free swatch count: the sheet's bodies, then the tones.
static func skin_count() -> int:
	return FOLK_BODIES.size() + PLAYER_SKINS.size()


## 0.99: a drawn cut (HAIR_DRAWN) in a hair block's two colours (its short cut's line and fill).
static func drawn_hair(id: String, block: Vector2i) -> Image:
	var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	if not HAIR_DRAWN.has(id):
		return img
	var src := _cut(FOLK, block)
	var line := src.get_pixel(6, 2)
	var fill := src.get_pixel(6, 3)
	var rows: Array = HAIR_DRAWN[id]
	for y in rows.size():
		var r := String(rows[y])
		for x in mini(TILE, r.length()):
			var ch := r[x]
			match ch:
				"a":
					img.set_pixel(x, y, line)
				"b":
					img.set_pixel(x, y, fill)
				"o":
					img.set_pixel(x, y, Color(line, HAIR_THIN.o))
				"s":
					img.set_pixel(x, y, Color(fill, HAIR_THIN.s))
	return img


## FOLK_PLAYER with the chosen look laid over it (see `player`); `hair_colour` set when the
## shade is a people's own colour (hex), drawn on the brown block.
static func player_parts(mine := {}) -> Dictionary:
	var p: Dictionary = FOLK_PLAYER.duplicate()
	if mine.is_empty():
		return p
	if mine.has("tunic") and String(mine.tunic).is_valid_html_color():
		p.tunic = String(mine.tunic).trim_prefix("#")
	if mine.has("skin"):
		var k := int(mine.skin)
		if k >= FOLK_BODIES.size() and k < skin_count():   # 0.99: a tone, on the lightest body
			p.body = Vector2i(FOLK_PLAYER.body.x, (FOLK_BODIES[0] as Vector2i).y)
			p["skin_tone"] = "#" + String(PLAYER_SKINS[k - FOLK_BODIES.size()])
		else:
			p.body = Vector2i(FOLK_PLAYER.body.x, (FOLK_BODIES[clampi(k, 0, FOLK_BODIES.size() - 1)] as Vector2i).y)
	for e in PLAYER_EYES:   # 0.99
		if e[0] == String(mine.get("eyes", "")):
			p["eyes"] = "#" + String(e[2])
	var hair := String(mine.get("hair", ""))
	if hair != "":
		var cut: Vector2i = FOLK_PLAYER.hair - FOLK_PLAYER.hair_block
		for c in PLAYER_CUTS + PLAYER_CUTS_OLD:
			if c[0] == hair.get_slice(":", 0):
				cut = c[2]
				if cut == NO_CUT:
					p["hair_cut"] = String(c[0])
					cut = Vector2i.ZERO
		var shade := hair.get_slice(":", 1) if hair.contains(":") else ""
		var block: Vector2i = FOLK_PLAYER.hair_block
		if shade.begins_with("#") and shade.is_valid_html_color():
			p["hair_colour"] = shade
		else:
			for s in PLAYER_SHADES:
				if s[0] == shade:
					block = s[2]
		p.hair_block = block
		p.hair = block + cut
	return p


## An animal, 16 x 16, facing right: drawn from the table, or, for one the table doesn't
## know, the generated quadruped (or bird) in its definition's colour.
static func animal(def: Dictionary, colour: Color) -> ImageTexture:
	var id: String = def.get("id", "")
	var key := "animal %s" % id
	if Assets.has("animal:" + id):   # 1.4: an artist's
		if not _cache.has(key):
			_cache[key] = ImageTexture.create_from_image(Assets.image("animal:" + id))
		return _cache[key]
	if not ANIMALS.has(id):
		return _gen_animal(def, colour)
	if not _cache.has(key):
		var a: Dictionary = ANIMALS[id]
		var pal := {}
		for k in a.pal:
			pal[k] = Color(String(a.pal[k]))
		pal["o"] = (pal["b"] as Color).darkened(0.42)
		var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
		for y in mini(TILE, a.rows.size()):
			var row: String = a.rows[y]
			for x in mini(TILE, row.length()):
				var ch := row[x]
				if pal.has(ch):
					img.set_pixel(x, y, pal[ch])
		_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


## 1.5 (cow_up_and_down; the designer: "if we could draw the cow not-side-on when the cart is heading up or
## down that would be good"): an animal in the shafts, drawn the way it heads: its back going up the screen, its
## front coming down it, and side on otherwise, or where there's no such picture of it.
static func in_harness(def: Dictionary, colour: Color, way: Vector2i) -> ImageTexture:
	if way.y != 0:
		var turned := "%s:%s" % [def.get("id", ""), "front" if way.y > 0 else "back"]
		if ANIMALS.has(turned):
			return animal({"id": turned}, colour)
	return animal(def, colour)


static func _is_outline(c: Color) -> bool:
	return c.get_luminance() < 0.2 and c.a > 0.0


# ============================== generated art: the fallback ============================
# What everything looked like before the sheets, and still does for anything the table
# has no tile for: drawn in code from the definition: its colour, plus a motif chosen
# from its tags (trees for forest, waves for water...).

static func _terrain_tile(img: Image, o: Vector2i, t: Dictionary, seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var base := Color(t.colour)
	img.fill_rect(Rect2i(o, Vector2i(TILE, TILE)), base)
	for i in 14:
		var c := base.lightened(0.08) if rng.randf() < 0.5 else base.darkened(0.1)
		img.set_pixelv(o + Vector2i(rng.randi_range(0, TILE - 1), rng.randi_range(0, TILE - 1)), c)
	var tags: Array = t.get("tags", [])
	var jitter := Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 1))
	if "berries" in tags:
		_blob(img, o, Vector2i(8, 8) + jitter, 5, base.darkened(0.2), base.lightened(0.05))
		for i in 4:
			_px(img, o, Vector2i(8, 8) + jitter + Vector2i(rng.randi_range(-3, 3), rng.randi_range(-3, 2)), Color("c2413a"))
	elif "forest" in tags:
		_px(img, o, Vector2i(8, 13) + jitter, BARK)
		_px(img, o, Vector2i(8, 14) + jitter, BARK)
		_blob(img, o, Vector2i(8, 7) + jitter, 5, base.darkened(0.25), base.lightened(0.08))
	elif "reeds" in tags:
		for i in 5:
			var x := rng.randi_range(2, 13)
			var h := rng.randi_range(3, 6)
			for y in h:
				_px(img, o, Vector2i(x, 14 - y), Color("c8c47a") if y == h - 1 else base.lightened(0.15))
	elif "water" in tags and not t.walkable:
		for i in 3:
			var x := rng.randi_range(1, 9)
			var y := 3 + i * 5 + rng.randi_range(-1, 1)
			for dx in 4:
				_px(img, o, Vector2i(x + dx, y), base.lightened(0.25))
	elif "water" in tags:
		for i in 3:
			var s := Vector2i(rng.randi_range(2, 12), rng.randi_range(2, 12))
			img.fill_rect(Rect2i(o + s, Vector2i(2, 2)), STONE)
	elif "rock" in tags and t.walkable:  # slice 6: broken rock: darker specks and pale chips, rust where there's ore
		for i in 12:
			_px(img, o, Vector2i(rng.randi_range(0, 15), rng.randi_range(0, 15)), base.darkened(0.35))
		for i in 5:
			var p := Vector2i(rng.randi_range(1, 13), rng.randi_range(1, 14))
			_px(img, o, p, base.lightened(0.2))
			_px(img, o, p + Vector2i(1, 0), base.lightened(0.12))
		if "ore" in tags:
			for i in 3:
				_px(img, o, Vector2i(rng.randi_range(2, 13), rng.randi_range(2, 13)), Color("a0522d"))
	elif not t.walkable:
		_blob(img, o, Vector2i(8, 9) + jitter, 5, base, base.lightened(0.2))
		for i in 4:
			_px(img, o, Vector2i(10, 12) + jitter + Vector2i(i - 1, 0), base.darkened(0.3))


## A rough disc: `c` filled, with `hi` on its upper-left edge.
static func _blob(img: Image, o: Vector2i, centre: Vector2i, r: int, c: Color, hi: Color) -> void:
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			var d := x * x + y * y
			if d <= r * r - 1:
				_px(img, o, centre + Vector2i(x, y), hi if (x + y < -r + 2 and d > (r - 2) * (r - 2)) else c)


static func _px(img: Image, o: Vector2i, p: Vector2i, c: Color) -> void:
	if p.x >= 0 and p.y >= 0 and p.x < TILE and p.y < TILE:
		img.set_pixelv(o + p, c)


## Generated: a structure's sprite, the size of its footprint. Dwellings (capacity > 0) look like a
## cottage, fires like a fire, drying racks like a rack, anything else like a crate.
static func _gen_structure(def: Dictionary, lit := true) -> ImageTexture:
	var fp: Array = def.footprint
	var w: int = fp[0] * TILE
	var h: int = fp[1] * TILE
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var tags: Array = def.get("station_tags", [])
	if def.get("capacity", 0) > 0:
		_cottage(img, w, h)
	elif "forge" in tags:  # before "fire": a forge is a fire station too (slice 6)
		_forge(img, w, h, lit)
	elif "fire" in tags:
		_fire(img, w, h, lit)
	elif "drying" in tags:
		_rack(img, w, h)
	elif "pen" in tags:
		_pen(img, w, h)
	elif bool(def.get("chest", false)):   # 0.99 (sim/systems/chest.gd)
		_chest_art(img, w, h)
	else:
		img.fill_rect(Rect2i(2, 2, w - 4, h - 4), Color("8a6240"))
		img.fill_rect(Rect2i(3, 3, w - 6, h - 6), Color("a87c52"))
	return ImageTexture.create_from_image(img)


## 0.99: a personal chest: a small lidded box of split poles, banded and clasped, low in its tile
## (it stands inside a hut, so it is drawn over the roof, small enough to read as furniture).
static func _chest_art(img: Image, w: int, h: int) -> void:
	var x0 := 3
	var y0 := h - 11
	var cw := w - 6
	var wood := Color("9a6a3a")
	var dark := Color("6a4424")
	var band := Color("3d3a36")
	img.fill_rect(Rect2i(x0, y0, cw, 9), BARK)                    # outline
	img.fill_rect(Rect2i(x0 + 1, y0 + 1, cw - 2, 3), Color("b07c46"))   # the lid
	img.fill_rect(Rect2i(x0 + 1, y0 + 5, cw - 2, 3), wood)            # the box
	img.fill_rect(Rect2i(x0 + 1, y0 + 4, cw - 2, 1), dark)            # the lid's seam
	for bx in [x0 + 2, x0 + cw - 3]:                                   # iron bands
		img.fill_rect(Rect2i(bx, y0 + 1, 1, 7), band)
	img.fill_rect(Rect2i(x0 + cw / 2 - 1, y0 + 3, 2, 3), Color("d8b04a"))   # the clasp


## A pen (livestock, slice 5): hurdles round the footprint's edge, posts at the corners
## and between, two rails, a gate gap at the bottom, the ground showing through and a
## little straw inside.
static func _pen(img: Image, w: int, h: int) -> void:
	var rail := Color("8a5a2b")
	var post := BARK
	var straw := Color("d9c27a")
	for x in range(2, w - 2):
		if x < w / 2 - 3 or x > w / 2 + 3:
			img.set_pixel(x, h - 4, rail)  # bottom rail, with the gate gap
			img.set_pixel(x, h - 6, rail)
		img.set_pixel(x, 3, rail)
		img.set_pixel(x, 5, rail)
	for y in range(3, h - 3):
		img.set_pixel(2, y, rail)
		img.set_pixel(4, y, rail)
		img.set_pixel(w - 3, y, rail)
		img.set_pixel(w - 5, y, rail)
	for p in [Vector2i(1, 2), Vector2i(w - 4, 2), Vector2i(1, h - 7), Vector2i(w - 4, h - 7), Vector2i(w / 2 - 1, 2), Vector2i(1, h / 2 - 2), Vector2i(w - 4, h / 2 - 2),
			Vector2i(w / 2 - 6, h - 7), Vector2i(w / 2 + 3, h - 7)]:
		img.fill_rect(Rect2i(p, Vector2i(3, 6)), post)
	for i in 14:  # straw: a fixed scatter, no randomness in the art
		var sx := 7 + (i * 7) % (w - 14)
		var sy := 8 + (i * 5) % (h - 16)
		img.set_pixel(sx, sy, straw)
		img.set_pixel(sx + 1, sy, straw.darkened(0.15))


## A forge (slice 6), the size of its footprint: a stone hearth with a chimney on the left,
## its mouth glowing when lit (dark when cold), an anvil on a stump on the right and the
## bellows between, on a floor of trodden ash.
static func _forge(img: Image, w: int, h: int, lit := true) -> void:
	var mortar := STONE.darkened(0.35)
	var ash := Color("4a4540")
	var iron := Color("3a3a3e")
	img.fill_rect(Rect2i(1, h - 5, w - 2, 4), ash)
	# The hearth: a block of stones, courses marked by mortar, and a chimney above it.
	var hx := 2
	var hy := int(h * 0.3)
	var hw := int(w * 0.5)
	img.fill_rect(Rect2i(hx, hy, hw, h - hy - 3), STONE)
	for y in range(hy + 3, h - 3, 4):
		img.fill_rect(Rect2i(hx, y, hw, 1), mortar)
		for x in range(hx + ((y / 4) % 2) * 2, hx + hw, 4):
			img.set_pixel(x, y + 2, mortar)
	img.fill_rect(Rect2i(hx + 2, 2, 5, hy - 1), STONE.darkened(0.15))  # chimney
	img.fill_rect(Rect2i(hx + 2, 2, 5, 1), mortar)
	# The mouth: embers and a yellow heart when lit, else cold and black.
	var mouth := Rect2i(hx + 3, h - 12, hw - 6, 8)
	img.fill_rect(mouth, Color("1c1410"))
	if lit:
		img.fill_rect(Rect2i(mouth.position + Vector2i(1, 2), mouth.size - Vector2i(2, 3)), Color("e2572b"))
		img.fill_rect(Rect2i(mouth.position + Vector2i(mouth.size.x / 2 - 1, 4), Vector2i(3, 3)), Color("ffd36a"))
		img.set_pixel(mouth.position.x + 2, mouth.position.y + 3, Color("ffd36a"))
	else:
		img.fill_rect(Rect2i(mouth.position + Vector2i(2, mouth.size.y - 3), Vector2i(mouth.size.x - 4, 1)), Color("8a847c"))
	# The bellows: a leather wedge between the hearth and the anvil.
	var bx := hx + hw + 1
	img.fill_rect(Rect2i(bx, h - 11, 3, 6), Color("7a4a2a"))
	img.fill_rect(Rect2i(bx + 1, h - 13, 1, 2), BARK)
	# The anvil, on a stump: a dark block with a horn, over bark.
	var ax := bx + 4
	var aw := w - ax - 2
	img.fill_rect(Rect2i(ax + 1, h - 8, aw - 2, 4), BARK)                  # stump
	img.fill_rect(Rect2i(ax, h - 12, aw, 4), iron)                         # body
	img.fill_rect(Rect2i(ax, h - 12, aw, 1), iron.lightened(0.35))         # face
	img.fill_rect(Rect2i(ax + aw - 1, h - 11, 1, 1), iron)                 # horn
	img.set_pixel(ax + aw - 1, h - 12, iron.lightened(0.35))
	img.fill_rect(Rect2i(ax + 2, h - 9, aw - 4, 1), iron.lightened(0.1))  # waist


static func _cottage(img: Image, w: int, h: int) -> void:
	var wall := Color("e8d6b0")
	var top := int(h * 0.55)
	img.fill_rect(Rect2i(4, top, w - 8, h - top - 2), wall)
	img.fill_rect(Rect2i(4, h - 3, w - 8, 1), Color("b89c74"))
	var door := Rect2i(w / 2 - 3, h - 12, 7, 10)
	img.fill_rect(door, Color("6b3f24"))
	img.fill_rect(Rect2i(8, top + 4, 6, 5), Color("ffb440"))
	img.set_pixel(10, top + 6, Color("ffe08a"))
	# Thatched roof: a trapezoid with darker courses and an eave.
	for y in range(3, top + 2):
		var inset := int((top + 2 - y) * 0.55)
		for x in range(1 + inset, w - 1 - inset):
			var c := Color("c98f3e") if (y % 4) != 0 else Color("a8732e")
			img.set_pixel(x, y, c)
	img.fill_rect(Rect2i(1, top + 1, w - 2, 2), Color("8a5a2b"))
	img.fill_rect(Rect2i(w - 14, 1, 4, 8), Color("6b5a4e"))  # chimney


static func _fire(img: Image, w: int, h: int, lit := true) -> void:
	var c := Vector2i(w / 2, h / 2 + 1)
	for a in 8:
		var p := c + Vector2i(roundi(cos(a * PI / 4) * 6), roundi(sin(a * PI / 4) * 5))
		img.fill_rect(Rect2i(p - Vector2i(1, 1), Vector2i(2, 2)), STONE)
	img.fill_rect(Rect2i(c.x - 4, c.y + 1, 8, 2), BARK if lit else Color("3a3430"))
	if not lit:  # cold ashes
		for p in [Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, -1)]:
			img.set_pixelv(c + p, Color("8a847c"))
		return
	for p in [Vector2i(0, -5), Vector2i(-1, -4), Vector2i(0, -4), Vector2i(1, -3), Vector2i(-2, -2), Vector2i(-1, -2),
			Vector2i(0, -2), Vector2i(1, -2), Vector2i(2, -1), Vector2i(-2, -1), Vector2i(-1, -1), Vector2i(0, -1),
			Vector2i(1, -1), Vector2i(-2, 0), Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]:
		img.set_pixelv(c + p, Color("e2572b"))
	for p in [Vector2i(0, -2), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(0, 0), Vector2i(-1, 0)]:
		img.set_pixelv(c + p, Color("ffd36a"))


## Generated: a field (slice 4), the size of its footprint: turned soil in furrows with a low bank
## round it, and its crop by stage (Farming.stage): "" bare; "sprouting" a few shoots;
## "growing" green rows; "ripe" gold rows with heavy heads; "failed" blackened stalks.
static func _gen_field(def: Dictionary, stage: String) -> ImageTexture:
	var fp: Array = def.footprint
	var w: int = fp[0] * TILE
	var h: int = fp[1] * TILE
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var soil := Color("6b4a2e")
	img.fill_rect(Rect2i(0, 0, w, h), soil)
	for y in range(2, h - 1, 4):  # furrows across the field
		img.fill_rect(Rect2i(1, y, w - 2, 1), soil.darkened(0.25))
		img.fill_rect(Rect2i(1, y + 1, w - 2, 1), soil.lightened(0.08))
	var bank := soil.darkened(0.4)
	img.fill_rect(Rect2i(0, 0, w, 1), bank)
	img.fill_rect(Rect2i(0, h - 1, w, 1), bank)
	img.fill_rect(Rect2i(0, 0, 1, h), bank)
	img.fill_rect(Rect2i(w - 1, 0, 1, h), bank)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	match stage:
		"sprouting":
			for y in range(1, h - 2, 4):
				for x in range(2, w - 2, 3):
					img.set_pixel(x, y, Color("8fcf5a"))
		"growing":
			for y in range(0, h - 2, 4):
				for x in range(2, w - 2, 2):
					img.set_pixel(x, y + 1, Color("5f9a3a"))
					img.set_pixel(x, y, Color("8fcf5a") if rng.randf() < 0.5 else Color("5f9a3a"))
		"ripe":
			for y in range(0, h - 2, 4):
				for x in range(2, w - 2, 2):
					img.set_pixel(x, y + 1, Color("c9a23a"))
					img.set_pixel(x, y, Color("eacb5a"))
					if y > 0 and rng.randf() < 0.4:
						img.set_pixel(x, y - 1, Color("f3dd7a"))
		"failed":
			for y in range(0, h - 2, 4):
				for x in range(2, w - 2, 2):
					img.set_pixel(x, y + 1, Color("2a2420"))
					if rng.randf() < 0.6:
						img.set_pixel(x, y, Color("3a3028"))
	return ImageTexture.create_from_image(img)


static func _rack(img: Image, w: int, h: int) -> void:
	img.fill_rect(Rect2i(3, 3, 2, h - 4), BARK)
	img.fill_rect(Rect2i(w - 5, 3, 2, h - 4), BARK)
	img.fill_rect(Rect2i(3, 4, w - 6, 1), Color("7a4a2a"))
	for x in range(7, w - 6, 3):
		img.fill_rect(Rect2i(x, 5, 2, 3), Color("b8543a"))


## Generated: a person, 16 x 16, standing on a soft shadow.
static func _gen_person(tunic: Color) -> ImageTexture:
	var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	for x in range(4, 12):
		img.set_pixel(x, 15, Color(0, 0, 0, 0.35))
	for x in range(3, 13):
		if x > 3 and x < 12:
			img.set_pixel(x, 14, Color(0, 0, 0, 0.25))
	img.fill_rect(Rect2i(5, 1, 6, 5), Color("e0b48a"))     # face
	img.fill_rect(Rect2i(5, 1, 6, 2), Color("4a2f1e"))     # hair
	img.set_pixel(5, 3, Color("4a2f1e"))
	img.set_pixel(10, 3, Color("4a2f1e"))
	img.set_pixel(7, 4, Color("3a2a20"))
	img.set_pixel(9, 4, Color("3a2a20"))
	img.fill_rect(Rect2i(4, 6, 8, 6), tunic)               # tunic
	img.fill_rect(Rect2i(4, 6, 8, 1), tunic.lightened(0.2))
	img.fill_rect(Rect2i(3, 7, 1, 4), Color("e0b48a"))     # hands
	img.fill_rect(Rect2i(12, 7, 1, 4), Color("e0b48a"))
	img.fill_rect(Rect2i(5, 12, 2, 3), Color("5a4632"))    # legs
	img.fill_rect(Rect2i(9, 12, 2, 3), Color("5a4632"))
	return ImageTexture.create_from_image(img)


## Generated: an animal, 16 x 16, facing right on a soft shadow: a quadruped in its definition's
## colour. Hostile ones have pointed ears and a bared tooth; the others round ears; a kept
## one (tag "livestock") a pair of horns, and a "bird" is drawn as one (slice 5).
## Placeholder art like the rest: a new animal in the data gets a look with no art work.
static func _gen_animal(def: Dictionary, colour: Color) -> ImageTexture:
	var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	var hostile: bool = def.get("hostile", false)
	var tags: Array = def.get("tags", [])
	for x in range(2, 14):
		img.set_pixel(x, 15, Color(0, 0, 0, 0.3))
	var dark := colour.darkened(0.3)
	var light := colour.lightened(0.2)
	if "bird" in tags:
		_bird(img, colour, dark, light)
		return ImageTexture.create_from_image(img)
	img.fill_rect(Rect2i(3, 7, 9, 5), colour)              # body
	img.fill_rect(Rect2i(3, 7, 9, 1), light)               # back
	img.fill_rect(Rect2i(4, 11, 7, 1), dark)               # belly
	img.fill_rect(Rect2i(10, 4, 5, 4), colour)             # head
	img.fill_rect(Rect2i(13, 6, 2, 2), dark)               # muzzle
	img.set_pixel(12, 5, Color("1c1410"))                  # eye
	if hostile:
		for p in [Vector2i(10, 3), Vector2i(13, 3)]:         # pointed ears
			img.set_pixelv(p, colour)
			img.set_pixelv(p + Vector2i(0, -1), dark)
		img.set_pixel(13, 8, Color("f1e4cf"))              # a tooth
	else:
		img.fill_rect(Rect2i(10, 3, 2, 1), dark)           # round ears
		img.fill_rect(Rect2i(13, 3, 2, 1), dark)
		if "livestock" in tags:                            # horns, swept back
			img.set_pixel(11, 2, Color("6b5a4e"))
			img.set_pixel(10, 1, Color("6b5a4e"))
			img.set_pixel(14, 2, Color("6b5a4e"))
			img.set_pixel(13, 1, Color("6b5a4e"))
	img.fill_rect(Rect2i(4, 12, 2, 3), dark)               # legs
	img.fill_rect(Rect2i(9, 12, 2, 3), dark)
	img.fill_rect(Rect2i(1, 6, 2, 1), colour)              # tail
	img.set_pixel(0, 5, dark if hostile else colour)
	return ImageTexture.create_from_image(img)


## A hen-sized bird facing right: a round body, a small head with a comb and a beak, a
## tail fanned up at the back, two thin legs.
static func _bird(img: Image, colour: Color, dark: Color, light: Color) -> void:
	img.fill_rect(Rect2i(4, 8, 7, 4), colour)              # body
	img.fill_rect(Rect2i(5, 7, 5, 1), light)
	img.fill_rect(Rect2i(5, 12, 5, 1), dark)
	img.fill_rect(Rect2i(9, 5, 3, 3), colour)              # head
	img.set_pixel(10, 4, Color("c43a2a"))                  # comb
	img.set_pixel(11, 4, Color("c43a2a"))
	img.set_pixel(12, 6, Color("e8b040"))                  # beak
	img.set_pixel(11, 5, Color("1c1410"))                  # eye
	img.set_pixel(3, 7, dark)                              # tail
	img.set_pixel(2, 6, dark)
	img.set_pixel(3, 6, colour)
	img.fill_rect(Rect2i(6, 12, 1, 3), Color("e8b040"))    # legs
	img.fill_rect(Rect2i(9, 12, 1, 3), Color("e8b040"))


## A ring for the destination marker.
static func ring(c: Color) -> ImageTexture:
	var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
	for y in TILE:
		for x in TILE:
			var d := Vector2(x - 7.5, y - 7.5).length()
			if d >= 5.0 and d <= 6.6:
				img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)
