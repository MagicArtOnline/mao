// The same surface for water: the only see-through thing drawn with it. Solid things must not write ALPHA, or they are drawn with the
// see-through ones and are missing from the picture of the solid world (look/reading/grey_world.gd reads it).
shader_type spatial;
render_mode specular_disabled;
#define SEE_THROUGH
#include "toon.gdshaderinc"
