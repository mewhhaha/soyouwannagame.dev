namespace bullet_time_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;

// Bullet time is one number. Everything in the world advances by its own time step times that
// number, so bullets crawl, enemies move in slow motion and a jump hangs in the air. The
// player's aim is the exception: the crosshair moves by the real time step, so it stays quick
// while the world is slow. That gap is the whole power of it.

let LOOP = 9.0;
let RUN = 55.0;
let JUMP = 150.0;
let GRAVITY = 420.0;
let FOE_SHOT = 100.0;    // speed of an enemy bullet, in world units per world second
let MY_SHOT = 280.0;
let AIM = 60.0;          // how fast the crosshair can move, per real second
let FOCUS = 6.0;         // real seconds of bullet time in a full meter
let END = 4.2;           // world seconds the scene lasts before it starts over

let LEVEL = [Solid { 0, 78, 160, 22 }];

struct Foe {
    x: f64 = 0, hp: i64 = 3, alive: bool = true,
    next: f64 = 0,         // world time of the next shot
    flash: f64 = -9, died: f64 = -9,
}
struct Shot { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, live: bool = false, mine: bool = false }
struct Shell { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, ang: f64 = 0, spin: f64 = 0, life: f64 = 0 }

struct World {
    hero: Body = Body { x: 22, y: 78 },
    wt: f64 = 0,           // world time: the sum of every scaled step
    scale: f64 = 1,        // the number everything is multiplied by
    meter: f64 = 1, spent: bool = false,
    ax: f64 = 96, ay: f64 = 58,   // the crosshair
    foes: Foe[3] = [Foe { 118, 3, true, 0.30 }, Foe { 134, 3, true, 0.18 }, Foe { 148, 3, true, 0.06 }],
    shots: Shot[40] = [Shot {}; 40], head: i64 = 0,
    shells: Shell[24] = [Shell {}; 24], shell_head: i64 = 0,
    cool: f64 = 0,
    last_muzzle: f64 = -9,
    hits: i64 = 0, hurt: f64 = -9,
}
var w = World {};

fn add_shot(x: f64, y: f64, vx: f64, vy: f64, mine: bool) {
    w.shots[w.head] = Shot { x, y, vx, vy, true, mine };
    w.head = (w.head + 1) % 40;
}

fn add_shell(x: f64, y: f64, seed: i64) {
    let r1 = ((seed * 37 + 11) % 100) / 100.0;
    let r2 = ((seed * 73 + 29) % 100) / 100.0;
    w.shells[w.shell_head] = Shell {
        x: x, y: y,
        vx: -18.0 - r1 * 22.0,
        vy: -36.0 - r2 * 24.0,
        ang: r1 * 6.28,
        spin: 12.0 + r2 * 14.0,
        life: 1.4,
    };
    w.shell_head = (w.shell_head + 1) % 24;
}

// Nobody playing: hold the bullet-time button for the middle of the scene and jump over the
// first volley. It is read off the world clock, so it gives the same moves at any speed.
fn pilot() -> Input {
    let t = w.wt;
    let slowing = t > 0.3 && t < 3.4;
    let jumping = t > 1.0 && t < 1.04;
    return Input { action: slowing, jump: jumping };
}

fn step(ctrl: Pad, slow: bool, speed: f64, slowaim: bool, hover: bool, px: f64, py: f64) {
    // The meter: bullet time drains it, and it fills slowly again when you let go.
    var want = slow && ctrl.action && w.meter > 0 && !w.spent;
    if !ctrl.action { w.spent = false; }
    if want {
        w.meter = max(0.0, w.meter - STEP / FOCUS);
        if w.meter <= 0 { w.spent = true; }
    } else {
        w.meter = min(1.0, w.meter + STEP * 0.1);
    }
    w.scale = approach(w.scale, if want { speed } else { 1.0 }, 9 * STEP);

    // Everything in the world runs on this step.
    let d = STEP * w.scale;
    w.wt += d;

    var h .= w.hero;
    h.vx = approach(h.vx, ctrl.x * RUN, 900 * d);
    if ctrl.jump_pressed && h.ground { h.vy = -JUMP; }
    h.vy += GRAVITY * d;
    move_body(h, LEVEL[..], d);
    h.x = clamp(h.x, 8.0, 64.0);

    for i in 3 {
        let f = w.foes[i];
        if f.alive && w.wt >= f.next {
            w.foes[i].next = f.next + 1.0;
            let dx = h.x - (f.x - 6);
            let dy = (h.y - 11) - 66;
            let len = hypot(dx, dy);
            add_shot(f.x - 6, 66, dx / len * FOE_SHOT, dy / len * FOE_SHOT, false);
        }
    }

    // You fire at the crosshair.
    w.cool -= d;
    if w.wt > 0.4 && w.cool <= 0 {
        w.cool = 0.1;
        let dx = w.ax - (h.x + 5);
        let dy = w.ay - (h.y - 13);
        let len = max(1.0, hypot(dx, dy));
        add_shot(h.x + 5, h.y - 13, dx / len * MY_SHOT, dy / len * MY_SHOT, true);
        add_shell(h.x + 3.0, h.y - 14.0, w.head * 13 + w.shell_head);
        w.last_muzzle = w.wt;
    }

    // Ejected brass shell casings tumble in world time too.
    for i in 24 {
        if w.shells[i].life > 0 {
            w.shells[i].vy += 220.0 * d;
            w.shells[i].x += w.shells[i].vx * d;
            w.shells[i].y += w.shells[i].vy * d;
            w.shells[i].ang += w.shells[i].spin * d;
            if w.shells[i].y > 77.5 {
                w.shells[i].y = 77.5;
                w.shells[i].vy = -abs(w.shells[i].vy) * 0.38;
                w.shells[i].vx *= 0.72;
                w.shells[i].spin *= 0.5;
            }
            w.shells[i].life -= d;
        }
    }

    for i in 40 {
        if w.shots[i].live {
            let s = w.shots[i];
            let nx = s.x + s.vx * d;
            let ny = s.y + s.vy * d;
            w.shots[i].x = nx;
            w.shots[i].y = ny;
            if nx < -4 || nx > 164 || ny < -4 || ny > 80 {
                w.shots[i].live = false;
            } else if s.mine {
                for k in 3 {
                    let f = w.foes[k];
                    if f.alive && abs(nx - f.x) < 5 && ny > 56 && ny < 78 {
                        w.shots[i].live = false;
                        w.foes[k].flash = w.wt;
                        w.foes[k].hp = f.hp - 1;
                        if f.hp - 1 <= 0 {
                            w.foes[k].alive = false;
                            w.foes[k].died = w.wt;
                        }
                    }
                }
            } else if abs(nx - h.x) < 5 && ny > h.y - 22 && ny < h.y {
                w.shots[i].live = false;
                w.hits += 1;
                w.hurt = w.wt;
            }
        }
    }

    // The aim. The crosshair moves by the real step. Switch the slow aim on and it moves by
    // the world's step instead, which is the same as dragging a mouse through mud.
    var gx = 96.0;
    var gy = 58.0;
    if hover && pad_live() {
        gx = clamp(px, 0.0, 160.0);
        gy = clamp(py, 0.0, 78.0);
    } else if w.wt > 0.4 {
        for i in 3 {
            if w.foes[2 - i].alive { gx = w.foes[2 - i].x; gy = 66.0; }
        }
    }
    let reach = AIM * STEP * (if slowaim { w.scale } else { 1.0 });
    let ex = gx - w.ax;
    let ey = gy - w.ay;
    let gap = hypot(ex, ey);
    if gap > 0.01 {
        let go = min(gap, reach);
        w.ax += ex / gap * go;
        w.ay += ey / gap * go;
    }
}

fn start() { w = World {}; }

// ---- the picture ----

// The air in front of a slow bullet can be seen: it bends what is behind it. Bullet time also
// drains the colour and stretches the edges of the frame toward the middle.
let SLOW_AIR = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D scene;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 slow;        // how slow, seconds, seconds since the hero was hit
        vec4 shots[14];   // place and direction of each bullet, in stage units
    };
    void main() {
        vec2 p = uv * vec2(160.0, 100.0), bend = vec2(0.0);
        float glint = 0.0;
        for (int i = 0; i < 14; i++) {
            vec2 way = shots[i].zw;
            if (dot(way, way) < 0.5) continue;
            vec2 q = p - shots[i].xy;
            float along = -dot(q, way), across = dot(q, vec2(-way.y, way.x));
            if (along < -3.0 || along > 34.0) continue;
            // Rings of pressure trail behind it in a widening cone.
            float wide = 1.4 + 0.17 * along, edge = across / wide;
            float ring = sin(along * 1.7) * exp(-along * 0.075) * smoothstep(1.35, 0.8, abs(edge)) * smoothstep(-3.0, 1.0, along);
            bend += (way * ring * 0.55 + vec2(-way.y, way.x) * edge * 0.6 * ring) * slow.x;
            glint += (0.5 * max(ring, 0.0) + 0.7 * exp(-pow((abs(edge) - 1.0) * 5.0, 2.0)) * exp(-along * 0.10)) * slow.x;
        }
        vec2 at = uv + bend / vec2(160.0, 100.0), mid = at - vec2(0.45, 0.55);
        vec3 col = vec3(0.0);
        for (int i = 0; i < 7; i++) {
            float k = float(i) / 6.0 * 0.022 * slow.x * smoothstep(0.48, 0.85, length(mid));
            vec2 s = at - mid * k;
            col += vec3(texture(scene, s + mid * 0.006 * slow.x).r, texture(scene, s).g, texture(scene, s - mid * 0.006 * slow.x).b) / 7.0;
        }
        float grey = dot(col, vec3(0.30, 0.59, 0.11));
        vec3 cold = mix(vec3(grey), col, 0.45) * vec3(0.80, 0.98, 1.10);
        cold = mix(cold, col * vec3(1.15, 1.0, 0.85), smoothstep(0.42, 0.8, grey));
        col = mix(col, cold, slow.x);
        col += vec3(0.65, 0.82, 1.0) * glint * 0.20;
        col += vec3(0.6, 0.02, 0.02) * exp(-slow.z * 7.0) * smoothstep(0.2, 0.8, length(uv - 0.5));
        col *= 1.0 - (0.30 + 0.22 * slow.x) * pow(length((uv - vec2(0.5, 0.45)) * vec2(1.0, 0.9)) * 1.35, 3.0);
        color = vec4(col, 1.0);
    }
    """);
struct Numbers { slow: float4, shots: float4[14] }
var effect = gfx::Pipeline { 0 };
var picture = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;

let FLOOR = 80.0;

// Rain falls in world time too, so in bullet time the drops hang in the air.
fn draw_rain(near: bool) {
    let k = clamp((1.0 - w.scale) / 0.8, 0.0, 1.0);
    let n = if near { 26 } else { 54 };
    for i in n {
        let fast = (if near { 260.0 } else { 150.0 }) + (i % 5) * 18.0;
        let x = 168.0 - (i * 23.7 + w.wt * fast * 0.2) % 176.0;
        let y = (i * 37.9 + w.wt * fast) % 104.0 - 6.0;
        let len = (if near { 11.0 } else { 6.0 }) * (1.0 - 0.72 * k);
        opacity(if near { 0.42 } else { 0.24 });
        line_w(x, y, x - len * 0.2, y + len, "#bcd6f2", if near { 0.5 } else { 0.3 });
        if k > 0.4 && near { opacity(0.75 * k); ell(x - len * 0.2, y + len, 0.55, 0.8, "#eaf6ff"); }
    }
    for i in 16 {
        // Splashes on the cobbles.
        let p = (w.wt * 3.1 + i * 0.37) % 1.0;
        let x = (i * 47.3 + floor(w.wt * 3.1 + i * 0.37) * 61.7) % 160.0;
        opacity((1 - p) * 0.5);
        if near { ell(x, FLOOR + 2 + i % 7, 0.6 + 2.6 * p, 0.2 + 0.5 * p, "#c4dbf0"); }
    }
    opacity(1);
}

fn flash_at(x: f64, y: f64, size: f64, angle: f64) {
    additive(true);
    radial_glow(x, y, size * 3.2, "rgba(255,150,50,0.55)", "rgba(255,90,20,0)");
    save();
    translate(x, y);
    rotate(angle);
    draw_frame("expedition/fire.webp", 0, 1, 4, 2, -size, -size, size * 2, size * 2);
    tri(0, -size * 0.22, size * 1.7, 0, 0, size * 0.22, "#fff3bd");
    restore();
    additive(false);
}

// Lit mist behind a figure lifts its outline off the dark wall.
fn backlight(x: f64, y: f64, c: const u8[:]) {
    additive(true);
    save();
    translate(x, y);
    scale(1, 1.25);
    radial_glow(0, 0, 21, c, "rgba(0,0,0,0)");
    restore();
    additive(false);
}

fn draw_foe(f: Foe, i: i64) {
    let age = w.wt - f.died;
    let fired = w.wt - (f.next - 1.0);
    let kick = if f.alive && fired >= 0 { 1.6 * exp(-fired * 9.0) } else { 0.0 };
    let size = 34.0;
    let fall = if f.alive { 0.0 } else { min(1.0, age * 2.6) };
    opacity(0.6);
    ell(f.x + fall * 6, FLOOR + 0.6, 9 + 6 * fall, 1.7, "#04050a");
    opacity(1);
    if f.alive { backlight(f.x + 3, 64, "rgba(255,150,70,0.40)"); }
    save();
    // Shot down: thrown back off the feet, then flat on the cobbles.
    translate(f.x + 4 + kick + fall * 7, FLOOR + 1 - 11 * sin(PI * fall) * (1 - fall * 0.4));
    rotate(1.5 * fall * fall + sin(w.wt * 5 + i * 2) * 0.012);
    draw_frame("expedition/combat.webp", 0, 1, 3, 2, -size / 2, -size * 0.93, size, size, true);
    let lit = w.wt - f.flash;
    if lit >= 0 && lit < 0.10 {
        additive(true);
        opacity(0.8);
        draw_frame("expedition/combat.webp", 0, 1, 3, 2, -size / 2, -size * 0.93, size, size, true);
        draw_frame("expedition/combat.webp", 0, 1, 3, 2, -size / 2, -size * 0.93, size, size, true);
        opacity(1);
        additive(false);
    }
    restore();
    if f.alive && fired >= 0 && fired < 0.09 { flash_at(f.x - 14, 66, 5, PI); }
}

fn draw_hero() {
    let h = w.hero;
    let aim = atan2(w.ay - (h.y - 13.0), w.ax - (h.x + 5.0));
    let air = clamp((78.0 - h.y) / 12.0, 0.0, 1.0);
    let since = w.wt - w.last_muzzle;
    let kick = if since >= 0 { 1.2 * exp(-since * 26.0) } else { 0.0 };
    opacity(0.62 - 0.35 * air);
    ell(h.x, FLOOR + 0.8, 11 - 3 * air, 2, "#030408");
    opacity(1);
    backlight(h.x - 1, h.y - 14, "rgba(120,170,235,0.42)");
    let size = 37.0;
    // Fading copies hang behind a jump in bullet time.
    let k = clamp((1.0 - w.scale) / 0.8, 0.0, 1.0);
    for j in 4 {
        let g = 3 - j;
        let ghost = if g == 0 { 1.0 } else { 0.13 * k * air * (4 - g) };
        if ghost < 0.01 { continue; }
        opacity(ghost);
        save();
        translate(h.x - 2 - kick - g * 2.4, h.y + 2 - size * 0.45 + h.vy * g * 0.02);
        rotate(0.5 * air + aim * 0.35 + (if h.ground { 0.03 * sin(h.stride * 0.52) } else { 0.0 }));
        draw_frame("expedition/combat.webp", 0, 0, 3, 2, -size / 2, -size * 0.48, size, size);
        restore();
    }
    opacity(1);
    if w.wt - w.hurt < 0.15 {
        additive(true);
        radial_glow(h.x, h.y - 12, 16, "rgba(255,40,30,0.7)", "rgba(255,0,0,0)");
        additive(false);
    }
    if since >= 0 && since < 0.05 { flash_at(h.x + 5 + 11 * cos(aim), h.y - 13 + 11 * sin(aim), 5.5, aim); }
}

fn draw_shells() {
    for sh in w.shells {
        if sh.life <= 0 { continue; }
        save();
        translate(sh.x, sh.y + 3);
        rotate(sh.ang);
        opacity(clamp(sh.life * 2.5, 0.0, 1.0));
        rect(-1.2, -0.55, 2.4, 1.1, "#b9771c");
        rect(-1.0, -0.4, 1.8, 0.4, "#fff0a8");
        restore();
    }
    opacity(1);
}

fn draw_bullets() {
    let k = clamp((1.0 - w.scale) / 0.8, 0.0, 1.0);
    for s in w.shots {
        if !s.live { continue; }
        let angle = atan2(s.vy, s.vx);
        save();
        translate(s.x, s.y);
        rotate(angle);
        additive(true);
        let glow_c = if s.mine { "rgba(255,190,80,0.75)" } else { "rgba(255,80,50,0.8)" };
        let none = "rgba(255,80,30,0)";
        grad_rect(-22 + 8 * k, -0.7, 21 - 8 * k, 1.4, none, glow_c, true);
        radial_glow(0, 0, 5, glow_c, none);
        additive(false);
        // Up close it is a real bullet: a brass body and a rounded nose.
        round_rect(-2.6, -0.95, 3.4, 1.9, 0.4, if s.mine { "#d8922e" } else { "#b5533a" });
        ell(0.7, 0, 1.6, 0.95, if s.mine { "#ffe2a0" } else { "#ffb59a" });
        rect(-2.2, -0.65, 3.4, 0.45, "#fff6da");
        restore();
    }
}

fn paint_scene() {
    draw_image("bg/noir-alley.webp", 0, -2, 160, 100);
    // The lamp flickers, and its light pools on the wet street.
    additive(true);
    let flick = 0.8 + 0.2 * sin(w.wt * 9) * sin(w.wt * 23);
    opacity(0.55 * flick);
    radial_glow(104, 24, 34, "rgba(255,170,70,0.6)", "rgba(255,120,30,0)");
    save();
    translate(104, 84);
    scale(1, 0.18);
    radial_glow(0, 0, 60, "rgba(255,160,70,0.55)", "rgba(255,120,30,0)");
    restore();
    additive(false);
    opacity(1);
    draw_rain(false);
    for i in 3 { if !w.foes[i].alive { draw_foe(w.foes[i], i); } }
    for i in 3 { if w.foes[2 - i].alive { draw_foe(w.foes[2 - i], 2 - i); } }
    draw_shells();
    draw_hero();
    draw_bullets();
    draw_rain(true);
}

export "bullet-time" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let slow = toggle("slow");
    let slowaim = toggle("slowaim");
    let speed = number_control("speed", 0.2);
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(); }
    for i in steps {
        if w.wt >= END { start(); }
        step(tick(pilot()), slow, speed, slowaim, hover, px, py);
    }
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(SLOW_AIR);
        picture = gfx::texture2d(960, 600);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    let k = clamp((1.0 - w.scale) / 0.8, 0.0, 1.0);
    buffer_start(960, 600, 6);
    paint_scene();
    buffer_end();
    gpu_upload_buffer(picture.id);
    var numbers = Numbers { float4 { k as f32, w.wt as f32, (w.wt - w.hurt) as f32, 0.0 }, [float4 { 0.0, 0.0, 0.0, 0.0 }; 14] };
    var n = 0;
    for s in w.shots {
        if s.live && n < 14 {
            let len = max(1.0, hypot(s.vx, s.vy));
            numbers.shots[n] = float4 { s.x as f32, s.y as f32, (s.vx / len) as f32, (s.vy / len) as f32 };
            n += 1;
        }
    }
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, picture, linear);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    // Crosshair & aim lag indicator (a long dashed tether shows the "mud" when slowaim is on).
    var tx = 96.0;
    var ty = 58.0;
    for i in 3 {
        if w.foes[2 - i].alive && w.wt > 0.4 { tx = w.foes[2 - i].x; ty = 66.0; }
    }
    if hypot(tx - w.ax, ty - w.ay) > 5.0 && !(hover && pad_live()) {
        line_w(w.ax, w.ay, tx, ty, "#c4b69a", 0.7, 1.8, 1.8);
        ring_w(tx, ty, 3.2, "#c4b69a", 0.7);
    }
    ring_w(w.ax, w.ay, 4.4, "#0a0c14", 1.7);
    ring_w(w.ax, w.ay, 4.4, "#ffd452", 0.9);
    line_w(w.ax - 6.8, w.ay, w.ax - 2.6, w.ay, "#fff4c2", 0.9);
    line_w(w.ax + 2.6, w.ay, w.ax + 6.8, w.ay, "#fff4c2", 0.9);
    line_w(w.ax, w.ay - 6.8, w.ax, w.ay - 2.6, "#fff4c2", 0.9);
    line_w(w.ax, w.ay + 2.6, w.ax, w.ay + 6.8, "#fff4c2", 0.9);
    ell(w.ax, w.ay, 0.8, 0.8, "#ff4d5a");

    // Meter, world speed and score.
    if k > 0.25 {
        opacity(k);
        label("BULLET TIME", 80, 5, "#ffe08a", 5.4, 1);
        opacity(1);
    }
    round_rect(4, 88.5, 72, 8.6, 2.2, "rgba(6,8,14,0.80)");
    label("WORLD", 7.5, 91, "#a89c88", 3.4);
    label_number(w.scale, 2, 21, 90.2, if k > 0.2 { "#ffe08a" } else { WHITE }, 4.8);
    round_rect(37, 91, 35, 3.6, 1.8, "#232634");
    round_rect(37, 91, max(1.8, 35 * w.meter), 3.6, 1.8, if w.spent { "#e03848" } else { "#f2be4c" });
    round_rect(100, 88.5, 56, 8.6, 2.2, "rgba(6,8,14,0.80)");
    label("HITS", 103.5, 91, "#a89c88", 3.4);
    label_number(w.hits, 0, 114.5, 90.2, if w.hits > 0 { "#ff5d6c" } else { WHITE }, 4.8);
    label("DOWN", 121, 91, "#a89c88", 3.4);
    for i in 3 { ell(136 + i * 7.0, 92.8, 2.3, 2.3, if w.foes[i].alive { "#3a4157" } else { "#4be08f" }); }
    signal_jump(clock.prev.jump);
}
