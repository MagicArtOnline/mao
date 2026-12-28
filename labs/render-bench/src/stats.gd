extends RefCounted
## Frame-time statistics. Percentiles use linear interpolation between closest ranks:
## rank = p/100 * (count - 1). "worst 1 %" is the mean of the slowest 1 % of frames (at least one).


static func percentile(sorted_ms: PackedFloat64Array, p: float) -> float:
	if sorted_ms.is_empty():
		return 0.0
	var rank := clampf(p, 0.0, 100.0) / 100.0 * (sorted_ms.size() - 1)
	var lo := int(floor(rank))
	var hi := mini(lo + 1, sorted_ms.size() - 1)
	return lerpf(sorted_ms[lo], sorted_ms[hi], rank - lo)


static func mean(ms: PackedFloat64Array) -> float:
	var total := 0.0
	for x in ms:
		total += x
	return total / ms.size() if ms.size() > 0 else 0.0


static func summary(ms: PackedFloat64Array) -> Dictionary:
	var s := ms.duplicate()
	s.sort()
	var worst := s.slice(s.size() - maxi(1, int(ceil(s.size() * 0.01)))) if s.size() > 0 else s
	return {
		"count": s.size(),
		"avg": snappedf(mean(s), 0.001),
		"p50": snappedf(percentile(s, 50.0), 0.001),
		"p95": snappedf(percentile(s, 95.0), 0.001),
		"p99": snappedf(percentile(s, 99.0), 0.001),
		"worst_1pct_avg": snappedf(mean(worst), 0.001),
		"max": snappedf(s[s.size() - 1] if s.size() > 0 else 0.0, 0.001),
	}
