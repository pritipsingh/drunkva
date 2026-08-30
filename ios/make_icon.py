"""Generate the Drunkva app icon.

Same visual language as the app: near-black ground, a few neon pools of light,
one glass silhouette with a glowing rim. Rerun after changing the palette.

    python3 make_icon.py
"""

import math
import random
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

SIZE = 1024
OUT = Path(__file__).resolve().parent / "Drunkva/Assets.xcassets/AppIcon.appiconset/AppIcon.png"

VOID = (7, 6, 13)
ACID = (124, 255, 107)
MAGENTA = (255, 45, 149)
CYAN = (0, 229, 255)
VIOLET = (123, 44, 255)
AMBER = (255, 176, 32)


def glow(center, radius, color, strength):
    """A single soft pool of light on black, ready to be added to the canvas."""
    layer = Image.new("RGB", (SIZE, SIZE), (0, 0, 0))
    ImageDraw.Draw(layer).ellipse(
        [center[0] - radius, center[1] - radius, center[0] + radius, center[1] + radius],
        fill=tuple(int(c * strength) for c in color),
    )
    return layer.filter(ImageFilter.GaussianBlur(radius * 0.62))


def glass_polygon(cx, cy, w, h):
    """The same tapered pint silhouette the app draws in SwiftUI."""
    taper = w * 0.13
    left, right = cx - w / 2, cx + w / 2
    top, bottom = cy - h / 2, cy + h / 2
    points = [(left, top), (right, top), (right - taper, bottom)]
    for step in range(21):  # shallow rounded base
        t = step / 20
        x = (right - taper) * (1 - t) + (left + taper) * t
        points.append((x, bottom + math.sin(math.pi * t) * h * 0.03))
    points.append((left + taper, bottom))
    return points


def main() -> None:
    canvas = Image.new("RGB", (SIZE, SIZE), VOID)

    for center, radius, color, strength in [
        ((215, 205), 240, VIOLET, 0.52),
        ((835, 175), 205, MAGENTA, 0.44),
        ((850, 855), 225, CYAN, 0.30),
        ((170, 880), 195, ACID, 0.20),
    ]:
        canvas = ImageChops.add(canvas, glow(center, radius, color, strength))

    glass = glass_polygon(512, 500, 296, 412)

    # Halo behind the glass, so it reads as lit rather than pasted on.
    halo = Image.new("RGB", (SIZE, SIZE), (0, 0, 0))
    ImageDraw.Draw(halo).polygon(glass, fill=(70, 34, 104))
    canvas = ImageChops.add(canvas, halo.filter(ImageFilter.GaussianBlur(52)))

    overlay = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)

    # Liquid fills the lower two thirds, clipped to the silhouette.
    surface = 500 - 412 / 2 + 412 * 0.36
    liquid_mask = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(liquid_mask).polygon(glass, fill=255)
    ImageDraw.Draw(liquid_mask).rectangle([0, 0, SIZE, surface], fill=0)
    liquid = Image.new("RGBA", (SIZE, SIZE), AMBER + (232,))
    overlay.paste(liquid, (0, 0), liquid_mask)

    # Surface highlight, clipped to the glass so it does not overshoot the rim.
    highlight = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    ImageDraw.Draw(highlight).line(
        [(0, surface), (SIZE, surface)], fill=(255, 255, 255, 160), width=8
    )
    overlay.paste(highlight, (0, 0), ImageChops.multiply(liquid_mask, highlight.split()[3]))

    draw.line(glass + [glass[0]], fill=(255, 255, 255, 240), width=14, joint="curve")

    canvas = Image.alpha_composite(canvas.convert("RGBA"), overlay).convert("RGB")

    # A little grain, same idea as the app's FilmGrain layer.
    rng = random.Random(1904)
    pixels = canvas.load()
    for _ in range(SIZE * SIZE // 110):
        x, y = rng.randrange(SIZE), rng.randrange(SIZE)
        r, g, b = pixels[x, y]
        lift = rng.randint(5, 18)
        pixels[x, y] = (min(r + lift, 255), min(g + lift, 255), min(b + lift, 255))

    OUT.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(OUT)
    print(f"Wrote {OUT} ({SIZE}x{SIZE})")


if __name__ == "__main__":
    main()
