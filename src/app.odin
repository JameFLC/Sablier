package main

import "core:time"
import "vendor:stb/easy_font"


App_State :: struct {
	// Time
	duration: time.Duration,
	timer:    time.Stopwatch,
}

app_timer_reset :: proc(state: ^App_State, duration: time.Duration) {
	time.stopwatch_reset(&state.timer)
	state.duration = duration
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

app_end_time :: proc(state: ^App_State) -> time.Time {
	return time.time_add(time.now(), app_remaining_time(state))
}
