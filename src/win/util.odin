package win

Vec2i :: [2]int
Vec2 :: [2]f32

import win32 "core:sys/windows"

IUnknown        :: win32.IUnknown
IUnknown_VTable :: win32.IUnknown_VTable
GUID            :: win32.GUID
IID             :: win32.IID
HRESULT         :: win32.HRESULT
HWND            :: win32.HWND
HANDLE          :: win32.HANDLE
BOOL            :: win32.BOOL
RECT            :: win32.RECT
POINT           :: win32.POINT


SUCCEEDED :: #force_inline proc "contextless" (hr: HRESULT) -> bool {
	return i32(hr) >= 0
}

FAILED :: #force_inline proc "contextless" (hr: HRESULT) -> bool {
	return i32(hr) < 0
}

// Takes a COM object pointer and release it properly
safe_release :: proc "contextless" (obj: ^$T) {
	if obj != nil {
		unk := cast(^IUnknown)obj
		unk->Release()
	}
}