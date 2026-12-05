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
let ROAD = 50.0;             // y of the main street
let DAY_RATE = 0.8;          // game hours per second while the clock runs
let SLOT = 2.6;              // hours per random plan in wander mode

// Places: 0 and 1 houses, 2 bakery, 3 inn, 4 forge, 5 shrine, 6 square.
fn door_x(p: i64) -> f64 {
    if p == 0 { return 22.0; }
    if p == 1 { return 58.0; }
    if p == 2 { return 98.0; }
    if p == 3 { return 136.0; }
    if p == 4 { return 28.0; }
    if p == 5 { return 118.0; }
    return 80.0;
}
fn door_y(p: i64) -> f64 {
    if p <= 3 { return 40.0; }
    if p <= 5 { return 60.0; }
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
    if c == 3 { return "#8ae2cf"; }
    return "#c0a0ff";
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

// Where along the route a walker is after walking `d` units.
fn along(a: i64, b: i64, d: f64) {
    let l1 = abs(door_y(a) - ROAD);
    let l2 = abs(door_x(a) - door_x(b));
    let dir_y = if door_y(a) < ROAD { 1.0 } else { -1.0 };
    let dir_x = if door_x(b) > door_x(a) { 1.0 } else { -1.0 };
    let end_y = if door_y(b) < ROAD { -1.0 } else { 1.0 };
    if d <= l1 {
        at_x = door_x(a);
        at_y = door_y(a) + dir_y * d;
    } else if d <= l1 + l2 {
        at_x = door_x(a) + dir_x * (d - l1);
        at_y = ROAD;
    } else {
        at_x = door_x(b);
        at_y = ROAD + end_y * (d - l1 - l2);
    }
}

// Position as a pure function of the hour: that is the whole trick.
fn locate(c: i64, h: f64, wander: bool) {
    find_leg(c, h, wander);
    let len = route_len(leg_from, leg_to);
    let walked = (h - leg_start) * WALK;
    at_walked = walked;
    if walked < len {
        along(leg_from, leg_to, walked);
        at_moving = true;
    } else {
        at_x = door_x(leg_to);
        at_y = door_y(leg_to);
        at_moving = false;
    }
}

fn building(x: f64, y: f64, w: f64, h: f64, roof: const u8[:], name: const u8[:], door_below: bool) {
    rect(x + 1, y + 2, w, h, "#00000055");
    rect(x, y, w, h, "#3a2c34");
    rect(x + 1.2, y + 1.2, w - 2.4, h - 2.4, roof);
    // Roof ridge and tiles.
    rect(x + 1.2, y + h / 2 - 0.5, w - 2.4, 1.0, "#00000040");
    // The name goes on the side away from the door, where people stand when indoors.
    label(name, x + w / 2, if door_below { y + 2.5 } else { y + h - 6.5 }, "#1a1220", 3.6, 1);
}

fn clock_face(x: f64, y: f64, h: f64) {
    ell(x, y, 8.2, 8.2, "#05060f");
    ell(x, y, 7.2, 7.2, "#f3f4ff");
    for i in 12 {
        let a = i * PI / 6;
        rect(x + sin(a) * 6 - 0.3, y - cos(a) * 6 - 0.3, 0.6, 0.6, "#0e0f26");
    }
    let hh = h % 12.0;
    let ha = hh * PI / 6;
    let ma = (h % 1.0) * 2 * PI;
    line(x, y, x + sin(ha) * 4, y - cos(ha) * 4, "#0e0f26");
    line(x, y, x + sin(ma) * 6, y - cos(ma) * 6, RED);
    ell(x, y, 0.9, 0.9, "#0e0f26");
}

fn digits(h: f64, x: f64, y: f64) {
    let whole = floor(h);
    let minutes = floor((h - whole) * 60);
    label_number(floor(whole / 10), 0, x, y, WHITE, 6);
    label_number(whole % 10, 0, x + 3.6, y, WHITE, 6);
    label(":", x + 7.2, y, WHITE, 6);
    label_number(floor(minutes / 10), 0, x + 10.8, y, WHITE, 6);
    label_number(minutes % 10, 0, x + 14.4, y, WHITE, 6);
}

fn darkness(h: f64) -> f64 {
    if h < 5.0 || h >= 21.0 { return 1.0; }
    if h < 7.0 { return 1.0 - (h - 5.0) / 2.0; }
    if h >= 19.0 { return (h - 19.0) / 2.0; }
    return 0.0;
}

export "npc-schedules" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let run = toggle("run");
    let wander = toggle("wander");
    let hour = if run { (6.0 + time * DAY_RATE) % 24.0 } else { clamp(number_control("hour", 9.0), 0.0, 23.99) };

    // The village.
    rect(0, 0, 160, 100, "#2c5a3c");
    for i in 14 {
        rect(6 + (i * 37) % 150, 18 + (i * 53) % 60, 2.5, 1.5, "#34683f");
    }
    rect(0, 42, 160, 16, "#b79b6e");
    rect(0, 42, 160, 1, "#8a7350");
    rect(0, 57, 160, 1, "#8a7350");
    // The square.
    ell(80, ROAD, 13, 8, "#c8ad7d");
    ell(80, ROAD, 3, 2.2, "#4a6a8a");
    ell(80, ROAD, 2.2, 1.5, "#8fc4e8");
    building(10, 20, 24, 20, "#a85a4a", "House", true);
    building(46, 20, 24, 20, "#a85a4a", "House", true);
    building(86, 20, 24, 20, "#c98a4a", "Bakery", true);
    building(122, 20, 28, 20, "#7a5aa8", "Inn", true);
    building(16, 60, 24, 18, "#8a4a4a", "Forge", false);
    building(106, 60, 24, 18, "#4a8a8a", "Shrine", false);
    tree(60, 76, 0.7);
    tree(78, 74, 0.55);
    tree(92, 77, 0.65);
    tree(148, 74, 0.7);
    tree(5, 74, 0.6);
    // Doors.
    for p in 6 {
        let up = door_y(p) < ROAD;
        rect(door_x(p) - 2, if up { door_y(p) - 3 } else { door_y(p) }, 4, 3, "#2a1c18");
    }

    // Everyone, found from the hour alone. Sorted by height so nearer people draw on top.
    var best = -1;
    var best_d = 14.0;
    var xs = [0.0; 5];
    var ys = [0.0; 5];
    var inside = [false; 5];
    for c in PEOPLE {
        locate(c, hour, wander);
        // People standing in the square spread out; people at a door are indoors.
        var x = at_x;
        var y = at_y;
        let place = leg_to;
        if !at_moving && place == 6 { x += (c - 2) * 5.0; y += (c % 2) * 3.0 - 1.5; }
        let indoors = !at_moving && place != 6;
        if indoors { y += if door_y(place) < ROAD { -4.0 } else { 4.0 }; }
        xs[c] = x;
        ys[c] = y;
        inside[c] = indoors;
        let d = hypot(px - x, py - y);
        if hover && d < best_d { best_d = d; best = c; }
    }
    // With nobody pointing, the strip below walks through each person in turn.
    let chosen = if best >= 0 { best } else { floor(time / 6.0) as i64 % PEOPLE };

    for c in PEOPLE {
        let x = xs[c];
        let y = ys[c];
        opacity(if inside[c] { 0.4 } else { 1.0 });
        ell(x, y + 1.6, 3, 1.3, "#00000066");
        ell(x, y, 2.6, 3.0, person_colour(c));
        ell(x, y - 3.4, 1.9, 1.9, "#ffe2b8");
        opacity(1);
        if c == chosen { ring(x, y - 1, 6, WHITE, 1.5, 1.5); }
    }

    // Night.
    let night = darkness(hour);
    opacity(0.55 * night);
    rect(0, 0, 160, 100, "#0a1040");
    opacity(1);

    // The clock.
    opacity(0.75);
    rect(3, 3, 50, 16, "#05060f");
    opacity(1);
    clock_face(13, 11, hour);
    digits(hour, 25, 4.5);
    label(if night > 0.5 { "night" } else { "day" }, 25, 12.5, "#9aa0c8", 4);
    if wander { label("wandering", 156, 5, GOLD, 4.4, 2); }
    else { label("timetable", 156, 5, MOSS, 4.4, 2); }

    // The timetable of the chosen person: a day on one line.
    opacity(0.82);
    rect(0, 80, 160, 20, "#05060f");
    opacity(1);
    label(person_name(chosen), 8, 81.6, person_colour(chosen), 4.6);
    if wander {
        label("no timetable: a random place every few hours", 152, 81.8, "#9aa0c8", 3.8, 2);
    } else {
        locate(chosen, hour, false);
        label(if at_moving { "walking to" } else { "at" }, 112, 81.8, "#9aa0c8", 3.8);
        label(place_name(leg_to), 152, 81.8, place_colour(leg_to), 4, 2);
        for i in STOPS {
            let h0 = TIME_H[chosen * STOPS + i];
            let h1 = if i + 1 < STOPS { TIME_H[chosen * STOPS + i + 1] } else { 24.0 };
            let p = TIME_P[chosen * STOPS + i];
            let x0 = 8 + h0 * 6.0;
            rect(x0, 88, (h1 - h0) * 6.0 - 0.6, 6, place_colour(p));
            if (h1 - h0) * 6.0 > 17 { label(place_name(p), x0 + (h1 - h0) * 3.0, 89, "#1a1220", 3.6, 1); }
        }
    }
    for q in 5 {
        label_number(q * 6, 0, 8 + q * 36, 94.4, "#7b83b8", 3.4, 1);
    }
    rect(8 + hour * 6.0 - 0.5, 85, 1.0, 11, WHITE);
}
