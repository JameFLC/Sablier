package main

import "core:time"
import "core:math/ease"
import "core:sync"
import "core:thread"
import "base:runtime"
import "core:fmt"
import "core:mem"
import win32 "core:sys/windows"
import d3d "vendor:directx/d3d11"
import ma "vendor:miniaudio"

import "tween"
import "win"

TRACY_ENABLE :: #config(TRACY_ENABLE, false)
import "tracy"

g_settings: Settings
g_presets: Presets

// Used when the GUI is fading in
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

	ma_engine: ma.engine
	ma_result := ma.engine_init(nil, &ma_engine)
	assert(ma_result == .SUCCESS)
	sand_sound := #load("../res/Sand_Sound.wav")
	ma_result = ma.resource_manager_register_encoded_data(ma.engine_get_resource_manager(&ma_engine), "sand_sound", raw_data(sand_sound), len(sand_sound))
	assert(ma_result == .SUCCESS)
	ma.engine_set_volume(&ma_engine, f32(g_settings.volume) / 100)

	should_quit := false

	Thread_Data :: struct {
		window : ^win.Window,
		state : ^App_State,
		ma_engine : ^ma.engine,
		should_quit : ^bool,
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
		window      := thread_data.window
		state       := thread_data.state
		ma_engine   := thread_data.ma_engine
		should_quit := thread_data.should_quit

		// Graphics pipeline (everything is rendered in one go)
		pipeline, pipeline_ok := win.init_pipeline(window.renderer)
		assert(pipeline_ok)

		current_time := time.now()
		previous_time := current_time
		duration_waited: time.Duration // How long did the app sleep during throttle
		for {
			defer free_all(context.temp_allocator)
			defer tracy.FrameMark();
			quit_now: bool
			theme_changed: bool

			if win.window_lock_scope(window) {
				quit_now = should_quit^

				if quit_now == true{
					break
				}
				hwnd := window.hwnd

				// Throtlling
				if !win.is_window_focused(hwnd) {
					max_fps := g_settings.max_fps_when_unfocused

					previous_time := current_time
					current_time = time.now()

					unfocussed_dt := time.Second / time.Duration(max_fps)
					if win.is_window_minimized(window.hwnd) do unfocussed_dt = time.Second

					remaining_time := app_remaining_time(state)
					duration_before_next_second_in_countdown := remaining_time %% time.Second
					if duration_before_next_second_in_countdown == 0 do duration_before_next_second_in_countdown = time.Second
					
					last_frame_dt := time.diff(previous_time, current_time) - duration_waited
					duration_until_next_throttled_update := unfocussed_dt - last_frame_dt

					duration_to_sleep := min(duration_before_next_second_in_countdown, duration_until_next_throttled_update)
					
					win.window_unlock(window) // Get out of the locked scope while the app is not doing anything since we dont need to read any access while waiting
					start_wait_time := time.now()
					win.window_sleep_until_timeout_or_wake(window, duration_to_sleep)
					duration_waited = time.since(start_wait_time)
					win.window_lock(window) // But get back in the locked scope for proper sync when updating the Window data
				} else {
					duration_waited = 0
				}
				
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
				win.set_key(&window.keyboard[.H],     win.is_key_down(hwnd, win32.VK_H))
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
				
				window.mouse.pos = win.mouse_position(hwnd)
				win.set_key(&window.mouse.button_left, win.is_key_down(hwnd, win32.VK_LBUTTON))
				win.set_key(&window.mouse.button_right, win.is_key_down(hwnd, win32.VK_RBUTTON))

				backdrop_changed : bool
				if g_settings.theme != window.theme {
					g_settings.theme = window.theme
					
					theme_changed = true
				}
				state.window_theme = window.theme
				state.effective_theme = window.theme

				if state.window_theme == .System {
					state.effective_theme = .Dark if win.is_system_dark_mode() else .Light;
				}

				if g_settings.backdrop != window.backdrop {
					g_settings.backdrop = window.backdrop
					backdrop_changed = true
				}
				state.window_backdrop = window.backdrop
				if theme_changed || backdrop_changed do save_settings(g_settings)
			}

			update(state, window.renderer, &pipeline, window.mouse, window.keyboard, theme_changed)

			win.set_window_on_top(window.hwnd, state.mode == .Over)

			if state.timer_just_finished {
				ma_result := ma.engine_play_sound(ma_engine, "sand_sound", nil)
				win32.ShowWindow(window.hwnd, win32.SW_RESTORE)
				win32.SetForegroundWindow(window.hwnd)
			}
		}
	}

	create_user_manual_if_non_existant()
	
	msg: win32.MSG
	outer: for  {
		tracy.ZoneN("Win Loop")
		defer tracy.FrameMark();

		if win.window_lock_scope(window) {
			if should_quit do break
		}
		{
			tracy.ZoneN("Peek Messages")
			for win32.PeekMessageW(&msg, nil, 0, 0, win32.PM_REMOVE) {
				switch msg.message {
				case win32.WM_QUIT:
					should_quit = true
					break outer
				}
				win32.TranslateMessage(&msg)
				win32.DispatchMessageW(&msg)
			}
		}
		{
			tracy.ZoneN("Message Wait")
			free_all(context.temp_allocator)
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
	pipeline: ^win.Pipeline,
	mouse: win.Mouse,
	keyboard: win.Keyboard,
	theme_changed: bool
) {
	tracy.ZoneN("Update")
	////////////////////////////////////////////////////////////////////////////////
	//// User inputs
	mouse_pos := mouse.pos

	state.window_size = Vec2(renderer.size)

	// TODO: Optimize the app
	// - Stop rendering when the window is not visible (minimized)
	// TODO: Cleanup this mess
	// TODO: Make it so when the timer is set from zero it acts like a stopwatch ?
	// TODO: Look into the icon in the title bar being on the wrong screen in some scenarios
	// TODO: Make the top level window toggle happen only when the app state changes at it can mess with powertoys 'always on top'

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

	if .Click in keyboard[.H] do win.open_directory_at(path_to_settings_directory())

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
	win.begin_frame(renderer, pipeline)
	render_size := win.render_size(renderer^)

	for draw_command in state.draw_commands {
		switch command in draw_command {
		case Circle_Command:
			if command.radius <= 0 do break
			offset := command.radius
			win.draw_rounded_rectangle(
				pipeline,
				render_size,
				command.pos - command.radius,
				command.radius * 2,
				command.radius,
				rgba_from_color(command.color, gui_alpha)
			)
		case Ring_Command:
			if command.radius <= 0 || command.thickness <= 0 do break
			win.draw_rounded_rectangle_ring(
				pipeline,
				render_size,
				command.pos - (command.radius),
				command.radius * 2,
				command.radius,
				command.thickness,
				rgba_from_color(command.color, gui_alpha),
			)
		case Rectangle_Command:
			win.draw_rounded_rectangle(pipeline, render_size, command.pos, command.size, command.corner, rgba_from_color(command.color, gui_alpha))
		case Rectangle_Ring_Command:
			win.draw_rounded_rectangle_ring(
				pipeline,
				render_size,
				command.pos,
				command.size,
				command.corner,
				command.thickness,
				rgba_from_color(command.color, gui_alpha),
			)
		case Sprite_Command:
			texture_size := Vec2{255, 255}
			uv_begin     := command.tex_pos / texture_size
			uv_end       := (command.tex_pos + command.tex_size) / texture_size
			win.draw_texture(
				pipeline,
				render_size,
				command.pos,
				command.size,
				uv_begin,
				uv_end,
				.Grain,
				rgba_from_color(command.color, gui_alpha)
			)
		case Horizontal_Gradient_Command:
			win.draw_gradient(
				pipeline,
				render_size,
				command.pos,
				command.size,
				rgba_from_color(command.top_color, gui_alpha),
				rgba_from_color(command.bottom_color, gui_alpha),
			)
		case Atlas_Command:
			rect := atlas_sprite(command.font_size, command.key)

			texture_size := Vec2{255, 128}
			uv_begin     := Vec2{f32(rect.x), f32(rect.y)} / texture_size
			uv_end       := Vec2{f32(rect.w + rect.x), f32(rect.h + rect.y)} / texture_size
			rect_size    := Vec2{f32(rect.w), f32(rect.h)}
			pos          := command.pos - (rect_size * command.align)

			win.draw_texture(
				pipeline,
				render_size,
				pos,
				rect_size,
				uv_begin,
				uv_end,
				.Atlas,
				rgba_from_color(command.color, gui_alpha)
			)
		}
	}

	win.end_frame(renderer, pipeline)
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