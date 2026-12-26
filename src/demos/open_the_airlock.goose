namespace open_the_airlock_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// A ship is a handful of rooms, and each room is one number: how much air it holds. An open door
// lets two rooms share. An open airlock lets a room share with space, which never fills up.
// Fire eats air too, and goes out where there is none.

let LOOP = 24.0;
let STEP = 1.0 / 60.0;
let ROOMS = 8;
let DOORS = 11;
let THIN = 0.12;         // fire dies below this much air

struct Room { x: f64, y: f64, w: f64, h: f64 }     // middle and half size, in stage units
let PLAN = [Room { 30, 50, 12, 11 }, Room { 56, 36, 12, 12 }, Room { 56, 64, 12, 12 }, Room { 82, 50, 12, 11 },
            Room { 82, 25, 12, 11 }, Room { 82, 75, 12, 11 }, Room { 108, 50, 12, 14 }, Room { 133, 50, 11, 9 }];
// The two rooms a door joins. -1 is space. `up` means the door is in a wall that runs left to right.
struct Door { a: i64, b: i64, x: f64, y: f64, up: bool }
let PLAN_DOORS = [Door { 0, 1, 43, 43.5, false }, Door { 0, 2, 43, 56.5, false }, Door { 1, 4, 69, 30, false }, Door { 1, 3, 69, 43.5, false },
             Door { 2, 3, 69, 56.5, false }, Door { 2, 5, 69, 70, false }, Door { 3, 6, 95, 50, false }, Door { 6, 7, 121, 50, false },
             Door { 1, -1, 56, 23, true }, Door { 2, -1, 56, 77, true }, Door { 5, -1, 82, 87, true }];

struct Ship {
    air: f64[8] = [1.0; 8], fire: f64[8] = [0.0; 8], burnt: f64[8] = [0.0; 8],
    open: bool[11] = [true, false, false, true, false, false, false, true, false, false, false],
    slid: f64[11] = [1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0],
    clock: f64 = 0, sim: f64 = 0, touched: f64 = -1, step: i64 = 0, lost: f64 = 0,
}
var ship = Ship {};
var last = 0.0;

// What the captain does in the replay: seconds, door, open or shut.
struct Order { at: f64, door: i64, open: bool }
let ORDERS = [Order { 5.4, 0, false }, Order { 6.2, 8, true }, Order { 13.0, 8, false }, Order { 14.2, 0, true },
              Order { 14.8, 6, true }, Order { 15.4, 2, true }, Order { 16.0, 4, true }, Order { 16.6, 1, true }];

fn step(flow: f64, feeds: bool, pumps: bool) {
    ship.sim += STEP;
    // The replay is a fixed list of orders until somebody touches a door.
    if ship.touched < 0 && ship.step < 8 && ship.sim > ORDERS[ship.step].at {
        ship.open[ORDERS[ship.step].door] = ORDERS[ship.step].open;
        ship.step += 1;
    }
    if ship.sim > 1.6 && ship.sim < 1.6 + STEP { ship.fire[3] = 0.35; }
    for d, i in PLAN_DOORS {
        let to = if ship.open[i] { 1.0 } else { 0.0 };
        ship.slid[i] += clamp(to - ship.slid[i], -5 * STEP, 5 * STEP);
        // Air moves from the fuller side to the emptier one, faster when they differ more.
        let there = if d.b < 0 { 0.0 } else { ship.air[d.b] };
        let moved = (ship.air[d.a] - there) * flow * ship.slid[i] * STEP * (if d.b < 0 { 1.5 } else { 1.0 });
        ship.air[d.a] -= moved;
        if d.b >= 0 { ship.air[d.b] += moved; } else { ship.lost += moved; }
    }
    for r in ROOMS {
        // The life support fills every room a little.
        if pumps { ship.air[r] += 0.022 * STEP; }
        if ship.fire[r] > 0 {
            var fed = 0.42;
            if feeds { fed = if ship.air[r] < THIN { -0.6 } else { min((ship.air[r] - THIN) * 1.6, 0.42) }; }
            ship.fire[r] = clamp(ship.fire[r] + fed * STEP * 0.5, 0, 1);
            if feeds { ship.air[r] -= 0.045 * ship.fire[r] * STEP; }
            ship.burnt[r] = min(ship.burnt[r] + 0.12 * ship.fire[r] * STEP, 1);
        }
        ship.air[r] = clamp(ship.air[r], 0, 1);
    }
    // A big fire reaches through an open door.
    for d, i in PLAN_DOORS {
        if d.b < 0 || ship.slid[i] < 0.5 { continue; }
        if ship.fire[d.a] > 0.75 && ship.fire[d.b] <= 0 && ship.air[d.b] > 0.3 { ship.fire[d.b] = 0.12; }
        if ship.fire[d.b] > 0.75 && ship.fire[d.a] <= 0 && ship.air[d.a] > 0.3 { ship.fire[d.a] = 0.12; }
    }
}

let DECK = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_room[8];    // middle x, z, half width, half depth
        vec4 u_state;      // time, the door under the pointer
        vec4 u_life[8];    // air, fire, soot
        vec4 u_door[11];   // x, z, how far open, 1 runs across, 2 leads to space
    };
    const vec3 EYE = vec3(0.0, 13.0, -5.4);
    """, sculpt::TOOLS, sculpt::PEOPLE, """
    // The hull from above: a blunt nose on the right, engines on the left.
    float hull(vec2 q) {
        q.y = abs(q.y);
        float d = length(max(abs(q - vec2(-0.6, 0.0)) - vec2(4.3, 1.5), 0.0)) - 0.75;
        d = blend(d, length(max(abs(q - vec2(0.2, 2.4)) - vec2(1.35, 1.25), 0.0)) - 0.45, 0.8);
        d = blend(d, length(max(abs(q - vec2(-2.4, 1.6)) - vec2(1.2, 1.2), 0.0)) - 0.45, 0.8);
        d = blend(d, length(max(abs(q - vec2(5.2, 0.0)) - vec2(0.9, 0.65), 0.0)) - 0.6, 0.9);
        return blend(d, length(max(abs(q - vec2(-5.8, 1.1)) - vec2(0.8, 0.25), 0.0)) - 0.35, 0.5);
    }
    float inside(vec2 q) {
        float d = 1e5;
        for (int i = 0; i < 8; i++) { vec2 b = abs(q - u_room[i].xy) - u_room[i].zw + 0.08; d = min(d, max(b.x, b.y)); }
        return d;
    }
    // 0 space, 1 floor, 2 wall top, 3 hull, 4 door, 5 door frame, 6 machines, 7 lit screens, 8 engine glow, 10 up the crew.
    vec2 scene(vec3 p) {
        float out_side = hull(p.xz), room = inside(p.xz);
        vec2 hit = vec2(max(out_side, p.y + 0.02), 1.0);
        float wall = max(max(out_side, -room), p.y - 0.62);
        float cut = 1e5;
        for (int i = 0; i < 11; i++) {
            vec3 q = p - vec3(u_door[i].x, 0.0, u_door[i].y);
            if (u_door[i].w > 1.5) q = q.zyx;
            if (dot(q, q) > 1.4) { cut = min(cut, length(q) - 0.8); continue; }
            float deep = u_door[i].w > 1.5 ? 0.8 : 0.24;
            cut = min(cut, box(q - vec3(0.0, 0.3, 0.0), vec3(deep, 0.6, 0.36), 0.01));
            near(hit, box(vec3(q.x, q.y - 0.28, abs(q.z) - 0.18 - 0.30 * u_door[i].z), vec3(0.055, 0.30, 0.175), 0.02), 4.0);
            near(hit, box(vec3(abs(q.x) - 0.0, q.y - 0.34, abs(q.z) - 0.42), vec3(0.15, 0.36, 0.07), 0.02), 5.0);
        }
        near(hit, max(wall, -cut), 2.0);
        // The armoured skin slopes away from the walls.
        near(hit, max(out_side - 0.18 + 0.5 * max(p.y + 0.1, -1.0) , max(p.y - 0.45, -out_side)) * 0.8, 3.0);
        vec3 q = vec3(p.x + 6.9, p.y - 0.1, abs(p.z) - 1.1);
        near(hit, max(limb(q, vec3(-0.35, 0.0, 0.0), vec3(0.4, 0.0, 0.0), 0.55, 0.34), -limb(q, vec3(-0.6, 0.0, 0.0), vec3(-0.1, 0.0, 0.0), 0.46, 0.34)), 3.0);
        near(hit, length((q - vec3(-0.12, 0.0, 0.0)) * vec3(1.8, 1.0, 1.0)) - 0.36, 8.0);
        // Furniture: consoles, beds, a reactor.
        near(hit, box(p - vec3(6.0, 0.2, 0.0), vec3(0.18, 0.22, 0.60), 0.06), 6.0);
        near(hit, box(p - vec3(5.94, 0.44, 0.0), vec3(0.10, 0.03, 0.50), 0.01), 7.0);
        near(hit, can(p - vec3(-5.35, 0.25, 0.0), 0.42, 0.25, 0.05), 6.0);
        near(hit, length(p - vec3(-5.35, 0.45, 0.0)) - 0.27, 7.0);
        q = vec3(p.x - 0.2, p.y, abs(p.z) - 3.05);
        near(hit, box(vec3(abs(q.x) - 0.55, q.y - 0.16, q.z), vec3(0.26, 0.16, 0.42), 0.05), 6.0);
        near(hit, box(vec3(abs(q.x) - 0.55, q.y - 0.32, q.z + 0.20), vec3(0.20, 0.05, 0.14), 0.04), 7.0);
        q = vec3(p.x + 2.95, p.y, abs(p.z) - 1.4);
        near(hit, box(q - vec3(0.0, 0.24, 0.0), vec3(0.22, 0.24, 0.40), 0.03), 6.0);
        // Two of the crew, waiting on the bridge and by the reactor.
        for (int i = 0; i < 2; i++) {
            q = (p - (i == 0 ? vec3(5.35, 0.0, 0.1) : vec3(-4.65, 0.0, -0.25))) / 0.52;
            if (length(q - vec3(0.0, 1.0, 0.0)) > 1.7) { near(hit, (length(q - vec3(0.0, 1.0, 0.0)) - 1.3) * 0.52, 10.0); continue; }
            if (i == 1) q.xz = -q.xz;
            vec2 h = vec2(1e5, 0.0);
            person(h, q, 0.8 + 0.1 * sin(u_state.x + float(i) * 2.0), 0.2, false, i == 0 ? 10.0 : 20.0);
            near(hit, h.x * 0.52, h.y);
        }
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 space(vec2 q) {
        float cloud = fbm(q * 0.35 + 0.8 * fbm(q * 0.6)), other = fbm(q * 0.30 + 21.0);
        vec3 col = vec3(0.006, 0.008, 0.024) + vec3(0.02, 0.16, 0.22) * pow(smoothstep(0.38, 0.8, cloud), 1.4) + vec3(0.30, 0.08, 0.16) * pow(smoothstep(0.42, 0.8, other), 1.6);
        for (int i = 0; i < 3; i++) {
            float size = 1.4 + 1.2 * float(i);
            vec2 g = (q + vec2(u_state.x * 0.12 * float(3 - i), 0.0)) * size, id = floor(g);
            float h = hash21(id + 5.0 * float(i)), r = length(fract(g) - 0.2 - 0.6 * vec2(hash21(id + 2.0), hash21(id + 3.0)));
            col += mix(vec3(1.0, 0.75, 0.55), vec3(0.6, 0.8, 1.0), hash21(id + 7.0)) * step(0.6, h) * (h - 0.55) * smoothstep(0.07, 0.0, r) * 2.5;
        }
        return col;
    }
    void main() {
        vec2 stage = uv * vec2(160.0, 100.0);
        vec3 ground = vec3((stage.x - 80.0) * 0.1, 0.0, (50.0 - stage.y) * 0.1);
        vec3 o = EYE, d = normalize(ground - EYE);
        vec2 hit = march(o, d, 9.0, 19.0, 90);
        vec3 p = o + d * hit.x, col = space(ground.xz);
        // Which room this is, and what its air is like.
        vec4 life = vec4(1.0, 0.0, 0.0, 0.0);
        float room = 1e5;
        for (int i = 0; i < 8; i++) { vec2 b = abs(p.xz - u_room[i].xy) - u_room[i].zw - 0.06; float r = max(b.x, b.y); if (r < room) { room = r; life = u_life[i]; } }
        float t = u_state.x;
        if (hit.y > 0.5) {
            float k = hit.y;
            vec3 n = facing(p, 0.003), paint = vec3(0.5), glow = vec3(0.0);
            float gloss = 0.3, rough = 0.4;
            if (k < 1.5) {
                vec2 tile = abs(fract(p.xz * 2.5) - 0.5);
                float seam = smoothstep(0.455, 0.49, max(tile.x, tile.y));
                paint = mix(vec3(0.19, 0.23, 0.28), vec3(0.08, 0.10, 0.13), seam) * (0.85 + 0.3 * hash21(floor(p.xz * 2.5)));
                paint = mix(paint, vec3(0.015), life.z * smoothstep(0.25, 0.65, fbm(p.xz * 2.4) + 0.3 * life.z));
                gloss = 0.45;
            } else if (k < 2.5) { paint = n.y > 0.7 ? vec3(0.21, 0.24, 0.28) : vec3(0.34, 0.40, 0.46); if (n.y > 0.7) paint *= 0.9 + 0.1 * step(0.1, abs(fract((p.x + p.z) * 1.2) - 0.5)); }
            else if (k < 3.5) {
                vec2 panel = abs(fract(p.xz * vec2(0.9, 1.3) + 0.2) - 0.5);
                paint = mix(vec3(0.50, 0.22, 0.07), vec3(0.62, 0.32, 0.12), hash21(floor(p.xz * vec2(0.9, 1.3) + 0.2)));
                paint *= 1.0 - 0.5 * smoothstep(0.46, 0.49, max(panel.x, panel.y));
                paint = mix(paint, vec3(0.62, 0.64, 0.66), step(0.86, vnoise(p.xz * 3.0)));
                gloss = 0.6;
            }
            else if (k < 4.5) { paint = vec3(0.80, 0.46, 0.06) ; gloss = 0.6; }
            else if (k < 5.5) paint = vec3(0.10, 0.12, 0.15);
            else if (k < 6.5) paint = vec3(0.20, 0.25, 0.31);
            else if (k < 7.5) { paint = vec3(0.02, 0.10, 0.14); glow = vec3(0.08, 0.85, 1.1) * (0.55 + 0.25 * sin(p.z * 30.0 + t * 3.0) * sin(p.x * 23.0)); }
            else if (k < 8.5) { paint = vec3(0.0); glow = vec3(0.4, 1.3, 2.6) * (0.9 + 0.1 * sin(t * 40.0)); }
            else {
                float who = mod(k, 10.0);
                paint = who < 0.5 ? (k < 19.0 ? vec3(0.80, 0.55, 0.10) : vec3(0.14, 0.45, 0.25)) : who < 1.5 ? vec3(0.75, 0.50, 0.38) : who < 3.5 ? vec3(0.08, 0.08, 0.11) : vec3(0.12, 0.05, 0.03);
            }
            float ao = corners(p, n, 0.08);
            vec3 to_sun = normalize(vec3(-0.45, 0.80, 0.30));
            float open = dot(n, to_sun) > 0.0 ? shadow(p + n * 0.01, to_sun, 3.0, 9.0) : 0.0;
            vec3 lit = vec3(1.0, 0.92, 0.80) * 1.15 * open * max(dot(n, to_sun), 0.0) + vec3(0.26, 0.31, 0.40) * ao;
            bool indoors = room < 0.0;
            // Thin air: the lamps turn red and the floor shows warning stripes.
            float empty = indoors ? smoothstep(0.75, 0.08, life.x) : 0.0;
            if (indoors) lit = mix(lit, lit * vec3(1.15, 0.34, 0.42), empty * 0.85);
            if (k < 1.5 && indoors) paint = mix(paint, vec3(0.95, 0.10, 0.22), smoothstep(0.45, 0.10, life.x) * 0.55 * step(0.5, fract((p.x + p.z) * 1.1)));
            for (int i = 0; i < 8; i++) {
                if (u_life[i].y < 0.01) continue;
                vec3 way = vec3(u_room[i].x, 0.7, u_room[i].y) - p;
                float block = (indoors && abs(life.y - u_life[i].y) < 0.0001) ? 1.0 : 0.18;
                lit += vec3(1.0, 0.36, 0.06) * 2.2 * block * u_life[i].y * (0.85 + 0.15 * sin(t * 17.0 + float(i))) * ao / (0.7 + dot(way, way));
            }
            vec3 engine = vec3(-7.3, 0.1, sign(p.z) * 1.1) - p;
            lit += vec3(0.2, 0.7, 1.4) * 0.5 / (0.3 + dot(engine, engine));
            col = paint * lit + glow + gloss * 0.6 * shine(n, -d, to_sun, rough) * open;
            if (k > 3.5 && k < 4.5) for (int i = 0; i < 11; i++) {
                // Amber when shut, green when open, red when it leads to space.
                if (length(p.xz - u_door[i].xy) > 0.85) continue;
                vec3 sign_light = u_door[i].z > 0.5 ? vec3(0.05, 0.9, 0.35) : vec3(0.95, 0.45, 0.03);
                if (u_door[i].w > 1.5) sign_light = vec3(1.0, 0.08, 0.10);
                col = col * 0.45 + sign_light * (0.35 + (abs(u_state.y - float(i)) < 0.5 ? 0.6 : 0.0));
            }
        }
        // Flames stand on the floor of a burning room.
        for (int layer = 0; layer < 5; layer++) {
            vec3 q = o + d * ((0.10 + 0.17 * float(layer) - o.y) / d.y);
            for (int i = 0; i < 8; i++) {
                float f = u_life[i].y;
                if (f < 0.02) continue;
                vec2 b = abs(q.xz - u_room[i].xy) - u_room[i].zw;
                if (max(b.x, b.y) > -0.05) continue;
                float up = float(layer) / 5.0;
                float lick = fbm(q.xz * vec2(2.3, 2.3) + vec2(0.0, -t * 1.6) + float(i) * 4.0 + up * 0.9), flick = vnoise(q.xz * vec2(3.6, 2.4) - vec2(0.0, t * 3.6) + up * 1.2 + 60.0);
                float heat = smoothstep(0.92 - 0.30 * f + 0.16 * up, 1.10 - 0.26 * f + 0.10 * up, lick + 0.52 * flick) * smoothstep(-0.02, -0.3, max(b.x, b.y));
                vec3 tint = mix(vec3(0.75, 0.07, 0.005), vec3(2.0, 0.80, 0.10), heat * heat * (1.0 - up * 0.6));
                col = mix(col, tint, heat * 0.55);
            }
        }
        // Air that rushes out of an airlock freezes into a plume.
        for (int i = 8; i < 11; i++) {
            float rush = u_door[i].z * u_life[i == 8 ? 1 : i == 9 ? 2 : 5].x;
            if (rush < 0.02) continue;
            float side = sign(u_door[i].y), out_by = (ground.z - u_door[i].y) * side - 0.25, off = abs(ground.x - u_door[i].x);
            if (out_by < 0.0) continue;
            float cone = smoothstep(0.32 + 0.55 * out_by, 0.0, off) * exp(-out_by * 0.8);
            col += vec3(0.75, 0.90, 1.0) * cone * rush * (0.3 + 1.6 * fbm(vec2(ground.x * 3.0, (out_by - t * 5.0) * 1.6))) * 1.1;
        }
        // The engines burn into the dark.
        vec2 e = vec2(-7.35 - ground.x, abs(ground.z) - 1.1);
        if (e.x > 0.0) col += vec3(0.25, 0.9, 2.0) * exp(-e.x * 2.2) * smoothstep(0.34, 0.0, abs(e.y)) * (0.8 + 0.4 * vnoise(vec2(e.x * 9.0 - t * 30.0, e.y * 9.0)));
        col = film(vivid(col * 1.05, 1.12));
        color = vec4(col + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_room: float4[8], u_state: float4, u_life: float4[8], u_door: float4[11] }
var effect = gfx::Pipeline { 0 };

export "open-the-airlock" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let flow = number_control("flow", 1);
    let feeds = toggle("feeds");
    let pumps = toggle("pumps");
    // Until somebody taps a door, the ship follows the timeline and can be scrubbed.
    if ship.touched < 0 {
        let t = time % LOOP;
        if t + 0.0001 < ship.sim { ship = Ship {}; }
        while ship.sim + STEP <= t { step(flow, feeds, pumps); }
    } else {
        ship.clock += min(dt, 0.1);
        while ship.clock >= STEP { ship.clock -= STEP; step(flow, feeds, pumps); }
        ship.touched += dt;
        if ship.touched > 40 || time + 0.0001 < last { ship = Ship {}; }
    }
    last = time;
    // The nearest door to the pointer, and to a tap.
    var under = -1;
    var tapped = -1;
    for d, i in PLAN_DOORS {
        if hover && hypot(px - d.x, py - d.y) < 7 { under = i; }
        if press_x() >= 0 && hypot(press_x() - d.x, press_y() - d.y) < 8 { tapped = i; }
    }
    if tapped >= 0 {
        ship.open[tapped] = !ship.open[tapped];
        ship.touched = 0;
        if ship.sim < 1.7 { ship.fire[3] = 0.35; }
    }
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(DECK); }
    var rooms = [float4 { 0.0, 0.0, 0.0, 0.0 }; 8];
    var life = [float4 { 0.0, 0.0, 0.0, 0.0 }; 8];
    var doors = [float4 { 0.0, 0.0, 0.0, 0.0 }; 11];
    for r, i in PLAN {
        rooms[i] = float4 { ((r.x - 80) * 0.1) as f32, ((50 - r.y) * 0.1) as f32, (r.w * 0.1) as f32, (r.h * 0.1) as f32 };
        life[i] = float4 { ship.air[i] as f32, ship.fire[i] as f32, ship.burnt[i] as f32, 0.0 };
    }
    for d, i in PLAN_DOORS {
        doors[i] = float4 { ((d.x - 80) * 0.1) as f32, ((50 - d.y) * 0.1) as f32, ship.slid[i] as f32, if d.b < 0 { 2.0 } else { 1.0 } };
    }
    fill_screen_smooth(effect, Numbers { rooms, float4 { time as f32, under as f32, 0.0, 0.0 }, life, doors });
    var burning = 0;
    for r, i in PLAN {
        if ship.fire[i] > 0.02 { burning += 1; }
        // Each room's one number.
        round_rect(r.x - 7.5, r.y + r.h - 7.4, 15, 5.6, 2, "rgba(6,12,20,0.72)");
        label_number(ship.air[i] * 100, 0, r.x + 2.8, r.y + r.h - 6.8, if ship.air[i] < THIN { "#ff8a96" } else if ship.air[i] < 0.5 { "#ffd28a" } else { "#a8f0ff" }, 4.4, 2);
        label("%", r.x + 3.4, r.y + r.h - 6.4, "rgba(255,255,255,0.6)", 3.6);
    }
    round_rect(4, 86, 46, 10, 3, "rgba(6,12,20,0.78)");
    if burning == 0 {
        label("NO FIRE", 27, 88.9, "#a8f0ff", 4.4, 1);
    } else {
        label_number(burning, 0, 10, 88.4, WHITE, 5.2);
        label(if burning == 1 { "ROOM ON FIRE" } else { "ROOMS ON FIRE" }, 14.5, 89, "#ffb066", 4.2);
    }
}
