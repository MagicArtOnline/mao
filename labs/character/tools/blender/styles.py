"""The hair styles: name -> the function that fills a Groom. Names are the options of the record (Schema)."""
from coily_hair import coily_round, coily_short, curly, curly_top
from long_hair import bob, long_straight, long_wavy, short_wavy, shoulder
from short_hair import buzz, cropped, fringe_short, shaved_sides, side_part, swept_back
from tied_hair import knot_high, tied_back
from woven_hair import cornrows, locs, one_braid, small_braids

HAIR = [
    ("cropped", cropped), ("side part", side_part), ("shoulder length", shoulder), ("tied back", tied_back), ("coily, round", coily_round, {"swell": True}),
    ("coily, short", coily_short, {"swell": True}), ("locs", locs, {"cover": 1.0}), ("buzz cut", buzz, {"cover": 0.85}), ("short with fringe", fringe_short), ("swept back", swept_back), ("shaved sides", shaved_sides, {"cover": 0.85}),
    ("bob with fringe", bob), ("wavy, short", short_wavy), ("wavy, long", long_wavy), ("long, straight", long_straight), ("curly", curly),
    ("curly, short sides", curly_top), ("bun", knot_high), ("one braid", one_braid), ("flat braids", cornrows, {"cover": 0.6}), ("many braids", small_braids, {"cover": 0.95}),
]
