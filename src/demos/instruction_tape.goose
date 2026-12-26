namespace instruction_tape_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// Two brass arms on an alchemist's bench. The floor of the scene is the picture.
let BENCH = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_arms;      // time, angle of the left arm, angle of the right arm, how far the left claw is open
        vec4 u_crystal;   // x, height, z, how far the right claw is open
    };
    const vec3 EYE = vec3(0.0, 13.0, -7.0);
    """, sculpt::TOOLS, """
    const float LONG = 2.9;
    float teeth(vec3 p, float r, float count, float spin, float h) {
        float a = atan(p.z, p.x) + spin, w = 6.2831853 / count, d = length(p.xz);
        a = mod(a + 0.5 * w, w) - 0.5 * w;
        return min(can(p, r, h, 0.02), box(vec3(d * cos(a) - r, p.y, d * sin(a)), vec3(0.09, h, r * w * 0.24), 0.015));
    }
    void arm(inout vec2 hit, vec3 p, float angle, float open, float kind) {
        near(hit, can(p - vec3(0.0, 0.12, 0.0), 1.05, 0.12, 0.05), 1.0);
        near(hit, teeth(p - vec3(0.0, 0.32, 0.0), 0.72, 22.0, angle, 0.07), 1.0);
        near(hit, can(p - vec3(0.0, 0.50, 0.0), 0.48, 0.14, 0.06), kind);
        vec3 q = p;
        q.xz = turn(-angle) * q.xz;
        if (box(q - vec3(1.35, 0.7, 0.0), vec3(2.4, 0.9, 0.9), 0.0) > 0.4) { near(hit, 0.4, kind); return; }
        // Two rails with cross braces, a counterweight behind.
        vec3 m = vec3(q.x, q.y, abs(q.z));
        near(hit, box(m - vec3(1.30, 0.80, 0.15), vec3(1.25, 0.09, 0.035), 0.02), kind);
        float x = mod(q.x, 0.5) - 0.25;
        near(hit, max(limb(vec3(x, q.y, q.z), vec3(-0.22, 0.80, -0.14), vec3(0.22, 0.80, 0.14), 0.03, 0.03), abs(q.x - 1.25) - 1.0), 1.0);
        near(hit, can(q - vec3(0.0, 0.80, 0.0), 0.34, 0.15, 0.04), 1.0);
        near(hit, length(q - vec3(0.0, 0.97, 0.0)) - 0.17, 5.0);
        near(hit, box(q - vec3(-0.55, 0.80, 0.0), vec3(0.28, 0.17, 0.26), 0.06), 1.0);
        // The wrist and three claws over the end of the arm.
        q.x -= LONG;
        near(hit, can(q - vec3(-0.18, 0.86, 0.0), 0.24, 0.12, 0.04), kind);
        near(hit, hoop(q - vec3(0.0, 1.02, 0.0), 0.30, 0.055), 1.0);
        float a = atan(q.z, q.x), r = length(q.xz);
        a = mod(a + 1.0471976, 2.0943951) - 1.0471976;
        vec3 c = vec3(r * cos(a), q.y, r * sin(a));
        near(hit, min(limb(c, vec3(0.30, 1.02, 0.0), vec3(0.46 + 0.14 * open, 0.78, 0.0), 0.05, 0.045), limb(c, vec3(0.46 + 0.14 * open, 0.78, 0.0), vec3(0.24 + 0.34 * open, 0.50, 0.0), 0.045, 0.02)), kind);
    }
    float crystal(vec3 p) {
        p.xz = turn(u_arms.x * 1.3) * p.xz;
        // A six-sided stone with two points.
        vec3 q = abs(p);
        float six = max(q.x * 0.866 + q.z * 0.5, q.z);
        return max(six - 0.27, (six * 1.15 + q.y) * 0.656 - 0.36);
    }
    // 1 brass, 2 bench, 3 bronze arm, 4 blue arm, 5 ruby, 6 crystal, 7 glass and drink, 8 cork and wood, 9 paper, 10 leather, 11 wax, 12 flame, 13 dark cloth.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y + 0.012 * smoothstep(0.47, 0.5, abs(fract(p.z * 0.62) - 0.5)), 2.0);
        arm(hit, p - vec3(-2.9, 0.0, 0.4), u_arms.y, u_arms.w, 3.0);
        arm(hit, p - vec3(2.9, 0.0, 0.4), u_arms.z, u_crystal.w, 4.0);
        // The bowl under the handoff.
        vec3 q = p - vec3(0.0, 0.0, -2.05);
        near(hit, max(abs(length(q - vec3(0.0, 0.62, 0.0)) - 0.66) - 0.04, q.y - 0.42), 1.0);
        near(hit, hoop(q - vec3(0.0, 0.42, 0.0), 0.63, 0.05), 1.0);
        near(hit, crystal(p - u_crystal.xyz) * 0.9, 6.0);
        // Round flasks with something glowing in them.
        for (int i = 0; i < 3; i++) {
            q = p - (i == 0 ? vec3(-6.9, 0.0, 3.2) : i == 1 ? vec3(-5.7, 0.0, 4.2) : vec3(6.0, 0.0, 4.1));
            float s = i == 1 ? 0.75 : 1.0;
            float d = blend(length(q - vec3(0.0, 0.50 * s, 0.0)) - 0.52 * s, can(q - vec3(0.0, 1.15 * s, 0.0), 0.15 * s, 0.38 * s, 0.03), 0.18);
            near(hit, max(d, 0.02 - q.y), 7.0);
            near(hit, can(q - vec3(0.0, 1.58 * s, 0.0), 0.13 * s, 0.10, 0.03), 8.0);
        }
        // Books, a scroll, candles.
        q = p - vec3(6.95, 0.0, 2.3);
        q.xz = turn(0.25) * q.xz;
        for (int i = 0; i < 3; i++) {
            vec3 b = q - vec3(0.0, 0.16 + 0.31 * float(i), 0.0);
            b.xz = turn(0.22 * float(i)) * b.xz;
            near(hit, box(b, vec3(0.58, 0.115, 0.80), 0.01), 9.0);
            near(hit, min(box(vec3(b.x, abs(b.y) - 0.13, b.z), vec3(0.64, 0.022, 0.86), 0.015), box(b - vec3(-0.62, 0.0, 0.0), vec3(0.03, 0.15, 0.86), 0.02)), 10.0 + 0.1 * float(i));
        }
        q = vec3(abs(p.x + 0.05) - 0.33, p.y, p.z - 4.15 - 0.2 * sign(p.x));
        float tall = p.x > 0.0 ? 0.55 : 0.85;
        near(hit, can(q - vec3(0.0, 0.05, 0.0), 0.36, 0.05, 0.03), 1.0);
        near(hit, can(q - vec3(0.0, tall * 0.5, 0.0), 0.16, tall * 0.5, 0.04), 11.0);
        near(hit, egg(q - vec3(0.03 * sin(u_arms.x * 9.0 + p.x), tall + 0.17, 0.0), vec3(0.07, 0.16, 0.07)), 12.0);
        q = p - vec3(-6.7, 0.10, -0.5);
        q.xz = turn(0.35) * q.xz;
        near(hit, box(q - vec3(0.0, -0.085, 0.0), vec3(0.75, 0.012, 1.0), 0.005), 9.1);
        near(hit, limb(q, vec3(-0.75, 0.0, 1.0), vec3(0.75, 0.0, 1.0), 0.10, 0.10), 9.1);
        near(hit, limb(q, vec3(-0.75, 0.0, -1.0), vec3(0.75, 0.0, -1.0), 0.10, 0.10), 9.1);
        return hit;
    }
    """, sculpt::RAYS, """
    void main() {
        vec2 stage = uv * vec2(160.0, 100.0);
        vec3 o = EYE, d = normalize(vec3((stage.x - 80.0) * 0.1, 0.0, (50.0 - stage.y) * 0.1) - EYE);
        vec2 hit = march(o, d, 9.0, 24.0, 110);
        vec3 p = o + d * hit.x, n = facing(p, 0.003), paint = vec3(0.4), glow = vec3(0.0);
        float metal = 0.0, rough = 0.5, kind = hit.y;
        if (kind < 1.5) { paint = vec3(0.90, 0.55, 0.21); metal = 1.0; rough = 0.28; }
        else if (kind < 2.5) {
            // Walnut boards with two brass circles let into them.
            float board = floor(p.z * 0.62), grain = fbm(vec2(p.x * 0.7 + board * 7.0, p.z * 9.0));
            paint = mix(vec3(0.075, 0.030, 0.016), vec3(0.24, 0.105, 0.045), grain) * (0.8 + 0.4 * hash11(board + 9.0));
            rough = 0.38;
            vec2 q = vec2(abs(p.x) - 2.9, p.z - 0.4);
            float r = length(q), a = atan(q.y, q.x), gold = max(smoothstep(0.03, 0.02, abs(r - 3.15)), smoothstep(0.025, 0.015, abs(r - 2.55)));
            gold = max(gold, smoothstep(0.03, 0.015, abs(fract(a * 24.0 / 6.2831853) - 0.5) * r * 0.26 - 0.0) * step(2.62, r) * step(r, 3.05));
            // A triangle and a square inside, as in old drawings of the elements.
            float w = mod(a + 1.5707963, 2.0943951) - 1.0471976;
            gold = max(gold, smoothstep(0.03, 0.015, abs(r * cos(w) - 1.25)) * step(r, 2.52));
            w = mod(a, 1.5707963) - 0.7853982;
            gold = max(gold, smoothstep(0.03, 0.015, abs(r * cos(w) - 1.78)) * step(r, 2.55));
            paint = mix(paint, vec3(0.88, 0.54, 0.20), gold);
            metal = gold;
        }
        else if (kind < 3.5) { paint = vec3(0.80, 0.33, 0.13); metal = 1.0; rough = 0.30; }
        else if (kind < 4.5) { paint = vec3(0.05, 0.42, 0.50); metal = 0.7; rough = 0.26; }
        else if (kind < 5.5) { paint = vec3(0.6, 0.02, 0.05); glow = vec3(0.4, 0.01, 0.02); rough = 0.12; }
        else if (kind < 6.5) {
            paint = vec3(0.10, 0.75, 0.80);
            float edge = 1.0 - max(dot(n, -d), 0.0);
            glow = vec3(0.05, 1.1, 1.15) * (0.35 + 0.8 * fbm(p.xy * 6.0 + p.z * 5.0)) + vec3(0.8, 1.8, 1.8) * pow(edge, 3.0);
            rough = 0.10;
        }
        else if (kind < 7.5) {
            vec3 drink = p.x > 0.0 ? vec3(0.95, 0.10, 0.75) : p.x < -6.3 ? vec3(0.25, 1.0, 0.18) : vec3(1.0, 0.48, 0.05);
            float line = smoothstep(0.62, 0.56, p.y);
            paint = mix(vec3(0.10, 0.13, 0.15), drink * 0.5, line);
            glow = drink * line * (0.35 + 0.7 * pow(max(dot(n, -d), 0.0), 2.0)) + vec3(0.25, 0.32, 0.35) * pow(1.0 - max(dot(n, -d), 0.0), 2.5);
            rough = 0.08;
        }
        else if (kind < 8.5) paint = vec3(0.45, 0.26, 0.13);
        else if (kind < 9.05) paint = vec3(0.80, 0.72, 0.55) * (0.75 + 0.25 * sin(p.y * 160.0));
        else if (kind < 9.5) {
            paint = vec3(0.78, 0.64, 0.42) * (0.8 + 0.3 * fbm(p.xz * 5.0));
            vec2 q = p.xz - vec2(-6.7, -0.5);
            q = turn(0.35) * q;
            float row = fract(q.y * 6.0);
            if (abs(q.y) < 0.75 && abs(q.x) < 0.58 && row > 0.35 && row < 0.55 && vnoise(vec2(q.x * 14.0, floor(q.y * 6.0) * 7.0)) > 0.4) paint *= 0.35;
        }
        else if (kind < 10.5) paint = kind < 10.05 ? vec3(0.10, 0.20, 0.38) : kind < 10.15 ? vec3(0.42, 0.06, 0.06) : vec3(0.07, 0.24, 0.13);
        else if (kind < 11.5) { paint = vec3(0.90, 0.78, 0.55); glow = vec3(0.8, 0.36, 0.08) * smoothstep(0.35, 0.9, p.y); }
        else if (kind < 12.5) glow = vec3(9.0, 4.8, 1.3);
        float ao = corners(p, n, 0.08);
        vec3 way = vec3(-1.5, 6.5, 6.2) - p;
        float far = length(way);
        way /= far;
        float open = shadow(p + n * 0.01, way, far - 1.0, 7.0);
        vec3 lit = vec3(1.0, 0.70, 0.40) * 44.0 * max(dot(n, way), 0.0) * open / (6.0 + far * far);
        lit += vec3(0.16, 0.17, 0.27) * ao * (0.7 + 0.3 * n.y);
        // Candles, and the crystal's own light.
        vec3 candle = vec3(0.0, 1.2, 4.0) - p;
        lit += vec3(1.0, 0.45, 0.12) * 1.5 * ao * (0.3 + 0.7 * max(dot(n, normalize(candle)), 0.0)) / (0.4 + dot(candle, candle));
        candle = u_crystal.xyz - p;
        if (kind < 5.5 || kind > 6.5) lit += vec3(0.08, 0.95, 1.0) * 1.1 * ao * (0.25 + 0.75 * max(dot(n, normalize(candle)), 0.0)) / (0.35 + dot(candle, candle));
        vec3 col = paint * lit * (1.0 - 0.6 * metal) + glow, back = reflect(d, n);
        vec3 around = mix(vec3(0.05, 0.05, 0.09), vec3(1.0, 0.78, 0.52), smoothstep(0.1, 0.9, back.y * 0.6 + back.z * 0.6)) + vec3(0.12, 0.20, 0.35) * smoothstep(0.2, 1.0, -back.z);
        col += mix(vec3(0.05), paint, metal) * around * ao * mix(0.4, 1.15, metal);
        col += mix(vec3(0.25), paint, metal) * vec3(1.0, 0.85, 0.65) * shine(n, -d, way, rough) * open * (kind > 1.5 && kind < 2.5 ? 0.45 : 1.3);
        float glare = length(cross(u_crystal.xyz - o, d));
        col += vec3(0.02, 0.32, 0.36) * exp(-glare * glare * 2.2);
        col = film(vivid(col * 1.1, 1.1));
        vec2 v = uv - vec2(0.5, 0.42);
        color = vec4(col * (1.0 - 0.8 * dot(v, v)) + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_arms: float4, u_crystal: float4 }
var effect = gfx::Pipeline { 0 };

// Tick 0 picks up on the left. Tick 2 is the handoff. The second arm
// can only carry the crystal if its grab instruction overlaps the release.
export "instruction-tape" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(BENCH); }
    let shift = number_control("offset", 0) as i64;
    let tick = (t*number_control("rate", 2))%7;
    let grab = 2 + shift;
    let a = PI + PI*ease_in_out(min(1, tick/2));
    let b = PI - PI*ease_in_out(clamp((tick - grab)/2, 0, 1));
    let success = grab == 2;
    var x = 51 + 29*cos(a);
    var y = 46 + 29*sin(a);
    var h = 0.62;
    if tick >= 2 {
        if success {
            x = 109 + 29*cos(b);
            y = 46 + 29*sin(b);
        } else {
            // The missed crystal drops into the bowl below the centre.
            y = 46 + min(24.5, 60*(tick - 2)*(tick - 2));
            h = 0.62 + 0.10*sin(PI*clamp((y - 46)/24.5, 0, 1));
        }
    }
    // A claw closes on its own instruction, whether or not anything is there.
    let left = clamp((tick - 1.85)*6, 0, 1);
    let right = 1 - clamp((tick - grab + 0.15)*6, 0, 1);
    fill_screen_smooth(effect, Numbers {
        float4 { t as f32, a as f32, b as f32, left as f32 },
        float4 { ((x - 80)*0.1) as f32, h as f32, ((50 - y)*0.1) as f32, right as f32 },
    });

    // The tape: a strip of paper with a row for each arm.
    round_rect(3, 79.6, 154, 19.4, 1.4, "rgba(20,8,4,0.55)");
    round_rect(3, 78.6, 154, 19.4, 1.4, "#d9bd8a");
    round_rect(3.6, 79.2, 152.8, 18.2, 1.1, "#ecd6a8");
    for j in 26 { ell(7.5 + j*5.8, 80.5, 0.55, 0.55, "#7a5530"); ell(7.5 + j*5.8, 96.2, 0.55, 0.55, "#7a5530"); }
    let now = floor(tick) as i64;
    round_rect(30 + now*17.6, 78, 17.2, 20.4, 1.2, "rgba(255,255,255,0.75)");
    for row in 2 {
        let v = 82.3 + row*6.8;
        for j in 7 {
            let hit = if row == 0 { j == 2 } else { j == grab };
            let u = 31.3 + j*17.6;
            round_rect(u, v, 14.6, 5.4, 0.9, if hit { if row == 0 { "#b8481c" } else { "#0f7f8c" } } else { "rgba(110,72,34,0.20)" });
            if hit { label(if row == 0 { "DROP" } else { "GRAB" }, u + 7.3, v + 0.9, "#fff4dc", 3.5, 1); }
        }
        label(if row == 0 { "ARM 1" } else { "ARM 2" }, 7, v + 0.7, if row == 0 { "#8c3210" } else { "#0a5a66" }, 4.2);
    }
}
