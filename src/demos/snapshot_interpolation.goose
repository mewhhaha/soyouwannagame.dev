namespace snapshot_interpolation_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// Another player's real path. The server knows it exactly, but only sends a snapshot of it
// `rate` times a second, and each snapshot takes LATENCY seconds to arrive.
let LATENCY = 0.1;
let LEFT = 14.0;      // x of the timeline's left end
let NOW = 150.0;      // x of "now" on the timeline
let SPAN = 1.2;       // seconds shown on the timeline

fn truth(t: f64) -> f64, f64 {
    return 80 + 60 * sin(t), 38 + 20 * sin(1.7 * t + 0.8);
}

// Where the client draws the other player at time t.
// Without interpolation it jumps to each snapshot as it arrives. With it, the client draws one
// snapshot interval in the past, so there are always two snapshots to blend between.
fn shown(t: f64, rate: f64, interp: bool) -> f64, f64 {
    let newest = floor((t - LATENCY) * rate);
    if !interp { return truth(newest / rate); }
    let ax, ay = truth((newest - 1) / rate);
    let bx, by = truth(newest / rate);
    let u = (t - LATENCY) * rate - newest;
    return ax + (bx - ax) * u, ay + (by - ay) * u;
}

// Where on the timeline server time `s` sits.
fn along(t: f64, s: f64) -> f64 { return NOW - (t - s) * (NOW - LEFT) / SPAN; }

// ---- the picture ----
let TRACK = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;       // seconds, how many flags
        vec4 u_kart[2];    // the kart you see, then the real one: x, z, heading, wheels
        vec4 u_flag[8];    // the snapshots that arrived: x, z, height
    };
    const vec3 EYE = vec3(0.0, 12.5, -7.5);
    const vec3 SUN = vec3(-0.62, 0.56, 0.38);
    """, sculpt::TOOLS, """
    // +0 paint, +1 rubber, +2 metal, +3 suit, +4 helmet, +5 visor, +6 white.
    void kart(inout vec2 hit, vec3 p, float roll, float kind) {
        float d = length(p - vec3(0.0, 0.3, 0.0)) - 1.05;
        if (d > 0.3) { near(hit, d, kind); return; }
        p.y -= 0.012 * sin(roll * 2.0);
        vec3 m = vec3(p.x, p.y, abs(p.z));
        for (int i = 0; i < 2; i++) {
            vec3 w = m - vec3(i == 0 ? 0.46 : -0.42, 0.17, 0.40);
            float r = i == 0 ? 0.15 : 0.19;
            near(hit, can(w.xzy, r, 0.09, 0.03), kind + 1.0);
            near(hit, can(w.xzy - vec3(0.0, 0.05, 0.0), r * 0.55, 0.06, 0.01), kind + 2.0);
        }
        near(hit, box(p - vec3(0.02, 0.17, 0.0), vec3(0.55, 0.055, 0.22), 0.04), kind + 2.0);
        // Nose, side pods, seat, engine and a wing.
        vec3 q = p - vec3(0.44, 0.24, 0.0);
        near(hit, box(q, vec3(0.30, 0.09 - 0.14 * q.x, 0.17 - 0.10 * q.x), 0.05), kind);
        near(hit, box(p - vec3(0.74, 0.14, 0.0), vec3(0.09, 0.05, 0.36), 0.03), kind + 6.0);
        near(hit, box(m - vec3(-0.02, 0.24, 0.30), vec3(0.27, 0.09, 0.09), 0.05), kind);
        near(hit, box(p - vec3(-0.27, 0.36, 0.0), vec3(0.05, 0.20, 0.17), 0.04), kind + 1.0);
        near(hit, box(p - vec3(-0.47, 0.30, 0.0), vec3(0.13, 0.11, 0.16), 0.03), kind + 2.0);
        near(hit, limb(m, vec3(-0.55, 0.34, 0.12), vec3(-0.76, 0.42, 0.13), 0.035, 0.05), kind + 2.0);
        near(hit, min(box(p - vec3(-0.62, 0.62, 0.0), vec3(0.11, 0.022, 0.38), 0.015), box(m - vec3(-0.62, 0.62, 0.38), vec3(0.13, 0.08, 0.015), 0.01)), kind);
        near(hit, limb(m, vec3(-0.52, 0.34, 0.16), vec3(-0.60, 0.61, 0.16), 0.02, 0.02), kind + 2.0);
        // The driver leans on the wheel.
        near(hit, blend(limb(p, vec3(-0.17, 0.34, 0.0), vec3(-0.12, 0.60, 0.0), 0.13, 0.12), limb(m, vec3(-0.11, 0.62, 0.13), vec3(0.17, 0.46, 0.09), 0.062, 0.045), 0.05), kind + 3.0);
        q = p - vec3(0.20, 0.45, 0.0);
        q.xy = turn(-0.9) * q.xy;
        near(hit, hoop(q, 0.10, 0.018), kind + 1.0);
        near(hit, length(p - vec3(-0.08, 0.83, 0.0)) - 0.165, kind + 4.0);
        near(hit, max(length(p - vec3(-0.07, 0.83, 0.0)) - 0.168, max(abs(p.y - 0.83) - 0.05, 0.02 - p.x)), kind + 5.0);
    }
    // 1 grass, 2 dirt, 3 kerb, 4 tyre, 5 trunk, 6 leaves, 7 pole, 8 flag, 9 base, 10 stand. 20 the kart you see, 30 the real one.
    vec2 scene(vec3 p) {
        vec2 a = abs(p.xz - vec2(0.0, 1.2)) - vec2(7.0, 2.95);
        float edge = length(max(a, 0.0)) + min(max(a.x, a.y), 0.0) - 0.0;
        float rough = 0.025 * vnoise(p.xz * 3.0) + 0.012 * vnoise(p.xz * 11.0);
        vec2 hit = edge < 0.0 ? vec2(p.y + 0.05 - rough, 2.0) : vec2((p.y - 0.16 * smoothstep(0.35, 0.8, edge) * vnoise(p.xz * 17.0) - 0.1 * smoothstep(0.35, 0.8, edge) * vnoise(p.xz * 2.0)) * 0.6, 1.0);
        near(hit, max(box(vec3(edge - 0.10, p.y, 0.0), vec3(0.13, 0.07 - 0.25 * max(-(edge - 0.10), 0.0), 1.0), 0.03), -1.0), 3.0);
        // Tyres in the corners.
        vec3 c = vec3(abs(p.x) - 6.62, p.y, abs(p.z - 1.2) - 2.58);
        c.xz = abs(c.xz - vec2(-0.0, 0.0)) - vec2(0.21, 0.0);
        c.y = mod(p.y, 0.17) - 0.085;
        near(hit, max(max(hoop(c, 0.135, 0.078), p.y - 0.50), -p.y), 4.0);
        // Trees behind the grass bank.
        for (int i = 0; i < 9; i++) {
            float h = hash11(float(i) + 2.0);
            vec3 q = p - vec3(-7.9 + 2.0 * float(i), 0.0, i % 2 == 0 ? 4.85 : 5.4);
            if (i > 6) q = p - vec3(i == 7 ? -7.8 : 7.8, 0.0, 1.0 + 1.6 * (h - 0.5));
            float d = length(q - vec3(0.0, 0.8, 0.0)) - 1.15;
            if (d > 0.3) { near(hit, d, 6.0); continue; }
            near(hit, limb(q, vec3(0.0), vec3(0.0, 0.7, 0.0), 0.09, 0.06), 5.0);
            float leaf = blend(length(q - vec3(0.0, 0.95, 0.0)) - 0.50, length(q - vec3(0.26, 1.25, 0.1)) - 0.32, 0.15);
            leaf += 0.16 * (0.5 - vnoise(q.xz * 7.0 + q.y * 4.0)) + 0.10 * (0.5 - vnoise(q.xy * 15.0 + q.z * 9.0));
            near(hit, leaf * 0.7, 6.0);
        }
        for (int i = 0; i < 8; i++) {
            if (float(i) >= u_time.y) break;
            vec3 q = p - vec3(u_flag[i].x, 0.0, u_flag[i].y);
            float tall = u_flag[i].z, d = length(q - vec3(0.2, clamp(q.y, 0.0, tall), 0.0)) - 0.5;
            if (d > 0.3) { near(hit, d, 7.0); continue; }
            near(hit, limb(q, vec3(0.0), vec3(0.0, tall, 0.0), 0.022, 0.016), 7.0);
            near(hit, can(q, 0.17, 0.05, 0.02), 9.0);
            vec3 f = q - vec3(0.25, tall - 0.17, 0.0);
            f.z += 0.05 * sin(f.x * 9.0 - u_time.x * 8.0 + float(i)) * smoothstep(-0.25, 0.1, f.x);
            near(hit, box(f, vec3(0.24, 0.15, 0.012), 0.01) * 0.7, 8.0);
        }
        for (int i = 0; i < 2; i++) {
            vec3 q = p - vec3(u_kart[i].x, -0.02, u_kart[i].y);
            q.xz = turn(u_kart[i].z) * q.xz;
            kart(hit, q, u_kart[i].w, i == 0 ? 20.0 : 30.0);
        }
        return hit;
    }
    """, sculpt::RAYS, """
    void main() {
        vec2 s = uv * vec2(160.0, 100.0);
        vec3 o = EYE, d = normalize(vec3((s.x - 80.0) * 0.1, 0.0, (50.0 - s.y) * 0.1) - EYE);
        vec2 hit = march(o, d, 9.0, 26.0, 110);
        vec3 p = o + d * hit.x, n = facing(p, 0.006), paint = vec3(0.3), glow = vec3(0.0), sun = normalize(SUN);
        float kind = hit.y, rough = 0.6, t = u_time.x;
        float broad = fbm(p.xz * 1.1), fine = vnoise(p.xz * 13.0);
        if (kind < 1.5) {
            float band = step(0.5, fract((p.x + p.z * 0.4) * 0.45));
            paint = mix(vec3(0.035, 0.12, 0.015), vec3(0.11, 0.21, 0.03), 0.6 * broad + 0.4 * band) * (0.6 + 0.7 * fine);
            float pick = hash21(floor(p.xz * 6.0));
            if (pick > 0.975 && length(fract(p.xz * 6.0) - 0.5) < 0.3) paint = pick > 0.988 ? vec3(0.95, 0.90, 0.80) : vec3(0.95, 0.66, 0.10);
        }
        else if (kind < 2.5) {
            paint = mix(vec3(0.17, 0.080, 0.035), vec3(0.33, 0.18, 0.085), broad) * (0.82 + 0.3 * fine);
            // Wheel ruts from earlier laps swing round the field.
            float r = length((p.xz - vec2(0.0, 1.2)) / vec2(6.0, 2.0) + 0.10 * vnoise(p.xz * 0.6));
            float ruts = smoothstep(0.35, 0.5, abs(fract(r * 11.0) - 0.5)) * smoothstep(0.35, 0.6, vnoise(p.xz * 1.3 + 5.0));
            paint *= 1.0 - 0.34 * ruts;
            paint = mix(paint, vec3(0.40, 0.26, 0.15), smoothstep(0.62, 0.8, vnoise(p.xz * 5.0)) * 0.4);
        }
        else if (kind < 3.5) { vec2 a = abs(p.xz - vec2(0.0, 1.2)) - vec2(7.0, 2.95); float along = a.x > a.y ? p.z : p.x; paint = fract(along * 1.05) > 0.5 ? vec3(0.76, 0.05, 0.05) : vec3(0.84, 0.82, 0.78); paint *= 0.8 + 0.25 * fine; }
        else if (kind < 4.5) paint = mod(floor(p.y / 0.17), 2.0) > 0.5 ? vec3(0.74, 0.72, 0.68) : vec3(0.70, 0.06, 0.05);
        else if (kind < 5.5) paint = vec3(0.24, 0.14, 0.08);
        else if (kind < 6.5) paint = mix(vec3(0.05, 0.17, 0.04), vec3(0.26, 0.38, 0.07), 0.5 * smoothstep(0.6, 1.5, p.y) + 0.5 * fine);
        else if (kind < 7.5) paint = vec3(0.80, 0.76, 0.68);
        else if (kind < 8.5) { paint = vec3(1.0, 0.62, 0.04); glow = vec3(0.35, 0.18, 0.0); }
        else if (kind < 9.5) { paint = vec3(1.0, 0.62, 0.04); glow = vec3(0.6, 0.32, 0.02); }
        else {
            float part = kind - 20.0;
            if (part < 0.5) { paint = vec3(0.01, 0.52, 0.38); rough = 0.2; }
            else if (part < 1.5) paint = vec3(0.045, 0.045, 0.05);
            else if (part < 2.5) { paint = vec3(0.50, 0.52, 0.56); rough = 0.25; }
            else if (part < 3.5) paint = vec3(0.85, 0.42, 0.06);
            else if (part < 4.5) { paint = vec3(0.92, 0.88, 0.80); rough = 0.2; }
            else if (part < 5.5) { paint = vec3(0.02, 0.03, 0.05); rough = 0.12; }
            else paint = vec3(0.85, 0.85, 0.82);
        }
        float ao = corners(p, n, 0.08), open = (dot(n, sun) > 0.0 ? shadow(p + n * 0.015, sun, 5.0, 10.0) : 0.0);
        vec3 lit = vec3(1.55, 1.12, 0.72) * 1.35 * max(dot(n, sun), 0.0) * open + mix(vec3(0.24, 0.17, 0.10), vec3(0.20, 0.27, 0.42), n.y * 0.5 + 0.5) * ao;
        vec3 col = paint * lit + glow + vec3(1.3, 1.0, 0.7) * shine(n, -d, sun, rough) * open * 0.45;
        if (kind > 29.5) {
            // The real kart is a ghost: the client never gets to see it.
            float edge = pow(1.0 - max(dot(n, -d), 0.0), 1.3);
            col = vec3(0.42, 0.45, 0.52) * (0.45 + 0.5 * max(dot(n, sun), 0.0)) + vec3(0.9, 1.0, 1.2) * edge * 0.75;
        }
        vec2 v = uv - 0.5;
        color = vec4(film(vivid(col, 1.1)) * (1.0 - 0.7 * dot(v, v)), 1.0);
    }
    """);

struct Numbers { u_time: float4, u_kart: float4[2], u_flag: float4[8] }
var effect = gfx::Pipeline { 0 };

// Which way the real player was heading at time t.
fn heading(t: f64) -> f64 {
    let ax, ay = truth(t - 0.01);
    let bx, by = truth(t + 0.01);
    return atan2(by - ay, bx - ax);
}

export "snapshot-interpolation" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let rate = number_control("rate", 5);
    let interp = toggle("interp");
    let t = time + 1.0;

    let newest = floor((t - LATENCY) * rate);
    // The server time the drawn player stands at.
    let drawn = if interp { t - LATENCY - 1.0 / rate } else { newest / rate };

    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(TRACK); }
    // The real player, which the client never sees, and the one the client draws.
    let rx, ry = truth(t);
    let sx, sy = shown(t, rate, interp);
    // The snapshots that have arrived lately: gold flags where the player was.
    var flags = [float4 { 0.0, 0.0, 0.0, 0.0 }; 8];
    let many = min(8, max(2, rate as i64)) as i64;
    for k in many {
        let x, y = truth((newest - k) / rate);
        flags[k] = float4 { ((x - 80) * 0.1) as f32, ((50 - y) * 0.1) as f32, (1.3 * (1 - k / (many + 2.0))) as f32, 0.0 };
    }
    fill_screen_smooth(effect, Numbers {
        float4 { time as f32, many as f32, 0.0, 0.0 },
        [float4 { ((sx - 80) * 0.1) as f32, ((50 - sy) * 0.1) as f32, (-heading(drawn)) as f32, (time * 20) as f32 },
         float4 { ((rx - 80) * 0.1) as f32, ((50 - ry) * 0.1) as f32, (-heading(t)) as f32, (time * 20 + 1) as f32 }],
        flags,
    });
    // Short trail of where the client has drawn the player, one dot per frame at 60 fps.
    // Jumps show up as gaps, smooth movement as an even line.
    additive(true);
    for k in 34 {
        if k < 5 { continue; }
        let x, y = shown(t - (k + 1) / 60.0, rate, interp);
        opacity(1 - k / 34.0);
        radial_glow(x, y, 2.6, "rgba(120,255,215,0.75)", "#0000");
        ell(x, y, 0.75, 0.75, "#d9fff3");
    }
    opacity(1);
    additive(false);
    let tag = sculpt::lifted(12.5, -7.5, rx, ry, 1.3);
    round_rect(tag.x - 6, tag.y - 6.4, 12, 5.4, 1.6, "rgba(18,24,42,0.8)");
    label("real", tag.x, tag.y - 5.4, WHITE, 3.4, 1.0);

    // Timeline: snapshots leave the server, take a moment to arrive, and the client draws at the
    // mint mark.
    opacity(0.88);
    round_rect(3, 72, 154, 25, 2.4, "#122039");
    round_rect(3, 3, if interp { 50.0 } else { 44.0 }, 9, 2.4, "#122039");
    opacity(1);
    label(if interp { "INTERPOLATED" } else { "LATEST ONLY" }, 7, 5.4, if interp { MINT } else { SUN }, 4.4);
    ell(9, 76.8, 1.4, 1.4, SUN);
    label("snapshots", 12, 74.8, "#d9e0f5", 3.6);
    ell(54, 76.8, 1.4, 1.4, MINT);
    label("drawn", 57, 74.8, "#d9e0f5", 3.6);
    label("now", NOW, 74.8, WHITE, 3.6, 1);
    round_rect(LEFT - 4, 85.4, NOW - LEFT + 6, 1.2, 0.6, "#3c5078");
    let first = ceil((t - SPAN) * rate);
    let count = (floor(t * rate) - first) as i64 + 1;
    for k in count {
        let s = (first + k) / rate;
        let x = along(t, s);
        if x < LEFT - 3 { continue; }
        // Pale until it has arrived.
        let here = s <= t - LATENCY;
        opacity(if here { 1.0 } else { 0.4 });
        round_rect(x - 1.1, if here { 82.0 } else { 83.0 }, 2.2, if here { 8.0 } else { 6.0 }, 1, SUN);
        opacity(1);
    }
    // How far behind "now" the drawn moment is.
    let mx = max(along(t, drawn), LEFT - 4);
    round_rect(mx - 1, 80.6, 2, 14, 1, MINT);
    round_rect(mx, 92.6, NOW - mx, 1.4, 0.7, MINT);
    round_rect(NOW - 1, 80.6, 2, 14, 1, WHITE);
}
