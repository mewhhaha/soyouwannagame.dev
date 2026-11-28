namespace door_sweep_lesson;
import stage;
import std;
import math;

export "door-sweep" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let t = time % 3.0;
    let angle = clamp((t - 0.7) / 0.42, 0.0, 1.0) * PI / 2;
    let distance = number_control("distance", 22);
    let target_angle = PI / 4;
    let hit = angle >= target_angle && distance <= 34;
    let tx = 76 + distance * cos(target_angle);
    let ty = 39 + distance * sin(target_angle);
    tiles();
    cabinet(0, 33, 76, 6);
    cabinet(111, 33, 49, 6);
    courier(91, 14 + min(t / 0.9, 1.0) * 24, PI / 2, PI / 2, 0);
    let tip_x = 76 + 34 * cos(angle);
    let tip_y = 39 + 34 * sin(angle);
    line(76, 39, tip_x, tip_y, GOLD);
    line(76, 40, tip_x, tip_y + 1, GOLD);
    ring(76, 39, 2, WHITE);
    if hit { ell(tx + 3, ty + 2, 7, 3, PINK); }
    else { courier(tx, ty, PI, PI, 0); }
}
