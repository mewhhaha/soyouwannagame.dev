namespace water_flow_lesson;
import stage;
import brook;
import std;
import math;
import vec;

// Each cell stores ground height and water depth in world units. The sum
// is the level that its four neighbours see, even after a dam is built.
let GW = brook::W;
let GH = brook::H;
let N = GW*GH;
let STEP = 1.0/30;
let K = 0.21;
var ground: f64[6912] = [0; 6912];
var water: f64[6912] = [0; 6912];
var delta: f64[6912] = [0; 6912];
var vel_x: f64[6912] = [0; 6912];
var vel_y: f64[6912] = [0; 6912];
var tick = -1;
var elapsed = 0.0;

fn gauss(x: f64, y: f64, cx: f64, cy: f64, r: f64) -> f64 {
    let dx = (x - cx) / r;
    let dy = (y - cy) / r;
    return exp(-0.5 * (dx * dx + dy * dy));
}

fn hash(x: f64, y: f64) -> f64 {
    let v = sin(x * 127.1 + y * 311.7) * 43758.5453;
    return v - floor(v);
}

// Smooth random bumps: random heights at whole numbers, blended between.
fn noise(x: f64, y: f64) -> f64 {
    let ix = floor(x);
    let iy = floor(y);
    let fx = x - ix;
    let fy = y - iy;
    let sx = fx * fx * (3.0 - 2.0 * fx);
    let sy = fy * fy * (3.0 - 2.0 * fy);
    let top = hash(ix, iy) + (hash(ix + 1.0, iy) - hash(ix, iy)) * sx;
    let bottom = hash(ix, iy + 1.0) + (hash(ix + 1.0, iy + 1.0) - hash(ix, iy + 1.0)) * sx;
    return top + (bottom - top) * sy;
}

// Two valleys share a spring. The west channel has the lower lip.
fn build_ground() {
    for y in GH {
        for x in GW {
            let i = y*GW+x;
            let u = (x-47.5)/4;
            let v = (y-35.5)/4;
            let branch = clamp((v+2.6)*0.46, 0, 1);
            let bend = -1.24*sin(v*0.68+2.58)+0.2;
            let west = abs(u-bend+1.57*branch);
            let east = abs(u-bend-2.37*branch);
            let hills = 0.56*noise(x/7.8, y/7.1)+0.37*noise(x/3.2, y/3.9);
            let valley = min(west*west*0.25, east*east*0.24+branch*0.63);
            let slope = 1.14-0.155*v;
            let bowl = gauss(u, v, -0.43, -3.42, 1.43);
            let base = min(1.01+hills+0.056*abs(u), valley+0.26*hills);
            let h = slope+base-1.13*bowl-0.61*gauss(u, v, 1.82, 3.54, 1.18);
            // Short stone approaches hold up both ends of the bridge.
            let ends = min(abs(u-1.14), abs(u-5.46));
            let apron = clamp(2.6-2.6*hypot(ends, v-1.14), 0, 1);
            ground[i] = min(5.5, h+(2.47-h)*apron);
            water[i] = 0;
            vel_x[i] = 0;
            vel_y[i] = 0;
        }
    }
    tick = 0;
    elapsed = 0;
}

fn surface(i: i64) -> f64 { return ground[i] + water[i]; }

// One pass: every cell compares its surface with its four neighbours and sends a share of
// the difference to each lower one, never more than it holds.
fn flow_pass() {
    for i in N { delta[i] = 0.0; }
    for y in GH {
        for x in GW {
            let i = y * GW + x;
            let wi = water[i];
            if wi < 0.00001 { continue; }
            let s = ground[i] + wi;
            var fe = 0.0;
            var fw = 0.0;
            var fs = 0.0;
            var fn_ = 0.0;
            if x + 1 < GW { fe = max(0.0, (s - surface(i + 1)) * K); }
            if x > 0 { fw = max(0.0, (s - surface(i - 1)) * K); }
            if y + 1 < GH { fs = max(0.0, (s - surface(i + GW)) * K); }
            if y > 0 { fn_ = max(0.0, (s - surface(i - GW)) * K); }
            let total = fe + fw + fs + fn_;
            if total <= 0.0 { continue; }
            // A cell cannot give away more than it has.
            let scale = min(1.0, wi / total);
            fe = fe * scale;
            fw = fw * scale;
            fs = fs * scale;
            fn_ = fn_ * scale;
            delta[i] = delta[i] - fe - fw - fs - fn_;
            if x + 1 < GW { delta[i + 1] = delta[i + 1] + fe; }
            if x > 0 { delta[i - 1] = delta[i - 1] + fw; }
            if y + 1 < GH { delta[i + GW] = delta[i + GW] + fs; }
            if y > 0 { delta[i - GW] = delta[i - GW] + fn_; }
            // Remember which way the water went, to draw the current.
            vel_x[i] = vel_x[i] + (fe - fw);
            vel_y[i] = vel_y[i] + (fs - fn_);
        }
    }
    for i in N { water[i] = max(0.0, water[i] + delta[i]); }
}

fn advance(rate: f64) {
    for i in N {
        vel_x[i] *= 0.46;
        vel_y[i] *= 0.46;
    }
    for k in 4 {
        for y in 18..21 {
            for x in 44..47 { water[y*GW+x] += 0.020*rate; }
        }
        flow_pass();
        // The channel drains off the downstream edge.
        for x in GW { water[N-GW+x] = 0; }
    }
}

// Raise the ground round a cell, strongest in the middle.
fn raise(cx: f64, cy: f64, radius: f64, amount: f64) {
    let x0 = max(0.0, floor(cx - radius)) as i64;
    let x1 = min(GW - 1.0, ceil(cx + radius)) as i64;
    let y0 = max(0.0, floor(cy - radius)) as i64;
    let y1 = min(GH - 1.0, ceil(cy + radius)) as i64;
    for y in y0..(y1 + 1) {
        for x in x0..(x1 + 1) {
            let d = hypot(x - cx, y - cy) / radius;
            if d < 1.0 {
                let i = y * GW + x;
                ground[i] = min(5.6, ground[i] + amount * (1.0 - d * d));
            }
        }
    }
}

// Walk a ray down through the editable surface. Each test is in the
// camera's current orientation, so the brush still works after a turn.
fn pick(px: f64, py: f64) -> f64, f64 {
    var h = 6.0;
    while h> -2 {
        let u, v = brook::pick(px, py, h);
        let x = clamp(47.5+4*u, 0, 95);
        let y = clamp(35.5+4*v, 0, 71);
        let i = (floor(y+0.5) as i64)*GW+(floor(x+0.5) as i64);
        if h <= surface(i) { return x, y; }
        h -= 0.045;
    }
    return -100.0, -100.0;
}

export "water-flow" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !brook::begin("meshes/headwaters.bin") { return; }
    brook::camera(number_control("angle", -14), 0.97, 16.35, 1.76);
    let goal = floor((time%24.0)/STEP+0.0001) as i64;
    let rate = number_control("spring", 1);
    let flowing = toggle("flow");
    if tick < 0 || goal < tick {
        build_ground();
        for n in 64 { advance(1); }
    }
    let paint = hover && pointer_down();
    var cx = 0.0;
    var cy = 0.0;
    if paint {
        let a, b = pick(px, py);
        cx = a;
        cy = b;
        if dt == 0 && goal == tick { raise(cx, cy, 3.1, 0.12); }
    }
    let auto_dam = toggle("dam");
    while tick < goal {
        if auto_dam && tick >= 180 && tick < 276 {
            let x = 34.0+(tick-180)*0.15;
            raise(x, 39.4, 3.38, 0.059);
        }
        if paint { raise(cx, cy, 3.1, 0.14); }
        if flowing { advance(rate); elapsed += STEP; }
        tick += 1;
    }
    for i in N {
        brook::cell(i, ground[i], water[i], vel_x[i]*6, vel_y[i]*6);
    }
    let display = float4 { 0, if toggle("vectors") { 1 } else { 0 }, 0, 0 };
    brook::render(2, elapsed, elapsed*0.9, float4 { 0, 0, 0, 0 }, display);
}
