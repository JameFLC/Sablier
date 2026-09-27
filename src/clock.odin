package main

import "core:time"
import "core:time/timezone"

Formated_Timer :: struct {
	h1, h0, m1, m0, s1, s0: Number_Key,
	is_negative:            bool,
}

key_from_number :: proc(number: int) -> Number_Key {
	assert(0 <= number && number <= 9)
	if number == 0 do return .Zero
	if number == 1 do return .One
	if number == 2 do return .Two
	if number == 3 do return .Three
	if number == 4 do return .Four
	if number == 5 do return .Five
	if number == 6 do return .Six
	if number == 7 do return .Seven
	if number == 8 do return .Eight
	if number == 9 do return .Nine
	return nil // This should never happend
}

number_from_key :: proc(key: Number_Key) -> int {
	switch key {
	case .Zero:
		return 0
	case .One:
		return 1
	case .Two:
		return 2
	case .Three:
		return 3
	case .Four:
		return 4
	case .Five:
		return 5
	case .Six:
		return 6
	case .Seven:
		return 7
	case .Eight:
		return 8
	case .Nine:
		return 9
	}
	assert(false, "This should not happend")
	return -1
}

get_formated_number :: proc(number: int) -> (k1, k0: Number_Key) {
	assert(0 <= number && number <= 99)
	k1 = key_from_number(number % 10)
	k0 = key_from_number(number / 10)
	return
}

formated_from_duration :: proc(duration: time.Duration) -> (result: Formated_Timer) {
	result.is_negative = duration < 0
	seconds_remaining := abs(duration / time.Second)

	h := (seconds_remaining / 3600)
	m := ((seconds_remaining - (h * 3600)) / 60)
	s := (seconds_remaining - (h * 3600) - (m * 60))

	result.h0, result.h1 = get_formated_number(int(h))
	result.m0, result.m1 = get_formated_number(int(m))
	result.s0, result.s1 = get_formated_number(int(s))
	return
}

duration_from_formated :: proc(formated: Formated_Timer) -> (result: time.Duration) {
	result += time.Duration(number_from_key(formated.h1) * 10) * HOUR
	result += time.Duration(number_from_key(formated.h0)) * HOUR
	result += time.Duration(number_from_key(formated.m1) * 10) * MINUTE
	result += time.Duration(number_from_key(formated.m0)) * MINUTE
	result += time.Duration(number_from_key(formated.s1) * 10) * SECOND
	result += time.Duration(number_from_key(formated.s0)) * SECOND
	return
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