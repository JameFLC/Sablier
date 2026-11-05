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
}
Keyboard :: [Keyboard_Command]Key_States

is_key_down :: proc(key: i32) -> bool {
	bits := transmute(u16)win32.GetKeyState(key)
	is_down := bits & (1 << 15) != 0
	return is_down
}

is_key_toggled :: proc(key: i32) -> bool {
	bits := transmute(u16)win32.GetKeyState(key)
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