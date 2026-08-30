"""Generate the Devfolio / GitHub cover image.

Same palette as the app: near-black ground, neon pools, the glass, the wordmark.

    python3 make_cover.py
"""

import math
import random
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

W, H = 1920, 1080
OUT = Path(__file__).resolve().parent / "cover.png"

VOID = (7, 6, 13)
ACID = (124, 255, 107)
MAGENTA = (255, 45, 149)
CYAN = (0, 229, 255)
VIOLET = (123, 44, 255)
AMBER = (255, 176, 32)


def glow(center, radius, color, strength):
    layer = Image.new("RGB", (W, H), (0, 0, 0))
    ImageDraw.Draw(layer).ellipse(
        [center[0] - radius, center[1] - radius, center[0] + radius, center[1] + radius],
        fill=tuple(int(c * strength) for c in color),
    )
    return layer.filter(ImageFilter.GaussianBlur(radius * 0.6))


def font(size, weight="Bold"):
    """Fall back through the fonts that actually exist on a stock macOS."""
    for path in (
        f"/System/Library/Fonts/Supplemental/Futura.ttc",
        f"/System/Library/Fonts/Avenir Next.ttc",
        f"/System/Library/Fonts/Helvetica.ttc",
    ):
        try:
            return ImageFont.truetype(path, size)
        except OSError:
            continue
    return ImageFont.load_default()


def glass_polygon(cx, cy, w, h):
    taper = w * 0.13
    left, right = cx - w / 2, cx + w / 2
    top, bottom = cy - h / 2, cy + h / 2
    pts = [(left, top), (right, top), (right - taper, bottom)]
    for step in range(21):
        t = step / 20
        x = (right - taper) * (1 - t) + (left + taper) * t
        pts.append((x, bottom + math.sin(math.pi * t) * h * 0.03))
    pts.append((left + taper, bottom))
    return pts


def main() -> None:
    canvas = Image.new("RGB", (W, H), VOID)
    for center, radius, color, strength in [
        ((330, 250), 400, VIOLET, 0.55),
        ((1600, 200), 340, MAGENTA, 0.45),
        ((1640, 900), 380, CYAN, 0.32),
        ((260, 950), 320, ACID, 0.22),
        ((960, 540), 300, AMBER, 0.10),
    ]:
        canvas = ImageChops.add(canvas, glow(center, radius, color, strength))

    # Glass on the right, wordmark on the left.
    glass = glass_polygon(1450, 560, 300, 420)
    halo = Image.new("RGB", (W, H), (0, 0, 0))
    ImageDraw.Draw(halo).polygon(glass, fill=(70, 34, 104))
    canvas = ImageChops.add(canvas, halo.filter(ImageFilter.GaussianBlur(54)))

    overlay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)

    surface = 560 - 420 / 2 + 420 * 0.36
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).polygon(glass, fill=255)
    ImageDraw.Draw(mask).rectangle([0, 0, W, surface], fill=0)
    overlay.paste(Image.new("RGBA", (W, H), AMBER + (232,)), (0, 0), mask)
    draw.line(glass + [glass[0]], fill=(255, 255, 255, 240), width=13, joint="curve")

    canvas = Image.alpha_composite(canvas.convert("RGBA"), overlay).convert("RGB")
    draw = ImageDraw.Draw(canvas)

    draw.text((150, 380), "DRUNKVA", font=font(150), fill=(255, 255, 255))
    draw.text((156, 560), "Strava, but for the pub.", font=font(58), fill=(214, 214, 224))
    draw.text(
        (158, 650),
        "Log nights out like workouts.",
        font=font(44),
        fill=(150, 150, 168),
    )

    chips = ["SESSIONS", "SEGMENTS", "CHAOS SCORE", "AI COACH"]
    x = 158
    for i, chip in enumerate(chips):
        tint = [ACID, CYAN, MAGENTA, AMBER][i]
        f = font(28)
        w = draw.textlength(chip, font=f)
        draw.rounded_rectangle([x, 780, x + w + 44, 838], radius=29, outline=tint, width=3)
        draw.text((x + 22, 795), chip, font=f, fill=tint)
        x += w + 68

    rng = random.Random(1904)
    px = canvas.load()
    for _ in range(W * H // 130):
        gx, gy = rng.randrange(W), rng.randrange(H)
        r, g, b = px[gx, gy]
        lift = rng.randint(5, 16)
        px[gx, gy] = (min(r + lift, 255), min(g + lift, 255), min(b + lift, 255))

    canvas.save(OUT)
    print(f"Wrote {OUT} ({W}x{H})")


if __name__ == "__main__":
    main()
