package dwm

import "base:runtime"
import "core:image/png"
import "core:strings"
import win "core:sys/windows"
import "core:unicode/utf16"

Theme :: enum i32 {
	System,
	Light,
	Dark,
}

Backdrop :: enum i32 {
	Auto    = 0, // DWMSBT_AUTO
	None    = 1, // DWMSBT_NONE            - no material
	Mica    = 2, // DWMSBT_MAINWINDOW      - Mica
	Acrylic = 3, // DWMSBT_TRANSIENTWINDOW - Desktop Acrylic
	Tabbed  = 4, // DWMSBT_TABBEDWINDOW    - Alt Mica
}

Window :: struct {
	hwnd:                 win.HWND,
	extend_into_titlebar: bool,
	theme:                Theme,
	backdrop:             Backdrop,
	renderer:             Renderer,
	texture:              Texture_2D,
}

make_window :: proc(instance: win.HINSTANCE) -> (window: ^Window, ok: bool) {
	win.SetProcessDpiAwarenessContext(win.DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2)
	
	window = new(Window)

	wc := win.WNDCLASSEXW {
		cbSize        = size_of(win.WNDCLASSEXW),
		// style = {},
		lpfnWndProc   = window_proc,
		// cbClsExtra = {},
		// cbWndExtra = {},
		hInstance     = instance,
		// hIcon = {},
		hCursor       = win.LoadCursorA(nil, win.IDC_ARROW),
		// hbrBackground = {},
		// lpszMenuName = {},
		lpszClassName = "DWMDXWindowClass",
		// hIconSm = {},
	}
	if win.RegisterClassExW(&wc) == 0 do return

	win.CreateWindowExW(
		win.WS_EX_NOREDIRECTIONBITMAP,
		wc.lpszClassName,
		"DWMWindow",
		win.WS_OVERLAPPEDWINDOW,
		win.CW_USEDEFAULT,
		win.CW_USEDEFAULT,
		400,
		300,
		nil,
		nil,
		instance,
		window,
	)

	if window.hwnd == nil do return

	ok = true
	return
}

window_proc :: proc "stdcall" (
	hwnd: win.HWND,
	msg: win.UINT,
	w_param: win.WPARAM,
	l_param: win.LPARAM,
) -> win.LRESULT {
	context = runtime.default_context()

	window := cast(^Window)uintptr(win.GetWindowLongPtrW(hwnd, win.GWLP_USERDATA))

	switch msg {
	case win.WM_NCCREATE:
		{
			cs := cast(^win.CREATESTRUCTW)uintptr(l_param)
			window = cast(^Window)cs.lpCreateParams
			window.hwnd = hwnd
			window.backdrop = .Mica
			window.theme = .System
			win.SetWindowLongPtrW(hwnd, win.GWLP_USERDATA, cast(win.LONG_PTR)uintptr(window))
			return 1
		}
	case win.WM_CREATE:
		{
			rect: win.RECT; win.GetClientRect(window.hwnd, &rect)
			if init_renderer(window, uint(rect.right), uint(rect.bottom)) do place_renderer(window)

			corner_pref := win.DWM_WINDOW_CORNER_PREFERENCE.DEFAULT
			win.DwmSetWindowAttribute(
				hwnd,
				u32(win.DWMWINDOWATTRIBUTE.DWMWA_WINDOW_CORNER_PREFERENCE),
				&corner_pref,
				size_of(corner_pref),
			)

			apply_theme(window)
			apply_backdrop(window)
			recalculate_size(hwnd)

			img, err := png.load("D:/SynologyDrive/Photos/Randoom/Brainless Cat.png", {.return_metadata})
			defer png.destroy(img)

			window.texture, _ = upload_bitmap_to_gpu(&window.renderer, img)
		}
	case win.WM_NCCALCSIZE:
		{
			if !window.extend_into_titlebar do return win.DefWindowProcW(hwnd, msg, w_param, l_param)

			dpi := win.GetDpiForWindow(hwnd)
			frame: struct {
				x, y: i32,
			} = {
				x = win.GetSystemMetricsForDpi(win.SM_CXFRAME, dpi),
				y = win.GetSystemMetricsForDpi(win.SM_CYFRAME, dpi),
			}
			padding := win.GetSystemMetricsForDpi(win.SM_CXPADDEDBORDER, dpi)
			params := cast(^win.NCCALCSIZE_PARAMS)uintptr(l_param)
			client := &params.rgrc[0]
			client.left += frame.x + padding
			client.right -= frame.x + padding
			client.bottom -= frame.y + padding

			if is_window_maximized(hwnd) do client.top += frame.y + padding

			return 0
		}
	case win.WM_NCHITTEST:
		{
			hit := win.DefWindowProcW(hwnd, msg, w_param, l_param)
			if !window.extend_into_titlebar do return hit

			switch hit {
			case win.HTNOWHERE:
				fallthrough
			case win.HTLEFT:
				fallthrough
			case win.HTRIGHT:
				fallthrough
			case win.HTTOPLEFT:
				fallthrough
			case win.HTTOP:
				fallthrough
			case win.HTTOPRIGHT:
				fallthrough
			case win.HTBOTTOMLEFT:
				fallthrough
			case win.HTBOTTOM:
				fallthrough
			case win.HTBOTTOMRIGHT:
				return hit
			}

			cursor_in_screen := win.POINT {
				x = win.GET_X_LPARAM(l_param),
				y = win.GET_Y_LPARAM(l_param),
			}
			cursor_in_client := cursor_in_screen
			win.ScreenToClient(hwnd, &cursor_in_client)

			// TODO: Handle HTMAXBUTTON to handle the snap layout flyout
			// TODO: Handle the pixel where the user can still press the close button -> no caption no problem ?
			dpi := win.GetDpiForWindow(hwnd)
			frame_y := win.GetSystemMetricsForDpi(win.SM_CYFRAME, dpi)
			padding := win.GetSystemMetricsForDpi(win.SM_CXPADDEDBORDER, dpi)

			if !is_window_maximized(hwnd) && 0 <= cursor_in_client.y && cursor_in_client.y < frame_y + padding do return win.HTTOP
			if 0 <= cursor_in_client.y && cursor_in_client.y < frame_y + cast(i32)titlebar_height(hwnd) do return win.HTCAPTION

			return win.HTCLIENT
		}

	case win.WM_KEYDOWN:
		{
			if w_param == win.VK_T {
				switch window.theme {
				case .System:
					window.theme = .Light
				case .Light:
					window.theme = .Dark
				case .Dark:
					window.theme = .System
				}

				window.backdrop = .Mica
				apply_theme(window)

				recalculate_size(hwnd)
			}

			if w_param == win.VK_B {
				switch window.backdrop {
				case .Auto:
					window.backdrop = .None
				case .None:
					window.backdrop = .Mica
				case .Mica:
					window.backdrop = .Acrylic
				case .Acrylic:
					window.backdrop = .Tabbed
				case .Tabbed:
					window.backdrop = .Auto
				}
				apply_backdrop(window)
			}

			if w_param == win.VK_SPACE {
				set_custom_title_bar(window, !window.extend_into_titlebar)

				recalculate_size(hwnd)
			}
		}

	case win.WM_SETTINGCHANGE:
		{
			if window.theme == .System {
				is_settings_name_equal :: proc(l_param: win.LPARAM, compare: string) -> bool {
					if l_param == 0 do return false
					name_ptr := cast([^]u16)uintptr(l_param)

					if name_ptr == nil do return false

					// Find the null terminator
					length := 0
					for name_ptr[length] != 0 do length += 1

					name_utf16 := name_ptr[:length]

					// UTF-16 can expand to at most 3 bytes per u16 code unit.
					decoded_buffer := make([]u8, length * 3)
					defer delete(decoded_buffer)

					written := utf16.decode_to_utf8(decoded_buffer, name_utf16)
					setting_name := string(decoded_buffer[:written])

					return strings.equal_fold(setting_name, compare)
				}
				if is_settings_name_equal(l_param, "ImmersiveColorSet") {
					apply_theme(window)
				}
			}
		}
	case win.WM_PAINT:
		{
			// We still have to satisfy the update region even though the pixels come
			// from DirectComposition, or Windows would send WM_PAINT forever.

			ps: win.PAINTSTRUCT
			win.BeginPaint(hwnd, &ps)
			win.EndPaint(hwnd, &ps)
			{
				render(window)
			}
		}
	case win.WM_SIZE:
		{
			render(window)
		}
	case win.WM_DESTROY:
		{
			win.PostQuitMessage(0)
		}
	case:
		{
			return win.DefWindowProcW(hwnd, msg, w_param, l_param)
		}
	}
	return 0
}

render :: proc(window: ^Window) {
	rect: win.RECT; win.GetClientRect(window.hwnd, &rect)
	resize_renderer(&window.renderer, uint(rect.right), uint(rect.bottom))

	transparent := [4]f32{0, 0, 0, 0}
	window.renderer.ctx->ClearRenderTargetView(window.renderer.rtv, &transparent)

	draw_simple_rectangle_relative(&window.renderer, 0, 0.3, 0, 0.3, RGBA{1, 0, 0, 1})
	draw_simple_rectangle_relative(&window.renderer, 0.7, 1, 0, 0.3, RGBA{0, 1, 0, 1})
	draw_simple_rectangle_relative(&window.renderer, 0, 0.3, 0.7, 1, RGBA{0, 0, 1, 1})
	draw_simple_rectangle_relative(&window.renderer, 0.7, 1, 0.7, 1, RGBA{1, 1, 0, 1})


	draw_simple_texture(&window.renderer, &window.texture, 0.3, 0.7, 0.3, 0.7, 0, 1, 0, 1)

	window.renderer.swap_chain->Present(0, {})
}

apply_theme :: proc "contextless" (window: ^Window) {
	dark_flag :=
		win.TRUE if window.theme == .Dark || (window.theme == .System && is_system_dark_mode(window.hwnd)) else win.FALSE
	if win.FAILED(
		win.DwmSetWindowAttribute(
			window.hwnd,
			u32(win.DWMWINDOWATTRIBUTE.DWMWA_USE_IMMERSIVE_DARK_MODE),
			&dark_flag,
			size_of(dark_flag),
		),
	) {
		DWM_DARK_MODE_PRE_20H1 :: 19
		win.DwmSetWindowAttribute(
			window.hwnd,
			u32(DWM_DARK_MODE_PRE_20H1),
			&dark_flag,
			size_of(dark_flag),
		)
	}

	recalculate_size(window.hwnd)
	win.InvalidateRect(window.hwnd, nil, false)
}


apply_backdrop :: proc "contextless" (window: ^Window) {
	content_margin := win.MARGINS{-1, -1, -1, -1}
	win.DwmExtendFrameIntoClientArea(window.hwnd, &content_margin)

	hr := win.DwmSetWindowAttribute(
		window.hwnd,
		u32(win.DWMWINDOWATTRIBUTE.DWMWA_SYSTEMBACKDROP_TYPE),
		&window.backdrop,
		size_of(Backdrop),
	)

	if win.FAILED(hr) {
		DWM_MICA_EFFECT :: 1029 // Undocumented atribute for Windows 11 21H2 which did not support DWMWA_SYSTEMBACKDROP_TYPE
		if window.backdrop == .Mica {
			on := win.TRUE
			hr = win.DwmSetWindowAttribute(window.hwnd, u32(DWM_MICA_EFFECT), &on, size_of(on))
		} else {
			off := win.FALSE
			hr = win.DwmSetWindowAttribute(window.hwnd, u32(DWM_MICA_EFFECT), &off, size_of(off))
		}
	}

	win.InvalidateRect(window.hwnd, nil, false)
}

recalculate_size :: proc "contextless" (hwnd: win.HWND) {
	win.SetWindowPos(
		hwnd,
		nil,
		0,
		0,
		0,
		0,
		win.SWP_NOMOVE |
		win.SWP_NOSIZE |
		win.SWP_NOZORDER |
		win.SWP_NOACTIVATE |
		win.SWP_FRAMECHANGED,
	)
}

get_window_placement :: proc "contextless" (hwnd: win.HWND) -> win.WINDOWPLACEMENT {
	window_placement: win.WINDOWPLACEMENT
	window_placement.length = size_of(window_placement)
	win.GetWindowPlacement(hwnd, &window_placement)
	return window_placement
}

is_window_maximized :: proc "contextless" (hwnd: win.HWND) -> bool {
	return get_window_placement(hwnd).showCmd == win.UINT(win.SW_SHOWMAXIMIZED)
}

titlebar_height :: proc "contextless" (hwnd: win.HWND) -> int {
	dpi := win.GetDpiForWindow(hwnd)
	TITLE_BAR_HEIGHT :: 32

	return int(TITLE_BAR_HEIGHT * (f32(dpi) / 96))
}

set_custom_title_bar :: proc "contextless" (window: ^Window, enabled: bool) {
	window.extend_into_titlebar = enabled

	style := cast(win.UINT)win.GetWindowLongW(window.hwnd, win.GWL_STYLE)
	if enabled {
		style &= ~win.WS_CAPTION
	} else {
		style |= win.WS_CAPTION
	}

	win.SetWindowLongW(window.hwnd, win.GWL_STYLE, i32(style))
	recalculate_size(window.hwnd)
}

is_system_dark_mode :: proc "contextless" (hwnd: win.HWND) -> bool {
	light: win.DWORD = 1
	size := cast(u32)size_of(light)
	if win.RegGetValueW(
		   win.HKEY_CURRENT_USER,
		   "Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
		   "AppsUseLightTheme",
		   win.RRF_RT_REG_DWORD,
		   nil,
		   &light,
		   &size,
	   ) !=
	   i32(win.ERROR_SUCCESS) {
		return false
	}

	return light == 0
}
