namespace ai_director_lesson;
import stage;
import kit;
import std;
import math;

let LOOP = 40.0;
let TOP = 15.0;      // the wet city street runs from y 15 to y 51
let BOTTOM = 51.0;
let GROUP_X = 34.0;  // where the four survivors hold formation
let GROUP_Y = 33.0;
let SPEED = 6.0;     // how fast the street scrolls past as they push forward
let PEAK_AT = 0.8;   // intensity that ends the build-up
let PEAK_HOLD = 3.5; // seconds to keep the pressure on at the top
let RELAX_FOR = 6.0; // seconds of quiet, at least
let RANGE = 50.0;    // how far the survivors can shoot

// The director's four moods, plus a plain constant stream for comparison.
let BUILD = 0;
let PEAK = 1;
let FADE = 2;
let RELAX = 3;
let CONSTANT = 4;
let NAMES = ["BUILD UP", "PEAK", "FADE", "RELAX", "CONSTANT"];
let TINT = ["#ff9f4a", "#ff5263", "#b87cff", "#3ed598", "#8896b3"];
let FILL_TINT = [
    "rgba(255,159,74,0.22)",
    "rgba(255,82,99,0.28)",
    "rgba(184,124,255,0.22)",
    "rgba(62,213,152,0.20)",
    "rgba(136,150,179,0.20)",
];
let AREA_TINT = [
    "rgba(255,159,74,0.48)",
    "rgba(255,82,99,0.58)",
    "rgba(184,124,255,0.45)",
    "rgba(62,213,152,0.42)",
    "rgba(136,150,179,0.38)",
];
let SURV_ACCENT = ["#e8be5a", "#ff6b8b", "#6fb4ff", "#4de0aa"];
let SURV_COAT = ["#45503a", "#5c2537", "#2b3d57", "#244743"];

struct Zed { x: f64 = 0, y: f64 = 0, alive: bool = false, speed: f64 = 10, bite: f64 = 0, kind: i64 = 0 }
struct Splat { x: f64 = 0, y: f64 = 0, age: f64 = 9.0 }

struct World {
    director: bool = true, phase: i64 = 0, phase_time: f64 = 0, spawn_wait: f64 = 0.5,
    intensity: f64 = 0, seed: i64 = 1, flash: f64 = 0,
    aim: f64[4] = [0.1, 0.4, 0.7, 0.9], tracer: f64[4] = [0.0; 4],
    target_y: f64[4] = [0.0; 4], target_x: f64[4] = [0.0; 4],
    zs: Zed[24] = [Zed {}; 24],
    splats: Splat[16] = [Splat {}; 16],
    splat_head: i64 = 0,
}
var w = World {};
var history: f64[400] = [0.0; 400];
var phases: u8[400] = [0; 400];

fn rnd() -> f64 {
    w.seed = (w.seed * 48271) % 2147483647;
    return w.seed / 2147483647.0;
}

fn spawn(count: i64) {
    for n in count {
        for &z in w.zs {
            if !z.alive {
                z.alive = true;
                z.x = 165.0 + rnd() * 10.0;
                z.y = TOP + 4.0 + rnd() * (BOTTOM - TOP - 8.0);
                z.speed = 15.0 + rnd() * 8.0;
                z.bite = 0.0;
                z.kind = (w.seed % 3) as i64;
                break;
            }
        }
    }
}

fn enter(phase: i64) {
    w.phase = phase;
    w.phase_time = 0.0;
}

// The director watches how intense things are for the players and decides what to spawn.
// Build up until it peaks, hold the peak briefly, let it fade, then leave the players alone.
fn director_step() {
    w.phase_time += STEP;
    if w.phase == BUILD {
        w.spawn_wait -= STEP;
        if w.spawn_wait <= 0.0 {
            spawn(2 + (rnd() * 3.0) as i64);
            w.spawn_wait = 0.6 + rnd() * 0.4;
        }
        if w.intensity >= PEAK_AT { enter(PEAK); }
    } else if w.phase == PEAK {
        if w.phase_time >= PEAK_HOLD { enter(FADE); }
    } else if w.phase == FADE {
        if w.intensity < 0.35 { enter(RELAX); }
    } else if w.phase == RELAX {
        if w.phase_time >= RELAX_FOR && w.intensity < 0.15 {
            enter(BUILD);
            w.spawn_wait = 0.3;
        }
    }
}

// The same enemies, with no director: a steady stream whatever is happening.
fn constant_step() {
    w.spawn_wait -= STEP;
    if w.spawn_wait <= 0.0 {
        spawn(2 + (rnd() * 3.0) as i64);
        w.spawn_wait = 1.2;
    }
}

fn world_step() {
    if w.director { director_step(); } else { constant_step(); }
    let t = sim_time();
    for &z in w.zs {
        if !z.alive { continue; }
        z.x -= z.speed * STEP;
        if z.x < GROUP_X + 12.0 {
            z.x = max(z.x, GROUP_X + 12.0);
            z.y += (GROUP_Y - z.y) * 2.0 * STEP;
            z.bite += STEP;
            // A zombie in reach bites now and then, and that is what drives intensity up.
            if z.bite >= 0.8 {
                z.bite = 0.0;
                w.flash = 0.14;
            }
        }
    }
    // Survivors shoot the nearest zombie in range; each shot is about a coin flip.
    for s in 4 {
        w.aim[s] -= STEP;
        if w.aim[s] > 0.0 { continue; }
        var best = -1;
        var best_x = 1000.0;
        for z, i in w.zs {
            if z.alive && z.x < GROUP_X + RANGE && z.x < best_x { best = i; best_x = z.x; }
        }
        if best >= 0 {
            w.aim[s] = 0.8 + rnd() * 0.3;
            w.tracer[s] = 0.08;
            w.target_x[s] = w.zs[best].x;
            w.target_y[s] = w.zs[best].y;
            if rnd() < 0.45 {
                w.splats[w.splat_head] = Splat { x: w.zs[best].x, y: w.zs[best].y, age: 0.0 };
                w.splat_head = (w.splat_head + 1) % 16;
                w.zs[best].alive = false;
            }
        } else {
            w.aim[s] = 0.1;
        }
    }
    for s in 4 { w.tracer[s] = max(0.0, w.tracer[s] - STEP); }
    w.flash = max(0.0, w.flash - STEP);
    for &sp in w.splats {
        if sp.age < 8.0 {
            sp.age += STEP;
            sp.x -= SPEED * STEP;
        }
    }

    // Intensity chases the threat: enemies close to the group. It climbs fast and falls slowly.
    var threat = 0.0;
    for z in w.zs {
        if z.alive { threat += clamp(1.0 - (z.x - GROUP_X) / 60.0, 0.0, 1.0); }
    }
    threat = min(1.0, threat / 2.5);
    if threat > w.intensity {
        w.intensity = min(1.0, w.intensity + 1.2 * STEP * (threat - w.intensity + 0.1));
    } else {
        w.intensity = max(0.0, w.intensity - 0.25 * STEP);
    }
    let slot = (t * 10.0) as i64;
    if slot < 400 {
        history[slot] = w.intensity;
        phases[slot] = (if w.director { w.phase } else { CONSTANT }) as u8;
    }
}

fn survivor_pos(s: i64) -> f64, f64 {
    let dx = [1.0, -7.5, 4.0, -5.0];
    let dy = [-10.0, -2.5, 4.5, 11.0];
    return GROUP_X + dx[s], GROUP_Y + dy[s];
}

fn survivor_aim_angle(s: i64, t: f64) -> f64 {
    let sx, sy = survivor_pos(s);
    if w.tracer[s] > 0.0 {
        return atan2(w.target_y[s] - sy, max(6.0, w.target_x[s] - sx));
    }
    let base = [-0.14, -0.04, 0.06, 0.15];
    let sweep = sin(t * (1.35 + (s as f64) * 0.27) + (s as f64) * 1.9) * 0.11;
    return base[s] + sweep;
}

// Mirror adjacent blocks so the wet street scrolls without a seam.
fn draw_street(t: f64) {
    rect(0,0,W,H,"#070b16");
    for i in 3 {
        draw_frame("bg/neon-row.webp",0,0,1,1,i*160-(SPEED*t)%320,8,160,50,i == 1);
    }
    for sp in w.splats {
        if sp.age >= 1.8 { continue; }
        opacity(1-sp.age/1.8);
        ell(sp.x,sp.y+4,4,1.1,"#a22348");
        if sp.age < 0.26 {
            draw_frame("motion/impact.webp",floor(sp.age*8/0.26),0,8,1,sp.x-8,sp.y-8,16,16);
        }
    }
    opacity(1);
}

fn draw_flashlights(t: f64) {
    additive(true);
    for s in 4 {
        let x,y = survivor_pos(s);
        let a = survivor_aim_angle(s,t);
        let u = x+6*cos(a);
        let v = y+6*sin(a);
        tri(u,v,u+54*cos(a-0.18),v+54*sin(a-0.18),u+54*cos(a+0.18),v+54*sin(a+0.18),"rgba(255,235,183,0.12)");
        radial_glow(u,v,8,"rgba(255,233,174,0.44)","rgba(255,205,127,0)");
    }
    additive(false);
}

// Each foot swings through with a bent knee and plants on the asphalt.
fn legs(phase: f64, pants: const u8[:], speed: f64) {
    ell(0,5,4.4,1.05,"rgba(0,2,12,0.74)");
    for i in 2 {
        let s = 2*i-1;
        let x = s*speed*sin(phase);
        let y = 4.8-max(0,s*cos(phase))*1.6;
        let knee = 0.52*x+5-y;
        line_w(0,0.6,knee,2.6,pants,1.72);
        line_w(knee,2.6,x,y,"#192039",1.56);
        rect(x-0.74,y-0.45,2.3,1,"#080e20");
    }
}

fn draw_infected(z: Zed, t: f64) {
    let coat = ["#734167","#41706c","#9f4b39"];
    let skin = ["#a6d99d","#a9d8bd","#d4ba91"];
    let k = z.kind;
    let phase = t*(z.speed-SPEED)*0.82+z.y;
    let lunge = clamp((z.bite-0.54)*4,0,1);
    save();
    translate(z.x-3*lunge,z.y);
    scale(-1,1);
    legs(phase,coat[k],2.65);
    translate(0,0.6*abs(sin(phase)));
    let bend = k*0.36+lunge;
    line_w(0,1,1+bend,-2.3,coat[k],3.54);
    rect(0.5+bend,-5.1,3.54,3.66,"#1b2434");
    rect(1+bend,-4.8,2.8,2.58,skin[k]);
    rect(2.24+bend,-3.95,1.9,0.98,"#ff242c");
    rect(3.2+bend,-3.88,0.77,0.52,"#fff4be");
    for i in 2 {
        let x = 3+0.72*sin(phase+i*PI)+bend;
        let y = -1+cos(phase+i*PI)+i;
        line_w(0,-1.7,x,y,coat[k],1.45);
        line_w(x,y,x+1.9,y-0.6-lunge,skin[k],1.05);
    }
    restore();
}

fn draw_survivor(s: i64, t: f64) {
    let x,y = survivor_pos(s);
    let a = survivor_aim_angle(s,t);
    let phase = t*5.2+s*1.6;
    let kick = w.tracer[s]/0.08;
    let c = SURV_ACCENT[s];
    save();
    translate(x,y);
    legs(phase,"#48608b",1.72);
    translate(-kick,0.38*abs(sin(phase)));
    rect(-3.1,-2.3,2.5,4.4,"#15182a");
    rect(-2,-2.6,4.2,4.4,SURV_COAT[s]);
    rect(-2,-3.1,4.1,1.2,c);
    rect(-2.2,-6.4,4.8,3.9,"#141527");
    rect(-2.2,-6.6,4.8,1.9,c);
    rect(0.3,-4.3,2.38,1.1,"#fff1c5");
    rect(-2.7,-5.7,1.16,2.1,c);
    rotate(a);
    rect(0,-0.98,7.5,1.48,"#0b1120");
    rect(1,-1.22,5.1,0.54,"#a1bbcc");
    rect(2.9,0,1.1,1.72,"#13203e");
    line_w(-1.6,-1.55,0,0.58,c,1.58);
    line_w(0,0.58,3.6,-0.22,"#c6a081",1.26);
    rect(6.6,-0.84,0.84,1.5,"#ffffae");
    restore();
    if kick > 0 {
        let u = x+7*cos(a)-kick;
        let v = y+7*sin(a);
        line_w(u,v,w.target_x[s],w.target_y[s],"#ffda87",0.7);
        draw_frame("motion/impact.webp",floor((1-kick)*8),0,8,1,u-6,v-6,12,12);
    }
}

// ---- Drifting atmospheric rain streaks ----

fn draw_rain(t: f64) {
    for i in 38 {
        let seed_x = ((i as f64) * 37.7 + 11.0) % 168.0;
        let speed = 36.0 + ((i % 4) as f64) * 9.0;
        let phase = (t * speed + (i as f64) * 19.3) % 48.0;
        let ry = 10.5 + phase;
        let rx = ((seed_x - phase * 0.42) % 166.0 + 166.0) % 166.0 - 3.0;
        if ry < BOTTOM + 4.0 {
            let bright = rx > GROUP_X && rx < GROUP_X + 62.0;
            opacity(if bright { 0.30 } else { 0.14 });
            line_w(rx, ry, rx - 1.5, ry + 3.6, if bright { "#e6f0ff" } else { "#9cb8d9" }, 0.45);
        }
    }
    opacity(1.0);
}

// Intensity history

fn draw_hud_and_graph(t: f64) {
    let phase = if w.director { w.phase } else { CONSTANT };

    // Top tactical dark bar.
    grad_rect(0.0, 0.0, 160.0, 10.5, "#0c1018", "#070a10");
    line_w(0.0, 10.5, 160.0, 10.5, "#263145", 0.6);

    // Left mode pill: AI DIRECTOR vs CONSTANT SPAWNS.
    let mode_c = if w.director { "#ffd166" } else { "#8f9db8" };
    round_rect(3.5, 1.8, if w.director { 45.0 } else { 58.0 }, 7.0, 1.8, "rgba(18,24,36,0.92)");
    ell(7.2, 5.3, 1.3, 1.3, mode_c);
    label(if w.director { "AI DIRECTOR" } else { "CONSTANT SPAWNS" }, 10.5, 3.5, mode_c, 3.8);

    // Right live director mood pill.
    round_rect(108.0, 1.8, 48.5, 7.0, 1.8, "rgba(18,24,36,0.92)");
    let pulse = 0.65 + 0.35 * sin(t * 7.0);
    additive(true);
    opacity(0.45 * pulse);
    radial_glow(112.5, 5.3, 3.6, TINT[phase], "#00000000");
    additive(false);
    opacity(1.0);
    ell(112.5, 5.3, 1.35, 1.35, TINT[phase]);
    label(NAMES[phase], 116.2, 3.5, TINT[phase], 3.8);

    // ---- Tactical Intensity Monitor Console (bottom half) ----
    let gx = 5.0;
    let gw = 150.0;
    let gy = 60.5;
    let gh = 29.0;

    // Console bezel & recessed CRT screen.
    round_rect(gx - 2.0, gy - 2.2, gw + 4.0, gh + 10.2, 2.4, "#0b0f18");
    box(gx - 2.0, gy - 2.2, gw + 4.0, gh + 10.2, "#283347");
    grad_rect(gx, gy, gw, gh, "#0c121f", "#090d16");

    // Subtle horizontal telemetry grid lines (25%, 50%, 75%).
    for g in 3 {
        let ly = gy + gh * (0.25 * ((g + 1) as f64));
        line_w(gx, ly, gx + gw, ly, "rgba(120,145,185,0.14)", 0.4);
    }
    // Subtle vertical time markers every 10 seconds.
    for v in 3 {
        let vx = gx + gw * (0.25 * ((v + 1) as f64));
        line_w(vx, gy, vx, gy + gh, "rgba(120,145,185,0.12)", 0.4);
    }

    // Mood-colored backdrop bands & shaded area under the intensity curve.
    let now = (t * 10.0) as i64;
    let dx = gw / 400.0;
    for i in 400 {
        if i > now { break; }
        let x = gx + (i as f64) * dx;
        let p = phases[i] as i64;
        rect(x, gy, dx + 0.35, gh, FILL_TINT[p]);
        let h = history[i] * gh;
        if h > 0.2 {
            rect(x, gy + gh - h, dx + 0.35, h, AREA_TINT[p]);
        }
    }

    // Dashed PEAK threshold line (ends Build-Up).
    let peak_y = gy + gh * (1.0 - PEAK_AT);
    line_w(gx, peak_y, gx + gw, peak_y, "rgba(255,184,96,0.72)", 0.65, 2.4, 2.0);
    label("PEAK", gx + gw - 1.5, peak_y - 4.0, "rgba(255,196,120,0.8)", 3.1, 2.0);

    // Smooth glowing intensity polyline connecting samples.
    var prev_x = gx;
    var prev_y = gy + gh - history[0] * gh;
    for i in 1..400 {
        if i > now { break; }
        let x = gx + (i as f64) * dx;
        let y = gy + gh - history[i] * gh;
        line_w(prev_x, prev_y, x, y, "rgba(255,244,210,0.28)", 2.0);
        line_w(prev_x, prev_y, x, y, "#f7f9ff", 0.95);
        prev_x = x;
        prev_y = y;
    }

    // Pulsing live telemetry cursor at the current sample.
    if now >= 0 && now < 400 {
        let cur_x = gx + (now as f64) * dx;
        let cur_y = gy + gh - history[now] * gh;
        line_w(cur_x, gy, cur_x, gy + gh, "rgba(255,255,255,0.25)", 0.5);
        additive(true);
        radial_glow(cur_x, cur_y, 4.5, TINT[phase], "#00000000");
        additive(false);
        ell(cur_x, cur_y, 1.5, 1.5, WHITE);
        ell(cur_x, cur_y, 0.85, 0.85, TINT[phase]);
    }

    // Clean baseline & graph frame.
    line_w(gx, gy + gh, gx + gw, gy + gh, "#4c5c7a", 0.7);
    box(gx, gy, gw, gh, "#2d3a52");

    // Bottom legend strip inside console footer.
    label("INTENSITY", gx + 0.5, 92.2, "#9aa9c4", 3.6);
    label_number(round(w.intensity * 100.0), 0, gx + 31.0, 92.2, WHITE, 3.6, 2.0);
    label("%", gx + 31.5, 92.2, "#9aa9c4", 3.6);

    // Compact mood phase legend pills (active mood highlighted).
    let leg_x = [53.0, 81.5, 102.5, 123.5];
    let leg_lbl = ["BUILD", "PEAK", "FADE", "RELAX"];
    for k in 4 {
        let active = w.director && w.phase == k;
        let lx = leg_x[k];
        ell(lx, 94.0, if active { 1.35 } else { 0.95 }, if active { 1.35 } else { 0.95 }, TINT[k]);
        label(leg_lbl[k], lx + 2.6, 92.2, if active { TINT[k] } else { "#5e6c85" }, 3.4);
    }
}

export "ai-director" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let director = toggle("director");
    if director != w.director { clock.started = false; }  // replay from the start with the new mode
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World { director: director, .. };
        for i in 400 { history[i] = 0.0; phases[i] = 0; }
    }
    for i in steps {
        tick(Input {});
        world_step();
    }
    let t = sim_time();

    draw_street(t);
    draw_flashlights(t);

    // Back rows first, so the closest figures occlude the others.
    for row in 8 {
        for z in w.zs {
            if z.alive && floor((z.y-TOP)/5) == row { draw_infected(z,t); }
        }
    }
    for s in 4 {
        draw_survivor(s, t);
    }

    // Crimson bite flash vignette around the survivors when bitten.
    if w.flash > 0.0 {
        let a = clamp(w.flash / 0.14, 0.0, 1.0);
        additive(true);
        opacity(a * 0.65);
        radial_glow(GROUP_X, GROUP_Y, 24.0, "rgba(255,58,76,0.7)", "rgba(255,30,50,0.0)");
        additive(false);
        opacity(a * 0.25);
        box(1.0, TOP, 158.0, BOTTOM - TOP, "#ff4757");
        opacity(1.0);
    }

    draw_rain(t);
    draw_hud_and_graph(t);
}
