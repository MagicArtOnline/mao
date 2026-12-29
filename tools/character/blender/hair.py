"""Builds every hair style, brow and beard on the average head and writes data/hair.bin (format mao.lab.hair/1).

    blender -b --factory-startup -t 3 -P tools/character/blender/hair.py [-- name of one style ...]

With names only those styles are made again; the others are taken from the file that is already there.
"""
from __future__ import annotations

import gzip
import hashlib
import json
import struct
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import face_hair  # noqa: E402
import styles  # noqa: E402
from groom import Groom  # noqa: E402
from head import Head  # noqa: E402
from tiles import HEIGHT, TILES, WIDTH  # noqa: E402

OUT = Path(__file__).resolve().parents[3] / "game" / "body" / "data" / "hair.bin"
FORMAT = "mao.lab.hair/1"
STEP = 3e-5  # metres per unit of a stored place
STRIP = np.dtype([("tile", "u1"), ("shape", "u1"), ("seed", "u1"), ("rank", "u1"), ("count", "u1"), ("cut", "u1")])
POINT = np.dtype([("at", "<i2", 3), ("side", "i1", 3), ("light", "u1"), ("width", "<u2")])


def pack(g: Groom) -> tuple[bytes, bytes]:
    names = list(TILES)
    strips = np.zeros(len(g.strips), STRIP)
    points = np.zeros(sum(len(s.points) for s in g.strips), POINT)
    at = 0
    for i, s in enumerate(g.strips):
        n = len(s.points)
        strips[i] = (names.index(s.tile), s.shape, int(s.seed * 255), s.rank, n, s.cut)
        row = points[at:at + n]
        row["at"], row["side"] = np.round(s.points / STEP), np.round(s.side * 127)
        row["light"], row["width"] = np.round(np.clip(s.light, 0, 1) * 255), np.round(s.width * 1e5)
        at += n
    return strips.tobytes(), points.tobytes()


def old() -> dict[str, tuple[bytes, bytes, dict]]:
    if not OUT.exists():
        return {}
    raw = gzip.decompress(OUT.read_bytes())
    size = struct.unpack_from("<I", raw)[0]
    header = json.loads(raw[4:4 + size])
    found = {}
    for e in header["styles"]:
        a = 4 + size + e["offset"]
        b = a + e["strips"] * STRIP.itemsize
        found[e["group"] + "/" + e["name"]] = (raw[a:b], raw[b:b + e["points"] * POINT.itemsize], e)
    return found


def main() -> None:
    wanted = set(sys.argv[sys.argv.index("--") + 1:]) if "--" in sys.argv else set()
    have = old() if wanted else {}
    head = Head()
    entries, blob = [], b""
    for group, rows in {"hair": styles.HAIR, "beard": face_hair.BEARD, "brow": face_hair.BROW}.items():
        for number, (name, make, *more) in enumerate(rows):
            key = f"{group}/{name}"
            if wanted and name not in wanted and key in have:
                a, b, entry = have[key]
            else:
                g = Groom(head, 100 + number)
                make(g)
                g.shade()
                a, b = pack(g)
                entry = {"group": group, "name": name, "swell": False, "cover": 1.0, "triangles": g.triangles, "strips": len(g.strips), "points": len(b) // POINT.itemsize}
                print(f"{key}: {len(g.strips)} strips, {g.triangles} triangles", flush=True)
            entries.append({**entry, **(more[0] if more else {}), "offset": len(blob)})
            blob += a + b
    header = {"format": FORMAT, "step": STEP, "tiles": [[n, x / WIDTH, y / HEIGHT, (x + w) / WIDTH, (y + h) / HEIGHT] for n, (x, y, w, h) in TILES.items()], "styles": entries}
    text = json.dumps(header, separators=(",", ":")).encode()
    OUT.write_bytes(gzip.compress(struct.pack("<I", len(text)) + text + blob, 9, mtime=0))
    print("hair.bin", OUT.stat().st_size, "bytes, sha256", hashlib.sha256(OUT.read_bytes()).hexdigest())


main()
