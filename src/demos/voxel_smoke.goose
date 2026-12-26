namespace voxel_smoke_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// Smoke that knows about walls. The level is a grid of cells. A smoke grenade owns a fixed
// number of cells, and takes the ones that are the shortest walk from where it landed. A wall is
// never on that walk, so the smoke stops at walls, pours through doorways and stretches further
// in a tight room. The picture is drawn separately: a shader walks each pixel's line of sight
// through the filled cells and adds up how much smoke is in the way.
//
// The real thing uses a 3D grid. This one keeps a single layer of cells, a floor plan, so you
// can see the whole fill from above.

let GW = 40;
let GH = 24;
let CELLS = 960;

let SMOKE = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 scn;        // time, show the cells, number of shots, which way the shooter faces
        vec4 who;        // shooter x, shooter z, grenade x, grenade z (grenade x < 0: still in the air)
        vec4 shots[8];   // where each bullet stopped (x, z), and how open its hole still is (0 to 1)
    };
    // The grid, one texel per cell. Red: how much smoke. Green: wall. Blue: how far the walk
    // from the grenade is. The graphics card blends neighbouring cells, which rounds the smoke off.
    layout(set = 2, binding = 0) uniform sampler2D cells;

    const vec2 GRID = vec2(40.0, 24.0);
    const float WALLH = 2.6;     // how tall the walls are, in cells
    const float SMOKEH = 2.1;    // how tall the smoke stands
    const float GUNH = 1.2;      // the height bullets fly at
    // The camera sits south of the map, looking down at it.
    const vec3 EYE = vec3(20.0, 25.0, 30.5);
    const vec3 FWD = vec3(0.0, -0.8, -0.6);
    const vec3 UPV = vec3(0.0, 0.6, -0.8);
    const float ZOOM = 1.32;
    const vec3 SUN = vec3(-0.6, 0.55, 0.58);

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }
    float hash3(vec3 p) {
        p = fract(p * 0.1031);
        p += dot(p, p.zyx + 31.32);
        return fract((p.x + p.y) * p.z);
    }
    // Smooth 3D noise, and three layers of it: the billows that eat into the smoke's edge.
    float noise3(vec3 p) {
        vec3 i = floor(p);
        vec3 f = fract(p);
        vec3 u = f * f * (3.0 - 2.0 * f);
        float a = mix(mix(hash3(i), hash3(i + vec3(1.0, 0.0, 0.0)), u.x),
                      mix(hash3(i + vec3(0.0, 1.0, 0.0)), hash3(i + vec3(1.0, 1.0, 0.0)), u.x), u.y);
        float b = mix(mix(hash3(i + vec3(0.0, 0.0, 1.0)), hash3(i + vec3(1.0, 0.0, 1.0)), u.x),
                      mix(hash3(i + vec3(0.0, 1.0, 1.0)), hash3(i + vec3(1.0, 1.0, 1.0)), u.x), u.y);
        return mix(a, b, u.z);
    }
    float billow(vec3 p) {
        return noise3(p) * 0.55 + noise3(p * 2.1 + 7.0) * 0.3 + noise3(p * 4.3 + 19.0) * 0.15;
    }

    // One cell, unblended: read the texture at the cell's centre.
    vec4 cell_at(vec2 c) {
        if (c.x < 0.0 || c.y < 0.0 || c.x >= GRID.x || c.y >= GRID.y) return vec4(0.0);
        return texture(cells, (floor(c) + 0.5) / GRID);
    }
    // The blended amount of smoke over a spot on the floor.
    float fill_at(vec2 c) {
        if (c.x < 0.5 || c.y < 0.5 || c.x > GRID.x - 0.5 || c.y > GRID.y - 0.5) return 0.0;
        return texture(cells, c / GRID).r;
    }

    // How far a point is from the line a bullet flew along.
    float line_gap(vec3 p, vec3 a, vec3 b) {
        vec3 ab = b - a;
        float along = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
        // Count height for half: the hole is taller than it is wide, so it opens the smoke
        // from floor to top.
        return length((p - a - ab * along) * vec3(1.0, 0.5, 1.0));
    }

    // How thick the smoke is at a point in the air.
    float smoke_at(vec3 p, float now) {
        float amount = fill_at(p.xz);
        if (amount < 0.01 || p.y > SMOKEH + 0.4) return 0.0;
        // A dome: full height in the middle of the cloud, lower at its rim. Slow noise makes
        // the top lumpy instead of flat.
        float lump = billow(vec3(p.xz * 0.3, now * 0.08) + 40.0);
        float top = SMOKEH * (0.3 + 0.7 * smoothstep(0.0, 0.7, amount)) * (0.5 + 0.95 * lump);
        float thick = amount * (1.0 - smoothstep(top - 1.1, top + 0.1, p.y));
        // Noise takes bites out of the thin parts, and drifts slowly upward.
        float bite = billow(p * 0.55 + vec3(now * 0.05, -now * 0.16, now * 0.03));
        thick = clamp(thick * 1.85 - bite * 1.26, 0.0, 1.0);
        // Each bullet pushes the smoke away from its path. The hole closes as the shot ages.
        vec3 gun = vec3(who.x, GUNH, who.y);
        for (int i = 0; i < 8; i++) {
            if (float(i) >= scn.z) break;
            float gap = line_gap(p, gun, vec3(shots[i].x, GUNH, shots[i].y));
            thick *= 1.0 - shots[i].z * exp(-gap * gap / 1.1);
        }
        return thick;
    }

    """, sculpt::TOOLS, sculpt::PEOPLE, """
    // The loose things in the yard: people, barrels and the grenade. The walls are found through the grid.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(1e5, 0.0);
        armed = true;
        vec3 q = p - vec3(who.x, 0.0, who.y);
        q.xz = turn(scn.w) * q.xz;
        person(hit, q / 1.35, 0.6, 0.18, false, 20.0);
        // Somebody waits inside, facing the door.
        q = p - vec3(28.6, 0.0, 9.4);
        q.xz = turn(2.9) * q.xz;
        person(hit, q / 1.35, 2.4, 0.18, false, 30.0);
        for (int i = 0; i < 5; i++) {
            vec2 at = i == 0 ? vec2(30.2, 17.4) : i == 1 ? vec2(31.1, 16.6) : i == 2 ? vec2(5.6, 14.6) : i == 3 ? vec2(5.9, 15.7) : vec2(29.6, 4.2);
            q = p - vec3(at.x, 0.62, at.y);
            near(hit, can(q, 0.43 + 0.02 * smoothstep(0.02, 0.0, abs(abs(q.y) - 0.22)), 0.62, 0.05), 10.0 + float(i));
        }
        // Sandbags by the door.
        for (int i = 0; i < 5; i++) {
            q = p - vec3(23.2 + 0.72 * float(i % 3) + 0.36 * float(i / 3), 0.17 + 0.28 * float(i / 3), 14.0 + 0.1 * sin(float(i) * 4.0));
            near(hit, egg(q, vec3(0.42, 0.18, 0.27)), 16.0);
        }
        if (who.z > 0.0) near(hit, limb(p, vec3(who.z - 0.12, 0.14, who.w), vec3(who.z + 0.16, 0.14, who.w), 0.13, 0.12), 17.0);
        return hit;
    }
    """, sculpt::RAYS, """

    // Is this spot in a wall's shadow? Walk toward the sun and see if a wall is in the way.
    float sun_reaches(vec3 p) {
        float lit = 1.0;
        for (int i = 1; i <= 14; i++) {
            vec3 q = p + SUN * (float(i) * 0.3);
            if (q.y > WALLH) break;
            if (cell_at(q.xz).g > 0.5) { lit = 0.0; break; }
        }
        // Smoke dims the light too.
        float veil = 0.0;
        for (int i = 1; i <= 5; i++) {
            vec3 q = p + SUN * (float(i) * 0.5);
            if (q.y < SMOKEH) veil += fill_at(q.xz);
        }
        return lit * (1.0 - 0.45 * clamp(veil * 0.3, 0.0, 1.0));
    }

    void main() {
        float now = scn.x;
        bool blocks = scn.y > 0.5;
        // The line of sight through this pixel.
        vec2 s = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        vec3 dir = normalize(FWD * ZOOM + vec3(1.0, 0.0, 0.0) * s.x + UPV * s.y);

        // Find the first solid thing: step through the grid one cell at a time, from the height
        // of the wall tops down to the floor. With "show the cells" on, a filled cell is a solid box.
        float t_floor = -EYE.y / dir.y;
        float t_in = (WALLH - EYE.y) / dir.y;
        vec3 start = EYE + dir * t_in;
        vec2 cell = floor(start.xz);
        vec2 way = vec2(dir.x < 0.0 ? -1.0 : 1.0, dir.z < 0.0 ? -1.0 : 1.0);
        vec2 per_cell = 1.0 / max(abs(dir.xz), vec2(0.00001));
        vec2 next = t_in + (cell + max(way, 0.0) - start.xz) * way * per_cell;
        float t_hit = t_floor;
        vec3 normal = vec3(0.0, 1.0, 0.0);
        vec3 face = vec3(0.0, 1.0, 0.0);
        float kind = 0.0;      // 0 floor, 1 wall, 2 smoke cell, 3 the shooter, 4 the grenade
        float walk = 0.0;
        for (int i = 0; i < 90; i++) {
            float t_out = min(min(next.x, next.y), t_floor);
            vec4 here = cell_at(cell + 0.5);
            float tall = here.g > 0.5 ? WALLH : (blocks && here.r > 0.5 ? SMOKEH : 0.0);
            if (tall > 0.0) {
                float found = -1.0;
                if (EYE.y + dir.y * t_in <= tall + 0.001) { found = t_in; normal = face; }
                else if (EYE.y + dir.y * t_out < tall) { found = (tall - EYE.y) / dir.y; normal = vec3(0.0, 1.0, 0.0); }
                if (found >= 0.0) {
                    t_hit = found;
                    kind = here.g > 0.5 ? 1.0 : 2.0;
                    walk = here.b;
                    break;
                }
            }
            if (t_out >= t_floor) break;
            if (next.x < next.y) { next.x += per_cell.x; cell.x += way.x; face = vec3(-way.x, 0.0, 0.0); }
            else { next.y += per_cell.y; cell.y += way.y; face = vec3(0.0, 0.0, -way.y); }
            t_in = t_out;
        }
        vec2 loose = march(EYE, dir, 20.0, min(t_hit, 60.0), 60);
        if (loose.y > 0.0 && loose.x < t_hit) { t_hit = loose.x; kind = loose.y; }

        // Colour what the ray hit.
        vec3 p = EYE + dir * t_hit;
        vec3 col;
        // A sunny yard with plastered walls. Inside, a tiled floor with rugs.
        vec2 q = p.xz;
        bool indoors = q.x > 8.0 && q.x < 32.0 && q.y > 2.0 && q.y < 12.0;
        bool crate = (q.x > 12.9 && q.x < 16.1 && q.y > 5.9 && q.y < 9.1) || (q.x > 25.9 && q.x < 29.1 && q.y > 15.9 && q.y < 18.1);
        vec3 warm = vec3(1.0, 0.93, 0.80), cool = vec3(0.42, 0.47, 0.62);
        if (kind < 0.5) {
            float grain = fbm(q * 1.4), fine = vnoise(q * 9.0);
            if (indoors) {
                vec2 c = fract(q) - 0.5;
                float star = max(abs(c.x) + abs(c.y), max(abs(c.x), abs(c.y)) * 1.35);
                col = star < 0.38 ? vec3(.20,.42,.52) : star < 0.46 ? vec3(.93,.86,.70) : vec3(.72,.42,.28);
                col *= .85 + .3 * hash(floor(q));
                // Two rugs.
                vec2 r = abs(q - vec2(20.0, 7.0)) - vec2(3.2, 2.2);
                float e = max(r.x, r.y);
                if (e < 0.0) {
                    col = vec3(.60,.14,.13);
                    if (e > -.28) col = fract((q.x + q.y) * 3.0) > .5 ? vec3(.90,.74,.45) : vec3(.18,.20,.34);
                    else if (abs(abs(q.x - 20.0) * .7 + abs(q.y - 7.0) - 1.1) < .14) col = vec3(.90,.70,.38);
                    col *= .85 + .25 * vnoise(q * vec2(4.0, 30.0));
                }
            } else {
                vec2 c = q * vec2(.55, .55);
                c.x += .5 * mod(floor(c.y), 2.0);
                vec2 f = abs(fract(c) - .5);
                col = mix(vec3(.74,.61,.44), vec3(.90,.78,.58), hash(floor(c))) * (.80 + .35 * grain);
                col *= 1. - .30 * smoothstep(.46, .5, max(f.x, f.y));
                col = mix(col, vec3(.93,.82,.62), smoothstep(.45, .65, fbm(q * .45 + 3.0)) * .8);
            }
            col *= .94 + .12 * fine;
            float open = sun_reaches(p + vec3(0., .02, 0.));
            open *= shadow(p + vec3(0., .03, 0.), normalize(SUN), 3.5, 9.0);
            // Corners by a wall get less of the sky.
            float shut = 0.0;
            for (int i = 0; i < 8; i++) shut += cell_at(q + .75 * vec2(cos(float(i) * .785), sin(float(i) * .785))).g;
            col *= mix(cool, warm * 1.12, open) * (1. - .30 * shut / 8.);
        } else if (kind < 1.5) {
            float sun_on = max(dot(normal, normalize(SUN)), 0.) * (normal.y > .5 ? 1.0 : 1.35);
            if (crate) {
                vec3 c = abs(fract(vec3(p.x - .0, p.y / 1.3, p.z)) - .5);
                vec2 f = normal.y > .5 ? c.xz : abs(normal.x) > .5 ? c.zy : c.xy;
                float e = max(f.x, f.y);
                col = mix(vec3(.62,.41,.22), vec3(.80,.57,.33), vnoise(vec2(p.x + p.z, p.y) * vec2(3.0, 16.0)));
                if (e < .39) col *= abs(f.x - f.y) < .07 ? 1.0 : .72;
                if (e > .475) col *= .45;
            } else if (normal.y > .5) {
                // Wall tops are laid with red tiles.
                float along = cell_at(q + vec2(1.2, 0.)).g + cell_at(q - vec2(1.2, 0.)).g > 1.5 ? q.x : q.y;
                float w = abs(fract(along * 1.6) - .5);
                col = mix(vec3(.62,.27,.17), vec3(.86,.45,.28), w * 1.6) * (.82 + .3 * hash(floor(q * 1.6)));
            } else {
                vec2 f = vec2(q.x + q.y, p.y);
                float worn = fbm(f * 1.1);
                col = mix(vec3(.86,.72,.52), vec3(.96,.86,.68), worn);
                // Fallen plaster shows the bricks.
                if (worn > .60) { vec2 b = f * vec2(2.2, 5.0); b.x += .5 * mod(floor(b.y), 2.); vec2 g = abs(fract(b) - .5); col = vec3(.72,.42,.28) * (.8 + .3 * hash(floor(b))) * (max(g.x, g.y) > .43 ? 1.25 : 1.); }
                if (p.y < .55) col = mix(vec3(.24,.44,.54), col, smoothstep(.50, .55, p.y + .06 * (worn - .5)));
                if (p.y > WALLH - .16) col *= .6;
                col *= .72 + .28 * smoothstep(0., .7, p.y);
            }
            col *= mix(cool * 1.05, warm * 1.12, clamp(sun_on * 1.5, 0., 1.));
        } else if (kind < 2.5) {
            // A smoke cell drawn as a box: warm next to the grenade, cool at the end of the walk.
            float lit = normal.y > 0.5 ? 1.0 : 0.55 + 0.35 * max(dot(normal, SUN), 0.0);
            col = mix(vec3(1.0, 0.83, 0.28), vec3(0.24, 0.84, 0.6), smoothstep(0.0, 0.5, walk));
            col = mix(col, vec3(0.44, 0.66, 1.0), smoothstep(0.45, 1.0, walk)) * lit;
            vec3 edge3 = abs(fract(p) - 0.5);
            vec2 edge = normal.y > 0.5 ? edge3.xz : (abs(normal.x) > 0.5 ? edge3.zy : edge3.xy);
            if (normal.y < 0.5) edge.y = min(edge.y, 0.3);
            col *= 1.0 - 0.45 * smoothstep(0.43, 0.49, max(edge.x, edge.y));
        } else {
            vec3 n = facing(p, .01);
            float side = dot(n, normalize(SUN));
            if (kind < 15.) { float i = kind - 10.; col = i == 1. || i == 2. ? vec3(.20,.42,.50) : vec3(.72,.26,.16); if (abs(p.y - .62) < .1) col = vec3(.90,.84,.72); if (n.y > .7) col *= .8; }
            else if (kind < 16.5) col = vec3(.74,.65,.46) * (.85 + .3 * vnoise(p.xz * 22.));
            else if (kind < 17.5) col = vec3(.24,.30,.22);
            else {
                bool ours = kind < 29.5;
                float part = kind - (ours ? 20. : 30.);
                col = part < .5 ? (ours ? vec3(.20,.34,.52) : vec3(.66,.44,.22)) : part < 1.5 ? vec3(.84,.60,.45) : part < 2.5 ? vec3(.22,.17,.14) : part < 3.5 ? (ours ? vec3(.24,.28,.34) : vec3(.42,.42,.32)) : part < 5.5 ? (ours ? vec3(.16,.24,.36) : vec3(.70,.18,.14)) : vec3(.12,.12,.14);
            }
            col *= mix(cool, warm * 1.15, smoothstep(-.1, .7, side)) * (.75 + .25 * n.y);
        }

        // Now the smoke between the eye and that surface. Take even steps along the ray; at each
        // one ask how thick the smoke is, and let that much of it cover what is behind.
        if (!blocks) {
            float t_from = max((SMOKEH + 0.4 - EYE.y) / dir.y, 0.0);
            float span = t_hit - t_from;
            if (span > 0.0) {
                float stride = min(span, 9.0) / 44.0;
                // Start each pixel a random part of a step in, so the steps do not show as bands.
                float t = t_from + stride * hash(gl_FragCoord.xy);
                vec3 light = vec3(0.0);
                float covered = 0.0;
                for (int i = 0; i < 44; i++) {
                    if (t > t_hit || covered > 0.985) break;
                    vec3 q = EYE + dir * t;
                    float thick = smoke_at(q, now);
                    if (thick > 0.0) {
                        float a = 1.0 - exp(-thick * stride * 2.6);
                        // Two extra samples toward the sun: smoke on that side means this bit is shaded.
                        float shade = exp(-(smoke_at(q + SUN * 0.7, now) + smoke_at(q + SUN * 1.7, now)) * 1.5);
                        vec3 tone = mix(vec3(.38,.41,.50), vec3(1.02,.98,.92), shade);
                        tone *= .70 + .34*clamp(q.y/SMOKEH,0.,1.);
                        light += tone * a * (1.0 - covered);
                        covered += a * (1.0 - covered);
                    }
                    t += stride;
                }
                col = col * (1.0 - covered) + light;
            }
        }
        col = mix(vec3(dot(col, vec3(.3,.59,.11))), col, 1.12);
        col*=1.06-.55*dot(s,s);
        col += (hash(gl_FragCoord.xy + 17.0) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { scn: float4, who: float4, shots: float4[8] }

var effect = gfx::Pipeline { 0 };
var grid_texture = gfx::Texture { 0 };
var blend = gfx::Sampler { 0 };
var built = false;

var wall: u8[960] = [0; 960];
var walk: f64[960] = [0.0; 960];       // length of the shortest walk from the grenade to each cell
var amount: f64[960] = [0.0; 960];     // how much smoke each cell holds, 0 to 1
var picture: u8[3840] = [0; 3840];
var walk_mode = -1;

// Where things are, in cells. x runs east, z runs south, toward the camera.
let GRENADE_X = 22.5;
let GRENADE_Z = 7.5;
let GUN_X = 11.5;
let GUN_Z = 19.5;
let GUN_H = 1.2;
let LOOP = 16.0;       // the demo repeats after this many seconds
let POP = 0.9;         // when the grenade lands and goes off
let HOLE_LIFE = 2.6;   // seconds a bullet hole takes to close

fn set_cells(x0: i64, z0: i64, x1: i64, z1: i64, kind: u8) {
    for z in z0..z1 {
        for x in x0..x1 { wall[z * GW + x] = kind; }
    }
}

// A walled room with a doorway in its south wall and a pillar inside, and a crate outside.
fn build_map() {
    set_cells(7, 1, 33, 13, 1);
    set_cells(9, 3, 31, 11, 0);
    set_cells(18, 11, 22, 13, 0);
    set_cells(13, 6, 16, 9, 1);
    set_cells(26, 16, 29, 18, 1);
}

fn solid(x: i64, z: i64) -> bool {
    if x < 0 || z < 0 || x >= GW || z >= GH { return false; }
    return wall[z * GW + x] == 1;
}

// The length of the shortest walk from the grenade to every cell: 1 for a step sideways, 1.41
// for a diagonal one. Every cell asks its neighbours "can I be reached sooner through you?",
// over and over, until no answer changes. Walls are never asked, so the walk goes round them.
fn measure_walks(around_walls: bool) {
    let start = (GRENADE_Z as i64) * GW + (GRENADE_X as i64);
    for i in CELLS {
        let dx = (i % GW) + 0.5 - GRENADE_X;
        let dz = (i / GW) + 0.5 - GRENADE_Z;
        // With the walls ignored, the walk is a straight line: the old kind of smoke, a plain ball.
        walk[i] = if around_walls { 9999.0 } else { hypot(dx, dz) };
    }
    if !around_walls { return; }
    walk[start] = 0;
    for pass in 40 {
        var changed = false;
        for n in CELLS {
            // Alternate the sweep direction, which settles long winding walks in few passes.
            let i = if pass % 2 == 0 { n } else { CELLS - 1 - n };
            if wall[i] == 1 { continue; }
            let x = i % GW;
            let z = i / GW;
            var best = walk[i];
            for dz in 3 {
                for dx in 3 {
                    let nx = x + dx - 1;
                    let nz = z + dz - 1;
                    if nx < 0 || nz < 0 || nx >= GW || nz >= GH || solid(nx, nz) { continue; }
                    let diagonal = dx != 1 && dz != 1;
                    // No squeezing diagonally past a wall's corner.
                    if diagonal && (solid(nx, z) || solid(x, nz)) { continue; }
                    let through = walk[nz * GW + nx] + (if diagonal { 1.41 } else { 1.0 });
                    if through < best { best = through; }
                }
            }
            if best < walk[i] {
                walk[i] = best;
                changed = true;
            }
        }
        if !changed { break; }
    }
}

// Give the smoke its cells. It may hold `budget` of them, so find the walk length that exactly
// that many cells are within, and fill those. Returns how many cells are filled.
fn fill_cells(budget: f64, strength: f64) -> f64 {
    var low = 0.0;
    var high = 80.0;
    for step in 16 {
        let reach = (low + high) / 2;
        var count = 0;
        for i in CELLS {
            if wall[i] == 0 && walk[i] < reach { count = count + 1; }
        }
        if count > budget { high = reach; } else { low = reach; }
    }
    var filled = 0.0;
    for i in CELLS {
        // The last cell and a half of the walk is a soft edge.
        amount[i] = clamp((low - walk[i]) / 1.5 + 0.5, 0.0, 1.0) * strength;
        if wall[i] == 0 && amount[i] > 0.5 { filled = filled + 1; }
    }
    return filled;
}

// Pack the grid into a texture for the shader.
fn pack_picture(around_walls: bool) {
    for i in CELLS {
        var shown = amount[i];
        if wall[i] == 1 && around_walls {
            // The card blends neighbouring cells, and a wall holding no smoke would leave a gap
            // beside it. So a wall copies the smoke of the open cell it touches. Walls are two
            // cells thick, so nothing leaks through to the far side.
            shown = 0;
            let x = i % GW;
            let z = i / GW;
            if x > 0 && wall[i - 1] == 0 { shown = max(shown, amount[i - 1]); }
            if x < GW - 1 && wall[i + 1] == 0 { shown = max(shown, amount[i + 1]); }
            if z > 0 && wall[i - GW] == 0 { shown = max(shown, amount[i - GW]); }
            if z < GH - 1 && wall[i + GW] == 0 { shown = max(shown, amount[i + GW]); }
        }
        picture[i * 4] = (shown * 255.0 + 0.5) as u8;
        picture[i * 4 + 1] = if wall[i] == 1 { 255 } else { 0 };
        picture[i * 4 + 2] = (clamp(walk[i] / 26.0, 0.0, 1.0) * 255.0) as u8;
        picture[i * 4 + 3] = 255;
    }
    gfx::update_texture(grid_texture, picture[..]);
}

// The same camera as the shader, on the CPU: where a point in the world lands on the stage.
let EYE_Y = 25.0;
let EYE_Z = 30.5;
let ZOOM = 1.32;
fn stage_x(x: f64, y: f64, z: f64) -> f64 {
    let depth = -0.8 * (y - EYE_Y) - 0.6 * (z - EYE_Z);
    return ((x - 20.0) / depth * ZOOM / 1.6 + 0.5) * 160;
}
fn stage_y(x: f64, y: f64, z: f64) -> f64 {
    let depth = -0.8 * (y - EYE_Y) - 0.6 * (z - EYE_Z);
    let up = 0.6 * (y - EYE_Y) - 0.8 * (z - EYE_Z);
    return (0.5 - up / depth * ZOOM) * 100;
}

// Follow a bullet from the gun until it meets a wall. Returns how far it got.
fn bullet_reach(dir_x: f64, dir_z: f64) -> f64 {
    var gone = 0.0;
    for step in 320 {
        let x = GUN_X + dir_x * (gone + 0.1);
        let z = GUN_Z + dir_z * (gone + 0.1);
        if x < -2 || z < -2 || x > GW + 2 || z > GH + 2 { break; }
        if solid(floor(x) as i64, floor(z) as i64) { break; }
        gone = gone + 0.1;
    }
    return gone;
}

export "voxel-smoke" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(SMOKE);
        grid_texture = gfx::texture2d(GW, GH);
        blend = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        build_map();
        built = true;
    }
    let around_walls = toggle("walls");
    let mode = if around_walls { 1 } else { 0 };
    if mode != walk_mode {
        measure_walks(around_walls);
        walk_mode = mode;
    }

    // Everything below depends only on the time, so the timeline can be dragged anywhere.
    let at = time % LOOP;
    let since_pop = at - POP;
    // The smoke claims its cells over three seconds, and thins out at the end of the loop.
    let grow = clamp(since_pop / 3.0, 0.0, 1.0);
    let spread = 1 - (1 - grow) * (1 - grow);
    let strength = 1 - clamp((at - 13.6) / 1.8, 0.0, 1.0);
    let budget = number_control("volume", 210);
    let filled = fill_cells(budget * spread, strength);
    pack_picture(around_walls);

    // Where the gun points: at the pointer, or sweeping across the doorway on its own.
    var aim_x = 20.0;
    var aim_z = 11.0;
    if hover {
        // The pointer is a spot on the screen. Follow its line of sight down to gun height.
        let sx = (px / 160 - 0.5) * 1.6;
        let sy = 0.5 - py / 100;
        let ray_y = -0.8 * ZOOM + 0.6 * sy;
        let ray_z = -0.6 * ZOOM - 0.8 * sy;
        let t = (GUN_H - EYE_Y) / ray_y;
        aim_x = 20.0 + sx * t;
        aim_z = EYE_Z + ray_z * t;
    }
    var pack = Numbers {
        float4 { time as f32, if toggle("cells") { 1.0 } else { 0.0 }, 0.0, atan2(aim_z - GUN_Z, aim_x - GUN_X) as f32 },
        float4 { GUN_X as f32, GUN_Z as f32, if since_pop > 0 { GRENADE_X as f32 } else { -1.0 }, GRENADE_Z as f32 },
        [float4 { 0.0, 0.0, 0.0, 0.0 }; 8],
    };
    var count = 0;
    var flash_x = 0.0;
    var flash_z = 0.0;
    var flash = false;
    for k in 10 {
        // When shot k was fired, and at what. On its own the gun fires two bursts of five; with
        // the pointer over the stage it keeps firing.
        var fired = 0.0;
        var to_x = aim_x;
        var to_z = aim_z;
        if hover {
            if k >= 8 { continue; }
            fired = (floor(at / 0.22) - k) * 0.22;
        } else {
            let burst = k / 5;
            let shot = k % 5;
            fired = 5.6 + burst * 4.0 + shot * 0.2;
            let sweep = if burst == 0 { shot / 4.0 } else { 1 - shot / 4.0 };
            to_x = 18.9 + 2.4 * sweep;
        }
        let age = at - fired;
        if age < 0 || age > HOLE_LIFE || since_pop < 0 { continue; }
        let far = hypot(to_x - GUN_X, to_z - GUN_Z);
        if far < 0.5 { continue; }
        let dir_x = (to_x - GUN_X) / far;
        let dir_z = (to_z - GUN_Z) / far;
        let reach = bullet_reach(dir_x, dir_z);
        // Wide open for the first second, then it eases shut.
        let closing = clamp((age / HOLE_LIFE - 0.35) / 0.65, 0.0, 1.0);
        let open = 1 - closing * closing * (3 - 2 * closing);
        pack.shots[count] = float4 { (GUN_X + dir_x * reach) as f32, (GUN_Z + dir_z * reach) as f32, open as f32, 0.0 };
        count = count + 1;
        if age < 0.07 {
            flash = true;
            flash_x = GUN_X + dir_x * reach;
            flash_z = GUN_Z + dir_z * reach;
        }
    }
    pack.scn.z = count as f32;

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, grid_texture, blend);
    gfx::uniforms(gfx::FRAGMENT, 0, pack);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    // On top of the picture: the grenade in the air, the tracer of a fresh shot, and a readout.
    if since_pop < 0 {
        let u = at / POP;
        let x = mix_value(GUN_X, GRENADE_X, u);
        let z = mix_value(GUN_Z, GRENADE_Z, u);
        let y = 1.4 + 22 * u * (1 - u) - 1.2 * u;
        ell(stage_x(x, 0, z), stage_y(x, 0, z), 1.3, 0.7, "#0a0a0a");
        ell(stage_x(x, y, z), stage_y(x, y, z), 1.0, 1.0, "#3b4a34");
    }
    if flash {
        additive(true);
        let gx = stage_x(GUN_X, GUN_H, GUN_Z);
        let gy = stage_y(GUN_X, GUN_H, GUN_Z);
        line_w(gx, gy, stage_x(flash_x, GUN_H, flash_z), stage_y(flash_x, GUN_H, flash_z), "#ffc860", 0.8);
        radial_glow(gx, gy, 6, "#ffd27a", "#ff8a2000");
        additive(false);
    }
    round_rect(2,89,52,9,1.3,"#071220df");
    label_number(filled, 0, 4, 91, WHITE, 5);
    label("cells of smoke", 4 + (if filled >= 99.5 { 11.5 } else if filled >= 9.5 { 8.0 } else { 4.5 }), 91.6, "#96e8f4", 4);
}
