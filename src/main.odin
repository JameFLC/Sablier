package main

import "core:fmt"
import "core:math"
import "core:mem"

import rl "vendor:raylib"

main :: proc() {
	when ODIN_DEBUG {
		track: mem.Tracking_Allocator
		mem.tracking_allocator_init(&track, context.allocator)
		context.allocator = mem.tracking_allocator(&track)

		defer {
			if len(track.allocation_map) > 0 {
				fmt.eprintf("=== %v allocations not freed: ===\n", len(track.allocation_map))
				for _, entry in track.allocation_map {
					fmt.eprintf("- %v bytes @ %v\n", entry.size, entry.location)
				}
			}
			mem.tracking_allocator_destroy(&track)
		}
	}
	window_width, window_height: i32 = 300, 200
	rl.SetConfigFlags({.MSAA_4X_HINT})
	rl.InitWindow(window_width, window_height, "Sablier")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)


	// Shader that treats gray image as white with alpha/coverage
	text_shader := rl.LoadShader("res/shaders/base.vs", "res/shaders/maskToAlpha.fs")

	atlas := make_atlas()

	current_key: Key
	current_font: Font_Size

	tick: int

	// Shader that treats gra
	for !rl.WindowShouldClose() {
		if rl.IsWindowResized() {
			window_width = rl.GetScreenWidth()
			window_height = rl.GetScreenHeight()
		}

		center := rl.Vector2{f32(window_width) / 2, f32(window_height) / 2}

		rl.BeginDrawing()
		{
			rl.ClearBackground(COL_BACKGROUND)
			mouse := rl.GetMousePosition()


			pressed_key := rl.GetKeyPressed()

			#partial switch pressed_key {
			case .ZERO:
				current_key = .Zero
			case .ONE:
				current_key = .One
			case .TWO:
				current_key = .Two
			case .THREE:
				current_key = .Three
			case .FOUR:
				current_key = .Four
			case .FIVE:
				current_key = .Five
			case .SIX:
				current_key = .Six
			case .SEVEN:
				current_key = .Seven
			case .EIGHT:
				current_key = .Eight
			case .NINE:
				current_key = .Nine
			case .SEMICOLON:
				current_key = .Colon
			case .MINUS:
				current_key = .Minus
			case .P:
				current_key = .Pause
			case .O:
				current_key = .Play
			case .R:
				current_key = .Reset
			case .X:
				current_key = .Close
			case .M:
				current_key = .Minimize
			case .KP_1:
				current_font = .Secondary
			case .KP_4:
				current_font = .Header
			case .KP_7:
				current_font = .Regular
			}

			// Render Icons from atlas
			rl.BeginShaderMode(text_shader)
			{
				draw_clock(
					center,
					{0.5, 0.5},
					atlas,
					current_font,
					formated_from_timer(Timer(tick * 5)),
					COL_TEXT_PRIMARY,
				)

				draw_clock(
					{center.x, 8},
					{0.5, 0},
					atlas,
					.Header,
					formated_from_timer(Timer(tick / 60)),
					COL_TEXT_PRIMARY,
				)

				draw_clock(
					{center.x, 28},
					{0.5, 0},
					atlas,
					.Secondary,
					formated_from_timer(Timer(tick / 30)),
					COL_TEXT_SECONDARY,
				)
			}
			chrome_button(
				{f32(window_width) - CHROME_BUTTON_WIDTH, 0},
				atlas,
				.Close,
				COL_BTN_CLOSE,
				mouse,
			)
			chrome_button(
				{f32(window_width) - CHROME_BUTTON_WIDTH * 2, 0},
				atlas,
				.Minimize,
				COL_BTN_MINIMIZE,
				mouse,
			)

			circle_center := rl.Vector2{center.x, f32(window_height) - 16 - 14}
			circle_center_left := circle_center
			circle_center_left.x -= 22
			rl.DrawCircleV(circle_center_left, 14, COL_ACCENT)
			draw_atlas_sprite_v(circle_center_left, {0.45, 0.5}, atlas, .Header, .Play, COL_BACKGROUND)

			circle_center_right := circle_center
			circle_center_right.x += 22
			rl.DrawCircleV(circle_center_right, 15, COL_BTN_OUTLINE)
			rl.DrawCircleV(circle_center_right, 14, COL_BTN_FILL)
			draw_atlas_sprite_v(circle_center_right, {0.5, 0.5}, atlas, .Header, .Reset, COL_BTN_ICON)



			if rl.IsKeyDown(.GRAVE) do draw_atlas(0, 0, atlas)
			rl.EndShaderMode()
		}
		rl.EndDrawing()

		tick += 1

		free_all(context.temp_allocator)
	}
}

draw_outline_rect :: proc(x, y, width, height: i32, color: rl.Color) {
	rl.DrawRectangle(x, y, width, 1, color) //              Top
	rl.DrawRectangle(x, y + height - 1, width, 1, color) // Bottom
	rl.DrawRectangle(x, y + 1, 1, height - 2, color) //     Left
	rl.DrawRectangle(x + width - 1, y + 1, 1, height - 2, color) //     Right
}

draw_atlas_sprite :: proc(
	x, y: f32,
	atlas: Atlas,
	font_size: Font_Size,
	key: Key,
	color: rl.Color,
) -> (
	ok: bool,
) {
	font_map: Font_Map
	switch font_size {
	case .Regular:
		font_map = atlas.font_36
	case .Header:
		font_map = atlas.font_16
	case .Secondary:
		font_map = atlas.font_12
	}

	rect, found := get_atlas_sprite(atlas, font_size, key)
	if !found do return false

	rl.DrawTexturePro(
		atlas.texture,
		rl.Rectangle{f32(rect.x), f32(rect.y), f32(rect.w), f32(rect.h)},
		rl.Rectangle{x, y, f32(rect.w), f32(rect.h)},
		{0, 0},
		0,
		color,
	)
	return true
}

draw_atlas_sprite_v :: proc(
	pos, alignement: rl.Vector2,
	atlas: Atlas,
	font_size: Font_Size,
	key: Key,
	color: rl.Color,
) -> (
	ok: bool,
) {
	font_map: Font_Map
	switch font_size {
	case .Regular:
		font_map = atlas.font_36
	case .Header:
		font_map = atlas.font_16
	case .Secondary:
		font_map = atlas.font_12
	}

	rect, found := get_atlas_sprite(atlas, font_size, key)
	if !found do return false

	offset := rl.Vector2 {
		lerp_f32(0, f32(rect.w), alignement.x),
		lerp_f32(0, f32(rect.h), alignement.y),
	}

	rl.DrawTexturePro(
		atlas.texture,
		rl.Rectangle{f32(rect.x), f32(rect.y), f32(rect.w), f32(rect.h)},
		rl.Rectangle{pos.x - offset.x, pos.y - offset.y, f32(rect.w), f32(rect.h)},
		{0, 0},
		0,
		color,
	)
	return true
}

draw_atlas :: proc(x, y: i32, atlas: Atlas) {
	rl.DrawTexture(atlas.texture, x, y, rl.WHITE)
	for key, value in atlas.font_16 {
		draw_outline_rect(x + value.x, y + value.y, value.w, value.h, rl.RED)
	}
	for key, value in atlas.font_36 {
		draw_outline_rect(x + value.x, y + value.y, value.w, value.h, rl.GREEN)
	}
	for key, value in atlas.font_12 {
		draw_outline_rect(x + value.x, y + value.y, value.w, value.h, rl.BLUE)
	}
}


// TODO: Add minus sign for negative and add the sprite to the atlas
draw_clock :: proc(
	pos, alignement: rl.Vector2,
	atlas: Atlas,
	font_size: Font_Size,
	formated_timer: Formated_Timer,
	color: rl.Color,
) {
	font := get_font_from_size(atlas, font_size)

	// Sizes
	number_rect := font[.Zero]
	colon_rect := font[.Colon]


	clock_size := rl.Vector2{f32(number_rect.w) * 6 + f32(colon_rect.w) * 2, f32(number_rect.h)}

	offset := rl.Vector2 {
		lerp_f32(0, clock_size.x, alignement.x),
		lerp_f32(0, clock_size.y, alignement.y),
	}
	pen := pos - offset

	if formated_timer.is_negative {
		minus_rect := font[.Minus]
		draw_atlas_sprite(pen.x - f32(minus_rect.w), pen.y, atlas, font_size, .Minus, color)
	}

	draw_atlas_sprite(pen.x, pen.y, atlas, font_size, formated_timer.h1, color)
	pen.x += f32(number_rect.w)
	draw_atlas_sprite(pen.x, pen.y, atlas, font_size, formated_timer.h0, color)
	pen.x += f32(number_rect.w)

	draw_atlas_sprite(pen.x, pen.y, atlas, font_size, .Colon, color)
	pen.x += f32(colon_rect.w)

	draw_atlas_sprite(pen.x, pen.y, atlas, font_size, formated_timer.m1, color)
	pen.x += f32(number_rect.w)
	draw_atlas_sprite(pen.x, pen.y, atlas, font_size, formated_timer.m0, color)
	pen.x += f32(number_rect.w)

	draw_atlas_sprite(pen.x, pen.y, atlas, font_size, .Colon, color)
	pen.x += f32(colon_rect.w)

	draw_atlas_sprite(pen.x, pen.y, atlas, font_size, formated_timer.s1, color)
	pen.x += f32(number_rect.w)
	draw_atlas_sprite(pen.x, pen.y, atlas, font_size, formated_timer.s0, color)
	pen.x += f32(number_rect.w)

}

lerp_f32 :: proc "contextless" (a, b: f32, t: $E) -> (x: f32) {return a * (1 - t) + b * t}

rectangle_from_texture_rect :: proc(rect: Texture_Rect) -> rl.Rectangle {
	return {x = f32(rect.x), y = f32(rect.y), width = f32(rect.w), height = f32(rect.h)}
}

CHROME_BUTTON_WIDTH :: 48
CHROME_BUTTON_HEIGHT :: 32

chrome_button :: proc(
	pos: rl.Vector2,
	atlas: Atlas,
	key: Key,
	highlight_color: rl.Color,
	mouse: rl.Vector2,
) {
	button_rectangle := rl.Rectangle {
		x      = pos.x,
		y      = pos.y,
		width  = CHROME_BUTTON_WIDTH,
		height = CHROME_BUTTON_HEIGHT,
	}

	background :=
		highlight_color if rl.CheckCollisionPointRec(mouse, button_rectangle) else COL_TRANSPARENT

	rl.DrawRectanglePro(button_rectangle, {}, 0, background)

	icon_texture_rectangle, _ := get_atlas_sprite(atlas, .Header, .Close)
	icon_rectangle := rectangle_from_texture_rect(icon_texture_rectangle)
	icon_rectangle = center_rectangle(button_rectangle, icon_rectangle)

	draw_atlas_sprite(icon_rectangle.x, icon_rectangle.y, atlas, .Header, key, COL_TEXT_PRIMARY)
}
