package main

import "core:time"
import "tween"

MILLISECOND :: time.Millisecond
SECOND :: time.Second
MINUTE :: time.Minute
HOUR :: time.Hour

time_to_ms :: proc(t: time.Time) -> i64 {
	return t._nsec / 1_000_000
}

lerp_f32 :: proc (a, b, t: f32) -> (x: f32) {return a * (1 - t) + b * t}


