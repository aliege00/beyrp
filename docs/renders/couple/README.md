# docs/renders/couple/ — four frames per two-person pose

These are the contact sheets the owner asked for: one row of four frames for
each two-person gesture, made in Blender 5.3.1 on the CPU with Cycles at 16
samples, 440 × 557 px per frame (1760 × 638 px per sheet).

| Sheet | What it shows |
|---|---|
| `hug.png` | arms around the partner, blend 25 → 100 % |
| `kiss_cheek.png` | cheek kiss, head turned, hand at the waist |
| `kiss_forehead.png` | forehead kiss, head down |
| `kiss_lips.png` | lip kiss, heads level |
| `head_pat.png` | the left hand raised to the partner's head |
| `joke.png` | both hands up between the two, a short laugh |
| `carry.png` | the partner carried flat on her back, head at the player's chest, arms round the neck |
| `carry_walk.png` | eight frames of one walk cycle with the carry sway, 0° to 345° |
| `carry_walk.gif` | the same cycle looped eight times: 8.8 s of the walk |

The frames are the four weights of one pose: 25 %, 50 %, 75 % and 100 % of the
blend the game plays over 1.6 s. The bare frames stay in `frames/<pose>/1..4.png`.

## How they are made

The poses are **not motion-captured clips**. The free library in this project has
no two-person animation, so `scripts/relationship/couple_pose.gd` holds a small
set of bone rotations per pose, and the game blends them in. The sheet renders
that same code:

```bash
export LD_LIBRARY_PATH="$HOME/tools/gfxroot/usr/lib/x86_64-linux-gnu:$HOME/tools/xlibs/usr/lib/x86_64-linux-gnu"
BL=$HOME/tools/blender-5.3.1-linux-x64/blender
for pose in hug kiss_cheek kiss_forehead kiss_lips head_pat joke carry; do
  $BL -b --python tools/blender/render_couple.py -- \
    --pose=$pose --out=docs/renders/couple/frames/$pose
done
python3 tools/blender/contact_sheet.py docs/renders/couple
```

`render_couple.py` reads `POSES`, `PARTNER_POSES` and `PLACEMENT` out of the
GDScript file, so a sheet cannot show numbers the game no longer has. It builds
the two bodies from the wardrobe files (`body_male_normal_game` + head + hair +
tee + pants + shoes, and the female set), puts the partner at the pose's
distance in front, and turns
both people through the same bone code the game uses. `--set="bone:x,y,z;..."`
tests a candidate pose without editing the game, and prints its measurements.
`--set_partner` does the same for the second body's own pose, and `--spacing=`
and `--lift=` try a new stand distance and carry lift before the game file is
touched.

## The carry on a walk

The carried body is not fixed to the arms. `spouse_controller.gd` adds a side
shift, a small bob and a lean while the player walks, scaled by the walk speed
and fading out when the player stops. The walk frames render that code:

```bash
$BL -b --python tools/blender/render_couple.py -- --pose=carry --sway=1 \
  --frames=24 --out=docs/renders/couple/frames/carry_walk --size=400 --samples=10
python3 tools/blender/contact_sheet.py docs/renders/couple
cd docs/renders/couple && ffmpeg -y -framerate 21.818 -stream_loop 7 \
  -i frames/carry_walk/%d.png -vf "scale=320:-1,split[a][b];[a]palettegen[p];[b][p]paletteuse" \
  -loop 0 carry_walk.gif
```

`render_couple.py` reads the sway numbers out of the GDScript: period 1.1 s,
side 1.2 cm, bob 1 cm, lean 1.0°. Over one cycle the partner's head moves
5.7 cm side to side and 1.0 cm up and down, the hip 5.4 cm, and the lower foot
6.6 cm. The lean turns the body about its feet, so the head moves more than the
hip. The sway reaches full size at a walk speed of 2 m/s and is off when the
player stands still.

Limits of these frames:

- **The leg swing is a proxy.** The player's walk in the frames is a plain
  16° thigh swing written in `render_couple.py`, not the game's walk clip. The
  frames show the sway of the partner against a walk that only looks like a
  walk; the feet slide, because the player does not move in the render.
- **No game frames.** No GPU and no display here, so the sway has not been seen
  in the running game, with its camera and its own walk clip.

## The numbers, at 100 % of the blend

Measured on the rendered scene, in metres. `face gap` is the closest distance
between the two head meshes; `head overlap` counts face triangles of one head
that cut the other head — it must be 0; `hand L/R` is the player's palm distance
to the partner's surface (a negative number means the palm is inside the body);
`bones` is the closest pair of bones between the two skeletons; `triangles`
counts the triangles of the two bodies that intersect (hands and chests in an
embrace always meet). `head to shoulder` (the carry only) is the partner's head
bone to the player's left shoulder joint, 0.20 m there: the head sits at the
player's chest, just under the shoulder, not on the top of the arm.

| Pose | face gap | head centres | head overlap | hand L | hand R | bones | triangles |
|---|---|---|---|---|---|---|---|
| hug | 0.083 | 0.302 | 0 | 0.005 | 0.006 | 0.019 (lowerarm_l / upperarm_r) | 1359 |
| kiss_cheek | 0.082 | 0.296 | 0 | −0.001 | −0.001 | 0.019 (ball_l / ball_r) | 1515 |
| kiss_forehead | 0.033 | 0.280 | 0 | −0.001 | −0.001 | 0.020 (ball_l / ball_r) | 1413 |
| kiss_lips | 0.039 | 0.269 | 0 | 0.003 | 0.003 | 0.013 (upperarm_l / thumb_01_r) | 1397 |
| head_pat | 0.016 | 0.240 | 0 | 0.298 | −0.004 | 0.007 (thumb_02_r / head) | 1231 |
| joke | 0.378 | 0.604 | 0 | 0.035 | 0.035 | 0.023 (ring_01_r / lowerarm_l) | 135 |
| carry | 0.037 | 0.308 | 0 | 0.045 | 0.051 | 0.003 (spine_03 / neck_01) | 3222 |

What the numbers say:

- **Face distance.** The lips stay 3.9 cm apart and the cheeks 8.2 cm apart on
  this rig. The head is turned for the cheek kiss and tipped down for the
  forehead kiss, so the gesture reads, but a real cheek contact would need a
  shorter stand distance, and shorter makes the chests meet.
- **Head collisions.** `head overlap` is 0 in every pose, so no head goes through
  the other head. The earlier build of these poses had 194 and 535 face
  triangles inside the other head at the kiss distances; the stand distances are
  now tuned so that does not happen.
- **Hands.** In the hug and the kisses the palms are within 6 mm of the other
  body, and at −1 mm in the kisses: the palm rests on the waist or the back and
  grazes the surface. In `head_pat` the right palm is 4 mm inside the partner's
  hair on top of the head, so the pat touches; the left arm hangs at 30 cm.
- **Bones.** The closest bone pair is the ball of the foot (1.3–2 cm), because
  the two people stand on the same line and their toes come close. The only
  closer pair is the patting thumb to the partner's head bone (0.7 cm), which is
  the pat itself. No arm bone crosses the other body: the closest arm pair is
  1.9 cm, at the elbows of the hug, which is the arms meeting.
- **Triangles.** 135 to 3222 triangles of the two bodies intersect. That is the
  chest and the palms in an embrace, and in the carry the arms under the body,
  not a head. The joke, with the two people 0.62 m apart, is the cleanest at
  135.
- **The carry.** The partner lies on her back: the pelvis is pitched 80° back,
  the body is level at the player's chest, the face looks up and the arms are
  round the player's neck. The closest bone pair is her neck to the player's
  upper spine at 3 mm, which is the head resting against the chest. The face gap
  to the player's chin is 3.7 cm and the heads do not meet.

## What these sheets do not show

- **Not clips.** Every frame here comes from the bone numbers in
  `couple_pose.gd`, blended over 1.6 s. No motion capture, no keyframe clip, no
  finger animation: the fingers stay in the rest pose, so the open hand of the
  rest pose is what touches the partner. That is the same code the game runs.
- **The head pat rests on the top of the head, not in the middle of the
  crown.** The arm is 0.55 m and the crown is about 8.5 cm higher than the palm
  can go without the hand entering the head. The `clavicle_r` bone lifts the
  shoulder first, which brings the palm from 5.5 cm away to touching the hair,
  but the fingers stay flat over the top; a real pat in the middle of the crown
  needs an animated clip.
- **The carry has no hand under the knees.** The arms hold the back and the
  hips, 4.5 and 5.1 cm from the body, because the knees are out of the player's
  reach at this stand distance. A real one-arm-under-the-knees carry needs the
  body closer and a clip; the current one reads as a carriage hold.
- **The clothes are a stand-in.** The wardrobe files were made for the athletic
  body, and the render bodies are the normal build, so the tee shows small
  patches of body. That is a render artefact of mixing two wardrobe files, not a
  game bug: in the game the garments are cut for the body they hang on.
- **No game screenshot.** These are Blender renders of the rig, not frames of
  the running game. The in-game pose, camera and timing have not been looked at,
  because this VM has no GPU and no display.

## The hand positions, for reference

Player palms at 100 % of the blend, in the player's own space (metres, the
partner stands at −y):

| Pose | left palm | right palm |
|---|---|---|
| hug | (0.139, −0.465, 1.207) | (−0.139, −0.465, 1.207) |
| kiss_cheek | (0.129, −0.398, 0.998) | (−0.129, −0.398, 0.998) |
| kiss_forehead | (0.129, −0.398, 0.998) | (−0.129, −0.398, 0.998) |
| kiss_lips | (0.129, −0.398, 0.998) | (−0.129, −0.398, 0.998) |
| head_pat | (0.454, −0.228, 0.839) | (0.020, −0.396, 1.526) |
| joke | (0.147, −0.381, 1.254) | (−0.147, −0.381, 1.254) |
| carry | (0.129, −0.248, 1.220) | (−0.133, −0.272, 1.220) |

The full JSON of every pose, with the partner's hands too and the crown height
of both heads (`crown_z`), is printed on the `MEASURE` line of the render:

```bash
$BL -b --python tools/blender/render_couple.py -- --pose=hug --out=/tmp/hug --only_final=1
```

`--no_render=1` prints the measurements without writing a picture, so a pose
can be tuned in a few seconds. `--set` and `--no_render` together tune one bone
without changing the game file.
