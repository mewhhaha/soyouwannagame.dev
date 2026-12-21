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
    wp: i64 = 1, stride: f64 = 0,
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
    let before = w.x;
    let prev_y = w.y;
    let mx = c.x * SPEED * STEP;
    let my = c.y * SPEED * STEP;
    if !wall_at(w.x + mx + (if mx > 0 { 3.0 } else { -3.0 }), w.y) { w.x += mx; }
    if !wall_at(w.x, w.y + my + (if my > 0 { 3.0 } else { -3.0 })) { w.y += my; }
    w.stride += hypot(w.x-before, w.y-prev_y)*1.6;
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

// The eye sits directly over the end of the tested arm. A higher angle at
// short distances keeps the player's feet and the next corner in view.
fn station(time: f64) {
    let pitch = atan2(5.5, w.reach);
    let lens = 4*hypot(5.5, w.reach);
    scene3(time, -PI/2-w.yaw, pitch, 78/lens, "#152948", "#ffae6a", w.x*4, w.y*4, 12, lens);
    shape3(BLOCK,192,192,-5,900,900,5,"#222e42");
    for j in 16 {
        for i in 16 {
            let x = i*24+12;
            let y = j*24+12;
            if grid[j*16+i] == 1 {
                shape3(BLOCK,x,y,22,23.9,23.9,44,"#192436");
                continue;
            }
            shape3(BLOCK,x,y,-1.2,23.9,23.9,2.4,if (i+j)%2==0 { "#48566a" } else { "#435063" },GRAIN);
            for side in 4 {
                let a = side*PI/2;
                if !wall_at(x/4+3.1*cos(a), y/4+3.1*sin(a)) { continue; }
                push3(x,y,0,a);
                shape3(BLOCK,15,0,22,6,24,44,"#202d45");
                shape3(BLOCK,12,0,18,0.8,23,26,"#416082");
                shape3(BLOCK,11.8,0,5,1.3,24,6,"#263854");
                shape3(BLOCK,11.9,0,33,1.2,24,4,"#e07739");
                shape3(BLOCK,11.4,0,2,1.4,21,0.55,"#4fe0ff",NEON);
                shape3(BLOCK,11.5,-10,21,2.6,2.5,42,"#192436",METAL);
                shape3(BLOCK,11,0,29,1,13,1.6,"#acfaff",NEON);
                for k in 4 {
                    shape3(BLOCK,11.45,3+k*1.25,12,0.6,0.56,6,"#1a283d",0,0,-0.26);
                }
                shape3(BLOCK,8,0,0.08,0.65,23.8,0.13,"#ffb35a");
                pop3();
            }
        }
    }
    // Cargo courier, with battery pack and footfalls driven by travel.
    push3(w.x*4,w.y*4,0,w.heading-PI/2);
    bot3(w.stride,"#ff7232");
    shape3(ROUND,0,-2.8,5.3,5,2.2,5,"#273545");
    shape3(BLOCK,0,-4,5.4,3.8,0.3,1.15,"#75fff6",NEON);
    shape3(BLOCK,0,-3.81,10.7,7,0.5,1.2,"#ffffd6");
    pop3();
    light3(w.x*4,w.y*4,13,21);
    finish3();
}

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
        if arm_on {
            w.reach = arm_length(w.x,w.y,w.yaw,wanted);
            w.hit = w.reach < wanted;
        }
    }
    for i in steps {
        step(arm_on, wanted, ease);
    }
    let cx = w.x - cos(w.yaw) * w.reach;
    let cy = w.y - sin(w.yaw) * w.reach;

    station(time);
    round_rect(3,3,44,57,2,"#091528eb");
    save();
    translate(5,5);
    scale(0.415,0.415);
    draw_map(cx,cy,arm_on,wanted);
    restore();
    label_number(w.reach,1,8,54,WHITE,3.8);
    label("/",23,54,STONE,3.8);
    label_number(wanted,0,30,54,STONE,3.8);
    let inside = wall_at(cx, cy);
    if inside {
        label("INSIDE A WALL", 25, 47, RED, 3.5, 1.0);
    } else if camera_blocked(cx, cy) {
        label("CLIPPING A WALL", 25, 47, RED, 3.5, 1.0);
    } else if !arm_on && arm_length(w.x,w.y,w.yaw,wanted) < wanted {
        label("WALL IN WAY", 25, 47, RED, 3.5, 1.0);
    } else if arm_on && w.hit {
        label("ARM CUT SHORT", 25, 47, GOLD, 3.5, 1.0);
    } else {
        label("ARM CLEAR", 25, 47, MINT, 3.5, 1.0);
    }
}
