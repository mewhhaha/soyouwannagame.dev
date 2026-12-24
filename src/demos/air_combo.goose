namespace air_combo_lesson;
import stage;
import std;
import math;

// The six stops of the trip, left to right and downhill.
fn stop_x(i: f64) -> f64 { 23 + i * 21.0 }
fn stop_z(i: f64) -> f64 { 66 - i * 9.0 }

// A balloon with a face. n is what it is worth if the chain gets here unbroken.
fn balloon(i: f64, c: const u8[:], t: f64) {
    let sway = 0.6 * sin(t * 1.6 + i * 1.3);
    push3(stop_x(i) + sway, 52, stop_z(i) - 8 + 0.5 * sin(t * 2 + i));
    shape3(BALL, 0, 0, 0, 14, 13, 15, c);
    shape3(BALL, -3.2, 5, 3.6, 3, 1.4, 4, "#ffffff");
    shape3(CONE, 0, 0, -7.6, 3.6, 3.6, 2.6, c);
    for e in 2 {
        shape3(BALL, e * 5 - 1.8, 5.8, 0.6, 3.2, 1.6, 4.2, "#ffffff");
        shape3(BALL, e * 5 - 1.4, 6.6, 0.3, 1.7, 0.9, 2.5, "#2a1c40");
    }
    for k in 6 { rod3(0.5 * sin(t * 2 + k * 0.8), 0, -9 - k * 1.7, 0.5 * sin(t * 2 + (k + 1) * 0.8), 0, -10.7 - k * 1.7, 0.25, "#ffffff"); }
    pop3();
}

fn shelf(i: f64) {
    push3(stop_x(i), 52, stop_z(i) - 2);
    shape3(ROUND, 0, 0, 0, 19, 17, 4, "#6fcf5e");
    shape3(ROCK, 0, 0, -5, 18, 15, 10, "#a9744c", GRAIN);
    shape3(ROCK, 1, 0, -11, 10, 9, 8, "#8f5f40", GRAIN);
    rod3(-7, -4, 1, -7, -4, 14, 0.5, "#fff3dc");
    shape3(WEDGE, -3.4, -4, 11, 7, 1, 5, "#ff5d6c");
    pop3();
}

fn sky(t: f64) {
    // Floating islands, far and near, with water falling off the big one.
    for i in 5 {
        let x = -12 + i * 46.0 - 6 * scenic_seed(i);
        let y = -60 - 90 * scenic_seed(i + 5);
        let z = (if i % 2 == 0 { 28.0 } else { -14.0 }) + 16 * scenic_seed(i + 9);
        let s = 0.8 + scenic_seed(i + 13);
        push3(x, y, z, i, 0, 0, s);
        shape3(ROUND, 0, 0, 0, 34, 24, 5, "#86d873");
        for k in 4 { shape3(ROCK, 0, 0, -5 - k * 6, 32 - k * 8, 22 - k * 5, 9, if k % 2 == 0 { "#b88a78" } else { "#a5786c" }, GRAIN, k); }
        for k in 3 { pine3(-9 + k * 8, -2 + (k % 2) * 6, 2, 0.8); }
        pop3();
    }
    for i in 11 {
        let x = (scenic_seed(i + 20) * 240 + t * (2 + 2 * scenic_seed(i))) % 240.0 - 40;
        let z = -12 + 18 * scenic_seed(i + 30);
        for k in 4 { shape3(BALL, x + k * 9 - 14, 20 - 60 * scenic_seed(i + 41), z + 3 * sin(k * 1.4), 20 - 3 * abs(k - 1.5), 14, 12, "#ffffff"); }
    }
}

// The counter belongs to one trip through the air. Only a floor contact
// ends the chain. Rewards sum 1 + 2 + ... for each run of uninterrupted hits.
export "air-combo" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, 0.02, 0.12 + angle3(), 0.96, "#4fa8f0", "#ffd9c4", 80, 50, 42, 520);
    sky(t);
    let land = toggle("rest");
    let time = (t * number_control("tempo", 1.5)) % 6;
    let beat = floor(time) as i64;
    let u = time - beat;
    let inks = ["#ff5470", "#ff9a3c", "#ffd02e", "#4fd07a", "#3fa6ff", "#b06cf5"];
    var combo = 0;
    var score = 0;
    for i in 6 {
        if land && i == 2 {
            shelf(i);
            if i <= beat { combo = 0; }
        } else if i > beat {
            balloon(i, inks[i], t);
        } else {
            combo += 1;
            score += combo;
            if beat == i {
                // Scraps of the balloon fly out and fall.
                for j in 20 {
                    let a = j * 2.4;
                    let far = 6 + 15 * sqrt(u);
                    let s = 5 * (1 - u);
                    shape3(ROCK, stop_x(i) + cos(a) * far, 52 + 9 * sin(a * 3) * u, stop_z(i) - 8 + sin(a) * far - 16 * u * u, s, s * 0.5, s, inks[i], 0, a + t * 5, a);
                }
            }
        }
    }
    // One hop per beat, squashed at the contact and stretched on the way up.
    let along = min(time, 5.0);
    let hop = if time < 5 { u } else { 0.0 };
    let last = time >= 5;
    let z = stop_z(along) + 34 * hop * (1 - hop) + (if last { 26 * u - 40 * u * u } else { 0.0 });
    push3(stop_x(along) + (if last { 7 * u } else { 0.0 }), 54, z, -0.5, 0, 0, 1);
    bot3(if last { t * 9 } else { hop * PI }, "#ffffff");
    pop3();
    // The scarf keeps the arc readable.
    for k in 7 {
        let b = max(0.0, along - 0.03 * (k + 1));
        let v = b - floor(b);
        shape3(ROUND, stop_x(b) - 3, 52, stop_z(b) + 34 * v * (1 - v) + 7, 3.6 - k * 0.3, 1.2, 2.6 - k * 0.25, "#ff4f6d");
    }
    finish3();

    // What the last contact paid.
    if combo > 0 && beat < 6 && u < 0.8 && !(land && beat == 2) {
        let x = clamp(screen3(0, stop_x(beat), 60, stop_z(beat) - 8), 12.0, 148.0);
        let y = screen3(1, stop_x(beat), 60, stop_z(beat) - 8) - 8 * u;
        opacity(min(1.0, (0.8 - u) * 5));
        label("+", x - 3, y - 5, "#5a2342", 10, 1);
        label_number(combo, 0, x + 3, y - 5, "#5a2342", 10, 1);
        opacity(1.0);
    }
    round_rect(94, 4, 62, 13, 3.4, "rgba(44,26,80,0.90)");
    label("CHAIN", 98, 8.4, "#ff9cbc", 4.6);
    label_number(combo, 0, 117, 6.6, WHITE, 8);
    label("PTS", 127, 8.4, "#ffd35c", 4.6);
    label_number(score, 0, 152, 6.6, WHITE, 8, 2);
}
