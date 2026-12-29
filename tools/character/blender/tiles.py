"""Where each kind of strand sits in the hair picture: name -> left, top, width, height, all multiples of 16 so that every
baked size of the picture has whole pixels. The largest size has SCALE pixels per unit; each further one half as many."""
WIDTH, HEIGHT = 1024, 512
SCALE, SIZES = 2, 6

TILES: dict[str, tuple[int, int, int, int]] = {
    "dense": (0, 0, 160, 512),
    "middle": (160, 0, 112, 512),
    "wisp": (272, 0, 48, 512),
    "wavy dense": (320, 0, 144, 512),
    "wavy": (464, 0, 112, 512),
    "wavy wisp": (576, 0, 48, 512),
    "ringlet": (624, 0, 64, 512),
    "loose curl": (688, 0, 64, 512),
    "braid": (752, 0, 64, 512),
    "loc": (816, 0, 48, 512),
    "coils": (864, 0, 160, 160),
    "small coils": (864, 160, 80, 96),
    "brow": (944, 160, 48, 96),
    "short": (864, 256, 80, 128),
    "baby": (944, 256, 80, 128),
    "beard": (864, 384, 160, 128),
    "lash": (992, 160, 32, 96),
}
