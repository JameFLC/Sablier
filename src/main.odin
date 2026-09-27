package main

import "core:fmt"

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

	icon := rl.LoadImage("res/Sablier.png")
	rl.SetWindowIcon(icon)
	rl.UnloadImage(icon)

	// Shader that treats gray image as white with alpha/coverage
	text_shader := rl.LoadShader("res/shaders/base.vs", "res/shaders/maskToAlpha.fs")

	atlas := make_atlas()
	state := make_app(atlas.metadata)

	// app_timer_set_duration(&state, 10 * SECOND)
	noise_texture := rl.LoadTexture("./res/AcrylicNoise.png")

	// Maps the raylib keys to the app commands
	timer_key_map :: []struct {
		key:   rl.KeyboardKey,
		value: Number_Key,
	} {
		{.ZERO, .Zero}, // Zero
		{.KP_0, .Zero},
		{.ONE, .One}, // One
		{.KP_1, .One},
		{.TWO, .Two}, // Two
		{.KP_2, .Two},
		{.THREE, .Three}, // Three
		{.KP_3, .Three},
		{.FOUR, .Four}, // Four
		{.KP_4, .Four},
		{.FIVE, .Five}, // Five
		{.KP_5, .Five},
		{.SIX, .Six}, // Six
		{.KP_6, .Six},
		{.SEVEN, .Seven}, // Seven
		{.KP_7, .Seven},
		{.EIGHT, .Eight}, // Eight
		{.KP_8, .Eight},
		{.NINE, .Nine}, // Nine
		{.KP_9, .Nine},
	}


	tick: int
	for !rl.WindowShouldClose() {

		if rl.IsWindowResized() {
			window_width = rl.GetScreenWidth()
			window_height = rl.GetScreenHeight()
		}

		state.window_size = Vec2{f32(window_width), f32(window_height)}
		center := state.window_size / 2


		////////////////////////////////////////////////////////////////////////////////
		//// User inputs

		mouse_pos := rl.GetMousePosition()
		shift := rl.IsKeyDown(.LEFT_SHIFT) || rl.IsKeyDown(.RIGHT_SHIFT)
		alt := rl.IsKeyDown(.LEFT_ALT) || rl.IsKeyDown(.RIGHT_ALT)
		ctrl := rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL)

		if rl.IsKeyPressed(.SPACE) do app_timer_toggle(&state)

		for timer_key in timer_key_map {
			if rl.IsKeyPressed(timer_key.key) {
				app_input_number(&state, timer_key.value)
				break
			}
		}

		if rl.IsKeyPressed(.ENTER) || rl.IsKeyPressed(.KP_ENTER) {
			if app_user_focusing_edit_box(&state) {
				app_timer_play(&state)
			}
		}

		if rl.IsKeyPressed(.R) do app_reset(&state)
		if is_key_ressed_repeat(.TAB) do app_set_focus(&state, .Previous if shift else .Next, true)
		if is_key_ressed_repeat(.RIGHT) do app_set_focus(&state, .Next, true)
		if is_key_ressed_repeat(.LEFT) do app_set_focus(&state, .Previous, true)
		if rl.IsMouseButtonDown(.LEFT) do app_set_focus(&state, .Current, false)

		// TODO: It would be nice to open a readme.md when pressing ctrl+h with informations:
		// - key_bindings
		// - customization guide

		// TODO: At some point it could be nice to have something like a settings.ini/json to do customization
		// - Accent color ??
		// - Key binding ??
		// - Animation settings ??

		mouse_state := Mouse_State {
			pos = mouse_pos,
		}
		if rl.IsMouseButtonDown(.LEFT) do mouse_state.button_left += {.Down}
		if rl.IsMouseButtonPressed(.LEFT) do mouse_state.button_left += {.Click}

		keyboard_state: Keyboard_Commands
		if rl.IsKeyPressed(.ENTER) || rl.IsKeyPressed(.KP_ENTER) do keyboard_state += {.Enter}

		// App update

		app_update(&state, mouse_state, keyboard_state)

		// Rendering

		rl.BeginDrawing()
		{
			for draw_command in state.draw_commands {
				switch c in draw_command {
				case Circle_Command:
					if c.radius <= 0 do break
					rl.DrawCircleV(c.pos, c.radius, rl.Color(c.color))
				case Ring_Command:
					if c.radius <= 0 || c.thickness <= 0 do break
					rl.DrawRing(
						c.pos,
						c.radius - c.thickness,
						c.radius,
						0,
						360,
						24,
						rl.Color(c.color),
					)
				case Rectangle_Command:
					draw_rounded_rectangle(c.pos, {}, c.size, c.corner, c.color)
				case Rectangle_Ring_Command:
					draw_rounded_rectangle_ring(c.pos, {}, c.size, c.corner, c.thickness, c.color)
				case Sprite_Command:
					rl.DrawTexturePro(
						noise_texture,
						rl.Rectangle{c.tex_pos.x, c.tex_pos.y, c.tex_size.x, c.tex_size.y},
						rl.Rectangle{c.pos.x, c.pos.y, c.size.x, c.size.y},
						{},
						0,
						rl.Color(c.color),
					)
				case Horizontal_Gradient_Command:
					draw_rectangle_gradient_vertical(
						c.pos,
						{},
						c.size,
						c.top_color,
						c.bottom_color,
					)
				case Atlas_Command:
					rl.BeginShaderMode(text_shader)
					draw_atlas_sprite_v(c.pos, c.align, atlas, c.font_size, c.key, c.color)
					rl.EndShaderMode()
				case Clear_Command:
					clear_background(c.color)
				}
			}
		}

		rl.EndDrawing()

		tick += 1

		free_all(context.temp_allocator)
	}
}

draw_outline_rect :: proc(x, y, width, height: i32, color: Color) {
	rl.DrawRectangle(x, y, width, 1, rl.Color(color)) //              Top
	rl.DrawRectangle(x, y + height - 1, width, 1, rl.Color(color)) // Bottom
	rl.DrawRectangle(x, y + 1, 1, height - 2, rl.Color(color)) //     Left
	rl.DrawRectangle(x + width - 1, y + 1, 1, height - 2, rl.Color(color)) //     Right
}

draw_atlas_sprite :: proc(
	pos: Vec2,
	atlas: Atlas,
	font_size: Font_Size,
	key: Sprite_Key,
	color: Color,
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
		rl.Rectangle{pos.x, pos.y, f32(rect.w), f32(rect.h)},
		{0, 0},
		0,
		rl.Color(color),
	)
	return true
}

draw_atlas_sprite_v :: proc(
	pos, alignement: Vec2,
	atlas: Atlas,
	font_size: Font_Size,
	key: Sprite_Key,
	color: Color,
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

	offset := Vec2{lerp_f32(0, f32(rect.w), alignement.x), lerp_f32(0, f32(rect.h), alignement.y)}

	rl.DrawTexturePro(
		atlas.texture,
		rl.Rectangle{f32(rect.x), f32(rect.y), f32(rect.w), f32(rect.h)},
		rl.Rectangle{pos.x - offset.x, pos.y - offset.y, f32(rect.w), f32(rect.h)},
		{0, 0},
		0,
		rl.Color(color),
	)
	return true
}

draw_clock :: proc(
	pos, alignement: Vec2,
	atlas: Atlas,
	font_size: Font_Size,
	formated_timer: Formated_Timer,
	color: Color,
) {
	font := get_font_from_size(atlas, font_size)

	clock_size, number_rect, colon_rect := measure_clock_size(atlas, font_size)

	offset := Vec2 {
		lerp_f32(0, clock_size.x, alignement.x),
		lerp_f32(0, clock_size.y, alignement.y),
	}
	pen := pos - offset

	if formated_timer.is_negative {
		minus_rect := font[.Minus]
		offset := Vec2{f32(font[.Minus].w), 0}
		draw_atlas_sprite(pen.x - offset, atlas, font_size, .Minus, color)
	}

	draw_atlas_sprite(pen, atlas, font_size, formated_timer.h1, color)
	pen.x += f32(number_rect.w)
	draw_atlas_sprite(pen, atlas, font_size, formated_timer.h0, color)
	pen.x += f32(number_rect.w)

	draw_atlas_sprite(pen, atlas, font_size, .Colon, color)
	pen.x += f32(colon_rect.w)

	draw_atlas_sprite(pen, atlas, font_size, formated_timer.m1, color)
	pen.x += f32(number_rect.w)
	draw_atlas_sprite(pen, atlas, font_size, formated_timer.m0, color)
	pen.x += f32(number_rect.w)

	draw_atlas_sprite(pen, atlas, font_size, .Colon, color)
	pen.x += f32(colon_rect.w)

	draw_atlas_sprite(pen, atlas, font_size, formated_timer.s1, color)
	pen.x += f32(number_rect.w)
	draw_atlas_sprite(pen, atlas, font_size, formated_timer.s0, color)
	pen.x += f32(number_rect.w)

}

rectangle_from_texture_rect :: proc(rect: Texture_Rect) -> rl.Rectangle {
	return {x = f32(rect.x), y = f32(rect.y), width = f32(rect.w), height = f32(rect.h)}
}


clear_background :: proc(color: Color) {
	rl.ClearBackground(rl.Color(COL_BACKGROUND))
}

draw_rounded_rectangle :: proc(pos, alignement, size: Vec2, corner_radius: f32, color: Color) {
	if size.x == 0 || size.y == 0 do return

	pos := pos - (size * alignement)
	rect := rl.Rectangle {
		x      = pos.x,
		y      = pos.y,
		width  = size.x,
		height = size.y,
	}
	roundness := min(1, 2 * max(corner_radius / size.x, corner_radius / size.y))
	rl.DrawRectangleRounded(rect, roundness, 24, rl.Color(color))
}

draw_rounded_rectangle_ring :: proc(
	pos, alignement, size: Vec2,
	corner_radius: f32,
	thickness: f32,
	color: Color,
) {
	if size.x == 0 || size.y == 0 do return

	pos := pos - (size * alignement)
	rect := rl.Rectangle {
		x      = pos.x + thickness,
		y      = pos.y + thickness,
		width  = size.x - thickness * 2,
		height = size.y - thickness * 2,
	}
	roundness := min(1, 2 * max(corner_radius / size.x, corner_radius / size.y))
	rl.DrawRectangleRoundedLinesEx(rect, roundness, 24, thickness, rl.Color(color))
}

draw_rectangle_gradient_vertical :: proc(pos, alignement, size: Vec2, top, bottom: Color) {
	pos := pos - (size * alignement)

	rl.DrawRectangleGradientV(
		i32(pos.x),
		i32(pos.y),
		i32(size.x),
		i32(size.y),
		rl.Color(top),
		rl.Color(bottom),
	)
}

is_key_ressed_repeat :: proc(key: rl.KeyboardKey) -> bool {
	return rl.IsKeyPressed(key) || rl.IsKeyPressedRepeat(key)
}
