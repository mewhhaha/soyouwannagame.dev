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
    leap_left: f64 = 0, leaps: i64 = 0, slips: i64 = 0, age: f64 = 0,
    gait: f64 = 0, travel: f64 = 0, facing: f64 = 1, grip_weight: f64 = 0, land: f64 = 0,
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
    var moving = false;
    w.land = max(0.0, w.land - STEP*6);
    // The size slider changes how big the wheel is; the same drain empties a small one sooner.
    if size != w.size {
        w.stamina = w.stamina * size / w.size;
        w.size = size;
    }
    if w.mode == 0 {
        // Flat ground: walk, and the wheel refills.
        let before = w.x;
        w.x = clamp(w.x + ctrl.x * WALK * STEP, flat_from(w.k), flat_to(w.k));
        moving = before != w.x;
        if moving {
            w.facing = if w.x > before { 1.0 } else { -1.0 };
            w.travel += abs(w.x-before)*4;
        }
        w.stamina = min(w.size, w.stamina + REFILL * STEP);
        if w.stamina >= w.size { w.tired = false; }
        let at_wall = w.k < 3 && w.x >= flat_to(w.k) - 0.5;
        if at_wall && ctrl.y < 0 && !w.tired {
            w.mode = 1;
            w.facing = 1;
        }
    } else if w.mode == 1 {
        // On a wall: any wall is climbable, but moving costs stamina.
        w.x = FACE[w.k] - 3.0;
        var rise = 0.0;
        if w.leap_left > 0 {
            rise = 55.0;
            w.leap_left = max(0.0, w.leap_left-STEP);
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
            w.leap_left = 0;
            w.vy = 0;
            w.slips += 1;
        }
        // The top of the wall: pull up onto the flat part.
        if w.y <= FLOOR[w.k + 1] {
            w.y = FLOOR[w.k + 1];
            w.k += 1;
            w.x = flat_from(w.k) + 2;
            w.mode = 0;
            w.leap_left = 0;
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
            w.land = 1;
            w.mode = 0;
            w.x = flat_to(w.k);
        }
    }
    w.gait = approach(w.gait, if moving { 1.0 } else { 0.0 }, STEP*9);
    if w.mode == 1 {
        let weight = if ctrl.y > 0 { clamp((FLOOR[w.k]-w.y)/1.5, 0, 1) } else { 1.0 };
        w.grip_weight = approach(w.grip_weight, weight, STEP*7);
    }
    if w.mode == 0 { w.grip_weight = 0; }
}

let ASCENT = "expedition/summit.gif";
let MASK = "expedition/summit-mask.svg";
let OUTLINE = "#17142e";

// Register the GIF at the belt. Carry the very same pack and jacket across
// the ledge. Limbs are drawn separately so gloves and boots can grip world points.
var sample: u8[51200] = [0;51200]; // first 40 rows of the 320-wide buffer
var body: u8[4608] = [0;4608]; // 32 x 36
var last_frame = -1;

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

fn prepare_body() {
    var frame = 0;
    if w.mode == 1 {
        frame = (floor((FLOOR[w.k]-w.y)/(CLIMB*0.15)) as i64)%8;
    }
    if frame == last_frame { return; }
    let ready = art_ready(ASCENT);
    if !art_ready(MASK) || !ready { return; }
    last_frame = frame;
    let belt = [37, 37, 37, 35, 34, 32, 32, 33][frame];
    buffer_start(320, 200, 1);
    draw_frame(ASCENT, frame, 0, 8, 1, 0, 0, 88, 88);
    draw_frame(MASK, frame, 0, 8, 1, 88, 0, 88, 88);
    buffer_end();
    read_buffer(sample[..]);
    for y in 12..36 {
        for x in 32 {
            let src = ((belt-33+y)*320 + x+18)*4;
            let dst = (y*32+x)*4;
            body[dst+3] = 0;
            if sample[src + 88*4 + 3] < 124 || x > 24 { continue; }
            let rgb = ink(sample[src] as i64, sample[src+1] as i64, sample[src+2] as i64);
            body[dst] = (rgb >> 16) as u8;
            body[dst+1] = ((rgb >> 8) & 255) as u8;
            body[dst+2] = (rgb & 255) as u8;
            body[dst+3] = 255;
        }
    }
}

fn ease(t: f64) -> f64 { ease_in_out(clamp(t, 0, 1)) }

// Bend a pair of equal-length bones towards a planted hand or foot.
// Knees bend forward, elbows back. The nearer limb catches the sunlight.
fn limb(x: f64, y: f64, tx: f64, ty: f64, arm: bool, near: bool) {
    let dx = tx-x;
    let dy = ty-y;
    let d2 = max(1.0, dx*dx+dy*dy);
    let len = if arm { 14.0 } else { 16.0 };
    let bend = sqrt(max(0.0, len*len/d2 - 0.25));
    let offset = if arm { bend } else { -bend };
    let joint_x = round((x+tx)*0.5 - dy*offset);
    let joint_y = round((y+ty)*0.5 + dx*offset);
    let shade = if arm { "#a42643" } else { "#2b264a" };
    let lit = if arm { "#f34436" } else { "#51456b" };
    let trim = if arm { "#ff9660" } else { "#85729a" };
    let width = if arm { 8.0 } else { 10.0 };
    line_w(x, y, joint_x, joint_y, OUTLINE, width+2);
    line_w(joint_x, joint_y, tx, ty, OUTLINE, width);
    line_w(x, y, joint_x, joint_y, shade, width);
    line_w(joint_x, joint_y, tx, ty, shade, width-2);
    if near {
        line_w(x, y-1, joint_x, joint_y-1, lit, width-3);
        line_w(joint_x, joint_y-1, tx, ty-1, lit, width-4);
        line_w(x, y-3, joint_x, joint_y-3, trim, 1);
    }
    if arm {
        ell(tx, ty, 4, 4, OUTLINE);
        rect(tx-2, ty-3, 5, 3, "#655471");
        rect(tx-1, ty-3, 3, 1, "#faba67");
    } else {
        rect(tx-5, ty-6, 9, 9, OUTLINE);
        rect(tx-4, ty-5, 7, 3, "#8d4a47");
        rect(tx-3, ty-5, 5, 1, "#f7a963");
        rect(tx-4, ty-1, 13, 5, OUTLINE);
        rect(tx-3, ty-3, 6, 4, "#77434b");
        rect(tx+1, ty, 6, 2, "#c56846");
        rect(tx-3, ty+2, 11, 1, "#ffc878");
        rect(tx+1, ty-2, 3, 1, "#ffc878");
    }
}

// The moving limb skips a hold. Its partner stays planted until the next transfer.
fn grip(height: f64, spacing: f64, side: f64) -> f64, f64 {
    let phase = (height/spacing + side)%2;
    let swing = ease(phase);
    let reach = (2*swing-phase)*spacing;
    return reach, 4*swing*(1-swing);
}

fn draw_side(near: bool, hip: f64, gait: f64, height: f64, remaining: f64, wall: f64, climb: f64, fall: f64) {
    let side = if near { 0.0 } else { 1.0 };
    let sign = 1-2*side;
    let phase = (w.travel/64 + 0.5*side)%1;
    // The supporting boot moves back exactly as far as the hips move forward.
    let swing = clamp((phase-0.4)/0.6, 0, 1);
    let stride = 12.8-64*phase + 64*swing*swing*(3-2*swing);
    var fx = mix_value(sign*6, stride, gait);
    var fy = -4 - 12*gait*sin(PI*swing);
    let beat = sin(phase*2*PI - 1.25);
    var hx = mix_value(6-sign*5, 9+15*beat, gait);
    var hy = hip + 6 - gait*(7+9*beat*beat+3*beat);
    if climb > 0 {
        let spacing = (height+remaining)/8;
        let boot, lift = grip(height, spacing, side);
        let glove, stretch = grip(height+spacing*0.5, spacing, 1-side);
        // Step over the edge with one boot while the other still bears weight.
        let plant = if near { ease((39-remaining)/21) } else { ease((20-remaining)/16) };
        let release = ease((37-remaining+sign*5)/21);
        let target = wall + mix_value(-10-lift*10, 20+sign*6, plant);
        fx = mix_value(fx, target, climb);
        let toe = min(remaining, boot + lift*4);
        let clearance = if near { 4.0 } else { 12.0 };
        fy -= climb*(mix_value(toe, remaining, plant)+4*clearance*plant*(1-plant));
        hx = mix_value(hx, max(7.0, wall-3-stretch*6), climb*(1-release));
        hy = mix_value(hy, -min(remaining, 2.5*spacing+glove)-2, climb*(1-release));
        if w.leap_left > 0 {
            // Reach once through the leap, then catch the wall with the leading hand.
            let flight = sin(PI*w.leap_left*55/LEAP_RISE)*ease(remaining/24);
            fx = mix_value(fx, 1+sign*10, flight);
            fy = mix_value(fy, -11-sign*9, flight);
            hx = mix_value(hx, 12-sign*5, flight);
            hy = mix_value(hy, hip-22-sign*22, flight);
        }
    }
    fx = mix_value(fx, -2+sign*10, fall);
    fy -= fall*(7+sign*4);
    hx = mix_value(hx, sign*21, fall);
    hy = mix_value(hy, hip-27+sign*8, fall);
    limb(sign*2, hip, round(fx), round(fy), false, near);
    limb(round(1-sign*2+4*gait), hip-19, round(hx), round(hy), true, near);
}

fn draw_climber(x: f64, y: f64) {
    let gait = w.gait;
    let fall = if w.mode == 2 { ease(w.vy/34) } else { 0.0 };
    var height = 0.0;
    var remaining = 0.0;
    var wall = 0.0;
    if w.mode != 0 {
        height = (FLOOR[w.k]-w.y)*7;
        remaining = (w.y-FLOOR[w.k+1])*7;
        wall = FACE[w.k]*4-x;
    }
    let climb = w.grip_weight*(1-fall);
    let bob = gait*(2*cos(w.travel*4*PI/64-2.4) + 1);
    let mantle = climb*sin(PI*clamp(remaining/49, 0, 1));
    let pull = 1.4*climb*sin(height*PI/10);
    let breathing = sin(w.age*4)*0.6*(1-gait)*(1-climb);
    let hip = round(-34 + bob + 3*climb*ease(remaining/15) + pull + 7*w.land + breathing);
    save();
    translate(x, y);
    if w.mode == 0 { ell(0, 0, 15, 2, "#787597"); }
    scale(w.facing, 1);
    draw_side(false, hip, gait, height, remaining, wall, climb, fall);
    save();
    translate(0, hip);
    let lean = 0.14*gait + 0.23*w.land - 0.17*fall + 0.32*mantle;
    rotate(lean);
    smooth(false);
    scale(1.17, 1.15);
    translate(-18, -33);
    pixel_buffer(body[..], 32, 36);
    restore();
    draw_side(true, hip, gait, height, remaining, wall, climb, fall);
    // The scarf streams behind the runner and lifts during a slip.
    translate(round(29*lean), hip-39+round(15*lean*lean));
    let wind = round(sin(w.age*11)*2 - fall*9 + w.leap_left*18);
    let tail = -15-10*gait;
    quad(0,20, -3,24, tail+3,23+wind, tail-4,18+wind, "#f19721");
    line_w(0,20,tail,19+wind,"#ffde65",2);
    draw_image("expedition/cap.svg", -10, 0, 24, 24);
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
            for j in 1..8 {
                let v = y + round((altitude(FLOOR[k-1])-y)*j/8);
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

    prepare_body();
    var x = round(w.x*4);
    let y = altitude(w.y);
    if w.mode != 0 {
        let remaining = y-altitude(FLOOR[w.k+1]);
        let mantle = ease(1-remaining/43);
        x = round(mix_value(x, FACE[w.k]*4-22+42*mantle, w.grip_weight));
        if w.mode == 2 {
            let falling = ease(w.vy/34);
            let above = altitude(FLOOR[w.k])-y;
            x = round(mix_value(x, w.x*4-18*ease(above/40), falling));
        }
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
