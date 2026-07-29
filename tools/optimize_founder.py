from PIL import Image, ImageEnhance, ImageFilter, ImageDraw

src = r"C:\Users\GOBI\Downloads\IMG_8360.jpg"
out = r"d:\flutterprojects\SAMMYJWELLERS\flutter\assets\images\founder_portrait.png"

raw = Image.open(src).convert("RGBA")
rw, rh = raw.size
subject_src = raw.crop((int(rw * 0.05), 70, int(rw * 0.95), int(rh * 0.80)))
sw, sh = subject_src.size
scale = 1100 / max(sw, sh)
subject_src = subject_src.resize(
    (int(sw * scale), int(sh * scale)), Image.Resampling.LANCZOS
)
sw, sh = subject_src.size
pixels = subject_src.load()


def bg_alpha(r, g, b):
    lum = 0.299 * r + 0.587 * g + 0.114 * b
    if r > 195 and g > 195 and b > 195 and abs(r - b) < 25:
        return 0
    if b >= r and b >= g and b > 65 and (b - min(r, g)) > 12:
        if lum < 50 and r < 45 and g < 50:
            return 255
        return 0
    if b > r + 10 and b > 70 and g > r:
        return 0
    return 255


mask = Image.new("L", (sw, sh), 255)
mp = mask.load()
for y in range(sh):
    for x in range(sw):
        r, g, b, _ = pixels[x, y]
        mp[x, y] = bg_alpha(r, g, b)

mask = mask.filter(ImageFilter.MinFilter(size=5))
mask = mask.filter(ImageFilter.MinFilter(size=3))
mask = mask.filter(ImageFilter.GaussianBlur(radius=1.8))

rgb = subject_src.convert("RGB")
rp = rgb.load()
mp = mask.load()
for y in range(sh):
    for x in range(sw):
        r, g, b = rp[x, y]
        a = mp[x, y]
        if a == 0:
            continue
        if b > r + 8:
            rp[x, y] = (r, g, min(b, max(int((r + g) / 2), r - 5)))
        if a < 180 and b > g:
            t = (180 - a) / 180
            rp[x, y] = (
                int(r * (1 - t) + 248 * t),
                int(g * (1 - t) + 236 * t),
                int(min(b, g) * (1 - t) + 210 * t),
            )

rgb = ImageEnhance.Contrast(rgb).enhance(1.26)
rgb = ImageEnhance.Color(rgb).enhance(1.03)
rgb = ImageEnhance.Brightness(rgb).enhance(1.05)
rgb = ImageEnhance.Sharpness(rgb).enhance(2.2)
rgb = rgb.filter(ImageFilter.UnsharpMask(radius=1.6, percent=160, threshold=2))
cutout = Image.merge("RGBA", (*rgb.split(), mask))

# Bounding box of subject (opaque pixels) → true visual center
mp = mask.load()
min_x, min_y, max_x, max_y = sw, sh, 0, 0
for y in range(sh):
    for x in range(sw):
        if mp[x, y] > 40:
            if x < min_x:
                min_x = x
            if y < min_y:
                min_y = y
            if x > max_x:
                max_x = x
            if y > max_y:
                max_y = y

# Focus on upper body / face: weight center toward upper third of bbox
face_cx = (min_x + max_x) / 2
face_cy = min_y + (max_y - min_y) * 0.38
print("subject bbox", min_x, min_y, max_x, max_y, "face center", face_cx, face_cy)

SIZE = 840
canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
cp = canvas.load()
cx = cy = SIZE / 2.0
maxd = SIZE * 0.72
for y in range(SIZE):
    for x in range(SIZE):
        d = min(1.0, (((x - cx) ** 2 + (y - cy) ** 2) ** 0.5) / maxd)
        cp[x, y] = (
            int(253 - 20 * d),
            int(244 - 36 * d),
            int(218 - 46 * d),
            255,
        )

# Scale subject so face fills circle nicely, then paste so face_center → canvas center
inner = int(SIZE * 0.68)
target_h = inner
target_w = int(sw * (target_h / sh))
if target_w > inner:
    target_w = inner
    target_h = int(sh * (target_w / sw))

cutout_r = cutout.resize((target_w, target_h), Image.Resampling.LANCZOS)
sx = target_w / sw
sy = target_h / sh
face_cx_r = face_cx * sx
face_cy_r = face_cy * sy

paste_x = int(round(SIZE / 2 - face_cx_r))
paste_y = int(round(SIZE / 2 - face_cy_r))
canvas.alpha_composite(cutout_r, (paste_x, paste_y))

# Scrub leftover blue
cp = canvas.load()
for y in range(SIZE):
    for x in range(SIZE):
        r, g, b, a = cp[x, y]
        if b > r + 12 and b > 75 and not (r > g + 15 and r > 100):
            d = min(1.0, (((x - cx) ** 2 + (y - cy) ** 2) ** 0.5) / maxd)
            cp[x, y] = (
                int(253 - 20 * d),
                int(244 - 36 * d),
                int(218 - 46 * d),
                255,
            )

frame = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
fd = ImageDraw.Draw(frame)
pad = 22
fd.ellipse([pad, pad, SIZE - pad, SIZE - pad], outline=(184, 148, 48, 140), width=8)
fd.ellipse(
    [pad + 9, pad + 9, SIZE - pad - 9, SIZE - pad - 9],
    outline=(255, 236, 180, 70),
    width=2,
)
canvas = Image.alpha_composite(canvas, frame)

final = canvas.convert("RGB")
final = ImageEnhance.Sharpness(final).enhance(1.1)
final.save(out, "PNG", optimize=True)
print("saved", out, "paste", paste_x, paste_y)
