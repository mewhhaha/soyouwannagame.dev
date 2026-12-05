namespace impact_frame_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// The big finishing hit, in four beats. First one or two frames of a different picture: flat black
// and white, or the colours swapped, with lines bursting out of the point of impact. Then a freeze,
// so the hit has time to land. Then the camera punches in on the spot and eases back as the
// loser flies away. The fight is drawn by a fragment shader, so the shader can also swap the
// picture. The beats are decided here, as plain numbers, from the clock.
// The demo runs slowed down: one "frame" below lasts a fifteenth of a second, not a sixtieth.

let HIT = 1.25;       // game time of the punch landing, in seconds
let FRAME = 1.0 / 15; // length of one impact frame
let FREEZE = 0.3;     // how long the picture holds still after the impact frames
let LOOP = 4.4;       // game time of the whole fight, before it starts again

let FIGHT = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 beat;   // game time, beat (0 fight, 1 impact frame, 2 freeze, 3 after), impact frame number, zoom
        vec4 more;   // seconds since the hit, shake x, finish on, shake y
    };
    const float HIT = 1.25;
    const vec2 FOCUS = vec2(0.9, 0.52);   // where the fist lands

    float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

    // Distance from point q to the line piece from a to b.
    float seg(vec2 q, vec2 a, vec2 b) {
        vec2 pa = q - a;
        vec2 ba = b - a;
        return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
    }
    vec2 turn(vec2 v, float angle) {
        float c = cos(angle);
        float s = sin(angle);
        return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
    }
    // Where the middle joint of a two-part limb goes, so a hand can reach a target.
    vec2 joint(vec2 from, vec2 to, float l1, float l2, float bend) {
        vec2 dir = to - from;
        float len = clamp(length(dir), 0.001, l1 + l2 - 0.002);
        dir = normalize(dir);
        float along = (len * len + l1 * l1 - l2 * l2) / (2.0 * len);
        float side = sqrt(max(l1 * l1 - along * along, 0.0));
        return from + dir * along + vec2(-dir.y, dir.x) * side * bend;
    }
    // Paint order: a shape covers what is already there.
    void paint(inout float dist, inout vec3 col, float shape, vec3 tint) {
        dist = min(dist, shape);
        if (shape < 0.0) col = tint;
    }

    // A stand-in fighter made of capsules. It is drawn around its hip, facing along +x after
    // `face`, and can be turned about the hip. Returns colour and coverage.
    vec4 fighter(vec2 p, vec2 hip, float face, float spin, float lean, vec2 fist, vec2 guard,
                 float stride, float tuck, vec3 suit, vec3 trim, vec3 skin, vec3 hair, float aa) {
        vec2 q = turn(p - hip, spin);
        q.x *= face;
        vec2 shoulder = vec2(0.02 + lean, -0.15);
        vec2 head = shoulder + vec2(0.03 + lean * 0.3, -0.075);
        vec2 knee1 = joint(vec2(0.01, 0.0), vec2(0.08 + stride, 0.185 - tuck), 0.095, 0.095, -1.0);
        vec2 knee2 = joint(vec2(-0.01, 0.0), vec2(-0.08 - stride, 0.185 - tuck * 0.6), 0.095, 0.095, -1.0);
        vec2 elbow1 = joint(shoulder, fist, 0.115, 0.115, 1.0);
        vec2 elbow2 = joint(shoulder, guard, 0.115, 0.115, 1.0);
        float dist = 1.0;
        vec3 col = suit;
        // Back arm and back leg first, then the body, then the front leg, head and front arm.
        paint(dist, col, min(seg(q, shoulder, elbow2), seg(q, elbow2, guard)) - 0.022, suit * 0.8);
        paint(dist, col, length(q - guard) - 0.028, skin * 0.85);
        paint(dist, col, min(seg(q, vec2(-0.01, 0.0), knee2), seg(q, knee2, vec2(-0.08 - stride, 0.185 - tuck * 0.6))) - 0.028, suit * 0.8);
        paint(dist, col, seg(q, vec2(-0.08 - stride, 0.185 - tuck * 0.6), vec2(-0.04 - stride, 0.185 - tuck * 0.6)) - 0.018, trim);
        paint(dist, col, seg(q, vec2(0.0, 0.0), shoulder) - 0.055, suit);
        paint(dist, col, max(seg(q, vec2(0.0, 0.0), shoulder) - 0.055, abs(q.y + 0.012) - 0.015), trim);
        paint(dist, col, min(seg(q, vec2(0.01, 0.0), knee1), seg(q, knee1, vec2(0.08 + stride, 0.185 - tuck))) - 0.03, suit);
        paint(dist, col, seg(q, vec2(0.08 + stride, 0.185 - tuck), vec2(0.125 + stride, 0.185 - tuck)) - 0.019, trim);
        paint(dist, col, length(q - head) - 0.052, skin);
        paint(dist, col, max(length(q - head) - 0.057, q.y - (head.y - 0.012)), hair);
        paint(dist, col, length(q - (head + vec2(0.03, 0.002))) - 0.007, vec3(0.08));
        paint(dist, col, min(seg(q, shoulder, elbow1), seg(q, elbow1, fist)) - 0.024, suit);
        paint(dist, col, length(q - fist) - 0.03, skin);
        // A dark edge all round, so the shapes stay readable.
        col = mix(col, vec3(0.05, 0.04, 0.08), smoothstep(-0.008, -0.004, dist));
        return vec4(col, 1.0 - smoothstep(-aa, aa, dist));
    }

    // The arena: dusk sky, a big pale moon, and a plank floor that runs away from you.
    vec3 arena(vec2 p) {
        vec3 col = mix(vec3(0.16, 0.12, 0.34), vec3(0.95, 0.5, 0.4), smoothstep(0.0, 0.62, p.y));
        float moon = length(p - vec2(0.75, 0.3));
        col = mix(col, vec3(1.0, 0.92, 0.85), 1.0 - smoothstep(0.17, 0.175, moon));
        col += vec3(1.0, 0.7, 0.5) * 0.25 * exp(-moon * 3.0);
        // A low wall of dark roof shapes along the horizon.
        float roof = 0.58 - 0.035 * step(0.5, fract(p.x * 2.4)) - 0.025 * step(0.5, fract(p.x * 5.3 + 0.3));
        col = mix(col, vec3(0.13, 0.08, 0.22), 1.0 - smoothstep(-0.002, 0.002, roof - p.y));
        if (p.y > 0.64) {
            float depth = (p.y - 0.64) / 0.36;
            float board = fract((p.x - 0.8) / (depth + 0.25) * 0.5);
            vec3 floor_col = mix(vec3(0.45, 0.25, 0.3), vec3(0.22, 0.12, 0.2), depth);
            floor_col *= 0.85 + 0.15 * step(0.06, board);
            col = floor_col;
        }
        return col;
    }

    // Thin lines that burst away from the point of impact. Each one has its own length and width.
    float burst(vec2 p, float count, float seed, float inner) {
        vec2 off = (p - FOCUS) * vec2(1.0, 1.0);
        float r = length(off);
        float s = atan(off.y, off.x) / 6.2832 * count + 0.5;
        float id = floor(s);
        float across = abs(fract(s) - 0.5);
        float wide = (0.06 + 0.3 * hash(id + seed)) * smoothstep(inner, inner + 0.5, r);
        float on = step(0.28, hash(id * 3.1 + seed));
        return on * (1.0 - smoothstep(wide - 0.03, wide, across)) * smoothstep(inner, inner + 0.05, r);
    }

    void main() {
        float time = beat.x;
        int phase = int(beat.y + 0.5);
        float zoom = beat.w;
        vec2 p = vec2(uv.x * 1.6, uv.y);
        // The camera: zoomed on the point of impact, and shaken.
        vec2 w = FOCUS + (p - FOCUS) / zoom + vec2(more.y, more.w);
        float aa = fwidth(w.y) * 1.2;
        vec3 bg = arena(w);

        // The fighter on the left runs in and punches. The other one gets hit and flies off.
        float strike = smoothstep(1.0, 1.22, time) * (1.0 - smoothstep(1.8, 2.4, time));
        float ax = 0.3 + 0.12 * smoothstep(0.0, 0.5, time) + 0.18 * smoothstep(0.5, 1.2, time) - 0.3 * smoothstep(2.4, 3.6, time);
        float run = 0.05 * sin(time * 9.0) * (1.0 - strike);
        vec2 ahip = vec2(ax, 0.61 + 0.01 * sin(time * 18.0) * (1.0 - strike) + 0.025 * strike);
        vec2 afist = mix(vec2(0.1, -0.12), vec2(0.3, -0.09), strike);
        vec2 aguard = mix(vec2(0.06, -0.15), vec2(-0.05, -0.1), strike);

        float since = max(0.0, time - HIT);
        float flinch = smoothstep(0.0, 0.12, since);
        vec2 bhip = vec2(1.0 + 0.2 * flinch + 0.9 * since, 0.61 - 0.3 * since + 0.01 * sin(time * 8.0) * (1.0 - flinch));
        vec2 bfist = mix(vec2(0.1, -0.12), vec2(-0.06, -0.3), flinch);
        vec2 bguard = mix(vec2(0.07, -0.15), vec2(-0.12, -0.2), flinch);

        // Shadows on the floor, then both fighters.
        vec2 sa = (w - vec2(ax, 0.81)) / vec2(0.12, 0.022);
        vec2 sb = (w - vec2(bhip.x, 0.81)) / vec2(0.12, 0.022);
        vec3 col = bg;
        col = mix(col, col * 0.45, exp(-dot(sa, sa)));
        col = mix(col, col * 0.45, exp(-dot(sb, sb)) * (1.0 - flinch * 0.7));
        vec4 b = fighter(w, bhip, -1.0, -4.5 * since * flinch, -0.09 * flinch, bfist, bguard, 0.03 * sin(time * 8.0) * (1.0 - flinch), 0.1 * flinch,
                         vec3(0.75, 0.2, 0.28), vec3(0.85, 0.87, 0.95), vec3(0.74, 0.52, 0.4), vec3(0.95), aa);
        vec4 a = fighter(w, ahip, 1.0, 0.0, 0.01 + 0.09 * strike, afist, aguard, run + 0.07 * strike, 0.0,
                         vec3(0.1, 0.55, 0.55), vec3(1.0, 0.8, 0.25), vec3(0.96, 0.78, 0.62), vec3(0.12, 0.1, 0.2), aa);
        vec3 fights = mix(col, b.rgb, b.a);
        fights = mix(fights, a.rgb, a.a);
        col = fights;

        // The flash of the hit: a star that pops up and dies away.
        float age = more.x;
        if (age >= 0.0) {
            vec2 o = w - FOCUS;
            float r = length(o);
            float ang = atan(o.y, o.x);
            float size = mix(0.07, 0.15, more.z) * (1.0 - exp(-age * 40.0)) * exp(-age * 2.4);
            float star = size * (0.3 + 0.7 * pow(abs(cos(ang * 4.0 + 0.4)), 5.0));
            col = mix(col, mix(vec3(1.0, 0.85, 0.3), vec3(1.0), 1.0 - r / max(star, 0.001)), 1.0 - smoothstep(star - aa, star + aa, r));
        }

        // The freeze: pale lines flying in from the edges of the screen, and a darker rim.
        if (phase == 2) {
            vec2 o = p - FOCUS;
            col = mix(col, vec3(1.0), 0.35 * burst(p, 48.0, 5.0, 0.45));
            col *= 1.0 - 0.35 * smoothstep(0.5, 1.2, length(o));
        }

        // The impact frame itself. Even frames: black figures on white. Odd frames: the other way
        // round. Everything is cut to black or white, and thick lines burst from the fist.
        if (phase == 1) {
            float swap = mod(beat.z, 2.0);
            float lines = burst(p, 34.0, 1.0 + beat.z * 7.0, 0.1);
            vec3 paper = vec3(1.0 - swap);
            vec3 ink = vec3(swap);
            vec3 flat_col = mix(paper, ink, lines);
            float fig_a = max(a.a, b.a);
            vec3 fig = mix(b.rgb, a.rgb, a.a);
            float lum = dot(fig, vec3(0.299, 0.587, 0.114));
            float mono = step(0.5, lum);
            // Black on white, or its negative.
            vec3 paint_col = vec3(abs(mono - swap));
            col = mix(flat_col, paint_col, fig_a);
        }
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { beat: float4, more: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

fn smooth01(x: f64) -> f64 { let c = clamp(x, 0.0, 1.0); return c * c * (3 - 2 * c); }

// One chip in the row that names the current beat.
fn chip(x: f64, name: const u8[:], lit: bool) {
    rect(x, 91, 32, 7, if lit { SUN } else { "rgba(8,8,20,.7)" });
    label(name, x + 16, 92.4, if lit { INK } else { "#8d93b8" }, 4.4, 1.0);
}

export "impact-frame" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(FIGHT);
        built = true;
    }
    let finish = toggle("finish");
    let frames = floor(number_control("frames", 2) + 0.5);
    // How long the picture is held back from the game clock: the impact frames and the freeze.
    let held = if finish { frames * FRAME + FREEZE } else { 0.0 };
    // The whole show is a pure function of the clock, so scrubbing works.
    let t = time % (LOOP + held);
    var game = t;
    var beat = 0.0;
    var number = 0.0;
    var zoom = 1.0;
    var shake_x = 0.0;
    var shake_y = 0.0;
    if finish && t >= HIT {
        let into = t - HIT;
        let impact = frames * FRAME;
        if into < impact {
            game = HIT;
            beat = 1.0;
            number = floor(into / FRAME);
        } else if into < held {
            let freeze = (into - impact) / FREEZE;
            game = HIT;
            beat = 2.0;
            zoom = 1.0 + 0.12 * freeze;
            shake_x = 0.003 * sin(t * 120);
        } else {
            let after = into - held;
            game = t - held;
            beat = 3.0;
            // Punch in quickly, then ease back out.
            zoom = if after < 0.12 { 1.12 + 0.38 * smooth01(after / 0.12) } else { 1.0 + 0.5 * exp(-(after - 0.12) * 3.0) };
            shake_x = 0.012 * sin(after * 90) * exp(-after * 9);
            shake_y = 0.009 * cos(after * 77) * exp(-after * 9);
        }
    }
    let age = if t >= HIT { t - HIT } else { -1.0 };
    fill_screen(effect, Numbers {
        float4 { game as f32, beat as f32, number as f32, zoom as f32 },
        float4 { age as f32, shake_x as f32, if finish { 1.0 } else { 0.0 }, shake_y as f32 },
    });
    if finish {
        chip(30, "impact", beat == 1.0);
        chip(64, "freeze", beat == 2.0);
        chip(98, "zoom", beat == 3.0 && t - HIT - held < 1.0);
    }
}
