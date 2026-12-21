namespace lock_before_key_lesson;
import stage;
import std;
import math;


let SPEED = 26.0;      // units per second
let HOLD = 3.0;        // seconds to rest before the loop restarts
let STEP = 3.0;        // units per counted step
let N = 18;            // waypoints per route
let GATE_X = 68.0;
let GATE_Y = 22.0;
let KEY_ON = [32.0, 38.0];      // alcove beside the gate hall, seen through a window
let KEY_OFF = [136.0, 76.0];    // first room on the way, before the gate is ever seen
var window_open = true;

// Every room and corridor, as x, y, w, h.
let FLOORS = [
    [6.0, 70.0, 24.0, 24.0],     // start
    [30.0, 78.0, 22.0, 8.0],
    [52.0, 62.0, 32.0, 32.0],    // hub
    [36.0, 50.0, 8.0, 30.0],
    [10.0, 30.0, 38.0, 22.0],    // key alcove
    [64.0, 50.0, 8.0, 14.0],
    [54.0, 28.0, 28.0, 24.0],    // gate hall
    [58.0, 22.0, 20.0, 8.0],
    [50.0, 4.0, 36.0, 20.0],     // treasure room
    [84.0, 78.0, 16.0, 8.0],
    [100.0, 62.0, 48.0, 32.0],   // east room
    [120.0, 44.0, 8.0, 18.0],
    [100.0, 8.0, 48.0, 36.0],    // north-east room
];

// A route is a list of stops: x, y, seconds to pause, what happens there.
// 1 sees the gate, 2 finds the key knowing the gate, 3 finds the key blind,
// 4 shrugs, 5 opens the gate, 6 reaches the treasure.
let ON_ROUTE = [
    [18.0, 82.0, 0.4, 0.0], [68.0, 82.0, 0.0, 0.0], [68.0, 40.0, 1.9, 1.0], [68.0, 82.0, 0.0, 0.0],
    [40.0, 82.0, 0.0, 0.0], [40.0, 44.0, 0.0, 0.0], [32.0, 38.0, 1.9, 2.0], [40.0, 44.0, 0.0, 0.0],
    [40.0, 82.0, 0.0, 0.0], [68.0, 82.0, 0.0, 0.0], [68.0, 40.0, 0.8, 5.0], [68.0, 12.0, 1.6, 6.0],
    [68.0, 12.0, 0.0, 0.0], [68.0, 12.0, 0.0, 0.0], [68.0, 12.0, 0.0, 0.0], [68.0, 12.0, 0.0, 0.0],
    [68.0, 12.0, 0.0, 0.0], [68.0, 12.0, 0.0, 0.0],
];
let OFF_ROUTE = [
    [18.0, 82.0, 0.4, 0.0], [68.0, 82.0, 0.0, 0.0], [124.0, 82.0, 0.0, 0.0], [136.0, 76.0, 1.5, 3.0],
    [124.0, 70.0, 0.0, 0.0], [124.0, 26.0, 1.3, 4.0], [124.0, 82.0, 0.0, 0.0], [68.0, 82.0, 0.0, 0.0],
    [40.0, 82.0, 0.0, 0.0], [40.0, 44.0, 0.0, 0.0], [32.0, 38.0, 1.3, 4.0], [40.0, 44.0, 0.0, 0.0],
    [40.0, 82.0, 0.0, 0.0], [68.0, 82.0, 0.0, 0.0], [68.0, 40.0, 1.3, 4.0], [68.0, 40.0, 0.8, 5.0],
    [68.0, 12.0, 1.6, 6.0], [68.0, 12.0, 0.0, 0.0],
];

// 3 by 5 pixel letters packed into 15 bits, row by row.
let DIGITS = [0x7B6F, 0x2C97, 0x73E7, 0x73CF, 0x5BC9, 0x79CF, 0x79EF, 0x7249, 0x7BEF, 0x7BCF];
let LETTER_O = 0x7B6F;
let LETTER_N = 0x7B6D;
let LETTER_F = 0x79E4;
let MARK_Q = 0x72C2;
let MARK_BANG = 0x2482;

fn glyph(mask: i64, x: f64, y: f64, color: const u8[:]) {
    for r in 5 {
        for c in 3 {
            if ((mask >> (14 - (r * 3 + c))) & 1) == 1 {
                rect(x + c, y + r, 1, 1, color);
            }
        }
    }
}

fn number_text(n: i64, x: f64, y: f64, color: const u8[:]) {
    let count = if n >= 100 { 3 } else if n >= 10 { 2 } else { 1 };
    var v = n;
    for i in count {
        glyph(DIGITS[v % 10], x + 4.0 * (count - 1 - i), y, color);
        v = v / 10;
    }
}

fn wp(on: bool, i: i64) -> f64[4] {
    var p = if on { ON_ROUTE[i] } else { OFF_ROUTE[i] };
    // Without the window the walker has to stop and think before it remembers the gate.
    if on && i == 6 && !window_open {
        p = [p[0], p[1], 3.4, p[3]];
    }
    return p;
}

struct Ride { x: f64, y: f64, angle: f64, stop: i64, since: f64, dist: f64, reached: i64 }

// Where the walker is at time t, a pure function of t, so scrubbing can never break it.
// since is the time since it reached stop number reached.
fn ride(on: bool, t: f64) -> Ride {
    let first = wp(on, 0);
    var angle = 0.0;
    var depart = first[2];
    var prev_arrive = 0.0;
    var dist = 0.0;
    if t < depart {
        return Ride { x: first[0], y: first[1], angle: angle, stop: 0, since: t, dist: 0.0, reached: 0 };
    }
    for i in 1..N {
        let a = wp(on, i - 1);
        let b = wp(on, i);
        let len = hypot(b[0] - a[0], b[1] - a[1]);
        let arrive = depart + len / SPEED;
        if len > 0.0 {
            angle = atan2(b[1] - a[1], b[0] - a[0]);
        }
        if t < arrive {
            let f = (t - depart) / (arrive - depart);
            return Ride { x: mix_value(a[0], b[0], f), y: mix_value(a[1], b[1], f), angle: angle,
                          stop: -1, since: t - prev_arrive, dist: dist + len * f, reached: i - 1 };
        }
        dist = dist + len;
        if t < arrive + b[2] {
            return Ride { x: b[0], y: b[1], angle: angle, stop: i, since: t - arrive, dist: dist, reached: i };
        }
        depart = arrive + b[2];
        prev_arrive = arrive;
    }
    let last = wp(on, N - 1);
    return Ride { x: last[0], y: last[1], angle: angle, stop: N - 1, since: 99.0, dist: dist, reached: N - 1 };
}

// Total seconds and total steps of one run.
fn measure(on: bool) -> f64[2] {
    var seconds = wp(on, 0)[2];
    var length = 0.0;
    for i in 1..N {
        let a = wp(on, i - 1);
        let b = wp(on, i);
        let len = hypot(b[0] - a[0], b[1] - a[1]);
        length = length + len;
        seconds = seconds + len / SPEED + b[2];
    }
    return [seconds, length / STEP];
}

fn draw_key(x: f64, y: f64, scale_by: f64) {
    save();
    translate(x, y);
    scale(scale_by, scale_by);
    ell(-2.5, 0, 2.4, 2.4, GOLD);
    ell(-2.5, 0, 1.0, 1.0, "#232846");
    rect(-0.5, -0.6, 6.5, 1.2, GOLD);
    rect(3.5, 0.6, 1, 1.8, GOLD);
    rect(5.2, 0.6, 1, 1.3, GOLD);
    restore();
}

// Build an outline from the union of the rooms and corridors. An edge
// shared with another floor is a doorway and gets no masonry.
fn inside(x: f64, y: f64) -> bool {
    for f in FLOORS {
        if x>=f[0] && y>=f[1] && x<f[0]+f[2] && y<f[1]+f[3] { return true; }
    }
    return false;
}

let PITCH = 1.09;

fn crypt(t: f64) {
    // Stretch the floor downstage to keep it aligned with the route markers.
    let k=1/sin(PITCH);
    scene3(t,0,PITCH,1,"#13122b","#1a1534",80,50*k,0,100000);
    shape3(BLOCK,80,54,-8,210,160,6,"#18132b",GRAIN);
    for j in 145 {
        let x=scenic_seed(j)*163;
        let y=scenic_seed(j+357)*105;
        shape3(ROCK,x,y*k,-4,9,10,7,"#342443",GRAIN,j);
    }
    for f in FLOORS {
        let x=f[0];
        let y=f[1];
        let w=f[2];
        let h=f[3];
        let nx=floor(w/5+0.5) as i64;
        let ny=floor(h/5+0.5) as i64;
        for i in nx {
            for j in ny {
                let colour=if (i+j)%2==0 { "#635677" } else { "#6a5e79" };
                shape3(BLOCK,x+(i+0.5)*w/nx,(y+(j+0.5)*h/ny)*k,-1.7,w/nx-0.09,h*k/ny-0.09,3.4,colour,GRAIN);
            }
        }
        for side in 2 {
            let a=x-1+(w+2)*side;
            let b=y-1+(h+2)*side;
            for i in (w/2) as i64 {
                let u=x+1+i*2;
                if !inside(u,b) { shape3(BLOCK,u,b*k,0,1.93,2.1*k,6,"#92839f",GRAIN); }
            }
            for i in (h/2) as i64 {
                let v=y+1+i*2;
                if !inside(a,v) { shape3(BLOCK,a,v*k,0,2.1,1.93*k,6,"#92839f",GRAIN); }
            }
        }
    }
    // A window opens between the key and gate without creating a passage.
    shape3(BLOCK,51,37*k,1,6,14*k,5,"#5a4865");
    if window_open {
        shape3(BLOCK,51,37*k,4,5.8,14*k,1,"#234358");
        for j in 3 { shape3(BLOCK,51,(31+6*j)*k,4.7,6,0.65,0.6,"#6ee9ee",NEON); }
    }
    for p in [[11,32],[79,48],[145,10],[145,91]] {
        let x=p[0];
        let y=p[1]*k;
        shape3(HEX,x,y,2,4,4,4,"#543326");
        shape3(DRUM,x,y,4,4.3,4.3,1,"#e49944",METAL);
        shape3(GEM,x,y,6,2.8,2.8,4+sin(t*12+x),"#ff922f",NEON);
        light3(x,y,7,21+sin(t*8+x));
    }
    for p in [[14,74],[107,67],[136,14],[68,10]] {
        let x=p[0];
        let y=p[1]*k;
        shape3(BLOCK,x,y,2,9,6,4,"#aa4927",GRAIN);
        shape3(ROUND,x,y,4,9.3,6.1,2.4,"#de7c2d");
        for s in [-1,1] { shape3(BLOCK,x+s*3,y,3,1.1,6.3,4.8,"#402d31",METAL); }
        shape3(BLOCK,x,y+3,2.7,1.6,0.72,2,"#ffd450",NEON);
    }
    for j in 2 {
        let x=109+29*j;
        for i in 4 {
            shape3(DRUM,x+(i%2)*4.5,(35+(i/2)*4.5)*k,1.7,4.3,4.3,3.4,"#69392a",GRAIN);
            shape3(DRUM,x+(i%2)*4.5,(35+(i/2)*4.5)*k,3.5,3.6,3.6,0.5,"#ab623b");
        }
    }
}

fn gate(lit: bool, open: f64, t: f64) {
    let y=GATE_Y/sin(PITCH);
    let trim=if lit { "#fa4688" } else { "#9991ac" };
    for s in [-1,1] {
        let x=GATE_X+s*9;
        shape3(BLOCK,x,y,5,5,6,11,"#422751",GRAIN);
        for j in 3 { shape3(BLOCK,x,y,2+j*4,5.6,6.4,1,trim); }
        shape3(PEAK,x,y,13,7.5,7.5,5,trim);
        if lit {
            shape3(GEM,x,y,16+sin(t*4),3.4,3.4,4.2,"#ff4197",NEON);
        }
        let u=GATE_X+s*(3.25+open*6.6);
        shape3(BLOCK,u,y,4.4,6.4,3,9,"#471c37",GRAIN);
        for j in 3 { shape3(BLOCK,u+2*j-2,y+1.6,4.5,1.25,1,9,trim,METAL); }
        for j in 2 { shape3(BLOCK,u,y,1+j*7.5,6.5,4.4,1,trim); }
    }
}

fn thought(kind: f64, since: f64, x: f64, y: f64, shrug_first: bool) {
    let pop = clamp(since * 7, 0.0, 1.0);
    let s = 0.85 * pop * (1.0 + 0.25 * sin(pop * PI));
    save();
    let aside = x<46 && y<44;
    if aside { translate(x+9,y-7); } else { translate(x,y-13); }
    scale(s, s);
    if aside {
        ell(-6.5,4.4,1.1,1.1,WHITE);
        ell(-8.1,6.1,0.7,0.7,WHITE);
    } else {
        ell(-1,7,1.1,1.1,WHITE);
        ell(-1.5,9.4,0.7,0.7,WHITE);
    }
    ell(0, 0, 7.2, 5.0, WHITE);
    ell(-3.5, 1.5, 3.6, 3.2, WHITE);
    ell(3.5, 1.5, 3.6, 3.2, WHITE);
    var dots = kind == 4.0 || (shrug_first && kind == 2.0);
    if dots {
        for i in 3 {
            rect(-3.5 + 3.0 * i, 1, 1.4, 1.4, "#707590");
        }
    } else if kind == 1.0 || kind == 3.0 {
        glyph(MARK_Q, -1.5, -3, "#c01fa5");
    } else {
        glyph(MARK_BANG, -1.5, -3, "#e08a00");
    }
    restore();
}

export "lock-before-key" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let on = toggle("lock_first");
    window_open = toggle("window");
    let plan = measure(on);
    let t = time % (plan[0] + HOLD);
    let me = ride(on, t);

    // What has happened so far.
    var seen = false;
    var has_key = false;
    var key_stop = -1;
    var open_stop = -1;
    var done = false;
    for i in 0..me.reached + 1 {
        let k = wp(on, i)[3];
        if k == 1.0 { seen = true; }
        if k == 2.0 || k == 3.0 { has_key = true; key_stop = i; }
        if k == 5.0 { open_stop = i; }
        if k == 6.0 { done = true; }
    }
    var open = 0.0;
    if open_stop >= 0 {
        open = if me.reached > open_stop { 1.0 } else { clamp(me.since / 0.7, 0.0, 1.0) };
    }

    var face=me.angle;
    var kind=0.0;
    if me.stop>=0 {
        kind=wp(on,me.stop)[3];
        if kind==1 || kind==5 || kind==6 || (kind==4 && me.x==68) { face=-PI/2; }
    }
    crypt(t);
    gate(on,open,t);
    push3(me.x,me.y/sin(PITCH),0,face,0,0,0.69);
    scout3(me.dist*0.68,"#ef5223","#ff8838",false);
    shape3(ROUND,-3,0,6,3,6,6,"#57212a");
    shape3(BLOCK,-4.5,0,6,0.5,4,1,"#ffbe5e");
    pop3();
    finish3();
    if on && open<0.7 {
        let y=GATE_Y-1;
        ring_w(GATE_X,y-2.8,2.6,"#ffec86",1.3);
        round_rect(GATE_X-4,y-2,8,6,0.8,"#ffc33a");
        ell(GATE_X,y,1.1,1.1,"#39203a");
        rect(GATE_X-0.55,y,1.1,2.6,"#39203a");
    }

    // The key and, when the gate is a landmark, the line of sight to it.
    let key_at = if on { KEY_ON } else { KEY_OFF };
    if on && window_open && !has_key {
        let strong = me.stop == 6;
        opacity(if strong { 0.9 } else { 0.28 });
        line(key_at[0], key_at[1], GATE_X, GATE_Y + 2, MAG, 2, 2);
        opacity(1);
    }
    if !has_key {
        additive(true);
        opacity(0.5);
        glow(key_at[0], key_at[1], 8, 255, 218, 131);
        opacity(1);
        additive(false);
        draw_key(key_at[0], key_at[1] + sin(time * 3), 1.1);
    }

    // The path walked so far, so a wandering run looks like one.
    for i in 1..me.reached + 1 {
        let a = wp(on, i - 1);
        let b = wp(on, i);
        line(a[0], a[1], b[0], b[1], "rgba(255,218,131,0.83)", 2, 2);
    }
    let from = wp(on, me.reached);
    line(from[0], from[1], me.x, me.y, "rgba(255,218,131,0.83)", 2, 2);

    // The dotted memory marker pinned on the gate once it has been seen.
    if seen && open < 1.0 && on {
        opacity(0.6 + 0.4 * sin(time * 4));
        ring(GATE_X, GATE_Y + 2, 18, MAG, 2, 2);
        opacity(1);
        ell(88, 33, 4.2, 4.2, MAG);
        glyph(MARK_Q, 86.5, 30.5, WHITE);
    }
    if done {
        for i in 6 {
            let a = i * 1.05 + t * 2.0;
            let r = 5.0 + 2.0 * sin(t * 5 + i);
            ell(GATE_X + r * 1.6 * cos(a), 9 + r * sin(a), 0.9, 0.9, GOLD);
        }
        ell(GATE_X, 9, 2.4, 2.4, GOLD);
    }

    if me.stop >= 0 && kind > 0.0 && kind != 6.0 && me.since < wp(on, me.stop)[2] {
        thought(kind, me.since, me.x, me.y, on && !window_open && me.since < 1.5);
    }

    // The counter: the finished runs of both layouts, then this run so far.
    rect(1, 1, 46, 23, "rgba(8,10,20,0.88)");
    let on_steps = measure(true)[1];
    let off_steps = measure(false)[1];
    let biggest = max(on_steps, off_steps);
    glyph(LETTER_O, 3, 3, if on { WHITE } else { "#707590" });
    glyph(LETTER_N, 7, 3, if on { WHITE } else { "#707590" });
    rect(17, 4, 14.0 * on_steps / biggest, 3, if on { MAG } else { "#5a5f86" });
    number_text(on_steps as i64, 33, 3, if on { WHITE } else { "#707590" });
    glyph(LETTER_O, 3, 10, if on { "#707590" } else { WHITE });
    glyph(LETTER_F, 7, 10, if on { "#707590" } else { WHITE });
    glyph(LETTER_F, 11, 10, if on { "#707590" } else { WHITE });
    rect(17, 11, 14.0 * off_steps / biggest, 3, if on { "#5a5f86" } else { MAG });
    number_text(off_steps as i64, 33, 10, if on { "#707590" } else { WHITE });
    // Feet and the live step count of this run, then the key slot.
    ell(4, 19.5, 1.0, 1.5, GOLD);
    ell(7, 21, 1.0, 1.5, GOLD);
    number_text((me.dist / STEP) as i64, 11, 18, if done { GOLD } else { WHITE });
    dash_box(35, 17, 10, 6, "#5a5f86", 2);
    if has_key {
        let held = clamp((me.reached - key_stop) * 5.0 + me.since * 5.0, 0.0, 1.0);
        draw_key(41, 20, 0.7 * held);
    }
}
