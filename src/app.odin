package main

import "core:time"
import "vendor:stb/easy_font"

Mode :: enum {
	Edit,
	CountDown,
	Over,
}

App_State :: struct {
	// Time
	duration: time.Duration,
	timer:    time.Stopwatch,

	mode: Mode,

	end_time: time.Time
}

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

app_update_end_time :: proc(state: ^App_State){
	state.end_time = time.time_add(time.now(), app_remaining_time(state))
}

app_update :: proc(state: ^App_State) {
	if state.mode == .Edit {
		if state.timer.running do state.mode = .CountDown
	}
	
	if state.mode != .Edit{
		state.mode = .Over if app_remaining_time(state) < 0 else .CountDown
	}

	if state.mode == .CountDown {
		app_update_end_time(state)
	}
}

app_reset :: proc(state: ^App_State) {
	app_timer_reset(state)
	app_timer_set_duration(state, 0)
	state.mode = .Edit
}