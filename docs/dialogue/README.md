# docs/dialogue/ — talk, small talk and the marriage

This pass adds three things to the one map: a bottom talk screen, a small
conversation for a person on the street, and a married life with a spouse. The
characters are adults. The bed is a black screen and a time jump; no skin and no
bed scene is shown anywhere.

## The talk screen

`scenes/ui/dialogue_ui.tscn` and `scripts/ui/dialogue_ui.gd`.

- The panel is the bottom 42 % of the screen (at most 49 %), full width, and its
  bottom edge is the screen edge. A vertical gradient is fully clear at the top
  and 97 % opaque at the bottom, so it runs under the notch and the navigation
  bar. The text and the buttons use the safe-area rectangle, moved up by the
  cutout: `DialogueUI.panel_rect()` and `DialogueUI.content_rect()` are the whole
  rule and the tests call them at 1280 × 720, 2400 × 1080 and 800 × 480.
- Two 256 × 256 `SubViewport` portraits sit in the panel: the player on the
  left, the partner on the right. The speaker is bright, the listener is at
  55 %. The viewport shares the running `World3D`, moves the two actors to layer
  2 and uses a camera with `cull_mask` 2, so only the faces are drawn. It
  updates 15 times a second and only while a talk is open. The price: the two
  people are off the main camera for the length of the talk, so only their
  portraits show them. That needs a look on a real screen.
- The name is over the text. The text types at 45 characters a second; one tap
  finishes the line, the next goes on. Two to four answers appear only when the
  line is complete, as `GlitchButton`s of at least 44 px.
- A talk freezes the player (`SandboxPlayer.movement_locked`), turns the
  `Ambience` bus down by 14 dB if that bus exists, and turns the partner to the
  player. The partner walks again when the talk ends.

Not done: no emotion shape keys exist on the body (only `blink`), so an
expression is a head tilt plus the blink. The portraits are real, but the face
language is coarse, not a smile or frown morph.

## The talk engine

`scripts/dialogue/dialogue_manager.gd` is the autoload `Dialogue`. It owns one
running graph.

- The data is `assets/dialogue/tr.json`. `DialogueText` reads it once and every
  line comes from there: the street lines, the spouse talk, the action labels
  and the UI hints. A missing key falls back to the caller's text.
- A node is `{"speaker", "text", "expression", "condition", "effect", "next",
  "choices": [{"text", "condition", "effect", "next"}]}`. `DialogueConditions`
  checks `zone`, `hour_min`, `hour_max`, `personality`, `mood`, `married`,
  `love_min/max`, `trust_min/max`, `flag` and `not_flag`.
- `DialogueGraph.has_cycle()` walks every edge. The manager refuses to run a
  graph that loops, and the test suite feeds it a loop to prove the check. The
  small talk builder also checks its own graph and falls back to a closing line.
- Effects change the spouse love and trust, the money, a flag, or start a fight.
  The dialogue manager applies them; the UI never does.
- A person stops for the talk (`NpcCharacter.hold_for_talk`) and walks on after
  it (`resume_route`). The manager's guard closes any talk after 60 real
  seconds, so a broken graph cannot freeze the player.
- The same person talks at most three times; the cooldown is 240 game minutes.
  The answer is a line from `small_talk/too_soon`, not a silent button.

### Personalities and small talk

`SmallTalk.personality_for(seed)` gives one of `friendly`, `cold`, `hurried`,
`elderly`, `tourist`; the JSON has its own opening, answers and closing for
each. The same seed always gives the same talk. One in seven people refuses the
talk at once, so the street is not a wall of greetings. The middle line depends
on the zone: city, detached houses, forest or beach. The flow is the owner's
example: greet, "İyi, sen?", "Ben de iyiyim.", one topic, "İyi günler.",
"Sana da."

## The spouse

- World creation has two new pickers: the spouse gender (default: the opposite
  of the player) and the look (Sade, Spor, Şık, Rahat). The look is built by
  `SpouseProfile` from the wardrobe catalog and saved with the world. A single
  world has no spouse node at all.
- `Spouse` is a modular body with the walk, idle and sit clips, a blink shape
  key, and a daily plan: sleep 23–07, home 07–12, market 12–16, beach 16–19,
  home 19–23. It walks to the points the controller gives it and follows the
  player to the beach.
- `Relationship` holds love 0–100, trust, mood, the day, the daily cap (12) and
  the cooldown of every kind act (talk 30, hug 45, kiss 90, gift 240 game
  minutes). Each gain has diminishing returns. A heavy fight makes the spouse
  silent for two days; an apology or a present repairs it. Above 70 love the
  spouse starts a hug herself, at most once a day and only with a 35 % roll.
- The "EŞLE İLGİLEN" button shows within 2.5 m. The menu has talk, hug, cheek,
  forehead and lip kiss, head pat, joke, gift, carry, bed, dinner, coffee, TV,
  sea, sofa, apology and flower. A blocked action is dimmed.
- `CouplePose` writes the two-person poses as bone rotations: hug, cheek kiss,
  forehead kiss, lip kiss, head pat, joke and carry. These are **not**
  motion-captured clips; the free library has no two-person animation. They are
  rough, the 1.6 s timer hides most of it, and this report says so. The four
  frames of every pose are in `docs/renders/couple/`, with the face gap, the
  hand distance and the bone distances measured for each.
- A pose only reads at the distance it was made for, so the spouse steps to
  `CouplePose.spacing(pose)` in front of the player, both bodies play the pose,
  and the spouse goes back to its old spot when the pose ends. Before this, the
  spouse stayed wherever it was -- often two metres away -- and only the spouse
  moved its arms.
- Carrying: the spouse is placed 0.35 m in front and lifted 0.25 m, both people
  play the carry pose, the walk speed drops to 55 %, jump is off and the car
  cannot be entered. The player's collision shape is never turned off, so a wall
  still blocks the way. The lift is not a bridal carry: the body stays upright.
- The bed flow: the slot is once a day, the screen fades to black, 150 game
  minutes pass, health fills, love goes up, then the screen fades back. There is
  no bed scene and no nudity.
- Dinner, coffee and TV put out small props: two plates on the table, two cups
  on the coffee table and a TV panel with `assets/shaders/tv_screen.gdshader`,
  a cheap moving colour-bar picture. Both people play a rough `eat` or `drink`
  pose (again bone code). The TV has no sound yet: there is no audio asset for
  it and the VM cannot listen.
- The heart in the top left of the HUD shows the love. `GameSession.day` counts
  the days and the relationship resets its cap on a new day.

## Save

`SaveManager.SAVE_VERSION` is now 5. A version 5 slot has `relationship`,
`spouse_profile`, `spouse_position`, `day` and `dialogue` next to the older
fields. A version 1–4 file is migrated on read: the marriage block, day 1 and an
empty dialogue block are added, and an old married world gets a spouse with the
default look. `GameSession.save` writes `Dialogue.to_dict()` and
`start_from_slot` reads it back, so the talk counts, the cooldowns and the talk
flags survive a reload. **The keys are Godot instance ids, which change on every
load**, so a saved cooldown does not find the person again; after a load every
street person talks once more. A stable id per person is still to do.

## Bugs found and fixed in this pass

- The talk counted a node effect twice: once when the node was shown and once
  when its answer was picked. A scene with a node `effect` gave double love.
  The answer now applies only its own effect.
- The portrait camera sat on the +Z side of the head, which is the back of the
  head in Godot, so a portrait would have shown the hair. It now sits on the
  facing side.
- Every talk left one more `OmniLight3D` in the world, because the portrait
  light hangs on the person, not in the portrait container, and was never
  removed. It is now freed with the portrait.
- The two-person pose never moved the two people: the spouse stayed wherever it
  was (often 2.5 m away), and only one body played the pose. Now both play it
  at the pose's own stand distance, and the spouse steps back afterwards.
- The carry lifted the spouse by 1.1 m, so the body floated above the player's
  head. It is a real bridal carry now: the partner lies on her back, level with
  the player's chest, the head against the chest under the shoulder and the arms
  round the player's neck. The lift is 0.16 m and the stand distance 0.55 m,
  both measured on `docs/renders/couple/carry.png`.
- The dialogue bookkeeping was never written to the save. `GameSession.save`
  writes it and the load reads it back (save version 5).
- The talk count was keyed by the Godot instance id, which is new on every
  load, so a loaded world let every person on the street talk again from the
  start. A person on the street is keyed by its name now
  (`Npc_<zone>_<seed>`, the same after a load); only a partner that is not a
  street person keeps its id.

## What was checked and what was not

Checked headless, by tests:

- conditions, graph branches, loop detection, small talk flow, refusal and the
  repeat limit (`test/test_dialogue.gd`, `test/test_dialogue_manager.gd`);
- love, the daily cap, cooldowns, fight and make-up, initiative, save round trip
  and clamping (`test/test_relationship.gd`);
- the bed flow, the once-a-day rule, carrying and the car block, an old save
  migration (`test/test_spouse.gd`);
- panel height, bottom edge, safe-area buttons, long-text cut, portrait side and
  the gradient (`test/test_dialogue_ui.gd`).

Not checked:

- No GPU and no phone in this VM. The talk screen, the portraits, the mouth and
  eye movement, the touch reach and the real frame time were **not looked at**.
  `tools/shot.sh` exists; a dialogue screenshot still has to be taken on a
  machine with a display.
- The couple poses now have four-frame Blender contact sheets in
  `docs/renders/couple/`, with the face gap, the hand distances and the closest
  bone pair of every pose. The sheets showed what the code alone hid: the
  stand distances were 20 to 35 cm too large, the cheek, forehead and lip kiss
  all played one pose, and the carry lifted the body 1.1 m. All three are fixed
  and measured. The limits that remain (fingers still, the head pat reaching the
  side of the head, no hand under the knees in the carry) are in that folder's
  README.
- The spouse sits and lies on points placed from the home floor plan, not on a
  named mesh: the baked house interior has no furniture nodes. On a real run the
  seat point may need a small offset per home.
- Getting into a car together, a spouse seat in the car and a shared drive are
  left to the next pass, as the request says.
- The TV picture and the dinner props were not looked at. The shader compiles in
  the import run; whether the panel sits on a real wall and the plates sit on the
  real table needs eyes on the home.
- Swimming together has no swim clip in the free library, so the beach trip is a
  walk, a sit on the sand and a sunbathe pose, not a water animation.
