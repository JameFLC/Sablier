package win

import "core:time"
import "base:runtime"
import "core:fmt"
import "core:strings"
import "core:sync"
import "core:unicode/utf16"

import win32 "core:sys/windows"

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

Creation_Flag :: enum {
	NoResize,
	NoMinimize,
}
Creation_Flags :: bit_set[Creation_Flag]

Window :: struct {
	// Mutex used to guard access to the regular data of the window
	data_mutex:   sync.Recursive_Mutex,
	hwnd:           win32.HWND,
	theme:          Theme,
	backdrop:       Backdrop,
	renderer:       ^Renderer,
	mouse:          Mouse,
	keyboard:       Keyboard,
	// App throttle control (put since it is accessible from both the app thread and the window thread)
	throttle_mutex: sync.Mutex,
	throttle_cond:  sync.Cond,
}

////////////////////////////////////////////////////////////////////////////////
//// Functions

window_make :: proc(
	instance: win32.HINSTANCE,
	name: string,
	width, height: i32,
	flags: Creation_Flags = {},
	theme: Theme = .System,
	backdrop: Backdrop = .Auto,
) -> (
	window: ^Window,
	ok: bool,
) {
	win32.SetProcessDpiAwarenessContext(win32.DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2)

	if name == "" do return

	window = new(Window)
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

window_lock :: proc "contextless" (window: ^Window) {
	sync.recursive_mutex_lock(&window.data_mutex)
}

window_unlock :: proc "contextless" (window: ^Window) {
	sync.recursive_mutex_unlock(&window.data_mutex)
}

// Window lock guard
@(deferred_in=window_unlock)
window_lock_scope :: proc "contextless" (window: ^Window) -> bool {
	window_lock(window)
	return true
}

window_wake :: proc "contextless" (window: ^Window) {
	sync.mutex_lock(&window.throttle_mutex)
	sync.cond_broadcast(&window.throttle_cond)
	sync.mutex_unlock(&window.throttle_mutex)
}

window_sleep_until_timeout_or_wake :: proc "contextless" (window: ^Window, duration: time.Duration) {
	sync.mutex_lock(&window.throttle_mutex)
	defer sync.mutex_unlock(&window.throttle_mutex)

	_ = sync.cond_wait_with_timeout(
		&window.throttle_cond,
		&window.throttle_mutex,
		duration,
	)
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
	case win32.WM_KEYDOWN:
		if w_param == win32.VK_T {
			cycle_theme(window)
		}
		if w_param == win32.VK_B {
			cycle_backdrop(window)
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
	case win32.WM_SIZE:
		width, height := client_size(window.hwnd)
		resize_renderer(window.renderer, {width, height})
		// Force an update and redraw when the app get out of the task bar
		if w_param != win32.SIZE_MINIMIZED {
			window_wake(window)
		}
	case win32.WM_ACTIVATEAPP:
		// Force an update and redraw when the app get focused
		if w_param != 0 {
			window_wake(window)
		}
	case win32.WM_DESTROY:
		win32.PostQuitMessage(0)
	case:
		return win32.DefWindowProcW(hwnd, msg, w_param, l_param)
	}
	return 0
}

apply_theme :: proc "contextless" (window: ^Window) {
	window_lock_scope(window)
	dark_flag :=
		win32.TRUE if window.theme == .Dark || (window.theme == .System && is_system_dark_mode()) else win32.FALSE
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
}

cycle_theme :: proc "contextless" (window: ^Window) {
	window_lock_scope(window)
	switch window.theme {
		case .System:
			window.theme = .Light
		case .Light:
			window.theme = .Dark
		case .Dark:
			window.theme = .System
	}
	apply_theme(window)
}

apply_backdrop :: proc "contextless" (window: ^Window) {
	window_lock_scope(window)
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
}

cycle_backdrop :: proc "contextless" (window: ^Window) {
	window_lock_scope(window)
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
		window.backdrop = .None
	}
	apply_backdrop(window)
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

client_size :: proc "contextless" (hwnd: win32.HWND) -> (width, height: int) {
	rect: win32.RECT
	win32.GetClientRect(hwnd, &rect)

	width = int(rect.right - rect.left)
	height = int(rect.bottom - rect.top)

	return
}

is_system_dark_mode :: proc "contextless" () -> bool {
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

mouse_position :: proc(hwnd: win32.HWND) -> Vec2i {
	pos: win32.POINT
	win32.GetCursorPos(&pos)
	win32.ScreenToClient(hwnd, &pos)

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

is_window_focused :: proc(hwnd: win32.HWND) -> bool {
	return win32.GetForegroundWindow() == hwnd
}

is_window_minimized :: proc(hwnd: win32.HWND) -> bool {
	return bool(win32.IsIconic(hwnd))
}