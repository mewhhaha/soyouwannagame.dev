namespace physics_sword_lesson;
import stage;
import kit;
import std;
import math;
import vec;

// A sword with no attack animation, in 3D. The arrow keys say where the hand should be, a
// spring pulls the hand there, and the blade swings from the hand like a rod on a hinge.
// A hit hurts as much as the blade was moving when it landed.
// The picture is drawn the 1998 way: faceted meshes and small textures with no smoothing.

let LOOP = 10.0;
let SCALE = 3;
let SW = 160*SCALE;
let SH = 100*SCALE;
let FOCAL = 117.5*SCALE;
var focal = FOCAL;
let BLADE = 1.1;      // metres
let REACH = 0.6;      // how far the hand goes from the shoulder
let SX = 0.05;        // the sword arm's shoulder
let SY = 1.38;
let SZ = -0.24;
let DXW = 1.45;       // where the dummy stands, straight ahead of the fighter

// ---- the renderer ----

var pixels: u8[SW*SH*4] = [0; SW*SH*4];
var depth: f64[SW*SH] = [0.0; SW*SH];
// Stack the room (32px tiles) and character (64px tiles) in one buffer.
var sheet: u8[309760] = [0; 309760];
var sheet_ready = false;

let T_FLOOR = 0;
let T_WALL = 1;
let T_WOOD = 5;
let T_SACK = 6;
let T_FACE = 7;
let T_BLADE = 8;
let T_LEATHER = 9;
let T_GOLD = 10;

// The camera: where it is, and which way its right, up and forward point.
var cam_x = 0.0; var cam_y = 0.0; var cam_z = 0.0;
var rt_x = 1.0; var rt_y = 0.0; var rt_z = 0.0;
var up_x = 0.0; var up_y = 1.0; var up_z = 0.0;
var fw_x = 0.0; var fw_y = 0.0; var fw_z = 1.0;

// Eight scratch corners in the world, and the same corners on screen.
var wx: f64[8] = [0.0; 8];
var wy: f64[8] = [0.0; 8];
var wz: f64[8] = [0.0; 8];
var scr_x: f64[8] = [0.0; 8];
var scr_y: f64[8] = [0.0; 8];
var scr_w: f64[8] = [0.0; 8];   // 1 / distance, or 0 when the corner is behind the camera

fn look_from(x: f64, y: f64, z: f64, tx: f64, ty: f64, tz: f64) {
    cam_x = x; cam_y = y; cam_z = z;
    let dx = tx - x;
    let dy = ty - y;
    let dz = tz - z;
    let len = sqrt(dx * dx + dy * dy + dz * dz);
    fw_x = dx / len; fw_y = dy / len; fw_z = dz / len;
    let flat = hypot(fw_x, fw_z);
    rt_x = fw_z / flat; rt_y = 0.0; rt_z = -fw_x / flat;
    up_x = fw_y * rt_z - fw_z * rt_y;
    up_y = fw_z * rt_x - fw_x * rt_z;
    up_z = fw_x * rt_y - fw_y * rt_x;
}

// Put a point of the world on the screen. Further away means closer to the middle.
fn put(i: i64, x: f64, y: f64, z: f64) {
    let dx = x - cam_x;
    let dy = y - cam_y;
    let dz = z - cam_z;
    let ahead = dx * fw_x + dy * fw_y + dz * fw_z;
    if ahead < 0.15 {
        scr_w[i] = 0.0;
        return;
    }
    scr_x[i] = SW / 2 + (dx * rt_x + dy * rt_y + dz * rt_z) / ahead * focal;
    scr_y[i] = SH / 2 - (dx * up_x + dy * up_y + dz * up_z) / ahead * focal;
    scr_w[i] = 1 / ahead;
}

// Fill one triangle. mode 0 paints the texture, mode 1 only darkens what is there (a shadow).
fn tri(a: i64, b: i64, c: i64, ua: f64, va: f64, ub: f64, vb: f64, uc: f64, vc: f64, tile: i64, shade: f64, mode: i64) {
    let x0 = scr_x[a]; let y0 = scr_y[a]; let w0 = scr_w[a];
    let x1 = scr_x[b]; let y1 = scr_y[b]; let w1 = scr_w[b];
    let x2 = scr_x[c]; let y2 = scr_y[c]; let w2 = scr_w[c];
    let area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0);
    if abs(area) < 0.01 { return; }
    let left = max(0.0, floor(min(x0, min(x1, x2)))) as i64;
    let right = min(SW - 1.0, floor(max(x0, max(x1, x2)))) as i64;
    let top = max(0.0, floor(min(y0, min(y1, y2)))) as i64;
    let bottom = min(SH - 1.0, floor(max(y0, max(y1, y2)))) as i64;
    let actor = tile>=PORTRAIT;
    let stride = if actor { 320 } else { 160 };
    let size = if actor { 64 } else { 32 };
    let id = if actor { tile-PORTRAIT } else { tile };
    let start = (if actor { 16000 } else { 0 }) + (id/5*stride+id%5)*size;
    var y = top;
    while y <= bottom {
        let py = y + 0.5;
        var x = left;
        while x <= right {
            let px = x + 0.5;
            // How much of each corner this pixel is made of. All three positive means inside.
            let e0 = ((x1 - px) * (y2 - py) - (x2 - px) * (y1 - py)) / area;
            let e1 = ((x2 - px) * (y0 - py) - (x0 - px) * (y2 - py)) / area;
            let e2 = 1 - e0 - e1;
            if e0 >= 0 && e1 >= 0 && e2 >= 0 {
                let w = e0 * w0 + e1 * w1 + e2 * w2;
                let at = y * SW + x;
                if mode == 1 {
                    if w > depth[at] * 0.97 {
                        pixels[at * 4] = (pixels[at * 4] as f64 * 0.5) as u8;
                        pixels[at * 4 + 1] = (pixels[at * 4 + 1] as f64 * 0.5) as u8;
                        pixels[at * 4 + 2] = (pixels[at * 4 + 2] as f64 * 0.55) as u8;
                    }
                } else if w > depth[at] {
                    depth[at] = w;
                    // Dividing by w keeps the texture straight on surfaces that lean away.
                    let u = (e0 * ua * w0 + e1 * ub * w1 + e2 * uc * w2) / w;
                    let v = (e0 * va * w0 + e1 * vb * w1 + e2 * vc * w2) / w;
                    // No blending between texels: each one stays a hard square.
                    let tu = ((u * size + 0.001) as i64) % size;
                    let tv = ((v * size + 0.001) as i64) % size;
                    let from = (start + tv*stride + tu) * 4;
                    // Things get darker with distance, like a torch-lit room.
                    let light = shade * clamp(1.34 - 0.075 / w, 0.35, 1.15);
                    pixels[at * 4] = min(255.0, sheet[from] as f64 * light) as u8;
                    pixels[at * 4 + 1] = min(255.0, sheet[from + 1] as f64 * light) as u8;
                    pixels[at * 4 + 2] = min(255.0, sheet[from + 2] as f64 * light) as u8;
                }
            }
            x = x + 1;
        }
        y = y + 1;
    }
}

// A four-cornered face from scratch corners, given clockwise from its top left.
fn face(a: i64, b: i64, c: i64, d: i64, tile: i64, shade: f64, mode: i64) {
    if scr_w[a] <= 0 || scr_w[b] <= 0 || scr_w[c] <= 0 || scr_w[d] <= 0 { return; }
    tri(a, b, c, 0.0, 0.0, 1.0, 0.0, 1.0, 1.0, tile, shade, mode);
    tri(a, c, d, 0.0, 0.0, 1.0, 1.0, 0.0, 1.0, tile, shade, mode);
}

// How brightly a face pointing along (nx, ny, nz) is lit, or 0 when it faces away from us.
fn lit(nx: f64, ny: f64, nz: f64, cx: f64, cy: f64, cz: f64) -> f64 {
    if nx * (cam_x - cx - nx) + ny * (cam_y - cy - ny) + nz * (cam_z - cz - nz) <= 0 { return 0.0; }
    let len = sqrt(nx * nx + ny * ny + nz * nz) + 0.000001;
    let l = (-0.35 * nx + 0.8 * ny - 0.5 * nz) / len;
    return 0.5 + 0.55 * max(0.0, l);
}

// A box at any angle: a centre and three half-edges. `front` is the tile on the first half-edge's face.
fn obox(cx: f64, cy: f64, cz: f64, ax: f64, ay: f64, az: f64, bx: f64, by: f64, bz: f64,
        kx: f64, ky: f64, kz: f64, tile: i64, front: i64) {
    for i in 8 {
        let sa = if i % 2 == 1 { 1.0 } else { -1.0 };
        let sb = if (i / 2) % 2 == 1 { 1.0 } else { -1.0 };
        let sk = if i / 4 == 1 { 1.0 } else { -1.0 };
        wx[i] = cx + ax * sa + bx * sb + kx * sk;
        wy[i] = cy + ay * sa + by * sb + ky * sk;
        wz[i] = cz + az * sa + bz * sb + kz * sk;
        put(i, wx[i], wy[i], wz[i]);
    }
    var s = lit(ax, ay, az, cx, cy, cz);
    if s > 0 { face(3, 7, 5, 1, front, s, 0); }
    s = lit(-ax, -ay, -az, cx, cy, cz);
    if s > 0 { face(6, 2, 0, 4, tile, s, 0); }
    s = lit(kx, ky, kz, cx, cy, cz);
    if s > 0 { face(6, 7, 5, 4, tile, s, 0); }
    s = lit(-kx, -ky, -kz, cx, cy, cz);
    if s > 0 { face(3, 2, 0, 1, tile, s, 0); }
    s = lit(bx, by, bz, cx, cy, cz);
    if s > 0 { face(2, 3, 7, 6, tile, s, 0); }
    s = lit(-bx, -by, -bz, cx, cy, cz);
    if s > 0 { face(0, 1, 5, 4, tile, s, 0); }
}

// A box stretched between two points, such as an arm, a leg or a blade. (rx, ry, rz) says
// roughly which way its thin side should face.
fn limb(x0: f64, y0: f64, z0: f64, x1: f64, y1: f64, z1: f64, wide: f64, thick: f64,
        rx: f64, ry: f64, rz: f64, tile: i64) {
    let bx = (x1 - x0) / 2;
    let by = (y1 - y0) / 2;
    let bz = (z1 - z0) / 2;
    // Sideways: at right angles to the limb and to the hint.
    var kx = by * rz - bz * ry;
    var ky = bz * rx - bx * rz;
    var kz = bx * ry - by * rx;
    let kl = sqrt(kx * kx + ky * ky + kz * kz) + 0.000001;
    kx = kx / kl; ky = ky / kl; kz = kz / kl;
    var ax = ky * bz - kz * by;
    var ay = kz * bx - kx * bz;
    var az = kx * by - ky * bx;
    let al = sqrt(ax * ax + ay * ay + az * az) + 0.000001;
    ax = ax / al; ay = ay / al; az = az / al;
    obox((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2, ax * thick, ay * thick, az * thick,
         bx, by, bz, kx * wide, ky * wide, kz * wide, tile, tile);
}

// ---- the sword ----

struct Mark { x: f64 = 0, y: f64 = 0, z: f64 = 0, speed: f64 = 0 }

struct World {
    hx: f64 = 0.35, hy: f64 = 1.18, hz: f64 = -0.16,     // the hand
    hvx: f64 = 0, hvy: f64 = 0, hvz: f64 = 0,
    dx: f64 = 0.82, dy: f64 = 0.56, dz: f64 = 0.1,       // which way the blade points
    ox: f64 = 0, oy: f64 = 0, oz: f64 = 0,               // and how it is turning
    free: f64 = 1,                    // seconds since the blade last touched the dummy
    tilt_x: f64 = 0, tilt_z: f64 = 0, // the dummy rocks on its post
    tilt_vx: f64 = 0, tilt_vz: f64 = 0,
    last: i64 = -1,                   // damage of the last hit
    zone: i64 = 0,                    // 0 head, 1 body, 2 post
    pop: f64 = 0,                     // seconds the number has been floating
    pop_x: f64 = 0, pop_y: f64 = 0, pop_z: f64 = 0,
    swing: f64 = -1,                  // canned swing: seconds in, or -1
    swing_hit: bool = false,
    in_x: f64 = 0, in_y: f64 = 0, in_act: bool = false,
    trail: Mark[16] = [Mark {}; 16],
    head: i64 = 0,
    trail_t: f64 = 0,
    tip_speed: f64 = 0,
}
var w = World {};
var weight = 1.0;
var canned = false;

// Nobody playing: a thrust from the guard, then a wound-up side cut, then one from overhead.
fn replay(world: World) -> Input {
    let t = sim_time();
    if canned {
        let c = t % 1.6;
        return Input { action: c > 0.5 && c < 0.6 };
    }
    if t < 0.8 { return Input {}; }
    if t < 1.5 { return Input { action: true }; }          // thrust: the hand barely moves
    if t < 2.5 { return Input {}; }
    if t < 3.3 { return Input { x: 1 }; }                  // wind up, out to the right
    if t < 4.0 { return Input { x: -1 }; }                 // cut across the body
    if t < 5.0 { return Input {}; }
    if t < 5.8 { return Input { y: -1 }; }                 // wind up, overhead
    if t < 6.5 { return Input { y: 1 }; }                  // cut down on the head
    if t < 7.4 { return Input {}; }
    if t < 8.2 { return Input { x: -1, y: -1 }; }          // high on the left
    if t < 8.9 { return Input { x: 1, y: 1 }; }            // and down to the right
    return Input {};
}

// Which part of the dummy holds this point: 0 head, 1 body, 2 post, -1 none.
fn part_at(x: f64, y: f64, z: f64) -> i64 {
    let hx = x - DXW;
    let hy = y - 1.62;
    if hx * hx + hy * hy + z * z < 0.19 * 0.19 { return 0; }
    if abs(hx) < 0.19 && abs(z) < 0.24 && y > 0.85 && y < 1.44 { return 1; }
    if abs(hx) < 0.08 && abs(z) < 0.08 && y <= 0.85 && y > 0 { return 2; }
    return -1;
}

// Where along the blade it touches the dummy, as a share of its length, or -1.
fn touching() -> f64 {
    for i in 6 {
        let s = 1.0 - i * 0.13;
        if part_at(w.hx + w.dx * BLADE * s, w.hy + w.dy * BLADE * s, w.hz + w.dz * BLADE * s) >= 0 { return s; }
    }
    return -1.0;
}

fn land_hit(s: f64, damage: i64, push_x: f64, push_z: f64) {
    let x = w.hx + w.dx * BLADE * s;
    let y = w.hy + w.dy * BLADE * s;
    let z = w.hz + w.dz * BLADE * s;
    w.last = damage;
    w.zone = part_at(x, y, z);
    w.pop = 0;
    w.pop_x = x; w.pop_y = y; w.pop_z = z;
    w.tilt_vx = w.tilt_vx + push_x * 0.07 * damage;
    w.tilt_vz = w.tilt_vz + push_z * 0.07 * damage;
}

fn point_blade(x: f64, y: f64, z: f64) {
    let len = sqrt(x * x + y * y + z * z) + 0.000001;
    w.dx = x / len; w.dy = y / len; w.dz = z / len;
}

// The canned swing: fixed positions over half a second, the same every time.
fn canned_step(ctrl: Pad) {
    if ctrl.action_pressed && w.swing < 0 {
        w.swing = 0;
        w.swing_hit = false;
    }
    // side runs from 1 (wound up on the right) to -1 (followed through on the left).
    var side = 0.0;
    var out = 0.0;
    if w.swing >= 0 {
        w.swing = w.swing + STEP;
        let t = w.swing;
        if t < 0.18 { side = t / 0.18; out = side; }
        else if t < 0.34 { side = 1 - (t - 0.18) / 0.16 * 2; out = 1.0; }
        else if t < 0.5 { side = -1 + (t - 0.34) / 0.16; out = 1 - (t - 0.34) / 0.16; }
        else { w.swing = -1; }
    }
    let ax = 0.45 + 0.2 * out * (1 - abs(side));
    let len = sqrt(ax * ax + side * side * out * out + 0.0001);
    w.hx = SX + mix_value(0.3, ax / len * REACH, out);
    w.hy = SY + mix_value(-0.2, -0.05, out);
    w.hz = SZ + mix_value(0.08, -side / len * REACH, out);
    point_blade(mix_value(0.82, 0.75, out), mix_value(0.56, 0.05, out), mix_value(0.1, -side * 1.2, out));
    w.hvx = 0; w.hvy = 0; w.hvz = 0;
    w.ox = 0; w.oy = 0; w.oz = 0;
    let s = touching();
    if s >= 0 && !w.swing_hit && w.swing >= 0 {
        // Every swing is the same swing, so every hit is the same number.
        w.swing_hit = true;
        land_hit(s, 10, 0.4, 1.0);
    }
}

fn physics_step(ctrl: Pad) {
    // 1. The keys choose a spot for the hand, on a dome in front of the shoulder.
    //    Nothing held is the guard: hand low and close, blade up.
    var tx = SX + 0.3;
    var ty = SY - 0.2;
    var tz = SZ + 0.08;
    var want_x = 0.82;
    var want_y = 0.56;
    var want_z = 0.1;
    if abs(ctrl.x) > 0.1 || abs(ctrl.y) > 0.1 {
        let len = sqrt(0.45 * 0.45 + ctrl.x * ctrl.x + ctrl.y * ctrl.y);
        tx = SX + 0.45 / len * REACH;
        ty = SY - ctrl.y / len * REACH;
        tz = SZ - ctrl.x / len * REACH;
        // The wrist tries to keep the blade in line with the arm, leaning forward.
        want_x = 0.45 / len + 0.5;
        want_y = -ctrl.y / len;
        want_z = -ctrl.x / len;
    } else if ctrl.action {
        // Thrust: straight out, pointing at the dummy's belly.
        tx = SX + 0.66;
        ty = SY - 0.14;
        tz = SZ + 0.2;
        want_x = DXW - w.hx;
        want_y = 1.15 - w.hy;
        want_z = -w.hz;
    }
    let wl = sqrt(want_x * want_x + want_y * want_y + want_z * want_z);
    want_x = want_x / wl; want_y = want_y / wl; want_z = want_z / wl;

    // 2. A spring pulls the hand to that spot. A heavy sword makes the same arm slower.
    let pull = 150.0 / weight;
    let damp = 2 * sqrt(pull) * 0.8;
    let ax = (tx - w.hx) * pull - w.hvx * damp;
    let ay = (ty - w.hy) * pull - w.hvy * damp;
    let az = (tz - w.hz) * pull - w.hvz * damp;
    let old_hx = w.hx; let old_hy = w.hy; let old_hz = w.hz;
    let old_dx = w.dx; let old_dy = w.dy; let old_dz = w.dz;
    w.hvx = w.hvx + ax * STEP;
    w.hvy = w.hvy + ay * STEP;
    w.hvz = w.hvz + az * STEP;
    w.hx = w.hx + w.hvx * STEP;
    w.hy = w.hy + w.hvy * STEP;
    w.hz = w.hz + w.hvz * STEP;

    // 3. The blade is a rod hinged at the hand. Jerking the hand one way leaves the blade
    //    behind, and then it whips round. Gravity pulls it down a little, and the wrist
    //    turns it toward where it wants to point. Nobody animated any of this.
    let gx = -ax;
    let gy = -ay - 3.0;
    let gz = -az;
    let k = 110.0 / weight;
    let sx = (w.dy * gz - w.dz * gy) * 1.5 / BLADE + (w.dy * want_z - w.dz * want_y) * k - w.ox * 9;
    let sy = (w.dz * gx - w.dx * gz) * 1.5 / BLADE + (w.dz * want_x - w.dx * want_z) * k - w.oy * 9;
    let sz = (w.dx * gy - w.dy * gx) * 1.5 / BLADE + (w.dx * want_y - w.dy * want_x) * k - w.oz * 9;
    w.ox = w.ox + sx * STEP;
    w.oy = w.oy + sy * STEP;
    w.oz = w.oz + sz * STEP;
    point_blade(w.dx + (w.oy * w.dz - w.oz * w.dy) * STEP,
                w.dy + (w.oz * w.dx - w.ox * w.dz) * STEP,
                w.dz + (w.ox * w.dy - w.oy * w.dx) * STEP);

    // 4. Did the blade run into the dummy?
    let s = touching();
    if s >= 0 {
        // How fast that point of the blade is moving: the hand's speed plus the spin.
        let r = BLADE * s;
        let vx = w.hvx + (w.oy * w.dz - w.oz * w.dy) * r;
        let vy = w.hvy + (w.oz * w.dx - w.ox * w.dz) * r;
        let vz = w.hvz + (w.ox * w.dy - w.oy * w.dx) * r;
        let speed = sqrt(vx * vx + vy * vy + vz * vz);
        if w.free > 0.12 && speed > 0.7 {
            let zone = part_at(w.hx + w.dx * r, w.hy + w.dy * r, w.hz + w.dz * r);
            let where = if zone == 0 { 2.0 } else if zone == 1 { 1.0 } else { 0.6 };
            // Damage is not a number on the sword. It is weight times speed, right now.
            let damage = max(1.0, round(weight * speed * where * 1.6)) as i64;
            land_hit(s, damage, vx / speed, vz / speed);
        }
        // The dummy is solid: turn the blade back out and bounce a little. If that is
        // not enough, the hand was pushing it in, so the hand steps back too.
        w.dx = old_dx; w.dy = old_dy; w.dz = old_dz;
        w.ox = -w.ox * 0.3; w.oy = -w.oy * 0.3; w.oz = -w.oz * 0.3;
        if touching() >= 0 {
            w.hy = old_hy;
            w.hvy = -w.hvy * 0.2;
        }
        if touching() >= 0 {
            w.hx = old_hx; w.hz = old_hz;
            w.hvx = -w.hvx * 0.2; w.hvz = -w.hvz * 0.2;
        }
        w.free = 0;
    } else {
        w.free = w.free + STEP;
    }
}

fn step(ctrl: Pad) {
    w.in_x = ctrl.x;
    w.in_y = ctrl.y;
    w.in_act = ctrl.action;
    if canned { canned_step(ctrl); } else { physics_step(ctrl); }

    w.tilt_vx = w.tilt_vx + (-w.tilt_x * 160 - w.tilt_vx * 5) * STEP;
    w.tilt_vz = w.tilt_vz + (-w.tilt_z * 160 - w.tilt_vz * 5) * STEP;
    w.tilt_x = w.tilt_x + w.tilt_vx * STEP;
    w.tilt_z = w.tilt_z + w.tilt_vz * STEP;
    w.pop = w.pop + STEP;

    // Remember where the tip has been, and how fast it was going there.
    w.trail_t = w.trail_t + STEP;
    if w.trail_t >= 1.0 / 60 {
        w.trail_t = 0;
        let x = w.hx + w.dx * BLADE;
        let y = w.hy + w.dy * BLADE;
        let z = w.hz + w.dz * BLADE;
        let was = w.trail[(w.head + 15) % 16];
        let dx = x - was.x;
        let dy = y - was.y;
        let dz = z - was.z;
        w.tip_speed = sqrt(dx * dx + dy * dy + dz * dz) * 60;
        w.trail[w.head] = Mark { x, y, z, w.tip_speed };
        w.head = (w.head + 1) % 16;
    }
}

// ---- drawing ----

fn draw_room() {
    // The floor: one texture per square metre, in two alternating shades.
    for gz in 14 {
        for gx in 14 {
            let x = gx - 6.4;
            let z = gz - 7.0;
            put(0, x, 0.0, z + 1);
            put(1, x + 1, 0.0, z + 1);
            put(2, x + 1, 0.0, z);
            put(3, x, 0.0, z);
            face(0, 1, 2, 3, T_FLOOR, if (gx + gz) % 2 == 0 { 1.0 } else { 0.86 }, 0);
        }
    }
    // Extend the top row beyond the portrait camera’s upward tilt.
    for i in 7 {
        for row in 4 {
            let a = i * 2 - 6.4;
            let b = i * 2 - 7.0;
            let lo = row * 2.0;
            let hi = lo + 2;
            put(0, a, hi, 7.0); put(1, a + 2, hi, 7.0); put(2, a + 2, lo, 7.0); put(3, a, lo, 7.0);
            face(0, 1, 2, 3, T_WALL, 0.8, 0);
            put(0, a, hi, -7.0); put(1, a + 2, hi, -7.0); put(2, a + 2, lo, -7.0); put(3, a, lo, -7.0);
            face(0, 1, 2, 3, T_WALL, 0.62, 0);
            put(0, 7.6, hi, b); put(1, 7.6, hi, b + 2); put(2, 7.6, lo, b + 2); put(3, 7.6, lo, b);
            face(0, 1, 2, 3, T_WALL, 0.9, 0);
            put(0, -6.4, hi, b); put(1, -6.4, hi, b + 2); put(2, -6.4, lo, b + 2); put(3, -6.4, lo, b);
            face(0, 1, 2, 3, T_WALL, 0.7, 0);
        }
    }
}

// A dark patch on the floor, the cheapest shadow there is.
fn shadow(x0: f64, z0: f64, x1: f64, z1: f64, x2: f64, z2: f64, x3: f64, z3: f64) {
    put(0, x0, 0.01, z0);
    put(1, x1, 0.01, z1);
    put(2, x2, 0.01, z2);
    put(3, x3, 0.01, z3);
    face(0, 1, 2, 3, 0, 1.0, 1);
}

fn draw_shadows() {
    shadow(-0.45, -0.19, -0.20, 0.18, 0.45, 0.25, 0.15, -0.12);
    shadow(-0.46,-0.23,-0.29,-0.11,-0.08,-0.21,-0.26,-0.34);
    shadow(0.12,0.19,0.30,0.33,0.50,0.21,0.30,0.075);
    shadow(DXW - 0.34, 0.0, DXW, 0.34, DXW + 0.34, 0.0, DXW, -0.34);
    // The blade's shadow moves with the blade, which helps the swing read as 3D.
    let tx = w.hx + w.dx * BLADE;
    let tz = w.hz + w.dz * BLADE;
    let len = hypot(tx - w.hx, tz - w.hz) + 0.0001;
    let nx = -(tz - w.hz) / len * 0.04;
    let nz = (tx - w.hx) / len * 0.04;
    shadow(w.hx + nx, w.hz + nz, tx + nx, tz + nz, tx - nx, tz - nz, w.hx - nx, w.hz - nz);
}

fn draw_dummy() {
    // Leaning: "up" tips over a little, and the other two directions follow it.
    let ux = w.tilt_x;
    let uz = w.tilt_z;
    limb(DXW, 0.0, 0.0, DXW + ux * 0.85, 0.85, uz * 0.85, 0.07, 0.07, 1.0, 0.0, 0.0, T_WOOD);
    limb(DXW + ux * 1.28, 1.28, uz * 1.28 - 0.42, DXW + ux * 1.28, 1.28, uz * 1.28 + 0.42, 0.04, 0.04, 1.0, 0.0, 0.0, T_WOOD);
    obox(DXW + ux * 1.14, 1.14, uz * 1.14, -0.19, ux * 0.19, 0.0, ux * 0.3, 0.3, uz * 0.3, 0.0, -uz * 0.24, 0.24, T_SACK, T_SACK);
    obox(DXW + ux * 1.62, 1.62, uz * 1.62, -0.17, ux * 0.17, 0.0, ux * 0.18, 0.18, uz * 0.18, 0.0, -uz * 0.17, 0.17, T_SACK, T_FACE);
}

// Two six-panel half shells wrap one tile each around the front and back.
// Adjacent bands can use consecutive vertical slices of the same portrait.
let PORTRAIT = 15;
let MAIL = 16;
let STEEL = 17;
let LINING = 18;
let HIDE = 20;
let BELT = 21;
let CHEST = 22;
let BACK = 23;
let WOOL = 25;
let COAT = 26;
let RIM = 27;
let UP = double3 { 0,1,0 };
let FRONT = double3 { 1,0,0 };

fn corner(i: i64, point: double3) {
    put(i,point.x,point.y,point.z);
}

fn band(base: double3, top: double3, facing: double3, depth0: f64, width0: f64,
        depth1: f64, width1: f64, front: i64, rear: i64, v0: f64=1, v1: f64=0,
        arch0: f64=0, arch1: f64=0) {
    let h = length(top-base);
    if h < 0.0001 { return; }
    let axis = (top-base)/h;
    let hint = if abs(dot(facing,axis))>0.97 { double3 { 0,0,1 } } else { facing };
    let side = normalize(cross(hint,axis));
    let forward = cross(axis,side);
    let eye = double3 { cam_x,cam_y,cam_z };
    let sun = double3 { 0.42,0.64,-0.65 };
    corner(4,base); corner(5,top);
    for i in 12 {
        let a = (i-3)*PI/6;
        let b = a+PI/6;
        let mid = (a+b)*0.5;
        let ca=cos(a); let cb=cos(b); let sa=sin(a); let sb=sin(b);
        // The coif rises above the brow and curves down toward the temples.
        let rise_a = UP*pow(max(ca,0.0),2.0);
        let rise_b = UP*pow(max(cb,0.0),2.0);
        let low_a = base+forward*(depth0*ca)+side*(width0*sa)+rise_a*arch0;
        let low_b = base+forward*(depth0*cb)+side*(width0*sb)+rise_b*arch0;
        let high_a = top+forward*(depth1*ca)+side*(width1*sa)+rise_a*arch1;
        let high_b = top+forward*(depth1*cb)+side*(width1*sb)+rise_b*arch1;
        corner(0,high_a); corner(1,high_b); corner(2,low_b); corner(3,low_a);
        let opening = front==PORTRAIT || (front==LINING && rear==MAIL);
        let tile = if i<6 && (!opening || (i>=1 && i<5)) { front } else { rear };
        let portrait = tile==PORTRAIT;
        let cap = rear;
        // The end faces seal seams when the elbow or knee bends.
        if dot(eye-top,axis)>0 && width1>0 {
            tri(5,0,1,0.5,0.5,0.5+0.46*ca,0.5+0.46*sa,0.5+0.46*cb,0.5+0.46*sb,cap,1.05,0);
        }
        if dot(eye-base,axis)<0 && width0>0 {
            tri(4,2,3,0.5,0.5,0.5+0.46*cb,0.5+0.46*sb,0.5+0.46*ca,0.5+0.46*sa,cap,0.54,0);
        }
        let slope = ((depth0-depth1)+(width0-width1))*0.5/h;
        let normal = normalize(forward*cos(mid)+side*sin(mid)+axis*slope);
        if dot(eye-low_a,normal)<-0.04 { continue; }
        let diffuse = max(0.0,dot(normal,sun));
        let edge = max(0.0,dot(normal,double3 { -0.83,0.55,0 }));
        var light = 0.59+0.51*diffuse+0.29*edge;
        if portrait { light = 1.0+0.14*diffuse; }
        if tile==STEEL || tile==RIM || tile==CHEST || tile==BACK {
            let shine = max(0.0,dot(normal,normalize(sun+normalize(eye-low_a))));
            light += 0.72*pow(shine,18.0);
        }
        var left = (i%6)/6.0;
        var right = left+1.0/6;
        var t = v1;
        var bottom = v0;
        if portrait {
            left = (i-1)/4.0;
            right = left+0.25;
        } else if tile==MAIL {
            // Give the links roughly the same pitch across different panels.
            left = i*0.5*(width0+width1)/1.19;
            right = (i+1)*0.5*(width0+width1)/1.19;
            t = 0.0;
            bottom = length(high_a-low_a)/0.325;
            light += 0.12;
        }
        tri(0,1,2,left,t,right,t,right,bottom,tile,light,0);
        tri(0,2,3,left,t,right,bottom,left,bottom,tile,light,0);
    }
}

fn sleeve(a: double3, b: double3, start: f64, end: f64, tile: i64) {
    band(a,b,FRONT,start,start,end,end,tile,tile);
}

fn leg(foot: double3, knee: double3, hip: double3) {
    let toe = foot+double3 { 0.057,0,0 };
    band(toe,toe+UP*0.036,FRONT,0.151,0.084,0.151,0.084,LINING,LINING);
    band(toe+UP*0.036,foot+UP*0.131,FRONT,0.15,0.084,0.086,0.075,HIDE,HIDE);
    sleeve(foot+UP*0.087,knee,0.07,0.094,HIDE);
    sleeve(lerp(foot,knee,0.28),lerp(foot,knee,0.71),0.073,0.103,STEEL);
    sleeve(lerp(foot,knee,0.71),lerp(foot,knee,0.86),0.103,0.093,RIM);
    sleeve(knee-UP*0.057,knee+UP*0.055,0.093,0.105,STEEL);
    sleeve(knee,hip,0.094,0.126,WOOL);
    sleeve(lerp(knee,hip,0.11),lerp(knee,hip,0.57),0.102,0.122,RIM);
    sleeve(lerp(knee,hip,0.53),lerp(knee,hip,0.62),0.125,0.126,HIDE);
}

fn arm(shoulder: double3, elbow: double3, hand: double3) {
    sleeve(shoulder,elbow,0.099,0.073,MAIL);
    sleeve(elbow-UP*0.057,elbow+UP*0.062,0.081,0.092,STEEL);
    sleeve(elbow,hand,0.078,0.055,LINING);
    sleeve(lerp(elbow,hand,0.13),lerp(elbow,hand,0.78),0.086,0.059,STEEL);
    sleeve(lerp(elbow,hand,0.69),lerp(elbow,hand,0.78),0.069,0.063,HIDE);
    sleeve(lerp(elbow,hand,0.8),hand,0.077,0.056,RIM);
    sleeve(hand-UP*0.066,hand+UP*0.058,0.067,0.06,HIDE);

    // The lower lames ride on the upper arm. Each overlaps the next.
    for i in 3 {
        let start = 0.47-i*0.12;
        let width = 0.111+i*0.01;
        sleeve(lerp(shoulder,elbow,start),lerp(shoulder,elbow,start-0.155),width,width-0.004,RIM);
    }
    let cap = shoulder+UP*0.017;
    band(cap-UP*0.048,cap+UP*0.024,FRONT,0.153,0.148,0.152,0.132,STEEL,STEEL);
    band(cap+UP*0.024,cap+UP*0.084,FRONT,0.152,0.132,0.11,0.089,RIM,RIM);
    band(cap+UP*0.084,cap+UP*0.102,FRONT,0.11,0.089,0.058,0.043,RIM,RIM);
}

// Keep the portrait on four panels across the opening of the coif. Carry
// the same texture coordinates over the jaw, cheekbones and forehead.
fn head(collar: double3, look: double3) {
    let base = collar+UP*0.035+look*0.031;
    let jaw = base+UP*0.053;
    let nose = base+UP*0.101;
    let eyes = base+UP*0.152;
    let hair = base+UP*0.209;
    let arch = 0.034;
    band(base,jaw,look,0.116,0.11,0.132,0.131,PORTRAIT,MAIL,1.0,0.795);
    band(jaw,nose,look,0.132,0.131,0.155,0.137,PORTRAIT,MAIL,0.795,0.596);
    band(nose,eyes,look,0.155,0.137,0.137,0.141,PORTRAIT,MAIL,0.596,0.361);
    band(eyes,hair,look,0.137,0.141,0.134,0.14,PORTRAIT,MAIL,0.361,0.0,0,arch);

    let top = hair+UP*0.08;
    band(hair-UP*0.003,hair+UP*0.007,look,0.135,0.141,0.136,0.142,LINING,MAIL,1,0,arch,arch);
    band(hair+UP*0.006,top,look,0.136,0.142,0.115,0.117,MAIL,MAIL,1,0,arch,0);
    band(top,top+UP*0.039,look,0.115,0.117,0.054,0.058,MAIL,MAIL);
    // A leather binding runs down the sides of the face opening.
    let right = double3 { -look.z,0,look.x };
    for j in 2 {
        let side = right*(if j==0 { -1.0 } else { 1.0 });
        let seam = side*0.113+look*0.072;
        sleeve(jaw+seam,hair+seam+UP*0.01,0.009,0.008,LINING);
        sleeve(base+seam*0.82,jaw+seam,0.01,0.009,LINING);
    }
}

fn draw_fighter() {
    leg(double3 { 0.25,0,0.2 },double3 { 0.02,0.5,0.14 },double3 { -0.03,0.94,0.11 });
    leg(double3 { -0.32,0,-0.22 },double3 { -0.14,0.5,-0.16 },double3 { -0.03,0.94,-0.11 });
    let yaw = clamp((w.hz - SZ) * 0.55, -0.35, 0.35);
    let cy = cos(yaw);
    let sy = sin(yaw);
    let lean = clamp((w.hx - 0.35) * 0.14, -0.06, 0.09);
    let f = double3 { cy,0,sy };
    let waist = double3 { -0.02+lean*0.35,1,0 };
    let collar = double3 { lean,1.46,0 };
    band(waist-UP*0.26,waist,f,0.184,0.264,0.15,0.196,MAIL,MAIL);
    band(waist-UP*0.218,waist,f,0.188,0.27,0.158,0.205,COAT,COAT);
    band(waist,collar-UP*0.035,f,0.14,0.18,0.168,0.239,CHEST,BACK);
    for j in 3 {
        let edge = waist-UP*(0.146-0.055*j);
        band(edge,edge+UP*0.063,f,0.191-0.011*j,0.27-0.019*j,0.172-0.011*j,0.244-0.019*j,RIM,RIM);
    }
    band(waist-UP*0.018,waist+UP*0.07,f,0.166,0.219,0.158,0.204,BELT,HIDE);

    // The skirt of the mail coif flares over the shoulders and breastplate.
    band(collar-UP*0.095,collar+UP*0.024,f,0.196,0.285,0.148,0.158,MAIL,MAIL);
    band(collar+UP*0.02,collar+UP*0.098+f*0.021,f,0.148,0.161,0.121,0.126,MAIL,MAIL);
    let turn = yaw*0.42-0.26;
    head(collar,double3 { cos(turn),0,sin(turn) });

    // The free arm balances the turn of the chest.
    let lsh_x = lean - 0.27 * sy;
    let lsh_y = 1.40;
    let lsh_z = 0.27 * cy;
    // Slight natural counterbalance swing in chest-local space.
    let bal_x = -0.06 * (w.hx - 0.35);
    let lel_lx = 0.07 + bal_x;
    let lel_lz = 0.36;
    let lel_x = lean + lel_lx * cy - lel_lz * sy;
    let lel_y = 1.12;
    let lel_z = lel_lx * sy + lel_lz * cy;
    let lha_lx = 0.25 + bal_x * 1.4;
    let lha_lz = 0.30;
    let lha_x = lean + lha_lx * cy - lha_lz * sy;
    let lha_y = 0.99;
    let lha_z = lha_lx * sy + lha_lz * cy;
    arm(double3 { lsh_x,lsh_y,lsh_z }, double3 { lel_x,lel_y,lel_z }, double3 { lha_x,lha_y,lha_z });

    // Follow the shoulder as the chest turns.
    let sx = lean + 0.03 * cy + 0.25 * sy;
    let sy_sh = SY;
    let sz = 0.03 * sy - 0.25 * cy;
    let mx = (sx + w.hx) / 2;
    let my = (sy_sh + w.hy) / 2;
    let mz = (sz + w.hz) / 2;
    let rx = w.hx - sx;
    let ry = w.hy - sy_sh;
    let rz = w.hz - sz;
    let d = sqrt(rx * rx + ry * ry + rz * rz) + 0.0001;
    let rise = sqrt(max(0.0, 0.38 * 0.38 - d * d / 4));
    // The elbow points down and outward from the twisted torso (-Z local = (+sy, 0, -cy)).
    let px_p = 0.6 * sy;
    let py_p = -0.75;
    let pz_p = -0.6 * cy;
    let along = (px_p * rx + py_p * ry + pz_p * rz) / d;
    var ex = px_p - along * rx / d;
    var ey = py_p - along * ry / d;
    var ez = pz_p - along * rz / d;
    let el = sqrt(ex * ex + ey * ey + ez * ez) + 0.0001;
    ex = mx + ex / el * rise;
    ey = my + ey / el * rise;
    ez = mz + ez / el * rise;
    arm(double3 { sx,sy_sh,sz }, double3 { ex,ey,ez }, double3 { w.hx,w.hy,w.hz });

    // The sword: grip, crossguard and a flat blade.
    let gx = w.hx; let gy = w.hy; let gz = w.hz;
    limb(gx - w.dx * 0.14, gy - w.dy * 0.14, gz - w.dz * 0.14, gx + w.dx * 0.05, gy + w.dy * 0.05, gz + w.dz * 0.05,
         0.028, 0.028, 0.0, 1.0, 0.3, T_LEATHER);
    obox(gx, gy, gz, 0.05, 0.0, 0.0, 0.0, 0.05, 0.0, 0.0, 0.0, 0.05, T_LEATHER, T_LEATHER);
    // The guard lies across the blade, level with the floor where it can.
    var cx = w.dz;
    var cz = -w.dx;
    let cl = hypot(cx, cz);
    if cl < 0.05 { cx = 1.0; cz = 0.0; } else { cx = cx / cl; cz = cz / cl; }
    let bx = gx + w.dx * 0.07;
    let by = gy + w.dy * 0.07;
    let bz = gz + w.dz * 0.07;
    limb(bx - cx * 0.13, by, bz - cz * 0.13, bx + cx * 0.13, by, bz + cz * 0.13, 0.025, 0.025, w.dx, w.dy, w.dz, T_GOLD);
    limb(bx, by, bz, gx + w.dx * BLADE, gy + w.dy * BLADE, gz + w.dz * BLADE, 0.06, 0.014, cx, 0.0, cz, T_BLADE);
}

// A 3x5 pixel font, one bit per dot, so labels need no text support.
let CHARS = "ABCDEFGHIKLMNOPRSTUWXY+0123456789";
let FONT = [11245, 27566, 14627, 27502, 31143, 31140, 14699, 23533, 29847, 23469, 18727, 24557, 27501, 11114, 27556, 27565, 14478, 29842, 23407, 23549, 23213, 23186, 1488, 31599, 11415, 29671, 29647, 23497, 31183, 31215, 29257, 31727, 31695];

fn glyph(code: u8, x: f64, y: f64, size: f64, color: const u8[:]) {
    for k in 0..CHARS.len {
        if CHARS[k] == code {
            let g = FONT[k];
            for dot in 15 {
                if (g / (1 << (14 - dot))) % 2 == 1 {
                    rect(x + (dot % 3) * size, y + (dot / 3) * size, size, size, color);
                }
            }
        }
    }
}

fn write(text: const u8[:], x: f64, y: f64, color: const u8[:]) {
    for n in 0..text.len { glyph(text[n], x + n * 4, y, 1, color); }
}

fn number(value: i64, x: f64, y: f64, size: f64, color: const u8[:]) {
    let digits = "0123456789";
    var v = value;
    var count = 1;
    if v >= 10 { count = 2; }
    if v >= 100 { count = 3; }
    for i in count {
        glyph(digits[v % 10], x + (count - 1 - i) * 4 * size, y, size, color);
        v = v / 10;
    }
}

// The nine hand positions, with the one being held lit up. The middle one is the thrust.
fn draw_keys() {
    rect(4, 81, 17, 17, "#000000a0");
    for j in 3 {
        for i in 3 {
            var on = (i - 1) as f64 == round(w.in_x) && (j - 1) as f64 == round(w.in_y);
            if i == 1 && j == 1 { on = w.in_act && abs(w.in_x) < 0.1 && abs(w.in_y) < 0.1; }
            rect(5 + i * 5, 82 + j * 5, 4, 4, if on { SUN } else { "#3a3f5c" });
        }
    }
}

export "physics-sword" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !sheet_ready {
        let armour = art_ready("meshes/warder.png");
        let face_ready = art_ready("meshes/warder-face.webp");
        if !armour || !face_ready { return; }
        read_art("armoury", sheet[..64000]);
        buffer_start(320,192,1);
        draw_image("meshes/warder.png",0,0,320,192);
        draw_image("meshes/warder-face.webp",0,0,64,64);
        read_buffer(sheet[64000..]);
        buffer_end();
        // Before the art has loaded the read comes back empty; try again next frame.
        sheet_ready = sheet[3] != 0;
    }
    weight = clamp(number_control("weight", 1), 0.5, 2.5);
    let now_canned = toggle("canned");
    let steps, reset = advance(time, dt, LOOP);
    if reset || now_canned != canned {
        w = World {};
        for i in 16 { w.trail[i] = Mark { w.hx + w.dx * BLADE, w.hy + w.dy * BLADE, w.hz + w.dz * BLADE, 0 }; }
    }
    canned = now_canned;
    for i in steps {
        step(tick(replay(w)));
    }

    // Let the replay pass the painted face before drifting behind the shoulder.
    let orbit = cos((time-1.6)*PI/5.0);
    var around = if clock.live { 0.95 } else { 1.73 + orbit*0.59 };
    var high = if clock.live { 1.9 } else { 1.61 - orbit*0.24 };
    if hover {
        around = 1.15 + (80 - px) / 80 * 1.62;
        high = 1.9 + (50 - py) / 50 * 1.2;
    }
    let distance = 3.35 + 0.49*max(0.0,cos(around));
    let portrait = toggle("portrait");
    focal = FOCAL;
    if portrait {
        // The small UV tiles are easier to inspect with a tighter orbit.
        let angle = if hover { (px-80)*PI/80 } else { -0.63+0.38*cos(time*PI/5) };
        let level = if hover { (50-py)*0.008 } else { 0.06 };
        focal = FOCAL*2.0;
        look_from(2.28*cos(angle),1.48+level*2,2.28*sin(angle),0,1.48,0);
    } else {
        let focus = 0.64;
        look_from(focus-cos(around)*distance,high,-sin(around)*distance,focus,0.93,0.0);
    }

    // Start from an empty picture: dark, and nothing drawn at any distance.
    for i in SW*SH {
        pixels[i * 4] = 14;
        pixels[i * 4 + 1] = 12;
        pixels[i * 4 + 2] = 16;
        pixels[i * 4 + 3] = 255;
        depth[i] = 0.0;
    }
    draw_room();
    if !portrait { draw_shadows(); draw_dummy(); }
    draw_fighter();
    save();
    scale(1.0/SCALE, 1.0/SCALE);
    pixel_buffer(pixels[..], SW, SH);
    restore();
    if portrait { return; }

    // The tip's path: grey while it drifts, gold then red while it is fast enough to hurt.
    for i in 15 {
        let a = w.trail[(w.head + i) % 16];
        let b = w.trail[(w.head + i + 1) % 16];
        put(0, a.x, a.y, a.z);
        put(1, b.x, b.y, b.z);
        if scr_w[0] > 0 && scr_w[1] > 0 && b.speed > 2.5 {
            opacity((i + 1) / 15.0 * 0.85);
            let col = if b.speed > 11 { RED } else if b.speed > 5.5 { SUN } else { "#9aa0c8" };
            line(scr_x[0] / SCALE, scr_y[0] / SCALE, scr_x[1] / SCALE, scr_y[1] / SCALE, col);
            if b.speed > 5.5 { line(scr_x[0] / SCALE, scr_y[0] / SCALE + 0.6, scr_x[1] / SCALE, scr_y[1] / SCALE + 0.6, col); }
        }
    }
    opacity(1);

    // The number that floats up from the hit is as big as the hit.
    if w.last >= 0 && w.pop < 1.1 {
        put(0, w.pop_x, w.pop_y + w.pop * 0.5, w.pop_z);
        if scr_w[0] > 0 {
            let size = if w.last >= 20 { 3.0 } else if w.last >= 8 { 2.0 } else { 1.0 };
            let col = if w.last >= 20 { RED } else if w.last >= 8 { SUN } else { WHITE };
            let wide = (if w.last >= 10 { 8.0 } else { 4.0 }) * size;
            opacity(clamp((1.1 - w.pop) * 3, 0.0, 1.0));
            number(w.last, scr_x[0] / SCALE - wide / 2, scr_y[0] / SCALE - 10 - size * 3, size, col);
            opacity(1);
        }
    }

    // Top bar: which sword this is, and what the last hit did (clear of signal_jump badge).
    rect(0, 0, 160, 9, "#000000a0");
    if canned { write("CANNED SWING", 22, 2, PINK); } else { write("PHYSICS SWORD", 22, 2, MINT); }
    if w.last >= 0 {
        var where: const u8[:] = "HEAD";
        if w.zone == 1 { where = "BODY"; }
        if w.zone == 2 { where = "POST"; }
        write(where, 110, 2, WHITE);
        number(w.last, 130, 2, 1, SUN);
    }

    // Bottom: the keys held, and how fast the tip is moving right now.
    if !canned { draw_keys(); }
    write("SPEED", 26, 92, "#c8cce8");
    rect(48, 92, 80, 5, "#000000a0");
    let fill = clamp(w.tip_speed / 16, 0.0, 1.0) * 78;
    rect(49, 93, fill, 3, if w.tip_speed > 11 { RED } else if w.tip_speed > 5.5 { SUN } else { "#9aa0c8" });
    signal_jump(clock.prev.action);
}
