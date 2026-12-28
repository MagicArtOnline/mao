// Inverted-hull outline: the mesh again, pushed out along its normals, only its back faces drawn in one flat colour.
shader_type spatial;
render_mode cull_front, unshaded;
uniform vec4 outline_color : source_color = vec4(0.36, 0.27, 0.40, 1.0);
uniform float width = 0.022;
void vertex() { VERTEX += NORMAL * width; }
void fragment() { ALBEDO = outline_color.rgb; }
