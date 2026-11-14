package win

import "base:runtime"
import "core:fmt"
import "core:strings"
import win32 "core:sys/windows"
import "core:unicode/utf16"

////////////////////////////////////////////////////////////////////////////////
//// Types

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

TitleBar :: enum i32 {
	Normal,
	Custom,
}

Creation_Flag :: enum {
	NoResize,
	NoMinimize,
}
Creation_Flags :: bit_set[Creation_Flag]

Window :: struct {
	hwnd:     win32.HWND,
	titlebar: TitleBar,
	theme:    Theme,
	backdrop: Backdrop,
	renderer: ^Renderer,
	mouse:    Mouse,
	keyboard: Keyboard,
}

////////////////////////////////////////////////////////////////////////////////
//// Functions

window_make :: proc(
	instance: win32.HINSTANCE,
	name: string,
	width, height: i32,
	flags: Creation_Flags = {},
	titlebar: TitleBar = .Normal,
	theme: Theme = .System,
	backdrop: Backdrop = .Auto,
) -> (
	window: ^Window,
	ok: bool,
) {
	win32.SetProcessDpiAwarenessContext(win32.DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2)

	if name == "" do return

	window = new(Window)
	window.titlebar = titlebar
	window.theme = theme
	window.backdrop = backdrop

	hicon := win32.LoadIconW(instance, cstring16(win32.MAKEINTRESOURCEW(101)))

	wc := win32.WNDCLASSEXW {
		cbSize        = size_of(win32.WNDCLASSEXW),
		lpfnWndProc   = window_proc,
		hInstance     = instance,
		hCursor       = win32.LoadCursorA(nil, win32.IDC_ARROW),
		lpszClassName = win32.utf8_to_wstring(fmt.tprint(name, "_CLASS")),
		hIcon         = hicon,
		hIconSm       = hicon,
	}
	if win32.RegisterClassExW(&wc) == 0 do return

	style := win32.WS_OVERLAPPEDWINDOW

	if .NoResize in flags do style &= ~(win32.WS_THICKFRAME | win32.WS_MAXIMIZEBOX)
	if .NoMinimize in flags do style &= ~win32.WS_MINIMIZEBOX

	window.hwnd = win32.CreateWindowExW(
		win32.WS_EX_NOREDIRECTIONBITMAP,
		wc.lpszClassName,
		win32.utf8_to_wstring(name),
		style,
		win32.CW_USEDEFAULT,
		win32.CW_USEDEFAULT,
		width,
		height,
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
	hwnd: win32.HWND,
	msg: win32.UINT,
	w_param: win32.WPARAM,
	l_param: win32.LPARAM,
) -> win32.LRESULT {
	context = runtime.default_context()

	window := cast(^Window)uintptr(win32.GetWindowLongPtrW(hwnd, win32.GWLP_USERDATA))

	switch msg {
	case win32.WM_NCCREATE:
		cs := cast(^win32.CREATESTRUCTW)uintptr(l_param)
		window = cast(^Window)cs.lpCreateParams
		window.hwnd = hwnd
		window.backdrop = .Mica
		window.theme = .Dark
		win32.SetWindowLongPtrW(hwnd, win32.GWLP_USERDATA, cast(win32.LONG_PTR)uintptr(window))
		return 1

	case win32.WM_CREATE:
		rect: win32.RECT; win32.GetClientRect(window.hwnd, &rect)
		renderer, succeded := make_renderer(window, {int(rect.right), int(rect.bottom)})
		window.renderer = renderer
		if succeded do place_renderer(window)

		cs := cast(^win32.CREATESTRUCTW)uintptr(l_param)
		hinstance := cs.hInstance

		corner_pref := win32.DWM_WINDOW_CORNER_PREFERENCE.DEFAULT
		win32.DwmSetWindowAttribute(
			hwnd,
			u32(win32.DWMWINDOWATTRIBUTE.DWMWA_WINDOW_CORNER_PREFERENCE),
			&corner_pref,
			size_of(corner_pref),
		)
		win32.SetWindowTextW(hwnd, "Sablier")
		apply_theme(window)
		apply_backdrop(window)
		recalculate_size(hwnd)

	case win32.WM_NCCALCSIZE:
		if window.titlebar == .Normal do return win32.DefWindowProcW(hwnd, msg, w_param, l_param)

		dpi := win32.GetDpiForWindow(hwnd)
		frame: struct {
			x, y: i32,
		} = {
			x = win32.GetSystemMetricsForDpi(win32.SM_CXFRAME, dpi),
			y = win32.GetSystemMetricsForDpi(win32.SM_CYFRAME, dpi),
		}
		padding := win32.GetSystemMetricsForDpi(win32.SM_CXPADDEDBORDER, dpi)
		params := cast(^win32.NCCALCSIZE_PARAMS)uintptr(l_param)
		client := &params.rgrc[0]
		client.left += frame.x + padding
		client.right -= frame.x + padding
		client.bottom -= frame.y + padding

		if is_window_maximized(hwnd) do client.top += frame.y + padding

		return 0

	case win32.WM_NCHITTEST:
		hit := win32.DefWindowProcW(hwnd, msg, w_param, l_param)
		if window.titlebar == .Normal do return hit

		switch hit {
		case win32.HTNOWHERE:
			fallthrough
		case win32.HTLEFT:
			fallthrough
		case win32.HTRIGHT:
			fallthrough
		case win32.HTTOPLEFT:
			fallthrough
		case win32.HTTOP:
			fallthrough
		case win32.HTTOPRIGHT:
			fallthrough
		case win32.HTBOTTOMLEFT:
			fallthrough
		case win32.HTBOTTOM:
			fallthrough
		case win32.HTBOTTOMRIGHT:
			return hit
		}

		cursor_in_screen := win32.POINT {
			x = win32.GET_X_LPARAM(l_param),
			y = win32.GET_Y_LPARAM(l_param),
		}
		cursor_in_client := cursor_in_screen
		win32.ScreenToClient(hwnd, &cursor_in_client)

		// TODO: Handle HTMAXBUTTON to handle the snap layout flyout
		// TODO: Handle the pixel where the user can still press the close button -> no caption no problem ?
		dpi := win32.GetDpiForWindow(hwnd)
		frame_y := win32.GetSystemMetricsForDpi(win32.SM_CYFRAME, dpi)
		padding := win32.GetSystemMetricsForDpi(win32.SM_CXPADDEDBORDER, dpi)

		if !is_window_maximized(hwnd) && 0 <= cursor_in_client.y && cursor_in_client.y < frame_y + padding do return win32.HTTOP
		if 0 <= cursor_in_client.y && cursor_in_client.y < frame_y + cast(i32)titlebar_height(hwnd) do return win32.HTCAPTION

		return win32.HTCLIENT

	case win32.WM_KEYDOWN:
		if w_param == win32.VK_T {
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

		if w_param == win32.VK_B {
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

		if w_param == win32.VK_END {
			new_titlebar := TitleBar.Normal if window.titlebar == .Custom else TitleBar.Custom
			set_custom_title_bar(window, new_titlebar)

			recalculate_size(hwnd)
		}
	case win32.WM_SETTINGCHANGE:
		if window.theme == .System {
			is_settings_name_equal :: proc(l_param: win32.LPARAM, compare: string) -> bool {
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

	case win32.WM_PAINT:
		// We still have to satisfy the update region even though the pixels come
		// from DirectComposition, or Windows would send WM_PAINT forever.

		ps: win32.PAINTSTRUCT
		win32.BeginPaint(hwnd, &ps)
		{
		}
		win32.EndPaint(hwnd, &ps)

	case win32.WM_SIZE:
		width, height := client_size(window.hwnd)
		resize_renderer(window.renderer, {width, height})

	case win32.WM_DESTROY:
		win32.PostQuitMessage(0)

	case win32.WM_DPICHANGED:
		dpi := win32.HIWORD(w_param)
		window_size := window.renderer.size
		rect := win32.RECT {0, 0, i32(window_size.x), i32(window_size.y)}
		win32.AdjustWindowRectExForDpi(&rect, win32.WS_OVERLAPPEDWINDOW, false, 0, u32(dpi))
		win32.SetWindowPos(window.hwnd, nil, 0, 0, rect.right - rect.left, rect.bottom - rect.top, win32.SWP_NOMOVE | win32.SWP_NOZORDER)

	case:
		return win32.DefWindowProcW(hwnd, msg, w_param, l_param)
	}
	return 0
}

apply_theme :: proc "contextless" (window: ^Window) {
	dark_flag :=
		win32.TRUE if window.theme == .Dark || (window.theme == .System && is_system_dark_mode(window.hwnd)) else win32.FALSE
	if win32.FAILED(
		win32.DwmSetWindowAttribute(
			window.hwnd,
			u32(win32.DWMWINDOWATTRIBUTE.DWMWA_USE_IMMERSIVE_DARK_MODE),
			&dark_flag,
			size_of(dark_flag),
		),
	) {
		DWM_DARK_MODE_PRE_20H1 :: 19
		win32.DwmSetWindowAttribute(
			window.hwnd,
			u32(DWM_DARK_MODE_PRE_20H1),
			&dark_flag,
			size_of(dark_flag),
		)
	}

	recalculate_size(window.hwnd)
	win32.InvalidateRect(window.hwnd, nil, false)
}


apply_backdrop :: proc "contextless" (window: ^Window) {
	content_margin := win32.MARGINS{-1, -1, -1, -1}
	win32.DwmExtendFrameIntoClientArea(window.hwnd, &content_margin)

	hr := win32.DwmSetWindowAttribute(
		window.hwnd,
		u32(win32.DWMWINDOWATTRIBUTE.DWMWA_SYSTEMBACKDROP_TYPE),
		&window.backdrop,
		size_of(Backdrop),
	)

	if win32.FAILED(hr) {
		DWM_MICA_EFFECT :: 1029 // Undocumented atribute for Windows 11 21H2 which did not support DWMWA_SYSTEMBACKDROP_TYPE
		if window.backdrop == .Mica {
			on := win32.TRUE
			hr = win32.DwmSetWindowAttribute(window.hwnd, u32(DWM_MICA_EFFECT), &on, size_of(on))
		} else {
			off := win32.FALSE
			hr = win32.DwmSetWindowAttribute(window.hwnd, u32(DWM_MICA_EFFECT), &off, size_of(off))
		}
	}

	win32.InvalidateRect(window.hwnd, nil, false)
}

recalculate_size :: proc "contextless" (hwnd: win32.HWND) {
	win32.SetWindowPos(
		hwnd,
		nil,
		0,
		0,
		0,
		0,
		win32.SWP_NOMOVE |
		win32.SWP_NOSIZE |
		win32.SWP_NOZORDER |
		win32.SWP_NOACTIVATE |
		win32.SWP_FRAMECHANGED,
	)
}

get_window_placement :: proc "contextless" (hwnd: win32.HWND) -> win32.WINDOWPLACEMENT {
	window_placement: win32.WINDOWPLACEMENT
	window_placement.length = size_of(window_placement)
	win32.GetWindowPlacement(hwnd, &window_placement)
	return window_placement
}

is_window_maximized :: proc "contextless" (hwnd: win32.HWND) -> bool {
	return get_window_placement(hwnd).showCmd == win32.UINT(win32.SW_SHOWMAXIMIZED)
}

titlebar_height :: proc "contextless" (hwnd: win32.HWND) -> int {
	dpi := win32.GetDpiForWindow(hwnd)
	TITLE_BAR_HEIGHT :: 32

	return int(TITLE_BAR_HEIGHT * (f32(dpi) / 96))
}

client_size :: proc "contextless" (hwnd: win32.HWND) -> (width, height: int) {
	rect: win32.RECT
	win32.GetClientRect(hwnd, &rect)

	width = int(rect.right - rect.left)
	height = int(rect.bottom - rect.top)

	return
}

set_custom_title_bar :: proc "contextless" (window: ^Window, titlebar: TitleBar) {
	window.titlebar = titlebar

	style := cast(win32.UINT)win32.GetWindowLongW(window.hwnd, win32.GWL_STYLE)
	if titlebar == .Custom {
		style &= ~win32.WS_CAPTION
	} else {
		style |= win32.WS_CAPTION
	}

	win32.SetWindowLongW(window.hwnd, win32.GWL_STYLE, i32(style))
	recalculate_size(window.hwnd)
}

is_system_dark_mode :: proc "contextless" (hwnd: win32.HWND) -> bool {
	light: win32.DWORD = 1
	size := cast(u32)size_of(light)
	if win32.RegGetValueW(
		   win32.HKEY_CURRENT_USER,
		   "Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
		   "AppsUseLightTheme",
		   win32.RRF_RT_REG_DWORD,
		   nil,
		   &light,
		   &size,
	   ) !=
	   i32(win32.ERROR_SUCCESS) {
		return false
	}

	return light == 0
}

mouse_position :: proc(window: Window) -> Vec2i {
	pos: win32.POINT
	win32.GetCursorPos(&pos)
	win32.ScreenToClient(window.hwnd, &pos)

	return {int(pos.x), int(pos.y)}
}

is_window_on_top :: proc(hwnd: win32.HWND) -> bool {
	ex_style := win32.GetWindowLongPtrW(hwnd, win32.GWL_EXSTYLE)
    return (u32(ex_style) & win32.WS_EX_TOPMOST) != 0;
}

set_window_on_top :: proc(hwnd: win32.HWND, on_top: bool) {
	top_most := win32.HWND_TOPMOST if on_top else win32.HWND_NOTOPMOST
	win32.SetWindowPos(
		hwnd, 
		top_most,
		0, 0, 0, 0,
		win32.SWP_NOMOVE |
		win32.SWP_NOSIZE
	)
}