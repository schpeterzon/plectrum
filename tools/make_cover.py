#!/usr/bin/env python3
"""Draws the cover of "Open Tuning" and tags the audio file with it."""
import base64
import os
import sys

from mutagen.flac import Picture
from mutagen.oggopus import OggOpus
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STRIPES = ["#38a9bd", "#7fd6bd", "#ffe3a8", "#ffb12f", "#ff7633", "#ef4030"]
S = 2400
img = Image.new("RGB", (S, S), "#20101a")
d = ImageDraw.Draw(img)
w, gap, cx, cy = 92, 34, S * 0.5, S * 0.5
for i, c in enumerate(STRIPES):                     # six strings come in from the left and sweep over the sun
    r = 400 + (5 - i) * (w + gap) + w
    d.arc((cx - r, cy - r, cx + r, cy + r), 180, 360, fill=c, width=w)
    d.rectangle((cx - r, cy, cx - r + w, S), fill=c)
    d.rectangle((cx + r - w, cy, cx + r, S), fill=c)
d.ellipse((cx - 330, cy - 330, cx + 330, cy + 330), fill="#ffefd2")
font = ImageFont.truetype(os.path.join(ROOT, "plasma/shared/fonts/Righteous-Regular.ttf"), 168)
d.text((cx, cy + 560), "Open", font=font, fill="#ffefd2", anchor="mm")
d.text((cx, cy + 730), "Tuning", font=font, fill="#ffefd2", anchor="mm")
img = img.resize((800, 800), Image.LANCZOS)
out = os.path.join(ROOT, "music", "cover.png")
img.save(out, optimize=True)
pic = Picture()
pic.type, pic.mime, pic.width, pic.height, pic.depth = 3, "image/png", 800, 800, 24
with open(out, "rb") as f:
    pic.data = f.read()
os.remove(out)
song = OggOpus(os.path.join(ROOT, "music", "Open Tuning.opus"))
song["metadata_block_picture"] = [base64.b64encode(pic.write()).decode()]
song.save()
if len(sys.argv) > 1:
    img.save(sys.argv[1])
