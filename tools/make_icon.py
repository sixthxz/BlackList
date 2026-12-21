"""The minimap icon: a VT monogram. A serif V whose right stroke is the stem of a T, red on a
near-black disc with a thin red ring. 64x64 TGA with alpha.

    python tools/make_icon.py [out.tga]

The shapes are drawn in the coordinates of the 1254 px reference image (the circle's center at
622, 598, radius 475) and scaled down to the icon.
"""
import struct
import sys

N, SS = 64, 8  # size, supersamples per axis
BG = (0.055, 0.012, 0.016)
RED = (0.86, 0.07, 0.10)
RING = (0.55, 0.04, 0.06)
TOP, BOTTOM_Y = 380, 930  # the mark's height in the reference, for its shading
CX, CY, K = 622, 598, 29.0 / 475  # reference circle center, and scale to icon pixels
LIFT = 3.4  # the mark sits low in the reference: move it up to the middle of the disc

# Polished from the reference, not copied: upright, no stray stroke between the arms, the stem
# curving into the V's point, a centered serif, and a bar heavy enough to read at 21 px.
SHAPES = [
    [(372, 386), (468, 386), (680, 795), (650, 930)],                          # left arm of the V
    [(684, 396), (746, 396), (746, 690), (734, 760), (708, 830), (650, 930),
     (672, 850), (684, 780)],                                                  # the T's stem, the V's right arm
    [(316, 380), (524, 380), (512, 402), (328, 402)],                          # serif on the left arm
    [(604, 384), (958, 384), (946, 418), (616, 418)],                          # the T's bar
    [(916, 386), (962, 384), (954, 430), (944, 478)],                          # its hooked end
]


def to_icon(p):
    return (N / 2 + (p[0] - CX) * K, N / 2 + (p[1] - CY) * K - LIFT)


POLYS = [[to_icon(p) for p in s] for s in SHAPES]


def in_poly(x, y, poly):
    inside = False
    j = len(poly) - 1
    for i in range(len(poly)):
        (xi, yi), (xj, yj) = poly[i], poly[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            inside = not inside
        j = i
    return inside


def main(out):
    r = N / 2
    ring_r, ring_w = r - 2.2, 1.0
    top, bottom = to_icon((0, TOP))[1], to_icon((0, BOTTOM_Y))[1]
    rows = []
    for y in range(N):
        row = bytearray()
        for x in range(N):
            acc = [0.0, 0.0, 0.0]
            disc = 0
            for sy in range(SS):
                for sx in range(SS):
                    px, py = x + (sx + .5) / SS, y + (sy + .5) / SS
                    d = ((px - r) ** 2 + (py - r) ** 2) ** .5
                    if d > r - .3:
                        continue
                    disc += 1
                    if abs(d - ring_r) <= ring_w / 2:
                        c = RING
                    elif any(in_poly(px, py, p) for p in POLYS):
                        # A soft metallic shade: brighter at the top, deeper at the point.
                        t = min(1, max(0, (py - top) / (bottom - top)))
                        c = tuple(min(1, v * (1.18 - 0.45 * t)) for v in RED)
                    else:
                        c = BG
                    for k in range(3):
                        acc[k] += c[k]
            if disc:
                acc = [v / disc for v in acc]
            row += bytes((round(acc[2] * 255), round(acc[1] * 255), round(acc[0] * 255), round(disc / SS ** 2 * 255)))
        rows.append(row)
    with open(out, 'wb') as f:
        f.write(struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, N, N, 32, 8))
        for row in reversed(rows):  # TGA rows go bottom up
            f.write(row)


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else 'Media/icon64.tga')
