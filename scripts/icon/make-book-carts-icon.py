#!/usr/bin/env python3
"""よふけの返本のアイコン（1024x1024、透過なし）。夜の絨毯・緑のランプの光・本を 2 段積んだ台車"""
from PIL import Image, ImageDraw, ImageFilter
import os
S = 1024
img = Image.new('RGB', (S, S), (16, 26, 21))
d = ImageDraw.Draw(img)
# 絨毯の床（下 6 割）と菱形の模様
d.rectangle([0, 430, S, S], fill=(31, 74, 58))
for x in range(-S, 2 * S, 128):
    d.line([(x, 430), (x + 600, S)], fill=(42, 92, 73), width=6)
    d.line([(x + 600, 430), (x, S)], fill=(42, 92, 73), width=6)
# 奥の書架
d.rectangle([0, 120, S, 450], fill=(58, 36, 22))
for k, y in enumerate((150, 300)):
    x = 30
    i = 0
    while x < S - 30:
        w = 34 + (i * 7) % 18
        h = 110 + (i * 13) % 30
        col = [(107, 90, 72), (78, 91, 76), (122, 106, 85), (90, 74, 94)][i % 4]
        d.rectangle([x, y + 130 - h, x + w, y + 130], fill=col)
        x += w + 6
        i += 1
    d.rectangle([0, y + 130, S, y + 146], fill=(154, 110, 70))
# ランプの光
glow = Image.new('L', (S, S), 0)
gd = ImageDraw.Draw(glow)
gd.ellipse([180, 380, 860, 900], fill=150)
glow = glow.filter(ImageFilter.GaussianBlur(120))
img = Image.composite(Image.new('RGB', (S, S), (255, 217, 138)), img, glow)
d = ImageDraw.Draw(img)
# 台車
d.ellipse([230, 840, 820, 900], fill=(10, 14, 12))
for wx in (300, 690):
    d.ellipse([wx, 800, wx + 70, 870], fill=(30, 26, 22))
    d.ellipse([wx + 22, 822, wx + 48, 848], fill=(201, 161, 90))
d.line([(250, 800), (250, 400), (330, 400)], fill=(201, 161, 90), width=34, joint='curve')
d.rounded_rectangle([260, 740, 800, 810], radius=12, fill=(122, 82, 51))
tiers = [((200, 87, 75), (138, 49, 41)), ((94, 143, 203), (48, 89, 140))]
for k, (c, cd) in enumerate(tiers):
    y1 = 740 - k * 170
    d.rectangle([260, y1 - 14, 800, y1], fill=(92, 59, 37))
    x = 290
    n = 0
    while x < 770:
        w = 62 if n % 3 != 1 else 50
        h = 140 if n % 2 == 0 else 118
        d.rectangle([x, y1 - 14 - h, x + w, y1 - 14], fill=cd if n % 4 == 3 else c)
        d.rectangle([x, y1 - 14 - h + 30, x + w, y1 - 14 - h + 40], fill=(238, 217, 160))
        x += w + 8
        n += 1
# 緑のランプ
d.rectangle([800, 250, 816, 400], fill=(201, 161, 90))
d.ellipse([740, 390, 876, 430], fill=(140, 106, 50))
d.chord([700, 150, 916, 330], 180, 360, fill=(95, 203, 148))
d.rectangle([710, 236, 906, 250], fill=(255, 217, 138))
out = os.path.join(os.path.dirname(__file__), '..', '..', 'App', 'Resources', 'Assets.xcassets', 'AppIcon.appiconset', 'AppIcon.png')
img.save(out)
print('saved', out)
