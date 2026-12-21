namespace conveyor_belts_lesson;
import stage;
import std;
import math;

// Moving every item on every belt, every tick, is a lot of work for a belt that mostly just slides.
// Another way: keep for each item only the gap to the item in front of it. While a lane is moving
// freely nothing about the gaps changes, so only the first item that can still move needs touching.
// The counter shows how many items each method reads or writes per tick.

let LANES = 5;
let CAP = 16;                 // most items a lane can hold
let LOOP = 30.0;
let V = 0.34;                 // distance a free item moves in one tick
let MIN = 5.2;                // closest two items can sit, centre to centre
let EPS = 0.000001;

// Each lane is a path of three points. Lanes: 0 and 1 feed lane 2 (a merge), lane 2 feeds
// lanes 3 and 4 (a splitter).
let LX = [8.0, 44.0, 44.0,   8.0, 44.0, 44.0,   44.0, 84.0, 84.0,   88.0, 88.0, 126.0,   88.0, 88.0, 126.0];
let LY = [22.0, 22.0, 45.0,  78.0, 78.0, 55.0,  50.0, 50.0, 50.0,   46.0, 30.0, 30.0,    54.0, 70.0, 70.0];

var len: f64[5] = [0.0; 5];
// Items in a lane are numbered from the front. val is the position along the lane when every
// item is moved, or the gap to the item in front when gaps are tracked.
var val: f64[80] = [0.0; 80];
var kind: i64[80] = [0; 80];
var hot: u8[80] = [0; 80];      // touched this tick, for drawing
var head: i64[5] = [0; 5];
var count: i64[5] = [0; 5];
var tail: f64[5] = [0.0; 5];    // gap tracking: room between the last item and the start of the lane
var lead: i64[5] = [0; 5];      // gap tracking: first item that can still move

var ticks = 0;
var last_time = -1.0;
var gap_mode = true;
var touched = 0;
var shown = 0;
var merge_turn = 0;
var split_turn = 0;
var made: i64[2] = [0; 2];
var taken: i64[2] = [0; 2];

fn seg_len(l: i64, i: i64) -> f64 {
    return hypot(LX[l * 3 + i + 1] - LX[l * 3 + i], LY[l * 3 + i + 1] - LY[l * 3 + i]);
}

fn slot(l: i64, k: i64) -> i64 { l * CAP + (head[l] + k) % CAP }

// ---- the lanes ----

fn reset_lane(l: i64) {
    head[l] = 0;
    count[l] = 0;
    tail[l] = len[l];
    lead[l] = 0;
}

fn restart() {
    for l in LANES { len[l] = seg_len(l, 0) + seg_len(l, 1); reset_lane(l); }
    ticks = 0;
    merge_turn = 0;
    split_turn = 0;
    for i in 2 { made[i] = -1000; taken[i] = -1000; }
}

fn has_room(l: i64) -> bool {
    if count[l] == 0 { return true; }
    if gap_mode { return tail[l] >= MIN - EPS; }
    return val[slot(l, count[l] - 1)] >= MIN - EPS;
}

fn front_ready(l: i64) -> bool {
    if count[l] == 0 { return false; }
    let f = val[slot(l, 0)];
    if gap_mode { return f <= EPS; }
    return f >= len[l] - EPS;
}

fn push_item(l: i64, which: i64) {
    let i = slot(l, count[l]);
    kind[i] = which;
    if gap_mode {
        val[i] = tail[l];       // the gap to whatever is in front, or to the end of an empty lane
        tail[l] = 0.0;
        if count[l] == 0 { lead[l] = 0; }
    } else {
        val[i] = 0.0;
    }
    count[l] = count[l] + 1;
}

fn pop_item(l: i64) {
    head[l] = (head[l] + 1) % CAP;
    count[l] = count[l] - 1;
    // The new front item has the end of the lane ahead of it and room to move.
    lead[l] = 0;
}

// Move an item from the front of one lane to the start of another, if there is room.
fn transfer(from: i64, to: i64) -> bool {
    if !front_ready(from) || !has_room(to) { return false; }
    push_item(to, kind[slot(from, 0)]);
    pop_item(from);
    return true;
}

// ---- moving ----

// The plain way: every item moves, one after another from the front, and stops short of the
// item in front.
fn move_every_item(l: i64) {
    var ahead = len[l] + MIN;
    for k in count[l] {
        let i = slot(l, k);
        let next = min(val[i] + V, ahead - MIN);
        val[i] = next;
        ahead = next;
        hot[i] = 1;
        touched = touched + 1;
    }
}

// Is there room between this item and the one in front, beyond the minimum?
fn has_slack(l: i64, k: i64) -> bool {
    let floor_gap = if k == 0 { 0.0 } else { MIN };
    return val[slot(l, k)] - floor_gap > EPS;
}

// The gap way. Items before lead are packed against a stopped item, so they stay put. The item
// at lead closes its gap. The items behind it travel with it, so their gaps do not change.
// Only if the item at lead runs out of room does the movement carry on to the next one.
fn move_gaps(l: i64) {
    while lead[l] < count[l] && !has_slack(l, lead[l]) {
        hot[slot(l, lead[l])] = 1;
        touched = touched + 1;
        lead[l] = lead[l] + 1;
    }
    if lead[l] >= count[l] { return; }
    var moved_ahead = 0.0;
    var k = lead[l];
    var all_move = false;
    while k < count[l] && !all_move {
        let i = slot(l, k);
        let floor_gap = if k == 0 { 0.0 } else { MIN };
        let moved = min(V, val[i] - floor_gap + moved_ahead);
        val[i] = val[i] - (moved - moved_ahead);
        hot[i] = 1;
        touched = touched + 1;
        moved_ahead = moved;
        if moved >= V - EPS { all_move = true; }
        k = k + 1;
    }
    // The last item moved too, so the free room at the start of the lane grows.
    tail[l] = tail[l] + moved_ahead;
    while lead[l] < count[l] && !has_slack(l, lead[l]) {
        hot[slot(l, lead[l])] = 1;
        touched = touched + 1;
        lead[l] = lead[l] + 1;
    }
}

// Switching method: rewrite the numbers of every lane in the other form.
fn change_method(to_gaps: bool) {
    for l in LANES {
        var pos = [0.0; 16];
        let n = count[l];
        for k in n {
            let i = slot(l, k);
            if gap_mode { pos[k] = if k == 0 { len[l] - val[i] } else { pos[k - 1] - val[i] }; } else { pos[k] = val[i]; }
        }
        for k in n {
            let i = slot(l, k);
            if to_gaps { val[i] = if k == 0 { len[l] - pos[k] } else { pos[k - 1] - pos[k] }; } else { val[i] = pos[k]; }
        }
        tail[l] = if n == 0 { len[l] } else { pos[n - 1] };
        lead[l] = 0;
        if to_gaps { while lead[l] < n && !has_slack(l, lead[l]) { lead[l] = lead[l] + 1; } }
    }
    gap_mode = to_gaps;
}

// ---- the factory: two makers, a merge, a splitter and two users ----

fn sim_tick(make_every: i64) {
    let t = ticks / 60.0;
    for i in 80 { hot[i] = 0; }
    touched = 0;
    // The users take an item now and then. The second one stops for a while, so the splitter
    // sends everything one way, and then the belts back up.
    let stopped = t % LOOP > 6.0 && t % LOOP < 17.0;
    let wait0 = if stopped { 66 } else { 24 };
    if ticks - taken[0] >= wait0 && front_ready(3) { pop_item(3); taken[0] = ticks; }
    if !stopped && ticks - taken[1] >= 24 && front_ready(4) { pop_item(4); taken[1] = ticks; }
    // The splitter hands out items in turn, and skips an output that is full.
    if front_ready(2) {
        if split_turn == 0 { if transfer(2, 3) { split_turn = 1; } else if transfer(2, 4) { split_turn = 0; } }
        else { if transfer(2, 4) { split_turn = 0; } else if transfer(2, 3) { split_turn = 1; } }
    }
    // The merge lets the two lanes in turn, and a lane that has nothing waiting does not hold the other.
    if merge_turn == 0 { if transfer(0, 2) { merge_turn = 1; } else if transfer(1, 2) { merge_turn = 0; } }
    else { if transfer(1, 2) { merge_turn = 0; } else if transfer(0, 2) { merge_turn = 1; } }
    // The makers drop an item onto the start of their lane when there is room.
    for p in 2 {
        if ticks - made[p] >= make_every + p * 5 && has_room(p) { push_item(p, p); made[p] = ticks; }
    }
    for l in LANES {
        if gap_mode { move_gaps(l); } else { move_every_item(l); }
    }
    ticks = ticks + 1;
    shown = touched;
}

// ---- drawing ----

fn lane_point(l: i64, s: f64) -> f64[2] {
    let a = seg_len(l, 0);
    if s <= a || seg_len(l, 1) < 0.001 {
        let u = if a < 0.001 { 0.0 } else { clamp(s / a, 0.0, 1.0) };
        return [LX[l * 3] + (LX[l * 3 + 1] - LX[l * 3]) * u, LY[l * 3] + (LY[l * 3 + 1] - LY[l * 3]) * u];
    }
    let u = clamp((s - a) / seg_len(l, 1), 0.0, 1.0);
    return [LX[l * 3 + 1] + (LX[l * 3 + 2] - LX[l * 3 + 1]) * u, LY[l * 3 + 1] + (LY[l * 3 + 2] - LY[l * 3 + 1]) * u];
}

fn draw_belt(l: i64) {
    for i in 2 {
        let n=l*3+i;
        let d=seg_len(l,i);
        if d<0.01 { continue; }
        let a=atan2(LY[n+1]-LY[n],LX[n+1]-LX[n]);
        push3(LX[n],LY[n],0,a);
        shape3(BLOCK,d/2,0,1.3,d+7.5,7.6,2.6,"#172134",METAL);
        for side in [-1,1] {
            shape3(BLOCK,d/2,side*3.6,2.65,d+3,0.64,0.65,"#ecad49",METAL);
        }
        for j in floor(d/2.5) as i64 {
            let u = (j*2.5+ticks*V)%d;
            shape3(BLOCK,u,0,2.72,1.9,6.5,0.36,"#4c6077",METAL);
        }
        pop3();
    }
}

fn machine(x: f64, y: f64, c: const u8[:], stop: bool) {
    push3(x,y,0);
    shape3(ROUND,0,0,5,12,16,10,"#21324a",METAL);
    shape3(ROUND,0,0,8,12.4,16.3,2,c);
    shape3(DRUM,0,0,10,9,9,1,"#0c1527");
    let phase=if stop { 0.0 } else { ticks*0.08 };
    for i in 4 { shape3(BLOCK,0,0,10.5,8,1.1,0.5,"#abc3d4",METAL,phase+PI*i/4); }
    shape3(DRUM,0,0,11,3,3,1,c);
    shape3(BLOCK,0,6.5,10,8,1.1,1,c,NEON);
    pop3();
}

fn factory(t: f64, stopped: bool) {
    scene3(t,0.035,1.02,0.99,"#141625","#1a2945",70,50,4,900);
    shape3(BLOCK,80,50,-4,210,180,6,"#11192e");
    for i in 10 {
        for j in 8 {
            let x=i*18-4;
            let y=j*18-14;
            shape3(BLOCK,x,y,-1,17.8,17.8,2,"#334056",GRAIN);
            shape3(DRUM,x+7,y-7,0,1.3,1.3,0.15,"#202a3a",METAL);
        }
    }
    for i in 2 {
        let y=5+90*i;
        for j in 3 { rod3(-8,y+j*3,2,170,y+j*3,2,1.35,"#854224",METAL); }
        for j in 8 { shape3(BLOCK,12+20*j,y+3,2,2,11,4,"#172b40",METAL); }
    }
    for l in LANES { draw_belt(l); }
    for x in [44,88] {
        shape3(DRUM,x,50,1.5,12,12,3,"#102134");
        shape3(DRUM,x,50,3,10,10,0.6,"#c27b30",METAL);
        shape3(BLOCK,x,50,3.4,9,2,0.4,"#ffe095",NEON,ticks*0.06);
    }
    machine(1,22,"#ffac34",false);
    machine(1,78,"#32ebd3",false);
    machine(133,30,"#5bfada",false);
    machine(133,70,if stopped { "#ff2335" } else { "#5bfada" },stopped);
    if stopped { light3(129,69,11,20); }
}

fn draw_items(l: i64) {
    var at = 0.0;
    for k in count[l] {
        let i = slot(l, k);
        if gap_mode {
            at = if k == 0 { len[l] - val[i] } else { at - val[i] };
        } else {
            at = val[i];
        }
        let p = lane_point(l, at);
        let col = if kind[i] == 0 { "#ffbf5e" } else { "#6fe0c0" };
        let x=p[0];
        let y=p[1];
        shape3(ROUND,x,y,5,4.45,4.45,4,col);
        shape3(BLOCK,x,y,7,1.25,4.48,0.24,"#63402d");
        shape3(BLOCK,x,y,7.14,4.45,0.85,0.17,"#ffe7b0");
        if hot[i]==1 {
            for j in [-1,1] {
                shape3(BLOCK,x+j*2,y,7.3,0.6,4.6,0.24,"#ffffff",NEON);
                shape3(BLOCK,x,y+j*2,7.3,4.6,0.6,0.24,"#ffffff",NEON);
            }
        }
    }
}

export "conveyor-belts" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let t = time % LOOP;
    if last_time < 0.0 || t < last_time || t - last_time > 0.5 { restart(); }
    last_time = t;
    let want_gaps = toggle("gaps");
    if want_gaps != gap_mode { change_method(want_gaps); }
    let make_every = clamp(floor(60.0 / number_control("make", 2.3)) as i64, 12, 120);
    let target = floor(t * 60.0) as i64;
    while ticks < target { sim_tick(make_every); }

    let stopped = t>6 && t<17;
    factory(t,stopped);
    var total = 0;
    for l in LANES {
        draw_items(l);
        total = total + count[l];
    }

    finish3();
    for i in 2 {
        let x=screen3(0,44+44*i,50,4);
        let y=screen3(1,44+44*i,50,4);
        let left=x-30;
        round_rect(left,y-12,23,6,1,"#10192eee");
        label(if i==0 { "merge" } else { "splitter" },left+11.5,y-11,"#efdbc1",3.7,1);
    }
    if stopped {
        round_rect(118,77,37,7,1,"#2c101c");
        label("user stopped",136.5,78.4,"#ff8b89",4,1);
    }
    let tone = if gap_mode { "#6fe0c0" } else { "#ffbf5e" };
    round_rect(95,2,63,11,1.5,"#111729ed");
    label(if gap_mode { "TRACK GAPS" } else { "MOVE EVERY ITEM" },126.5,5,tone,4.7,1);
    round_rect(2,2,86,11,1.5,"#0e172af2");
    label("items touched per tick",5,5.4,"#ceddeb",3.55);
    label_number(shown,0,66,4,tone,6.7,2);
    label("/",68,5.3,"#97b3cd",4.4);
    label_number(total,0,83,4,"#f3f4ff",6.7,2);
}
