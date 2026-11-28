namespace tile_lesson;
import stage;
import std;
import math;

export "tile" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    artwork("valley");
    rect(0, 0, W, H, "rgba(26,43,55,0.43)");
    draw_map(cell_count(), -1);
    grid(0.35);
    let col = clamp(floor(px / 8.0), 0.0, 19.0);
    let row = clamp(floor((py - MY) / 8.0), 0.0, 6.0);
    let kind = tile_at(col, row);
    box(col * 8 - 1, MY + row * 8 - 1, 10, 10, MAG);
    checker(6, 6, 32, 32, 8);
    if kind >= 0 {
        tile_image(kind, 6, 6, 4);
    }
    box(5, 5, 34, 34, MAG);
}
