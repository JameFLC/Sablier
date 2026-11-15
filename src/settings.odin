package main

import "core:os"
import "core:strings"
import "core:fmt"
import "core:encoding/ini"

import "win"

Settings :: struct {
    theme : win.Theme,
    backdrop : win.Backdrop,
}

path_to_settings :: proc () -> string {
    roaming_path := os.get_env_alloc("APPDATA", context.temp_allocator)
    builder , error := strings.builder_make(context.temp_allocator)
    fmt.sbprintf(&builder, "%v/SablierTimer/settings.ini", roaming_path)
    return strings.to_string(builder)
}

path_to_settings_directory :: proc () -> string {
    roaming_path := os.get_env_alloc("APPDATA", context.temp_allocator)
    builder , error := strings.builder_make(context.temp_allocator)
    fmt.sbprintf(&builder, "%v/SablierTimer/", roaming_path)
    return strings.to_string(builder)
}

save_settings :: proc(settings: Settings) {
    builder, error := strings.builder_make(context.temp_allocator)

    fmt.sbprint(&builder, "; Settings file for Sablier\n\n")
    fmt.sbprintln(&builder, "[Apearance]")
    fmt.sbprintfln(&builder, "theme=%v", settings.theme)
    fmt.sbprintfln(&builder, "backdrop=%v", settings.backdrop)

    os.make_directory_all(os.dir(path_to_settings_directory()))
    file_error := os.write_entire_file_from_string(path_to_settings(), strings.to_string(builder))
}

load_settings :: proc() -> (settings: Settings, ok: bool) {
    settings = Settings{
        theme = .System,
        backdrop = .Mica
    }
    ok = true

    ini_map, alloc_error, loaded_ini := ini.load_map_from_path(path_to_settings(), context.temp_allocator)

    if loaded_ini && alloc_error == .None{
        apearance_map := ini_map["Apearance"]
        theme := apearance_map["theme"]
        if theme == fmt.tprintf("%v", win.Theme.System) {
            settings.theme = win.Theme.System
        } else if theme == fmt.tprintf("%v", win.Theme.Light) {
            settings.theme = win.Theme.Light
        } else if theme == fmt.tprintf("%v", win.Theme.Dark) {
            settings.theme = win.Theme.Dark
        } else do ok = false

        backdrop := apearance_map["backdrop"]
        if backdrop == fmt.tprintf("%v", win.Backdrop.Auto) {
            settings.backdrop = win.Backdrop.Auto
        } else if backdrop == fmt.tprintf("%v", win.Backdrop.None) {
            settings.backdrop = win.Backdrop.None
        } else if backdrop == fmt.tprintf("%v", win.Backdrop.Mica) {
            settings.backdrop = win.Backdrop.Mica
        } else if backdrop == fmt.tprintf("%v", win.Backdrop.Acrylic) {
            settings.backdrop = win.Backdrop.Acrylic
        } else if backdrop == fmt.tprintf("%v", win.Backdrop.Tabbed) {
            settings.backdrop = win.Backdrop.Tabbed
        } else do ok = false
    }
    return settings, ok
}