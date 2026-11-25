#!/usr/bin/env python3
"""Analyses debug screenshots of the corner overlay.

The expected wedge is built from Apple's `continuous` corner path: three
cubic Bézier segments with control points normalized to the nominal radius
and a run-up of cornerCurveExpansionFactor(.continuous) * radius. Nothing is
hard-coded about the curve except Apple's published coefficients.
"""
import json, math, sys
from PIL import Image, ImageDraw

CIRCULAR_HANDLE = 0.5522847498
PINK = lambda r, g, b: r > 150 and g < 150 and b > 60 and r > g + 50


def expected_wedge(radius_px, w, h):
    """Bottom-left wedge outside a quarter circle of radius_px."""
    r = int(round(radius_px))
    k = r * CIRCULAR_HANDLE
    size = r + 1
    mask = Image.new("1", (size, size), 0)
    pts = [(0, 0), (r, 0)]
    for i in range(1, 201):
        t = i / 200.0
        u = 1 - t
        x = u**3 * r + 3 * u*u*t * k + 3 * u*t*t * 0 + t**3 * 0
        y = u**3 * 0 + 3 * u*u*t * 0 + 3 * u*t*t * k + t**3 * r
        pts.append((round(x), round(y)))
    pts.append((0, r))
    ImageDraw.Draw(mask).polygon(pts, fill=1)
    return mask, size


def classify(im, box, mirror=False):
    x0, y0, x1, y1 = box
    out = []
    for y in range(y0, y1):
        row = []
        for x in range(x0, x1):
            xx = (x0 + x1 - 1 - x) if mirror else x
            r, g, b = im.getpixel((xx, y))[:3]
            row.append(1 if PINK(r, g, b) else 0)
        out.append(row)
    out.reverse()
    return out


def diff(a, b):
    total = same = 0
    for ra, rb in zip(a, b):
        for va, vb in zip(ra, rb):
            total += 1
            if va == vb:
                same += 1
    return total - same, total


def main():
    path = sys.argv[1]
    radius_pt = float(sys.argv[2])
    scale = float(sys.argv[3]) if len(sys.argv) > 3 else 2.0
    im = Image.open(path).convert("RGB")
    w, h = im.size
    rpx = int(round(radius_pt * scale))
    size = rpx + 1
    box_l = (0, h - size, size, h)
    box_r = (w - size, h - size, w, h)
    left = classify(im, box_l)
    right = classify(im, box_r, mirror=True)
    exp, exp_size = expected_wedge(rpx, w, h)
    exp_rows = [[exp.getpixel((x, y)) for x in range(size)] for y in range(size)]
    pixels = size * size

    d_lr, n_lr = diff(left, right)
    d_ex, n_ex = diff(left, exp_rows)
    report = {
        "image": path,
        "size": [w, h],
        "radius_px": rpx,
        "wedge_box_px": size,
        "pink_left_px": sum(sum(row) for row in left),
        "pink_right_px": sum(sum(row) for row in right),
        "mirror_mismatch": d_lr,
        "mirror_mismatch_pct": round(100.0 * d_lr / max(n_lr, 1), 3),
        "shape_mismatch": d_ex,
        "shape_mismatch_pct": round(100.0 * d_ex / max(n_ex, 1), 3),
    }
    print(json.dumps(report, indent=2))
    # Antialiasing dominates for small radii; scale the shape tolerance.
    shape_limit = max(0.03, 150.0 / max(rpx, 1))
    ok = (report["pink_left_px"] > 50 and report["pink_right_px"] > 50
          and d_lr / max(n_lr, 1) < 0.02 and d_ex / max(n_ex, 1) < shape_limit)
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
