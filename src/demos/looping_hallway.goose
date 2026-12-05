namespace looping_hallway_lesson;
import stage;
import std;
import math;

// The hallway is one short piece, 20 units long. The player walks into the door at the end,
// and at the moment the screen is black they are put back at the start. Nothing is built twice.
let L = 20.0;            // hallway length
let W = 2.4;             // width
let H = 2.8;             // height
let EYE_H = 1.6;
let SPEED = 4.0;         // walking speed, units per second
let F = 55.0;            // focal length in pixels
let CX = 80.0;
let CY = 38.0;
let WALK = L / SPEED;    // seconds from the start to the end door
let LOOP = WALK + 0.2;   // plus a short moment in the dark where the swap happens

// Stage x and y of a point `lat` to the right of the middle, `h` above the floor and `d` ahead of the eye.
fn px_of(lat: f64, d: f64) -> f64 { return CX + F * lat / d; }
fn py_of(h: f64, d: f64) -> f64 { return CY + F * (EYE_H - h) / d; }

// Four corners of a flat piece of hallway, given as (lat, h, d) triples.
fn piece(a_lat: f64, a_h: f64, a_d: f64, b_lat: f64, b_h: f64, b_d: f64,
         c_lat: f64, c_h: f64, c_d: f64, d_lat: f64, d_h: f64, d_d: f64, color: const u8[:], fog: f64) {
    quad(px_of(a_lat, a_d), py_of(a_h, a_d), px_of(b_lat, b_d), py_of(b_h, b_d),
         px_of(c_lat, c_d), py_of(c_h, c_d), px_of(d_lat, d_d), py_of(d_h, d_d), color);
    if fog > 0 {
        opacity(fog);
        quad(px_of(a_lat, a_d), py_of(a_h, a_d), px_of(b_lat, b_d), py_of(b_h, b_d),
             px_of(c_lat, c_d), py_of(c_h, c_d), px_of(d_lat, d_d), py_of(d_h, d_d), "#050308");
        opacity(1);
    }
}

// A rectangle on the left or right wall: z from z0 to z1 and height from h0 to h1, tilted about its middle.
fn wall_rect(side: f64, zc: f64, hc: f64, hw: f64, hh: f64, tilt: f64, cam: f64, color: const u8[:], fog: f64) {
    var px = [0.0; 4];
    var py = [0.0; 4];
    for i in 4 {
        let u = if i == 0 || i == 3 { -hw } else { hw };
        let v = if i < 2 { -hh } else { hh };
        let z = zc + u * cos(tilt) - v * sin(tilt);
        let h = hc + u * sin(tilt) + v * cos(tilt);
        let d = max(0.12, z - cam);
        px[i] = px_of(side * W / 2, d);
        py[i] = py_of(h, d);
    }
    quad(px[0], py[0], px[1], py[1], px[2], py[2], px[3], py[3], color);
    if fog > 0 {
        opacity(fog);
        quad(px[0], py[0], px[1], py[1], px[2], py[2], px[3], py[3], "#050308");
        opacity(1);
    }
}

// What has changed by loop number `n`. Level 0 is the plain hallway.
fn wall_color(level: i64, odd: bool) -> const u8[:] {
    if level == 0 { return if odd { "#b49b72" } else { "#bba37a" }; }
    if level == 1 { return if odd { "#a99870" } else { "#b0a077" }; }
    if level == 2 { return if odd { "#9d8f6c" } else { "#a49674" }; }
    if level == 3 { return if odd { "#8f866a" } else { "#978e72" }; }
    return if odd { "#7f7a66" } else { "#86806c" };
}

fn draw_hallway(cam: f64, level: i64, time: f64) {
    rect(0, 0, 160, 100, "#050308");
    // The far wall with the door we are walking toward.
    let end_d = L - cam;
    let fog_end = clamp(end_d * 0.05, 0.0, 0.9);
    piece(-W / 2, 0.0, end_d, W / 2, 0.0, end_d, W / 2, H, end_d, -W / 2, H, end_d, "#6d5f48", fog_end);
    piece(-0.55, 0.0, end_d, 0.55, 0.0, end_d, 0.55, 2.2, end_d, -0.55, 2.2, end_d, "#020104", 0.0);

    var s = floor(cam) + 14.0;
    for k in 15 {
        let z0 = s - k;
        let z1 = z0 + 1;
        if z0 < 0 || z0 >= L { continue; }
        let d0 = max(0.12, z0 - cam);
        let d1 = max(0.12, z1 - cam);
        if z1 - cam <= 0.12 { continue; }
        let odd = (z0 as i64) % 2 == 1;
        let fog = clamp(d1 * 0.055, 0.0, 0.92);
        // Floor and ceiling, then the left and right walls.
        piece(-W / 2, 0.0, d0, W / 2, 0.0, d0, W / 2, 0.0, d1, -W / 2, 0.0, d1,
              if odd { "#4a3a2e" } else { "#54433a" }, fog);
        piece(-W / 2, H, d0, W / 2, H, d0, W / 2, H, d1, -W / 2, H, d1, "#7d705a", fog);
        piece(-W / 2, 0.0, d0, -W / 2, H, d0, -W / 2, H, d1, -W / 2, 0.0, d1, wall_color(level, odd), fog);
        piece(W / 2, 0.0, d0, W / 2, H, d0, W / 2, H, d1, W / 2, 0.0, d1, wall_color(level, !odd), fog);
        // A darker panel along the bottom of each wall.
        piece(-W / 2, 0.0, d0, -W / 2, 0.9, d0, -W / 2, 0.9, d1, -W / 2, 0.0, d1, "#5a4636", fog);
        piece(W / 2, 0.0, d0, W / 2, 0.9, d0, W / 2, 0.9, d1, W / 2, 0.0, d1, "#5a4636", fog);
        piece(-W / 2, 0.9, d0, -W / 2, 0.96, d0, -W / 2, 0.96, d1, -W / 2, 0.9, d1, "#2e2118", fog);
        piece(W / 2, 0.9, d0, W / 2, 0.96, d0, W / 2, 0.96, d1, W / 2, 0.9, d1, "#2e2118", fog);
        // Things that belong to this stretch: a lamp, a picture on the left, a door on the right.
        for i in 3 {
            let lamp_z = 3.0 + 6.5 * i;
            if lamp_z >= z0 && lamp_z < z1 {
                let on = if level >= 2 && ((lamp_z * 7.0 + floor(time * 9.0) * 3.0) % 5.0) < 1.0 { 0.0 } else { 1.0 };
                let dd = max(0.15, lamp_z - cam);
                let a = px_of(-0.3, dd);
                let b = px_of(0.3, dd);
                let top = py_of(H, dd);
                let glow_color = if level >= 3 { "#ff9a6a" } else { "#fff1c4" };
                opacity(on * (1.0 - fog) * (if level >= 3 { 0.7 } else { 1.0 }));
                ell((a + b) / 2, top, (b - a) * 0.9, F * 0.14 / dd + 1.0, "#ffd9a055");
                rect(a, top - 0.5, b - a, 1.0 + F * 0.05 / dd, glow_color);
                opacity(1);
            }
            let pic_z = 5.0 + 6.5 * i;
            if pic_z >= z0 && pic_z < z1 {
                let tilt = if level == 0 { 0.0 } else { (if i % 2 == 0 { 0.07 } else { -0.09 }) * (level as f64) };
                wall_rect(-1.0, pic_z, 1.65, 0.5, 0.4, tilt, cam, "#4b3626", fog);
                wall_rect(-1.0, pic_z, 1.65, 0.42, 0.32, tilt, cam, if level >= 4 { "#2a2a30" } else { "#cdbf9c" }, fog);
                if level < 4 { wall_rect(-1.0, pic_z - 0.08, 1.5, 0.3, 0.1, tilt, cam, "#8e9b78", fog); }
            }
        }
        for i in 2 {
            let door_z = 8.0 + 7.0 * i;
            if door_z >= z0 && door_z < z1 {
                let open = if i == 0 && level >= 1 { 0.45 } else if i == 1 && level >= 3 { 0.8 } else { 0.0 };
                wall_rect(1.0, door_z, 1.05, 0.62, 1.1, 0.0, cam, "#3a2c22", fog);
                wall_rect(1.0, door_z, 1.05, 0.5, 1.0, 0.0, cam, "#6b5039", fog);
                if open > 0 {
                    // The door stands ajar: a strip of dark shows where the panel has moved.
                    wall_rect(1.0, door_z - 0.5 + 0.5 * open, 1.05, 0.5 * open, 1.0, 0.0, cam, "#030205", fog * 0.5);
                }
            }
        }
        // Stains on the floor appear one by one as the loops go on.
        for i in 4 {
            let stain_z = 4.0 + 4.5 * i;
            if i < level && stain_z >= z0 && stain_z < z1 {
                let dd = max(0.15, stain_z - cam);
                opacity(0.55 * (1.0 - fog));
                ell(px_of(0.35 * (if i % 2 == 0 { 1.0 } else { -1.0 }), dd), py_of(0.0, dd), F * 0.5 / dd, F * 0.5 / dd * 0.18 + 0.5, "#1c0a0a");
                opacity(1);
            }
        }
    }
}

// The same hallway seen from above, with the seam where the walker is put back.
fn top_down(walked: f64, n: i64, show_seam: bool, near_seam: f64) {
    opacity(0.7);
    rect(0, 74, 160, 26, "#07060f");
    opacity(1);
    let x0 = 10.0;
    let k = 140.0 / L;
    rect(x0, 87, 140, 7, "#3a3555");
    box(x0, 87, 140, 7, "#8a88c8");
    for i in 3 {
        rect(x0 + (3.0 + 6.5 * i) * k - 1, 88, 2, 1, "#ffd9a0");
    }
    // Start door (mint) and end door (coral).
    rect(x0 - 2, 87, 2, 7, "#6fd6c4");
    rect(x0 + 140, 87, 2, 7, "#ff9a8a");
    ell(x0 + walked * k, 90.5, 2.2, 2.2, "#ffffff");
    if show_seam {
        // The seam: leave through the end door, arrive at the start door.
        line(x0 + 141, 86, x0 + 141, 79, "#ffd447");
        line(x0 + 141, 79, x0 - 1, 79, "#ffd447", 2.0, 2.0);
        line(x0 - 1, 79, x0 - 1, 86, "#ffd447");
        line(x0 - 3, 83.5, x0 - 1, 86, "#ffd447");
        line(x0 + 1, 83.5, x0 - 1, 86, "#ffd447");
        label("the same piece again", 80, 81.0, "#ffd447", 4.0, 1.0);
    }
}

export "looping-hallway" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let change = toggle("change");
    let show_seam = toggle("seam");
    let n = floor(time / LOOP) as i64;
    let phase = time - (n as f64) * LOOP;
    let walked = min(phase * SPEED, L);
    let level = if change { min(n, 5) } else { 0 };
    let bob = 0.03 * sin(phase * 11.0);
    draw_hallway(walked + 0.0, level, time);
    // Dark at the end door and fading in again at the start. The swap happens in the dark.
    var dark = clamp((walked - (L - 3.0)) / 2.4, 0.0, 1.0);
    if phase > WALK { dark = 1.0; }
    dark = max(dark, 1.0 - clamp(phase / 0.6, 0.0, 1.0));
    opacity(dark);
    rect(0, 0, 160, 100, "#000000");
    opacity(1);
    if level >= 2 {
        opacity(0.05 * (level as f64));
        rect(0, 0, 160, 100, "#b01010");
        opacity(1);
    }
    top_down(walked, n, show_seam, dark);
    label("Loop", 5, 5, "#ffffffcc", 5.0);
    label_number((n + 1) as f64, 0, 30, 5, "#ffffff", 5.0);
    if show_seam && phase < 0.35 {
        opacity(1.0 - phase / 0.35);
        box(1, 1, 158, 72, "#ffd447");
        opacity(1);
    }
}
