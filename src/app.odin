package main

import "core:time"
import "tween"

////////////////////////////////////////////////////////////////////////////////
//// Types

//// Interactions

None :: enum {
	None,
}

Mode :: enum {
	Edit,
	CountDown,
	Over,
}

// List of focusable numbers in the timer's clock
Edit_Focus_ID :: enum {
	Edit_H1, // _x:xx:xx
	Edit_H0, // x_:xx:xx
	Edit_M1, // xx:_x:xx
	Edit_M0, // xx:x_:xx
	Edit_S1, // xx:xx:_x
	Edit_S0, // xx:xx:x_
}

// List of focusable regular buttons
Control_Focus_ID :: enum {
	Play, // Play/Pause button
	Reset, // Reset Button
}

// List of focusable "widgets"
Focus_ID :: union {
	Edit_Focus_ID,
	Control_Focus_ID,
}

// Relative focus commands
Relative_Focus :: enum {
	Previous, // Previous "widget"
	Current, // NOOP equivalent
	Next, // Next "widget"
}

// Focus commands that can be either absolute or relative
Focus_Command :: union {
	Edit_Focus_ID,
	Control_Focus_ID,
	Relative_Focus,
}

// Commands for editing the timer's clock
Number_Command :: union {
	None,
	Number_Key,
}

//// Animation

Button_Color_Tween :: struct {
	hover, clicked: tween.Tween,
}

//// Rendering

Circle_Command :: struct {
	pos:    Vec2,
	radius: f32,
	color:  Color,
}

Ring_Command :: struct {
	pos:       Vec2,
	radius:    f32,
	thickness: f32,
	color:     Color,
}

Rectangle_Command :: struct {
	pos:    Vec2,
	size:   Vec2,
	corner: f32,
	color:  Color,
}

Rectangle_Ring_Command :: struct {
	pos:       Vec2,
	size:      Vec2,
	corner:    f32,
	thickness: f32,
	color:     Color,
}

Sprite_ID :: enum {
	Noise,
}

Sprite_Command :: struct {
	pos:      Vec2,
	size:     Vec2,
	tex_pos: Vec2, // In pixel right now
	tex_size:   Vec2, // In pixel right now
	kind:     Sprite_ID,
	color:    Color,
}

Horizontal_Gradient_Command :: struct {
	pos:          Vec2,
	size:         Vec2,
	top_color:    Color,
	bottom_color: Color,
}

Atlas_Command :: struct {
	pos: Vec2,
	font_size: Font_Size,
	key: Sprite_Key,
	color: Color,
}


Draw_Command :: union {
	Circle_Command,
	Ring_Command,
	Rectangle_Command,
	Rectangle_Ring_Command,
	Sprite_Command,
	Horizontal_Gradient_Command,
	Atlas_Command,
}

//// State

App_State :: struct {
	// Time
	duration:                    time.Duration,
	timer:                       time.Stopwatch,
	mode:                        Mode,

	// App state
	end_time:                    time.Time, //     Projected or actual time the timer will end
	focused:                     Focus_ID, //         Which "widget" is focused
	focus_visible:               bool, //          Should the focused "widget" display its focused state

	// App commands
	focus_command:               Focus_Command, // Focus command to take into account on the next udpate cycle
	focus_visibility_command:    bool, // Visibility to take into account on the nest update cycle
	number_command:              Number_Command, // Clock input command to take into account on the next update cycle
	// TODO: It would be nice to be able to save presets with something like shift+[1..0] and set the presets with alt+[1..0]

	// Animation state
	pause_progress_color_tween:  tween.Tween, // Handles the progress bar color when the timer is running or paused
	over_background_alpha_tween: tween.Tween, // Handles the visibility of the animated gradient background when the timer is finished
	timer_transform_tween:       tween.Tween, // Handles the position of the main clock / edit box
	edit_box_alpha_tween:        tween.Tween, // Handles the opacity of the main clock / edit box
	edit_cursor_alpha_tween:     tween.Tween, // Handles the opacity of the edition cursor
	progress_bar_alpha_tween:    tween.Tween, // Handles the opacity of the whole progress bar
	button_centering_tween:      tween.Tween, // Handles the horizontal alignement of the play and reset button depending if only one or the two buttons are visible
	reset_button_alpha_tween:    tween.Tween, // Handles the opacity of the reset button
	end_time_clock_alpha_tween:  tween.Tween, // Handles the opacity of the end time clock
	// Button tweens
	pause_btn_color_tween:       Button_Color_Tween,
	reset_btn_outl_tween:        Button_Color_Tween,
	reset_btn_fill_tween:        Button_Color_Tween,
	reset_btn_icon_tween:        Button_Color_Tween,

	// Rendering
	draw_commands:               [dynamic; 50]Draw_Command,
}

////////////////////////////////////////////////////////////////////////////////
//// Timer procedures

app_timer_set_duration :: proc(state: ^App_State, duration: time.Duration) {
	state.duration = duration
}

app_timer_reset :: proc(state: ^App_State) {
	time.stopwatch_reset(&state.timer)
	state.duration = 0
}

app_timer_play :: proc(state: ^App_State) {
	time.stopwatch_start(&state.timer)
}

app_timer_pause :: proc(state: ^App_State) {
	time.stopwatch_stop(&state.timer)
}

app_timer_toggle :: proc(state: ^App_State) {
	if state.timer.running {
		app_timer_pause(state)
	} else {
		app_timer_play(state)
	}
}

app_remaining_time :: proc(state: ^App_State) -> time.Duration {
	duration := time.stopwatch_duration(state.timer)
	remaining := state.duration - duration
	return remaining
}

app_update_end_time :: proc(state: ^App_State) {
	state.end_time = time.time_add(time.now(), app_remaining_time(state))
}

update_edit_duration :: proc(state: ^App_State, focus: Edit_Focus_ID, number: Number_Key) {
	formated := formated_from_duration(state.duration)

	switch focus {
	case .Edit_H1:
		formated.h1 = number
	case .Edit_H0:
		formated.h0 = number
	case .Edit_M1:
		formated.m1 = clamp_number_key(number, .Five)
	case .Edit_M0:
		formated.m0 = number
	case .Edit_S1:
		formated.s1 = clamp_number_key(number, .Five)
	case .Edit_S0:
		formated.s0 = number
	}

	state.duration = duration_from_formated(formated)
	state.number_command = .None
}


////////////////////////////////////////////////////////////////////////////////
//// User Inputs

app_set_focus :: proc(state: ^App_State, command: Focus_Command, focus_visible: bool) {
	state.focus_command = command
	state.focus_visibility_command = focus_visible
}

app_input_number :: proc(state: ^App_State, command: Number_Command) {
	state.number_command = command
}

app_user_focusing_edit_box :: proc(state: ^App_State) -> (result: bool) {
	#partial switch f in state.focused {
	case Edit_Focus_ID:
		result = true

	}
	return
}

////////////////////////////////////////////////////////////////////////////////
//// Rendering procedures

append_draw_command :: proc(state: ^App_State, command: Draw_Command) {
	append_fixed_capacity_elem(&state.draw_commands, command)
}

////////////////////////////////////////////////////////////////////////////////
//// General procedures

// Create an app state with default values
make_app :: proc() -> (app: App_State) {
	app_set_focus(&app, .Edit_H1, true)

	app.pause_progress_color_tween = tween.make()
	app.over_background_alpha_tween = tween.make()
	app.timer_transform_tween = tween.make()
	app.edit_box_alpha_tween = tween.make(1)
	app.edit_cursor_alpha_tween = tween.make(0.40)

	app.progress_bar_alpha_tween = tween.make()
	app.button_centering_tween = tween.make(1)
	app.reset_button_alpha_tween = tween.make()

	app.end_time_clock_alpha_tween = tween.make()

	return
}

// Update the internal of the app state
app_update :: proc(state: ^App_State) {
	// Reset the rendering
	clear(&state.draw_commands)

	if state.mode == .Edit {
		if state.timer.running {
			state.mode = .CountDown
			app_set_focus(state, .Play, false)
		}
	}

	if state.mode != .Edit {
		state.mode = .Over if app_remaining_time(state) < 0 else .CountDown
	}

	if state.mode == .CountDown {
		app_update_end_time(state)
	}

	if state.focus_command != Relative_Focus.Current {
		// TODO: Handle the defocus of focused "widgets" when they are not in the map (reset and edit when changing modes)
		Nav_Node :: struct {
			current, next, previous: Focus_ID,
		}

		edit_mode_nav_map := []Nav_Node {
			{current = .Edit_H1, next = .Edit_H0, previous = .Play},
			{current = .Edit_H0, next = .Edit_M1, previous = .Edit_H1},
			{current = .Edit_M1, next = .Edit_M0, previous = .Edit_H0},
			{current = .Edit_M0, next = .Edit_S1, previous = .Edit_M1},
			{current = .Edit_S1, next = .Edit_S0, previous = .Edit_M0},
			{current = .Edit_S0, next = .Play, previous = .Edit_S1},
			{current = .Play, next = .Edit_H1, previous = .Edit_S0},
		}
		edit_default_focus: Focus_ID = .Edit_H1

		countdown_mode_nav_map := []Nav_Node {
			{current = .Play, next = .Reset, previous = .Reset},
			{current = .Reset, next = .Play, previous = .Play},
		}
		countdown_default_focus: Focus_ID = .Play

		search_in_map :: proc(
			nav_map: []Nav_Node,
			focus: Focus_ID,
		) -> (
			result: Nav_Node,
			ok: bool,
		) {
			for node in nav_map {
				if node.current == focus {
					result = node
					ok = true
					return
				}
			}
			return
		}

		switch c in state.focus_command {
		case Edit_Focus_ID:
			state.focused = c
		case Control_Focus_ID:
			state.focused = c
		case Relative_Focus:
			nav_map := edit_mode_nav_map if state.mode == .Edit else countdown_mode_nav_map
			node, found := search_in_map(nav_map, state.focused)
			default_focus := edit_default_focus if state.mode == .Edit else countdown_default_focus
			if found {
				state.focused = node.next if c == .Next else node.previous
			} else {
				state.focused = default_focus
			}
		}
	}
	state.focus_command = Relative_Focus.Current
	state.focus_visible = state.focus_visibility_command

	if state.mode == .Edit {

		switch f in state.focused {
		case Control_Focus_ID:
		case Edit_Focus_ID:
			switch n in state.number_command {
			case None:
			case Number_Key:
				update_edit_duration(state, f, n)
				app_set_focus(state, .Next, true)
			}
		}
	}

	append_draw_command(
		state,
		Rectangle_Command {
			pos = {50, 50},
			size = {80, 30},
			corner = 10,
			color = {255, 0, 255, 127},
		},
	)

	append_draw_command(
		state,
		Circle_Command{pos = {200, 120}, radius = 20, color = {255, 255, 0, 50}},
	)

	append_draw_command(
		state,
		Ring_Command{pos = {220, 120}, radius = 20, thickness = 4, color = {255, 255, 0, 50}},
	)

	append_draw_command(
		state,
		Rectangle_Ring_Command {
			pos = {80, 50},
			size = {80, 30},
			corner = 10,
			thickness = 5,
			color = {255, 0, 255, 127},
		},
	)


	append_draw_command(
		state,
		Horizontal_Gradient_Command {
			pos = {250, 20},
			size = {40, 60},
			top_color = {255, 0, 255, 20},
			bottom_color = {218, 97, 151, 255},
		},
	)

	append_draw_command(
		state,
		Sprite_Command {
			pos = {250, 100},
			size = {80, 80},
			tex_pos = {0, 0},
			tex_size = {80, 80},
			kind = .Noise,
			color = {255, 200, 180, 200}
		},
	)

	append_draw_command(
		state,
		Atlas_Command {
			pos = {130, 130},
			font_size = .Regular,
			key = .Zero,
			color = {255, 255, 255, 255}
		}
	)

	//// Easing animation
	{
		use_accent_color := state.timer.running
		tween.to(
			&state.pause_progress_color_tween,
			1 if use_accent_color else 0,
			.Circular_Out,
			300 * MILLISECOND,
		)
		visible_background := state.mode == .Over
		tween.to(
			&state.over_background_alpha_tween,
			1 if visible_background else 0,
			.Circular_Out if visible_background else .Sine_In,
			500 * MILLISECOND,
		)
		edit_mode := state.mode == .Edit
		timer_mode := state.mode != .Edit

		tween.to(
			&state.timer_transform_tween,
			0 if edit_mode else 1,
			.Circular_Out if edit_mode else .Cubic_In_Out,
			400 * MILLISECOND,
		)

		tween.to(
			&state.edit_box_alpha_tween,
			0 if timer_mode else 1,
			.Sine_Out if timer_mode else .Sine_Out,
			(200 if timer_mode else 300) * MILLISECOND,
			(0 if timer_mode else 300) * MILLISECOND,
		)
		tween.to(
			&state.edit_cursor_alpha_tween,
			0.40 if edit_mode else 0,
			.Circular_Out,
			200 * MILLISECOND,
		)

		tween.to(
			&state.progress_bar_alpha_tween,
			1 if timer_mode else 0,
			.Circular_Out if timer_mode else .Circular_Out,
			(600 if timer_mode else 300) * MILLISECOND,
		)

		tween.to(
			&state.button_centering_tween,
			1 if edit_mode else 0,
			.Circular_Out,
			200 * MILLISECOND,
		)

		tween.to(
			&state.reset_button_alpha_tween,
			0 if edit_mode else 1,
			.Circular_Out,
			(200 if edit_mode else 300) * MILLISECOND,
		)

		tween.to(
			&state.end_time_clock_alpha_tween,
			0 if edit_mode else 1,
			.Quadratic_In_Out,
			(300 if edit_mode else 200) * MILLISECOND,
			(0 if edit_mode else 50) * MILLISECOND,
		)
	}
}

app_reset :: proc(state: ^App_State) {
	app_timer_reset(state)
	app_timer_set_duration(state, 0)
	state.mode = .Edit
	// app_set_focus(state, .Edit_H1, true) // We want to focus the time edit or
	app_set_focus(state, .Edit_H1, true) // We want to focus the time edit or
}
