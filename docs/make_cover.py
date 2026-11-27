"""Textless cover: a magnifying glass (researcher), a balance scale (judge) with a
return arrow back to the glass, and an open book (the course).

Drawn at 2x and downsampled; written at 1376x578 (dev.to) and 1200x675 (Builder
Center), each named by a hash of its bytes.

    python3 docs/make_cover.py docs
"""

import hashlib
import io
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

SURFACE = (26, 26, 25)
PAPER = (236, 233, 224)
MUTED = (128, 127, 120)
RULE = (58, 58, 55)
BLUE = (57, 135, 229)
ORANGE = (217, 89, 38)


def arrow_head(d, tip, angle, size, fill):
    a1, a2 = angle + math.radians(150), angle - math.radians(150)
    pts = [
        tip,
        (tip[0] + size * math.cos(a1), tip[1] + size * math.sin(a1)),
        (tip[0] + size * math.cos(a2), tip[1] + size * math.sin(a2)),
    ]
    d.polygon(pts, fill=fill)


def draw(w, h):
    S = 2
    W, H = w * S, h * S
    img = Image.new("RGB", (W, H), SURFACE)
    d = ImageDraw.Draw(img)
    u = H / 578  # scale unit: the dev.to height
    cy = H * 0.52

    # magnifying glass (researcher), blue
    gx, gr = W * 0.22, 92 * u
    d.ellipse([gx - gr, cy - gr, gx + gr, cy + gr], outline=BLUE, width=int(22 * u))
    for i, ln in enumerate([0.55, 0.8, 0.45]):  # lines of text seen through the lens
        y = cy - 30 * u + i * 30 * u
        d.rounded_rectangle([gx - 50 * u, y - 6 * u, gx - 50 * u + 100 * u * ln, y + 6 * u], 5 * u, fill=MUTED)
    hx, hy = gx + gr * 0.72, cy + gr * 0.72
    d.line([hx, hy, hx + 85 * u, hy + 85 * u], fill=BLUE, width=int(30 * u))

    # balance scale (judge), paper
    sx = W * 0.5
    top = cy - 120 * u
    d.line([sx, top, sx, cy + 110 * u], fill=PAPER, width=int(16 * u))
    d.rounded_rectangle([sx - 70 * u, cy + 102 * u, sx + 70 * u, cy + 124 * u], 8 * u, fill=PAPER)
    tilt = math.radians(-9)
    arm = 150 * u
    lx, ly = sx - arm * math.cos(tilt), top - arm * math.sin(tilt)
    rx, ry = sx + arm * math.cos(tilt), top + arm * math.sin(tilt)
    d.line([lx, ly, rx, ry], fill=PAPER, width=int(14 * u))
    d.ellipse([sx - 18 * u, top - 18 * u, sx + 18 * u, top + 18 * u], fill=PAPER)
    for px, py, fill in [(lx, ly, ORANGE), (rx, ry, BLUE)]:
        bowl_y = py + 95 * u
        d.line([px, py, px - 55 * u, bowl_y], fill=MUTED, width=int(5 * u))
        d.line([px, py, px + 55 * u, bowl_y], fill=MUTED, width=int(5 * u))
        d.chord([px - 70 * u, bowl_y - 40 * u, px + 70 * u, bowl_y + 40 * u], 0, 180, fill=fill)

    # return loop: from under the scale back to the glass (fail -> research again), orange
    lx0, lx1 = gx + 20 * u, sx - 20 * u
    ly0 = cy + 175 * u
    d.arc([lx0, ly0 - 80 * u, lx1, ly0 + 40 * u], 15, 165, fill=ORANGE, width=int(12 * u))
    ang = math.radians(165)
    ex = (lx0 + lx1) / 2 + (lx1 - lx0) / 2 * math.cos(ang)
    ey = (ly0 - 20 * u) + 60 * u * math.sin(ang)
    arrow_head(d, (ex - 6 * u, ey - 14 * u), math.radians(-115), 40 * u, ORANGE)

    # forward arrow: scale -> book (pass), paper
    ax0, ax1 = W * 0.62, W * 0.70
    d.line([ax0, cy, ax1 - 20 * u, cy], fill=PAPER, width=int(10 * u))
    arrow_head(d, (ax1, cy), 0, 40 * u, PAPER)

    # open book (course)
    bx = W * 0.82
    bw, bh = 120 * u, 160 * u
    left = [(bx - bw, cy - bh / 2 + 14 * u), (bx, cy - bh / 2), (bx, cy + bh / 2), (bx - bw, cy + bh / 2 + 14 * u)]
    right = [(bx, cy - bh / 2), (bx + bw, cy - bh / 2 + 14 * u), (bx + bw, cy + bh / 2 + 14 * u), (bx, cy + bh / 2)]
    d.polygon(left, fill=PAPER)
    d.polygon(right, fill=(220, 216, 205))
    d.line([bx, cy - bh / 2, bx, cy + bh / 2], fill=RULE, width=int(4 * u))
    for i in range(5):
        y = cy - bh / 2 + 34 * u + i * 26 * u
        c = BLUE if i == 0 else MUTED
        d.rounded_rectangle([bx - bw + 18 * u, y, bx - 18 * u - (30 * u if i % 2 else 0), y + 9 * u], 4 * u, fill=c)
        c = ORANGE if i == 2 else MUTED
        d.rounded_rectangle(
            [bx + 18 * u, y + 4 * u, bx + bw - 18 * u - (30 * u if i % 2 == 0 else 0), y + 13 * u], 4 * u, fill=c
        )

    return img.resize((w, h), Image.LANCZOS)


def write(img, out_dir, stem):
    buf = io.BytesIO()
    img.save(buf, "JPEG", quality=90, optimize=True)
    data = buf.getvalue()
    path = Path(out_dir) / f"{stem}.{hashlib.sha256(data).hexdigest()[:8]}.jpg"
    path.write_bytes(data)
    print(f"wrote {path}  {img.size[0]}x{img.size[1]}  {len(data) // 1024} KB")


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "."
    write(draw(1376, 578), out, "devto-cover")
    write(draw(1200, 675), out, "builder-cover")
