package main

import rl "vendor:raylib"

center_of_rectangle :: proc(rectangle: rl.Rectangle) -> rl.Vector2 {

    return {rectangle.x + (rectangle.width / 2), rectangle.y + (rectangle.height / 2)}
}

center_rectangle :: proc(centerer, to_center : rl.Rectangle) -> (centered: rl.Rectangle) {
    centered = to_center

    targer_center := center_of_rectangle(centerer)
    current_center := center_of_rectangle(to_center)

    offset := targer_center - current_center

    centered.x += offset.x
    centered.y += offset.y

    return
}
