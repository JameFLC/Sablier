package main

import "core:fmt"
import "core:math"
import "core:mem"
import "core:time"
import "core:time/timezone"

import rl "vendor:raylib"

import "core:math/ease"

MILLISECOND :: time.Millisecond
SECOND :: time.Second
MINUTE :: time.Minute
HOUR :: time.Hour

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

	current_key: Sprite_Key
	current_font: Font_Size

	state := make_app()
	base_duration := 5 * SECOND
	app_timer_set_duration(&state, base_duration)

	noise_texture := rl.LoadTexture("./res/AcrylicNoise.png")

	flux := ease.flux_init(f32, 16)

	was_running, toggled: bool

	edit_box_tween: f32
	reset_button_tween: f32
	countdown_progress_alpha_tween: f32
	countdown_progress_transform_tween: f32
	pause_progress_color_tween: f32
	over_background_tween: f32

	last_timer_mode := state.mode

	tick: int
	for !rl.WindowShouldClose() {

		if rl.IsWindowResized() {
			window_width = rl.GetScreenWidth()
			window_height = rl.GetScreenHeight()
		}

		center := rl.Vector2{f32(window_width) / 2, f32(window_height) / 2}

		last_timer_mode = state.mode
		app_update(&state)

		////////////////////////////////////////////////////////////////////////////////
		//// User inputs

		mouse := rl.GetMousePosition()
		shift := rl.IsKeyDown(.LEFT_SHIFT) || rl.IsKeyDown(.RIGHT_SHIFT)
		alt := rl.IsKeyDown(.LEFT_ALT) || rl.IsKeyDown(.RIGHT_ALT)
		ctrl := rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL)

		if rl.IsKeyPressed(.SPACE) {
			app_timer_toggle(&state)
		}

		// Maps the raylib keys to the app commands
		timer_key_map :: []struct {
			key:   rl.KeyboardKey,
			value: Number_Key,
		} {


			// Zero
			{.ZERO, .Zero},
			{.KP_0, .Zero},
			// One
			{.ONE, .One},
			{.KP_1, .One},
			// Two
			{.TWO, .Two},
			{.KP_2, .Two},
			// Three
			{.THREE, .Three},
			{.KP_3, .Three},
			// Four
			{.FOUR, .Four},
			{.KP_4, .Four},
			// Five
			{.FIVE, .Five},
			{.KP_5, .Five},
			// Six
			{.SIX, .Six},
			{.KP_6, .Six},
			// Seven
			{.SEVEN, .Seven},
			{.KP_7, .Seven},
			// Eight
			{.EIGHT, .Eight},
			{.KP_8, .Eight},
			// Nine
			{.NINE, .Nine},
			{.KP_9, .Nine},
		}
		for timer_key in timer_key_map {
			if rl.IsKeyPressed(timer_key.key) {
				app_input_number(&state, timer_key.value)
				break
			}
		}

		if rl.IsKeyPressed(.R) {
			app_reset(&state)
		}

		if rl.IsKeyPressed(.TAB) {
			app_set_focus(&state, .Previous if shift else .Next, true)
		}

		if rl.IsMouseButtonDown(.LEFT) {
			app_set_focus(&state, .Current, false)
		}

		// TODO: It would be nice to open a readme.md when pressing ctrl+h with informations:
		// - key_bindings
		// - customization guide

		// TODO: At some point it could be nice to have something like a settings.ini/json to do customization
		// - Accent color ??
		// - Key binding ??
		// - Animation settings ??

		////////////////////////////////////////////////////////////////////////////////
		//// Easing animation
		{
			// TODO: This is not technically the best because I think that the tweens are reset each frame
			// need to make an auto tweener that reset the tween only on value change, could be done with
			// a wrapper around flux or fully custom, don't know

			use_accent_color := state.timer.running
			_ = ease.flux_to(
				&flux,
				&pause_progress_color_tween,
				1 if use_accent_color else 0,
				.Circular_Out,
				200 * MILLISECOND,
			)

			apearing := state.mode == .Over
			_ = ease.flux_to(
				&flux,
				&over_background_tween,
				1 if apearing else 0,
				.Circular_Out if apearing else .Cubic_Out,
				(600 if apearing else 300) * MILLISECOND,
			)

			edit_mode := state.mode == .Edit

			_ = ease.flux_to(
				&flux,
				&reset_button_tween,
				1 if edit_mode else 0,
				.Circular_Out if edit_mode else .Cubic_Out,
				1200 * MILLISECOND if edit_mode else 600 * MILLISECOND,
			)

			_ = ease.flux_to(
				&flux,
				&edit_box_tween,
				0 if edit_mode else 1,
				.Circular_Out if edit_mode else .Circular_Out,
				300 * MILLISECOND if edit_mode else 300 * MILLISECOND,
			)

			timer_mode := state.mode != .Edit

			_ = ease.flux_to(
				&flux,
				&countdown_progress_alpha_tween,
				1 if timer_mode else 0,
				.Circular_Out if timer_mode else .Circular_Out,
				600 * MILLISECOND if timer_mode else 200 * MILLISECOND,
			)

			_ = ease.flux_to(
				&flux,
				&countdown_progress_transform_tween,
				1 if timer_mode else 0,
				.Circular_Out if timer_mode else .Circular_Out,
				1200 * MILLISECOND if timer_mode else 1200 * MILLISECOND,
			)
		}
		////////////////////////////////////////////////////////////////////////////////

		rl.BeginDrawing()
		{
			rl.ClearBackground(COL_BACKGROUND)

			// Finished countdown background rendering
			{
				noise_texture_offset := rl.Vector2 {
					f32((tick / 10 * 4152) % 6789),
					f32((tick / 10 * 4152) % 6789),
				}

				rl.DrawTextureRec(
					noise_texture,
					{
						0 + noise_texture_offset.x,
						0 + noise_texture_offset.y,
						f32(window_width),
						f32(window_height),
					},
					{},
					set_alpha({65, 65, 65, 55}, over_background_tween),
				)
				rl.DrawRectangleGradientV(
					0,
					0,
					window_width,
					window_height,
					{255, 216, 145, 0},
					set_alpha({255, 253, 218, 100}, over_background_tween),
				)
			}

			// Render Icons from atlas
			rl.BeginShaderMode(text_shader)
			{
				remaining := app_remaining_time(&state)
				// Timer
				{
					origin := center
					origin.y -= countdown_progress_transform_tween * 5
					{
						// Edit box background
						draw_rounded_rectangle(
							center,
							{0.5, 0.5},
							{160, 48},
							4,
							set_alpha(COL_EDIT_OUTLINE_1, reset_button_tween),
						)
						draw_rounded_rectangle(
							center,
							{0.5, 0.5},
							{158, 46},
							3,
							set_alpha(COL_EDIT_BACKGROUND, reset_button_tween),
						)
					}

					center_clock_size, _, _ := measure_clock_size(atlas, .Regular)
					{ 	// Progress bar
						alpha := countdown_progress_alpha_tween
						draw_rounded_rectangle(
							origin + {0, center_clock_size.y / 2 + 8},
							{0.5, 0.5},
							{center_clock_size.x, 2},
							2,
							set_alpha(COL_PROGRESS, alpha),
						)

						remaining_fraction := max(0, (f32(remaining) / f32(state.duration)))
						fill_color := lerp_color(
							COL_PROGRESS_INACTIVE,
							COL_ACCENT,
							pause_progress_color_tween,
						)
						if remaining_fraction > 0 {
							draw_rounded_rectangle(
								origin + {center_clock_size.x / 2, center_clock_size.y / 2 + 8},
								{1, 0.5},
								{center_clock_size.x * remaining_fraction, 3},
								2,
								set_alpha(fill_color, alpha),
							)
						}
					}
					// Edit mode selection
					draw_clock_selection(origin, {0.5, 0.5}, atlas, .Regular, state.focused)

					// Timer clock
					draw_clock(
						origin,
						{0.5, 0.5},
						atlas,
						.Regular,
						formated_from_duration(remaining),
						COL_TEXT_PRIMARY,
					)
				}

				// Top Clock
				draw_clock(
					{center.x, 8},
					{0.5, 0},
					atlas,
					.Header,
					formated_from_duration(state.duration),
					COL_TEXT_PRIMARY,
				)

				// End Time Clock
				draw_clock(
					{center.x, 28},
					{0.5, 0},
					atlas,
					.Secondary,
					formated_from_time(state.end_time),
					COL_TEXT_SECONDARY,
				)
			}

			bottom_buttons_horizontal_offset: f32 = -22
			bottom_buttons_horizontal_offset = lerp_f32(-22, 0, reset_button_tween)

			circle_center := rl.Vector2{center.x, f32(window_height) - 16 - 14}
			circle_center_left := circle_center
			circle_center_left.x += bottom_buttons_horizontal_offset

			circle_center_right := circle_center_left
			circle_center_right.x += 44
			// Pause button
			{
				signal := circle_button(state, .Play, circle_center_left, 14, mouse)
				background := color_from_signal(
					signal,
					COL_ACCENT,
					COL_ACCENT_HOVER,
					COL_ACCENT_CLICK,
				)
				rl.DrawCircleV(circle_center_left, 14, background)
				if state.timer.running {
					draw_atlas_sprite_v(
						circle_center_left,
						{0.5, 0.5},
						atlas,
						.Header,
						.Pause,
						COL_BACKGROUND,
					)
				} else {
					draw_atlas_sprite_v(
						circle_center_left,
						{0.45, 0.5},
						atlas,
						.Header,
						.Play,
						COL_BACKGROUND,
					)
				}

				if state.focused == .Play && state.focus_visible {
					rl.DrawRing(circle_center_left, 14, 16, 0, 360, 24, COL_BACKGROUND)
					rl.DrawRing(circle_center_left, 15.5, 17, 0, 360, 24, COL_TEXT_PRIMARY)
				}

				if signal == .Click {
					app_timer_toggle(&state)
				}
			}

			// Reset button
			{
				signal := circle_button(state, .Reset, circle_center_right, 14, mouse)

				if state.mode == .Edit do signal = .None // Disable the reset button before the start of the countdown

				outline := color_from_signal(
					signal,
					COL_BTN_OUTLINE,
					COL_BTN_OUTLINE_HOVER,
					COL_BTN_OUTLINE_CLICK,
				)
				outline = set_alpha(outline, 1 - reset_button_tween)
				background := color_from_signal(
					signal,
					COL_BTN_FILL,
					COL_BTN_FILL_HOVER,
					COL_BTN_FILL_CLICK,
				)
				background = set_alpha(background, 1 - reset_button_tween)
				icon := color_from_signal(
					signal,
					COL_BTN_ICON,
					COL_BTN_ICON_HOVER,
					COL_BTN_ICON_CLICK,
				)
				icon = set_alpha(icon, 1 - reset_button_tween)

				rl.DrawCircleV(circle_center_right, 15, outline)
				rl.DrawCircleV(circle_center_right, 14, background)
				draw_atlas_sprite_v(circle_center_right, {0.5, 0.5}, atlas, .Header, .Reset, icon)

				if state.focused == .Reset && state.focus_visible {
					rl.DrawRing(circle_center_right, 14, 16, 0, 360, 24, COL_BACKGROUND)
					rl.DrawRing(circle_center_right, 15.5, 17, 0, 360, 24, COL_TEXT_PRIMARY)
				}

				if signal == .Click {
					app_timer_pause(&state)
					app_reset(&state)
				}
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

			rl.EndShaderMode()
		}
		rl.EndDrawing()

		tick += 1

		toggled = was_running != state.timer.running
		was_running = state.timer.running
		ease.flux_update(&flux, f64(rl.GetFrameTime()))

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
	key: Sprite_Key,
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
	key: Sprite_Key,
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


measure_clock_size :: proc(
	atlas: Atlas,
	font_size: Font_Size,
) -> (
	clock_size: rl.Vector2,
	individual_number_rect, individual_colon_rect: Texture_Rect,
) {
	font := get_font_from_size(atlas, font_size)

	individual_number_rect = font[.Zero]
	individual_colon_rect = font[.Colon]
	clock_size = rl.Vector2 {
		f32(individual_number_rect.w) * 6 + f32(individual_colon_rect.w) * 2,
		f32(individual_number_rect.h),
	}
	return
}

draw_clock_selection :: proc(
	pos, alignement: rl.Vector2,
	atlas: Atlas,
	font_size: Font_Size,
	focused: Focus_ID,
) {
	clock_size, number_rect, colon_rect := measure_clock_size(atlas, font_size)

	num_offset := f32(number_rect.w)
	colon_offset := f32(colon_rect.w)

	offset := rl.Vector2 {
		lerp_f32(0, clock_size.x, alignement.x),
		lerp_f32(0, clock_size.y, alignement.y),
	}

	pen := pos - offset

	switch focused {
	case .Play:
		fallthrough
	case .Reset:
		return
	case .Edit_H1:
		pen.x += 0
	case .Edit_H0:
		pen.x += num_offset
	case .Edit_M1:
		pen.x += num_offset * 2 + colon_offset
	case .Edit_M0:
		pen.x += num_offset * 3 + colon_offset
	case .Edit_S1:
		pen.x += num_offset * 4 + colon_offset * 2
	case .Edit_S0:
		pen.x += num_offset * 5 + colon_offset * 2
	}

	draw_rounded_rectangle(
		pen + {-1, -1},
		{},
		{f32(number_rect.w) + 2, f32(number_rect.h) + 2},
		4,
		set_alpha(COL_ACCENT, 0.3),
	)
}

draw_clock :: proc(
	pos, alignement: rl.Vector2,
	atlas: Atlas,
	font_size: Font_Size,
	formated_timer: Formated_Timer,
	color: rl.Color,
) {
	font := get_font_from_size(atlas, font_size)

	clock_size, number_rect, colon_rect := measure_clock_size(atlas, font_size)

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


rectangle_from_texture_rect :: proc(rect: Texture_Rect) -> rl.Rectangle {
	return {x = f32(rect.x), y = f32(rect.y), width = f32(rect.w), height = f32(rect.h)}
}

CHROME_BUTTON_WIDTH :: 48
CHROME_BUTTON_HEIGHT :: 32

chrome_button :: proc(
	pos: rl.Vector2,
	atlas: Atlas,
	key: Sprite_Key,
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

draw_rounded_rectangle :: proc(
	pos, alignement, size: rl.Vector2,
	corner_radius: f32,
	color: rl.Color,
) {
	if size.x == 0 || size.y == 0 do return

	pos := pos - (size * alignement)
	rect := rl.Rectangle {
		x      = pos.x,
		y      = pos.y,
		width  = size.x,
		height = size.y,
	}
	roundness := min(1, 2 * max(corner_radius / size.x, corner_radius / size.y))
	rl.DrawRectangleRounded(rect, roundness, 24, color)
}

formated_from_time :: proc(t: time.Time) -> (result: Formated_Timer) {
	date_time, ok := time.time_to_datetime(t)
	reg, r_ok := timezone.region_load("local") // needs freeing, only really needs to be done once
	defer timezone.region_destroy(reg)
	date_time, ok = timezone.datetime_to_tz(date_time, reg)
	assert(ok && r_ok, "There is a time issue")

	timer :=
		time.Duration(date_time.hour) * HOUR +
		time.Duration(date_time.minute) * MINUTE +
		time.Duration(date_time.second) * SECOND
	result = formated_from_duration(timer)
	return
}

Signal :: enum {
	None,
	Hovered,
	Click,
	Down,
}

circle_button :: proc(
	state: App_State,
	id: Focus_ID,
	pos: rl.Vector2,
	radius: f32,
	mouse: rl.Vector2,
) -> Signal {
	offset := mouse - pos
	distance := math.sqrt(offset.x * offset.x + offset.y * offset.y)
	if distance < radius {
		if rl.IsMouseButtonDown(.LEFT) {
			if rl.IsMouseButtonPressed(.LEFT) {
				return .Click
			}
			return .Down
		}
		return .Hovered
	}

	if id == state.focused {
		if rl.IsKeyPressed(.ENTER) || rl.IsKeyPressed(.KP_ENTER) {
			return .Click
		}
	}

	return .None
}

color_from_signal :: proc(signal: Signal, none, hovered, clicked: rl.Color) -> rl.Color {
	switch signal {
	case .None:
		return none
	case .Hovered:
		return hovered
	case .Click:
		fallthrough
	case .Down:
		return clicked
	}
	return none
}

lerp_f32 :: proc "contextless" (a, b: f32, t: $E) -> (x: f32) {return a * (1 - t) + b * t}

lerp_color :: proc "contextless" (a, b: rl.Color, t: $E) -> (x: rl.Color) {
	x.r = cast(u8)(f32(a.r) * (1 - t) + f32(b.r) * t)
	x.g = cast(u8)(f32(a.g) * (1 - t) + f32(b.g) * t)
	x.b = cast(u8)(f32(a.b) * (1 - t) + f32(b.b) * t)
	x.a = cast(u8)(f32(a.a) * (1 - t) + f32(b.a) * t)
	return
}


set_alpha_u8 :: proc(color: rl.Color, a: u8) -> rl.Color {
	color := color
	color.a = u8((f32(a) * f32(color.a) / 255) * 255)
	return color
}

set_alpha_f32 :: proc(color: rl.Color, a: f32) -> rl.Color {
	color := color
	color.a = u8((a * f32(color.a) / 255) * 255)
	return color
}

set_alpha :: proc {
	set_alpha_u8,
	set_alpha_f32,
}
