namespace climb_stamina_lesson;
import stage;
import kit;
import std;
import math;

let WALK = 34.0;
let CLIMB = 12.0;        // climbing speed, units per second
let DRAIN = 24.0;        // stamina spent per second of climbing
let LEAP_COST = 18.0;    // a leap is a chunk, taken all at once
let LEAP_RISE = 11.0;    // and carries you this far up
let REFILL = 25.0;       // stamina regained per second on flat ground
let LOOP = 15.0;

// A cliff of three faces. FACE is where each wall stands, FLOOR is the height of each flat part:
// the ground, two ledges and the top.
let FACE = [58.0, 92.0, 124.0];
let FLOOR = [88.0, 66.0, 44.0, 24.0];

struct World {
    mode: i64 = 0,           // 0 on flat ground, 1 on a wall, 2 falling
    k: i64 = 0,              // which flat part (or which face) we are on
    x: f64 = 12, y: f64 = 88, vy: f64 = 0,
    stamina: f64 = 60, size: f64 = 60,
    tired: bool = false,     // after running out, the wheel has to fill before you can climb again
    leap_left: f64 = 0, leaps: i64 = 0, slips: i64 = 0, age: f64 = 0, moving: f64 = 0,
}
var w = World {};

// Where this flat part starts and ends along x.
fn flat_from(k: i64) -> f64 { if k == 0 { return 0.0; } return FACE[k - 1] + 3.0; }
fn flat_to(k: i64) -> f64 { if k == 3 { return 157.0; } return FACE[k] - 3.0; }

// The autopilot climbs, leaps once, runs dry on the first ledge because it will not stop to rest,
// then learns and rests to a full wheel before every climb.
fn replay(world: World) -> Input {
    if world.mode == 0 {
        let k = world.k;
        if k == 3 { return Input {}; }
        let patient = world.slips > 0 || k != 1;
        if patient && world.stamina < world.size - 0.5 { return Input {}; }
        if world.x < flat_to(k) - 0.5 { return Input { x: 1 }; }
        return Input { y: -1 };
    }
    if world.mode == 1 {
        let leap = world.k == 0 && world.leaps == 0 && world.y < 82;
        return Input { y: -1, jump: leap };
    }
    return Input {};
}

fn step(ctrl: Pad, limit: bool, size: f64) {
    w.age += STEP;
    w.moving = 0;
    // The size slider changes how big the wheel is; the same drain empties a small one sooner.
    if size != w.size {
        w.stamina = w.stamina * size / w.size;
        w.size = size;
    }
    if w.mode == 0 {
        // Flat ground: walk, and the wheel refills.
        let before = w.x;
        w.x = clamp(w.x + ctrl.x * WALK * STEP, flat_from(w.k), flat_to(w.k));
        w.moving = w.x - before;
        w.stamina = min(w.size, w.stamina + REFILL * STEP);
        if w.stamina >= w.size { w.tired = false; }
        let at_wall = w.k < 3 && w.x >= flat_to(w.k) - 0.5;
        if at_wall && ctrl.y < 0 && !w.tired {
            w.mode = 1;
        }
    } else if w.mode == 1 {
        // On a wall: any wall is climbable, but moving costs stamina.
        w.x = FACE[w.k] - 3.0;
        var rise = 0.0;
        if w.leap_left > 0 {
            rise = 55.0;
            w.leap_left -= STEP;
        } else if ctrl.y < 0 {
            rise = CLIMB;
        } else if ctrl.y > 0 {
            rise = -CLIMB;
        }
        if ctrl.jump_pressed && w.leap_left <= 0 && (w.stamina >= LEAP_COST || !limit) {
            w.leap_left = LEAP_RISE / 55.0;
            w.leaps += 1;
            if limit { w.stamina -= LEAP_COST; }
        }
        w.y -= rise * STEP;
        if rise > 0 {
            if limit { w.stamina -= DRAIN * STEP; }
        }
        // Out of stamina: let go and fall to the ledge below.
        if w.stamina <= 0 && limit {
            w.stamina = 0;
            w.tired = true;
            w.mode = 2;
            w.vy = 0;
            w.slips += 1;
        }
        // The top of the wall: pull up onto the flat part.
        if w.y <= FLOOR[w.k + 1] {
            w.y = FLOOR[w.k + 1];
            w.k += 1;
            w.x = flat_from(w.k) + 2;
            w.mode = 0;
        }
        if w.y >= FLOOR[w.k] && ctrl.y > 0 {
            w.y = FLOOR[w.k];
            w.mode = 0;
            w.x = flat_to(w.k);
        }
    } else {
        w.vy += 320.0 * STEP;
        w.y += w.vy * STEP;
        if w.y >= FLOOR[w.k] {
            w.y = FLOOR[w.k];
            w.vy = 0;
            w.mode = 0;
            w.x = flat_to(w.k);
        }
    }
}

let RUN = "expedition/trail-run.gif";
let REST = "expedition/rest.webp";
let ASCENT = "expedition/summit.gif";
let MASK = "expedition/summit-mask.svg";

// The GIF includes its own landscape. Sample its matching silhouette alongside it
// so the moving hands and boots can grip any of the three playable walls.
var sample: u8[112640] = [0;112640]; // first 88 rows of the 320-wide stage
var hero: u8[30976] = [0;30976];     // 88 x 88
var last_pose = -1.0;

fn ink(r: i64, g: i64, b: i64) -> i64 {
    if r > 78 && r > g*1.35 && r > b*1.3 {
        if g > 125 { return 0xffcf82; }
        if r > 183 { return 0xff6037; }
        if r > 122 { return 0xe63236; }
        return 0xa72341;
    }
    let light = (r + g + b) / 3;
    if light < 42 { return 0x17142e; }
    if light < 58 { return 0x282346; }
    if light < 80 { return 0x453766; }
    if light < 112 { return 0x6c6288; }
    return 0xe9aa91;
}

fn prepare_climber() {
    let climbing = w.mode != 0;
    var pose = 0.0;
    if climbing {
        // Eight 150 ms exposures at normal speed. Holding still pauses the GIF.
        pose = 9 + floor((FLOOR[w.k] - w.y)/(CLIMB*0.15))%8;
    } else if w.moving != 0 {
        pose = 1 + floor(w.x/(WALK*0.1))%4;
        if w.moving < 0 { pose += 4; }
    }
    if pose == last_pose { return; }
    let ascent = art_ready(ASCENT);
    let mask = art_ready(MASK);
    let run = art_ready(RUN);
    let rest = art_ready(REST);
    if !ascent || !mask || !run || !rest { return; }
    last_pose = pose;

    buffer_start(320, 200, 1);
    if climbing {
        let f = pose - 9;
        draw_frame(ASCENT, f, 0, 8, 1, 0, 0, 88, 88);
        draw_frame(MASK, f, 0, 8, 1, 88, 0, 88, 88);
    } else if pose > 0 {
        draw_frame(RUN, (pose - 1)%4, 0, 4, 1, 11, 0, 66, 88, w.moving < 0);
    } else {
        draw_image(REST, 3, 5, 78, 78);
    }
    buffer_end();
    read_buffer(sample[..]);
    for y in 88 {
        for x in 88 {
            let src = (y*320 + x)*4;
            let dst = (y*88 + x)*4;
            let a = if climbing { src + 88*4 + 3 } else { src + 3 };
            hero[dst + 3] = 0;
            var rgb = 0x17142e;
            if sample[a] >= 124 {
                rgb = ink(sample[src] as i64, sample[src+1] as i64, sample[src+2] as i64);
            } else if x == 0 || y == 0 || x == 87 || y == 87 ||
                      (sample[a-4] < 124 && sample[a+4] < 124 && sample[a-1280] < 124 && sample[a+1280] < 124) {
                continue;
            }
            hero[dst] = (rgb >> 16) as u8;
            hero[dst+1] = ((rgb >> 8) & 255) as u8;
            hero[dst+2] = (rgb & 255) as u8;
            hero[dst+3] = 255;
        }
    }
}

fn draw_climber(x: f64, y: f64) {
    save();
    translate(x, y);
    if w.mode == 0 { ell(0, 0, 17, 3, "#787597"); }
    if w.mode == 2 { translate(-7, 0); rotate(-0.2); }
    if w.mode == 1 && w.leap_left > 0 {
        for i in 8 {
            let t = (0.2-w.leap_left)*5;
            rect(round(7-i*t*4), round(t*54-i*4), 2, 3, "#fff6d8");
        }
    }
    translate(-44, -80);
    pixel_buffer(hero[..], 88, 88);
    if last_pose >= 9 {
        // Keep the runner's cap and wind-blown scarf in the climbing view.
        let top = [8, 8, 8, 7, 6, 4, 4, 5][(last_pose-9) as i64];
        translate(33, top);
        rect(1, 1, 10, 4, "#19162e");
        rect(0, 3, 9, 4, "#19162e");
        rect(2, 1, 8, 3, "#ed3543");
        rect(1, 3, 6, 3, "#ed3543");
        rect(0, 4, 4, 2, "#ff6844");
        rect(4, 3, 4, 2, "#ff6844");
        rect(8, 2, 3, 2, "#ff8254");
        rect(0, 0, 3, 3, "#ed3543");
        rect(0, 0, 2, 1, "#ff9861");
        rect(2, 10, 8, 2, "#ffb53b");
        rect(8, 11, 3, 2, "#ffe68b");
        let wind = round(sin(w.age*11)*2);
        quad(3,10, 2,13, -7,11+wind, -13,7+wind, "#ff9d26");
        line_w(3,10,-10,8+wind,"#ffdc62",1.5);
    }
    restore();
}

// Stretch the vertical axis so there's room for a full reach between ledges.
fn altitude(y: f64) -> f64 { return round(y*7); }

fn draw_route() {
    for k in 4 {
        let x = if k == 0 { -88.0 } else { FACE[k-1]*4 };
        let y = altitude(FLOOR[k]);
        let width = if k == 3 { 184.0 } else { FACE[k]*4 - x };
        // Continue the shadow down past the bottom edge of the scrolling view.
        rect(x, y+10, width, 520, "#191933");
        let tiles = if k == 0 { 2 } else { 1 };
        let span = width/tiles;
        for i in tiles {
            draw_image("expedition/basalt.svg", x+i*span, y-5, span, 208);
        }
        if k > 0 {
            for j in 7 {
                let v = y + 14 + 20*j;
                let reach = 6 + (j*7+k*3)%5;
                rect(x-4, v, reach, 6, "#1a1731");
                rect(x-5, v, reach, 4, "#ce6e55");
                rect(x-5, v, reach, 2, "#ffde8e");
            }
        }
    }
    let flag = altitude(FLOOR[3]);
    rect(586, flag-53, 3, 53, "#28203f");
    rect(586, flag-53, 1, 53, "#ffdd94");
    for i in 26 {
        let dy = round(2*sin(i*0.25-w.age*5));
        rect(589+i, flag-51+dy, 1, 17-floor(i*0.46), "#ef3442");
        rect(589+i, flag-51+dy, 1, 2, "#ff9561");
    }
}

fn wheel(x: f64, y: f64, limit: bool) {
    let fraction = w.stamina / w.size;
    let radius = round(12 + (w.size-45)*0.07);
    let color = if !limit { "#7eecff" } else if w.tired || fraction < 0.28 {
        "#ff4843"
    } else if fraction < 0.52 { "#ffbf37" } else { "#79fb94" };
    ell(x, y+2, radius+6, radius+6, "#17162e");
    ell(x, y, radius+6, radius+6, "#fff3cb");
    ell(x, y, radius+5, radius+5, "#17162e");
    ring_w(x, y, radius, "#453958", 6);
    if !limit || fraction > 0.005 {
        let end = if limit { fraction } else { 1.0 };
        arc_stroke(x, y, radius, -PI/2, -PI/2 + PI*2*end, color, 6);
    }
    if !limit {
        ring_w(x-3, y, 3.2, color, 2);
        ring_w(x+3, y, 3.2, color, 2);
    } else if !w.tired || (w.age*8) as i64 % 2 == 0 {
        tri(x+2, y-7, x-5, y+1, x+1, y+1, color);
        tri(x-2, y+7, x+5, y-1, x-1, y-1, color);
    }
}

export "climb-stamina" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let limit = toggle("limit");
    let size = number_control("size", 60);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; w.size = size; w.stamina = size; }
    for i in steps { step(tick(replay(w)), limit, size); }

    prepare_climber();
    var x = round(w.x*4);
    let y = altitude(w.y);
    if w.mode == 1 {
        // Pull the hips over the lip and meet the first footfall on the ledge.
        let remaining = y-altitude(FLOOR[w.k+1]);
        let mantle = clamp(1-remaining/66, 0, 1);
        x += 4 + round(28*mantle*mantle);
    }
    let left = clamp(x-128, -84, 344);
    let top = round((y-168)*0.875+57);
    buffer_start(320, 200, 1);
    draw_image("expedition/alpenglow.svg", -round((left+84)*0.145), -round((top-57)*0.08), 384, 232);
    save();
    translate(-left, -top);
    draw_route();
    draw_climber(x, y);
    restore();
    for i in 36 {
        let speed = 4 + i%5;
        let sx = floor((i*97+w.age*speed)%320);
        let sy = floor((i*61+w.age*speed*0.7-top*0.6+200)%200);
        rect(sx, sy, 1+i%2, 1, "#fff7daaa");
    }
    wheel(x-left-53, y-top-47, limit);
    buffer_end();
    save();
    smooth(false);
    buffer_draw(0, 0, W, H);
    restore();
}
