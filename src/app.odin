package main

import "core:math/linalg"
import "core:math"
import "core:time"
import "tween"
import "win"

import "tracy"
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

Edit_Command :: enum {
	Back,
	Increase,
	Decrease
}

// Commands for editing the timer's clock
Number_Command :: union {
	None,
	Number_Key,
	Edit_Command,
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
	tex_pos:  Vec2, // In pixel right now
	tex_size: Vec2, // In pixel right now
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
	pos, align: Vec2,
	font_size:  Font_Size,
	key:        Sprite_Key,
	color:      Color,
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

Signal :: enum {
	None,
	Hovered,
	Click,
	Down,
}

App_State :: struct {
	// Time
	duration:                    time.Duration,
	timer:                       time.Stopwatch,
	mode:                        Mode,

	// App state
	end_time:                    time.Time, // Projected or actual time the timer will end
	focused:                     Focus_ID,  // Which "widget" is focused
	focus_visible:               bool,      // Should the focused "widget" display its focused state
	timer_just_finished:         bool,      // true on the frame the timer finished

	// App commands
	focus_command:               Focus_Command,  // Focus command to take into account on the next udpate cycle
	focus_visibility_command:    bool,           // Visibility to take into account on the nest update cycle
	number_command:              Number_Command, // Clock input command to take into account on the next update cycle

	// Animation state
	theme_tween:                 tween.Tween, // Handles the transition between light and dark theme
	theme_icon_tween:            tween.Tween, // Handles the visibility of the theme icon
	save_icon_tween:             tween.Tween, // Handles the visibility of the save icon
	pause_progress_color_tween:  tween.Tween, // Handles the progress bar color when the timer is running or paused
	over_background_alpha_tween: tween.Tween, // Handles the visibility of the animated gradient background when the timer is finished
	timer_transform_tween:       tween.Tween, // Handles the position of the main clock / edit box
	edit_box_alpha_tween:        tween.Tween, // Handles the opacity of the main clock / edit box
	edit_cursor_alpha_tween:     tween.Tween, // Handles the opacity of the edition cursor
	progress_bar_alpha_tween:    tween.Tween, // Handles the opacity of the whole progress bar
	button_centering_tween:      tween.Tween, // Handles the horizontal alignement of the play and reset button depending if only one or the two buttons are visible
	reset_button_alpha_tween:    tween.Tween, // Handles the opacity of the reset button
	// Button tweens
	pause_btn_color_tween:       Button_Color_Tween,
	reset_btn_outl_tween:        Button_Color_Tween,
	reset_btn_fill_tween:        Button_Color_Tween,
	reset_btn_icon_tween:        Button_Color_Tween,

	// Rendering
	draw_commands:               [dynamic; 50]Draw_Command,
	window_size:                 Vec2,
	theme:                       Theme,
	window_theme:                win.Theme,
	effective_theme:             win.Theme,
	window_backdrop:             win.Backdrop,
}

////////////////////////////////////////////////////////////////////////////////
//// Timer procedures

app_timer_set_duration :: proc(state: ^App_State, duration: time.Duration, focus_play_button: bool = false) {
	state.duration = duration
	if focus_play_button do app_set_focus(state, .Play, true)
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

focused_number :: proc(state: ^App_State, focus: Edit_Focus_ID) -> (number: Number_Key) {
	formated := formated_from_duration(state.duration)
	switch focus {
	case .Edit_H1:
		number = formated.h1
	case .Edit_H0:
		number = formated.h0
	case .Edit_M1:
		number = formated.m1
	case .Edit_M0:
		number = formated.m0
	case .Edit_S1:
		number = formated.s1
	case .Edit_S0:
		number = formated.s0
	}
	return
}

focused_max_number :: proc(state: ^App_State, focus: Edit_Focus_ID) -> (number: Number_Key) {
	formated := formated_from_duration(state.duration)
	switch focus {
	case .Edit_H1:
		number = .Nine
	case .Edit_H0:
		number = .Nine
	case .Edit_M1:
		number = .Five
	case .Edit_M0:
		number = .Nine
	case .Edit_S1:
		number = .Five
	case .Edit_S0:
		number = .Nine
	}
	return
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

draw_command_clock_selection :: proc(
	state: ^App_State,
	pos: Vec2,
	font_size: Font_Size,
	focused: Focus_ID,
	alpha: f32,
) {
	_, number_rect, colon_rect := measure_clock_size(font_size)

	num_offset := f32(number_rect.w)
	colon_offset := f32(colon_rect.w)

	pen := pos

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

	PADDING :: Vec2{1, 1}
	number_rect_size := Vec2{f32(number_rect.w), f32(number_rect.h)}
	append_draw_command(
		state,
		Rectangle_Command {
			pos = pen - PADDING,
			size = number_rect_size + PADDING * 2,
			corner = 4,
			color = multiply_alpha(state.theme[.Accent], alpha),
		},
	)
}

measure_clock_size :: proc(
	font_size: Font_Size,
) -> (
	clock_size: Vec2,
	individual_number_rect, individual_colon_rect: Texture_Rect,
) {
	individual_number_rect = atlas_sprite(font_size, .Zero)
	individual_colon_rect = atlas_sprite(font_size, .Colon)
	clock_size = Vec2 {
		f32(individual_number_rect.w) * 6 + f32(individual_colon_rect.w) * 2,
		f32(individual_number_rect.h),
	}
	return
}

draw_command_clock :: proc(
	state: ^App_State,
	pos: Vec2,
	font_size: Font_Size,
	formated_timer: Formated_Timer,
	color: Color,
) {
	clock_size, number_rect, colon_rect := measure_clock_size(font_size)
	pen := pos

	if formated_timer.is_negative {
		minus_rect := atlas_sprite(font_size, .Minus)
		offset := Vec2{f32(atlas_sprite(font_size, .Minus).w), 0}
		append_draw_command(state, Atlas_Command{pen - offset, {}, font_size, .Minus, color})
	}

	append_draw_command(state, Atlas_Command{pen, {}, font_size, formated_timer.h1, color})
	pen.x += f32(number_rect.w)
	append_draw_command(state, Atlas_Command{pen, {}, font_size, formated_timer.h0, color})
	pen.x += f32(number_rect.w)

	append_draw_command(state, Atlas_Command{pen, {}, font_size, .Colon, color})
	pen.x += f32(colon_rect.w)

	append_draw_command(state, Atlas_Command{pen, {}, font_size, formated_timer.m1, color})
	pen.x += f32(number_rect.w)
	append_draw_command(state, Atlas_Command{pen, {}, font_size, formated_timer.m0, color})
	pen.x += f32(number_rect.w)

	append_draw_command(state, Atlas_Command{pen, {}, font_size, .Colon, color})
	pen.x += f32(colon_rect.w)

	append_draw_command(state, Atlas_Command{pen, {}, font_size, formated_timer.s1, color})
	pen.x += f32(number_rect.w)
	append_draw_command(state, Atlas_Command{pen, {}, font_size, formated_timer.s0, color})
	pen.x += f32(number_rect.w)

}

circle_button_signal :: proc(
	state: App_State,
	id: Focus_ID,
	pos: Vec2,
	radius: f32,
	mouse: win.Mouse,
	keyboard: win.Keyboard,
) -> Signal {
	return rectangle_button_signal(state, id, pos - radius, radius * 2, radius, mouse, keyboard)
}

rectangle_button_signal :: proc(
	state: App_State,
	id: Focus_ID,
	pos: Vec2,
	size: Vec2,
	corner: f32,
	mouse: win.Mouse,
	keyboard: win.Keyboard,
) -> Signal {
	// Calculate a rounded rectangle sdf
	rectangle_center := pos + size * 0.5
	rectangle_half_size := size * 0.5
	offset := Vec2(mouse.pos) - rectangle_center
	abs_offset := Vec2{math.abs(offset.x), math.abs(offset.y)}
	// Distance from the nearest corner
	clamped_corner_offset := Vec2 {
		math.max(abs_offset.x - rectangle_half_size.x + corner, 0),
		math.max(abs_offset.y - rectangle_half_size.y + corner, 0),
	}
	distance := linalg.length(clamped_corner_offset)

	if distance <= corner {
		if .Down in mouse.button_left {
			if .Click in mouse.button_left {
				return .Click
			}
			return .Down
		}
		return .Hovered
	}

	if id == state.focused {
		if .Click in keyboard[.Enter] {
			return .Click
		}
	}

	return .None
}

animated_color_from_signal :: proc(
	signal: Signal,
	none, hovered, clicked: Color,
	color_tween: ^Button_Color_Tween,
) -> (
	result: Color,
) {
	is_hovered := signal == .Hovered || signal == .Click
	is_down    := signal == .Down
	tween.to(
		&color_tween.hover,
		1 if is_hovered else 0,
		.Linear,
		100 * MILLISECOND
	)
	tween.to(
		&color_tween.clicked,
		1 if is_down else 0,
		.Linear,
		(0 if is_down else 100) * MILLISECOND,
		(0 if is_down else  20) * MILLISECOND,
	)

	result = lerp_colors(none, hovered, tween.value(color_tween.hover))
	result = lerp_colors(result, clicked, tween.value(color_tween.clicked))
	return
}

////////////////////////////////////////////////////////////////////////////////
//// General procedures

// Create an app state with default values
make_app :: proc() -> (state: App_State) {
	app_set_focus(&state, .Edit_H1, true)

	state.theme_tween                 = tween.make() // TODO: Set the value based on the system theme while starting
	state.pause_progress_color_tween  = tween.make()
	state.over_background_alpha_tween = tween.make()
	state.timer_transform_tween       = tween.make()
	state.edit_box_alpha_tween        = tween.make(1)
	state.edit_cursor_alpha_tween     = tween.make(0.40)

	state.progress_bar_alpha_tween    = tween.make()
	state.button_centering_tween      = tween.make(1)
	state.reset_button_alpha_tween    = tween.make()

	return
}

// Update the internal of the app state
app_update :: proc(state: ^App_State, mouse: win.Mouse, keyboard: win.Keyboard, theme_changed: bool, save_happened: bool) {
	tracy.ZoneN("App Update")
	// Keyboard
	shift := .Down in keyboard[.Shift]
	ctrl := .Down in keyboard[.Ctrl]
	if .Click in keyboard[.R]      do app_reset(state)
	if .Click in keyboard[.Tab]    do app_set_focus(state, .Previous if shift else .Next, true)
	if .Click in keyboard[.Right]  do app_set_focus(state, .Next, true)
	if .Click in keyboard[.Left]   do app_set_focus(state, .Previous, true)
	if .Click in mouse.button_left do app_set_focus(state, .Current, false)
	if .Click in keyboard[.Zero]   do app_input_number(state, .Zero)
	if .Click in keyboard[.One]    do app_input_number(state, .One)
	if .Click in keyboard[.Two]    do app_input_number(state, .Two)
	if .Click in keyboard[.Three]  do app_input_number(state, .Three)
	if .Click in keyboard[.Four]   do app_input_number(state, .Four)
	if .Click in keyboard[.Five]   do app_input_number(state, .Five)
	if .Click in keyboard[.Six]    do app_input_number(state, .Six)
	if .Click in keyboard[.Seven]  do app_input_number(state, .Seven)
	if .Click in keyboard[.Eight]  do app_input_number(state, .Eight)
	if .Click in keyboard[.Nine]   do app_input_number(state, .Nine)
	if .Click in keyboard[.Up]     do app_input_number(state, .Increase)
	if .Click in keyboard[.Down]   do app_input_number(state, .Decrease)
	if .Click in keyboard[.Back]   do app_input_number(state, .Back)
	if .Click in keyboard[.Space]  do app_timer_toggle(state)
	if .Click in keyboard[.Enter] {
		if app_user_focusing_edit_box(state) {
			app_timer_play(state)
		}
	}

	if state.mode == .Edit {
		if state.timer.running {
			state.mode = .CountDown
			app_set_focus(state, .Play, false)
		}
	}

	if state.mode != .Edit {
		remaining_time := app_remaining_time(state)
		timer_finished := remaining_time < 0
		state.timer_just_finished = (state.mode == .CountDown) && timer_finished
		state.mode = .Over if timer_finished else .CountDown
	}

	if state.mode == .Edit {
		switch focused in state.focused {
		case Control_Focus_ID:
		case Edit_Focus_ID:
			switch number_command in state.number_command {
			case None:
			case Number_Key:
				update_edit_duration(state, focused, number_command)
				app_set_focus(state, .Next, true)
			case Edit_Command:
				switch number_command {
				case .Back:
					update_edit_duration(state, focused, .Zero)
					next_focus: Relative_Focus = .Current if focused == .Edit_H1 else .Previous
					app_set_focus(state, next_focus, true)
				case .Increase:
					number := focused_number(state, focused)
					max    := focused_max_number(state, focused)
					update_edit_duration(state, focused, next_number_key(number, max))
				case .Decrease:
					number := focused_number(state, focused)
					max    := focused_max_number(state, focused)
					update_edit_duration(state, focused, previous_number_key(number, max))
				}

			}
		}
	}

	app_update_end_time(state)


	

	//// Easing animation
	{
		tracy.ZoneN("Tween")
		tween.to(
			&state.theme_tween,
			1 if state.effective_theme == .Light else 0,
			.Linear,
			200 * MILLISECOND,
		)
		tween.to(&state.theme_icon_tween,
			1 if theme_changed else 0,
			.Quadratic_Out,
			0 if theme_changed else 1000 * MILLISECOND
		)
		tween.to(&state.save_icon_tween,
			1 if save_happened else 0,
			.Quadratic_Out,
			0 if save_happened else 1000 * MILLISECOND
		)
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
			600 * MILLISECOND,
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
	}

	state.theme = lerp_themes(DARK_THEME, LIGHT_THEME, tween.value(state.theme_tween))
	theme := &state.theme

	// Reset the rendering
	clear(&state.draw_commands)

	if state.window_backdrop == .Auto || state.window_backdrop == .None {
		append_draw_command(state,
		Rectangle_Command{
			pos = {},
			size = state.window_size,
			corner = 0,
			color = theme[.Background]
		})
	}

	// Finished countdown background rendering
	{
		tracy.ZoneN("Finished Countdown")
		time_ms := time_to_ms(time.now())
		noise_texture_offset := Vec2 {
			f32((time_ms / 100 * 4152) % 6789),
			f32((time_ms / 100 * 4152) % 6789),
		}
		background_alpha := tween.value(state.over_background_alpha_tween)
		append_draw_command(
			state,
			Sprite_Command {
				pos = {},
				size = state.window_size,
				tex_pos = noise_texture_offset,
				tex_size = state.window_size,
				kind = .Noise,
				color = multiply_alpha(theme[.Sand_Color], background_alpha),
			},
		)
		append_draw_command(
			state,
			Horizontal_Gradient_Command {
				pos = {},
				size = state.window_size,
				top_color = theme[.Gradient_Top],
				bottom_color = multiply_alpha(theme[.Gradient_Bottom], background_alpha),
			},
		)
	}
	remaining := app_remaining_time(state)
	// Timer
	{
		tracy.ZoneN("Timer")
		TIMER_SIZE :: Vec2{160, 48}
		TIMER_MIDDLE :: Vec2{160 / 2, 48 / 2}

		timer_center := state.window_size / 2
		timer_center.y -= tween.value(state.timer_transform_tween) * 5
		// Edit background
		{
			// Edit box background
			append_draw_command(
				state,
				Rectangle_Command {
					pos = timer_center - TIMER_MIDDLE,
					size = TIMER_SIZE,
					corner = 4,
					color = multiply_alpha(
						theme[.Edit_Background],
						tween.value(state.edit_box_alpha_tween),
					),
				},
			)
			// Edit box outline
			append_draw_command(
				state,
				Rectangle_Ring_Command {
					pos = timer_center - TIMER_MIDDLE - 1,
					size = TIMER_SIZE + 2,
					corner = 4,
					thickness = 1,
					color = multiply_alpha(
						theme[.Edit_Outline],
						tween.value(state.edit_box_alpha_tween),
					),
				},
			)
		}
		timer_clock_size, timer_number_rect, timer_colon_rect := measure_clock_size(.Regular)
		// Progress bar
		{
			tracy.ZoneN("Progress Bar")
			progress_bar_alpha := tween.value(state.progress_bar_alpha_tween)
			progress_bar_pos_y := timer_center.y + TIMER_MIDDLE.y
			// Progress bar base
			BASE_HEIGHT: f32 : 2
			append_draw_command(
				state,
				Rectangle_Command {
					pos = {
						timer_center.x - timer_clock_size.x / 2,
						progress_bar_pos_y - BASE_HEIGHT / 2,
					},
					size = {timer_clock_size.x, BASE_HEIGHT},
					corner = 2,
					color = multiply_alpha(theme[.Progress], progress_bar_alpha),
				},
			)
			// Progress bar highlight
			remaining_time_fraction:= max(0, (f32(remaining) / f32(state.duration)))
			fill_color := lerp_colors(
				theme[.Progress_Inactive],
				theme[.Accent],
				tween.value(state.pause_progress_color_tween),
			)
			if remaining_time_fraction > 0 {
				HIGHLIGHT_HEIGHT: f32 : 3
				remaining_width := timer_clock_size.x * remaining_time_fraction
				horizontal_offset := timer_clock_size.x - remaining_width
				append_draw_command(
					state,
					Rectangle_Command {
						pos = {
							timer_center.x - timer_clock_size.x / 2 + horizontal_offset,
							progress_bar_pos_y - HIGHLIGHT_HEIGHT / 2,
						},
						size = {remaining_width, HIGHLIGHT_HEIGHT},
						corner = 4,
						color = multiply_alpha(fill_color, progress_bar_alpha),
					},
				)
			}
		}
		// Clock
		{
			tracy.ZoneN("Clock")
			timer_origin := timer_center - timer_clock_size / 2
			
			// First pass for
			if state.mode == .Edit {

				num_offset := f32(timer_number_rect.w)
				colon_offset := f32(timer_colon_rect.w)

				pen := timer_origin

				offset_map := [6]struct {
					id:                Edit_Focus_ID,
					horizontal_offset: f32,
				} {
					{.Edit_H1, 0},
					{.Edit_H0, num_offset},
					{.Edit_M1, num_offset * 2 + colon_offset},
					{.Edit_M0, num_offset * 3 + colon_offset},
					{.Edit_S1, num_offset * 4 + colon_offset * 2},
					{.Edit_S0, num_offset * 5 + colon_offset * 2},
				}
				number_rect_size := Vec2{f32(timer_number_rect.w), f32(timer_number_rect.h)}

				for element in offset_map {
					PADDING :: Vec2{1, 1}
					pen := timer_origin + {element.horizontal_offset, 0}

					signal := rectangle_button_signal(
						state^,
						state.focused,
						pen,
						number_rect_size,
						0,
						mouse,
						keyboard,
					)

					if signal == .Hovered || signal == .Click {
						append_draw_command(
							state,
							Rectangle_Command {
								pos = pen - PADDING,
								size = number_rect_size + PADDING * 2,
								corner = 4,
								color = multiply_alpha(theme[.Accent_Hover], .3),
							},
						)
					}
					if signal == .Click {
						app_set_focus(state, element.id, true)
					}
				}
			}

			// Edit mode selection
			draw_command_clock_selection(
				state,
				timer_origin,
				.Regular,
				state.focused,
				tween.value(state.edit_cursor_alpha_tween),
			)
			// Clock
			draw_command_clock(
				state,
				timer_origin,
				.Regular,
				formated_from_duration(remaining),
				theme[.Text_Primary],
			)
		}
		// Top Clock - Duration
		{
			tracy.ZoneN("Top Clock")
			top_clock_size, _, _ := measure_clock_size(.Header)
			draw_command_clock(
				state,
				{(state.window_size.x - top_clock_size.x) / 2, 8},
				.Header,
				formated_from_duration(state.duration),
				theme[.Text_Primary],
			)
		}
		// End time Clock
		{
			tracy.ZoneN("End Time Clock")
			end_time_clock_size, _, _ := measure_clock_size(.Secondary)
			draw_command_clock(
				state,
				{(state.window_size.x - end_time_clock_size.x) / 2, 28},
				.Secondary,
				formated_from_time(state.end_time),
				theme[.Text_Secondary],
			)
		}
		// Bottom buttons
		{
			tracy.ZoneN("Bottom Buttons")
			// Distance between both button centers
			BUTTONS_OFFSET_H :: 44
			BUTTONS_RADIUS :: 14
			OFFSET_FROM_WINDOW_BOTTOM :: 16
			// Translate horizontaly the buttons to center them depending if one or two buttons are visible
			bottom_buttons_offset_h := lerp_f32(
				-BUTTONS_OFFSET_H / 2,
				0,
				tween.value(state.button_centering_tween),
			)
			window_center_h := (state.window_size.x / 2)
			pause_button_center := Vec2 {
				window_center_h + bottom_buttons_offset_h,
				state.window_size.y - BUTTONS_RADIUS - OFFSET_FROM_WINDOW_BOTTOM,
			}
			reset_button_center := pause_button_center
			reset_button_center.x += BUTTONS_OFFSET_H

			// Pause button
			{
				signal := circle_button_signal(
					state^,
					.Play,
					pause_button_center,
					14,
					mouse,
					keyboard,
				) // TODO replace
				background := animated_color_from_signal(
					signal,
					theme[.Accent],
					theme[.Accent_Hover],
					theme[.Accent_Click],
					&state.pause_btn_color_tween,
				)
				if signal == .Click {
					app_timer_toggle(state)
				}
				append_draw_command(
					state,
					Circle_Command {
						pos = pause_button_center,
						radius = BUTTONS_RADIUS,
						color = background,
					},
				)
				if state.timer.running {
					append_draw_command(
						state,
						Atlas_Command {
							pause_button_center,
							{0.5, 0.5},
							.Header,
							.Pause,
							theme[.Background],
						},
					)
				} else {
					append_draw_command(
						state,
						Atlas_Command {
							pause_button_center,
							{0.45, 0.5},
							.Header,
							.Play,
							theme[.Background],
						},
					)
				}
				if state.focused == .Play && state.focus_visible {
					append_draw_command(
						state,
						Ring_Command {
							pos = pause_button_center,
							radius = BUTTONS_RADIUS + 2,
							thickness = 2,
							color = theme[.Background],
						},
					)
					append_draw_command(
						state,
						Ring_Command {
							pos = pause_button_center,
							radius = BUTTONS_RADIUS + 3,
							thickness = 1.5,
							color = theme[.Text_Primary],
						},
					)
				}
			}
			// Reset button
			{
				signal := circle_button_signal(
					state^,
					.Reset,
					reset_button_center,
					14,
					mouse,
					keyboard,
				)
				if state.mode == .Edit do signal = .None // Disable the reset button before the start of the countdown

				if signal == .Click {
					app_timer_pause(state)
					app_reset(state)
				}

				opacity := tween.value(state.reset_button_alpha_tween)
				outline := animated_color_from_signal(
					signal,
					theme[.Button_Outline],
					theme[.Button_Outline_Hover],
					theme[.Button_Outline_Click],
					&state.reset_btn_outl_tween,
				)
				outline = multiply_alpha(outline, opacity)
				background := animated_color_from_signal(
					signal,
					theme[.Button_Fill],
					theme[.Button_Fill_Hover],
					theme[.Button_Fill_Click],
					&state.reset_btn_fill_tween,
				)
				background = multiply_alpha(background, opacity)
				icon := animated_color_from_signal(
					signal,
					theme[.Button_Icon],
					theme[.Button_Icon_Hover],
					theme[.Button_Icon_Click],
					&state.reset_btn_icon_tween,
				)
				icon = multiply_alpha(icon, opacity)
				append_draw_command(
					state,
					Circle_Command {
						pos = reset_button_center,
						radius = BUTTONS_RADIUS,
						color = background,
					},
				)
				append_draw_command(
					state,
					Ring_Command {
						pos = reset_button_center,
						radius = BUTTONS_RADIUS + 1,
						thickness = 1,
						color = background,
					},
				)
				append_draw_command(
					state,
					Atlas_Command{reset_button_center, {0.5, 0.5}, .Header, .Reset, icon},
				)
				if state.focused == .Reset && state.focus_visible {
					append_draw_command(
						state,
						Ring_Command {
							pos = reset_button_center,
							radius = BUTTONS_RADIUS + 2,
							thickness = 2,
							color = theme[.Background],
						},
					)
					append_draw_command(
						state,
						Ring_Command {
							pos = reset_button_center,
							radius = BUTTONS_RADIUS + 3,
							thickness = 1.5,
							color = theme[.Text_Primary],
						},
					)
				}
			}
		}
	}
	// Theme changed icon
	{
		control_key_from_theme :: proc (theme: win.Theme) -> (key: Control_Key) {
			switch theme {
				case .System: 
					key = .System
				case .Light:
					key = .Light
				case .Dark:
					key = .Dark
			}
			return
		}
	
		append_draw_command(
			state,
			Atlas_Command {
				pos = {8, 4},
				align = {0.0, 0.0},
				font_size = .Header,
				key = control_key_from_theme(state.window_theme),
				color = multiply_alpha(theme[.Text_Primary], tween.value(state.theme_icon_tween)),
			},
		)
		append_draw_command(
			state,
			Atlas_Command {
				pos = {8, 4},
				align = {0.0, 0.0},
				font_size = .Header,
				key = .Save,
				color = multiply_alpha(theme[.Text_Primary], tween.value(state.save_icon_tween)),
			},
		)
	}

	// After the update, now update the state of the app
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
}

app_reset :: proc(state: ^App_State) {
	app_timer_reset(state)
	app_timer_set_duration(state, 0)
	state.mode = .Edit
	app_set_focus(state, .Edit_H1, true) // We want to focus the time edit or
}
