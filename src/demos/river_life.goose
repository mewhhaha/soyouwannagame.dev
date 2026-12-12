namespace river_life_lesson;
import brook;
import stage;
import math;
import std;
import vec;

// The school follows a moving feeding spot. Each fish also keeps a little
// personal space. A splash temporarily takes priority over both instincts.
struct Fish { x: f64, z: f64, u: f64, v: f64, phase: f64, heading: f64 }
var koi = [Fish { 0, 0, 0, 0, 0, 0 }; 8];
var tick = -1;
var pool = false;
var splash_x = 0.0;
var splash_z = 0.0;
var age = 10.0;

// Only a press can startle the fish. Movement dents a separate patch of
// water, so a wake can cut across an expanding ring without restarting it.
fn splash(x: f64, z: f64) {
    splash_x = x;
    splash_z = z;
    age = 0;
}

// Two height fields on the water plane, 16 samples per world unit.
let SIDE = 160;
let AREA = 25600;
var waves: f32[51200] = [0; 51200];
var normals: u8[102400] = [0; 102400];
var front = 0;
var remaining = 0;
var tracking = false;
var last_px = 0.0;
var last_py = 0.0;

fn clear_wake() {
    if remaining > 0 {
        for i in waves.len { waves[i] = 0; }
        remaining = 0;
    }
    tracking = false;
}

// Cut a shallow groove along the entire stroke, even between slow frames.
fn cut(x: f64, z: f64, dx: f64, dz: f64) {
    let len = hypot(dx, dz);
    if len < 0.003 { return; }
    let samples = ceil(len*24) as i64;
    let strength = min(1.0, len*9);
    for j in samples {
        let u = (j+0.5)/samples;
        let a = 79.5+16*(x+dx*u);
        let b = 79.5+16*(z+dz*u);
        if a < 3 || a >= 156 || b < 3 || b >= 156 { continue; }
        let x0 = (a as i64)-2;
        let z0 = (b as i64)-2;
        for row in z0..(z0+6) {
            for col in x0..(x0+6) {
                let r = max(0, 1-((col-a)*(col-a)+(row-b)*(row-b))/6.25);
                let i = front+row*SIDE+col;
                waves[i] = min(waves[i], (-strength*r*r) as f32);
            }
        }
        remaining = 66;
    }
}

fn propagate() {
    if remaining == 0 { return; }
    remaining -= 1;
    if remaining == 0 {
        for i in waves.len { waves[i] = 0; }
        return;
    }
    // Neighbours pull each sample towards their level. Damping keeps the
    // side crests short enough for individual strokes to stay legible.
    let back = AREA-front;
    for row in 1..(SIDE-1) {
        for col in 1..(SIDE-1) {
            let i = row*SIDE+col;
            let j = front+i;
            let h = waves[j];
            let laplacian = waves[j-1]+waves[j+1]+waves[j-SIDE]+waves[j+SIDE]-4*h;
            waves[back+i] = 0.989*h + 0.876*(h-waves[back+i]) + 0.246*laplacian;
        }
    }
    front = back;
}

fn wake(px: f64, py: f64, hover: bool, steps: i64) {
    if steps > 66 { clear_wake(); }
    let moving = tracking && hover && (px != last_px || py != last_py);
    if moving || remaining > 0 {
        // Project both endpoints with this frame's camera. The gentle
        // camera orbit must not draw a wake under a motionless cursor.
        let x, z = brook::pick(last_px, last_py, 0);
        let u, v = brook::pick(px, py, 0);
        let n = clamp(steps, 1, 66);
        let dx = (u-x)/n;
        let dz = (v-z)/n;
        for k in n {
            if steps > 0 { propagate(); }
            if moving { cut(x+dx*k, z+dz*k, dx, dz); }
        }
        if remaining > 0 {
            for i in SIDE..(AREA-SIDE) {
                let j = front+i;
                normals[4*i] = clamp(128+85*(waves[j-1]-waves[j+1]), 1, 255) as u8;
                normals[4*i+1] = clamp(128+85*(waves[j-SIDE]-waves[j+SIDE]), 1, 255) as u8;
                normals[4*i+2] = clamp(128+65*waves[j], 1, 255) as u8;
            }
            brook::upload_wake(SIDE, normals[..]);
        }
    }
    tracking = hover;
    last_px = px;
    last_py = py;
}

fn start() {
    for i in 8 {
        let a = i*2.40;
        koi[i] = Fish { 1.5*cos(a), 1.75*sin(a), 0.7*cos(a), -0.8, 2*a, atan2(-0.8, 0.7*cos(a)) };
    }
    age = 10;
    clear_wake();
    tick = 0;
}

fn step(group: f64, avoid: bool) {
    let t = tick/60.0;
    var next = koi;
    // Read the old positions throughout. Swapping the arrays at the end
    // keeps the last fish from seeing an extra step of motion.
    for i in 8 {
        var f = koi[i];
        let a = t*0.72+i*2.4*(1-group);
        var ax = 0.98*sin(a)-f.x;
        var az = 1.77*cos(a)-f.z;
        for j in 8 {
            if i == j { continue; }
            let other = koi[j];
            let dx = f.x-other.x;
            let dz = f.z-other.z;
            let r2 = dx*dx+dz*dz;
            let spread = max(0, 1.65-r2)/(0.02+r2);
            ax += 1.38*spread*dx+group*0.22*(other.u-f.u);
            az += 1.38*spread*dz+group*0.22*(other.v-f.v);
        }
        let dx = f.x-splash_x;
        let dz = f.z-splash_z;
        let alarm = if avoid { 16*max(0, 1-age*1.35)/(0.29+dx*dx+dz*dz) } else { 0.0 };
        ax += dx*alarm-5.0*max(0, brook::bank(f.x, f.z)+1.4)*clamp(f.x, -1, 1);
        az += dz*alarm-3.0*max(0, abs(f.z)-2.9)*clamp(f.z, -1, 1);
        f.u += 0.041*ax;
        f.v += 0.041*az;
        let speed = hypot(f.u, f.v);
        let limit = min(0.976, (1.27+0.16*sin(i*3.1)+min(2.7, alarm))/max(0.001, speed));
        f.u *= limit;
        f.v *= limit;
        f.x += f.u/60;
        f.z += f.v/60;
        // Limit the turn rate so a startled fish never flips in a frame.
        let turn = atan2(f.v, f.u)-f.heading;
        f.heading += clamp(atan2(sin(turn), cos(turn)), -0.146, 0.146);
        f.phase += (4+3.9*speed)/60;
        next[i] = f;
    }
    koi = next;
    age += 1.0/60;
    tick += 1;
}

export "river-life" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !brook::begin("meshes/lotus.bin") { return; }
    if !pool {
        for j in 72 {
            for i in 96 {
                let x = (i-47.5)/4;
                let z = (j-35.5)/4;
                let bed = brook::bed_at(x, z);
                brook::cell(j*96+i, bed, -bed, 0, 0.24);
            }
        }
        pool = true;
    }
    let t = time%16.0;
    brook::camera(number_control("angle", -23)+4*sin(t*PI/8), 0.94, 10.4, 0);
    let goal = floor(t*60+0.001) as i64;
    let group = number_control("school", 0.8);
    let avoid = toggle("flee");
    if tick < 0 || goal < tick { start(); }
    let press = press_x();
    if press >= 0 { tracking = false; }
    wake(px, py, hover, goal-tick);
    // Only the recorded breakdown and cover supply a scripted splash.
    let cue = floor(number_control("splashAt", -1)*60+0.001) as i64;
    while tick < goal {
        if tick == cue { splash(0.6, -0.68); }
        step(group, avoid);
    }
    if press >= 0 {
        let x, z = brook::pick(press, press_y(), 0);
        if brook::bed_at(x, z) < 0 { splash(x, z); }
    }
    let swim = toggle("tails");
    for i in 8 {
        let f = koi[i];
        let flick = if swim { 0.69+0.26*hypot(f.u, f.v) } else { 0.0 };
        brook::actor(i, f.x, f.z, f.heading, 1.04+0.19*cos(i*2.5), f.phase, flick, -0.31+0.048*cos(4*i+t*2));
    }
    let ring = float4 { splash_x as f32, splash_z as f32, (age*1.9) as f32, max(0, 1-age*0.47) as f32 };
    brook::render(0, t, t*0.24, ring, float4 { 0, 0, if remaining > 0 { 1 } else { 0 }, 0 });
}
