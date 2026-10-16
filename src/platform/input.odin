package platform

Vec2 :: [2]f32

Key_State :: enum {
	Down,
	Click,
	//...
}
Key_States :: bit_set[Key_State]


Mouse_State :: struct {
	pos:         Vec2,
	button_left: Key_States,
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
	Nine
}
Keyboard_Commands :: [Keyboard_Command]Key_States