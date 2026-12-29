"""Join the four frames of a two-person pose into one contact sheet.

    python3 tools/blender/contact_sheet.py docs/renders/couple

Every `<pose>/` folder under the given directory is read, and
`<pose>.png` is written next to it: the four frames side by side, the pose name
above them and the blend weight under each frame. The frames come from
`tools/blender/render_couple.py`.

The script uses Pillow, which is not part of the Godot toolchain but is already
on the build machine. Nothing in the game needs it.
"""

import os
import sys

from PIL import Image, ImageDraw, ImageFont

WEIGHTS = ("25 %", "50 %", "75 %", "100 %")
TITLE_HEIGHT = 46
LABEL_HEIGHT = 34
BACKGROUND = (16, 18, 24)


def font(size):
    try:
        return ImageFont.truetype("DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def numbered(pose_dir):
    """The frame files of a folder, in number order. 1.png, 2.png ..."""
    names = [name for name in os.listdir(pose_dir) if name.endswith(".png")]
    names.sort(key=lambda name: int(os.path.splitext(name)[0] or 0))
    return [os.path.join(pose_dir, name) for name in names]


def sheet(pose_dir, out_path):
    paths = numbered(pose_dir)
    pose = os.path.basename(pose_dir.rstrip("/"))
    title = "%s - four frames of the blend (CouplePose.%s)" % (pose, pose)
    if len(paths) == len(WEIGHTS):
        picks = list(range(len(paths)))
        labels = list(WEIGHTS)
    else:
        # A walk cycle has more frames than a blend: show eight of them and say
        # which turn of the cycle each one is.
        shown = min(8, len(paths))
        picks = [int(round(index * (len(paths) - 1) / max(1, shown - 1)))
                 for index in range(shown)]
        labels = ["%.0f°" % (pick / len(paths) * 360.0) for pick in picks]
        title = "%s - %d frames of one walk cycle (the sway follows the steps)" % (
            pose, len(paths))
    frames = [Image.open(paths[index]).convert("RGB") for index in picks]
    width = sum(frame.width for frame in frames)
    body = max(frame.height for frame in frames)
    canvas = Image.new("RGB", (width, TITLE_HEIGHT + body + LABEL_HEIGHT), BACKGROUND)
    draw = ImageDraw.Draw(canvas)
    draw.text((16, 12), title, fill=(235, 235, 240), font=font(22))
    left = 0
    for frame, label in zip(frames, labels):
        canvas.paste(frame, (left, TITLE_HEIGHT))
        draw.text((left + 12, TITLE_HEIGHT + body + 8), label,
                  fill=(200, 200, 210), font=font(18))
        left += frame.width
    canvas.save(out_path)
    print("SHEET", out_path, canvas.size)


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "docs/renders/couple"
    frames_root = os.path.join(root, "frames")
    if not os.path.isdir(frames_root):
        raise SystemExit("contact_sheet.py: no frames under " + frames_root)
    for name in sorted(os.listdir(frames_root)):
        pose_dir = os.path.join(frames_root, name)
        if os.path.isdir(pose_dir):
            sheet(pose_dir, os.path.join(root, name + ".png"))


main()
