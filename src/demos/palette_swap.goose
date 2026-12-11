namespace palette_swap_lesson;
import stage;
import std;
import math;

fn palette(index: i64) -> const u8[:] {
    match index { 0 => "base", 1 => "moss", 2 => "sky", _ => "rose" }
}

export "palette-swap" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    draw_image("bg/eclipse.webp");
    let selected = (time / 0.9) as i64 % 4;
    actor(80, 62, walk(time), 4, palette(selected), "rogue");
    rect(0, 69, W, 31, "rgba(13,9,31,0.8)");
    for i in 4 {
        let x = 26 + i * 30;
        for j in 4 {
            swatch(palette(i), j, x + j * 6, 76);
        }
        box(x - 1, 75, 26, 10, if i == selected { MAG } else { LINE });
    }
}
