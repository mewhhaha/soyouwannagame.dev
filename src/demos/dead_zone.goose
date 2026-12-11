namespace dead_zone_lesson;
import stage;
import std;
import math;

var camera = 0.0;
var started = false;

export "dead-zone" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let x = 210 + sin(time * 0.9) * 70 + sin(time * 0.37) * 60;
    if !started {
        camera = x - 80;
        started = true;
    }
    let left = 52.0;
    let right = 108.0;
    if x - camera < left {
        camera = x - left;
    }
    if x - camera > right {
        camera = x - right;
    }
    let flip = cos(time * 0.9) * 63 + cos(time * 0.37) * 22 < 0;
    let cam = clamp(camera, 0.0, 260.0);
    draw_image("bg/sunmeadow.webp", -cam * 0.16, 0, 202, 100);
    save();
    translate(-cam, 0);
    for i in 10 { tree(14 + i * 44, GY, 0.7 + 0.4 * (i % 3)); }
    ledge(0, GY, 420, 22, "turf");
    actor(x, GY, walk(time), 2, "base", "courier-tail", flip);
    restore();
    let edge = x - camera <= left + 0.5 || x - camera >= right - 0.5;
    opacity(0.18);
    rect(left, 36, right - left, GY - 36, if edge { MAG } else { WHITE });
    opacity(1);
    dash_box(left + 0.5, 36.5, right - left - 1, GY - 37, MAG);
}
