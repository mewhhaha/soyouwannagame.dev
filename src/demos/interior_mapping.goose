namespace interior_mapping_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

// The facade in world units. Every window opens onto one imaginary room.
let CELL_W = 1.3;
let FLOOR_H = 1.0;
let ROOM_D = 1.1;
let WIN_W = 0.7;
let WIN_H = 0.66;
let SILL = 0.17;
let REVEAL = 0.1;
let EDGE = -3.1;
let ROOF = 5.0;
let SHADE = [0.5, 0.48, 0.66];
let WALLS = [[0.95, 0.88, 0.74], [0.8, 0.84, 0.74], [0.66, 0.8, 0.76], [0.94, 0.66, 0.54], [0.86, 0.7, 0.78]];

fn fract(x: f64) -> f64 { x - floor(x) }
fn rand(a: f64, b: f64, salt: f64) -> f64 {
    let p = fract(a * 0.1031 + b * 0.713 + salt * 0.37) + 19.19;
    return fract(p * fract(p * (b + 3.17) * 0.0973 + a * 0.4) * 9.13);
}
// Colour helpers, written per channel: whole-array maths is slower in a hot loop.
fn mix3(a: f64[3], b: f64[3], t: f64) -> f64[3] {
    let k = clamp(t, 0.0, 1.0);
    return [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k];
}
fn lit(albedo: f64[3], light: f64[3], k: f64) -> f64[3] {
    return [albedo[0] * light[0] * k, albedo[1] * light[1] * k, albedo[2] * light[2] * k];
}
fn add_glow(c: f64[3], light: f64[3], k: f64) -> f64[3] {
    return [c[0] + light[0] * k, c[1] + light[1] * k, c[2] + light[2] * k];
}

// The painted dusk sky, looked up by viewing direction.
fn sky(dx: f64, dy: f64, dz: f64) -> f64[3] {
    let up = dy / sqrt(dx * dx + dy * dy + dz * dz);
    return texel(((dx / abs(dz) + 1.6) * 88) as i64, (min(31.0, (0.36 - up) * 85)) as i64);
}

// Far towers with a few lit windows, fading into the glow at the horizon.
fn skyline(dx: f64, dy: f64, dz: f64) -> f64[3] {
    let side = dx / dz;
    let up = dy / sqrt(dx * dx + dy * dy + dz * dz);
    let tower = floor(side * 20);
    if up > 0.015 + 0.08 * rand(tower, 0, 3) * rand(tower, 1, 4) { return sky(dx, dy, dz); }
    let ink = if rand(floor(side * 100), floor(up * 110), 5) > 0.93 { [255.0, 196.0, 120.0] } else { [56.0, 38.0, 74.0] };
    return mix3(ink, [236.0, 138.0, 112.0], 0.85 - abs(up) * 9);
}

// A lower block across the street. Its windows are plain lit rectangles.
fn neighbour(x: f64, y: f64) -> f64[3] {
    let wu = fract(x / 0.9);
    let wv = fract(y / 0.8);
    let lit = rand(floor(x / 0.9), floor(y / 0.8), 11) > 0.55;
    let c = if y > 2.62 { [150.0, 104.0, 118.0] }
            else if abs(wu - 0.5) > 0.24 || abs(wv - 0.55) > 0.24 { [78.0, 58.0, 90.0] }
            else if lit { [246.0, 176.0, 104.0] } else { [52.0, 54.0, 92.0] };
    return mix3(c, [236.0, 138.0, 112.0], 0.22);
}

// What hangs on the back wall. u and v run across and up the wall from 0 to 1.
fn back_wall(kind: f64, u: f64, v: f64, wall: f64[3], accent: f64[3]) -> f64[3] {
    if kind < 0.34 {
        if abs(u - 0.5) < 0.32 && v < (if abs(u - 0.5) < 0.27 { 0.32 } else { 0.2 }) { return accent; }
        if abs(u - 0.5) < 0.1 && abs(v - 0.62) < 0.1 { return if abs(u - 0.5) < 0.08 && abs(v - 0.62) < 0.08 { [0.9, 0.8, 0.5] } else { [0.3, 0.2, 0.15] }; }
    } else if kind < 0.67 {
        if u > 0.12 && u < 0.46 && v < 0.8 {
            let shelf = fract(v * 4);
            return if shelf < 0.15 || u < 0.14 || u > 0.44 { [0.45, 0.3, 0.2] }
                   else if shelf < 0.8 { mix3(accent, [0.9, 0.85, 0.7], rand(floor(u * 40), floor(v * 4), 6)) }
                   else { [0.12, 0.08, 0.07] };
        }
    } else {
        if abs(u - 0.78) < 0.06 && v < 0.14 { return [0.55, 0.3, 0.2]; }
        if (u - 0.78) * (u - 0.78) * 1.7 + (v - 0.33) * (v - 0.33) < 0.029 { return mix3([0.18, 0.4, 0.24], [0.36, 0.62, 0.38], rand(floor(u * 30), floor(v * 25), 7)); }
        if abs(u - 0.35) < 0.15 && abs(v - 0.55) < 0.12 { return [0.85, 0.6, 0.4]; }
    }
    return wall;
}

// Each room's ceiling light: warm, cool office white, or switched off.
fn lamp(col: f64, storey: f64) -> f64[3] {
    let r = rand(col, storey, 3);
    return if r < 0.36 { [0.0, 0.0, 0.0] } else if r < 0.48 { [0.84, 0.9, 1.0] } else { [1.0, 0.74, 0.46] };
}

// Interior mapping: from where the ray crosses the glass, find which face of the
// imaginary box behind it the ray reaches first, and colour the pixel by that face.
fn room(col: f64, storey: f64, ox: f64, oy: f64, dx: f64, dy: f64, dz: f64, time: f64) -> f64[3] {
    let tx = if dx > 0 { (CELL_W - ox) / dx } else if dx < 0 { -ox / dx } else { 1e9 };
    let ty = if dy > 0 { (FLOOR_H - oy) / dy } else if dy < 0 { -oy / dy } else { 1e9 };
    let tz = ROOM_D / dz;
    let t = min(tx, min(ty, tz));
    let x = ox + dx * t;
    let y = oy + dy * t;
    let z = dz * t;
    let seed = rand(col, storey, 1);
    let wall = WALLS[floor(seed * 5) as i64];
    let accent = lit(WALLS[floor(fract(seed * 7.3) * 5) as i64], [0.6, 0.6, 0.6], 1.0);
    let albedo = if t == tz { back_wall(fract(seed * 13.7), x / CELL_W, y / FLOOR_H, wall, accent) }
                 else if t == ty && dy < 0 { mix3([0.46, 0.3, 0.2], [0.55, 0.36, 0.24], fract(x * 6)) }
                 else if t == ty { [0.94, 0.92, 0.88] }
                 else if y < 0.06 { [0.95, 0.92, 0.85] } else { lit(wall, [0.86, 0.86, 0.86], 1.0) };
    let light = lamp(col, storey);
    if light[0] == 0 {
        // A dark room, lit only by the dusk outside and sometimes a flickering TV.
        let tv = if fract(seed * 3.1) < 0.4 { (0.6 + 0.3 * sin(time * 9 + col)) / (1 + 6 * (z - ROOM_D) * (z - ROOM_D)) } else { 0.0 };
        return lit(albedo, [0.16 + 0.3 * tv, 0.16 + 0.45 * tv, 0.3 + 0.7 * tv], 255);
    }
    let lx = x - CELL_W / 2;
    let ly = y - FLOOR_H;
    let lz = z - ROOM_D * 0.45;
    let d2 = lx * lx + ly * ly + lz * lz;
    if t == ty && dy > 0 && d2 < 0.014 { return [255.0, 248.0, 225.0]; }
    return lit(albedo, light, 255 * (0.5 + 1.5 / (1 + 3 * d2)));
}

// Limestone piers between the bays, terracotta panels between the floors.
fn wall_colour(hy: f64, u: f64, v: f64, glow: f64[3]) -> f64[3] {
    let warm = mix3(SHADE, [0.88, 0.66, 0.62], (hy - 2.2) / 2.8);
    if hy > ROOF - 0.26 { return lit([214.0, 190.0, 172.0], warm, if hy < ROOF - 0.21 { 0.55 } else { 1.0 }); }
    if abs(u) > WIN_W / 2 + 0.1 { return lit([205.0, 178.0, 160.0], warm, 1.08 - 0.5 * (abs(u) - 0.45)); }
    let band = abs(v - 0.06) < 0.025 || abs(v - SILL - WIN_H - 0.08) < 0.02;
    let base = if band { [200.0, 176.0, 150.0] } else { [140.0, 74.0, 66.0] };
    return add_glow(lit(base, warm, 1.0), glow, 90 * max(0.0, 1 - abs(v - SILL) * 6));
}

struct Camera { x: f64, y: f64, back: f64, cos_yaw: f64, sin_yaw: f64, rooms: bool, time: f64 }

// Follow one view ray. The facade is the plane z = 0 and the camera hovers `back`
// units in front of it. The flag says whether the ray went through a window.
fn shade(cam: Camera, sx: f64, sy: f64) -> f64[3], bool {
    let a = (sx - 80) / 110;
    let dx = a * cam.cos_yaw + cam.sin_yaw;
    let dy = (50 - sy) / 110;
    let dz = cam.cos_yaw - a * cam.sin_yaw;
    let hx = cam.x + dx * cam.back / dz;
    let hy = cam.y + dy * cam.back / dz;
    if hx < EDGE || hy > ROOF {
        // Past the corner or over the roof: a lower block 6 units further back, then the city.
        let far = (cam.back + 6) / dz;
        let ny = cam.y + dy * far;
        let nx = cam.x + dx * far;
        if ny < 2.75 && nx > -13 { return neighbour(nx, ny), false; }
        return skyline(dx, dy, dz), false;
    }
    let col = floor(hx / CELL_W);
    let storey = floor(hy / FLOOR_H);
    let u = hx - (col + 0.5) * CELL_W;
    let v = hy - storey * FLOOR_H;
    let glow = lamp(col, storey);
    if abs(u) > WIN_W / 2 || v < SILL || v > SILL + WIN_H || hy > ROOF - 0.3 { return wall_colour(hy, u, v, glow), false; }
    // Step back through the window reveal to the glass.
    let gu = u + dx / dz * REVEAL;
    let gv = v + dy / dz * REVEAL;
    if gu > WIN_W / 2 || gv < SILL { return add_glow(lit([176.0, 150.0, 140.0], SHADE, 1.0), glow, 70), false; }
    if gu < -WIN_W / 2 || gv > SILL + WIN_H { return add_glow(lit([90.0, 70.0, 80.0], SHADE, 1.0), glow, 40), false; }
    if abs(gu) > WIN_W / 2 - 0.03 || abs(gu) < 0.014 || abs(gv - SILL - 0.64 * WIN_H) < 0.014 { return [70.0, 56.0, 60.0], false; }
    // Without interior mapping, every window shows a pre-drawn
    // picture of its room, as seen from straight in front.
    let ex = if cam.rooms { dx } else { gu };
    let ey = if cam.rooms { dy } else { gv - SILL - WIN_H / 2 };
    let ez = if cam.rooms { dz } else { 1.8 };
    // Curtains hang flat against the glass, so they never shift the way the room does.
    let curtain = rand(col, storey, 9) < 0.3 && abs(gu) > WIN_W * 0.3;
    let inside = if curtain { lit(WALLS[3], if glow[0] > 0 { glow } else { [0.25, 0.25, 0.4] }, 220 * (0.8 + 0.2 * sin(gu * 90))) }
                 else { room(col, storey, gu + CELL_W / 2, gv, ex, ey, ez, cam.time) };
    let grazing = 1 - dz / sqrt(dx * dx + dy * dy + dz * dz);
    return mix3(inside, sky(dx, dy, -dz), 0.08 + 0.6 * grazing * grazing), true;
}

export "interior-mapping" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    load_texture("ridge");
    let pan = (px - 80) / 52;
    let yaw = -0.36 + 0.07 * pan;
    let cam = Camera { x: pan * 1.5, y: 4.2, back: 3.8, cos_yaw: cos(yaw), sin_yaw: sin(yaw), rooms: toggle("rooms"), time: time };
    for y in 100 {
        for x in 160 {
            var c, glass = shade(cam, x + 0.5, y + 0.25);
            if !glass {
                // Facade and sky are cheap, so a second ray softens their slanted edges.
                let lower, hit = shade(cam, x + 0.5, y + 0.75);
                c = mix3(c, lower, 0.5);
            }
            put_rgb(pixels[..], x, y, c[0], c[1], c[2]);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
