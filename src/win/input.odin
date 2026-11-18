package win

import win32 "core:sys/windows"

Key_State :: enum {
	Down,
	Click,
	//...
}
Key_States :: bit_set[Key_State]

Mouse :: struct {
	pos:          Vec2i,
	button_left:  Key_States,
	button_right: Key_States,
}

Keyboard_Command :: enum {
	Shift,
	Ctrl,
	Tab,
	Left,
	Right,
	Up,
	Down,
	////////////////
	Enter,
	Space,
	R,
	Back,
	////////////////
	Zero,
	One,
	Two,
	Three,
	Four,
	Five,
	Six,
	Seven,
	Eight,
	Nine,
	////////////////
	F1,
	F2,
	F3,
	F4,
	F5,
	F6,
	F7,
	F8,
}
Keyboard :: [Keyboard_Command]Key_States

get_key_state :: proc(hwnd: win32.HWND, key: i32) -> u16 {
	if win32.GetForegroundWindow() == hwnd do return transmute(u16)win32.GetKeyState(key)
	return 0
}

is_key_down :: proc(hwnd: win32.HWND, key: i32) -> bool {
	bits := get_key_state(hwnd, key)
	is_down := bits & (1 << 15) != 0
	return is_down
}

is_key_toggled :: proc(hwnd: win32.HWND, key: i32) -> bool {
	bits := get_key_state(hwnd, key)
	is_toggled := bits & (1) != 0
	return is_toggled
}

set_key :: proc(key: ^Key_States, is_down: bool) {
	if is_down {
		was_down := .Down in key
		if was_down do key^ -= {.Click}
		else do key^ += {.Click}
		key^ += {.Down}
	} else {
		key^ = {}
	}
}
