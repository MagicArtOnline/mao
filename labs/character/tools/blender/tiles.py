"""Where each kind of strand sits in the hair picture: name -> left, top, width, height in pixels."""
WIDTH, HEIGHT = 1024, 512

TILES: dict[str, tuple[int, int, int, int]] = {
    "dense": (0, 0, 160, 512),
    "middle": (160, 0, 112, 512),
    "wisp": (272, 0, 48, 512),
    "wavy dense": (320, 0, 144, 512),
    "wavy": (464, 0, 112, 512),
    "wavy wisp": (576, 0, 48, 512),
    "ringlet": (624, 0, 64, 512),
    "loose curl": (688, 0, 64, 512),
    "braid": (752, 0, 56, 512),
    "loc": (808, 0, 40, 512),
    "coils": (848, 0, 176, 176),
    "small coils": (848, 176, 88, 88),
    "brow": (936, 176, 88, 88),
    "short": (848, 264, 88, 124),
    "baby": (936, 264, 88, 124),
    "beard": (848, 388, 176, 124),
}
