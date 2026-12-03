namespace hdr_rendering_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Two light buffers side by side. Left, the scene's light is stored the way an 8-bit picture
// stores it: nothing above 1.0 survives. Right, it is stored the way a float (HDR) buffer does,
// with the real values. Both are exposed, given bloom and tone mapped the same way.
// The graphics card draws it all in one fragment shader, so the light is worked out and
// stored (or clamped) right there instead of in a separate render target.

let HDR = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 look;   // time, exposure, bloom threshold, divider x
    };

    // Set from the numbers above at the start of main().
    float time;
    float exposure;
    float threshold;
    float divider;

    // The buffer's rules, set before the scene is painted. Light above store_max is lost (an 8-bit
    // buffer holds 0 to 1). The bloom pass keeps only light above keep_above, and no more than keep_max.
    // There is no float render target here, so the rules are applied to the light as it is worked out.
    float store_max;
    float keep_above;
    float keep_max;

    // A random number from 0 to 1 for a grid cell.
    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }

    // How much of a span aa wide, centred on x, lies between a and b: 1 inside, 0 outside, and a
    // soft edge in between. On screen aa is one pixel, so nothing is jagged; bloom uses a wide span.
    float span(float x, float a, float b, float aa) {
        float h = 0.5 * aa;
        return (clamp(x + h, a, b) - clamp(x - h, a, b)) / aa;
    }

    // 1 inside the box, 0 outside, soft at the edges.
    float box(vec2 p, vec2 lo, vec2 hi, float aa) {
        return span(p.x, lo.x, hi.x, aa) * span(p.y, lo.y, hi.y, aa);
    }

    // The same for an ellipse with centre c and radii r. The radii shrink a little as the edge gets
    // softer, so a blurry blob keeps the same total light as a sharp one.
    float blob(vec2 p, vec2 c, vec2 r, float aa) {
        vec2 s = sqrt(max(r * r - aa * aa / 12.0, 1.0));
        float d = (1.0 - length((p - c) / s)) * min(s.x, s.y);
        return clamp(d / aa + 0.5, 0.0, 1.0);
    }

    // A strip of width 2 * half around a line.
    float strip(float d, float half_width, float aa) {
        return span(d, -half_width, half_width, aa);
    }

    // Fine detail (grain, seams) fades to its average once a pixel is wider than the detail.
    float detail(float aa) {
        return clamp(2.0 - aa, 0.0, 1.0);
    }

    // A colour of scene light as the buffer holds it: limited by its rules, then exposed.
    // Every colour goes through here before it is mixed, so a soft edge averages what was kept.
    vec3 paint(vec3 c) {
        return clamp(min(c, vec3(store_max)) * exposure - keep_above, 0.0, keep_max);
    }

    // How much of the lantern's light reaches a spot on the wall or floor.
    float room_light(vec2 p) {
        vec2 d = p - vec2(80.0, 32.0);
        return 0.80 + 0.27 * exp(-dot(d, d) / 900.0);
    }

    // The view through a window, in linear light. The sky is about as bright as white paint
    // and the sun hundreds of times brighter. wx is the window's left edge.
    vec3 outside(float wx, vec2 p, float aa) {
        float h = (p.y - 10.0) / 50.0;
        vec3 col = paint(vec3(mix(0.55, 1.3, h), mix(1.0, 1.7, h), mix(1.9, 2.0, h)));
        // Green hills in stripes.
        float hill = clamp((p.y - (48.0 + 2.5 * sin(p.x * 0.25))) / aa + 0.5, 0.0, 1.0);
        float m = 0.6 + 0.3 * mix(0.5, hash(vec2(floor(p.x / 3.0), 1.7)), detail(aa));
        col = mix(col, paint(vec3(0.7, 1.5, 0.6) * m), hill);
        // The sun drifts a little.
        vec2 sun = vec2(wx + 30.0 + 2.0 * sin(time * 0.3), 24.0);
        return mix(col, paint(vec3(400.0, 380.0, 320.0)), blob(p, sun, vec2(6.0), aa));
    }

    // The sun's patch on the floor below a window: ten times brighter than the paint.
    // 1 inside the slanted patch, 0 outside, soft at the edges like everything else.
    float sun_patch(float wx, vec2 p, float aa) {
        float k = p.y - 70.0;
        float sides = clamp((p.x - (wx - 2.0 - k)) / aa + 0.5, 0.0, 1.0) * clamp(((wx + 44.0 - k) - p.x) / aa + 0.5, 0.0, 1.0);
        float ends = span(p.y, 70.0, 96.0, aa);
        // The window's frame casts thin dark bars across it.
        float bars = max(strip(p.x - (wx + 22.0 - k), 1.5, aa), strip(p.y - 83.0, 1.0, aa));
        return sides * ends * mix(1.0, 0.15, bars);
    }

    // Scene radiance in linear units: 1.0 is a white wall, and nothing stops it going higher.
    vec3 radiance(vec2 p, float aa) {
        float flick = 1.0 + 0.06 * sin(time * 5.0) + 0.04 * sin(time * 8.3 + 1.0);
        float lit = room_light(p);
        // White painted wall, just under 1.0, with a little plaster grain.
        float grain = 0.97 + 0.05 * mix(0.5, hash(floor(p * 2.0)), detail(aa));
        vec3 col = paint(vec3(0.92, 0.90, 0.85) * lit * grain);
        if (p.y > 64.0 - aa) {
            // Skirting board, then wooden planks much darker than the wall.
            col = mix(col, paint(vec3(0.78, 0.76, 0.72) * lit), clamp((p.y - 65.0) / aa + 0.5, 0.0, 1.0));
            float row = floor(p.y / 5.0);
            float into = p.y - row * 5.0;
            float plank = hash(vec2(row * 4.3, floor((p.x + 7.0 * row) / 22.0) * 2.1));
            float seam = mix(0.92, mix(0.6, 1.0, span(into, 1.0, 5.0, aa)), detail(aa));
            float wood_tone = (0.20 + 0.08 * plank) * seam * (0.55 + 0.6 * lit);
            float s = max(sun_patch(10.0, p, aa), sun_patch(112.0, p, aa));
            vec3 planks = mix(paint(wood_tone * vec3(1.55, 0.95, 0.55)), paint(vec3(3.5, 3.2, 2.6)), s);
            col = mix(col, planks, clamp((p.y - 68.0) / aa + 0.5, 0.0, 1.0));
        }
        // Two paintings: mid-tones, much darker than the wall.
        if (p.y > 12.0 - aa && p.y < 38.0 + aa && p.x > 56.0 - aa && p.x < 108.0 + aa) {
            for (int k = 0; k < 2; k++) {
                float x0 = 58.0 + 30.0 * float(k);
                col = mix(col, paint(vec3(0.14, 0.09, 0.05)), box(p, vec2(x0, 14.0), vec2(x0 + 18.0, 36.0), aa));
                float ridge = 0.55 + 0.12 * sin((p.x - x0) / 18.0 * 7.0 + float(k) * 2.0);
                float hill = clamp(((p.y - 16.0) / 18.0 - ridge) * 18.0 / aa + 0.5, 0.0, 1.0);
                vec3 pic = mix(paint(vec3(0.16, 0.30, 0.48) * lit), paint(vec3(0.10, 0.34, 0.16) * lit), hill);
                col = mix(col, pic, box(p, vec2(x0 + 2.0, 16.0), vec2(x0 + 16.0, 34.0), aa));
            }
        }
        // The table, and what sits on it.
        if (p.x > 50.0 - aa && p.x < 110.0 + aa && p.y > 40.0 - aa && p.y < 92.0 + aa) {
            vec3 wood = vec3(0.42, 0.25, 0.12) * lit;
            float legs = max(box(p, vec2(56.0, 62.0), vec2(59.0, 90.0), aa), box(p, vec2(101.0, 62.0), vec2(104.0, 90.0), aa));
            col = mix(col, paint(wood * 0.7), legs);
            col = mix(col, paint(wood), box(p, vec2(52.0, 58.0), vec2(108.0, 62.0), aa));
            col = mix(col, paint(vec3(0.55, 0.07, 0.06) * lit), blob(p, vec2(66.0, 51.0), vec2(4.5, 5.0), aa));
            // A white mug: lit like the wall, so it also sits near 1.0.
            col = mix(col, paint(vec3(0.90, 0.90, 0.88) * lit), box(p, vec2(86.0, 52.0), vec2(93.0, 58.0), aa));
            col = mix(col, paint(vec3(0.08, 0.20, 0.55) * lit), box(p, vec2(74.0, 56.0), vec2(83.0, 58.0), aa));
            // A small potted plant at the end of the table.
            col = mix(col, paint(vec3(0.55, 0.24, 0.14) * lit), box(p, vec2(98.0, 53.0), vec2(106.0, 58.0), aa));
            float leaf = blob(p, vec2(102.0, 49.0), vec2(6.0, 5.0), aa) * clamp((53.0 - p.y) / aa + 0.5, 0.0, 1.0);
            col = mix(col, paint(vec3(0.06, 0.30 + 0.12 * mix(0.5, hash(floor(p)), detail(aa)), 0.07) * lit), leaf);
        }
        // Two windows, so both halves of the split see the same view.
        for (int k = 0; k < 2; k++) {
            float wx = 10.0 + 102.0 * float(k);
            float frame = box(p, vec2(wx - 2.0, 8.0), vec2(wx + 46.0, 62.0), aa);
            if (frame > 0.0) {
                vec3 dark = paint(vec3(0.10, 0.07, 0.05));
                // Bars across the glass, in the frame's colour.
                float bars = max(strip(p.x - (wx + 22.0), 1.0, aa), strip(p.y - 35.0, 1.0, aa));
                vec3 glass = mix(outside(wx, p, aa), dark, bars);
                col = mix(col, mix(dark, glass, box(p, vec2(wx, 10.0), vec2(wx + 44.0, 60.0), aa)), frame);
            }
        }
        // The lantern: a cord, a dark frame, and a flame far brighter than anything painted.
        if (abs(p.x - 80.0) < 8.0 + aa && p.y < 40.0 + aa) {
            col = mix(col, paint(vec3(0.05)), strip(p.x - 80.0, 0.6, aa) * clamp((22.0 - p.y) / aa + 0.5, 0.0, 1.0));
            col = mix(col, paint(vec3(0.03)), box(p, vec2(74.0, 22.0), vec2(86.0, 38.0), aa));
            col = mix(col, paint(vec3(9.0, 6.0, 2.6) * flick), box(p, vec2(76.0, 24.0), vec2(84.0, 36.0), aa));
        }
        return col;
    }

    // Bloom: keep only the light above the threshold, then blur it. Each tap is the average of a
    // 12 by 12 patch of the bright pass, and the taps are weighted like two 3-wide box blurs.
    vec3 bloom(vec2 p) {
        vec3 sum = vec3(0.0);
        float total = 0.0;
        for (int j = -2; j <= 2; j++) {
            for (int i = -2; i <= 2; i++) {
                float w = float((3 - abs(i)) * (3 - abs(j)));
                vec2 q = clamp(p + 6.0 * vec2(float(i), float(j)), vec2(0.0), vec2(160.0, 100.0));
                // The divider is soft here too, or the taps would step across it.
                float left = clamp((divider - q.x) / 12.0 + 0.5, 0.0, 1.0);
                keep_max = 10.0;
                if (left < 1.0) {
                    // Float buffer: the real light, and the threshold as set.
                    store_max = 1.0e6;
                    keep_above = threshold;
                    sum += w * (1.0 - left) * radiance(q, 12.0);
                }
                if (left > 0.0) {
                    // 8-bit buffer: nothing above 1.0 to glow, so the threshold has to be set lower.
                    store_max = 1.0;
                    keep_above = min(threshold, 0.6);
                    sum += w * left * radiance(q, 12.0);
                }
                total += w;
            }
        }
        return sum / total;
    }

    // The ACES fit used in many engines. One curve, applied once, at the very end.
    vec3 tone(vec3 x) {
        x = max(x, 0.0);
        return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
    }

    // Linear light to the stored value a monitor expects (0 to 1).
    vec3 encode(vec3 x) {
        vec3 v = clamp(x, 0.0, 1.0);
        return mix(12.92 * v, 1.055 * pow(v, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, v));
    }

    void main() {
        time = look.x;
        exposure = look.y;
        threshold = look.z;
        divider = look.w;
        // Stage units, 160 by 100, and one screen pixel in those units.
        vec2 p = uv * vec2(160.0, 100.0);
        float aa = max(fwidth(p.x), 0.05);
        // The picture. Left of the divider an 8-bit buffer clamps the light to 1.0, right of it a float
        // buffer keeps all of it.
        store_max = p.x < divider ? 1.0 : 1.0e6;
        keep_above = 0.0;
        keep_max = 1.0e6;
        vec3 light = radiance(p, aa);
        // Add the glow back, tone map once, encode.
        vec3 col = encode(tone(light + bloom(p) * 1.1));
        // The divider.
        col = mix(col, vec3(1.0), strip(p.x - divider, 0.6, aa));
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { look: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;
var manual = false;
var last_exposure = 1.0;
var last_threshold = 2.0;

// Tiny 3 by 5 letters for the two labels: L, D, R, H, one row per number.
fn letter(c: i64, row: i64) -> i64 {
    let rows = [4, 4, 4, 4, 7, 6, 5, 5, 5, 6, 6, 5, 6, 5, 5, 5, 5, 7, 5, 5];
    return rows[c * 5 + row];
}

fn label(first: i64, second: i64, third: i64, x0: f64, y0: f64) {
    let letters = [first, second, third];
    opacity(0.65);
    rect(x0, y0, 15.0, 7.0, "#000000");
    opacity(1.0);
    for j in 3 {
        for row in 5 {
            for col in 3 {
                if ((letter(letters[j], row) >> (2 - col)) & 1) == 1 {
                    rect(x0 + 1.0 + 4.0 * (j as f64) + (col as f64), y0 + 1.0 + (row as f64), 1.0, 1.0, "#ffffff");
                }
            }
        }
    }
}

export "hdr-rendering" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(HDR);
        built = true;
    }
    let slider = number_control("exposure", 1);
    let threshold = number_control("threshold", 2.0);
    // Exposure drifts up and down by itself until someone touches a slider.
    if (slider != last_exposure || threshold != last_threshold) && time > 0.2 { manual = true; }
    last_exposure = slider;
    last_threshold = threshold;
    let exposure = if manual { slider } else { 0.9 + 0.6 * sin(time * 0.6 + 0.5) };
    let split = if hover { clamp(px, 4.0, 156.0) } else { 80 + 26 * sin(time * 0.3 + 3.0) };

    fill_screen(effect, Numbers { float4 { time as f32, exposure as f32, threshold as f32, split as f32 } });

    // Labels, only where there is room beside the divider.
    if split > 24 { label(0, 1, 2, 2.0, 2.0); }
    if split < 134 { label(3, 1, 2, 142.0, 2.0); }
}
