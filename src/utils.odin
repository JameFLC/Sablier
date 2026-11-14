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

lerp_f32 :: proc (a, b: f32, t: $E) -> (x: f32) {return a * (1 - t) + b * t}


animated_color_from_signal :: proc(
	signal: Signal,
	none, hovered, clicked: Color,
	color_tween: ^Button_Color_Tween,
) -> (
	result: Color,
) {
	is_hovered := signal == .Hovered || signal == .Click
	is_down := signal == .Down
	tween.to(&color_tween.hover, 1 if is_hovered else 0, .Linear, 100 * MILLISECOND)
	tween.to(
		&color_tween.clicked,
		1 if is_down else 0,
		.Linear,
		(0 if is_down else 100) * MILLISECOND,
		(0 if is_down else 20) * MILLISECOND,
	)

	result = lerp_colors(none, hovered, tween.value(color_tween.hover))
	result = lerp_colors(result, clicked, tween.value(color_tween.clicked))
	return
}
