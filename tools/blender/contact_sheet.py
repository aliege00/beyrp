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


def sheet(pose_dir, out_path):
    frames = [Image.open(os.path.join(pose_dir, "%d.png" % (index + 1))).convert("RGB")
              for index in range(len(WEIGHTS))]
    width = sum(frame.width for frame in frames)
    body = max(frame.height for frame in frames)
    canvas = Image.new("RGB", (width, TITLE_HEIGHT + body + LABEL_HEIGHT), BACKGROUND)
    draw = ImageDraw.Draw(canvas)
    pose = os.path.basename(pose_dir.rstrip("/"))
    draw.text((16, 12), "%s - four frames of the blend (CouplePose.%s)" % (pose, pose),
              fill=(235, 235, 240), font=font(22))
    left = 0
    for frame, label in zip(frames, WEIGHTS):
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
