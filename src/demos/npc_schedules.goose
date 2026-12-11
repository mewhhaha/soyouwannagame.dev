namespace npc_schedules_lesson;
import stage;
import std;
import math;

// Clockwork townspeople. Nobody in the village is simulated. Each person has a timetable:
// "from this hour, head for that place". The world clock is the only thing that moves, and a
// person's position is a pure function of it: find the entry for the hour, and if the hour is
// within a short walk of its start, the person is partway along the road from the previous
// place. Rewind the clock and everyone walks backwards to where they were.

let PEOPLE = 5;
let STOPS = 6;               // entries per timetable
let WALK = 45.0;             // road units walked per hour
let ROAD = 49.0;             // y of the main Clock Town promenade
let DAY_RATE = 0.8;          // game hours per second while the clock runs
let SLOT = 2.6;              // hours per random plan in wander mode

// Places aligned with the 3D Clock Town plaza:
// 0 House (NW), 1 House (N cottage), 2 Bakery (N center), 3 Inn (NE), 4 Forge (SW), 5 Shrine (SE), 6 Square (Fountain).
fn door_x(p: i64) -> f64 {
    if p == 0 { return 26.0; }
    if p == 1 { return 55.0; }
    if p == 2 { return 84.0; }
    if p == 3 { return 134.0; }
    if p == 4 { return 28.0; }
    if p == 5 { return 132.0; }
    return 80.0;
}
fn door_y(p: i64) -> f64 {
    if p <= 3 { return 34.0; }
    if p <= 5 { return 63.0; }
    return ROAD;
}
fn place_name(p: i64) -> const u8[:] {
    if p == 0 || p == 1 { return "House"; }
    if p == 2 { return "Bakery"; }
    if p == 3 { return "Inn"; }
    if p == 4 { return "Forge"; }
    if p == 5 { return "Shrine"; }
    return "Square";
}
fn place_colour(p: i64) -> const u8[:] {
    if p == 0 { return "#6fa8ff"; }
    if p == 1 { return "#5ad0e8"; }
    if p == 2 { return "#ffb35c"; }
    if p == 3 { return "#c77dff"; }
    if p == 4 { return "#ff6b6b"; }
    if p == 5 { return "#8ae2cf"; }
    return "#ffe27a";
}
fn person_name(c: i64) -> const u8[:] {
    if c == 0 { return "Baker"; }
    if c == 1 { return "Smith"; }
    if c == 2 { return "Child"; }
    if c == 3 { return "Priest"; }
    return "Guard";
}
fn person_colour(c: i64) -> const u8[:] {
    if c == 0 { return "#ffb35c"; }
    if c == 1 { return "#ff6b6b"; }
    if c == 2 { return "#ffe27a"; }
    if c == 3 { return "#6ef2d6"; }
    return "#b89aff";
}

// The timetables: from this hour (first row), be at that place (second row).
let TIME_H = [0.0, 5.0, 12.0, 13.5, 18.0, 21.5,     // baker
              0.0, 7.0, 12.0, 13.0, 17.5, 20.0,     // smith
              0.0, 8.0, 11.5, 14.0, 17.0, 19.0,     // child
              0.0, 7.0, 9.0, 10.0, 15.0, 17.0,      // priest
              0.0, 6.0, 10.0, 13.0, 18.0, 22.0];    // guard
let TIME_P = [1, 2, 6, 2, 3, 1,
              0, 4, 3, 4, 6, 0,
              0, 6, 0, 5, 6, 0,
              5, 6, 2, 5, 3, 5,
              1, 6, 5, 6, 3, 1];

// The leg a person is on at hour `h`: from one place to another, started at `start`.
var leg_from = 0;
var leg_to = 0;
var leg_start = 0.0;

fn pick(c: i64, k: i64) -> i64 {
    var x = c * 7919 + (k + 40) * 104729;
    x = (x * 1103515245 + 12345) % 2147483648;
    return (x / 65536) % 7;
}

fn find_leg(c: i64, h: f64, wander: bool) {
    if wander {
        // No timetable: every few hours a new place picked at random.
        let k = floor(h / SLOT) as i64;
        leg_from = pick(c, k - 1);
        leg_to = pick(c, k);
        leg_start = k * SLOT;
        return;
    }
    var k = 0;
    for i in STOPS {
        if TIME_H[c * STOPS + i] <= h { k = i; }
    }
    leg_to = TIME_P[c * STOPS + k];
    leg_from = TIME_P[c * STOPS + (k + STOPS - 1) % STOPS];
    leg_start = TIME_H[c * STOPS + k];
}

// The road between two doors: out to the street, along it, in to the other door.
fn route_len(a: i64, b: i64) -> f64 {
    if a == b { return 0.0; }
    return abs(door_y(a) - ROAD) + abs(door_x(a) - door_x(b)) + abs(door_y(b) - ROAD);
}

var at_x = 0.0;
var at_y = 0.0;
var at_moving = false;
var at_walked = 0.0;
var at_dir = 1.0;

// Where along the route a walker is after walking `d` units.
fn along(a: i64, b: i64, d: f64, person_idx: i64) {
    let l1 = abs(door_y(a) - ROAD);
    let l2 = abs(door_x(a) - door_x(b));
    let dir_y = if door_y(a) < ROAD { 1.0 } else { -1.0 };
    let dir_x = if door_x(b) > door_x(a) { 1.0 } else { -1.0 };
    let end_y = if door_y(b) < ROAD { -1.0 } else { 1.0 };
    if d <= l1 {
        at_x = door_x(a);
        at_y = door_y(a) + dir_y * d;
        at_dir = 0.0;
    } else if d <= l1 + l2 {
        at_x = door_x(a) + dir_x * (d - l1);
        at_y = ROAD;
        at_dir = dir_x;
    } else {
        at_x = door_x(b);
        at_y = ROAD + end_y * (d - l1 - l2);
        at_dir = 0.0;
    }
    // Smoothly skirt around the central Clock Town fountain (80, 49) — pure function of position so rewind is exact!
    let fx = abs(at_x - 80.0);
    let fy = abs(at_y - ROAD);
    if fx < 15.5 && fy < 12.0 {
        let u = (1.0 - fx / 15.5) * (1.0 - fy / 12.0);
        let side = if person_idx % 2 == 0 { -1.0 } else { 1.0 };
        at_y += side * 12.0 * sin(u * PI * 0.5);
    }
}

// Position as a pure function of the hour: that is the whole trick.
fn locate(c: i64, h: f64, wander: bool) {
    find_leg(c, h, wander);
    let len = route_len(leg_from, leg_to);
    let walked = (h - leg_start) * WALK;
    at_walked = walked;
    if walked < len {
        along(leg_from, leg_to, walked, c);
        at_moving = true;
    } else {
        at_x = door_x(leg_to);
        at_y = door_y(leg_to);
        at_moving = false;
        at_dir = 0.0;
    }
}

// ---- Clock Town architecture, atmospheric lighting & Majora's Mask clock ----

fn sky_night(h: f64) -> f64 {
    if h < 5.0 || h >= 21.0 { return 1.0; }
    if h < 7.5 { return 1.0 - (h - 5.0) / 2.5; }
    if h >= 18.5 { return (h - 18.5) / 2.5; }
    return 0.0;
}

fn sky_dawn(h: f64) -> f64 {
    if h >= 4.8 && h <= 8.5 {
        return sin(clamp((h - 4.8) / 3.7, 0.0, 1.0) * PI);
    }
    return 0.0;
}

fn sky_dusk(h: f64) -> f64 {
    if h >= 16.5 && h <= 20.5 {
        return sin(clamp((h - 16.5) / 4.0, 0.0, 1.0) * PI);
    }
    return 0.0;
}

fn time_phase(h: f64) -> const u8[:] {
    if h >= 5.0 && h < 8.0 { return "DAWN"; }
    if h >= 8.0 && h < 17.0 { return "DAY"; }
    if h >= 17.0 && h < 20.0 { return "DUSK"; }
    return "NIGHT";
}

// Shop doorway, glowing warm windows at dusk/night, and clean dark-pill building nameplate.
fn decorate_building(p: i64, sign_x: f64, sign_y: f64, lamp_glow: f64) {
    let dx = door_x(p);
    let dy = door_y(p);
    let top_row = dy < ROAD;
    let wy = if top_row { dy - 4.5 } else { dy + 1.2 };

    // Wooden arched shop doorway & awning trim.
    round_rect(dx - 2.6, wy, 5.2, 3.6, 1.0, "#241610");
    round_rect(dx - 2.0, wy + 0.5, 4.0, 2.8, 0.7, if lamp_glow > 0.2 { "#f2b84b" } else { "#5e3d28" });

    // Twin warm glowing shop windows flanking the door!
    let win_col = if lamp_glow > 0.15 { "#ffe082" } else { "#2c3d4d" };
    round_rect(dx - 9.5, wy + 0.4, 4.2, 2.8, 0.6, "#2c1e16");
    rect(dx - 9.0, wy + 0.9, 3.2, 1.8, win_col);
    round_rect(dx + 5.3, wy + 0.4, 4.2, 2.8, 0.6, "#2c1e16");
    rect(dx + 5.8, wy + 0.9, 3.2, 1.8, win_col);

    // Warm golden lantern light spilling onto the cobblestones at dusk & night!
    if lamp_glow > 0.05 {
        additive(true);
        opacity(lamp_glow * 0.78);
        radial_glow(dx, if top_row { dy + 1.0 } else { dy - 1.0 }, 11.5, "rgba(255,194,76,0.58)", "rgba(255,140,30,0.0)");
        radial_glow(dx - 7.4, wy + 1.8, 6.2, "rgba(255,208,92,0.45)", "rgba(255,140,30,0.0)");
        radial_glow(dx + 7.4, wy + 1.8, 6.2, "rgba(255,208,92,0.45)", "rgba(255,140,30,0.0)");
        opacity(1);
        additive(false);
    }

    // Crisp floating Clock Town building nameplate pill.
    let nm = place_name(p);
    let pw = if nm.len >= 6 { 23.0 } else if nm.len >= 5 { 20.5 } else { 16.0 };
    round_rect(sign_x - pw * 0.5, sign_y, pw, 5.4, 1.4, "rgba(12,10,18,0.82)");
    box(sign_x - pw * 0.5 + 0.2, sign_y + 0.2, pw - 0.4, 5.0, place_colour(p));
    label(nm, sign_x, sign_y + 1.0, "#f5f0e2", 3.4, 1);
}

// Charming animated cape-wearing Clock Town villager with role headwear & floating name badge.
fn draw_villager(c: i64, x: f64, y: f64, moving: bool, walked: f64, indoors: bool, selected: bool, time: f64) {
    let bob = if moving { abs(sin(walked * 0.85)) * 1.1 } else { 0.0 };
    let flutter = if moving { sin(walked * 0.85) * 1.2 } else { sin(time * 2.5 + c) * 0.35 };
    let col = person_colour(c);

    // Selection glow ring under the chosen townsfolk.
    if selected {
        additive(true);
        radial_glow(x, y, 8.2, "rgba(255,228,118,0.42)", "rgba(255,210,70,0.0)");
        additive(false);
        ring_w(x, y, 5.6 + 0.6 * sin(time * 5.0), "#ffe678", 0.85, 2.0, 1.4);
    }

    opacity(if indoors { 0.52 } else { 1.0 });
    // Soft ground shadow.
    ell(x, y + 1.8, 3.2, 1.35, "rgba(0,0,0,0.48)");

    // Fluttering Clock Town cloak/cape behind shoulders.
    tri(x - 2.4, y - 2.2 - bob, x + 2.4, y - 2.2 - bob, x + flutter * 0.9, y + 2.2 - bob, "#1b1424");
    tri(x - 2.1, y - 2.0 - bob, x + 2.1, y - 2.0 - bob, x + flutter * 0.8, y + 1.7 - bob, col);

    // Tunic torso.
    ell(x, y - 0.6 - bob, 2.2, 2.5, col);
    ell(x, y - 1.1 - bob, 1.4, 1.6, "rgba(255,255,255,0.22)");

    // Cute villager head & role-specific Clock Town headwear!
    let hy = y - 3.6 - bob;
    ell(x, hy, 2.0, 2.0, "#ffe0b6");
    if c == 0 {
        // Baker: puffy white chef toque hat!
        ell(x, hy - 2.0, 2.1, 1.4, "#ffffff");
        rect(x - 1.6, hy - 1.4, 3.2, 1.0, "#e6ecf5");
    } else if c == 1 {
        // Smith: dark bandana & apron strap.
        arc_fill(x, hy, 2.1, PI, 2.0 * PI, "#5c2525");
        rect(x - 2.0, hy - 0.8, 4.0, 0.7, "#ff8a7a");
    } else if c == 2 {
        // Child: playful pointed green Clock Town cap!
        tri(x - 2.2, hy - 0.6, x + 2.2, hy - 0.6, x + 0.4 + flutter * 0.5, hy - 3.8, "#38b864");
    } else if c == 3 {
        // Priest: ornate teal hood & golden circlet.
        arc_fill(x, hy, 2.3, PI * 0.85, PI * 2.15, "#2b7e78");
        rect(x - 1.8, hy - 1.0, 3.6, 0.65, "#ffd866");
    } else {
        // Guard: crested Clock Town steel helmet with purple plume!
        arc_fill(x, hy, 2.2, PI, 2.0 * PI, "#8f9cb8");
        tri(x, hy - 2.0, x - 1.8, hy - 4.0, x + 1.2, hy - 3.2, "#c294ff");
    }
    opacity(1);

    // Clean floating name badge above the selected villager (and subtle tag for others outdoors).
    if selected {
        let nm = person_name(c);
        let bw = 20.0;
        let by = max(19.5, hy - 9.0);
        round_rect(x - bw * 0.5, by, bw, 5.2, 1.4, "rgba(10,8,18,0.88)");
        box(x - bw * 0.5 + 0.2, by + 0.2, bw - 0.4, 4.8, col);
        label(nm, x, by + 0.9, col, 3.4, 1);
    }
}

// Iconic ornate Majora's Mask sun-moon clock dial!
fn draw_majora_clock(x: f64, y: f64, h: f64) {
    // Outer ornate dark bronze & gold sunburst bezel.
    ell(x, y, 9.6, 9.6, "#140e08");
    for t in 12 {
        let a = t * PI / 6.0;
        line_w(x + cos(a) * 8.2, y + sin(a) * 8.2, x + cos(a) * 10.1, y + sin(a) * 10.1, "#e5b84b", 0.95);
    }
    ring_w(x, y, 8.8, "#f0c85c", 1.1);

    // Rotating Sun-Moon sky disc inside the clock face!
    // At noon (12:00) the radiant Sun sits at top; at midnight (0:00) the Moon sits at top!
    let rot = (h / 24.0) * 2.0 * PI;
    save();
    translate(x, y);
    // Upper sky half & lower twilight half.
    ell(0, 0, 7.8, 7.8, "#162042");
    arc_fill(0, 0, 7.8, PI, 2.0 * PI, "#2a568a");
    // Sun orbits with the hour: at h=12 -> angle = -PI/2 (top).
    let sun_a = rot + PI / 2.0;
    let sx = cos(sun_a) * 4.2;
    let sy = sin(sun_a) * 4.2;
    additive(true);
    radial_glow(sx, sy, 4.2, "rgba(255,216,74,0.85)", "rgba(255,160,20,0.0)");
    additive(false);
    ell(sx, sy, 2.1, 2.1, "#ffd84d");
    ell(sx, sy, 1.3, 1.3, "#fff6c2");

    // Silver-blue Crescent Moon opposite the Sun!
    let mx = -sx;
    let my = -sy;
    ell(mx, my, 1.85, 1.85, "#b8dcff");
    ell(mx + 0.7, my - 0.4, 1.45, 1.45, "#182446");
    restore();

    // Ornate golden clock hands & central jewel boss.
    let ha = (h % 12.0) * PI / 6.0;
    let ma = (h % 1.0) * 2.0 * PI;
    line_w(x, y, x + sin(ha) * 4.6, y - cos(ha) * 4.6, "#ffea96", 1.1);
    line_w(x, y, x + sin(ma) * 6.5, y - cos(ma) * 6.5, "#ff685c", 0.7);
    ell(x, y, 1.2, 1.2, "#ffd447");
    ell(x, y, 0.5, 0.5, "#4a2c08");
}

fn digits(h: f64, x: f64, y: f64) {
    let whole = floor(h);
    let minutes = floor((h - whole) * 60);
    label_number(floor(whole / 10), 0, x, y, "#fff5d6", 5.6);
    label_number(whole % 10, 0, x + 3.4, y, "#fff5d6", 5.6);
    label(":", x + 6.8, y, "#f0c85c", 5.6);
    label_number(floor(minutes / 10), 0, x + 10.2, y, "#fff5d6", 5.6);
    label_number(minutes % 10, 0, x + 13.6, y, "#fff5d6", 5.6);
}

export "npc-schedules" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let run = toggle("run");
    let wander = toggle("wander");
    let hour = if run { (6.0 + time * DAY_RATE) % 24.0 } else { clamp(number_control("hour", 9.0), 0.0, 23.99) };

    let night = sky_night(hour);
    let dawn = sky_dawn(hour);
    let dusk = sky_dusk(hour);
    let lamp_glow = clamp(night + dusk * 0.7 + dawn * 0.35, 0.0, 1.0);

    // 3D Blender sunlit Clock Town plaza diorama!
    draw_image("blender/clock-town.webp", 0, 0, W, H);

    // Extra cozy Clock Town cottage tucked cleanly into the N-NW niche for House #2 (place 1).
    round_rect(45.5, 16.5, 19.5, 14.5, 2.2, "rgba(0,0,0,0.42)");
    round_rect(45.0, 14.5, 19.5, 14.8, 2.2, "#467085");
    grad_rect(46.0, 15.5, 17.5, 12.8, "#6096b0", "#3d667a", false);
    line_w(46.5, 21.8, 63.0, 21.8, "rgba(255,244,210,0.35)", 0.8);

    // Subtle animated sparkles on the central Clock Town fountain water!
    additive(true);
    let rip = 2.0 + ((time * 3.5) % 6.0);
    opacity(0.45 * (1.0 - (rip - 2.0) / 6.0));
    ring_w(80, 49, rip, "#bceeff", 0.6);
    opacity(1);
    additive(false);

    // Architectural doorways, dusk/night glowing windows, and crisp building nameplates!
    decorate_building(0, 26, 22.8, lamp_glow);
    decorate_building(1, 55, 22.8, lamp_glow);
    decorate_building(2, 84, 18.0, lamp_glow);
    decorate_building(3, 134, 19.0, lamp_glow);
    decorate_building(4, 28, 71.0, lamp_glow);
    decorate_building(5, 132, 71.0, lamp_glow);

    // Everyone, found from the hour alone.
    var best = -1;
    var best_d = 14.0;
    var xs = [0.0; 5];
    var ys = [0.0; 5];
    var movs = [false; 5];
    var walks = [0.0; 5];
    var inside = [false; 5];
    for c in PEOPLE {
        locate(c, hour, wander);
        var x = at_x;
        var y = at_y;
        let place = leg_to;
        // People gathered at the Square spread cleanly around the stone rim of the fountain!
        if !at_moving && place == 6 {
            let ang = -2.55 + (c as f64) * 1.25;
            x = 80.0 + cos(ang) * 15.5;
            y = 49.0 + sin(ang) * 11.2;
        }
        let indoors = !at_moving && place != 6;
        if indoors { y += if door_y(place) < ROAD { -3.2 } else { 3.2 }; }
        xs[c] = x;
        ys[c] = y;
        movs[c] = at_moving;
        walks[c] = at_walked;
        inside[c] = indoors;
        let d = hypot(px - x, py - y);
        if hover && d < best_d { best_d = d; best = c; }
    }
    let chosen = if best >= 0 { best } else { floor(time / 6.0) as i64 % PEOPLE };

    // Draw villagers sorted softly by y so foreground figures overlap naturally.
    for c in PEOPLE {
        draw_villager(c, xs[c], ys[c], movs[c], walks[c], inside[c], c == chosen, time);
    }

    // Dynamic Majora's Mask dawn / dusk / night atmospheric tinting over the plaza!
    if dawn > 0.01 {
        opacity(0.24 * dawn);
        grad_rect(0, 0, W, 80, "#ff9966", "#ffd480", false);
        opacity(1);
    }
    if dusk > 0.01 {
        opacity(0.30 * dusk);
        grad_rect(0, 0, W, 80, "#9e3866", "#ff8442", false);
        opacity(1);
    }
    if night > 0.01 {
        opacity(0.50 * night);
        grad_rect(0, 0, W, 80, "#070c2e", "#101b4d", false);
        opacity(1);
        // Re-boost glowing warm shop windows through the moonlight!
        additive(true);
        opacity(0.45 * night);
        for p in 6 {
            radial_glow(door_x(p), door_y(p), 9.5, "rgba(255,204,92,0.55)", "rgba(255,140,30,0.0)");
        }
        opacity(1);
        additive(false);
    }

    // Iconic Ornate Majora's Mask Sun-Moon Clock HUD at top-left!
    round_rect(2.5, 1.5, 56.0, 18.2, 2.8, "rgba(10,8,16,0.88)");
    box(2.7, 1.7, 55.6, 17.8, "rgba(232,188,88,0.62)");
    draw_majora_clock(13.2, 10.6, hour);
    digits(hour, 25.0, 3.8);
    let ph_col = if night > 0.5 { "#8eb8ff" } else if dusk > 0.3 { "#ffaa6e" } else if dawn > 0.3 { "#ffd088" } else { "#ffe67a" };
    label(time_phase(hour), 25.0, 11.8, ph_col, 3.8);

    // Top-right Mode badge.
    round_rect(118.0, 2.5, 39.5, 8.2, 2.0, "rgba(10,8,16,0.86)");
    box(118.2, 2.7, 39.1, 7.8, if wander { "rgba(255,212,71,0.55)" } else { "rgba(62,213,152,0.55)" });
    label(if wander { "WANDERING" } else { "TIMETABLE" }, 137.8, 4.6, if wander { GOLD } else { MOSS }, 3.8, 1);

    // Ornate Majora's Mask bottom schedule timeline (y = 79.5 .. 100).
    grad_rect(0, 79.5, W, 20.5, "rgba(9,8,16,0.94)", "rgba(5,5,12,0.98)", false);
    rect(0, 79.5, W, 0.7, "#c99f44");

    label(person_name(chosen), 8, 81.2, person_colour(chosen), 4.5);
    if wander {
        label("NO TIMETABLE: RANDOM PLACE EVERY FEW HOURS", 152, 81.6, "#a6b0cc", 3.4, 2);
    } else {
        locate(chosen, hour, false);
        label(if at_moving { "walking to" } else { "at" }, 114, 81.6, "#9aa6c4", 3.6, 2);
        label(place_name(leg_to), 152, 81.3, place_colour(leg_to), 4.1, 2);
        for i in STOPS {
            let h0 = TIME_H[chosen * STOPS + i];
            let h1 = if i + 1 < STOPS { TIME_H[chosen * STOPS + i + 1] } else { 24.0 };
            let p = TIME_P[chosen * STOPS + i];
            let x0 = 8 + h0 * 6.0;
            let bw = (h1 - h0) * 6.0 - 0.8;
            round_rect(x0, 87.5, bw, 6.2, 1.2, place_colour(p));
            if bw > 17.0 { label(place_name(p), x0 + bw * 0.5, 88.7, "#140e1a", 3.5, 1); }
        }
    }
    for q in 5 {
        label_number(q * 6, 0, 8 + q * 36, 94.5, "#949ec0", 3.4, 1);
    }
    // Glowing golden current-hour timeline needle & diamond cap.
    let nx = 8.0 + hour * 6.0;
    rect(nx - 0.55, 86.2, 1.1, 9.5, "#ffffff");
    tri(nx, 87.2, nx - 2.0, 84.4, nx + 2.0, 84.4, "#ffd84d");
}
