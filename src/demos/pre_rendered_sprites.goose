namespace pre_rendered_sprites_lesson;
import stage;
import std;
import math;

export "pre-rendered-sprites" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    // Each row holds 12 of the 96 drawings in the six-second dance.
    let fps = number_control("fps", 16);
    let sample = ((time % 6.0) * fps) as i64;
    let frame = (sample * 16.0 / fps) as i64;

    rect(0, 0, W, H, "#f4e3c1");
    rect(0, 77, W, 23, "#e9d5b0");
    dancer_cell(frame % 12, frame / 12, 34, -6, 92);

    let first = (frame / 8) * 8;
    for i in 8 {
        let pose = first + i;
        let x = 12 + 17 * i;
        rect(x, 81, 16, 17, "#fff1d3");
        dancer_cell(pose % 12, pose / 12, x, 81, 16);
        if pose == frame { rect(x, 97, 16, 2, "#ac3941"); }
    }
}
