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

// Each 48-pixel card carries a 32-pixel figure. One full pace moves
// the body four times the six-pixel reach of the planted foot.
let CARD_SIZE = 10.0;
let PACE = CARD_SIZE * 24/48;
let STANDARD_HEIGHT = 12.5;
let GRIP = CARD_SIZE * 17/48;

// The regiment is the only thing that is ordered about.
struct Regiment { x: f64, y: f64, h: f64, wp: i64, wheeling: bool, about: bool, px: f64, py: f64 }
// A soldier only knows his slot: which rank, and how far from the centre line.
struct Man { x: f64, y: f64, vx: f64, vy: f64, rank: i64, lat: f64, phase: f64, face: f64, alive: bool, bearer: bool }
struct Mark { x: f64, y: f64, tick: i64 }

var regs: Regiment[3] = [Regiment { x: 0.0, y: 0.0, h: 0.0, wp: 0, wheeling: false, about: false, px: 0.0, py: 0.0 }; 3];
var men: Man[60] = [Man { x: 0.0, y: 0.0, vx: 0.0, vy: 0.0, rank: 0, lat: 0.0, phase: 0.0, face: 0.0, alive: true, bearer: false }; 60];
var puffs: Mark[8] = [Mark { x: 0.0, y: 0.0, tick: -1000 }; 8];
var puff_n = 0;
var tick = -1;
var loop_no = -1;
var files_now = 0;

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

// Tighten very wide or deep formations so they clear the neighbouring lane.
fn set_width(files: i64) {
    files_now = files;
    spacing = 4.8 - 0.25*abs(files-5);
}

fn initialize(files: i64) {
    set_width(files);
    for r in 3 {
        regs[r] = Regiment { x: wp_x(r, 0), y: wp_y(r, 0), h: 0.0, wp: 0, wheeling: false, about: false, px: 0.0, py: 0.0 };
        if r == 0 { regs[r].x -= 6; }
        if r == 1 { regs[r].x += 6; regs[r].h = PI; }
        if r == 2 { regs[r].y = 68; regs[r].h = PI / 2; }
        for i in PER {
            men[r * PER + i] = Man { x: 0.0, y: 0.0, vx: 0.0, vy: 0.0, rank: 0, lat: i as f64, phase: i * 1.7 + r, face: regs[r].h, alive: true, bearer: i == 2 };
        }
        assign(r, files);
        for i in PER {
            var m = men[r * PER + i];
            m.x = slot_x(regs[r], m);
            m.y = slot_y(regs[r], m);
            men[r * PER + i] = m;
        }
    }
    for i in 8 { puffs[i].tick = -1000; }
    puff_n = 0;
    tick = 0;
}

// A soldier falls. Everyone behind him in the same file steps up one rank.
fn fall(r: i64, i: i64) {
    var m = men[r * PER + i];
    if !m.alive { return; }
    m.alive = false;
    men[r * PER + i] = m;
    puffs[puff_n % 8] = Mark { x: m.x, y: m.y, tick: tick };
    puff_n += 1;
    for j in PER {
        var o = men[r * PER + j];
        if o.alive && abs(o.lat - m.lat) < 0.01 && o.rank > m.rank {
            o.rank = o.rank - 1;
            men[r * PER + j] = o;
        }
    }
}

// Orders only ever move the regiment: wheel, march or about-face.
fn move_regiment(r: i64, files: i64, ordered: i64, gx: f64, gy: f64) {
    var g = regs[r];
    let hovered = r == ordered;
    var tx = wp_x(r, g.wp);
    var ty = wp_y(r, g.wp);
    if hovered { tx = gx; ty = gy; }
    if !hovered && hypot(tx - g.x, ty - g.y) < 3.0 {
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
    for i in PER {
        var m = men[r * PER + i];
        if !m.alive { continue; }
        let goal_x = slot_x(g, m);
        let goal_y = slot_y(g, m);
        if chase {
            // Each man aims for his slot, a little unsteadily, at a capped speed, with some lag.
            let jx = 0.35 * sin(t * 3.1 + i * 1.9 + r);
            let jy = 0.35 * sin(t * 2.3 + i * 2.7 + r * 2);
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
        let speed = hypot(m.vx, m.vy);
        // He faces the way he walks; when standing still he faces as the regiment does.
        var look = g.h;
        if chase && speed > 2.5 { look = atan2(m.vy, m.vx); }
        m.face = m.face + angle_delta(m.face, look) * min(1.0, 8.0 * DT);
        let stride = if speed < 1.0 { 0.0 } else { speed };
        m.phase = m.phase + stride * DT * 2 * PI / PACE;
        men[r * PER + i] = m;
    }
}

fn step(chase: bool, files: i64, hover: bool, gx: f64, gy: f64) {
    tick += 1;
    let t = tick * DT;
    if files != files_now {
        set_width(files);
        for r in 3 { assign(r, files); }
    }
    for k in shot_count() {
        if floor(shot_time(k) * 30 + 0.5) as i64 == tick { fall(shot_reg(k), shot_man(k)); }
    }
    let ordered = if hover { nearest_regiment(gx, gy) } else { -1 };
    for r in 3 {
        move_regiment(r, files, ordered, gx, gy);
        move_men(r, chase, t);
    }
}

fn nearest_regiment(x: f64, z: f64) -> i64 {
    var near = 0;
    var best = 1.0e9;
    for r in 3 {
        let d = hypot(regs[r].x - x, regs[r].y - z);
        if d < best { best = d; near = r; }
    }
    return near;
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
        let g = regs[2];
        let back = (ranks_of(2)-1)*spacing*0.5;
        cx = g.x - cos(g.h)*back;
        cz = g.y - sin(g.h)*back;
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

// Intersect the pointer ray with the parade ground. The terrain rises
// beyond the drill area, so keep orders inside the meadow.
fn pick(x: f64, y: f64) -> f64, f64 {
    let v = (y-50)/LENS;
    let along = (v*(distance+focus*sin(pitch))-focus*cos(pitch)) / max(0.01, sin(pitch)+v*cos(pitch));
    let across = (x-80)*(distance-along*cos(pitch)+focus*sin(pitch))/LENS;
    return clamp(cx+across*cos(yaw)+along*sin(yaw),10,150),
           clamp(cz-across*sin(yaw)+along*cos(yaw),6,103);
}

fn project(x: f64, z: f64, height: f64 = 0.0) -> f64, f64, f64 {
    let across = (x-cx)*cos(yaw)-(z-cz)*sin(yaw);
    let along = (x-cx)*sin(yaw)+(z-cz)*cos(yaw);
    let size = LENS/max(1.0,distance-along*cos(pitch)-(height-focus)*sin(pitch));
    return 80+across*size, 50+(along*sin(pitch)-(height-focus)*cos(pitch))*size, size;
}

// The mesh from scripts/marchfield.py uses two bytes per coordinate.
// A second view from the sun puts the trees and soldiers in one shadow map.
let FIELD = embed_shader("vert", """
    #version 450
    layout(location=0) in vec4 hi;
    layout(location=1) in vec4 lo;
    layout(location=2) in vec4 dye;
    layout(set=1,binding=0) uniform View { mat4 vp; mat4 sun; };
    layout(location=0) out vec3 world;
    layout(location=1) out vec4 paint;
    layout(location=2) out vec3 shade;
    void main() {
        world=(hi.xyz*256.+lo.xyz)*2.55-256.;
        paint=vec4(dye.rgb,hi.a*255.);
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
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2DShadow shadows;
    layout(set=2,binding=1) uniform sampler2D turf;
    layout(set=3,binding=0) uniform Light { vec4 eye; };
    void main(){
        vec3 n=normalize(cross(dFdx(world),dFdy(world)));
        vec3 view=eye.xyz-world;
        if(dot(n,view)<0.)n=-n;
        vec3 light=normalize(vec3(-.84,1.,-.51));
        float sun=texture(shadows,shade-vec3(0,0,.0007));
        if(any(greaterThan(abs(shade.xy-.5),vec2(.497))))sun=1.;
        vec3 c=paint.rgb;
        if(paint.a>.5)c=texture(turf,(world.xz+vec2(48,72))/256.).rgb;
        float diffuse=max(0.,dot(light,n));
        c*=vec3(.49,.58,.76)+sun*vec3(.83,.57,.29)*diffuse;
        float fog=smoothstep(20.,147.,length(view)-eye.w);
        c=mix(c,vec3(.69,.78,.83),fog*.94);
        color=vec4(c,1.);
    }
    """);

let DEPTH = embed_shader("frag", """
    #version 450
    layout(location=0) out vec4 color;
    void main(){color=vec4(0);}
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
        uv=(pose.xy+st)/vec2(16,51);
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

struct View { vp: gfx::mat4, sun: gfx::mat4 }
struct Cards { vp: gfx::mat4, side: float4, roots: float4[64], poses: float4[64] }
var landscape = gfx::Pipeline { 0 };
var shadows = gfx::Pipeline { 0 };
var infantry = gfx::Pipeline { 0 };
var contact = gfx::Pipeline { 0 };
var ground = gfx::Buffer { 0 };
var index = gfx::Buffer { 0 };
var count = 0;
var atlas = gfx::Texture { 0 };
var turf = gfx::Texture { 0 };
var shade = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var filter = gfx::Sampler { 0 };
let ZERO = float4 { 0,0,0,0 };

fn load() -> bool {
    if count > 0 { return true; }
    let file = "meshes/marchfield.bin";
    let size = mesh_size(file);
    let grass = art_ready("meshes/marchfield.png");
    let cast = art_ready("meshes/regiment.png");
    if size < 4 || !grass || !cast || !gpu_ready() { return false; }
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
    contact = gfx::pipeline(CARD, CONTACT, gfx::PipelineDesc { depth_test: true, depth_write: false, blend: gfx::BLEND_ALPHA, .. });
    if landscape.id == 0 || shadows.id == 0 || infantry.id == 0 || contact.id == 0 { gpu_complain(); return false; }
    atlas = gfx::texture2d(768,2448);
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

// Choose the viewing angle separately for the sun and the eye so
// rotating the camera never rotates the soldiers' shadows.
fn draw_cards(t: f64, vp: gfx::mat4, side: float4, eye: float3, sun_pass: bool) {
    var cards = Cards {vp,side,[ZERO;64],[ZERO;64]};
    var n = 60;
    for i in 60 {
        let m = men[i];
        let r = i/PER;
        if !m.alive {
            cards.roots[i] = float4 {m.x as f32,0.09,m.y as f32,CARD_SIZE as f32};
            cards.poses[i] = float4 {3,(r*17+10) as f32,0,-1};
            continue;
        }
        // Face 0 points right. Face 4 looks directly at the eye.
        let toward = if sun_pass { atan2(eye.z,eye.x) } else { atan2(eye.z-m.y,eye.x-m.x) };
        let col = floor(4+angle_delta(toward,m.face)*16/(2*PI)+16.5)%16;
        let frame = floor(m.phase*8/(2*PI))%8;
        let row = r*17+frame+(if m.bearer { 8 } else { 0 });
        let height = CARD_SIZE * (0.96 + 0.02*((i*7)%5));
        cards.roots[i] = float4 {m.x as f32,0,m.y as f32,height as f32};
        cards.poses[i] = float4 {col as f32,row as f32,0.5,0.90};
        if m.bearer {
            let hand = -5*sin(col*PI/8);
            let flutter = floor(t*12+r*2)%8;
            cards.roots[n] = float4 {m.x as f32,GRIP as f32,m.y as f32,STANDARD_HEIGHT as f32};
            cards.poses[n] = float4 {flutter as f32,(r*17+16) as f32,((7-hand)/48) as f32,1};
            n += 1;
        }
    }
    if !sun_pass {
        cards.side = ZERO;
        gfx::bind(contact);
        gfx::uniforms(gfx::VERTEX,0,cards);
        gfx::draw(60*6);
        cards.side = side;
    }
    gfx::bind(infantry);
    gfx::uniforms(gfx::VERTEX,0,cards);
    gfx::bind_texture(gfx::FRAGMENT,0,atlas,linear);
    gfx::draw(n*6);
}

fn render(t: f64) {
    let up = float3 {0,1,0};
    let center = float3 {cx as f32,focus as f32,cz as f32};
    let dir = float3 {(cos(pitch)*sin(yaw)) as f32,sin(pitch) as f32,(cos(pitch)*cos(yaw)) as f32};
    let eye = center+dir*(distance as f32);
    let view = gfx::look_at(eye,center,up);
    let vp = gfx::mul(gfx::perspective((2*atan(50/LENS)) as f32,1.6,1,600),view);
    let field = float3 {80,0,54};
    let light = float3 {-126,150,-76.5};
    let sun = gfx::mul(gfx::ortho(-124,124,-124,124,1,490),gfx::look_at(field+light,field,up));
    gfx::begin_pass(gfx::Texture {0},shade,ZERO);
    gfx::bind(shadows);
    terrain(View {sun,sun});
    draw_cards(t,sun,float4 {-0.519,0,0.855,CARD_SIZE as f32},light,true);
    gfx::end_pass();

    gfx::begin_screen(float4 {0.69,0.78,0.83,1});
    gfx::bind(landscape);
    gfx::uniforms(gfx::FRAGMENT,0,float4 {eye.x,eye.y,eye.z,distance as f32});
    gfx::bind_texture(gfx::FRAGMENT,0,shade,filter);
    gfx::bind_texture(gfx::FRAGMENT,1,turf,linear);
    terrain(View {vp,sun});
    draw_cards(t,vp,float4 {cos(yaw) as f32,0,(-sin(yaw)) as f32,CARD_SIZE as f32},eye,false);
    gfx::end_pass();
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

fn impacts() {
    // Incoming cannonballs arcing across the battlefield with fiery ember trails
    let now = tick * DT;
    for k in shot_count() {
        let lead = shot_time(k) - now;
        if lead > 0.0 && lead < 0.7 {
            let victim = men[shot_reg(k) * PER + shot_man(k)];
            if victim.alive {
                let u = 1.0 - lead / 0.7;
                let bx, by, _ = project(victim.x+34*(1-u),victim.y,3+70*(1-u)*(1-u));
                line_w(bx, by, bx + 7.5, by - 6.0, "rgba(245, 240, 224, 0.58)", 0.9, 1.4, 1.2);
                radial_glow(bx, by, 3.6, "rgba(255, 160, 60, 0.55)", "rgba(255, 120, 40, 0.0)");
                ell(bx, by, 1.55, 1.55, "#1d1e26");
                ell(bx - 0.45, by - 0.5, 0.55, 0.55, "#9da6bc");
            }
        }
    }

    // Layered billowing battle smoke & earth blast clouds on impact
    for p in puffs {
        let age = tick - p.tick;
        if age >= 0 && age < 20 {
            let u = age / 20.0;
            let px_c, py_c, _ = project(p.x,p.y,2+u*3.5);
            if u < 0.28 {
                opacity(1.0 - u / 0.28);
                radial_glow(px_c, py_c + 1.0, 5.5, "rgba(255, 196, 82, 0.92)", "rgba(255, 90, 20, 0.0)");
            }
            opacity(0.85 * (1.0 - u));
            ell(px_c - 1.5 * u, py_c, 2.2 + 4.8 * u, 1.6 + 3.2 * u, "#cfc6b0");
            ell(px_c + 2.2 * u, py_c - 1.0 * u, 1.8 + 4.0 * u, 1.4 + 2.6 * u, "#e6e0cf");
            opacity(1.0);
        }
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
        initialize(files);
        loop_no = which;
    }
    while tick < target {
        let order = hover && target-tick <= 2;
        if order {
            camera(follow,angle);
            let gx, gy = pick(px,py);
            step(chase,files,true,gx,gy);
        } else {
            step(chase,files,false,0,0);
        }
    }
    camera(follow,angle);
    render(sim);
    if toggle("slots") { show_slots(); }
    impacts();
    if hover {
        let gx, gy = pick(px,py);
        let near = nearest_regiment(gx,gy);
        let x, y, _ = project(regs[near].x,regs[near].y);
        let tx, ty, _ = project(gx,gy);
        line_w(x,y,tx,ty,colour_hi(near),0.65,2.2,2);
        ring_w(tx,ty,2.4,"#fff6d6",0.7);
        line_w(tx,ty,tx,ty-8.5,"#f5f4e8",0.8);
        let fw = sin(time*7)*0.5;
        quad(tx,ty-8.5,tx+5.8,ty-6.8+fw,tx+4.8,ty-5.4+fw,tx,ty-5,colour(near));
    }
}
