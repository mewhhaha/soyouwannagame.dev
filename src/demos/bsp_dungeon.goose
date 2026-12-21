namespace bsp_dungeon_lesson;
import stage;
import std;
import math;

// A dungeon from one rectangle. Cut the map in two, cut each half in two, and keep going.
// Every piece left at the end gets one room. Then each pair of neighbouring pieces gets a corridor.

let MW = 40;
let MH = 23;
let TS = 4.0;
let ROUND = 9.0;
let MAXN = 127;        // a tree of depth 6 has 127 pieces
let MIN_W = 6;
let MIN_H = 5;

// The pieces are stored as a heap: piece i has children 2i+1 and 2i+2.
var on: u8[127] = [0; 127];
var leaf: u8[127] = [0; 127];
var depth: i64[127] = [0; 127];
var px0: i64[127] = [0; 127];
var py0: i64[127] = [0; 127];
var pw: i64[127] = [0; 127];
var ph: i64[127] = [0; 127];
var cut_vertical: u8[127] = [0; 127];
var cut_at: i64[127] = [0; 127];
var room_x: i64[127] = [0; 127];
var room_y: i64[127] = [0; 127];
var room_w: i64[127] = [0; 127];
var room_h: i64[127] = [0; 127];
var leaf_order: i64[127] = [0; 127];

// The corridors: one per cut, from a room on one side to a room on the other.
var c_node: i64[64] = [0; 64];
var c_x1: i64[64] = [0; 64];
var c_y1: i64[64] = [0; 64];
var c_x2: i64[64] = [0; 64];
var c_y2: i64[64] = [0; 64];
var c_bend: u8[64] = [0; 64];
var corridors = 0;
var leaves = 0;
var deepest = 0;

// What each map tile is (0 stone, 1 room, 2 corridor) and when it appears in the animation.
var tile: u8[1000] = [0; 1000];
var shown: f64[1000] = [0.0; 1000];

var seed = 1;
var built_round = -1;
var built_depth = -1;

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

fn rnd_int(lo: i64, hi: i64) -> i64 { lo + floor(rnd() * (hi - lo + 1)) as i64 }

// Cut every piece in two until the depth limit, or until the pieces are too small.
fn split_all(limit: i64) {
    for i in MAXN { on[i] = 0; leaf[i] = 1; room_w[i] = 0; }
    on[0] = 1;
    pw[0] = MW;
    ph[0] = MH;
    leaves = 0;
    deepest = 0;
    for i in MAXN {
        if on[i] == 0 { continue; }
        deepest = max(deepest, depth[i]);
        let l = 2 * i + 1;
        if depth[i] < limit && l + 1 < MAXN {
            // Cut across the long side. When it is nearly square, flip a coin.
            var vertical = rnd() < 0.5;
            if pw[i] > ph[i] * 1.3 { vertical = true; } else if ph[i] > pw[i] * 1.3 { vertical = false; }
            if vertical && pw[i] < MIN_W * 2 { vertical = false; }
            if !vertical && ph[i] < MIN_H * 2 { vertical = true; }
            let room_to_cut = if vertical { pw[i] >= MIN_W * 2 } else { ph[i] >= MIN_H * 2 };
            if room_to_cut {
                leaf[i] = 0;
                cut_vertical[i] = if vertical { 1 } else { 0 };
                let size = if vertical { pw[i] } else { ph[i] };
                let least = if vertical { MIN_W } else { MIN_H };
                // Cut somewhere near the middle, never so close to an edge that a room cannot fit.
                let at = clamp(floor(size * (0.35 + 0.3 * rnd())) as i64, least, size - least);
                cut_at[i] = at;
                for k in 2 {
                    let c = l + k;
                    on[c] = 1;
                    depth[c] = depth[i] + 1;
                    px0[c] = px0[i];
                    py0[c] = py0[i];
                    pw[c] = pw[i];
                    ph[c] = ph[i];
                    if vertical {
                        if k == 0 { pw[c] = at; } else { px0[c] = px0[i] + at; pw[c] = pw[i] - at; }
                    } else {
                        if k == 0 { ph[c] = at; } else { py0[c] = py0[i] + at; ph[c] = ph[i] - at; }
                    }
                }
            }
        }
        if leaf[i] == 1 {
            leaf_order[i] = leaves;
            leaves = leaves + 1;
        }
    }
}

// One room in each leaf, with a tile of margin so neighbouring rooms never touch.
fn place_rooms() {
    for i in MAXN {
        if on[i] == 0 || leaf[i] == 0 { continue; }
        let w = clamp(floor((pw[i] - 2) * (0.55 + 0.4 * rnd())) as i64, 4, pw[i] - 2);
        let h = clamp(floor((ph[i] - 2) * (0.55 + 0.4 * rnd())) as i64, 3, ph[i] - 2);
        room_w[i] = w;
        room_h[i] = h;
        room_x[i] = px0[i] + 1 + rnd_int(0, pw[i] - 2 - w);
        room_y[i] = py0[i] + 1 + rnd_int(0, ph[i] - 2 - h);
    }
}

// Walk down to any room inside piece i.
fn some_room(i: i64) -> i64 {
    var n = i;
    while leaf[n] == 0 { n = 2 * n + 1 + (if rnd() < 0.5 { 0 } else { 1 }); }
    return n;
}

// Every cut joins the two halves it made: a corridor between a room on each side.
fn place_corridors() {
    corridors = 0;
    for i in MAXN {
        if on[i] == 0 || leaf[i] == 1 { continue; }
        let a = some_room(2 * i + 1);
        let b = some_room(2 * i + 2);
        c_node[corridors] = i;
        c_x1[corridors] = room_x[a] + room_w[a] / 2;
        c_y1[corridors] = room_y[a] + room_h[a] / 2;
        c_x2[corridors] = room_x[b] + room_w[b] / 2;
        c_y2[corridors] = room_y[b] + room_h[b] / 2;
        c_bend[corridors] = if rnd() < 0.5 { 0 } else { 1 };
        corridors = corridors + 1;
    }
}

// When does each part of the animation start? Cuts level by level, then rooms, then corridors.
let STEP = 0.42;
fn cut_time(d: i64) -> f64 { 0.4 + STEP * d }
fn rooms_start() -> f64 { cut_time(deepest) + 0.5 }
fn room_time(i: i64) -> f64 { rooms_start() + 1.0 * leaf_order[i] / max(leaves, 1) }
fn corridors_start() -> f64 { rooms_start() + 1.4 }
fn corridor_time(c: i64) -> f64 { corridors_start() + 0.4 * (deepest - depth[c_node[c]]) }

fn mark(x: i64, y: i64, kind: u8, when: f64) {
    if x < 0 || y < 0 || x >= MW || y >= MH { return; }
    let t = y * MW + x;
    if tile[t] == 1 { return; }
    if tile[t] == 0 || when < shown[t] { shown[t] = when; }
    tile[t] = kind;
}

// Dig the rooms and corridors into the stone, remembering when each tile shows up.
fn carve() {
    for t in 1000 { tile[t] = 0; shown[t] = 99.0; }
    for c in corridors {
        let when = corridor_time(c);
        var x = c_x1[c];
        var y = c_y1[c];
        let length = abs(c_x2[c] - c_x1[c]) + abs(c_y2[c] - c_y1[c]) + 1;
        var n = 0;
        // Go along one axis first, then the other.
        for leg in 2 {
            let horizontal = (leg == 0) == (c_bend[c] == 0);
            let target = if horizontal { c_x2[c] } else { c_y2[c] };
            while (if horizontal { x } else { y }) != target {
                if horizontal { x = x + (if target > x { 1 } else { -1 }); } else { y = y + (if target > y { 1 } else { -1 }); }
                mark(x, y, 2, when + 0.4 * n / length);
                n = n + 1;
            }
        }
    }
    for i in MAXN {
        if on[i] == 0 || leaf[i] == 0 { continue; }
        for y in 0..room_h[i] {
            for x in 0..room_w[i] { mark(room_x[i] + x, room_y[i] + y, 1, room_time(i)); }
        }
    }
    // A corridor tile can sit under a room that appears later, so the room time wins.
    for i in MAXN {
        if on[i] == 0 || leaf[i] == 0 { continue; }
        for y in 0..room_h[i] {
            for x in 0..room_w[i] { shown[(room_y[i] + y) * MW + room_x[i] + x] = room_time(i); }
        }
    }
}

fn build(round: i64, limit: i64) {
    seed = 900 + round * 211;
    split_all(limit);
    place_rooms();
    place_corridors();
    carve();
}

// Is this tile floor that has already appeared?
fn is_floor(a: i64, t: f64, join: bool) -> bool {
    return tile[a] != 0 && shown[a] <= t && (join || tile[a] == 1);
}

let STRETCH = 1.2;
fn furnish(i: i64, t: f64, round: i64) {
    let x = (room_x[i]+room_w[i]*0.5)*TS;
    let y = (room_y[i]+room_h[i]*0.5)*TS*STRETCH;
    let w = room_w[i]*TS;
    let h = room_h[i]*TS*STRETCH;
    let theme = (i*7+round)%3;
    push3(x,y,0.2);
    if theme == 0 {
        shape3(DRUM,0,0,1,7,7,2,"#5d4352");
        shape3(DRUM,0,0,2,6,6,0.8,"#ffbe39",METAL);
        shape3(GEM,0,0,6+sin(t*4+i),4,4,6,"#ff338d",NEON,t*2);
    } else if theme == 1 {
        shape3(BLOCK,0,0,0.1,w*0.49,h*0.75,0.18,"#b22848",GRAIN);
        for j in 2 {
            shape3(DRUM,0.2*w*(2*j-1),0,1.8,3.8,3.8,3.6,"#794930",GRAIN);
            shape3(DRUM,0.2*w*(2*j-1),0,3.3,4,4,0.7,"#353242",METAL);
        }
    } else {
        for j in 3 {
            shape3(BLOCK,0,2*j-2,0.5+j*0.5,7,2,1+j,"#47344c");
        }
    }
    for j in 2 {
        let u = (2*j-1)*(w/2-2);
        let v = 2-h/2;
        shape3(HEX,u,v,1.65,2.4,2.4,3.3,"#50304a");
        shape3(BALL,u,v,4.2,1.9,1.9,2.6+sin(t*12+i+j),"#ff9b27",NEON);
    }
    pop3();
}

export "bsp-dungeon" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let limit = clamp(number_control("depth", 4) as i64, 1, 5);
    let show_cuts = toggle("cuts");
    let join = toggle("corridors");
    let round = floor(time / ROUND) as i64;
    if round != built_round || limit != built_depth {
        built_round = round;
        built_depth = limit;
        build(round, limit);
    }
    var t = time - round * ROUND;
    if !show_cuts { t += rooms_start(); }
    scene3(t,0,asin(1/STRETCH),1,"#171328","#1d1b32",80,60,0,100000);
    shape3(BLOCK,80,56,-3,180,140,4,"#211c33",GRAIN);
    if show_cuts {
        for i in MAXN {
            if on[i] == 0 || leaf[i] == 0 || t < cut_time(depth[i]) { continue; }
            let x = (px0[i]+pw[i]*0.5)*TS;
            let y = (py0[i]+ph[i]*0.5)*TS*STRETCH;
            shape3(BLOCK,x,y,-0.6,pw[i]*TS,ph[i]*TS*STRETCH,0.6,if leaf_order[i]%2 == 0 { "#352e4e" } else { "#212541" },GRAIN);
        }
    }
    for y in MH {
        for x in MW {
            let at = y*MW+x;
            let u = (x+0.5)*TS;
            let v = (y+0.5)*TS*STRETCH;
            if is_floor(at,t,join) {
                let age = t-shown[at];
                var col = if scenic_seed(at) < 0.6 { "#c78658" } else { "#de9d63" };
                if tile[at] == 2 { col = "#ffc976"; }
                if age < 0.2 { col = "#ffefbb"; }
                shape3(BLOCK,u,v,-0.6,3.94,4.74,1.2,col,GRAIN);
                continue;
            }
            var near = false;
            for dy in -1..2 {
                for dx in -1..2 {
                    let ax = x + dx;
                    let ay = y + dy;
                    if ax < 0 || ay < 0 || ax >= MW || ay >= MH { continue; }
                    if is_floor(ay*MW+ax,t,join) { near = true; }
                }
            }
            if near {
                let z = 2.8+scenic_seed(at);
                shape3(BLOCK,u,v,0.5,4,4.8,z,"#392e50");
                shape3(BLOCK,u,v,z/2+0.8,3.88,4.64,0.8,"#796a92",GRAIN);
            }
        }
    }
    for i in MAXN {
        if on[i] != 0 && leaf[i] == 1 && t > room_time(i)+0.21 { furnish(i,t,round); }
    }
    finish3();

    // The cuts, drawn as lines. Each one grows from its middle when its turn comes.
    if show_cuts {
        for i in MAXN {
            if on[i] == 0 || leaf[i] == 1 { continue; }
            let start = cut_time(depth[i]) - 0.3;
            if t < start { continue; }
            let grow = clamp((t - start) / 0.3, 0.0, 1.0);
            let age = t - cut_time(depth[i]);
            opacity(if age < 0.3 { 1.0 } else { 0.42 });
            if cut_vertical[i] == 1 {
                let x = (px0[i] + cut_at[i]) * TS;
                let mid = (py0[i] + ph[i] / 2.0) * TS;
                let half = ph[i] * TS / 2 * grow;
                rect(x - 0.4, mid - half, 0.8, half * 2, "#6fd0ff");
            } else {
                let y = (py0[i] + cut_at[i]) * TS;
                let mid = (px0[i] + pw[i] / 2.0) * TS;
                let half = pw[i] * TS / 2 * grow;
                rect(mid - half, y - 0.4, half * 2, 0.8, "#6fd0ff");
            }
            opacity(1.0);
        }
    }

    rect(0,92,160,8,"#101426");
    label("depth", 3, 94, "#8d93b8", 4.0);
    label_number(limit, 0, 17, 94, "#f3f4ff", 4.0);
    label_number(leaves, 0, 157, 94, "#f3f4ff", 4.0, 2.0);
    label("rooms", 130, 94, "#8d93b8", 4.0, 2.0);
}
