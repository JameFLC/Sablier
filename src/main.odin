package main

import "base:runtime"
import "core:fmt"
import "core:image"
import "core:image/png"
import "core:math"
import "core:mem"
import win32 "core:sys/windows"
import d3d "vendor:directx/d3d11"
import "win"

g_atlas_texture: win.Texture_2D
g_grain_texture: ^win.Texture_2D
g_atlas_shader: ^d3d.IPixelShader
g_premult_shader: ^d3d.IPixelShader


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
	fmt.println("Starting ------------------------------")
	state := make_app()
	state.window_size = {300, 200}

	instance := win32.HINSTANCE(win32.GetModuleHandleW(nil))
	window, window_creation_success := win.window_make(
		instance,
		"My good looking window",
		i32(state.window_size.x),
		i32(state.window_size.y + 32),
		{.NoResize},
	)
	assert(window_creation_success)
	win32.ShowWindow(window.hwnd, win32.SW_SHOW)

	{
		width, height := win.client_size(window.hwnd)
		state.window_size = {f32(width), f32(height)}
	}

	fmt.println("Window shown --------------------------")

	{
		atlas_image, atlas_error := png.load_from_bytes(
			#load("../res/atlas.png"),
			{.alpha_add_if_missing},
		)
		defer image.destroy(atlas_image)
		assert(atlas_error == nil, "Failed to load atlas.png")
		load_ok: bool
		g_atlas_texture, load_ok = win.upload_image_to_gpu(window.renderer, atlas_image)
		assert(load_ok)
		// g_atlas_texture = &atlas_texture
		shader_loaded: win32.HRESULT
		g_atlas_shader, shader_loaded = win.compile_pixel_shader(
			window.renderer.device,
			#load("../res/shaders/sprite.hlsl"),
			"ps_mask_to_alpha_main",
		)
		assert(win.SUCCEEDED(shader_loaded))
	}

	{
		grain_image, grain_error := png.load_from_bytes(
			#load("../res/grain.png"),
			{.alpha_add_if_missing},
		)
		defer image.destroy(grain_image)
		assert(grain_error == nil, "Failed to load grain.png")
		grain_texture, g_t_ok := win.upload_image_to_gpu(window.renderer, grain_image)
		assert(g_t_ok)
		g_grain_texture = &grain_texture
	}

	{
		shader_loaded: win32.HRESULT
		g_premult_shader, shader_loaded = win.compile_pixel_shader(
			window.renderer.device,
			#load("../res/shaders/sprite.hlsl"),
			"ps_premult_main",
		)
	}

	shouldQuit := false
	outer: for !shouldQuit {
		msg: win32.MSG
		for win32.PeekMessageW(&msg, nil, 0, 0, win32.PM_REMOVE) {
			switch msg.message {
			case win32.WM_QUIT:
				shouldQuit = true
				break outer
			}
			win32.TranslateMessage(&msg)
			win32.DispatchMessageW(&msg)
		}

		win.set_key(&window.keyboard[.Shift], win.is_key_down(win32.VK_SHIFT))
		win.set_key(&window.keyboard[.Ctrl], win.is_key_down(win32.VK_CONTROL))
		win.set_key(&window.keyboard[.Tab], win.is_key_down(win32.VK_TAB))
		win.set_key(&window.keyboard[.Left], win.is_key_down(win32.VK_LEFT))
		win.set_key(&window.keyboard[.Right], win.is_key_down(win32.VK_RIGHT))
		win.set_key(&window.keyboard[.Enter], win.is_key_down(win32.VK_RETURN))
		win.set_key(&window.keyboard[.Space], win.is_key_down(win32.VK_SPACE))
		win.set_key(&window.keyboard[.R], win.is_key_down(win32.VK_R))

		is_zero_down := win.is_key_down(win32.VK_0) || win.is_key_down(win32.VK_NUMPAD0)
		win.set_key(&window.keyboard[.Zero], is_zero_down)
		is_one_down := win.is_key_down(win32.VK_1) || win.is_key_down(win32.VK_NUMPAD1)
		win.set_key(&window.keyboard[.One], is_one_down)
		is_two_down := win.is_key_down(win32.VK_2) || win.is_key_down(win32.VK_NUMPAD2)
		win.set_key(&window.keyboard[.Two], is_two_down)
		is_three_down := win.is_key_down(win32.VK_3) || win.is_key_down(win32.VK_NUMPAD3)
		win.set_key(&window.keyboard[.Three], is_three_down)
		is_four_down := win.is_key_down(win32.VK_4) || win.is_key_down(win32.VK_NUMPAD4)
		win.set_key(&window.keyboard[.Four], is_four_down)
		is_five_down := win.is_key_down(win32.VK_5) || win.is_key_down(win32.VK_NUMPAD5)
		win.set_key(&window.keyboard[.Five], is_five_down)
		is_six_down := win.is_key_down(win32.VK_6) || win.is_key_down(win32.VK_NUMPAD6)
		win.set_key(&window.keyboard[.Six], is_six_down)
		is_seven_down := win.is_key_down(win32.VK_7) || win.is_key_down(win32.VK_NUMPAD7)
		win.set_key(&window.keyboard[.Seven], is_seven_down)
		is_eight_down := win.is_key_down(win32.VK_8) || win.is_key_down(win32.VK_NUMPAD8)
		win.set_key(&window.keyboard[.Eight], is_eight_down)
		is_nine_down := win.is_key_down(win32.VK_9) || win.is_key_down(win32.VK_NUMPAD9)
		win.set_key(&window.keyboard[.Nine], is_nine_down)

		window.mouse.pos = win.mouse_position(window^)
		win.set_key(&window.mouse.button_left, win.is_key_down(win32.VK_LBUTTON))
		win.set_key(&window.mouse.button_right, win.is_key_down(win32.VK_RBUTTON))

		update(&state, window.renderer, window.mouse, window.keyboard)

		window_end_frame(window)
	}

	fmt.println("End of program-------------------------")
	free_all(context.temp_allocator)
}

window_end_frame :: proc(window: ^win.Window) {
}

update :: proc(
	state: ^App_State,
	renderer: ^win.Renderer,
	mouse: win.Mouse,
	keyboard: win.Keyboard,
) {
	////////////////////////////////////////////////////////////////////////////////
	//// User inputs
	mouse_pos := mouse.pos
	shift := .Down in keyboard[.Shift]
	ctrl := .Down in keyboard[.Ctrl]
	state.window_size = Vec2(renderer.size)

	if .Click in keyboard[.Space] do app_timer_toggle(state)
	if .Click in keyboard[.Enter] {
		if app_user_focusing_edit_box(state) {
			app_timer_play(state)
		}
	}
	if .Click in keyboard[.R] do app_reset(state)
	if .Click in keyboard[.Tab] do app_set_focus(state, .Previous if shift else .Next, true)
	if .Click in keyboard[.Right] do app_set_focus(state, .Next, true)
	if .Click in keyboard[.Left] do app_set_focus(state, .Previous, true)
	if mouse.button_left == {.Click} do app_set_focus(state, .Current, false)

	number_key_from_keyboard :: proc(command: win.Keyboard_Command) -> (Number_Key, bool) {
		if command < .Zero || command > .Nine {
			return nil, false
		}
		return Number_Key(command - .Zero), true
	}

	for command, type in keyboard {
		if .Click in command {
			if number_key, ok := number_key_from_keyboard(type); ok {
				app_input_number(state, number_key)
			}
		}
	}

	// TODO: It would be nice to open a readme.md when pressing ctrl+h with informations:
	// - key_bindings
	// - customization guide

	// TODO: At some point it could be nice to have something like a settings.ini/json to do customization
	// - Accent color ??
	// - Key binding ??
	// - Animation settings ??

	app_update(state, mouse, keyboard)

	rgba_from_color :: proc(color: Color) -> win.RGBA {
		return {f32(color.r) / 255, f32(color.g) / 255, f32(color.b) / 255, f32(color.a) / 255}
	}

	renderer.ctx->ClearRenderTargetView(renderer.dcomp_rtv, &{})
	renderer.ctx->ClearRenderTargetView(renderer.render_target.msaa_rtv, &{})

	renderer.ctx->OMSetRenderTargets(1, &renderer.render_target.msaa_rtv, nil)
	renderer.ctx->ClearRenderTargetView(renderer.render_target.msaa_rtv, &{})

	for draw_command in state.draw_commands {
		switch c in draw_command {
		case Circle_Command:
			if c.radius <= 0 do break
			// rl.DrawCircleV(c.pos, c.radius, rl.Color(c.color))
			offset := c.radius
			win.draw_rectangle(renderer, c.pos, c.radius, rgba_from_color({255, 0, 0, 100}))
		case Ring_Command:
			if c.radius <= 0 || c.thickness <= 0 do break
			// rl.DrawRing(c.pos, c.radius - c.thickness, c.radius, 0, 360, 24, rl.Color(c.color))
			// win.draw_simple_rectangle()
			offset := c.radius
			win.draw_rectangle(renderer, c.pos, c.radius, rgba_from_color({0, 0, 255, 100}))
		case Rectangle_Command:
			{
				// draw_rounded_rectangle(c.pos, {}, c.size, c.corner, c.color)
				win.draw_rectangle(renderer, c.pos, c.size, rgba_from_color(c.color))
			}
		case Rectangle_Ring_Command:
			{
				// draw_rounded_rectangle_ring(c.pos, {}, c.size, c.corner, c.thickness, c.color)
				win.draw_rectangle(renderer, c.pos, c.size, rgba_from_color(c.color))
			}
		case Sprite_Command:
			{
				texture_size := Vec2{f32(g_grain_texture.width), f32(g_grain_texture.height)}
				uv_begin := c.tex_pos / texture_size
				uv_end := (c.tex_pos + c.tex_size) / texture_size

				win.draw_texture(
					renderer,
					c.pos,
					c.size,
					g_grain_texture,
					uv_begin,
					uv_end,
					rgba_from_color(c.color),
				)
			}
		case Horizontal_Gradient_Command:
			{
				win.draw_gradient(
					renderer,
					c.pos,
					c.size,
					rgba_from_color(c.top_color),
					rgba_from_color(c.bottom_color),
				)
			}
		case Atlas_Command:
			{
				rect := atlas_sprite(c.font_size, c.key)

				texture_size := Vec2{f32(g_atlas_texture.width), f32(g_atlas_texture.height)}
				uv_begin := Vec2{f32(rect.x), f32(rect.y)} / texture_size
				uv_end := Vec2{f32(rect.w + rect.x), f32(rect.h + rect.y)} / texture_size

				win.draw_texture(
					renderer,
					c.pos,
					{f32(rect.w), f32(rect.h)},
					&g_atlas_texture,
					uv_begin,
					uv_end,
					rgba_from_color(c.color),
					g_atlas_shader,
				)
			}
		}
	}

	debug_mouse(renderer, mouse)

	// win.activate_render_target_view(renderer.ctx, renderer.dcomp_rtv)
	// renderer.ctx->OMSetRenderTargets(1, &renderer.dcomp_rtv, nil)
	// renderer.ctx->ClearRenderTargetView(renderer.dcomp_rtv, &{})
	renderer.ctx->OMSetRenderTargets(1, &renderer.dcomp_rtv, nil)
	renderer.ctx->ClearRenderTargetView(renderer.dcomp_rtv, &{})

	win.resolve_render_target(renderer.ctx, &renderer.render_target)

	composite_texture := win.Texture_2D {
		texture              = renderer.render_target.msaa_tex,
		shader_resource_view = renderer.render_target.msaa_srv,
		width                = renderer.render_target.size.x,
		height               = renderer.render_target.size.y,
	}

	win.draw_texture(
		renderer,
		0,
		Vec2(renderer.render_target.size),
		&composite_texture,
		0,
		1,
		{1, 1, 1, 1},
		g_premult_shader,
	)

	base_size := renderer.size

	msaa_tex_desk: d3d.TEXTURE2D_DESC
	renderer.render_target.msaa_tex->GetDesc(&msaa_tex_desk)

	renderer.swap_chain->Present(0, {})
}

debug_mouse :: proc(renderer: ^win.Renderer, mouse: win.Mouse) {
	SIZE :: Vec2{2, 6}
	RIGHT_OFFSET :: Vec2{6, -2}
	LEFT_OFFSET :: Vec2{-8, -2}

	UP :: win.RGBA{1, 0, 0, 1}
	DOWN :: win.RGBA{1, 1, 1, 1}

	win.draw_rectangle(
		renderer,
		Vec2(mouse.pos) + LEFT_OFFSET,
		SIZE,
		DOWN if .Down in mouse.button_left else UP
	)
	win.draw_rectangle(
		renderer,
		Vec2(mouse.pos) + RIGHT_OFFSET,
		SIZE,
		DOWN if .Down in mouse.button_right else UP
	)
}
