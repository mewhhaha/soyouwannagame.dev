namespace first_shot_misses_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// A shooter the player has not seen yet opens fire. With the warning on, that first shot is
// aimed to pass beside the player. Everything here is a pure function of the time, so the
// timeline can be scrubbed freely.

let CX = 80.0;
let CY = 54.0;
let DURATION = 3.4;      // seconds per ambush
let ROUNDS = 6;
let FIRE = 1.0;       // when the first shot is fired
let TURN = 1.25;      // the player reacts to the shot, not to the shooter
let RETURN = 2.0;     // the player's answer
let RANGE = 40.0;
let HALF_VIEW = 0.9;  // half the field of view, in radians
let DAMAGE = 35.0;
let LOOP = DURATION * ROUNDS;

// Where the player looks, where the shooter stands relative to that, and how healthy the
// player is. The odd rounds are the dangerous ones: the player starts at 30 health.
let FACE = [-PI / 2, 0.0, PI, -PI / 2, 0.5, PI / 2];
let OFFSET = [2.6, -2.5, 0.25, 1.9, -2.9, 2.2];
let HEALTH = [100.0, 30.0, 100.0, 30.0, 100.0, 30.0];

// Smallest signed turn from one direction to another.
fn turn_between(a: f64, b: f64) -> f64 {
    var d = (b - a) % (2 * PI);
    if d > PI { d -= 2 * PI; }
    if d < -PI { d += 2 * PI; }
    return d;
}

// Is the shooter inside the player's field of view when it fires?
fn seen(r: i64) -> bool { abs(OFFSET[r]) < HALF_VIEW }

// What the first shot does: 0 = hits, 1 = deflected as a warning.
fn warned(r: i64, warning: bool) -> bool { warning && !seen(r) }

fn killed(r: i64, warning: bool) -> bool {
    return !warned(r, warning) && HEALTH[r] - DAMAGE <= 0;
}

// Crisp Art Deco bronze-trimmed HUD frame with corner rivets.
fn deco_panel(x: f64, y: f64, w: f64, h: f64) {
    round_rect(x + 0.8, y + 1.0, w, h, 2.2, "rgba(0,0,0,0.45)");
    round_rect(x, y, w, h, 2.0, "rgba(7,22,28,0.90)");
    box(x + 0.4, y + 0.4, w - 0.8, h - 0.8, "#c9a054");
    box(x + 1.5, y + 1.5, w - 3.0, h - 3.0, "rgba(232,196,118,0.34)");
    // Art Deco brass corner studs.
    ell(x + 2.2, y + 2.2, 0.65, 0.65, "#f0d084");
    ell(x + w - 2.2, y + 2.2, 0.65, 0.65, "#f0d084");
    ell(x + 2.2, y + h - 2.2, 0.65, 0.65, "#f0d084");
    ell(x + w - 2.2, y + h - 2.2, 0.65, 0.65, "#f0d084");
}

// A drowned ballroom, seen from its ceiling. The floor is the picture, so angles and distances on the
// stage are the real ones.
let HALL = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_me;     // x, z, heading, fallen
        vec4 u_foe;    // x, z, heading, how much of them is there
        vec4 u_state;  // time, my recoil, their recoil, half the field of view
    };
    const vec3 EYE = vec3(0.0, 13.0, -6.6);
    """, sculpt::TOOLS, sculpt::PEOPLE, """
    // 1 marble, 2 brass, 3 dark green stone, 4 lamp glass, 5 window, 6 velvet, 7 leaves, 8 wood; 10 up the player, 20 up the masked guest.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y, 1.0);
        vec3 q = vec3(abs(p.x), p.y, p.z);
        // Fluted pillars with stepped brass feet, four of them.
        vec3 c = vec3(q.x - 6.1, p.y, abs(p.z - 0.35) - 3.0);
        float a = atan(c.z, c.x);
        float d = can(c - vec3(0.0, 1.8, 0.0), 0.50 + 0.035 * abs(sin(a * 8.0)), 1.9, 0.02);
        near(hit, d * 0.9, 3.0);
        near(hit, min(can(c - vec3(0.0, 0.12, 0.0), 0.80, 0.12, 0.03), min(can(c - vec3(0.0, 0.32, 0.0), 0.68, 0.10, 0.03), can(c - vec3(0.0, 3.4, 0.0), 0.74, 0.14, 0.03))), 2.0);
        a = mod(a + 0.7853982, 1.5707963) - 0.7853982;
        vec3 l = vec3(length(c.xz) * cos(a), c.y, length(c.xz) * sin(a));
        near(hit, box(l - vec3(0.60, 1.55, 0.0), vec3(0.06, 0.52, 0.10), 0.04), 4.0);
        near(hit, box(l - vec3(0.56, 1.55, 0.0), vec3(0.05, 0.62, 0.15), 0.03), 2.0);
        // Walls with round windows onto the sea.
        c = vec3(mod(p.x + 1.45, 2.9) - 1.45, p.y - 1.5, p.z - 4.9);
        float hole = length(c.xy) - 0.92;
        near(hit, max(-c.z, -hole) , 3.0);
        near(hit, length(vec2(hole, c.z + 0.02)) - 0.11, 2.0);
        near(hit, max(0.25 - c.z, 0.0) + 0.0, 5.0);
        near(hit, min(box(vec3(abs(c.x) - 1.45, c.y, c.z), vec3(0.16, 3.0, 0.18), 0.03), box(vec3(c.x, c.y + 1.35, c.z), vec3(1.5, 0.16, 0.12), 0.02)), 2.0);
        near(hit, 8.4 - q.x, 3.0);
        // Sofas against the walls and palms in brass tubs.
        c = vec3(q.x - 7.7, p.y, p.z - 0.35);
        near(hit, box(c - vec3(0.0, 0.32, 0.0), vec3(0.5, 0.26, 1.25), 0.14), 6.0);
        near(hit, box(c - vec3(0.42, 0.62, 0.0), vec3(0.16, 0.42, 1.25), 0.14), 6.0);
        c = vec3(q.x - 3.05, p.y, p.z - 4.25);
        near(hit, can(c - vec3(0.0, 0.26, 0.0), 0.26 + 0.12 * c.y, 0.26, 0.04), 2.0);
        d = length(c - vec3(0.0, 0.95, 0.0)) - 0.95;
        if (d > 0.2) near(hit, d, 7.0);
        else {
            vec3 b = c - vec3(0.0, 0.62, 0.0);
            float r = length(b.xz), w = 6.2831853 / 9.0, t = atan(b.z, b.x), id = floor(t / w + 0.5);
            t -= id * w;
            vec2 s = r * vec2(cos(t), sin(t));
            float up = 0.75 * sin(min(s.x * 2.0, 2.6)) * (0.75 + 0.25 * sin(id * 2.7));
            near(hit, max(abs(b.y - up + abs(s.y) * 0.8) - 0.018, max(abs(s.y) - 0.17 * sin(clamp(s.x / 0.95, 0.0, 1.0) * 3.0), s.x - 0.95)) * 0.5, 7.0);
        }
        armed = true;
        if (u_foe.w > 0.01) {
            q = p - vec3(u_foe.x, 0.0, u_foe.y);
            q.xz = turn(u_foe.z) * q.xz;
            q.x += 0.12 * u_state.z * smoothstep(0.6, 1.5, q.y);
            q /= u_foe.w;
            float before = hit.x;
            person(hit, q, 0.75, 0.6, false, 20.0);
            // A white rabbit mask from the party.
            vec3 h = q - vec3(0.055, 1.635, 0.0);
            near(hit, max(egg(h - vec3(0.035, -0.005, 0.0), vec3(0.115, 0.14, 0.108)), 0.045 - h.x), 27.0);
            h.z = abs(h.z);
            near(hit, egg(h - vec3(0.02, 0.24, 0.05), vec3(0.025, 0.15, 0.036)), 27.0);
            if (hit.x < before) hit.x *= u_foe.w;
        }
        q = p - vec3(u_me.x, 0.0, u_me.y);
        q.xz = turn(u_me.z) * q.xz;
        if (u_me.w > 0.0) {
            q.y -= 0.16 * u_me.w;
            q.xy = turn(1.45 * u_me.w) * q.xy;
        }
        q.x += 0.12 * u_state.y * smoothstep(0.6, 1.5, q.y);
        person(hit, q, 0.75, 0.55, false, 10.0);
        // Braces over the shirt.
        near(hit, max(length(vec2(abs(q.z) - 0.09, 0.0)) - 0.014, egg(q - vec3(0.0, 1.16, 0.0), vec3(0.185, 0.27, 0.23))), 12.0);
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 marble(vec2 p) {
        // A sunburst of brass in a chequered floor.
        float r = length(p - vec2(0.0, -0.4)), a = atan(p.x, p.y + 0.4);
        float vein = pow(1.0 - abs(2.0 * fbm(p * 1.4 + fbm(p * 2.0)) - 1.0), 9.0);
        vec2 q = vec2(p.x + p.y, p.x - p.y) * 0.72;
        float board = mod(floor(q.x) + floor(q.y), 2.0);
        vec3 black = mix(vec3(0.016, 0.030, 0.032), vec3(0.16, 0.20, 0.19), vein), cream = mix(vec3(0.44, 0.41, 0.35), vec3(0.20, 0.17, 0.14), vein * 0.7);
        vec3 col = mix(black, cream, board);
        if (r < 2.35) {
            float ray = abs(fract(a / 6.2831853 * 16.0) - 0.5) * 2.0;
            col = ray > 0.5 + 0.12 * r ? cream : black;
            if (r < 0.62) col = black;
        }
        vec2 f = abs(fract(q) - 0.5);
        float line = r > 2.35 ? smoothstep(0.487, 0.492, max(f.x, f.y)) : 0.0;
        line = max(line, max(smoothstep(0.045, 0.03, abs(r - 2.35)), smoothstep(0.03, 0.02, abs(r - 0.62))));
        return mix(col, vec3(0.80, 0.52, 0.20), line);
    }
    vec3 paint_of(float kind, vec3 p) {
        if (kind < 1.5) return marble(p.xz);
        if (kind < 2.5) return vec3(0.80, 0.50, 0.19);
        if (kind < 3.5) return mix(vec3(0.025, 0.11, 0.10), vec3(0.09, 0.24, 0.20), fbm(vec2(p.x + p.z, p.y) * 2.2));
        if (kind < 6.5) return vec3(0.42, 0.03, 0.05);
        if (kind < 7.5) return mix(vec3(0.04, 0.16, 0.05), vec3(0.16, 0.36, 0.09), vnoise(p.xz * 8.0));
        bool guest = kind > 19.0;
        float k = kind - (guest ? 20.0 : 10.0);
        if (k > 6.5) return vec3(0.92, 0.88, 0.80);
        if (k > 5.5) return vec3(0.10, 0.09, 0.08);
        if (k < 0.5) return guest ? vec3(0.09, 0.05, 0.12) : vec3(0.82, 0.76, 0.62);
        if (k < 1.5) return vec3(0.84, 0.56, 0.42);
        if (k < 2.5) return vec3(0.24, 0.12, 0.06);
        if (k < 3.5) return guest ? vec3(0.08, 0.05, 0.09) : vec3(0.10, 0.18, 0.30);
        return guest ? vec3(0.03) : vec3(0.18, 0.09, 0.04);
    }
    void main() {
        vec2 stage = uv * vec2(160.0, 100.0);
        vec3 o = EYE, d = normalize(vec3((stage.x - 80.0) * 0.1, 0.0, (50.0 - stage.y) * 0.1) - EYE);
        vec2 hit = march(o, d, 8.0, 26.0, 100);
        vec3 p = o + d * hit.x, n = facing(p, 0.004), col;
        float t = u_state.x;
        if (hit.y > 3.5 && hit.y < 4.5) col = vec3(3.2, 1.9, 0.75);
        else if (hit.y > 4.5 && hit.y < 5.5) col = vec3(0.03, 0.55, 0.62) * (0.5 + 1.2 * vnoise(p.xy * vec2(2.0, 0.6) + vec2(t * 0.2, 0.0)));
        else {
            vec3 paint = paint_of(hit.y, p);
            float ao = corners(p, n, 0.11);
            // A chandelier above, wall lamps at the pillars, and the sea outside.
            vec3 way = vec3(0.8, 6.2, -1.2) - p;
            float far = length(way);
            way /= far;
            float open = shadow(p + n * 0.03, way, far - 0.5, 5.0);
            vec3 lit = vec3(1.0, 0.76, 0.46) * 30.0 * open * max(dot(n, way), 0.0) / (5.0 + far * far);
            lit += vec3(0.07, 0.15, 0.17) * ao * (0.8 + 0.2 * n.y);
            for (int i = 0; i < 4; i++) {
                vec3 lamp = vec3(i < 2 ? -6.1 : 6.1, 1.5, i == 0 || i == 2 ? -2.65 : 3.35) - p;
                float away = max(length(lamp) - 0.6, 0.1);
                lit += vec3(1.0, 0.56, 0.20) * 1.1 * ao * (0.4 + 0.6 * max(dot(n, normalize(lamp)), 0.0)) / (0.5 + away * away);
            }
            float blue = smoothstep(0.6, 0.0, abs(mod(p.x + 1.45 + 0.35 * (4.9 - p.z), 2.9) - 1.45) - 0.5) * smoothstep(1.2, 4.6, p.z);
            lit += vec3(0.04, 0.50, 0.56) * blue * ao * (0.6 + 0.8 * vnoise(p.xz * 2.0 + t * 0.4));
            // Shots light the room for an instant.
            vec3 flash = vec3(u_foe.x + 0.9 * cos(u_foe.z), 1.35, u_foe.y + 0.9 * sin(u_foe.z)) - p;
            lit += vec3(1.0, 0.6, 0.25) * 5.0 * u_state.z / (0.5 + dot(flash, flash));
            flash = vec3(u_me.x + 0.9 * cos(u_me.z), 1.35, u_me.y + 0.9 * sin(u_me.z)) - p;
            lit += vec3(0.5, 0.8, 1.0) * 5.0 * u_state.y / (0.5 + dot(flash, flash));
            col = paint * lit;
            float gloss = hit.y < 1.5 ? 0.6 : hit.y < 2.5 ? 1.0 : 0.15;
            vec3 back = reflect(d, n);
            col += gloss * vec3(1.0, 0.72, 0.42) * (0.16 * shine(n, -d, way, 0.30) * open + 0.10 * smoothstep(0.6, 1.0, back.y) * ao);
            // What the player can see, laid over the floor.
            if (p.y < 0.05 && u_me.w < 0.5) {
                vec2 off = p.xz - u_me.xy;
                float r = length(off), at = acos(clamp(dot(off / max(r, 0.01), vec2(cos(u_me.z), sin(u_me.z))), -1.0, 1.0));
                if (r < 5.8 && at < u_state.w) {
                    float rim = smoothstep(0.03, 0.0, (u_state.w - at) * r * 0.5) + smoothstep(0.10, 0.02, 5.8 - r);
                    col += vec3(0.10, 0.42, 0.75) * (0.16 * (1.0 - 0.12 * r) + 0.55 * min(rim, 1.0));
                }
            }
        }
        col = film(vivid(col * 1.15, 1.12));
        vec2 v = uv - 0.5;
        col *= 1.0 - 0.7 * dot(v, v);
        color = vec4(col + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_me: float4, u_foe: float4, u_state: float4 }
var effect = gfx::Pipeline { 0 };

export "first-shot-misses" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(HALL); }
    let warning = toggle("warning");
    let t = time % LOOP;
    let r = min(floor(t / DURATION), ROUNDS - 1.0) as i64;
    let u = t - r * DURATION;

    // Deaths so far from a first shot the player never saw coming.
    var nowhere = 0;
    for k in r {
        if killed(k, warning) && !seen(k) { nowhere += 1; }
    }
    let dies = killed(r, warning);
    if dies && !seen(r) && u >= FIRE { nowhere += 1; }

    let toward = FACE[r] + OFFSET[r];
    let sx = CX + RANGE * cos(toward);
    let sy = CY + 0.8 * RANGE * sin(toward);
    let to_player = atan2(CY - sy, CX - sx);

    // The player's facing: held until the shot, then turns toward the shooter.
    var face = FACE[r];
    if !dies && u > TURN {
        face += turn_between(FACE[r], atan2(sy-CY,sx-CX)) * ease_in_out(clamp((u - TURN) / 0.3, 0.0, 1.0));
    }

    var health = HEALTH[r];
    let hit = !warned(r, warning) && u >= FIRE;
    if hit { health = max(health - DAMAGE, 0.0); }

    let alive = u < RETURN + 0.12 || dies;
    let recoil = if !dies && u >= RETURN && u < RETURN + 0.14 { 1.0 - (u - RETURN) / 0.14 } else { 0.0 };
    let entry = 1.0 - clamp(u / 0.35, 0, 1);
    let leaving = if dies { 1.0 } else { 1.0 - clamp((u - RETURN - 0.02) / 0.1, 0, 1) };
    let shock = clamp(1 - abs(u - FIRE - 0.03) * 9, 0, 1);
    let fall = if dies { ease_in_out(clamp((u - FIRE - 0.08) / 0.45, 0, 1)) } else { 0.0 };
    fill_screen_smooth(effect, Numbers {
        float4 { ((CX - 80) * 0.1) as f32, ((50 - CY) * 0.1) as f32, (0 - face) as f32, fall as f32 },
        float4 { ((sx - 80) * 0.1) as f32, ((50 - sy) * 0.1) as f32, (0 - to_player) as f32, if alive { ((1.0 - 0.35 * entry) * max(leaving, 0.05)) as f32 } else { 0.0 } },
        float4 { t as f32, recoil as f32, shock as f32, HALF_VIEW as f32 },
    });

    if alive {
        if u < FIRE && !seen(r) {
            let head = sculpt::lifted(13.0, -6.6, sx, sy, 2.1);
            let lx = clamp(head.x, 16.0, 144.0);
            let ly = clamp(head.y - 8.5, 19.0, 90.0);
            round_rect(lx - 13.5, ly, 27.0, 5.4, 1.4, "rgba(28,8,14,0.88)");
            box(lx - 13.3, ly + 0.2, 26.6, 5.0, "rgba(255,112,128,0.55)");
            label("UNSEEN", lx, ly + 1.0, "#ffb8c0", 3.4, 1);
        }
    }

    // Blazing golden-amber first shot tracer streak & ricochet sparks!
    if u >= FIRE && u < FIRE + 0.52 {
        let side = if OFFSET[r] > 0 { 1.0 } else { -1.0 };
        var ex = CX;
        var ey = CY;
        let is_warn = warned(r, warning);
        if is_warn {
            ex = CX - sin(to_player) * 9 * side;
            ey = CY + cos(to_player) * 9 * side;
        }
        let gun = sculpt::lifted(13.0, -6.6, sx + cos(to_player) * 8.8, sy + sin(to_player) * 8.8, 1.345);
        let mx = gun.x;
        let my = gun.y;
        let mark = sculpt::lifted(13.0, -6.6, ex, ey, 1.3);
        ex = mark.x;
        ey = mark.y;
        let dx = ex - mx;
        let dy = ey - my;
        let reach = if is_warn { 2.15 } else { 1.0 };
        let k = clamp((u - FIRE) / 0.075, 0.0, 1.0);
        let fade = 1.0 - (u - FIRE) / 0.52;
        let tx = mx + dx * reach * k;
        let ty = my + dy * reach * k;

        additive(true);
        opacity(fade);
        // Blazing muzzle flare at barrel.
        if u < FIRE + 0.16 {
            let mf = 1.0 - (u - FIRE) / 0.16;
            radial_glow(mx, my, 8.5 * mf + 2.0, "rgba(255,232,140,0.95)", "rgba(255,130,30,0.0)");
            for sp in 6 {
                let sa = to_player + (sp - 2.5) * 0.32;
                line_w(mx, my, mx + cos(sa) * 5.5 * mf, my + sin(sa) * 5.5 * mf, "#fff4b8", 0.6);
            }
        }
        // Layered glowing golden-amber tracer streak.
        line_w(mx, my, tx, ty, "rgba(255,152,32,0.55)", 3.2);
        line_w(mx, my, tx, ty, "#ffd24c", 1.5);
        line_w(mx, my, tx, ty, "#ffffff", 0.55);

        // Ricochet sparks at the missed graze / wall impact point!
        if is_warn && k > 0.7 {
            let sp_u = clamp((u - FIRE - 0.06) / 0.42, 0.0, 1.0);
            let rx = mx + dx * reach;
            let ry = my + dy * reach;
            radial_glow(rx, ry, 5.5 * (1.0 - sp_u) + 1.0, "rgba(255,220,110,0.85)", "rgba(255,120,20,0.0)");
            for s in 7 {
                let sa = to_player + PI + (s - 3) * 0.44;
                let sd = (3.5 + (s % 3) * 2.4) * sp_u;
                line_w(rx + cos(sa) * sd * 0.45, ry + sin(sa) * sd * 0.45,
                       rx + cos(sa) * sd, ry + sin(sa) * sd, "#ffe896", 0.65);
            }
            // Also a tiny near-miss air spark as the shot passes the player.
            radial_glow(ex, ey, 4.0 * (1.0 - sp_u) + 0.5, "rgba(255,215,100,0.45)", "rgba(255,215,100,0.0)");
        }
        opacity(1);
        additive(false);
    }

    // Impact ring & damage / warning shot callout.
    if u >= FIRE + 0.07 && u < FIRE + 0.92 {
        let a = (u - FIRE - 0.07) / 0.85;
        opacity(1.0 - a);
        if hit {
            ring_w(CX, CY, 6 + 15 * a, "#ff4759", 1.2);
            round_rect(CX + 6.5, CY - 24.5 - 6 * a, 16.0, 6.2, 1.5, "rgba(42,8,14,0.88)");
            label("-35", CX + 14.5, CY - 23.4 - 6 * a, "#ff8b96", 4.6, 1);
        } else {
            ring_w(CX, CY, 8 + 11 * a, "#96e8ff", 0.85, 2.0, 1.8);
            let ly = CY - 27.0 - 4.0 * a;
            round_rect(CX - 23.0, ly, 46.0, 6.0, 1.6, "rgba(6,24,28,0.88)");
            box(CX - 22.8, ly + 0.2, 45.6, 5.6, "rgba(116,242,208,0.5)");
            label("WARNING SHOT", CX, ly + 1.1, "#7ef5d8", 3.9, 1);
        }
        opacity(1);
    }

    // Return fire.
    if !dies && u >= RETURN && u < RETURN + 0.12 {
        let gun = sculpt::lifted(13.0, -6.6, CX + 8.8 * cos(face), CY + 8.8 * sin(face), 1.345);
        let px0 = gun.x;
        let py0 = gun.y;
        let chest = sculpt::lifted(13.0, -6.6, sx, sy, 1.2);
        additive(true);
        radial_glow(px0, py0, 6.5, "rgba(170,240,255,0.95)", "rgba(80,190,255,0.0)");
        line_w(px0, py0, chest.x, chest.y, "rgba(110,220,255,0.7)", 2.2);
        line_w(px0, py0, chest.x, chest.y, "#ffffff", 0.8);
        additive(false);
    }
    if !dies && u >= RETURN + 0.1 && u < RETURN + 0.45 {
        let a = (u - RETURN - 0.1) / 0.35;
        additive(true);
        opacity(1.0 - a);
        radial_glow(sx, sy - 6, 8.0 * (1.0 - a) + 2.0, "rgba(255,235,170,0.85)", "rgba(255,150,60,0.0)");
        ring_w(sx, sy - 6, 3.0 + 11.0 * a, "#fff2c6", 0.9);
        opacity(1);
        additive(false);
    }

    if dies && u >= FIRE + 0.2 {
        round_rect(CX - 22.0, CY + 10, 44.0, 6.2, 1.6, "rgba(38,6,12,0.90)");
        box(CX - 21.8, CY + 10.2, 43.6, 5.8, "rgba(255,92,110,0.65)");
        label("FROM NOWHERE", CX, CY + 11.2, "#ff9aa5", 3.9, 1);
    }

    // Art Deco bronze-trimmed Health & Deaths From Nowhere HUD.
    deco_panel(3.0, 2.5, 58.0, 15.0);
    label("HEALTH", 7.0, 4.6, "#e6c782", 3.4);
    label_number(health, 0, 57.0, 4.6, if health > 40 { "#8cf0be" } else { "#ff7e8a" }, 3.4, 2);
    round_rect(7.0, 10.6, 50.0, 4.2, 1.2, "#12242c");
    let hw = 50.0 * health / 100.0;
    if hw > 0.5 {
        grad_rect(7.0, 10.8, hw, 3.8,
            if health > 40 { "#34d98e" } else { "#ff4759" },
            if health > 40 { "#1a9c64" } else { "#a81e30" }, false);
        rect(7.4, 11.0, max(0.0, hw - 0.8), 0.9, "rgba(255,255,255,0.28)");
    }
    box(7.0, 10.6, 50.0, 4.2, "rgba(214,174,98,0.45)");

    deco_panel(92.0, 2.5, 65.0, 15.0);
    label("DEATHS FROM NOWHERE", 96.0, 4.6, "#e6c782", 3.3);
    label_number(nowhere, 0, 153.0, 9.2, if nowhere > 0 { "#ff6070" } else { "#5ff2ac" }, 6.2, 2);
}
