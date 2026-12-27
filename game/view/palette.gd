extends RefCounted
## Foreverhome's colours: cosy with teeth (docs/STYLE.md). Parchment and honeyed wood in
## daylight, ink for words, one red that means it. Brighter than 4hex by intent: this is a
## home, and the dark is something that comes to it.

const BG := Color("e9d8b0")          # a full page: old paper
const PANEL := Color("f7ecd0")       # parchment
const PANEL_HI := Color("e3d0a4")    # parchment in shade (disabled, wells)
const BUTTON := Color("e2a95c")      # honeyed wood
const BUTTON_BORDER := Color("7a4a26")   # dark wood: every frame and edge
const PAD := Color("7a4a26")         # the d-pad's base
const PAD_ARM := Color("b07840")
const PAD_ARROW := Color("fdf3d8")   # arrows: plain to see
const BORDER := Color("c9b183")      # hairlines and bar tracks on parchment
const TEXT := Color("3a2718")        # ink
const MUTED := Color("7d6548")       # faded ink
## 0.91 (the designer's red audit: "red only means bad / can't do / needs attention now"): the ember
## read as red on the phone (0.74's toast rule said so), so it is a burnt orange now, plainly not the
## teeth: titles, the clock, what is new, the main accent.
const HEARTH := Color("b35f0c")      # burnt orange: titles, the main accent
const GOOD := Color("3e7d2e")        # leaf
const DANGER := Color("b0222e")      # the teeth: blood red, used sparingly
const COLD := Color("2f6f9f")        # winter
const BELL := Color("e8892a")        # 0.91: the bell while something is unread: bright orange
const CASTER := Color("6b4fa0")      # 0.67: a caster's mark in the formation pictures (view/formation_pic.gd)
## 0.82 UI (the designer: "Red means bad... Progress bars are blue, not red"; "never grey text"):
const PROGRESS := Color("3574b8")    # a bar filling toward something: work under way, a level, a leaning
const WHY := Color("8a4a14")         # why a row can't be done yet, inside its button: burnt umber, not the teeth's red
const NOTE := Color("5e4128")        # a button's second line (what it is, how it stands): dark wood, not faded ink

## Words drawn over the map (names, floating words) need light on a dark outline.
const ON_MAP := Color("fdf3d8")
const OUTLINE := Color("2a1a10")
const ON_MAP_DANGER := Color("ff5f4e")   # a hostile's name, a blow: red that reads over grass
const ON_MAP_GOOD := Color("a4ec6e")
const ON_MAP_PC := Color("7cfc5a")       # 0.91: the player's own name, when Settings asks for it green (found at night)
const ON_MAP_HOME := Color("8fd3ff")     # 0.83.2: a name of your own village: sky blue (not red, ember or the fight's green; reads at night). 0.99.1 swapped the two blues; 1.1 (the designer: "changed my mind on that one, you had it right the first time") swaps them back
const ON_MAP_PET := Color("7a9cff")      # 0.99 (pet_names_blue; the designer: "companion pets (dogs, cats) names in blue, not white"): cornflower, deeper than a villager's sky blue (1.1: as first built)
const ON_MAP_PAST := Color("ffcf3f")     # 1.2 (family_tree_colours; the designer: "past characters' names in gold"): a character the player once was, in the family tree: gold that reads on parchment with the outline


## A palette colour lifted for use over the map (a floater in GOOD over grass).
static func on_map(c: Color) -> Color:
	if c == DANGER:
		return ON_MAP_DANGER
	if c == GOOD:
		return ON_MAP_GOOD
	return c.lerp(Color.WHITE, 0.45)
