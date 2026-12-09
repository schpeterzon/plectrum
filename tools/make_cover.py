#!/usr/bin/env python3
"""Draws the cover of "Open Tuning" and tags the audio file with it."""
import base64
import os
import sys

from mutagen.flac import Picture
from mutagen.oggopus import OggOpus
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S = 1600
sys.path.insert(0, os.path.join(ROOT, "band"))
from theme import blend, triangles  # noqa: E402

img = Image.alpha_composite(blend((S, S), "#3c2a79", "#ff66ab", True), triangles((S, S), 40, 4, 120, 900, 0.4, 2.0)).convert("RGB")
d = ImageDraw.Draw(img)
font = ImageFont.truetype(os.path.join(ROOT, "plasma/shared/fonts/Fredoka-Variable.ttf"), 330)
font.set_variation_by_axes([600, 100])
d.text((S / 2, S * 0.40), "open", font=font, fill="white", anchor="mm")
d.text((S / 2, S * 0.59), "tuning", font=font, fill="white", anchor="mm")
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
