# Writing the player's words

For anyone (agent or person) writing text the player reads: toasts, long-press text, sheet rows,
item/building/spell descriptions (the data's `notes`), event and news lines. Drawn from the
designer's own edits in Text Review (2026-12-22). Help pages may go deeper; everything else is short.

## The rule

**Say what it is, and what it means for the player. Then stop.**

The player learns the mechanics by playing. The words set the scene and point the way; they are
not a manual.

**If a picture and a number can say it, there are no words** (designer, 2026-12-31: "a picture speaks
a thousand words. If we can use an icon and a number instead of words, do that").

## Cut

1. **Numbers in brackets, and comparisons by number.** "(12 against a wool cloak's 11)", "(it keeps
   nine-tenths of a wet day's chill off)", "(one in thirty-three, less for a good one)", "(1440 h)".
   Say it in words if it matters: "the warmest cloak there is", "it may crack".
2. **Code and design words.** Process ids ("(cut_hay)"), config keys, function names, "design 4.3",
   "the tag", "`keeps`", "Slice". None of it is the player's.
3. **How the systems work underneath.** Odds, rates per hour, caps, what happens at what threshold,
   what counts toward what.
4. **What villagers do with it.** "Households keep one made", "Villagers salt what they can't dry",
   "Taken by how well they think of you". The player sees villagers do things; they don't need it
   in the description.
5. **Directions to the UI.** "(Do)", "Do → work on it beside it", "Menu → Your band", "Tap Fight to
   join", "you can let it go from your Character sheet". Only when it is the one way the player could
   find out, and then once.
6. **The fine print after the point.** How to undo it, what happens if you stop, the edge case:
   "Give it up and the household sees to it again", "Follow me calls them back", "Whoever has no seat
   follows on the shore".
7. **The obvious and the default.** "Keeps." on something that keeps. "{name} planted it." when the
   player planted it. "No use at work." "Worn for a fight."
8. **What it's made from**, unless that's what the line is about: the recipe card says it.

## Keep

- **The one number that defines the thing**, when the player chooses by it: a weapon's dice and hands
  ("d8, one-handed"; always "one-handed" or "two-handed"), what a purse holds ("up to 60 coin"), a reach in tiles. In the sentence, not in brackets.
- **What it's for and what's special about it**: "it cleaves", "turns a blow", "the best in rain".
- **The scene**: "Linen outside, wool cloth within, raw wool quilted between." One clause of
  picture is worth keeping; three is a paragraph.
- **The one thing the player must know or they'll lose something**: "left unplanted it wilts in
  about a week", "collect the catch before it spoils or a fox takes it".

## Toasts

- One sentence for what happened. A second only if the player must act on it.
- Under about 110 characters (two lines on the phone).
- Name who did it only when it isn't the player and it matters.

## Words

- **Plain over quaint.** "thinks less of" (not "the less of"), "traded" (not "dealt"), "broke" (not
  "tore"), "part of" (not "a quarter of"), "rumour" (not "tale"), "around" (not "round"), "annexed",
  "switch to your melee weapon".
- **Grammar the player can't trip on.** "was slain by", "says yes", "took the shot on their shield",
  "it was {name}". Second person for the player, and the verb to match: "You mind", "You hand".
- **The game's own names**, used the same everywhere: hollow ground, the hollow art, Oaksinging.
- **Sumpter pack**: the travel pack of poles and hide, always called that in full, lower case mid-sentence
  ("let go of the sumpter pack to fight"), never "backpack" or "frame". Say what it does for the
  player: "twice what a back carries, and only a little slower when full". The handcart is still "the
  handcart"; where either may be meant (the cart pace line, the pile after a fight), name the one carried.
- **A band's end** is asked, not announced: "The band is done at {place}: {what it got}. Home together,
  stay on, or go on?" Answers are "Home together", "Stay on" (or "Keep on" when the days have run long),
  and "Go on"; what was chosen is told after as "{leader}'s band stayed on at {place}." or "...went on to
  {place}."
- **No proper names that may not exist in this world**: not "Orrin of Brackenford knows it" or "Maud
  teaches it". Say "a smith", "the hermit", "weavers".
- **Oxford commas** in every list: "a, b, and c".
- **No versions, no release history, nobody's name** (CLAUDE.md's standing rules).

## Before and after

| Before | After |
|---|---|
| Two lengths of wool cloth (six wool, two sheep-years, and about eighteen hours of spinning, weaving, and sewing at a loom): the warmer of the plain cloaks, 11 against a hide cloak's 9, though it turns no blow. | Two lengths of wool cloth: the warmer of the plain cloaks, though it turns no blow. |
| Laid out: mending the {building}. Bring {mend}, then Do → work on it beside it. | Laid out: mending the {building}. Bring {mend}. |
| Feed yourselves: they follow, eat and drink from their packs, and gather food near you when their packs run short. Never from anyone's stores. | Feed yourselves: they follow, eat, and drink from their packs, and gather food near you. |
| A lesson of {hours} hours beside you. Taken by how well they think of you. | A lesson of {hours} hours beside you. |
| Your household has turned you out: you've no place at their table or a bed there now. Ask to move in somewhere, or settle where nobody lives. | Your village has turned you out. Ask to move in somewhere else, or strike out on your own. |

## Where the detail goes

Comments and the data's `notes` keep provenance and the builder's detail **only** where the player
can't see it. A note that a screen shows is player text: write it for the player, and keep the
builder's detail in a code comment or CLAUDE.md instead.
