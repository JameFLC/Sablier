package main

Texture_Rect :: struct {
	x, y, w, h: i32,
}

Number_Key :: enum {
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

Symbol_Key :: enum {
	Colon,
	Minus,
}

Control_Key :: enum {
	Play,
	Pause,
	Reset,
	Close,
	Minimize,
	Light,
	Dark,
	System,
	Save
}

Sprite_Key :: union {
	Number_Key,
	Symbol_Key,
	Control_Key,
}

Font_Size :: enum {
	Regular,
	Header,
	Secondary,
}

font_16_coordinates :: proc(key: Sprite_Key) -> (rect: Texture_Rect, ok: bool) {
	switch k in key {
	case Number_Key:
		coordinates := [Number_Key]Texture_Rect {
			.Zero  = {x =  0, y = 0, w = 10, h = 16},
			.One   = {x = 10, y = 0, w = 10, h = 16},
			.Two   = {x = 20, y = 0, w = 10, h = 16},
			.Three = {x = 30, y = 0, w = 10, h = 16},
			.Four  = {x = 40, y = 0, w = 10, h = 16},
			.Five  = {x = 50, y = 0, w = 10, h = 16},
			.Six   = {x = 60, y = 0, w = 10, h = 16},
			.Seven = {x = 70, y = 0, w = 10, h = 16},
			.Eight = {x = 80, y = 0, w = 10, h = 16},
			.Nine  = {x = 90, y = 0, w = 10, h = 16},
		}
		rect = coordinates[k]
	case Symbol_Key:
		coordinates := [Symbol_Key]Texture_Rect {
			.Colon = {x = 100, y = 0, w = 4, h = 16},
			.Minus = {x = 104, y = 0, w = 8, h = 16},
		}
		rect = coordinates[k]
	case Control_Key:
		coordinates := [Control_Key]Texture_Rect {
			.Play     = {x = 112, y = 0, w = 16, h = 16},
			.Pause    = {x = 128, y = 0, w = 16, h = 16},
			.Reset    = {x = 144, y = 0, w = 16, h = 16},
			.Close    = {x = 160, y = 0, w = 16, h = 16},
			.Minimize = {x = 176, y = 0, w = 16, h = 16},
			.Light    = {x = 192, y = 0, w = 16, h = 16},
			.Dark     = {x = 208, y = 0, w = 16, h = 16},
			.System   = {x = 224, y = 0, w = 16, h = 16},
			.Save     = {x = 240, y = 0, w = 16, h = 16},
		}
		rect = coordinates[k]
	}
	return rect, true
}

font_12_coordinates :: proc(key: Sprite_Key) -> (rect: Texture_Rect, ok: bool) {
	switch k in key {
	case Number_Key:
		coordinates := [Number_Key]Texture_Rect {
			.Zero  = {x =  0, y = 46, w = 8, h = 13},
			.One   = {x =  8, y = 46, w = 8, h = 13},
			.Two   = {x = 16, y = 46, w = 8, h = 13},
			.Three = {x = 24, y = 46, w = 8, h = 13},
			.Four  = {x = 32, y = 46, w = 8, h = 13},
			.Five  = {x = 40, y = 46, w = 8, h = 13},
			.Six   = {x = 48, y = 46, w = 8, h = 13},
			.Seven = {x = 56, y = 46, w = 8, h = 13},
			.Eight = {x = 64, y = 46, w = 8, h = 13},
			.Nine  = {x = 72, y = 46, w = 8, h = 13},
		}
		rect = coordinates[k]
	case Symbol_Key:
		coordinates := [Symbol_Key]Texture_Rect {
			.Colon = {x = 80, y = 46, w = 2, h = 13},
			.Minus = {x = 82, y = 46, w = 6, h = 13},
		}
		rect = coordinates[k]
	case Control_Key:
		return {}, false
	}
	return rect, true
}

font_36_coordinates :: proc(key: Sprite_Key) -> (rect: Texture_Rect, ok: bool) {
	switch k in key {
	case Number_Key:
		coordinates := [Number_Key]Texture_Rect {
			.Zero  = {x =   0, y = 16, w = 20, h = 30},
			.One   = {x =  20, y = 16, w = 20, h = 30},
			.Two   = {x =  40, y = 16, w = 20, h = 30},
			.Three = {x =  60, y = 16, w = 20, h = 30},
			.Four  = {x =  80, y = 16, w = 20, h = 30},
			.Five  = {x = 100, y = 16, w = 20, h = 30},
			.Six   = {x = 120, y = 16, w = 20, h = 30},
			.Seven = {x = 140, y = 16, w = 20, h = 30},
			.Eight = {x = 160, y = 16, w = 20, h = 30},
			.Nine  = {x = 180, y = 16, w = 20, h = 30},
		}
		rect = coordinates[k]
	case Symbol_Key:
		coordinates := [Symbol_Key]Texture_Rect {
			.Colon = {x = 200, y = 16, w = 10, h = 30},
			.Minus = {x = 210, y = 16, w = 14, h = 30},
		}
		rect = coordinates[k]
	case Control_Key:
		return {}, false
	}
	return rect, true
}

atlas_sprite :: proc(font_size: Font_Size, key: Sprite_Key) -> (sprite_rect: Texture_Rect) {
	ok: bool
	switch font_size {
	case .Regular:
		sprite_rect, ok = font_36_coordinates(key)
	case .Header:
		sprite_rect, ok = font_16_coordinates(key)
	case .Secondary:
		sprite_rect, ok = font_12_coordinates(key)
	}

	assert(ok)
	return
}

clamp_number_key :: proc(key, max: Number_Key) -> (result: Number_Key) {
	result = key
	if max < key do result = max
	return
}

next_number_key :: proc(key, max: Number_Key) -> (result: Number_Key) {
	return Number_Key((int(key) + 1) %% (int(max) + 1))
}

previous_number_key :: proc(key, max: Number_Key) -> (result: Number_Key) {
	return Number_Key((int(key) - 1) %% (int(max) + 1))
}