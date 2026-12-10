package main

import "core:bytes"
import "core:strconv"
import "core:time"
import "core:os"
import "core:strings"
import "core:fmt"
import "core:encoding/ini"

import "win"

////////////////////////////////////////////////////////////////////////////////
//// Settings

Settings :: struct {
	// Appearance
	theme:                  win.Theme,
	backdrop:               win.Backdrop,
	// Performance
	max_fps_when_unfocused: i64,
	// Audio
	volume:                 i64
}

// TODO: There is strings:concat that seems a bit cleaner to use rather that a full string builder
path_to_settings :: proc () -> string {
	roaming_path := os.get_env_alloc("APPDATA", context.temp_allocator)
	builder , error := strings.builder_make(context.temp_allocator)
	fmt.sbprintf(&builder, "%v/SablierTimer/settings.ini", roaming_path)
	return strings.to_string(builder)
}

path_to_presets :: proc () -> string {
	roaming_path := os.get_env_alloc("APPDATA", context.temp_allocator)
	builder , error := strings.builder_make(context.temp_allocator)
	fmt.sbprintf(&builder, "%v/SablierTimer/presets.ini", roaming_path)
	return strings.to_string(builder)
}

path_to_settings_directory :: proc () -> string {
	roaming_path := os.get_env_alloc("APPDATA", context.temp_allocator)
	builder , error := strings.builder_make(context.temp_allocator)
	fmt.sbprintf(&builder, "%v/SablierTimer/", roaming_path)
	return strings.to_string(builder)
}

load_settings :: proc(default_settings: Settings = {theme = .System, backdrop = .Mica, max_fps_when_unfocused = 30, volume = 100}) -> (settings: Settings, ok: bool) {
	settings = default_settings
	ok = true

	ini_map, error := ini.load_map_from_path(path_to_settings(), context.temp_allocator)

	if error == nil {
		{
			appearance_map := ini_map["Appearance"]
			theme := appearance_map["theme"]
			if theme == fmt.tprintf("%v", win.Theme.System) {
				settings.theme = win.Theme.System
			} else if theme == fmt.tprintf("%v", win.Theme.Light) {
				settings.theme = win.Theme.Light
			} else if theme == fmt.tprintf("%v", win.Theme.Dark) {
				settings.theme = win.Theme.Dark
			} else do ok = false

			backdrop := appearance_map["backdrop"]
			if backdrop == fmt.tprintf("%v", win.Backdrop.Auto) {
				settings.backdrop = win.Backdrop.Auto
			} else if backdrop == fmt.tprintf("%v", win.Backdrop.None) {
				settings.backdrop = win.Backdrop.None
			} else if backdrop == fmt.tprintf("%v", win.Backdrop.Mica) {
				settings.backdrop = win.Backdrop.Mica
			} else if backdrop == fmt.tprintf("%v", win.Backdrop.Acrylic) {
				settings.backdrop = win.Backdrop.Acrylic
			} else if backdrop == fmt.tprintf("%v", win.Backdrop.Tabbed) {
				settings.backdrop = win.Backdrop.Tabbed
			} else do ok = false
		}
		{
			performance_map := ini_map["Performance"]
			
			max_fps_when_unfocussed := performance_map["max_fps_when_unfocussed"]
			max_fps, parse_ok := strconv.parse_i64(max_fps_when_unfocussed)
			if max_fps == 0 do max_fps = max(1, default_settings.max_fps_when_unfocused)
			if parse_ok do settings.max_fps_when_unfocused = max_fps
			else do ok = false
		}
		{
			audio_map := ini_map["Audio"]
			
			audio_volume := audio_map["volume"]
			volume, parse_ok := strconv.parse_i64(audio_volume)
			volume = clamp(volume, 0, 100)
			if parse_ok do settings.volume = volume
			else do ok = false
		}
	} else do ok = false;

	return settings, ok
}

save_settings :: proc(settings: Settings) {
	builder, error := strings.builder_make(context.temp_allocator)

	fmt.sbprint(&builder, "; Settings file for Sablier\n\n")
	fmt.sbprintln(&builder, "[Appearance]")
	fmt.sbprintfln(&builder, "theme=%v", settings.theme)
	fmt.sbprintfln(&builder, "backdrop=%v", settings.backdrop)
	
	fmt.sbprintln(&builder, "\n[Performance]")
	fmt.sbprintfln(&builder, "max_fps_when_unfocussed=%v", settings.max_fps_when_unfocused)
	
	fmt.sbprintln(&builder, "\n[Audio]")
	fmt.sbprintfln(&builder, "volume=%v", clamp(settings.volume, 0, 100))

	os.make_directory_all(os.dir(path_to_settings_directory()))
	file_error := os.write_entire_file_from_string(path_to_settings(), strings.to_string(builder))
}

Presets :: struct {
	duration_1: time.Duration,
	duration_2: time.Duration,
	duration_3: time.Duration,
	duration_4: time.Duration,
	duration_5: time.Duration,
	duration_6: time.Duration,
	duration_7: time.Duration,
	duration_8: time.Duration,
}

load_presets :: proc () -> (presets: Presets, ok: bool) {
	ok = true
	ini_map, error := ini.load_map_from_path(path_to_presets(), context.temp_allocator)

	parse_duration :: proc(s: string) -> (duration: time.Duration, ok: bool) {
		duration_string := strings.trim_left_space(s)
		if duration_string == "" do return {}, false

		// Check that the formatting is correct
		is_digit :: proc (r: u8) -> bool {return '0' <= r && r <= '9'};
		h1 := duration_string[0]; if !is_digit(h1) do return {}, false
		h0 := duration_string[1]; if !is_digit(h0) do return {}, false
		c1 := duration_string[2]; if c1 != ':' do return {}, false
		m1 := duration_string[3]; if !is_digit(m1) do return {}, false
		m0 := duration_string[4]; if !is_digit(m0) do return {}, false
		c2 := duration_string[5]; if c2 != ':' do return {}, false
		s1 := duration_string[6]; if !is_digit(s1) do return {}, false
		s0 := duration_string[7]; if !is_digit(s0) do return {}, false

		// Calculate the duration
		what_digit :: proc (r: u8) -> u8 {return r - '0'};

		duration += time.Duration(what_digit(h1) * 10) * HOUR
		duration += time.Duration(what_digit(h0)     ) * HOUR
		duration += time.Duration(what_digit(m1) * 10) * MINUTE
		duration += time.Duration(what_digit(m0)     ) * MINUTE
		duration += time.Duration(what_digit(s1) * 10) * SECOND
		duration += time.Duration(what_digit(s0)     ) * SECOND

		return duration, true
	}

	if error == nil {
		appearance_map := ini_map["Durations"]
		d1, d1_ok := parse_duration(appearance_map["f1"])
		d2, d2_ok := parse_duration(appearance_map["f2"])
		d3, d3_ok := parse_duration(appearance_map["f3"])
		d4, d4_ok := parse_duration(appearance_map["f4"])
		d5, d5_ok := parse_duration(appearance_map["f5"])
		d6, d6_ok := parse_duration(appearance_map["f6"])
		d7, d7_ok := parse_duration(appearance_map["f7"])
		d8, d8_ok := parse_duration(appearance_map["f8"])
		if d1_ok do presets.duration_1 = d1
		if d2_ok do presets.duration_2 = d2
		if d3_ok do presets.duration_3 = d3
		if d4_ok do presets.duration_4 = d4
		if d5_ok do presets.duration_5 = d5
		if d6_ok do presets.duration_6 = d6
		if d7_ok do presets.duration_7 = d7
		if d8_ok do presets.duration_8 = d8
	} else do ok = false

	return
}

save_presets :: proc(presets: Presets) {
	builder, error := strings.builder_make(context.temp_allocator)

	fmt.sbprint(&builder, "; Presets file for Sablier\n\n")
	fmt.sbprintln(&builder, "[Durations]")

	format_duration :: proc(duration: time.Duration) -> string {
		builder, error := strings.builder_make(context.temp_allocator)
		formated := formated_from_duration(duration)
		fmt.sbprintf(&builder, "%v%v:%v%v:%v%v",
			number_from_key(formated.h1),
			number_from_key(formated.h0),
			number_from_key(formated.m1),
			number_from_key(formated.m0),
			number_from_key(formated.s1),
			number_from_key(formated.s0),
		)
		return strings.to_string(builder)
	}

	fmt.sbprintfln(&builder, "f1=%v", format_duration(presets.duration_1))
	fmt.sbprintfln(&builder, "f2=%v", format_duration(presets.duration_2))
	fmt.sbprintfln(&builder, "f3=%v", format_duration(presets.duration_3))
	fmt.sbprintfln(&builder, "f4=%v", format_duration(presets.duration_4))
	fmt.sbprintfln(&builder, "f5=%v", format_duration(presets.duration_5))
	fmt.sbprintfln(&builder, "f6=%v", format_duration(presets.duration_6))
	fmt.sbprintfln(&builder, "f7=%v", format_duration(presets.duration_7))
	fmt.sbprintfln(&builder, "f8=%v", format_duration(presets.duration_8))

	os.make_directory_all(os.dir(path_to_settings_directory()))
	file_error := os.write_entire_file_from_string(path_to_presets(), strings.to_string(builder))
}

path_to_user_manual :: proc () -> string {
	roaming_path := os.get_env_alloc("APPDATA", context.temp_allocator)
	builder , error := strings.builder_make(context.temp_allocator)
	fmt.sbprintf(&builder, "%v/SablierTimer/using_sablier.md", roaming_path)
	return strings.to_string(builder)
}

create_user_manual_if_non_existant :: proc() {
	os.make_directory_all(os.dir(path_to_settings_directory()))
	user_manual_path := path_to_user_manual()
	
	user_manual_text := #load("../res/using_sablier.md")
	
	should_create_file := true

	if os.is_file(user_manual_path) {
		existing_user_manual_text, read_error := os.read_entire_file(user_manual_path, context.temp_allocator)
		if read_error != nil {
			if bytes.equal(user_manual_text, existing_user_manual_text) do should_create_file = false
		}
	}

	if should_create_file {
		_ = os.write_entire_file_from_bytes(user_manual_path, #load("../res/using_sablier.md"))
	}
}