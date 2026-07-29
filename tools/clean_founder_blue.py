"""Aggressive blue/periwinkle fringe cleanup — position unchanged."""
from PIL import Image, ImageFilter, ImageDraw

src = r"d:\flutterprojects\SAMMYJWELLERS\flutter\assets\images\founder_portrait.png"
img = Image.open(src).convert("RGB")
w, h = img.size
px = img.load()
cx, cy = w / 2.0, h / 2.0
maxd = w * 0.72


def cream(x, y):
    d = min(1.0, (((x - cx) ** 2 + (y - cy) ** 2) ** 0.5) / maxd)
    return (int(253 - 20 * d), int(244 - 36 * d), int(218 - 46 * d))


def is_fringe(r, g, b):
    """Catch strong blue and muted periwinkle / blue-grey matte edges."""
    if b > r + 8 and b > 60:
        if r > g + 15 and r > 100:  # warm skin
            return False
        return True
    # periwinkle / grey-blue (common leftover matte)
    if b >= g and b > r and b > 90 and (b - r) > 6 and r < 180:
        return True
    if 70 < b < 170 and g < b + 15 and r < b - 5 and r < 160:
        return True
    return False


fixed = 0
for y in range(h):
    for x in range(w):
        r, g, b = px[x, y]
        if is_fringe(r, g, b):
            # keep dark hair
            if (r + g + b) / 3 < 55 and r < 60:
                px[x, y] = (min(r, g), min(r, g), min(r, g))
            else:
                px[x, y] = cream(x, y)
            fixed += 1

# Soft dilate: if a pixel has mostly cream neighbors but is fringe-ish, fix it
for _ in range(2):
    snap = img.copy()
    sp = snap.load()
    for y in range(2, h - 2):
        for x in range(2, w - 2):
            r, g, b = sp[x, y]
            if not is_fringe(r, g, b):
                continue
            cream_n = 0
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    if dx == 0 and dy == 0:
                        continue
                    rr, gg, bb = sp[x + dx, y + dy]
                    if abs(rr - 248) + abs(gg - 236) + abs(bb - 210) < 55:
                        cream_n += 1
            if cream_n >= 3 or (b > r + 5):
                px[x, y] = cream(x, y)
                fixed += 1

img.save(src, "PNG", optimize=True)
print("fixed", fixed)
