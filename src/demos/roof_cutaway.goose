namespace roof_cutaway_lesson;
import stage;
import std;
import math;

var ranger = CourierTurn {};

const fade_seconds = 0.8;
const left = 52.0;
const right = 126.0;
const path_y = 55.0;
// How much of the roof is still on: 1 is whole, 0 is gone.
var roof = 1.0;
// The door the reveal spreads from. It only changes while the roof is fully on or fully off.
var origin = left;
var last_time = -1.0;
var last_target = 1.0;

// The roof is drawn offscreen once at twice the stage resolution, then cut per shingle.
let BW = 320;
let BH = 200;
var tiles_rgba: u8[256000] = [0; 256000];
var cut_rgba: u8[256000] = [0; 256000];
var roof_ready = false;

// A repeatable pseudo-random value in 0..1 for each shingle.
fn lattice(x: f64, y: f64) -> f64 {
    let s = sin(x * 127.1 + y * 311.7) * 43758.5453;
    return s - floor(s);
}

fn nearest_door(x: f64) -> f64 {
    return if x < (left + right) / 2 { left } else { right };
}

// A door seen from above is a thin bar. It swings into the room about its hinge.
fn door(hinge_x: f64, closed: f64, open: f64, amount: f64) {
    save();
    translate(hinge_x, path_y - 6.2);
    rotate(mix_value(closed, open, ease_in_out(amount)));
    rect(0, -1.0, 12.2, 2.0, "#4a2818");
    rect(0.3, -0.6, 11.6, 1.2, "#a8733f");
    ell(10.6, 0, 0.6, 0.6, "#2b1a12");
    restore();
}

// When each shingle goes: mostly its distance from the door, plus a little chance,
// so the edge of the opening is ragged and never a straight line.
fn leave_order(x: i64, y: i64) -> f64 {
    let row = y / 7;
    let column = (x + (row % 2) * 4) / 8;      // every other row is shifted, like real shingles
    let cx = (column * 8 + 4 - (row % 2) * 4) / 2.0;
    let cy = (row * 7 + 3) / 2.0;
    let dx = cx - origin;
    let dy = (cy - path_y) * 0.6;
    let distance = sqrt(dx * dx + dy * dy) / (right - left);
    return 0.84 * clamp(distance, 0.0, 1.0) + 0.16 * lattice(column, row);
}

export "roof-cutaway" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let phase = (time / 4.0) % 2.0;
    let x = if hover { px } else { 20 + 136 * pingpong(phase) };
    let cut = toggle("cut");
    let inside = x >= left && x <= right;
    let target = if cut && inside { 0.0 } else { 1.0 };
    if last_time < 0 || (dt == 0 && time != last_time) {
        // When scrubbing the automatic walk, recover time since the last crossing.
        roof = target;
        origin = nearest_door(x);
        if cut && !hover {
            let entry = if phase < 1 { left } else { right };
            let exit_edge = if phase < 1 { right } else { left };
            origin = if inside { entry } else { exit_edge };
            let distance = abs(x - origin);
            let progress = clamp(distance / (34 * fade_seconds), 0.0, 1.0);
            roof = mix_value(1 - target, target, progress);
        }
    } else if dt == 0 && target != last_target {
        roof = target;
        origin = nearest_door(x);
    } else {
        // Only pick a new door while nothing is mid-change, so a reversal never jumps.
        if target != last_target && (roof <= 0 || roof >= 1) { origin = nearest_door(x); }
        let step = dt / fade_seconds;
        roof = roof + clamp(target - roof, -step, step);
    }
    last_target = target;
    last_time = time;

    artwork("clearing");
    artwork("cabin", left, 23, right - left, 52);
    // Each door opens as the courier comes near and closes behind them.
    door(left + 4.3, PI / 2, 0.2, clamp((15 - abs(x - left - 2)) / 7, 0.0, 1.0));
    door(right - 4.3, PI / 2, PI - 0.2, clamp((15 - abs(x - right + 2)) / 7, 0.0, 1.0));
    var travel = if phase < 1 { 0.0 } else { PI };
    if hover { travel = if x < ranger.x { PI } else if x > ranger.x { 0.0 } else { ranger.last_aim }; }
    steer_courier(ranger, time, x, path_y, travel, travel, travel);
    draw_steering_courier(ranger);

    if roof >= 1 {
        artwork("roof", left, 23, right - left, 52);
        return;
    }
    if roof <= 0 { return; }

    if !roof_ready {
        buffer_start(BW, BH, 2);
        artwork("roof", left, 23, right - left, 52);
        buffer_end();
        read_buffer(tiles_rgba[..]);
        roof_ready = tiles_rgba[4 * (98 * BW + 178) + 3] != 0;
    }
    // The cut-off rises from just below 0 to just above 1 as the roof opens.
    let band = 0.22;
    let cutoff = mix_value(-band, 1.0, 1 - roof);
    for y in 46..150 {
        for x in 104..252 {
            let i = 4 * (y * BW + x);
            // 0 at the cut-off, 1 one band further out: a shingle fades as the cut-off reaches it.
            let keep = clamp((leave_order(x, y) - cutoff) / band, 0.0, 1.0);
            // A shingle about to go catches the light from the room below.
            let warm = 1 - keep;
            cut_rgba[i] = clamp(tiles_rgba[i] + 70 * warm, 0.0, 255.0) as u8;
            cut_rgba[i + 1] = clamp(tiles_rgba[i + 1] + 45 * warm, 0.0, 255.0) as u8;
            cut_rgba[i + 2] = tiles_rgba[i + 2];
            cut_rgba[i + 3] = (tiles_rgba[i + 3] * keep * keep * (3 - 2 * keep)) as u8;
        }
    }
    save();
    scale(0.5, 0.5);
    pixel_buffer(cut_rgba[..], BW, BH);
    restore();
}
