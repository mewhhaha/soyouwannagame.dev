namespace tank_controls_lesson;
import stage;
import kit;
import std;
import math;

// The room is 90 x 90. Three fixed cameras each watch it from a different side, and the camera
// changes as the character crosses from one zone into another. With tank controls the
// buttons mean "turn" and "walk the way you face", which a camera cut cannot change.
// With camera-relative controls the buttons mean "walk toward the top of the screen", and a cut
// turns the room, so the same held button now points somewhere else.

let LOOP = 9.0;
let SPEED = 34.0;
let TURN = 2.6;       // radians per second
let ROOM = 90.0;
let LAG = 0.22;       // how long a player takes to notice a cut and change what they press

// Which way each camera looks, as a direction in the room. Screen "up" is this way.
let HEAD_X = [0.0, -1.0, 0.0];
let HEAD_Y = [-1.0, 0.0, 1.0];
let ZONE_COL = [SKY, GOLD, PINK];

struct Hero { x: f64 = 15, y: f64 = 78, h: f64 = -1.5708 }
struct World {
    hero: Hero = Hero {},
    zone: i64 = 0,
    prev: i64 = 0,           // the zone before this one
    seen: i64 = 0,           // the zone the player still thinks they are looking at
    lag: f64 = 0,
    flash: f64 = 0,
    wp: i64 = 1,
    held: Input = Input {},
    trail_x: f64[160] = [0.0; 160],
    trail_y: f64[160] = [0.0; 160],
    trail_n: i64 = 0,
    count: i64 = 0,
    tank: bool = true,
}
var w = World {};

// The corners of the walk: along the south, up the west side, across the north, down the east side.
let WP_X = [15.0, 15.0, 72.0, 72.0];
let WP_Y = [78.0, 22.0, 22.0, 78.0];

struct Block { x: f64, y: f64, w: f64, h: f64 }
let FURNITURE = [Block { 32, 36, 26, 14 }, Block { 20, 60, 22, 9 }, Block { 56, 58, 9, 9 }];

fn zone_of(x: f64, y: f64) -> i64 {
    if y >= 52 { return 0; }
    if x >= 45 { return 1; }
    return 2;
}

// How far inside a zone a point is, measured from the nearest border it shares with another zone.
fn depth_in(z: i64, x: f64, y: f64) -> f64 {
    if z == 0 { return y - 52; }
    if z == 1 { return min(52 - y, x - 45); }
    return min(52 - y, 45 - x);
}

fn wrap_angle(a: f64) -> f64 {
    var r = a;
    while r > PI { r -= 2 * PI; }
    while r < -PI { r += 2 * PI; }
    return r;
}

// What an autopilot player presses. In tank mode: turn toward the next corner, then walk.
// In camera mode: press the direction on the screen, as it looked a moment ago.
fn replay(world: World) -> Input {
    let h = world.hero;
    let dx = WP_X[world.wp] - h.x;
    let dy = WP_Y[world.wp] - h.y;
    let len = hypot(dx, dy);
    if world.tank {
        let err = wrap_angle(atan2(dy, dx) - h.h);
        let turn = if err > 0.1 { 1.0 } else if err < -0.1 { -1.0 } else { 0.0 };
        let walk = if abs(err) < 0.5 { -1.0 } else { 0.0 };
        return Input { x: turn, y: walk };
    }
    let fx = HEAD_X[world.seen];
    let fy = HEAD_Y[world.seen];
    let sx = (dx * -fy + dy * fx) / len;
    let sy = -(dx * fx + dy * fy) / len;
    return Input { x: sx, y: sy };
}

fn step(tank: bool) {
    let c = tick(replay(w));
    var h .= w.hero;
    w.held = Input { x: c.x, y: c.y };
    var vx = 0.0;
    var vy = 0.0;
    if tank {
        // Left and right turn the body. Up walks the way it faces, down backs up slowly.
        h.h += c.x * TURN * STEP;
        let speed = if c.y < 0 { -c.y * SPEED } else { -c.y * SPEED * 0.5 };
        vx = cos(h.h) * speed;
        vy = sin(h.h) * speed;
    } else {
        // The stick means a direction on the screen, so turn it into a direction in the room.
        let fx = HEAD_X[w.zone];
        let fy = HEAD_Y[w.zone];
        let m = min(1.0, hypot(c.x, c.y));
        let ix = c.x;
        let iy = -c.y;
        vx = (fx * iy + -fy * ix) * SPEED;
        vy = (fy * iy + fx * ix) * SPEED;
        if m > 0.1 { h.h = atan2(vy, vx); }
    }
    h.x = clamp(h.x + vx * STEP, 5.0, ROOM - 5);
    h.y = clamp(h.y + vy * STEP, 5.0, ROOM - 5);
    for b in FURNITURE {
        // Push the character out of the nearest side of any furniture it overlaps.
        let nx = clamp(h.x, b.x, b.x + b.w);
        let ny = clamp(h.y, b.y, b.y + b.h);
        let ddx = h.x - nx;
        let ddy = h.y - ny;
        let d = hypot(ddx, ddy);
        if d < 4 && d > 0.001 {
            h.x = nx + ddx / d * 4;
            h.y = ny + ddy / d * 4;
        }
    }
    if hypot(WP_X[w.wp] - h.x, WP_Y[w.wp] - h.y) < 4 { w.wp = (w.wp + 1) % 4; }

    // A cut happens the moment the character crosses into another zone.
    // Going straight back needs a few steps past the border, so one stumble cannot flicker the
    // camera between two angles.
    let z = zone_of(h.x, h.y);
    if z != w.zone && (z != w.prev || depth_in(z, h.x, h.y) > 10) {
        w.prev = w.zone;
        w.zone = z;
        w.flash = 0.1;
        w.lag = LAG;
    }
    w.flash = max(0.0, w.flash - STEP);
    w.lag -= STEP;
    if w.lag <= 0 { w.seen = w.zone; }

    w.count += 1;
    if w.count % 8 == 0 && w.trail_n < 160 {
        w.trail_x[w.trail_n] = h.x;
        w.trail_y[w.trail_n] = h.y;
        w.trail_n += 1;
    }
}

// ---- drawing ----

// The room in its own coordinates. The same call draws the map and the camera's picture.
fn draw_room(active: i64) {
    rect(0, 0, ROOM, ROOM, "#3a4152");
    for j in 0..6 {
        for i in 0..6 {
            if (i + j) % 2 == 0 { rect(i * 15, j * 15, 15, 15, "#434b5f"); }
        }
    }
    // Each zone has its own tint. The active one is lit.
    let a = if active == 0 { 0.34 } else { 0.12 };
    let b = if active == 1 { 0.34 } else { 0.12 };
    let c = if active == 2 { 0.34 } else { 0.12 };
    opacity(a); rect(0, 52, ROOM, ROOM - 52, SKY);
    opacity(b); rect(45, 0, ROOM - 45, 52, GOLD);
    opacity(c); rect(0, 0, 45, 52, PINK);
    opacity(1);
    line(0, 52, ROOM, 52, WHITE, 2, 2);
    line(45, 0, 45, 52, WHITE, 2, 2);
    // Rug, table with two chairs on one side, couch, plant: nothing is symmetric, so you can
    // tell which way the camera is turned.
    rect(26, 30, 38, 26, "#7a2f45");
    rect(28, 32, 34, 22, "#9b3d58");
    rect(32, 36, 26, 14, "#8a5a36");
    rect(34, 38, 22, 10, "#a8744a");
    rect(36, 31, 6, 3, "#c9c2a8");
    rect(48, 31, 6, 3, "#c9c2a8");
    rect(20, 60, 22, 9, "#4b6bd0");
    rect(20, 60, 22, 3, "#6384ec");
    rect(20, 60, 3, 9, "#3a56ad");
    ell(60.5, 62.5, 5, 5, "#1c7a56");
    ell(59.5, 61.5, 3.5, 3.5, LEAF);
    rect(ROOM - 3, 28, 3, 24, "#5a4332");
    rect(ROOM - 3, 30, 3, 3, RED);
    rect(ROOM - 3, 36, 3, 3, SUN);
    rect(ROOM - 3, 42, 3, 3, MINT);
    // The walls.
    box(0, 0, ROOM, ROOM, "#0e0f18");
    rect(-2, -2, ROOM + 4, 2, "#0e0f18");
    rect(-2, ROOM, ROOM + 4, 2, "#0e0f18");
    rect(-2, 0, 2, ROOM, "#0e0f18");
    rect(ROOM, 0, 2, ROOM, "#0e0f18");
}

// The character: a body and a nose, so you can see which way it faces.
fn draw_hero(h: Hero) {
    ell(h.x, h.y + 1, 4.6, 4.6, "#0a0c14");
    ell(h.x, h.y, 4.4, 4.4, INK);
    ell(h.x, h.y, 3.6, 3.6, MINT);
    let nx = cos(h.h);
    let ny = sin(h.h);
    quad(h.x + nx * 6.8, h.y + ny * 6.8, h.x + nx * 2.6 - ny * 2.4, h.y + ny * 2.6 + nx * 2.4,
         h.x + nx * 2.6 + ny * 2.4, h.y + ny * 2.6 - nx * 2.4, h.x + nx * 3, h.y + ny * 3, WHITE);
}

// A camera on the outside of the room, with the edges of its view.
fn draw_camera(zone: i64, active: bool) {
    let fx = HEAD_X[zone];
    let fy = HEAD_Y[zone];
    // Where it stands: just outside the wall that is behind it.
    let cx = 45 - fx * 50;
    let cy = 45 - fy * 50;
    let col = ZONE_COL[zone];
    let rx = -fy;
    let ry = fx;
    if active {
        line(cx, cy, 45 + fx * 45 + rx * 45, 45 + fy * 45 + ry * 45, col, 0, 0);
        line(cx, cy, 45 + fx * 45 - rx * 45, 45 + fy * 45 - ry * 45, col, 0, 0);
    } else {
        line(cx, cy, 45 + fx * 45 + rx * 45, 45 + fy * 45 + ry * 45, "#555a70", 2, 2);
        line(cx, cy, 45 + fx * 45 - rx * 45, 45 + fy * 45 - ry * 45, "#555a70", 2, 2);
    }
    let body = if active { col } else { "#555a70" };
    quad(cx + fx * 6 + rx * 5, cy + fy * 6 + ry * 5, cx + fx * 6 - rx * 5, cy + fy * 6 - ry * 5,
         cx - fx * 3 - rx * 5, cy - fy * 3 - ry * 5, cx - fx * 3 + rx * 5, cy - fy * 3 + ry * 5, body);
}

export "tank-controls" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let tank = toggle("tank");
    // Changing the scheme starts the walk over.
    if tank != w.tank { clock.started = false; }
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        w.tank = tank;
    }
    for i in steps {
        step(tank);
    }
    rect(0, 0, 160, 100, BG);

    // Left: the room as it really is, from above, with the cameras and the path walked so far.
    label("THE ROOM", 8, 4, STONE, 5.0);
    save();
    translate(8, 22);
    scale(0.74, 0.74);
    draw_room(w.zone);
    for k in w.trail_n {
        opacity(0.35 + 0.65 * (k + 1.0) / w.trail_n);
        ell(w.trail_x[k], w.trail_y[k], 1.1, 1.1, WHITE);
    }
    opacity(1);
    draw_hero(w.hero);
    for z in 3 { draw_camera(z, z == w.zone); }
    restore();

    // Right: what the active camera shows. Screen up is the way the camera looks.
    label("THE CAMERA", 82, 4, ZONE_COL[w.zone], 5.0);
    let ang = -1.5708 - atan2(HEAD_Y[w.zone], HEAD_X[w.zone]);
    save();
    translate(120, 58);
    rotate(ang);
    scale(0.82, 0.82);
    translate(-45, -45);
    draw_room(w.zone);
    draw_hero(w.hero);
    restore();
    if w.flash > 0 {
        opacity(0.8 * w.flash / 0.1);
        rect(83, 20, 74, 74, WHITE);
        opacity(1);
    }
    box(82.5, 20.5, 75, 75, ZONE_COL[w.zone]);

    // The buttons being held, as the player sees them.
    let l = w.held.x < -0.3;
    let r = w.held.x > 0.3;
    let u = w.held.y < -0.3;
    let d = w.held.y > 0.3;
    label(if tank { "TANK" } else { "RELATIVE" }, 5, 94, if tank { MINT } else { RED }, 5.0);
    let kx = 140.0;
    let ky = 12.0;
    rect(kx, ky - 8, 4, 3.5, if u { WHITE } else { "#333a4d" });
    rect(kx - 5, ky - 4, 4, 3.5, if l { WHITE } else { "#333a4d" });
    rect(kx, ky - 4, 4, 3.5, if d { WHITE } else { "#333a4d" });
    rect(kx + 5, ky - 4, 4, 3.5, if r { WHITE } else { "#333a4d" });
}
