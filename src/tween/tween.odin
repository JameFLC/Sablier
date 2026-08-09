package tween

import "core:math"
import "core:math/ease"
import "core:time"

Tween :: struct {
	from:     f32,
	to:       f32,
	start:    time.Time,
	duration: time.Duration,
	delay:    time.Duration,
	ease:     ease.Ease,
}

make :: proc(default_value: f32 = 0) -> (result: Tween) {
	result.from = default_value
	result.to = default_value
	return
}

to :: proc(
	tween: ^Tween,
	target_value: f32,
	type: ease.Ease = .Sine_In_Out,
	duration: time.Duration = time.Second,
	delay: time.Duration = 0,
) {
	new_value := target_value != tween.to
	if new_value || tween.start == {} {
		tween.from = value(tween^)
		tween.to = target_value
		tween.start = time.now()
	}
	tween.duration = duration
	tween.delay = delay
	tween.ease = type
}

progress :: proc(tween: Tween) -> (progress: f32) {
	now := time.now()
	SEC :: f32(time.Second)
	duration := f32(tween.duration) / SEC
	delay := f32(tween.delay) / SEC
	since_start := f32(time.diff(tween.start, now)) / SEC

	if duration > 0 {
		progress = clamp((since_start - delay) / duration, 0, 1)
	} else {
		progress = 0 if since_start < delay else 1
	}

    progress = ease.ease(tween.ease, progress)

	return 
}

value :: proc(tween: Tween) -> (value: f32) {
	return math.lerp(tween.from, tween.to, progress(tween))
}
