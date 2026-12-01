class_name Tick
extends RefCounted
## Fixed-step timing. All gameplay advances in whole ticks at RATE ticks per second.
## Speeds are expressed in px/second and integrated with DT; durations are in ticks.

const RATE: int = 60
const DT: float = 1.0 / 60.0


static func from_seconds(seconds: float) -> int:
	return roundi(seconds * RATE)
