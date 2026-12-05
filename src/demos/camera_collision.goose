namespace camera_collision_lesson;
import stage;
import kit;
import std;
import math;

// A third-person camera on a spring arm. The camera wants to sit ARM units behind the hero.
// Each step, look along that arm from the hero: if a wall is in the way, put the camera just in
// front of the wall, and when the way is clear again let it ease back out.

let LOOP = 12.0;
let TILE = 6.0;
let SPEED = 32.0;
let PROBE = 2.0;       // how fat the camera is, so it does not sit in a wall's face
let FOV = 1.2;

// The corridors, as boxes of tiles: left, top, right, bottom (right and bottom excluded).
let FL = [1, 1, 7, 7, 12, 4, 4];
let FT = [12, 10, 5, 5, 1, 1, 3];
let FR = [3, 9, 9, 14, 14, 14, 6];
let FB = [15, 12, 12, 7, 7, 3, 5];
var grid: i64[256] = [1; 256];
var grid_ready = false;

// The hero walks to the far end of the corridors and back.
let WP_X = [12.0, 12.0, 48.0, 48.0, 78.0, 78.0, 30.0, 78.0, 78.0, 48.0, 48.0, 12.0, 12.0];
let WP_Y = [84.0, 66.0, 66.0, 36.0, 36.0, 12.0, 12.0, 12.0, 36.0, 36.0, 66.0, 66.0, 84.0];

struct World {
    x: f64 = 12, y: f64 = 82,
    heading: f64 = -1.5708,   // the way the hero faces
    yaw: f64 = -1.5708,       // the way the camera points. It trails behind the heading.
    reach: f64 = 5,           // the arm's length now
    wp: i64 = 1,
    hit: bool = false,        // the arm was cut short this step
}
var w = World {};

fn build_grid() {
    for i in 256 { grid[i] = 1; }
    for k in 7 {
        for ty in FT[k]..FB[k] {
            for tx in FL[k]..FR[k] {
                grid[ty * 16 + tx] = 0;
            }
        }
    }
    grid_ready = true;
}

fn wall_at(x: f64, y: f64) -> bool {
    let tx = floor(x / TILE) as i64;
    let ty = floor(y / TILE) as i64;
    if tx < 0 || ty < 0 || tx > 15 || ty > 15 { return true; }
    return grid[ty * 16 + tx] == 1;
}

// A camera is fat: test its middle and four points a PROBE away.
fn camera_blocked(x: f64, y: f64) -> bool {
    return wall_at(x, y) || wall_at(x - PROBE, y) || wall_at(x + PROBE, y)
        || wall_at(x, y - PROBE) || wall_at(x, y + PROBE);
}

// Walk from the hero toward the camera's wanted spot and stop at the first wall.
fn arm_length(x: f64, y: f64, yaw: f64, wanted: f64) -> f64 {
    let bx = -cos(yaw);
    let by = -sin(yaw);
    var s = 0.0;
    while s < wanted {
        s += 0.5;
        if camera_blocked(x + bx * s, y + by * s) { return max(s - 0.5, 1.0); }
    }
    return wanted;
}

fn wrap_angle(a: f64) -> f64 {
    var r = a;
    while r > PI { r -= 2 * PI; }
    while r < -PI { r += 2 * PI; }
    return r;
}

fn step(arm_on: bool, wanted: f64, ease: f64) {
    let dx = WP_X[w.wp] - w.x;
    let dy = WP_Y[w.wp] - w.y;
    let len = hypot(dx, dy);
    let c = tick(if len < 0.01 { Input {} } else { Input { x: dx / len, y: dy / len } });
    let mx = c.x * SPEED * STEP;
    let my = c.y * SPEED * STEP;
    if !wall_at(w.x + mx + (if mx > 0 { 3.0 } else { -3.0 }), w.y) { w.x += mx; }
    if !wall_at(w.x, w.y + my + (if my > 0 { 3.0 } else { -3.0 })) { w.y += my; }
    if c.x != 0 || c.y != 0 { w.heading = atan2(c.y, c.x); }
    if len < 2 { w.wp = (w.wp + 1) % 13; }

    // The camera turns after the hero, a little late.
    w.yaw += wrap_angle(w.heading - w.yaw) * (1 - exp(-STEP * 2));

    if arm_on {
        let reach = arm_length(w.x, w.y, w.yaw, wanted);
        w.hit = reach < wanted - 0.1;
        // Pulled in at once. Eased back out, so it does not jump when the wall is gone.
        w.reach = if reach < w.reach { reach } else { min(reach, w.reach + ease * STEP) };
    } else {
        w.hit = false;
        w.reach = wanted;
    }
}

// ---- what the camera sees ----

fn draw_view(cx: f64, cy: f64, x0: f64, y0: f64) {
    let size = 58.0;
    rect(x0, y0, size, size / 2, "#10132a");
    rect(x0, y0 + size / 2, size, size / 2, "#3a4260");
    if wall_at(cx, cy) {
        // The camera is inside the wall: nothing but the wall's insides.
        rect(x0, y0, size, size, "#07080f");
        box(x0 - 0.5, y0 - 0.5, size + 1, size + 1, RED);
        return;
    }
    let aim = atan2(w.y - cy, w.x - cx);
    for i in 58 {
        let a = aim + (i / 58.0 - 0.5) * FOV;
        let rx = cos(a);
        let ry = sin(a);
        var d = 0.0;
        while d < 90 {
            if wall_at(cx + rx * d, cy + ry * d) { break; }
            d += 0.5;
        }
        // Is the hero in front of that wall? A ray against a circle of radius 3.
        let hx = w.x - cx;
        let hy = w.y - cy;
        let along = hx * rx + hy * ry;
        let off2 = hx * hx + hy * hy - along * along;
        var seen = -1.0;
        if along > 0 && off2 < 5 { seen = along - sqrt(5 - off2); }
        let h = min(size, 130 / max(d, 1.0));
        let shade = clamp(1.2 - d / 60, 0.3, 1.0);
        let mid = y0 + size / 2;
        let col = if (i % 2) == 0 { "#a4acdc" } else { "#959dd0" };
        opacity(1);
        rect(x0 + i, mid - h / 2, 1, h, col);
        opacity(1 - shade);
        rect(x0 + i, mid - h / 2, 1, h, "#0a0c18");
        opacity(1);
        if seen >= 0 && seen < d {
            // Standing on the floor, half as tall as the wall at its distance.
            let floor_y = min(y0 + size, mid + 65 / max(seen, 1.0));
            let top = max(y0, floor_y - 65 / max(seen, 1.0));
            rect(x0 + i, top, 1, floor_y - top, MINT);
            rect(x0 + i, top, 1, (floor_y - top) * 0.25, "#d6fff3");
        }
    }
    box(x0 - 0.5, y0 - 0.5, size + 1, size + 1, "#4a5070");
}

// ---- drawing ----

fn draw_map(cx: f64, cy: f64, arm_on: bool, wanted: f64) {
    for ty in 0..16 {
        for tx in 0..16 {
            let x = tx * TILE;
            let y = ty * TILE;
            if grid[ty * 16 + tx] == 1 {
                rect(x, y, TILE, TILE, "#232842");
            } else {
                rect(x, y, TILE, TILE, if (tx + ty) % 2 == 0 { "#59628a" } else { "#535b82" });
            }
        }
    }
    // The wall's edge, where the floor stops.
    for ty in 0..16 {
        for tx in 0..16 {
            if grid[ty * 16 + tx] == 1 {
                let x = tx * TILE;
                let y = ty * TILE;
                if ty < 15 && grid[(ty + 1) * 16 + tx] == 0 { rect(x, y + TILE - 1.2, TILE, 1.2, "#8d93b8"); }
                if ty > 0 && grid[(ty - 1) * 16 + tx] == 0 { rect(x, y, TILE, 1.2, "#8d93b8"); }
                if tx < 15 && grid[ty * 16 + tx + 1] == 0 { rect(x + TILE - 1.2, y, 1.2, TILE, "#8d93b8"); }
                if tx > 0 && grid[ty * 16 + tx - 1] == 0 { rect(x, y, 1.2, TILE, "#8d93b8"); }
            }
        }
    }
    let bx = -cos(w.yaw);
    let by = -sin(w.yaw);
    // Where the camera wants to be, and the whole arm.
    let wx = w.x + bx * wanted;
    let wy = w.y + by * wanted;
    line(w.x, w.y, wx, wy, WHITE, 1.5, 1.5);
    ring(wx, wy, PROBE, WHITE, 1.0, 1.0);
    // The part of the arm that is free.
    line(w.x, w.y, cx, cy, if arm_on { MINT } else { RED }, 0, 0);
    if arm_on && w.hit {
        // The first wall the arm touched.
        let hx = w.x + bx * (w.reach + PROBE + 0.5);
        let hy = w.y + by * (w.reach + PROBE + 0.5);
        cross(hx, hy, RED, 2.4);
    }
    // The camera, looking back at the hero.
    let aim = atan2(w.y - cy, w.x - cx);
    let inside = wall_at(cx, cy);
    let ccol = if inside { RED } else { GOLD };
    let fx = cos(aim);
    let fy = sin(aim);
    line(cx, cy, cx + cos(aim - FOV / 2) * 16, cy + sin(aim - FOV / 2) * 16, ccol, 1.0, 1.5);
    line(cx, cy, cx + cos(aim + FOV / 2) * 16, cy + sin(aim + FOV / 2) * 16, ccol, 1.0, 1.5);
    quad(cx - fx * 3 - fy * 3, cy - fy * 3 + fx * 3, cx - fx * 3 + fy * 3, cy - fy * 3 - fx * 3,
         cx + fx * 2.4 + fy * 3, cy + fy * 2.4 - fx * 3, cx + fx * 2.4 - fy * 3, cy + fy * 2.4 + fx * 3, ccol);
    // The hero, with a nose for the way it faces.
    ell(w.x, w.y + 1, 4, 4, "#0a0c14");
    ell(w.x, w.y, 3.8, 3.8, INK);
    ell(w.x, w.y, 3.1, 3.1, MINT);
    let hxn = cos(w.heading);
    let hyn = sin(w.heading);
    quad(w.x + hxn * 5.6, w.y + hyn * 5.6, w.x + hxn * 2 - hyn * 1.8, w.y + hyn * 2 + hxn * 1.8,
         w.x + hxn * 2 + hyn * 1.8, w.y + hyn * 2 - hxn * 1.8, w.x + hxn * 2.5, w.y + hyn * 2.5, WHITE);
}

export "camera-collision" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let arm_on = toggle("arm");
    let wanted = number_control("length", 26);
    let ease = number_control("ease", 30);
    if !grid_ready { build_grid(); }
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        w.reach = wanted;
    }
    for i in steps {
        step(arm_on, wanted, ease);
    }
    let cx = w.x - cos(w.yaw) * w.reach;
    let cy = w.y - sin(w.yaw) * w.reach;

    rect(0, 0, 160, 100, "#0c0d18");
    save();
    translate(2, 2);
    draw_map(cx, cy, arm_on, wanted);
    restore();

    label("CAMERA VIEW", 100, 10, STONE, 5.0);
    draw_view(cx, cy, 100, 20);
    let inside = wall_at(cx, cy);
    if inside {
        label("INSIDE A WALL", 129, 82, RED, 5.0, 1.0);
    } else if camera_blocked(cx, cy) {
        label("CLIPPING A WALL", 129, 82, RED, 5.0, 1.0);
    } else if arm_on && w.hit {
        label("ARM CUT SHORT", 129, 82, GOLD, 5.0, 1.0);
    } else {
        label("ARM CLEAR", 129, 82, MINT, 5.0, 1.0);
    }
    label("ARM", 100, 91, STONE, 4.5);
    label_number(w.reach, 0, 113, 91, WHITE, 4.5);
    label("/", 121, 91, STONE, 4.5);
    label_number(wanted, 0, 126, 91, STONE, 4.5);
}
