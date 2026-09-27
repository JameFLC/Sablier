#+feature dynamic-literals

package main

import rl "vendor:raylib"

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
}

Sprite_Key :: union {
	Number_Key,
	Symbol_Key,
	Control_Key
}

Font_Size :: enum {
	Regular,
	Header,	
	Secondary,
}

Font_Map :: map[Sprite_Key]Texture_Rect

Atlas_MetaData :: struct {
	font_16: Font_Map,
	font_36: Font_Map,
	font_12: Font_Map,
}

Atlas :: struct {
	using metadata: Atlas_MetaData,
	texture: rl.Texture,
}

make_atlas :: proc() -> Atlas {
	result := Atlas {
		font_16 = {
			.Zero = {x = 0, y = 0, w = 10, h = 16},
			.One = {x = 10, y = 0, w = 10, h = 16},
			.Two = {x = 20, y = 0, w = 10, h = 16},
			.Three = {x = 30, y = 0, w = 10, h = 16},
			.Four = {x = 40, y = 0, w = 10, h = 16},
			.Five = {x = 50, y = 0, w = 10, h = 16},
			.Six = {x = 60, y = 0, w = 10, h = 16},
			.Seven = {x = 70, y = 0, w = 10, h = 16},
			.Eight = {x = 80, y = 0, w = 10, h = 16},
			.Nine = {x = 90, y = 0, w = 10, h = 16},
			.Colon = {x = 100, y = 0, w = 4, h = 16},
			.Minus = {x = 104, y = 0, w = 8, h = 16},
			// Icons
			.Play = {x = 112, y = 0, w = 16, h = 16},
			.Pause = {x = 128, y = 0, w = 16, h = 16},
			.Reset = {x = 144, y = 0, w = 16, h = 16},
			.Close = {x = 160, y = 0, w = 16, h = 16},
			.Minimize = {x = 176, y = 0, w = 16, h = 16},
		},
		font_36 = {
			.Zero = {x = 0, y = 16, w = 20, h = 30},
			.One = {x = 20, y = 16, w = 20, h = 30},
			.Two = {x = 40, y = 16, w = 20, h = 30},
			.Three = {x = 60, y = 16, w = 20, h = 30},
			.Four = {x = 80, y = 16, w = 20, h = 30},
			.Five = {x = 100, y = 16, w = 20, h = 30},
			.Six = {x = 120, y = 16, w = 20, h = 30},
			.Seven = {x = 140, y = 16, w = 20, h = 30},
			.Eight = {x = 160, y = 16, w = 20, h = 30},
			.Nine = {x = 180, y = 16, w = 20, h = 30},
			.Colon = {x = 200, y = 16, w = 10, h = 30},
			.Minus = {x = 210, y = 16, w = 14, h = 30},
		},
		font_12 = {
			.Zero = {x = 0, y = 46, w = 8, h = 13},
			.One = {x = 8, y = 46, w = 8, h = 13},
			.Two = {x = 16, y = 46, w = 8, h = 13},
			.Three = {x = 24, y = 46, w = 8, h = 13},
			.Four = {x = 32, y = 46, w = 8, h = 13},
			.Five = {x = 40, y = 46, w = 8, h = 13},
			.Six = {x = 48, y = 46, w = 8, h = 13},
			.Seven = {x = 56, y = 46, w = 8, h = 13},
			.Eight = {x = 64, y = 46, w = 8, h = 13},
			.Nine = {x = 72, y = 46, w = 8, h = 13},
			.Colon = {x = 80, y = 46, w = 2, h = 13},
			.Minus = {x = 82, y = 46, w = 6, h = 13},
		},
		texture = rl.LoadTexture("./res/atlas.png"),
	}

	return result
}

get_font_from_size :: proc(atlas_data: Atlas_MetaData, font_size: Font_Size) -> (font_map: Font_Map) {
	switch font_size {
	case .Regular:
		font_map = atlas_data.font_36
	case .Header:
		font_map = atlas_data.font_16
	case .Secondary:
		font_map = atlas_data.font_12
	}
	return
}

get_atlas_sprite :: proc(
	atlas: Atlas,
	font_size: Font_Size,
	key: Sprite_Key,
) -> (
	sprite_rect: Texture_Rect,
	ok: bool,
) {
	font_map := get_font_from_size(atlas, font_size)

	sprite_rect, ok = font_map[key]
	return
}

clamp_number_key :: proc(key, max: Number_Key) -> (result: Number_Key) {
	result = key
	if max < key do result = max
	return
}