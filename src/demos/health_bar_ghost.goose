namespace health_bar_ghost_lesson;
import stage;
import std;
import math;

let LOOP = 9.6;
let STEP = 1.0 / 60.0;
let BAR_X = 12.0;
let BAR_W = 136.0;
let DRAIN = 60.0;    // how fast the ghost catches up, in bar percent per second

// The fight: when each hit lands and how much of the bar it takes.
let HIT_TIME = [0.8, 1.7, 2.1, 3.6, 4.9, 6.2, 7.0];
let HIT_COST = [12.0, 8.0, 20.0, 10.0, 26.0, 6.0, 12.0];

struct Bar { real: f64 = 100, ghost: f64 = 100, wait: f64 = 0, hits: i64 = 0, since: f64 = 99 }

// Play the fight from the start up to `until`. Replaying it every frame keeps it
// right when the timeline is scrubbed, and it is only a few hundred small steps.
fn play(until: f64, delay: f64) -> Bar {
    var b = Bar {};
    let steps = floor(until / STEP) as i64;
    for s in steps {
        let now = s * STEP;
        // A hit drops the real bar at once. The ghost stays where it was and starts waiting.
        if b.hits < 7 && now >= HIT_TIME[b.hits] {
            b.real = b.real - HIT_COST[b.hits];
            b.wait = delay;
            b.hits = b.hits + 1;
            b.since = 0;
        }
        b.since = b.since + STEP;
        // Once the wait is over, the ghost drains down to the real bar.
        if b.wait > 0 {
            b.wait = b.wait - STEP;
        } else if b.ghost > b.real {
            b.ghost = max(b.real, b.ghost - DRAIN * STEP);
        }
    }
    return b;
}

export "health-bar-ghost" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let ghost_on = toggle("ghost");
    let delay = number_control("delay", 0.6);
    let b = play(time % LOOP, delay);

    // ---- Sunlit Castle Dojo arena terrace ----
    draw_image("bg/harbour.webp", 0, 0, 160, 100);
    // Smooth dark vignette at top for crisp metallic HUD bar contrast
    grad_rect(0, 0, 160, 34, "rgba(8,10,20,0.68)", "rgba(8,10,20,0.0)");
    // Warm sunlight wash across the sunlit arena terrace
    additive(true);
    radial_glow(80.0, 56.0, 62.0, "rgba(255,232,175,0.14)", "rgba(255,220,140,0.0)");
    additive(false);

    // ---- Sleek modern fighting-game metallic-framed emerald health bar ----
    // Header pills
    round_rect(BAR_X - 1.0, 2.2, 34.0, 7.2, 1.8, "rgba(9,12,24,0.82)");
    label("P1  HP", BAR_X + 2.5, 4.1, "#9ce8ff", 4.1);

    // Recent hit badge when a hit just landed
    if b.hits > 0 && b.since < 0.85 {
        let last_dmg = HIT_COST[b.hits - 1];
        let fade = clamp(1.0 - max(0.0, b.since - 0.35) / 0.5, 0.0, 1.0);
        opacity(fade);
        round_rect(64.0, 2.2, 32.0, 7.2, 1.8, "rgba(38,10,16,0.88)");
        line_w(65.5, 2.5, 94.5, 2.5, "#ff785a", 0.55);
        label("-", 71.0, 4.0, "#ffba6b", 4.3);
        label_number(last_dmg, 0, 79.0, 3.8, "#ffe47a", 4.5, 0);
        opacity(1.0);
    }

    round_rect(BAR_X + BAR_W - 25.0, 2.2, 26.0, 7.2, 1.8, "rgba(9,12,24,0.82)");
    label_number(max(b.real, 0.0), 0, BAR_X + BAR_W - 2.0, 3.6, WHITE, 4.8, 2.0);

    // Outer metallic titanium bezel
    round_rect(BAR_X - 2.4, 10.6, BAR_W + 4.8, 17.8, 2.8, "#080a14");
    grad_rect(BAR_X - 1.6, 11.4, BAR_W + 3.2, 16.2, "#b5c2dc", "#434c66");
    // Dark recessed health trough
    round_rect(BAR_X, 12.6, BAR_W, 13.8, 1.5, "#111524");
    grad_rect(BAR_X, 12.6, BAR_W, 13.8, "#0c0f1c", "#1a2036");

    // Trailing ghost damage bar (glowing golden hold -> crimson-orange drain!)
    let ghost_w = BAR_W * max(b.ghost, 0.0) / 100.0;
    let real_w = BAR_W * max(b.real, 0.0) / 100.0;
    if ghost_on && ghost_w > real_w + 0.1 {
        let c_top = if b.wait > 0 { "#fff2a6" } else { "#ff944d" };
        let c_bot = if b.wait > 0 { "#f59e2d" } else { "#d92b45" };
        grad_rect(BAR_X, 12.8, ghost_w, 13.4, c_top, c_bot);
        // Glossy top highlight strip along the ghost chunk
        rect(BAR_X + real_w, 13.2, ghost_w - real_w, 2.2, "rgba(255,255,255,0.38)");
        // Glowing trailing edge spark while draining
        if b.wait <= 0 {
            additive(true);
            radial_glow(BAR_X + ghost_w, 19.5, 5.5, "rgba(255,130,64,0.75)", "rgba(255,60,40,0.0)");
            additive(false);
        }
    }

    // Real emerald health bar with metallic sheen
    if real_w > 0.1 {
        grad_rect(BAR_X, 12.8, real_w, 13.4, "#5df2a8", "#109457");
        // Glossy specular strip
        rect(BAR_X, 13.1, real_w, 2.8, "rgba(255,255,255,0.32)");
        // Deep bottom inner shadow
        rect(BAR_X, 24.4, real_w, 1.8, "rgba(4,42,24,0.45)");
    }

    // Subtle fighting-game 10% gauge tick marks over the bar
    for k in 1..10 {
        let tx = BAR_X + BAR_W * (k as f64) / 10.0;
        line_w(tx, 12.8, tx, 26.2, "rgba(8,10,20,0.28)", 0.5);
    }

    // Crisp white flash on the new edge right after a hit
    if b.since < 0.12 {
        let fx = BAR_X + real_w;
        additive(true);
        radial_glow(fx, 19.5, 8.0 * (1.0 - b.since / 0.12) + 2.0, "rgba(255,255,255,0.95)", "rgba(255,220,120,0.0)");
        additive(false);
        rect(fx - 1.0, 12.2, 2.0, 14.6, WHITE);
    }

    // ---- Stylized martial-arts clash on the sunlit dojo terrace ----
    let jolt = if b.since < 0.12 { 1.0 - b.since / 0.12 } else { 0.0 };
    let lunge = if b.since < 0.18 { 1.0 - b.since / 0.18 } else { 0.0 };
    let hit_power = if b.hits > 0 { HIT_COST[b.hits - 1] / 26.0 } else { 0.5 };
    let def_x = 63.0 - (3.5 + 3.0 * hit_power) * jolt;
    let atk_x = 97.0 - (13.0 + 4.0 * hit_power) * lunge;

    ell(def_x, 79, 12, 2, "rgba(8,6,21,0.65)");
    ell(atk_x, 79, 12, 2, "rgba(8,6,21,0.65)");
    actor(def_x, 79, if jolt > 0 { LAND } else { STAND }, 3.5, "base", "boxer");
    actor(atk_x, 79, if lunge > 0 { REACH } else { STAND }, 3.5, "base", "challenger", true);

    // Crisp fighting-game impact burst & flying sparks!
    if jolt > 0.0 {
        let sx = (def_x + atk_x) * 0.5 - 3.0;
        let sy = 50.5;
        let r = (7.0 + 6.0 * hit_power) * (1.15 - 0.35 * jolt);
        additive(true);
        radial_glow(sx, sy, r * 1.4, "rgba(255,250,205,0.95)", "rgba(255,130,45,0.0)");
        ring_w(sx, sy, (1.0 - jolt) * (11.0 + 6.0 * hit_power) + 2.0, "#ffe885", 1.1);
        for k in 8 {
            let a = k * 0.7854 + (b.hits as f64) * 0.6;
            let len = (4.5 + (k % 2) * 3.5 + 3.0 * hit_power) * (1.1 - 0.4 * jolt);
            line_w(sx + cos(a) * 1.8, sy + sin(a) * 1.8,
                   sx + cos(a) * (1.8 + len), sy + sin(a) * (1.8 + len),
                   if k % 2 == 0 { WHITE } else { "#ffb84d" }, 1.0);
        }
        cross(sx, sy, WHITE, 3.2 + 4.2 * jolt);
        additive(false);
    }

    // ---- Crisp pill-backed comparison readout ----
    if ghost_on {
        round_rect(14.0, 84.5, 132.0, 11.2, 3.0, "rgba(9,12,24,0.86)");
        line_w(17.0, 84.9, 143.0, 84.9, "rgba(255,196,92,0.65)", 0.65);
        label("THE BAR REMEMBERS WHAT THE HIT TOOK", 80.0, 88.0, "#ffcf70", 4.3, 1.0);
    } else {
        round_rect(34.0, 84.5, 92.0, 11.2, 3.0, "rgba(9,12,24,0.86)");
        line_w(37.0, 84.9, 123.0, 84.9, "rgba(154,160,200,0.5)", 0.65);
        label("THE BAR JUST JUMPS", 80.0, 88.0, "#c8cee8", 4.3, 1.0);
    }
}
