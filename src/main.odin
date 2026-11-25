package main

import "core:math/ease"
import "core:sync"
import "core:thread"
import "base:runtime"
import "core:fmt"
import "core:image"
import "core:image/png"
import "core:mem"
import win32 "core:sys/windows"
import d3d "vendor:directx/d3d11"
import ma "vendor:miniaudio"

import "tween"
import "win"

TRACY_ENABLE :: #config(TRACY_ENABLE, false)
import "tracy"

g_atlas_texture: win.Texture_2D
g_grain_texture: ^win.Texture_2D
g_atlas_shader: ^d3d.IPixelShader

g_settings : Settings
g_presets : Presets

// Used for the first GUI 
g_gui_fade_tween: tween.Tween 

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

	tracy.SetThreadName("main");
	// Profile heap allocations with Tracy for this context.
	context.allocator = tracy.MakeProfiledAllocator(
		self              = &tracy.ProfiledAllocatorData{},
		callstack_size    = 5,
		backing_allocator = context.allocator,
	)

	g_settings, _ = load_settings()
	save_settings(g_settings)
	g_presets, _ = load_presets()
	save_presets(g_presets)

	fmt.println("Starting ------------------------------")
	state := make_app()
	state.window_size = {300, 200}

	free_all(context.temp_allocator)

	instance := win32.HINSTANCE(win32.GetModuleHandleW(nil))
	window, window_creation_success := win.window_make(
		instance,
		"My good looking window",
		i32(state.window_size.x),
		i32(state.window_size.y + 32),
		{.NoResize},
		.Normal,
		g_settings.theme,
		g_settings.backdrop,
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
	
	ma_engine: ma.engine
	ma_result := ma.engine_init(nil, &ma_engine)
	assert(ma_result == .SUCCESS)
	sand_sound := #load("../res/Sand_Sound.wav")
	ma_result = ma.resource_manager_register_encoded_data(ma.engine_get_resource_manager(&ma_engine), "sand_sound", raw_data(sand_sound), len(sand_sound))
	assert(ma_result == .SUCCESS)

	should_quit := false

	Thread_Data :: struct {
		window : ^win.Window,
		state : ^App_State,
		ma_engine : ^ma.engine,
		should_quit : ^bool,
		mutex : sync.Mutex
	}
	thread_data := Thread_Data {
		window = window,
		state = &state,
		ma_engine = &ma_engine,
		should_quit = &should_quit,
	}

	t := thread.create(update_loop)
	assert(t != nil)
	t.data = &thread_data

	thread.start(t)

	update_loop :: proc(t: ^thread.Thread) {
		tracy.SetThreadName("App");
		tracy.ZoneN("App Loop")
		
		thread_data := transmute(^Thread_Data)(t.data)
		window := thread_data.window
		state := thread_data.state
		ma_engine := thread_data.ma_engine
		should_quit := thread_data.should_quit
		mutex := &thread_data.mutex
		for {
			defer free_all(context.temp_allocator)
			defer tracy.FrameMark();
			sync.mutex_lock(mutex)
			quit_now := should_quit^
			sync.mutex_unlock(mutex)

			if quit_now == true{
				break
			}

			hwnd := window.hwnd

			win.set_key(&window.keyboard[.Shift], win.is_key_down(hwnd, win32.VK_SHIFT))
			win.set_key(&window.keyboard[.Ctrl],  win.is_key_down(hwnd, win32.VK_CONTROL))
			win.set_key(&window.keyboard[.Tab],   win.is_key_down(hwnd, win32.VK_TAB))
			win.set_key(&window.keyboard[.Left],  win.is_key_down(hwnd, win32.VK_LEFT))
			win.set_key(&window.keyboard[.Right], win.is_key_down(hwnd, win32.VK_RIGHT))
			win.set_key(&window.keyboard[.Up],    win.is_key_down(hwnd, win32.VK_UP))
			win.set_key(&window.keyboard[.Down],  win.is_key_down(hwnd, win32.VK_DOWN))
			win.set_key(&window.keyboard[.Enter], win.is_key_down(hwnd, win32.VK_RETURN))
			win.set_key(&window.keyboard[.Space], win.is_key_down(hwnd, win32.VK_SPACE))
			win.set_key(&window.keyboard[.R],     win.is_key_down(hwnd, win32.VK_R))
			win.set_key(&window.keyboard[.Back],  win.is_key_down(hwnd, win32.VK_BACK))

			is_zero_down  := win.is_key_down(hwnd, win32.VK_0) || win.is_key_down(hwnd, win32.VK_NUMPAD0)
			win.set_key(&window.keyboard[.Zero],  is_zero_down)
			is_one_down   := win.is_key_down(hwnd, win32.VK_1) || win.is_key_down(hwnd, win32.VK_NUMPAD1)
			win.set_key(&window.keyboard[.One],   is_one_down)
			is_two_down   := win.is_key_down(hwnd, win32.VK_2) || win.is_key_down(hwnd, win32.VK_NUMPAD2)
			win.set_key(&window.keyboard[.Two],   is_two_down)
			is_three_down := win.is_key_down(hwnd, win32.VK_3) || win.is_key_down(hwnd, win32.VK_NUMPAD3)
			win.set_key(&window.keyboard[.Three], is_three_down)
			is_four_down  := win.is_key_down(hwnd, win32.VK_4) || win.is_key_down(hwnd, win32.VK_NUMPAD4)
			win.set_key(&window.keyboard[.Four],  is_four_down)
			is_five_down  := win.is_key_down(hwnd, win32.VK_5) || win.is_key_down(hwnd, win32.VK_NUMPAD5)
			win.set_key(&window.keyboard[.Five],  is_five_down)
			is_six_down   := win.is_key_down(hwnd, win32.VK_6) || win.is_key_down(hwnd, win32.VK_NUMPAD6)
			win.set_key(&window.keyboard[.Six],   is_six_down)
			is_seven_down := win.is_key_down(hwnd, win32.VK_7) || win.is_key_down(hwnd, win32.VK_NUMPAD7)
			win.set_key(&window.keyboard[.Seven], is_seven_down)
			is_eight_down := win.is_key_down(hwnd, win32.VK_8) || win.is_key_down(hwnd, win32.VK_NUMPAD8)
			win.set_key(&window.keyboard[.Eight], is_eight_down)
			is_nine_down  := win.is_key_down(hwnd, win32.VK_9) || win.is_key_down(hwnd, win32.VK_NUMPAD9)
			win.set_key(&window.keyboard[.Nine],  is_nine_down)

			win.set_key(&window.keyboard[.F1],  win.is_key_down(hwnd, win32.VK_F1))
			win.set_key(&window.keyboard[.F2],  win.is_key_down(hwnd, win32.VK_F2))
			win.set_key(&window.keyboard[.F3],  win.is_key_down(hwnd, win32.VK_F3))
			win.set_key(&window.keyboard[.F4],  win.is_key_down(hwnd, win32.VK_F4))
			win.set_key(&window.keyboard[.F5],  win.is_key_down(hwnd, win32.VK_F5))
			win.set_key(&window.keyboard[.F6],  win.is_key_down(hwnd, win32.VK_F6))
			win.set_key(&window.keyboard[.F7],  win.is_key_down(hwnd, win32.VK_F7))
			win.set_key(&window.keyboard[.F8],  win.is_key_down(hwnd, win32.VK_F8))
		
			window.mouse.pos = win.mouse_position(window^)
			win.set_key(&window.mouse.button_left, win.is_key_down(hwnd, win32.VK_LBUTTON))
			win.set_key(&window.mouse.button_right, win.is_key_down(hwnd, win32.VK_RBUTTON))

			theme_changed : bool
			if g_settings.theme != window.theme {
				g_settings.theme = window.theme

				theme_changed = true
			}
			state.window_theme = window.theme // TODO: This is not thread safe
			state.effective_theme = window.theme // TODO: This is not thread safe

			if state.window_theme == .System {
				state.effective_theme = .Dark if win.is_system_dark_mode(window.hwnd) else .Light;
			}

			backdrop_changed : bool
			if g_settings.backdrop != window.backdrop {
				g_settings.backdrop = window.backdrop
				backdrop_changed = true
			}
			state.window_backdrop = window.backdrop // TODO: This is not thread safe

			if theme_changed || backdrop_changed do save_settings(g_settings)

			update(state, window.renderer, window.mouse, window.keyboard, theme_changed)

			win.set_window_on_top(window.hwnd, state.mode == .Over)

			if state.timer_just_finished {
				ma_result := ma.engine_play_sound(ma_engine, "sand_sound", nil)
				win32.ShowWindow(window.hwnd, win32.SW_RESTORE)
				win32.SetForegroundWindow(window.hwnd)
			}
		}
	}

	msg: win32.MSG
	outer: for  {
		tracy.ZoneN("Win Loop")
		defer tracy.FrameMark();

		sync.mutex_lock(&thread_data.mutex)
		if should_quit do break
		sync.mutex_unlock(&thread_data.mutex)

		{
			tracy.ZoneN("Peek Messages")
			for win32.PeekMessageW(&msg, nil, 0, 0, win32.PM_REMOVE) {
				switch msg.message {
				case win32.WM_QUIT:
					sync.mutex_lock(&thread_data.mutex)
					should_quit = true
					sync.mutex_unlock(&thread_data.mutex)
					break outer
				}
				win32.TranslateMessage(&msg)
				win32.DispatchMessageW(&msg)
			}
		}
		{
			free_all(context.temp_allocator)
			tracy.ZoneN("Message Wait")
			win32.WaitMessage()
		}
	}

	thread.join(t)
	thread.destroy(t)

	fmt.println("End of program-------------------------")

}
update :: proc(
	state: ^App_State,
	renderer: ^win.Renderer,
	mouse: win.Mouse,
	keyboard: win.Keyboard,
	theme_changed: bool
) {
	tracy.ZoneN("Update")
	////////////////////////////////////////////////////////////////////////////////
	//// User inputs
	mouse_pos := mouse.pos

	state.window_size = Vec2(renderer.size)

	// TODO: Add a readme information that can be opened from the app
	// - App use explaination
	// TODO: Optimize the app
	// - Throttle when the app is not focused
	// TODO: Redo the renderer because it is shity (xiti) right now
	// - Big buffers
	// - One shader only ??
	// - Remove the cruft
	// - cf: Anton Mikhailov's renderer explanation for instructobot for inspiration
	// TODO: Cleanup this mess
	// - Weird inconsistensies
	// - Language feature missues
	// - Remove "smart" code
	// - Make the threading safer
  // TODO: Improve sound handling
	// - Give a way to manage volume and maybe use another sound

	should_save := false
	// Preset handling
	if state.mode == .Edit {
		is_shift_down := .Down in keyboard[.Shift]

		if is_shift_down {
			// Save current duration
			if .Click in keyboard[.F1] {
				g_presets.duration_1 = state.duration
				should_save = true
			}
			if .Click in keyboard[.F2] {
				g_presets.duration_2 = state.duration
				should_save = true
			}
			if .Click in keyboard[.F3] {
				g_presets.duration_3 = state.duration
				should_save = true
			}
			if .Click in keyboard[.F4] {
				g_presets.duration_4 = state.duration
				should_save = true
			}
			if .Click in keyboard[.F5] {
				g_presets.duration_5 = state.duration
				should_save = true
			}
			if .Click in keyboard[.F6] {
				g_presets.duration_6 = state.duration
				should_save = true
			}
			if .Click in keyboard[.F7] {
				g_presets.duration_7 = state.duration
				should_save = true
			}
			if .Click in keyboard[.F8] {
				g_presets.duration_8 = state.duration
				should_save = true
			}
			if should_save do save_presets(g_presets)
		} else {
			// Load a duration
			// Save current duration
			if .Click in keyboard[.F1] do state.duration = g_presets.duration_1
			if .Click in keyboard[.F2] do state.duration = g_presets.duration_2
			if .Click in keyboard[.F3] do state.duration = g_presets.duration_3
			if .Click in keyboard[.F4] do state.duration = g_presets.duration_4
			if .Click in keyboard[.F5] do state.duration = g_presets.duration_5
			if .Click in keyboard[.F6] do state.duration = g_presets.duration_6
			if .Click in keyboard[.F7] do state.duration = g_presets.duration_7
			if .Click in keyboard[.F8] do state.duration = g_presets.duration_8
		}
	}

	app_update(state, mouse, keyboard, theme_changed, should_save)

	tween.to(&g_gui_fade_tween, 1, .Quadratic_Out, 150 * MILLISECOND)
	gui_alpha := tween.value(g_gui_fade_tween)

	rgba_from_color :: proc(color: Color, alpha_multiply: f32 = 1) -> win.RGBA {
		return {f32(color.r) / 255, f32(color.g) / 255, f32(color.b) / 255, (f32(color.a) / 255) * alpha_multiply}
	}


	ctx := tracy.ZoneBeginN("Clear Render Target View")
	renderer.ctx->ClearRenderTargetView(renderer.dcomp_rtv, &{})
	renderer.ctx->ClearRenderTargetView(renderer.render_target.msaa_rtv, &{})

	renderer.ctx->OMSetRenderTargets(1, &renderer.render_target.msaa_rtv, nil)
	renderer.ctx->ClearRenderTargetView(renderer.render_target.msaa_rtv, &{})
	tracy.ZoneEnd(ctx)

	ctx = tracy.ZoneBeginN("Draw Commands")
	for draw_command in state.draw_commands {
		switch command in draw_command {
		case Circle_Command:
			if command.radius <= 0 do break
			offset := command.radius
			win.draw_rounded_rectangle(
				renderer,
				command.pos - (command.radius),
				command.radius * 2,
				command.radius,
				rgba_from_color(command.color, gui_alpha),
			)
		case Ring_Command:
			if command.radius <= 0 || command.thickness <= 0 do break
			win.draw_rounded_rectangle_ring(
				renderer,
				command.pos - (command.radius),
				command.radius * 2,
				command.radius,
				command.thickness,
				rgba_from_color(command.color, gui_alpha),
			)
		case Rectangle_Command:
			win.draw_rounded_rectangle(renderer, command.pos, command.size, command.corner, rgba_from_color(command.color, gui_alpha))
		case Rectangle_Ring_Command:
			win.draw_rounded_rectangle_ring(
				renderer,
				command.pos,
				command.size,
				command.corner,
				command.thickness,
				rgba_from_color(command.color, gui_alpha),
			)
		case Sprite_Command:
			texture_size := Vec2{f32(g_grain_texture.width), f32(g_grain_texture.height)}
			uv_begin := command.tex_pos / texture_size
			uv_end := (command.tex_pos + command.tex_size) / texture_size

			win.draw_texture(
				renderer,
				command.pos,
				command.size,
				g_grain_texture,
				uv_begin,
				uv_end,
				rgba_from_color(command.color, gui_alpha),
				g_atlas_shader
			)
		case Horizontal_Gradient_Command:
			win.draw_gradient(
				renderer,
				command.pos,
				command.size,
				rgba_from_color(command.top_color, gui_alpha),
				rgba_from_color(command.bottom_color, gui_alpha),
			)
		case Atlas_Command:
			rect := atlas_sprite(command.font_size, command.key)

			texture_size := Vec2{f32(g_atlas_texture.width), f32(g_atlas_texture.height)}
			uv_begin := Vec2{f32(rect.x), f32(rect.y)} / texture_size
			uv_end := Vec2{f32(rect.w + rect.x), f32(rect.h + rect.y)} / texture_size

			rect_size := Vec2{f32(rect.w), f32(rect.h)}

			win.draw_texture(
				renderer,
				command.pos - (rect_size * command.align),
				rect_size,
				&g_atlas_texture,
				uv_begin,
				uv_end,
				rgba_from_color(command.color, gui_alpha),
				g_atlas_shader,
			)
		}
	}

	tracy.ZoneEnd(ctx)

	{
		tracy.ZoneN("Resolve")
		renderer.ctx->OMSetRenderTargets(1, &renderer.dcomp_rtv, nil)
		renderer.ctx->ClearRenderTargetView(renderer.dcomp_rtv, &{})

		// Resolves the main render target to the ccomp rtv
		win.resolve_render_target(renderer, &renderer.render_target)
	}
	{
		tracy.ZoneN("Present")
		renderer.swap_chain->Present(1, {})
	}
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
		DOWN if .Down in mouse.button_left else UP,
	)
	win.draw_rectangle(
		renderer,
		Vec2(mouse.pos) + RIGHT_OFFSET,
		SIZE,
		DOWN if .Down in mouse.button_right else UP,
	)
}
