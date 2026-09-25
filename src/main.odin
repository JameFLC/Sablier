package main

import "core:fmt"
import "core:mem"

import win "core:sys/windows"
import "dwm"

main :: proc() {
	when ODIN_DEBUG {
		track: mem.Tracking_Allocator
		mem.tracking_allocator_init(&track, context.allocator)
		context.allocator = mem.tracking_allocator(&track)

		defer {
			if len(track.allocation_map) > 0 {
				fmt.eprintf("=== %v allocations not freed: ===\n", len(track.allocation_map))
				for _, entry in track.allocation_map {
					fmt.eprintf("- %v bytes @ %v\n", entry.size, entry.location)
				}
			}
			mem.tracking_allocator_destroy(&track)
		}
	}

	instance := win.HINSTANCE(win.GetModuleHandleW(nil))
	window, ok := dwm.make_window(instance)
	win.ShowWindow(window.hwnd, win.SW_SHOW)
	
	shouldQuit := false
	outer: for !shouldQuit {
		msg: win.MSG
		for win.PeekMessageW(&msg, nil, 0, 0, win.PM_REMOVE) {
			switch msg.message {
			case win.WM_QUIT:
				shouldQuit = true
				break outer
			}

			win.TranslateMessage(&msg)
			win.DispatchMessageW(&msg)
		}
		win.WaitMessage()
	}
}
