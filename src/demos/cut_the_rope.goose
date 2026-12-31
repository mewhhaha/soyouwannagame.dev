namespace cut_the_rope_lesson;
import stage;
import kit;
import playset;
import sideview;
import wayfarer;
import std;
import math;

// A rope is a row of dots. Every step the dots drift on as they did before, and then each pair is
// pulled back to the right distance, over and over. Cutting is just forgetting one pair.

let LOOP = 13.0;
let MOST = 14;
let PULL = 190.0;

struct Dot { x: f64 = 0, y: f64 = 0, ox: f64 = 0, oy: f64 = 0 }
struct Rope { px: f64, py: f64, long: f64 }
let ROPES = [Rope { 44, 16, 40 }, Rope { 80, 10, 34 }, Rope { 118, 18, 42 }];
struct World {
    dots: Dot[42] = [Dot {}; 42], cut: i64[3] = [-1; 3], when: f64[3] = [-9.0; 3], at: Dot = Dot {},
    star: f64[3] = [-1.0; 3], stars: i64 = 0, over: f64 = -1, fed: bool = false, spin: f64 = 0,
}
var w = World {};
let STARS = [[60.0, 44.0], [100.0, 45.0], [82.0, 66.0]];
let MOUTH_X = 80.0;
let MOUTH_Y = 88.0;

fn start(links: i64) {
    w = World {};
    w.at = Dot { 80, 48, 80, 48 };
    for r in 3 {
        for i in links {
            let u = i / (links - 1.0);
            let x = ROPES[r].px + (80 - ROPES[r].px) * u;
            let y = ROPES[r].py + (48 - ROPES[r].py) * u + 6 * sin(u * PI);
            w.dots[r * MOST + i] = Dot { x, y, x, y };
        }
    }
}

fn drift(d: Dot&) {
    let vx = (d.x - d.ox) * 0.9985;
    let vy = (d.y - d.oy) * 0.9985;
    d.ox = d.x; d.oy = d.y;
    d.x += vx;
    d.y += vy + PULL * STEP * STEP;
}

// Move two dots together or apart until they are `long` away. Heavy things move less.
fn hold(a: Dot&, b: Dot&, long: f64, share: f64) {
    let dx = b.x - a.x;
    let dy = b.y - a.y;
    let d = max(hypot(dx, dy), 0.001);
    let off = (d - long) / d;
    a.x += dx * off * share; a.y += dy * off * share;
    b.x -= dx * off * (1 - share); b.y -= dy * off * (1 - share);
}

fn step(links: i64, passes: i64) {
    if w.over >= 0 {
        w.over += STEP;
        if w.over > 2.6 { start(links); }
    }
    if w.fed { return; }
    drift(w.at);
    for r in 3 { for i in 1..links { drift(w.dots[r * MOST + i]); } }
    for n in passes {
        for r in 3 {
            let long = ROPES[r].long / (links - 1);
            for i in links - 1 {
                if w.cut[r] == i { continue; }
                // The first dot is nailed to the wall.
                hold(w.dots[r * MOST + i], w.dots[r * MOST + i + 1], long, if i == 0 { 0.0 } else { 0.5 });
                if i == 0 { w.dots[r * MOST].x = ROPES[r].px; w.dots[r * MOST].y = ROPES[r].py; }
            }
            // The last dot is tied to the sweet, which is much heavier.
            hold(w.dots[r * MOST + links - 1], w.at, 0.01, 0.92);
        }
    }
    w.spin += (w.at.x - w.at.ox) * 0.1;
    for s, i in STARS { if w.star[i] < 0 && hypot(w.at.x - s[0], w.at.y - s[1]) < 8 { w.star[i] = hand.sim; w.stars += 1; } }
    if w.over < 0 {
        if hypot(w.at.x - MOUTH_X, w.at.y - MOUTH_Y) < 9 { w.fed = true; w.over = 0; }
        else if w.at.y > 112 || w.at.x < -8 || w.at.x > 168 { w.over = 0; }
    }
}

// Does the stroke from (ax, ay) to (bx, by) cross a piece of rope? Then drop that pair.
fn slash(ax: f64, ay: f64, bx: f64, by: f64, links: i64) {
    for r in 3 {
        if w.cut[r] >= 0 { continue; }
        for i in links - 1 {
            let p = w.dots[r * MOST + i];
            let q = w.dots[r * MOST + i + 1];
            let one = (bx - ax) * (p.y - ay) - (by - ay) * (p.x - ax);
            let two = (bx - ax) * (q.y - ay) - (by - ay) * (q.x - ax);
            let three = (q.x - p.x) * (ay - p.y) - (q.y - p.y) * (ax - p.x);
            let four = (q.x - p.x) * (by - p.y) - (q.y - p.y) * (bx - p.x);
            // Each end of one line must be on another side of the other line.
            if one * two < 0 && three * four < 0 { w.cut[r] = i; w.when[r] = hand.sim; break; }
        }
    }
}

var was_x = 0.0;
var was_y = 0.0;
var was_down = false;

// The replay's knife: when, and from where to where.
let CUTS = [[2.2, 52.0, 30.0, 66.0, 24.0], [5.3, 98.0, 24.0, 112.0, 38.0], [8.35, 70.0, 30.0, 92.0, 28.0]];

export "cut-the-rope" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let links = number_control("links", 10) as i64;
    let passes = number_control("passes", 24) as i64;
    let shown = toggle("dots");
    let down = pointer_down();
    let steps, reset = hand_clock(time, dt, LOOP, press_x() >= 0);
    if reset || w.at.x == 0 { start(links); }
    let from = hand.sim - steps * STEP;
    for i in steps {
        if !hand_live() { for c in CUTS { let s = from + i * STEP; if s >= c[0] && s < c[0] + STEP { slash(c[1], c[2], c[3], c[4], links); } } }
        step(links, passes);
    }
    let sx = unside_x(px);
    if hand_live() && down && was_down { slash(was_x, was_y, sx, py, links); }
    let t = hand.sim;

    side3(t, 0.16, "#7fd4c4", "#d8f4d0");
    // A box of a room: striped paper, a shelf and a cardboard floor.
    for i in 15 { shape3(BLOCK, i * 13.0 - 12, -22, 50, 12.8, 4, 150, if i % 2 == 0 { "#8fd9b6" } else { "#a4e4c4" }); }
    for i in 14 { for k in 5 { if (i + k) % 2 == 0 { shape3(BALL, i * 13.0 - 5.5, -19.8, 14 + k * 20.0, 2.6, 0.6, 2.6, "#d2f6dc"); } } }
    shape3(BLOCK, 80, 10, -4, 240, 64, 10, "#d9a566", GRAIN);
    shape3(BLOCK, 80, 10, 1.4, 240, 64, 0.8, "#e6b87a", GRAIN);
    for s in 2 { crate3(12 + s * 134.0, -8, 1.6, 17, s * 0.2); shape3(BALL, 30 + s * 98.0, -8, 6, 10, 10, 10, if s == 0 { "#ff7a8a" } else { "#58b8f0" }, METAL); }
    for r in 3 {
        let p = ROPES[r];
        shape3(DRUM, p.px, -6, high(p.py), 7, 7, 14, "#b86f3c", GRAIN, 0, PI / 2);
        shape3(DRUM, p.px, 1, high(p.py), 4, 4, 3, "#ffd24a", METAL, 0, PI / 2);
        for i in links - 1 {
            if w.cut[r] == i { continue; }
            let a = w.dots[r * MOST + i];
            let b = w.dots[r * MOST + i + 1];
            // Cut ends fade away.
            let old = if w.cut[r] >= 0 { max(0.0, 1 - (t - w.when[r]) / 1.6) } else { 1.0 };
            if old <= 0 { continue; }
            rod3(a.x, 0, high(a.y), b.x, 0, high(b.y), 1.0 * old, if i % 2 == 0 { "#b86f3c" } else { "#e0a05c" });
            if shown { shape3(BALL, b.x, 0.8, high(b.y), 2.6 * old, 2.6 * old, 2.6 * old, "#fff6d8", NEON); }
        }
        if w.cut[r] >= 0 && t - w.when[r] < 0.3 { let a = w.dots[r * MOST + w.cut[r]]; burst3(a.x, 4, high(a.y), (t - w.when[r]) / 0.3, 9, "#ffe27a", 7); }
    }
    for s, i in STARS {
        if w.star[i] < 0 {
            push3(s[0], 0, high(s[1]), t * 1.6 + i);
            for k in 5 { let a = k * 2 * PI / 5 + PI / 2; shape3(PEAK, 2.6 * cos(a), 0, 2.6 * sin(a), 2.8, 1.8, 4.2, "#ffd23a", METAL, 0, 0, PI / 2 - a); }
            shape3(BALL, 0, 0, 0, 4, 2.6, 4, "#ffe27a", METAL);
            pop3();
        } else { burst3(s[0], 2, high(s[1]), (t - w.star[i]) / 0.5, 12, "#ffe27a"); }
    }
    // The hungry one. Its mouth follows the sweet.
    let near_by = clamp(1 - (hypot(w.at.x - MOUTH_X, w.at.y - MOUTH_Y) - 12) / 34, 0.0, 1.0);
    let open = if w.fed { 0.5 + 0.5 * sin(w.over * 18) * exp(-w.over * 1.2) - 0.4 } else { near_by };
    push3(MOUTH_X, 0, 2);
    shape3(BALL, 0, -1, 8, 24, 17, 18, "#7ac943");
    shape3(BALL, 0, 4.4, 6.4, 15, 10, 10, "#a6e36a");
    for s in 2 {
        let e = s * 2 - 1.0;
        shape3(BALL, e * 5.4, 0, 17.6, 9, 8, 9.4, "#7ac943");
        shape3(BALL, e * 5.4, 3, 18, 7, 4, 7.4, "#ffffff");
        let look = atan2(high(w.at.y) - 20, w.at.x - 80 - e * 5);
        shape3(BALL, e * 5.4 + 1.4 * cos(look), 4.9, 18 + 1.4 * sin(look), 3, 1.4, 3.4, "#1d2340");
        shape3(BALL, e * 8.6, 3, 1.4, 6, 8, 3.4, "#69b538");
    }
    shape3(BALL, 0, 6.4, 8.4, 11 - 2 * open, 5, 1.6 + 8.4 * max(open, 0.0), "#7a2340");
    if open > 0.3 { shape3(BALL, 0, 8, 6.6 - open, 6, 2.4, 3, "#ff7a8a"); }
    pop3();
    if !w.fed {
        push3(w.at.x, 0, high(w.at.y), 0, 0, w.spin);
        shape3(BALL, 0, 0, 0, 10, 10, 10, "#ff5470", METAL);
        for k in 3 { shape3(DRUM, 0, 0, 0, 10.3, 10.3, 1.5, "#fff3e6", 0, 0, 0, k * PI / 3); }
        for s in 2 { shape3(CONE, (s * 2 - 1.0) * 7, 0, 0, 5.4, 4, 5, "#ff9aae", 0, 0, 0, (s * 2 - 1.0) * -PI / 2); }
        pop3();
    }
    // The knife's stroke.
    if !hand_live() { for c in CUTS { let u = (t - c[0] + 0.12) / 0.24; if u > 0 && u < 1 { rod3(c[1], 6, high(c[2]), c[1] + (c[3] - c[1]) * min(u * 2, 1.0), 6, high(c[2] + (c[4] - c[2]) * min(u * 2, 1.0)), 0.9 * (1 - u), "#ffffff", NEON); } } }
    else if down && was_down { rod3(was_x, 6, high(was_y), sx + 0.1, 6, high(py), 0.7, "#ffffff", NEON); }
    finish_side3();
    was_x = sx; was_y = py; was_down = down;
    counter("STARS", w.stars, 4, 3, 34);
    if w.over >= 0 { plate(if w.fed { "YUM" } else { "IT FELL PAST" }, 56, 3, 48, if w.fed { "#7df7a8" } else { "#ff8d98" }); }
}
