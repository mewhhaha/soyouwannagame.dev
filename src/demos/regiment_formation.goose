namespace regiment_formation_lesson;
import stage;
import std;
import math;
import gfx;
import vec;
import binary;

// Warhammer: Dark Omen regiment formation marching, wheeling & closing ranks:
// Orders move only the regiment (position, facing, ranks and files). Every soldier owns
// a slot and marches toward it with capped speed, lag and slight jitter, so blocks ripple
// organically as they wheel, about-face, and step up to fill fallen gaps.

let DT = 1.0 / 30.0;
let LOOP = 36.0;   // the battle starts over every 36 seconds
var spacing = 4.8;
let PER = 20;      // soldiers in each regiment
let WALK = 10.0;   // how fast a regiment marches
let MAN_MAX = 21.0; // the fastest any single soldier can run

// Each 48-pixel card carries a 32-pixel figure.
let CARD_SIZE = 10.0;
let STEP_SPEED = 1.6; // small shifts of weight do not need a full step
let STANDARD_HEIGHT = 12.5;
let GRIP = CARD_SIZE * 17/48;

// The regiment is the only thing that is ordered about.
struct Regiment { x: f64, y: f64, h: f64, wp: i64, wheeling: bool, about: bool, px: f64, py: f64 }
// A soldier only knows his slot: which rank, and how far from the centre line.
struct Man { x: f64, y: f64, vx: f64, vy: f64, rank: i64, lat: f64, gait: i64, phase: f64, face: f64, alive: bool, bearer: bool, guarding: bool }

var regs: Regiment[3] = [Regiment { x: 0.0, y: 0.0, h: 0.0, wp: 0, wheeling: false, about: false, px: 0.0, py: 0.0 }; 3];
var men: Man[60] = [Man { x: 0.0, y: 0.0, vx: 0.0, vy: 0.0, rank: 0, lat: 0.0, gait: 0, phase: 0.0, face: 0.0, alive: true, bearer: false, guarding: false }; 60];
var tick = -1;
var loop_no = -1;
var files_now = 0;

// Manual destinations refer to the centre, so changing the final facing
// never shifts the formation off the spot under the cursor.
struct Order { active: bool, x: f64, y: f64, h: f64 }
let NO_ORDER = Order {active: false, x: 0.0, y: 0.0, h: 0.0};
var orders: Order[3] = [NO_ORDER; 3];
var selected = -1;
var dragging = false;
var in_place = false;
var start_x = 0.0;
var start_y = 0.0;
var draft = NO_ORDER;

fn colour(r: i64) -> const u8[:] { return match r { 0 => "#c83232", 1 => "#2e5ec8", _ => "#dca628" }; }
fn colour_hi(r: i64) -> const u8[:] { return match r { 0 => "#ec5a56", 1 => "#588af0", _ => "#f6cc54" }; }

// Waypoints, written as where the front centre of the block should arrive.
fn wp_count(r: i64) -> i64 { return if r == 2 { 2 } else { 4 }; }
fn wp_x(r: i64, i: i64) -> f64 {
    if r == 2 { return 80; }
    // Wider blocks sweep a longer arc, so give the flanks more room.
    let lane = (if i < 2 { 44.0 } else { 54.0 }) + max(0, files_now-5)*4;
    return if r == 0 { 80-lane } else { 80+lane };
}
fn wp_y(r: i64, i: i64) -> f64 {
    if r == 2 { return if i == 0 { 93.0 } else { 47.0 }; }
    return if i == 0 || i == 3 { 36.0 } else { 73.0 };
}

// Scripted cannon shots: when they land, which regiment, which soldier.
fn shot_count() -> i64 { return 11; }
fn shot_time(k: i64) -> f64 {
    let t = [5.0, 5.6, 10.0, 14.0, 14.5, 19.0, 19.6, 24.0, 24.4, 28.0, 31.0];
    return t[k];
}
fn shot_reg(k: i64) -> i64 {
    let r = [2, 2, 0, 1, 1, 2, 2, 0, 0, 1, 0];
    return r[k];
}
fn shot_man(k: i64) -> i64 {
    let m = [0, 4, 1, 3, 0, 1, 3, 0, 4, 4, 3];
    return m[k];
}

fn ranks_of(r: i64) -> i64 {
    var top = 0;
    for i in PER {
        let m = men[r * PER + i];
        if m.alive && m.rank > top { top = m.rank; }
    }
    return top + 1;
}

// The ground position of a slot: the regiment's position, plus the slot's offset
// turned to the regiment's facing.
fn slot_x(g: Regiment, m: Man) -> f64 {
    return g.x - cos(g.h) * m.rank * spacing - sin(g.h) * m.lat * spacing;
}
fn slot_y(g: Regiment, m: Man) -> f64 {
    return g.y - sin(g.h) * m.rank * spacing + cos(g.h) * m.lat * spacing;
}

// Hand out the slots, rank by rank, to whoever is still alive. The standard bearer takes the front centre.
fn assign(r: i64, files: i64) {
    var order: i64[20] = [0; 20];
    var n = 0;
    for i in PER {
        let m = men[r * PER + i];
        if !m.alive || m.bearer { continue; }
        // stay in the order they stood in, so nobody swaps places
        var slot = n;
        while slot > 0 {
            let other = men[r * PER + order[slot - 1]];
            if other.rank * 1000.0 + other.lat <= m.rank * 1000.0 + m.lat { break; }
            order[slot] = order[slot - 1];
            slot -= 1;
        }
        order[slot] = i;
        n += 1;
    }
    var total = n;
    for i in PER { if men[r * PER + i].alive && men[r * PER + i].bearer { total += 1; } }
    var k = 0;
    var next = 0;
    for step in total {
        var who = -1;
        if step == min(files / 2, total - 1) {
            for i in PER { if men[r * PER + i].alive && men[r * PER + i].bearer { who = i; } }
        }
        if who < 0 {
            who = order[next];
            next += 1;
        }
        let rank = step / files;
        let in_rank = min(files, total - rank * files);
        var m = men[r * PER + who];
        m.rank = rank;
        m.lat = (step % files) - (in_rank - 1) / 2.0;
        men[r * PER + who] = m;
    }
}

fn depth_of(r: i64) -> f64 { return (ranks_of(r)-1)*spacing*0.5; }

// Keep the centre of a commanded block fixed as its front rank moves.
fn recenter(r: i64, old_depth: f64) {
    if !orders[r].active { return; }
    let shift = depth_of(r)-old_depth;
    regs[r].x += cos(regs[r].h)*shift;
    regs[r].y += sin(regs[r].h)*shift;
}

// Tighten very wide or deep formations so they clear the neighbouring lane.
fn set_width(files: i64) {
    files_now = files;
    spacing = 4.8 - 0.25*abs(files-5);
}

// Hash the soldier's identity, never his current slot. Scrubbing the
// timeline and closing a gap should both preserve his walk.
fn variation(id: i64) -> f64 {
    let n = sin((id+1)*127.1)*43758.5453;
    return n-floor(n);
}

fn initialize(files: i64, wrap: bool) {
    if !wrap { selected = -1; dragging = false; }
    let old = [depth_of(0),depth_of(1),depth_of(2)];
    set_width(files);
    for r in 3 {
        // A new volley restores casualties, but keeps player orders in flight.
        if wrap && orders[r].active {
            for i in PER { men[r*PER+i].alive = true; }
            assign(r,files);
            recenter(r,old[r]);
            continue;
        }
        orders[r].active = false;
        regs[r] = Regiment { x: wp_x(r, 0), y: wp_y(r, 0), h: 0.0, wp: 0, wheeling: false, about: false, px: 0.0, py: 0.0 };
        if r == 0 { regs[r].x -= 6; }
        if r == 1 { regs[r].x += 6; regs[r].h = PI; }
        if r == 2 { regs[r].y = 68; regs[r].h = PI / 2; }
        for i in PER {
            let id = r*PER+i;
            let gait = if i == 2 { 0 } else { floor(variation(id)*3) as i64 - 1 };
            men[id] = Man { x: 0.0, y: 0.0, vx: 0.0, vy: 0.0, rank: 0, lat: i as f64,
                gait: gait, phase: variation(id+60)*2*PI, face: regs[r].h, alive: true, bearer: i == 2, guarding: false };
        }
        assign(r, files);
        for i in PER {
            var m = men[r * PER + i];
            m.x = slot_x(regs[r], m);
            m.y = slot_y(regs[r], m);
            men[r * PER + i] = m;
        }
    }
    tick = 0;
}

// A soldier falls. Everyone behind him in the same file steps up one rank.
fn fall(r: i64, i: i64) {
    var m = men[r * PER + i];
    if !m.alive { return; }
    let old = depth_of(r);
    m.alive = false;
    m.guarding = false;
    men[r * PER + i] = m;
    for j in PER {
        var o = men[r * PER + j];
        if o.alive && abs(o.lat - m.lat) < 0.01 && o.rank > m.rank {
            o.rank = o.rank - 1;
            men[r * PER + j] = o;
        }
    }
    recenter(r,old);
}

fn centre(r: i64) -> f64, f64 {
    let g = regs[r];
    let d = depth_of(r);
    return g.x-cos(g.h)*d, g.y-sin(g.h)*d;
}

// Leave space for the ranks to settle after turning on the approach.
let SETTLE = 7.0;
fn obey(r: i64) {
    var g = regs[r];
    let order = orders[r];
    let depth = depth_of(r);
    var x, y = centre(r);
    let dx = order.x-x;
    let dy = order.y-y;
    let left = hypot(dx,dy);
    let radius = hypot(depth,(files_now-1)*spacing*0.5);
    let travel = atan2(dy,dx);
    // At marching speed the outside file can spend MAN_MAX-WALK on
    // the arc. Begin the turn when that arc will fill the remaining walk.
    let arc = radius*abs(angle_delta(travel,order.h));
    let approach = left <= SETTLE + WALK*arc/(MAN_MAX-WALK);
    let diff = angle_delta(g.h,if approach { order.h } else { travel });
    var speed = 0.0;
    if approach {
        // Short orders may start mid-turn. Share the speed budget between
        // closing the distance and rotating the slots about their centre.
        let run = max(left-SETTLE,left*0.25);
        speed = min(WALK,MAN_MAX*run/max(0.001,run+radius*abs(diff)));
        speed = min(speed,max(1.6,left*3.6));
    } else if abs(diff) < 0.05 {
        speed = WALK;
    }
    let turn = (MAN_MAX-speed)*DT/radius;
    g.h += clamp(diff,-turn,turn);
    if left > 0.001 {
        let pace = min(speed*DT,left);
        x += dx*pace/left;
        y += dy*pace/left;
    }
    g.x = x+cos(g.h)*depth;
    g.y = y+sin(g.h)*depth;
    g.wheeling = false;
    regs[r] = g;
}

fn patrol(r: i64, files: i64) {
    var g = regs[r];
    var tx = wp_x(r, g.wp);
    var ty = wp_y(r, g.wp);
    if hypot(tx - g.x, ty - g.y) < 3.0 {
        g.wp = (g.wp + 1) % wp_count(r);
        tx = wp_x(r, g.wp);
        ty = wp_y(r, g.wp);
    }
    g.wheeling = false;
    if hypot(tx - g.x, ty - g.y) >= 3.0 {
        let diff = angle_delta(g.h, atan2(ty - g.y, tx - g.x));
        let ranks = ranks_of(r);
        let half_width = (files - 1) / 2.0 * spacing;
        // The outer rear man walks furthest when the block wheels. He may only walk at the
        // regiment's speed, so that sets how fast the whole block may turn.
        let outer = hypot(files * spacing, ranks * spacing);
        let omega = 12.0 / outer;
        if abs(diff) > 2.4 { g.about = true; }
        if abs(diff) < 0.05 { g.about = false; }
        if g.about {
            // About-face: turn on the spot around the middle of the block.
            let depth = (ranks - 1) * spacing / 2.0;
            let cx = g.x - cos(g.h) * depth;
            let cy = g.y - sin(g.h) * depth;
            g.h = g.h + clamp(diff, -2.0 * DT, 2.0 * DT);
            g.x = cx + cos(g.h) * depth;
            g.y = cy + sin(g.h) * depth;
            g.wheeling = false;
        } else {
            if abs(diff) > 0.05 {
                // Wheel: the block pivots about the front corner on the side it turns towards.
                let side = if diff > 0.0 { 1.0 } else { -1.0 };
                let turn = clamp(diff, -omega * DT, omega * DT);
                let pivot_x = g.x - sin(g.h) * side * half_width;
                let pivot_y = g.y + cos(g.h) * side * half_width;
                let ox = g.x - pivot_x;
                let oy = g.y - pivot_y;
                g.x = pivot_x + ox * cos(turn) - oy * sin(turn);
                g.y = pivot_y + ox * sin(turn) + oy * cos(turn);
                g.h = g.h + turn;
                g.px = pivot_x;
                g.py = pivot_y;
                g.wheeling = true;
            } else {
                g.x = g.x + cos(g.h) * WALK * DT;
                g.y = g.y + sin(g.h) * WALK * DT;
                g.h = g.h + diff * 3.0 * DT;
            }
        }
    }
    regs[r] = g;
}

fn move_men(r: i64, chase: bool, t: f64) {
    let g = regs[r];
    let x,y = centre(r);
    let order = orders[r];
    let left = hypot(order.x-x,order.y-y);
    let closing = order.active && left <= SETTLE;
    let holding = closing && left <= 0.001 && abs(angle_delta(g.h,order.h)) < 0.001;
    // The wobble belongs to the march. Bring its amplitude to zero as
    // the formation closes, so a stopped soldier has a stationary target.
    let wobble = 0.35 * (if closing { left/SETTLE } else { 1.0 });
    for i in PER {
        var m = men[r * PER + i];
        if !m.alive { continue; }
        let goal_x = slot_x(g, m);
        let goal_y = slot_y(g, m);
        if chase {
            // Each man aims for his slot, a little unsteadily, at a capped speed, with some lag.
            let jx = wobble * sin(t * 3.1 + i * 1.9 + r);
            let jy = wobble * sin(t * 2.3 + i * 2.7 + r * 2);
            var wx = (goal_x + jx - m.x) * 7.0;
            var wy = (goal_y + jy - m.y) * 7.0;
            let want = hypot(wx, wy);
            if want > MAN_MAX { wx = wx * MAN_MAX / want; wy = wy * MAN_MAX / want; }
            let ease = min(1.0, 12.0 * DT);
            m.vx = m.vx + (wx - m.vx) * ease;
            m.vy = m.vy + (wy - m.vy) * ease;
            m.x = m.x + m.vx * DT;
            m.y = m.y + m.vy * DT;
        } else {
            // Glued to the slot: no lag, no walking, the block is one rigid tile.
            m.vx = (goal_x - m.x) / DT;
            m.vy = (goal_y - m.y) / DT;
            m.x = goal_x;
            m.y = goal_y;
        }
        // Let stragglers and replacements reach their own slots before
        // planting both feet. A changed order or slot releases them again.
        m.guarding = holding && hypot(goal_x-m.x,goal_y-m.y) < 0.06;
        if m.guarding {
            m.x = goal_x;
            m.y = goal_y;
            m.vx = 0;
            m.vy = 0;
            m.face = g.h;
            men[r * PER + i] = m;
            continue;
        }
        let speed = hypot(m.vx, m.vy);
        // In the last few steps, face down the file even when sidestepping.
        var look = g.h;
        if chase && !closing && speed > 2.5 { look = atan2(m.vy, m.vx); }
        m.face = m.face + angle_delta(m.face, look) * min(1.0, 8.0 * DT);
        let stride = if speed < STEP_SPEED { 0.0 } else { speed };
        // scripts/regiment.py gives each boot 5, 6 or 7 pixels of reach.
        // Match the cadence to the full cycle without changing march speed.
        let pace = CARD_SIZE * 4 * (6 + m.gait) / 48;
        m.phase += stride * DT * 2 * PI / pace;
        men[r * PER + i] = m;
    }
}

fn step(chase: bool, files: i64) {
    tick += 1;
    let t = tick * DT;
    if files != files_now {
        let old = [depth_of(0),depth_of(1),depth_of(2)];
        set_width(files);
        for r in 3 {
            assign(r,files);
            recenter(r,old[r]);
        }
    }
    for k in shot_count() {
        if floor(shot_time(k) * 30 + 0.5) as i64 == tick { fall(shot_reg(k), shot_man(k)); }
    }
    for r in 3 {
        if orders[r].active { obey(r); } else { patrol(r,files); }
        move_men(r, chase, t);
    }
}

// World X and Z are the map's x and y. Fit both feet and standards inside
// the perspective frustum, even when changing the number of files.
let LENS = 154.0;
var yaw = 0.0;
var pitch = 0.0;
var cx = 80.0;
var cz = 54.0;
var distance = 145.0;
var focus = 0.0;
fn camera(follow: bool, angle: f64) {
    yaw = angle * PI / 180;
    pitch = if follow { 0.42 } else { 0.61 };
    cx = 80;
    cz = 54;
    focus = 0;
    distance = 133;
    if follow {
        let x, z = centre(2);
        cx = x;
        cz = z;
        focus = 4;
        distance = 57;
    }
    for i in 60 {
        let m = men[i];
        if !m.alive || (follow && i < 40) { continue; }
        let across = (m.x-cx)*cos(yaw) - (m.y-cz)*sin(yaw);
        let along = (m.x-cx)*sin(yaw) + (m.y-cz)*cos(yaw);
        let top = (if m.bearer { GRIP+STANDARD_HEIGHT } else { CARD_SIZE })-focus;
        let width = if m.bearer { CARD_SIZE*0.9 } else { CARD_SIZE*0.4 };
        let depth = along*cos(pitch);
        // Solve for the minimum distance to each of the four screen edges.
        let side = (abs(across)+width)*LENS/76;
        let above = (top*cos(pitch)-along*sin(pitch))*LENS/46;
        let below = (focus*cos(pitch)+along*sin(pitch))*LENS/45;
        distance = max(distance,depth+top*sin(pitch)+max(side,above));
        distance = max(distance,depth-focus*sin(pitch)+below);
    }
}

// Intersect both ends of a drag with the same ground plane before clipping.
fn pick(x: f64, y: f64) -> f64, f64 {
    let v = (y-50)/LENS;
    let along = (v*(distance+focus*sin(pitch))-focus*cos(pitch)) / max(0.01, sin(pitch)+v*cos(pitch));
    let across = (x-80)*(distance-along*cos(pitch)+focus*sin(pitch))/LENS;
    return cx+across*cos(yaw)+along*sin(yaw), cz-across*sin(yaw)+along*cos(yaw);
}

fn project(x: f64, z: f64, height: f64 = 0.0) -> f64, f64, f64 {
    let across = (x-cx)*cos(yaw)-(z-cz)*sin(yaw);
    let along = (x-cx)*sin(yaw)+(z-cz)*cos(yaw);
    let size = LENS/max(1.0,distance-along*cos(pitch)-(height-focus)*sin(pitch));
    return 80+across*size, 50+(along*sin(pitch)-(height-focus)*cos(pitch))*size, size;
}

// Hit the visible bodies and standards, including the small gaps between
// files. The largest projected figure is in front when two groups overlap.
fn regiment_at(x: f64, y: f64) -> i64 {
    var hit = -1;
    var front = 0.0;
    for i in 60 {
        let m = men[i];
        if !m.alive { continue; }
        let bx, by, size = project(m.x,m.y,3.2);
        if size <= front { continue; }
        var inside = abs(x-bx) <= 2.5*size && abs(y-by) <= 3.4*size;
        if m.bearer {
            let fx, fy, scale = project(m.x,m.y,GRIP+STANDARD_HEIGHT*0.7);
            inside = inside || (x >= fx-2*scale && x <= fx+9*scale && abs(y-fy) <= 3.2*scale);
        }
        if inside { hit = i/PER; front = size; }
    }
    return hit;
}

fn command(px: f64, py: f64, hover: bool) {
    if !hover { dragging = false; return; }
    if press_x() >= 0 {
        start_x = press_x();
        start_y = press_y();
        let hit = regiment_at(start_x,start_y);
        if hit >= 0 {
            selected = hit;
            if !orders[hit].active {
                let x, y = centre(hit);
                orders[hit] = Order {active: true, x: x, y: y, h: regs[hit].h};
            }
        }
        if selected < 0 { return; }
        in_place = hit >= 0;
        dragging = true;
        let gx, gy = pick(start_x,start_y);
        draft.x = clamp(gx,10,150);
        draft.y = clamp(gy,6,103);
    }
    if !dragging { return; }
    let cx0, cy0 = centre(selected);
    if in_place { draft.x = cx0; draft.y = cy0; }
    let pulled = hypot(px-start_x,py-start_y) > 1.25;
    draft.active = !in_place || pulled;
    if pulled {
        let x, y = pick(start_x,start_y);
        let ex, ey = pick(px,py);
        draft.h = atan2(ey-y,ex-x);
    } else {
        draft.h = atan2(draft.y-cy0,draft.x-cx0);
    }
    if !pointer_down() {
        if draft.active { orders[selected] = draft; }
        dragging = false;
    }
}

// The mesh from scripts/marchfield.py uses two bytes per coordinate.
// A second view from the sun puts the trees and soldiers in one shadow map.
let FIELD = embed_shader("vert", """
    #version 450
    layout(location=0) in vec4 hi;
    layout(location=1) in vec4 lo;
    layout(location=2) in vec4 dye;
    layout(set=1,binding=0) uniform View { mat4 vp; mat4 sun; vec4 wind; };
    layout(location=0) out vec3 world;
    layout(location=1) out vec4 paint;
    layout(location=2) out vec3 shade;
    layout(location=3) out vec2 leafUV;
    void main() {
        world=(hi.xyz*256.+lo.xyz)*2.55-256.;
        int kind=int(hi.w*255.+.5);
        paint=vec4(dye.rgb,float(kind));
        // The last two bytes hold local UVs. Materials 2 through 5 are
        // oak, pine, grass and flowering grass, each in its own quadrant.
        int tile=kind-2;
        vec2 st=vec2(lo.w,dye.w);
        leafUV=(vec2(tile%2,tile/2)*256.+1.+254.*st)/512.;
        if(kind>=2&&kind<=5){
            float phase=dot(world.xz,vec2(.31,.18))-wind.x*2.7;
            float sway=sin(phase)+.36*sin(phase*1.71+wind.x);
            world.xz+=vec2(1.,.48)*(kind<4?.36:.18)*sway*(1.-st.y);
        }
        vec3 q=(sun*vec4(world,1.)).xyz;
        shade=vec3(.5+q.xy*vec2(.5,-.5),q.z);
        gl_Position=vp*vec4(world,1.);
    }
    """);

let MEADOW = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 world;
    layout(location=1) in vec4 paint;
    layout(location=2) in vec3 shade;
    layout(location=3) in vec2 leafUV;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2DShadow shadows;
    layout(set=2,binding=1) uniform sampler2D turf;
    layout(set=2,binding=2) uniform sampler2D leaves;
    layout(set=2,binding=3) uniform sampler2D detail;
    layout(set=3,binding=0) uniform Light { vec4 eye; vec4 marks[11]; };
    void main(){
        vec3 n=normalize(cross(dFdx(world),dFdy(world)));
        vec3 view=eye.xyz-world;
        if(dot(n,view)<0.)n=-n;
        vec3 light=normalize(vec3(-.84,1.,-.51));
        float sun=texture(shadows,shade-vec3(0,0,.0007));
        if(any(greaterThan(abs(shade.xy-.5),vec2(.497))))sun=1.;
        vec3 c=paint.rgb;
        float diffuse=max(0.,dot(light,n));
        int kind=int(paint.w+.5);
        vec2 p=world.xz;
        if(kind>=2&&kind<=5){
            vec3 leaf=texture(leaves,leafUV).rgb;
            if(leaf.g<.48)discard;
            // Group the veins and lit tips into three tones. Light also
            // passes through the thin backs of leaves and blades.
            float lum=leaf.r/leaf.g;
            float band=.62+.29*step(.41,lum)+.32*step(.69,lum);
            float lightness=mix(abs(dot(n,light)),.64,.5);
            diffuse=.45+.21*step(.45,lightness)+.18*step(.71,lightness);
            c*=mix(band,.57+lum,.35);
            if(leaf.b>.32)c=leaf.b>.71?vec3(1.,.97,.78):vec3(1.,.61,.12);
        }else if(kind==1){
            c=texture(turf,(p+vec2(48,72))/256.).rgb;
            float grit=texture(detail,p/16.).b;
            float rough=texture(detail,p/37.).b;
            float amount=1.-smoothstep(.055,.4,fwidth(p.x)+fwidth(p.y));
            c*=1.+(.68*(grit-.5)*amount+.39*(rough-.5));
            // Soot darkens the turf in place even after the smoke drifts off.
            for(int i=0;i<11;i++){
                vec4 hit=marks[i];
                vec2 d=p-hit.xy;
                if(hit.z<0.||hit.z>10.||dot(d,d)>44.)continue;
                float r=length(d)+1.5*rough+.9*grit;
                float burn=(1.-smoothstep(3.,6.,r))*(1.-smoothstep(5.,10.,hit.z));
                c=mix(c,vec3(.19,.12,.083)*(.59+grit),burn);
            }
        }else{
            // Bark fibres follow the trunk. Staggered courses wrap around
            // the gate towers and pick up grit and moss near the footing.
            vec2 wall=vec2(abs(n.z)>abs(n.x)?world.x:world.z,world.y);
            vec2 plane=abs(n.y)>.68?p:wall;
            float grit=texture(detail,plane/13.).b;
            float stain=texture(detail,plane/52.).b;
            if(kind==6){
                c*=.64+.61*texture(detail,wall*vec2(.095,.012)).b;
            }else if(world.z < -11. && c.r>.36 && abs(n.y)<.68){
                vec2 block=wall/vec2(3.1,1.42);
                block.x+=.5*mod(floor(block.y),2.);
                vec2 edge=abs(fract(block)-.5);
                float seam=smoothstep(.424,.5,max(edge.x,edge.y)+.07*(grit-.5));
                float rock=texture(detail,(floor(block)+.5)/256.).r;
                c*=.88+.29*rock-.36*seam;
            }
            c*=.65+.43*grit+.29*stain;
            c=mix(c,vec3(.29,.36,.15),.62*(1.-smoothstep(.5,2.4,world.y+stain)));
        }
        c*=vec3(.49,.58,.76)+sun*vec3(.83,.57,.29)*diffuse;
        float fog=smoothstep(29.,155.,length(view)-eye.w);
        c=mix(c,vec3(.69,.78,.83),fog*.91);
        color=vec4(c,1.);
    }
    """);

let DEPTH = embed_shader("frag", """
    #version 450
    layout(location=1) in vec4 paint;
    layout(location=3) in vec2 leafUV;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D leaves;
    void main(){
        if(paint.w>1.5&&paint.w<5.5&&texture(leaves,leafUV).g<.48)discard;
        color=vec4(0);
    }
    """);

// One quad per fighter. Keep the card upright for both the eye and the sun.
// The depth buffer resolves overlapping files and the gaps between plumes.
let CARD = embed_shader("vert", """
    #version 450
    layout(set=1,binding=0) uniform Cards {
        mat4 vp; vec4 side; vec4 roots[64]; vec4 poses[64];
    };
    layout(location=0) out vec2 uv;
    void main(){
        int i=gl_VertexIndex/6,k=gl_VertexIndex%6;
        vec2 st=vec2(k==1||k==2||k==4?1:0,k==2||k==4||k==5?0:1);
        vec4 root=roots[i], pose=poses[i];
        uv=(pose.xy+st)/vec2(32,54);
        vec3 p=root.xyz;
        if(side.w==0.) {
            // Contact shade beneath each pair of boots, on the ground plane.
            uv=st*2.-1.;
            p.xz+=uv*2.15;
            p.y=.045;
        }else if(pose.w<0.) {
            p.xz+=vec2(.6-st.y,st.x-.5)*root.w;
        }else{
            p+=side.xyz*(st.x-pose.z)*side.w;
            p.y+=(pose.w-st.y)*root.w;
        }
        gl_Position=vp*vec4(p,1.);
    }
    """);

let CONTACT = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    void main(){
        float fade=max(0.,1.-dot(uv,uv));
        color=vec4(.085,.074,.09,.55*fade*fade);
    }
    """);

let CLOTH = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D sheet;
    void main(){
        // Filter just the texel boundaries. Thin details stay visible at
        // a distance and the centres of magnified pixels stay sharp.
        vec2 size=vec2(textureSize(sheet,0));
        vec2 p=uv*size;
        vec2 edge=floor(p+.5);
        vec2 q=clamp((p-edge)/max(.7*fwidth(p),vec2(.001)),-.5,.5);
        vec4 c=texture(sheet,(edge+q)/size);
        if(c.a<.5)discard;
        color=vec4(c.rgb,1.);
    }
    """);

// A screen-space checker stays pixel-sized as the camera moves. Keep the
// heraldry visible through the gaps without adding shadows to the meadow.
let GHOST = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D sheet;
    void main(){
        vec2 texel=1./vec2(textureSize(sheet,0));
        vec4 c=texture(sheet,uv);
        ivec2 pixel=ivec2(gl_FragCoord.xy);
        if(c.a<.45 || ((pixel.x+pixel.y)&1)!=0)discard;
        // A pale rim keeps helmets, shields and boots legible over grass.
        float rim=1.-min(min(texture(sheet,uv+vec2(texel.x,0)).a,
                            texture(sheet,uv-vec2(texel.x,0)).a),
                        min(texture(sheet,uv+vec2(0,texel.y)).a,
                            texture(sheet,uv-vec2(0,texel.y)).a));
        vec3 cloth=clamp(1.6*c.rgb-.12,0.,1.);
        color=vec4(mix(cloth,vec3(.85,.98,1.),.14+.72*rim),.82);
    }
    """);

struct View { vp: gfx::mat4, sun: gfx::mat4, wind: float4 }
struct Light { eye: float4, marks: float4[11] }
struct Cards { vp: gfx::mat4, side: float4, roots: float4[64], poses: float4[64] }
var landscape = gfx::Pipeline { 0 };
var shadows = gfx::Pipeline { 0 };
var infantry = gfx::Pipeline { 0 };
var ghosts = gfx::Pipeline { 0 };
var contact = gfx::Pipeline { 0 };
var ground = gfx::Buffer { 0 };
var index = gfx::Buffer { 0 };
var count = 0;
var atlas = gfx::Texture { 0 };
var leaves = gfx::Texture {0};
var turf = gfx::Texture { 0 };
var shade = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var filter = gfx::Sampler { 0 };
let ZERO = float4 { 0,0,0,0 };

// Positions come from the replay clock and the impact ID. A seek or a paused
// orbit gets the same tumbling clods, cinders and fragments as live playback.
let BURST = embed_shader("vert", """
    #version 450
    layout(set=1,binding=0) uniform Event { mat4 vp; vec4 impact; };
    layout(location=0) out vec3 tint;
    layout(location=1) out vec3 normal;
    float hash(float k) {
        vec3 p=fract(vec3(k)*vec3(.1031,.1030,.0973));
        p+=dot(p,p.yzx+33.33);
        return fract((p.x+p.y)*p.z);
    }
    mat2 turn(float a){return mat2(cos(a),sin(a),-sin(a),cos(a));}
    void main(){
        float t=impact.z;
        // The incoming sphere has twelve longitude and eight latitude bands.
        int id=gl_VertexIndex/24;
        if(t<0.)id=max(0,id-23);
        int k=gl_VertexIndex%24;
        float seed=float(id)+impact.w*127.;
        float u=hash(seed),v=hash(seed+38.5),w=hash(seed+6.1);
        vec3 p=vec3(impact.x,.7,impact.y);
        // Eight triangular faces. Stretch the ember geometry along its motion.
        vec3 signs=vec3((k/3)%2,(k/6)%2,k/12)*2.-1.;
        vec3 q=signs*vec3(k%3==0,k%3==1,k%3==2);
        normal=normalize(signs);
        if(t<0.){
            // A rounded silhouette and a short wake of hot flecks.
            float lag=id==0 ? 0. : .14*u;
            float a=(lag-t)/.7;
            p+=vec3(34.*a,9.*a+57.*a*a,-13.*a);
            if(id==0){
                int cell=gl_VertexIndex/6, corner=k%6;
                float longitude=(float(cell%12)+(corner==1||corner==2||corner==4?1.:0.))*.5235988;
                float latitude=(float(cell/12)+(corner==2||corner==4||corner==5?1.:0.))*.3926991-1.5707963;
                normal=vec3(cos(longitude)*cos(latitude),sin(latitude),sin(longitude)*cos(latitude));
                q=normal*.92;
                tint=vec3(.19,.16,.17);
            }else{
                p+=vec3(v-.5,w-.5,hash(seed+4.)-.5)*(1.+2.*u);
                q*=.24*(1.-u);
                tint=vec3(1.7,.48+.55*v,.08);
            }
        }else{
            float angle=6.2831853*u;
            vec3 outward=vec3(cos(angle),0,sin(angle));
            bool hot=id>=42;
            float speed=(hot?42.:23.)*(.25+.75*v);
            float lift=(hot?39.:27.)*(.25+.75*w);
            float life=hot?.38+.59*w:1.55+.48*v;
            float age=max(0.,t-.075*hash(seed+21.));
            float air=2.*lift/62.;
            float bounce=max(0.,age-air);
            float h=age*(lift-31.*age);
            if(bounce>0.)h=max(0.,bounce*(lift*.31-31.*bounce));
            float travel=min(age,air)+.32*min(bounce,.31*air);
            p+=outward*speed*travel;
            p.y=.21+max(0.,h);
            float fade=1.-smoothstep(life*.65,life,age);
            if(hot){
                vec3 axis=normalize(outward*speed+vec3(0,lift-62.*age,0));
                vec3 side=vec3(-outward.z,0,outward.x);
                q=(axis*q.y*(.55+1.6*v)+side*q.x*.17+cross(side,axis)*q.z*.17)*fade;
                tint=mix(vec3(1.7,.28,.015),vec3(2.,1.5,.57),fade*w);
            }else{
                q*=vec3(.36,.58,.41)*(.4+hash(seed+8.)*1.26)*fade;
                mat2 spin=turn(angle+travel*(5.+11.*v));
                q.xy=spin*q.xy; normal.xy=spin*normal.xy;
                q.xz=turn(angle)*q.xz; normal.xz=turn(angle)*normal.xz;
                tint=mix(vec3(.16,.095,.075),vec3(.53,.32,.16),v);
                tint+=vec3(1.,.26,.04)*max(0.,1.-age*3.);
            }
        }
        gl_Position=vp*vec4(p+q,1.);
    }
    """);

let CINDER = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 tint;
    layout(location=1) in vec3 normal;
    layout(location=0) out vec4 color;
    void main(){
        float light=max(0.,dot(normalize(normal),normalize(vec3(-.84,1.,-.51))));
        vec3 c=tint*(.55+light)+.52*pow(light,14.);
        color=vec4(tint.r>1.5?tint:c,1.);
    }
    """);

// Integrate only the part of each smoke volume in front of the nearest
// opaque surface. RG packs two adjacent slices of seamless 3D noise.
let PLUME = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D scene;
    layout(set=2,binding=1) uniform sampler2D depth;
    layout(set=2,binding=2) uniform sampler2D grain;
    layout(set=3,binding=0) uniform Atmosphere {
        vec4 eye; vec4 right; vec4 up; vec4 forward; vec4 clouds[2];
    };
    float noise3(vec3 p){
        vec3 b=floor(p),f=fract(p);
        f=f*f*(3.-2.*f);
        vec2 st=b.xy+vec2(37.,17.)*b.z+f.xy;
        vec2 pair=textureLod(grain,(st+.5)/256.,0.).rg;
        return mix(pair.x,pair.y,f.z);
    }
    vec3 volume(vec3 c,vec3 ray,float limit,vec4 hit) {
        float t=hit.z;
        vec3 origin=vec3(hit.x,.7,hit.y);
        vec3 p=eye.xyz+ray*limit;
        vec3 diff=p-origin;
        float d2=dot(diff,diff);
        // A brief flash lights the troops, ground and nearby cover.
        c+=vec3(1.7,.69,.16)*exp(-t*7.-d2*.007);
        float rise=1.+8.*t;
        vec3 center=origin+vec3(t*t*1.4,rise,-t);
        // Project the drifting column along the sun direction onto the scene.
        vec2 shade=p.xz-center.xz-vec2(.84,.51)*(center.y-p.y);
        float shadow=exp(-dot(shade,shade)*.021)*smoothstep(.15,.55,t)*(1.-smoothstep(.8,2.38,t));
        c*=1.-.33*shadow*step(p.y,center.y);
        vec3 delta=center-eye.xyz;
        float along=dot(delta,ray);
        float radius=5.+min(10.,t*13.);
        float disc=radius*radius-dot(delta,delta)+along*along;
        if(disc<=0.)return c;
        float halfSpan=sqrt(disc);
        float front=max(0.,along-halfSpan),back=min(limit,along+halfSpan);
        if(back<=front)return c;
        float stride=(back-front)/32.;
        float trans=1.;
        vec3 light=vec3(0);
        float billow=1.-exp(-t*7.);
        float heat=1.-smoothstep(.07,.6,t);
        float opacity=1.-smoothstep(.7,2.38,t);
        float jitter=fract(52.982*fract(dot(gl_FragCoord.xy,vec2(.06711,.005837))));
        for(int i=0;i<32;i++){
            vec3 at=eye.xyz+ray*(front+(float(i)+jitter)*stride);
            vec3 r=at-center;
            float blob=length(r*vec3(1.,.78,1.))/(1.75+4.4*billow+1.45*t);
            float ring=length(vec2(length(at.xz-origin.xz)-13.*billow,at.y*1.9))/(2.+3.*billow);
            if(min(blob,ring)>1.45 || at.y<0.)continue;
            vec3 q=r*.34+vec3(hit.w*3.,-t*3.,t*.6);
            float f=.57*noise3(q)+.29*noise3(q*2.35)+.14*noise3(q*5.7);
            float core=1.-blob+(f-.51)*1.62;
            float dust=max(0.,1.-ring+(f-.5)*1.5)*billow*max(0.,1.-t*1.42);
            float density=max(0.,core)*opacity;
            if(density+dust<.005)continue;
            float flame=smoothstep(.22,.74,core+.14*f)*heat;
            float lit=clamp(.49+.36*dot(normalize(r),vec3(-.64,.72,-.3))+.65*(f-.5),0.,1.);
            vec3 soot=mix(vec3(.115,.089,.092),vec3(.69,.61,.49),lit);
            soot=mix(soot,vec3(.73,.55,.34),dust/(dust+density+.001));
            vec3 fire=mix(vec3(1.6,.24,.013),vec3(2.5,1.87,.69),smoothstep(.24,.79,flame));
            vec3 source=soot+fire*flame+vec3(.58,.14,.012)*heat*max(0.,1.-blob);
            float absorb=1.-exp(-stride*(density*1.5+dust*.42));
            light+=trans*source*absorb;
            trans*=1.-absorb;
            if(trans<.018)break;
        }
        return c*trans+light;
    }
    void main(){
        vec3 c=texture(scene,uv).rgb;
        vec2 offset=(uv-vec2(.5))*vec2(160.,-100.);
        vec3 ray=normalize(forward.xyz*eye.w+right.xyz*offset.x+up.xyz*offset.y);
        float z=texture(depth,uv).r;
        float limit=600./(600.-599.*z)/dot(ray,forward.xyz);
        c=volume(c,ray,limit,clouds[0]);
        if(clouds[1].z>=0.)c=volume(c,ray,limit,clouds[1]);
        color=vec4(c,1.);
    }
    """);

struct Event { vp: gfx::mat4, impact: float4 }
struct Atmosphere { eye: float4, right: float4, up: float4, forward: float4, clouds: float4[2] }
var marks = [ZERO;11];
var particles = gfx::Pipeline {0};
var plume = gfx::Pipeline {0};
var picture = gfx::Texture {0};
var depth = gfx::Texture {0};
var grain = gfx::Texture {0};
var repeat = gfx::Sampler {0};
var nearest = gfx::Sampler {0};

// The replay has at most two simultaneous plumes. Composite the farther
// one first, using their drifting centres to determine the viewing order.
fn prepare_impacts(t: f64, dir: float3) -> float4[2] {
    var clouds = [float4 {0,0,-1,0};2];
    var far = -1.0e9;
    for k in shot_count() {
        let age = t-shot_time(k);
        let m = men[shot_reg(k)*PER+shot_man(k)];
        marks[k] = float4 {m.x as f32,m.y as f32,age as f32,k as f32};
        if age < 0 || age >= 2.38 { continue; }
        let z = -(dir.x*(m.x+1.4*age*age)+dir.y*(1.7+8*age)+dir.z*(m.y-age));
        if z > far {
            clouds[1] = clouds[0];
            clouds[0] = marks[k];
            far = z;
        } else {
            clouds[1] = marks[k];
        }
    }
    return clouds;
}

fn debris(vp: gfx::mat4, sun_pass: bool) {
    for mark in marks {
        if mark.z < -0.7 || mark.z > 2.04 { continue; }
        gfx::bind(particles);
        gfx::uniforms(gfx::VERTEX,0,Event {vp,mark});
        // Only solid fragments and the incoming ball cast shadows.
        let solid = if mark.z < 0 { 576 } else { 42*24 };
        let embers = if mark.z < 0 { 18*24 } else { 72*24 };
        gfx::draw(solid+(if sun_pass { 0 } else { embers }));
    }
}

fn load() -> bool {
    if count > 0 { return true; }
    let file = "meshes/marchfield.bin";
    let size = mesh_size(file);
    let grass = art_ready("meshes/marchfield.png");
    let cast = art_ready("meshes/regiment.png");
    let detail = art_ready("meshes/march-noise.png");
    let foliage = art_ready("meshes/march-leaves.png");
    if size < 4 || !foliage || !detail || !grass || !cast || !gpu_ready() { return false; }
    var data: u8[>..] = [];
    data.resize(size, 0);
    read_mesh(file, data[..]);
    let n, _ = binary::read_u32le(data[..], 0);
    let at = 4+12*(n as i64);
    ground = gfx::vertex_buffer(data[4..at]);
    index = gfx::index_buffer(data[at..size]);
    var formats: u8[16] = [0;16];
    for i in 3 { formats[i] = gfx::VERTEX_UBYTE4_NORM; }
    let solid = gfx::PipelineDesc { depth_test: true, depth_write: true, formats: formats, .. };
    landscape = gfx::pipeline(FIELD, MEADOW, solid);
    shadows = gfx::pipeline(FIELD, DEPTH, solid);
    infantry = gfx::pipeline(CARD, CLOTH, gfx::PipelineDesc { depth_test: true, depth_write: true, .. });
    let translucent = gfx::PipelineDesc { depth_test: true, depth_write: false, blend: gfx::BLEND_ALPHA, .. };
    contact = gfx::pipeline(CARD, CONTACT, translucent);
    ghosts = gfx::pipeline(CARD, GHOST, translucent);
    if landscape.id == 0 || shadows.id == 0 || infantry.id == 0 || contact.id == 0 || ghosts.id == 0 { gpu_complain(); return false; }
    plume = screen_shader(PLUME);
    particles = gfx::pipeline(BURST,CINDER,gfx::PipelineDesc { depth_test: true, depth_write: true, .. });
    if plume.id == 0 || particles.id == 0 { gpu_complain(); return false; }
    picture = gfx::texture2d(960,600,gfx::RGBA8,gfx::SAMPLED|gfx::COLOR_TARGET);
    depth = gfx::depth_target(960,600);
    nearest = gfx::sampler(gfx::NEAREST,gfx::CLAMP);
    repeat = gfx::sampler(gfx::LINEAR,gfx::REPEAT);
    grain = gfx::texture2d(256,256);
    if !gpu_upload_art(grain.id,"meshes/march-noise.png") { return false; }
    leaves = gfx::texture2d(512,512);
    if !gpu_upload_art(leaves.id,"meshes/march-leaves.png") { return false; }
    atlas = gfx::texture2d(1536,2592);
    turf = gfx::texture2d(1024,1024);
    if !gpu_upload_art(atlas.id,"meshes/regiment.png") || !gpu_upload_art(turf.id,"meshes/marchfield.png") { return false; }
    shade = gfx::depth_target(1536,1536);
    linear = gfx::sampler(gfx::LINEAR,gfx::CLAMP);
    filter = gfx::shadow_sampler();
    count = (size-at)/2;
    return true;
}

fn terrain(view: View) {
    gfx::uniforms(gfx::VERTEX,0,view);
    gfx::bind_vertex_buffer(ground);
    gfx::bind_index_buffer(index,2,0);
    gfx::draw_indexed(count);
}

// The drag and the committed order share exactly the same projected ranks.
fn order_preview() -> Order {
    if selected < 0 { return NO_ORDER; }
    if dragging && draft.active { return draft; }
    let x,y = centre(selected);
    var order = orders[selected];
    if hypot(order.x-x,order.y-y) < 0.1 && abs(angle_delta(regs[selected].h,order.h)) < 0.01 {
        order.active = false;
    }
    return order;
}

fn destination(order: Order) -> Regiment {
    let depth = depth_of(selected);
    var goal = regs[selected];
    goal.h = order.h;
    goal.x = order.x+depth*cos(order.h);
    goal.y = order.y+depth*sin(order.h);
    return goal;
}

// Choose the viewing angle separately for the sun and the eye so
// rotating the camera never rotates the soldiers' shadows.
fn draw_cards(t: f64, vp: gfx::mat4, side: float4, eye: float3, sun_pass: bool, order: Order = NO_ORDER) {
    let preview = order.active;
    let goal = if preview { destination(order) } else { regs[0] };
    var cards = Cards {vp,side,[ZERO;64],[ZERO;64]};
    let total = if preview { PER } else { 60 };
    var n = total;
    for j in total {
        let i = if preview { selected*PER+j } else { j };
        var m = men[i];
        let r = i/PER;
        if preview {
            if !m.alive { continue; }
            m.x = slot_x(goal,m);
            m.y = slot_y(goal,m);
            m.face = goal.h;
        } else if !m.alive {
            cards.roots[j] = float4 {m.x as f32,0.09,m.y as f32,CARD_SIZE as f32};
            cards.poses[j] = float4 {3,(r*18+10) as f32,0,-1};
            continue;
        }
        // Face 0 points right. Face 4 looks directly at the eye.
        let toward = if sun_pass { atan2(eye.z,eye.x) } else { atan2(eye.z-m.y,eye.x-m.x) };
        let col = floor(4+angle_delta(toward,m.face)*16/(2*PI)+16.5)%16;
        let frame = floor(m.phase*8/(2*PI))%8;
        // Left half: ordinary march and bearer. Right: high step and long stride.
        let planted = !m.bearer && m.vx*m.vx+m.vy*m.vy < STEP_SPEED*STEP_SPEED;
        let cycle = if m.bearer || m.gait > 0 { 8 } else { 0 };
        var view = col+(if planted || m.gait != 0 { 16 } else { 0 });
        var row = r*18+(if planted { 16 } else { cycle+frame });
        if preview || m.guarding {
            view = col+(if m.bearer { 16 } else { 0 });
            row = r*18+17;
        }
        let height = CARD_SIZE * (0.96 + 0.02*((i*7)%5));
        cards.roots[j] = float4 {m.x as f32,0,m.y as f32,height as f32};
        cards.poses[j] = float4 {view as f32,row as f32,0.5,0.90};
        if m.bearer {
            let hand = -5*sin(col*PI/8);
            let flutter = floor(t*12+r*2)%8;
            cards.roots[n] = float4 {m.x as f32,GRIP as f32,m.y as f32,STANDARD_HEIGHT as f32};
            cards.poses[n] = float4 {flutter as f32,(r*18+16) as f32,((7-hand)/48) as f32,1};
            n += 1;
        }
    }
    if !sun_pass && !preview {
        cards.side = ZERO;
        gfx::bind(contact);
        gfx::uniforms(gfx::VERTEX,0,cards);
        gfx::draw(60*6);
        cards.side = side;
    }
    gfx::bind(if preview { ghosts } else { infantry });
    gfx::uniforms(gfx::VERTEX,0,cards);
    gfx::bind_texture(gfx::FRAGMENT,0,atlas,linear);
    gfx::draw(n*6);
}

fn render(t: f64, preview: Order) {
    let up = float3 {0,1,0};
    let center = float3 {cx as f32,focus as f32,cz as f32};
    let dir = float3 {(cos(pitch)*sin(yaw)) as f32,sin(pitch) as f32,(cos(pitch)*cos(yaw)) as f32};
    let eye = center+dir*(distance as f32);
    let view = gfx::look_at(eye,center,up);
    let vp = gfx::mul(gfx::perspective((2*atan(50/LENS)) as f32,1.6,1,600),view);
    let field = float3 {80,0,54};
    let light = float3 {-126,150,-76.5};
    let sun = gfx::mul(gfx::ortho(-124,124,-124,124,1,490),gfx::look_at(field+light,field,up));
    let clouds = prepare_impacts(t,dir);
    let smoke = clouds[0].z >= 0;
    gfx::begin_pass(gfx::Texture {0},shade,ZERO);
    gfx::bind(shadows);
    let wind = float4 {t as f32,0,0,0};
    gfx::bind_texture(gfx::FRAGMENT,0,leaves,linear);
    terrain(View {sun,sun,wind});
    draw_cards(t,sun,float4 {-0.519,0,0.855,CARD_SIZE as f32},light,true);
    debris(sun,true);
    gfx::end_pass();

    let sky = float4 {0.69,0.78,0.83,1};
    if smoke { gfx::begin_pass(picture,depth,sky); } else { gfx::begin_screen(sky); }
    gfx::bind(landscape);
    gfx::uniforms(gfx::FRAGMENT,0,Light {float4 {eye.x,eye.y,eye.z,distance as f32},marks});
    gfx::bind_texture(gfx::FRAGMENT,0,shade,filter);
    gfx::bind_texture(gfx::FRAGMENT,1,turf,linear);
    gfx::bind_texture(gfx::FRAGMENT,2,leaves,linear);
    gfx::bind_texture(gfx::FRAGMENT,3,grain,repeat);
    terrain(View {vp,sun,wind});
    let side = float4 {cos(yaw) as f32,0,(-sin(yaw)) as f32,CARD_SIZE as f32};
    draw_cards(t,vp,side,eye,false);
    debris(vp,false);
    if preview.active { draw_cards(t,vp,side,eye,false,preview); }
    gfx::end_pass();
    if smoke {
        let across = float3 {cos(yaw) as f32,0,(-sin(yaw)) as f32};
        let vertical = cross(dir,across);
        let air = Atmosphere {float4 {eye.x,eye.y,eye.z,LENS as f32},
            float4 {across.x,0,across.z,0},float4 {vertical.x,vertical.y,vertical.z,0},
            float4 {-dir.x,-dir.y,-dir.z,0},clouds};
        gfx::begin_screen(sky);
        gfx::bind(plume);
        gfx::uniforms(gfx::FRAGMENT,0,air);
        gfx::bind_texture(gfx::FRAGMENT,0,picture,nearest);
        gfx::bind_texture(gfx::FRAGMENT,1,depth,nearest);
        gfx::bind_texture(gfx::FRAGMENT,2,grain,repeat);
        gfx::draw(3);
        gfx::end_pass();
    }
    gpu_present();
}

fn show_slots() {
    for r in 3 {
        let g = regs[r];
        for i in PER {
            let m = men[r*PER+i];
            if !m.alive { continue; }
            let x, y, size = project(slot_x(g,m),slot_y(g,m));
            let mx, my, _ = project(m.x,m.y);
            if hypot(mx-x,my-y) > size {
                line_w(mx,my,x,y,colour_hi(r),0.55,0.9,0.7);
            }
            ell(x,y,1.3*size,0.7*size,"#241934");
            ell(x,y,0.95*size,0.45*size,"#fff9c5");
        }
        if g.wheeling {
            let x, y, size = project(g.px,g.py);
            ring_w(x,y,2.2*size,"#ffe26a",0.7);
        }
    }
}

fn show_order(r: i64, preview: Order) {
    // Mark the selected standard, leaving the marching sprites unobstructed.
    let m = men[r*PER+2];
    let bx, by, _ = project(m.x,m.y,GRIP+STANDARD_HEIGHT);
    let top = max(by-4.5,0.5);
    tri(bx-3,top,bx+3,top,bx,top+3.8,INK);
    tri(bx-2.6,top+0.2,bx+2.6,top+0.2,bx,top+3.2,"#fff4aa");
    tri(bx-1.6,top+0.6,bx+1.6,top+0.6,bx,top+2.4,colour(r));

    if !preview.active { return; }
    let goal = destination(preview);
    let x,y = centre(r);
    let sx, sy, _ = project(x,y);
    let tx, ty, _ = project(preview.x,preview.y);
    line_w(sx,sy,tx,ty,INK,0.48,1.3,1.2);
    line_w(sx,sy,tx,ty,"#fff4aa",0.24,1.3,1.2);

    // Give the chevron clearance above the helmets when facing away.
    let reach = 7+max(0,-sin(goal.h+yaw))*13;
    let ax, ay, _ = project(goal.x+reach*cos(goal.h),goal.y+reach*sin(goal.h));
    for i in 2 {
        let side = if i == 0 { -4.0 } else { 4.0 };
        let ex, ey, _ = project(goal.x+(reach-4)*cos(goal.h)-side*sin(goal.h),goal.y+(reach-4)*sin(goal.h)+side*cos(goal.h));
        line_w(ax,ay,ex,ey,INK,1.28);
        line_w(ax,ay,ex,ey,"#fff4aa",0.72);
    }
}

export "regiment-formation" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !load() { return; }
    let chase = toggle("chase");
    let files = clamp(number_control("files",5),3,8) as i64;
    let follow = toggle("follow");
    let angle = number_control("orbit",0);
    let sim = time % LOOP;
    let which = floor(time / LOOP) as i64;
    let target = floor(sim * 30) as i64;
    if tick < 0 || target < tick || which != loop_no {
        initialize(files,loop_no >= 0 && which == loop_no+1);
        loop_no = which;
    }
    while tick < target { step(chase,files); }
    // Keep the ground fixed under the pointer throughout a gesture.
    if !dragging { camera(follow,angle); }
    command(px,py,hover);
    let preview = order_preview();
    render(sim,preview);
    if toggle("slots") { show_slots(); }
    if selected >= 0 { show_order(selected,preview); }
}
