#!/usr/bin/env python3
"""Measures the station look's colour rule on screenshots (docs/LOOKS.md, "Colour rule"). Standard library only.

    python3 tools/look/colour_rule.py SHOT.png [...]      # table; exit 1 when a picture breaks the rule

World colours stay quiet so that magic, fire and heat are the only strong ones: at most 1% of the pixels may be above
OKLCH chroma 0.13, the median stays at or below 0.09, and shadows stay open (darkest 5% at OKLab lightness 0.20 or more).
Take the pictures without fire, heat or interface in view, or cut them out with --crop X,Y,W,H (fractions of the picture).
"""
import argparse
import struct
import sys
import zlib

STRONG, STRONG_SHARE, QUIET, DARK = 0.13, 0.01, 0.09, 0.20


def read_png(path):
    """Width, height, channels and unfiltered rows of an 8-bit RGB or RGBA PNG without interlacing (what Godot writes)."""
    data = open(path, "rb").read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG")
    at, packed, header = 8, b"", None
    while at < len(data):
        size, kind = struct.unpack(">I4s", data[at:at + 8])
        body = data[at + 8:at + 8 + size]
        if kind == b"IHDR":
            header = struct.unpack(">IIBBBBB", body)
        elif kind == b"IDAT":
            packed += body
        at += size + 12
    width, height, depth, colour, _, _, interlace = header
    if depth != 8 or colour not in (2, 6) or interlace:
        raise ValueError("only 8-bit RGB or RGBA without interlacing")
    channels = 3 if colour == 2 else 4
    raw, stride = zlib.decompress(packed), width * channels
    rows, above = [], bytearray(stride)
    for y in range(height):
        start = y * (stride + 1)
        mode, row = raw[start], bytearray(raw[start + 1:start + 1 + stride])
        if mode == 2:
            row = bytearray((a + b) & 255 for a, b in zip(row, above))
        elif mode:
            for i in range(stride):
                left = row[i - channels] if i >= channels else 0
                up = above[i]
                if mode == 1:
                    guess = left
                elif mode == 3:
                    guess = (left + up) >> 1
                else:
                    corner = above[i - channels] if i >= channels else 0
                    p = left + up - corner
                    a, b, c = abs(p - left), abs(p - up), abs(p - corner)
                    guess = left if a <= b and a <= c else up if b <= c else corner
                row[i] = (row[i] + guess) & 255
        rows.append(row)
        above = row
    return width, height, channels, rows


LINEAR = [c / 255 / 12.92 if c <= 10 else ((c / 255 + 0.055) / 1.055) ** 2.4 for c in range(256)]


def oklab(r, g, b):
    """OKLab lightness and OKLCH chroma of an sRGB colour."""
    r, g, b = LINEAR[r], LINEAR[g], LINEAR[b]
    l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3)
    m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3)
    s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3)
    a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
    c = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
    return 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, (a * a + c * c) ** 0.5


def measure(path, crop=(0, 0, 1, 1), step=3):
    width, height, channels, rows = read_png(path)
    x0, y0 = int(crop[0] * width), int(crop[1] * height)
    x1, y1 = int((crop[0] + crop[2]) * width), int((crop[1] + crop[3]) * height)
    light, chroma = [], []
    for y in range(y0, y1, step):
        for x in range(x0, x1, step):
            l, c = oklab(*rows[y][x * channels:x * channels + 3])
            light.append(l)
            chroma.append(c)
    light.sort()
    chroma.sort()
    n = len(light)
    return {"strong": sum(c > STRONG for c in chroma) / n, "median": chroma[n // 2], "p90": chroma[n * 9 // 10], "dark": light[n // 20]}


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("pictures", nargs="+")
    parser.add_argument("--crop", default="0,0,1,1", help="X,Y,W,H as fractions of the picture")
    args = parser.parse_args()
    crop = tuple(float(v) for v in args.crop.split(","))
    broken = 0
    print(f"{'above ' + str(STRONG):>10} {'median':>7} {'90%':>7} {'dark 5%':>8}  picture")
    for path in args.pictures:
        m = measure(path, crop)
        ok = m["strong"] <= STRONG_SHARE and m["median"] <= QUIET and m["dark"] >= DARK
        broken += not ok
        print(f"{m['strong']:>10.2%} {m['median']:>7.3f} {m['p90']:>7.3f} {m['dark']:>8.3f}  {path}  {'ok' if ok else 'BREAKS THE RULE'}")
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
