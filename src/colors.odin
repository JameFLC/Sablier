package main

Theme_Key :: enum {
    Background,

    Text_Primary,
    Text_Secondary,

    Accent,
    Accent_Hover,
    Accent_Click,

    Progress,
    Progress_Inactive,

    Button_Fill,
    Button_Fill_Hover,
    Button_Fill_Click,

    Button_Outline,
    Button_Outline_Hover,
    Button_Outline_Click,
        
    Button_Icon,
    Button_Icon_Hover,
    Button_Icon_Click,

    Gradient_Top,
    Gradient_Bottom,
    Sand_Color,

    Edit_Background,
    Edit_Outline,
}

Theme :: [Theme_Key]Color

DARK_THEME :: Theme {
    .Background           = Color{32, 32, 32, 255},

    .Text_Primary         = Color{255, 255, 255, 255},
    .Text_Secondary       = Color{255, 255, 255, 150},

    .Accent               = Color{255, 216, 145, 255},
    .Accent_Hover         = Color{219, 186, 125, 255},
    .Accent_Click         = Color{184, 159, 113, 255},

    .Progress             = Color{76, 76, 76, 255},
    .Progress_Inactive    = Color{145, 145, 145, 255},

    .Button_Fill          = Color{59, 59, 59, 255},
    .Button_Fill_Hover    = Color{71, 71, 71, 255},
    .Button_Fill_Click    = Color{58, 58, 58, 255},

    .Button_Outline       = Color{68, 68, 68, 255},
    .Button_Outline_Hover = Color{87, 87, 87, 255},
    .Button_Outline_Click = Color{67, 67, 67, 255},

    .Button_Icon          = Color{145, 145, 145, 255},
    .Button_Icon_Hover    = Color{161, 161, 161, 255},
    .Button_Icon_Click    = Color{115, 115, 115, 255},

    .Gradient_Top         = Color{255, 216, 145, 0},
    .Gradient_Bottom      = Color{255, 253, 218, 100},
    .Sand_Color           = Color{255, 189, 108, 20},

    .Edit_Background      = Color{0, 0, 0, 60},
    .Edit_Outline         = Color{255, 255, 255, 40},
}

LIGHT_THEME :: Theme {
    .Background           = Color{249, 249, 249, 255},

    .Text_Primary         = Color{23, 23, 23, 255},
    .Text_Secondary       = Color{92, 92, 92, 255},

    .Accent               = Color{200, 146, 9, 255},
    .Accent_Hover         = Color{180, 130, 4, 255},
    .Accent_Click         = Color{161, 119, 12, 255},

    .Progress             = Color{138, 138, 138, 255},
    .Progress_Inactive    = Color{145, 145, 145, 255},

    .Button_Fill          = Color{255, 255, 255, 255},
    .Button_Fill_Hover    = Color{250, 250, 250, 255},
    .Button_Fill_Click    = Color{237, 237, 237, 255},

    .Button_Outline       = Color{212, 212, 212, 255},
    .Button_Outline_Hover = Color{208, 208, 208, 255},
    .Button_Outline_Click = Color{200, 200, 200, 255},

    .Button_Icon          = Color{170, 170, 170, 255},
    .Button_Icon_Hover    = Color{180, 180, 180, 255},
    .Button_Icon_Click    = Color{180, 180, 180, 255},

    .Gradient_Top         = Color{255, 216, 145, 0},
    .Gradient_Bottom      = Color{200, 146, 9, 100},
    .Sand_Color           = Color{180, 130, 4, 70},

    .Edit_Background      = Color{255, 255, 255, 40},
    .Edit_Outline         = Color{0, 0, 0, 25},
}

// Debug colors
_RED   :: Color{255,   0,   0, 255}
_GREEN :: Color{  0, 255,   0, 255}
_BLUE  :: Color{  0,   0, 255, 255}

_YELLOW  :: Color{255, 255,   0, 255}
_CYAN    :: Color{  0, 255, 255, 255}
_MAGENTA :: Color{255,   0, 255, 255}

_WHITE :: Color{255, 255, 255, 255}
_BLACK :: Color{  0,   0,   0, 255}

set_alpha :: proc(color: Color, a: u8) -> Color {
	color := color
	color.a = a
	return color
}

multiply_alpha :: proc(color: Color, a: f32) -> Color {
	color := color
	color.a = u8((a * f32(color.a) / 255) * 255)
	return color
}

lerp_colors :: proc (a, b: Color, t: $E) -> (x: Color) {
	x.r = cast(u8)(f32(a.r) * (1 - t) + f32(b.r) * t)
	x.g = cast(u8)(f32(a.g) * (1 - t) + f32(b.g) * t)
	x.b = cast(u8)(f32(a.b) * (1 - t) + f32(b.b) * t)
	x.a = cast(u8)(f32(a.a) * (1 - t) + f32(b.a) * t)
	return
}

lerp_themes :: proc(a, b: Theme, t: f32) -> (result: Theme) {
    for a_color, key in a {
        b_color := b[key]
        result[key] = lerp_colors(a_color, b_color, t)
    }
    return
}

























