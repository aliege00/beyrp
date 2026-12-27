# docs/renders/couple/ — not rendered yet

The owner asked for a 4-frame Blender contact sheet per two-person animation:
hug, cheek kiss, forehead kiss, lip kiss, head pat, joke and carry.

These sheets do **not** exist. The poses are bone rotations in
`scripts/relationship/couple_pose.gd`, not motion-captured clips, and no Blender
job has reviewed the hands, the face distance or the bone crossings. The folder
is kept so the renders have a home when a machine with Blender and a display
makes them.

Until then the only check is the pose data itself (`CouplePose.POSES`) and the
headless tests in `test/test_spouse.gd`. A real look at the hug and the carry is
on the list of unseen things, together with the whole talk screen.
