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

lerp_f32 :: proc "contextless" (a, b: f32, t: $E) -> (x: f32) {return a * (1 - t) + b * t}

lerp_color :: proc "contextless" (a, b: Color, t: $E) -> (x: Color) {
	x.r = cast(u8)(f32(a.r) * (1 - t) + f32(b.r) * t)
	x.g = cast(u8)(f32(a.g) * (1 - t) + f32(b.g) * t)
	x.b = cast(u8)(f32(a.b) * (1 - t) + f32(b.b) * t)
	x.a = cast(u8)(f32(a.a) * (1 - t) + f32(b.a) * t)
	return
}

set_alpha :: proc(color: Color, a: u8) -> Color {
	color := color
	color.a = u8((f32(a) * f32(color.a) / 255) * 255)
	return color
}

multiply_alpha :: proc(color: Color, a: f32) -> Color {
	color := color
	color.a = u8((a * f32(color.a) / 255) * 255)
	return color
}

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

	result = lerp_color(none, hovered, tween.value(color_tween.hover))
	result = lerp_color(result, clicked, tween.value(color_tween.clicked))
	return
}
