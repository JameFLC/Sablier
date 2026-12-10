package win

import "core:os"

import win32 "core:sys/windows"

foreign import shell32 "system:shell32.lib"

foreign shell32 {
    ShellExecuteW :: proc(
        hwnd: win32.HWND,
        lpOperation: [^]u16,
        lpFile: [^]u16,
        lpParameters: [^]u16,
        lpDirectory: [^]u16,
        nShowCmd: i32,
    ) -> win32.HINSTANCE ---
}

open_directory_at :: proc(path: string) {
    path_w := win32.utf8_to_utf16(path)

    if os.is_directory(path) {
        ShellExecuteW(
            nil,
            raw_data(win32.utf8_to_utf16("open")),
            raw_data(path_w),
            nil,
            nil,
            1, // SW_SHOWNORMAL
        )
    }
}