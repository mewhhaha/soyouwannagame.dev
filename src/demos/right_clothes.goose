namespace right_clothes_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// Every room has a list of clothes that belong there. A guard who sees you asks one question: are
// these clothes on the list? A few people know every face, and to them no costume helps.

let LOOP = 30.0;
// Rooms: 0 garden, 1 kitchen, 2 vault
let ROOMS = ["GARDEN", "KITCHEN", "VAULT"];
let CLOTHES = ["GUEST", "COOK", "GUARD"];
let FITS = [[true, true, true], [false, true, true], [false, false, true]];

struct Watcher { x: f64, y: f64, ax: f64, bx: f64, yaw: f64, chief: bool, coat: i64 }
let POSTS = [Watcher { 34, 46, 18, 44, 0, false, 2 }, Watcher { 78, 82, 66, 92, 0, false, 1 }, Watcher { 82, 30, 66, 96, 0, true, 1 }, Watcher { 130, 58, 120, 146, 0, false, 2 }];
let RACKS = [[60.0, 92.0, 1.0], [101.0, 64.0, 2.0]];

struct World { x: f64 = 14, y: f64 = 78, face: f64 = 0, foot: f64 = 0, moving: bool = false, wear: i64 = 0, doubt: f64[4] = [0; 4], yaw: f64[4] = [0; 4], seen: bool[4] = [false; 4], caught: f64 = -9, times: i64 = 0, got: bool = false, swap: f64 = -9, x4: f64[4] = [34.0, 78.0, 82.0, 130.0] }
var w = World {};

fn room_at(x: f64) -> i64 { return if x < 54 { 0 } else if x < 109 { 1 } else { 2 }; }
fn blocked(x: f64, y: f64) -> bool {
    if x < 6 || x > 154 || y < 20 || y > 96 { return true; }
    if abs(x - 54) < 3 && !(y > 66 && y < 82) { return true; }
    if abs(x - 109) < 3 && !(y > 40 && y < 56) { return true; }
    // The kitchen table.
    return abs(x - 82) < 13 && abs(y - 56) < 7;
}
fn clear(ax: f64, ay: f64, bx: f64, by: f64) -> bool { for k in 16 { let u = (k + 0.5) / 16; if blocked(ax + (bx - ax) * u, ay + (by - ay) * u) { return false; } } return true; }

fn step(ctrl: Pad, chiefs: bool, quick: f64) {
    let now = sim_time();
    if w.caught > 0 { if now - w.caught > 1.8 { let n = w.times; w = World { times: n, .. }; } return; }
    let n = hypot(ctrl.x, ctrl.y);
    w.moving = n > 0 && now - w.swap > 0.5;
    if w.moving {
        w.face = atan2(ctrl.y, ctrl.x);
        let vx = ctrl.x / n * 24 * STEP; let vy = ctrl.y / n * 24 * STEP;
        if !blocked(w.x + vx * 5, w.y) { w.x += vx; }
        if !blocked(w.x, w.y + vy * 5) { w.y += vy; }
        w.foot += 24 * STEP / 10;
    }
    if ctrl.action_pressed || ctrl.jump_pressed { for k in RACKS { if hypot(w.x - k[0], w.y - k[1]) < 11 { w.wear = if w.wear == k[2] as i64 { 0 } else { k[2] as i64 }; w.swap = now; } } }
    if hypot(w.x - 142, w.y - 34) < 10 { w.got = true; }
    let room = room_at(w.x);
    for p, i in POSTS {
        // Walk up and down the post, turning at the ends.
        let u = (now * 0.13 + i * 0.3) % 1;
        let v = if u < 0.5 { u * 2 } else { 2 - u * 2 };
        let e = v * v * (3 - 2 * v);
        let stop = w.seen[i];
        if !stop { w.x4[i] += (p.ax + (p.bx - p.ax) * e - w.x4[i]) * 3 * STEP; }
        let want = if stop { atan2(w.y - p.y, w.x - w.x4[i]) } else if u < 0.5 { 0.6 * sin(now + i) } else { PI + 0.6 * sin(now + i) };
        w.yaw[i] += angle_delta(w.yaw[i], want) * 4 * STEP;
        let d = hypot(w.x - w.x4[i], w.y - p.y);
        let sees = d < 40 && abs(angle_delta(w.yaw[i], atan2(w.y - p.y, w.x - w.x4[i]))) < 0.62 && clear(w.x4[i], p.y, w.x, w.y);
        let wrong = !FITS[room][w.wear] || (p.chief && chiefs && w.wear == p.coat);
        w.seen[i] = sees && wrong;
        // Doubt grows faster up close, and fades when the clothes are right.
        w.doubt[i] = clamp(w.doubt[i] + (if w.seen[i] { quick / 100 * (1.6 - d / 40) } else { -0.35 }) * STEP, 0, 1);
        if w.doubt[i] >= 1 { w.caught = now; w.times += 1; }
    }
}

let WAY = [[46.0, 78, 0], [62.0, 78, 0], [62.0, 88, 1], [66.0, 72, 0], [98.0, 72, 1], [103.0, 48, 0], [116.0, 48, 0], [140.0, 38, 0], [140.0, 46, 0], [103.0, 48, 0]];
var leg = 0;
var free_at = 0.0;
fn pilot(t: f64) -> Input {
    if t < 0.1 { leg = 0; free_at = 0.6; }
    if w.caught > 0 { leg = 0; return Input {}; }
    if t < free_at || leg >= WAY.len as i64 { return Input {}; }
    // The first try is in the wrong clothes: straight on without the cook's coat.
    let p = WAY[leg];
    if hypot(p[0] - w.x, p[1] - w.y) < 1.6 { let press = p[2] == 1 && (w.times > 0 || leg != 2); leg += 1; if press { free_at = t + 0.7; } return Input { action: press }; }
    return Input { x: if abs(p[0] - w.x) < 0.8 { 0.0 } else if p[0] > w.x { 1.0 } else { -1.0 }, y: if abs(p[1] - w.y) < 0.8 { 0.0 } else if p[1] > w.y { 1.0 } else { -1.0 }, .. };
}

let COAT = ["#3f6fd0", "#ffffff", "#3a3f58"];
fn person(x: f64, y: f64, yaw: f64, wear: i64, foot: f64, walk: bool, hair: const u8[:], scarf: const u8[:], t: f64) {
    var p = Pose {};
    p.stride = if walk { 1.0 } else { 0.0 }; p.phase = foot;
    push3(x, y, 0.4, yaw, 0, 0, 1.12);
    traveller3(p, COAT[wear], scarf, hair);
    if wear == 1 { shape3(DRUM, -0.4, 0, 15, 5, 5, 2.4, "#ffffff"); shape3(BALL, -0.4, 0, 17, 7, 7, 4.4, "#ffffff"); }
    if wear == 2 { shape3(DRUM, 0, 0, 14.6, 7, 7, 1.6, "#22264a"); shape3(DRUM, 2.6, 0, 14, 4.6, 5.6, 0.7, "#22264a"); shape3(GEM, 3.2, 0, 15, 1.4, 1.6, 1.8, "#ffd24a", METAL); }
    pop3();
}
fn rack(x: f64, y: f64, wear: i64) {
    for k in 2 { rod3(x - 5 + k * 10, y, 0, x - 5 + k * 10, y, 13, 0.9, "#8a5a34"); }
    rod3(x - 6, y, 13, x + 6, y, 13, 0.8, "#c9d2e6", METAL);
    for k in 3 { shape3(ROUND, x - 3.4 + k * 3.4, y, 8.4, 2.4, 5, 7.6, COAT[wear], GRAIN); }
    if wear == 1 { shape3(BALL, x, y, 15.4, 5, 5, 3.6, "#ffffff"); } else { shape3(DRUM, x, y, 14.6, 5, 5, 1.6, "#22264a"); }
}

export "right-clothes" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let chiefs = toggle("chiefs");
    let quick = number_control("quick", 90);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(pilot(sim_time())), chiefs, quick); }
    let t = sim_time();
    scene3(t, 0, 0.98, 1.0, "#8fd0ee", "#f2efdc", 80, 56, 0, 420);
    shape3(BLOCK, 80, 50, -6, 700, 600, 6, "#79c056", GRAIN);
    paving3(4, 14, 50, 86, 12, "#a5dc7c", "#9bd471", "#aee386");
    paving3(54, 14, 55, 86, 9, "#fff3dc", "#8fd0c4", "#f6e8cc");
    paving3(109, 14, 48, 86, 12, "#8a6fae", "#8166a6", "#9378b6");
    // Walls: back, sides and the two between the rooms.
    shape3(BLOCK, 80, 12, 9, 158, 5, 19, "#f0dcc0", GRAIN); shape3(BLOCK, 80, 12, 19, 160, 6.4, 2, "#c98a5c");
    for s in 2 { shape3(BLOCK, 54, 38.5 + s * 52.5, 4.6, 4, if s == 0 { 49.0 } else { 17.0 }, 10, "#f0dcc0", GRAIN); shape3(BLOCK, 54, 38.5 + s * 52.5, 10, 5, if s == 0 { 50.0 } else { 18.0 }, 1.4, "#c98a5c"); }
    for s in 2 { shape3(BLOCK, 109, 25.5 + s * 53.0, 4.6, 4, if s == 0 { 23.0 } else { 40.0 }, 10, "#f0dcc0", GRAIN); shape3(BLOCK, 109, 25.5 + s * 53.0, 10, 5, if s == 0 { 24.0 } else { 41.0 }, 1.4, "#c98a5c"); }
    // Garden: fountain, hedges and guests.
    shape3(DRUM, 26, 32, 1.4, 21, 19, 3, "#d8d0c8", GRAIN); shape3(DRUM, 26, 32, 2.4, 18, 16, 1.6, "#5fc4ea", WAVES); rod3(26, 32, 2, 26, 32, 9, 2.4, "#d8d0c8"); for k in 8 { let a = k * PI / 4; let u = (t * 1.2 + k * 0.13) % 1; shape3(BALL, 26 + 6 * u * cos(a), 32 + 5 * u * sin(a), 10 + 5 * u - 11 * u * u, 1.4, 1.4, 1.4, "#c8f0ff"); }
    for k in 5 { shape3(ROUND, 10 + k * 9.6, 96.6, 3, 9, 5, 7, "#4f9f44", GRAIN); } for k in 3 { leafy3(9, 26 + k * 15.0, 0, 0.8, 1); }
    peg3(18, 60, 0.3, 0.4, 0, "#ff8ab0", "#e0b050", 0.85); peg3(25, 62, 0.3, 2.8, 0, "#ffc02e", "#5a3428", 0.85);
    // Kitchen: table, ovens and pots.
    shape3(BLOCK, 82, 56, 5, 24, 12, 2, "#c98a4c", GRAIN); for k in 4 { rod3(72 + (k % 2) * 20, 51.6 + (k / 2) * 9, 0, 72 + (k % 2) * 20, 51.6 + (k / 2) * 9, 5, 1.6, "#9a6234"); }
    for k in 4 { shape3(DRUM, 74 + k * 5.4, 56, 6.8, 4, 4, 1.4 + (k % 2) * 2, ["#ff5d5d", "#ffffff", "#ffc93c", "#5fb84c"][k], METAL); }
    for k in 3 { shape3(BLOCK, 66 + k * 12.0, 18, 5, 11, 8, 10, "#e6ebf4", METAL); shape3(BLOCK, 66 + k * 12.0, 22.2, 4.4, 7, 0.5, 5, "#ff8a3d", NEON); shape3(DRUM, 66 + k * 12.0, 18, 11.6, 5, 5, 3.4, "#59629c", METAL); shape3(ROCK, 66 + k * 12.0, 18, 15 + 4 * ((t * 0.6 + k * 0.3) % 1), 3, 3, 3, "#ffffff"); }
    // Vault: gold, lasers of light, and the jewel.
    for k in 6 { shape3(BLOCK, 118 + (k % 3) * 7.0, 20 + (k / 3) * 0, 1.6 + (k / 3) * 3.2, 6.4, 5, 3, "#ffd24a", METAL); }
    shape3(DRUM, 142, 30, 3, 9, 9, 6, "#fff3dc", GRAIN); if !w.got { shape3(GEM, 142, 30, 11 + sin(t * 2), 7, 7, 8, "#ff4b8a", NEON, t); }
    for k in 2 { shape3(DRUM, 116 + k * 34.0, 90, 5, 6, 6, 10, "#c9d2e6", METAL); shape3(BALL, 116 + k * 34.0, 90, 11, 7, 7, 6, "#5fb84c", GRAIN); }
    for k in RACKS { rack(k[0], k[1], k[2] as i64); if hypot(w.x - k[0], w.y - k[1]) < 11 { ring3(k[0], k[1], 0.8, 8, 0.9, "#ffffff"); } }
    for p, i in POSTS {
        // The cone of sight fills with red as the doubt grows.
        let x = w.x4[i];
        for r in 6 { for k in 5 { let a = w.yaw[i] + (k - 2) * 0.27; let d = 7 + r * 5.6; let qx = x + d * cos(a); let qy = p.y + d * sin(a); if !clear(x, p.y, qx, qy) { continue; } shape3(DRUM, qx, qy, 0.7, 2 + 0.24 * d, 2 + 0.24 * d, 0.3, if w.doubt[i] * 6 > r { "#ff4b4b" } else if p.chief && chiefs { "#ffb020" } else { "#fff6c4" }, if w.doubt[i] * 6 > r { NEON } else { 0.0 }); } }
        person(x, p.y, w.yaw[i], p.coat, t * 1.4, !w.seen[i], if i % 2 == 0 { "#5a3428" } else { "#c98a3c" }, if p.chief { "#ffb020" } else { "#c9384e" }, t);
        if p.chief && chiefs { shape3(GEM, x, p.y, 24 + sin(t * 4), 3.4, 3.4, 4.6, "#ffb020", NEON, t * 2); }
        if w.seen[i] || w.caught > 0 && w.doubt[i] >= 1 { shape3(ROUND, x, p.y, 27, 2.2, 2.2, 5, "#ff4b4b", NEON); shape3(BALL, x, p.y, 22.6, 2.2, 2.2, 2.2, "#ff4b4b", NEON); }
    }
    person(w.x, w.y, w.face, w.wear, w.foot, w.moving, "#e8d0b0", "#ff3b4e", t);
    ring3(w.x, w.y, 0.8, 5.4, 0.8, "#ff3b4e");
    if t - w.swap < 0.5 { burst3(w.x, w.y, 9, (t - w.swap) / 0.5, 12, "#ffffff", 14); }
    finish3();
    let room = room_at(w.x);
    let fine = FITS[room][w.wear];
    plate(ROOMS[room], 4, 3, 34, "#ffe27a");
    plate(CLOTHES[w.wear], 42, 3, 30, if fine { "#7df7a8" } else { "#ff8d98" });
    counter("CAUGHT", w.times, 116, 3, 40, if w.times > 0 { "#ff8d98" } else { "#7df7a8" });
    if w.caught > 0 { plate("NOT ONE OF US", 56, 14, 48, "#ff8d98"); } else if w.got { plate("GOT THE JEWEL", 56, 14, 48, "#ff9ad0"); }
}
