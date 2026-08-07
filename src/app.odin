package main

import "core:time"

////////////////////////////////////////////////////////////////////////////////
//// Types

Mode :: enum {
	Edit,
	CountDown,
	Over,
}

// List of focusable "widgets"
Focus_ID :: enum {
	Edit_H1, // _x:xx:xx
	Edit_H0, // x_:xx:xx
	Edit_M1, // xx:_x:xx
	Edit_M0, // xx:x_:xx
	Edit_S1, // xx:xx:_x
	Edit_S0, // xx:xx:x_
	Play, // Play/Pause button
	Reset, // Reset Button
}

// Relative focus commands
Relative_Focus :: enum {
	Previous, // Previous "widget"
	Current, // NOOP equivalent
	Next, // Next "widget"
}

// Focus commands that can be either absolute or relative
Focus_Command :: union {
	Focus_ID,
	Relative_Focus,
}

App_State :: struct {
	// Time
	duration:      time.Duration,
	timer:         time.Stopwatch,
	mode:          Mode,

	// App state
	end_time:      time.Time, //     Projected or actual time the timer will end
	focused:         Focus_ID, //         Which "widget" is focused
	focus_visible: bool, //          Should the focused "widget" display its focused state
	
	focus_command: Focus_Command, // Command to take into account on the next udpate cycle
	focus_visibility_command : bool // Visibility to take into account on the nest update cycle

	// Would be nice to be able to save presets with something like shift+[1..0] and set the presets with alt+[1..0]
}

////////////////////////////////////////////////////////////////////////////////
//// Timer functions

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

////////////////////////////////////////////////////////////////////////////////
//// UI functions

app_set_focus :: proc(state: ^App_State, command: Focus_Command, focus_visible: bool) {
	state.focus_command = command
	state.focus_visibility_command = focus_visible
}

////////////////////////////////////////////////////////////////////////////////
//// General functions

app_update :: proc(state: ^App_State) {
	if state.mode == .Edit {
		if state.timer.running do state.mode = .CountDown
	}

	if state.mode != .Edit {
		state.mode = .Over if app_remaining_time(state) < 0 else .CountDown
	}

	if state.mode == .CountDown {
		app_update_end_time(state)
	}

	if state.focus_command != Relative_Focus.Current {
		Nav_Node :: struct {
			current, next, previous: Focus_ID,
		}

		edit_mode_nav_map := []Nav_Node {
			{current = .Edit_H1, next = .Edit_H0, previous = .Reset},
			{current = .Edit_H0, next = .Edit_M1, previous = .Edit_H1},
			{current = .Edit_M1, next = .Edit_M0, previous = .Edit_H0},
			{current = .Edit_M0, next = .Edit_S1, previous = .Edit_M1},
			{current = .Edit_S1, next = .Edit_S0, previous = .Edit_M0},
			{current = .Edit_S0, next = .Play, previous = .Edit_S1},
			{current = .Play, next = .Reset, previous = .Edit_S0},
			{current = .Reset, next = .Edit_H1, previous = .Play},
		}
		edit_default_focus := Focus_ID.Edit_H1

		countdown_mode_nav_map := []Nav_Node {
			{current = .Play, next = .Reset, previous = .Reset},
			{current = .Reset, next = .Play, previous = .Play},
		}
		countdown_default_focus := Focus_ID.Play

		search_in_map :: proc(nav_map: []Nav_Node, focus: Focus_ID) -> (result: Nav_Node, ok: bool) {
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
		case Focus_ID:
			{
				state.focused = c
			}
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