// The hair that is only painted on the skin: the shade between the roots, thinning out towards the edge of the hair.

// How much of the skin hair shades at a place. field = metres inside the hairline, uneven = noise 0 to 1, a few millimetres wide
float under_hair(float field, float uneven, float dots) {
	float edge = smoothstep(-0.004, 0.020, field + (uneven - 0.5) * 0.010);
	return edge * mix(dots, 1.0, edge); // single roots at the edge, closed further in
}
