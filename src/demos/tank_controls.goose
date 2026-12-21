namespace tank_controls_lesson;
import stage;
import kit;
import std;
import math;

// Fixed-camera tank controls in a mansion:
// The room is 90 x 90. Three fixed cameras watch it from different walls, cutting as the
// character crosses zone borders. Tank controls turn the character and walk along their
// facing, so camera cuts never flip your direction. Camera-relative controls walk toward
// screen-up, so every cut jolts your trajectory.

let LOOP = 9.0;
let SPEED = 34.0;
let TURN = 2.6;       // radians per second
let ROOM = 90.0;
let LAG = 0.22;       // how long a player takes to notice a cut and change what they press

// Which way each camera looks, as a direction in the room. Screen "up" is this way.
let HEAD_X = [0.0, -1.0, 0.0];
let HEAD_Y = [-1.0, 0.0, 1.0];
let ZONE_COL = ["#6aa8ff", "#f4be54", "#e86e92"];
let ZONE_WASH = ["rgba(106, 168, 255, 0.20)", "rgba(244, 190, 84, 0.20)", "rgba(232, 110, 146, 0.20)"];
let ZONE_DIM  = ["rgba(106, 168, 255, 0.06)", "rgba(244, 190, 84, 0.06)", "rgba(232, 110, 146, 0.06)"];

struct Hero { x: f64 = 15, y: f64 = 78, h: f64 = -1.5708 }
struct World {
    hero: Hero = Hero {},
    zone: i64 = 0,
    prev: i64 = 0,           // the zone before this one
    seen: i64 = 0,           // the zone the player still thinks they are looking at
    lag: f64 = 0,
    flash: f64 = 0,
    stride: f64 = 0,
    wp: i64 = 1,
    held: Input = Input {},
    trail_x: f64[160] = [0.0; 160],
    trail_y: f64[160] = [0.0; 160],
    trail_n: i64 = 0,
    count: i64 = 0,
    tank: bool = true,
}
var w = World {};

// The corners of the walk: along the south, up the west side, across the north, down the east side.
let WP_X = [15.0, 15.0, 72.0, 72.0];
let WP_Y = [78.0, 22.0, 22.0, 78.0];

struct Block { x: f64, y: f64, w: f64, h: f64 }
let FURNITURE = [Block { 32, 36, 26, 14 }, Block { 20, 60, 22, 9 }, Block { 56, 58, 9, 9 }];

fn zone_of(x: f64, y: f64) -> i64 {
    if y >= 52 { return 0; }
    if x >= 45 { return 1; }
    return 2;
}

// How far inside a zone a point is, measured from the nearest border it shares with another zone.
fn depth_in(z: i64, x: f64, y: f64) -> f64 {
    if z == 0 { return y - 52; }
    if z == 1 { return min(52 - y, x - 45); }
    return min(52 - y, 45 - x);
}

fn wrap_angle(a: f64) -> f64 {
    var r = a;
    while r > PI { r -= 2 * PI; }
    while r < -PI { r += 2 * PI; }
    return r;
}

// What an autopilot player presses. In tank mode: turn toward the next corner, then walk.
// In camera mode: press the direction on the screen, as it looked a moment ago.
fn replay(world: World) -> Input {
    let h = world.hero;
    let dx = WP_X[world.wp] - h.x;
    let dy = WP_Y[world.wp] - h.y;
    let len = hypot(dx, dy);
    if world.tank {
        let err = wrap_angle(atan2(dy, dx) - h.h);
        let turn = if err > 0.1 { 1.0 } else if err < -0.1 { -1.0 } else { 0.0 };
        let walk = if abs(err) < 0.5 { -1.0 } else { 0.0 };
        return Input { x: turn, y: walk };
    }
    let fx = HEAD_X[world.seen];
    let fy = HEAD_Y[world.seen];
    let sx = (dx * -fy + dy * fx) / len;
    let sy = -(dx * fx + dy * fy) / len;
    return Input { x: sx, y: sy };
}

fn step(tank: bool) {
    let c = tick(replay(w));
    var h .= w.hero;
    w.held = Input { x: c.x, y: c.y };
    var vx = 0.0;
    var vy = 0.0;
    if tank {
        // Left and right turn the body. Up walks the way it faces, down backs up slowly.
        h.h += c.x * TURN * STEP;
        let speed = if c.y < 0 { -c.y * SPEED } else { -c.y * SPEED * 0.5 };
        vx = cos(h.h) * speed;
        vy = sin(h.h) * speed;
    } else {
        // The stick means a direction on the screen, so turn it into a direction in the room.
        let fx = HEAD_X[w.zone];
        let fy = HEAD_Y[w.zone];
        let m = min(1.0, hypot(c.x, c.y));
        let ix = c.x;
        let iy = -c.y;
        vx = (fx * iy + -fy * ix) * SPEED;
        vy = (fy * iy + fx * ix) * SPEED;
        if m > 0.1 { h.h = atan2(vy, vx); }
    }
    w.stride += hypot(vx,vy)*STEP*0.39;
    h.x = clamp(h.x + vx * STEP, 5.0, ROOM - 5);
    h.y = clamp(h.y + vy * STEP, 5.0, ROOM - 5);
    for b in FURNITURE {
        // Push the character out of the nearest side of any furniture it overlaps.
        let nx = clamp(h.x, b.x, b.x + b.w);
        let ny = clamp(h.y, b.y, b.y + b.h);
        let ddx = h.x - nx;
        let ddy = h.y - ny;
        let d = hypot(ddx, ddy);
        if d < 4 && d > 0.001 {
            h.x = nx + ddx / d * 4;
            h.y = ny + ddy / d * 4;
        }
    }
    if hypot(WP_X[w.wp] - h.x, WP_Y[w.wp] - h.y) < 4 { w.wp = (w.wp + 1) % 4; }

    // A cut happens the moment the character crosses into another zone.
    // Going straight back needs a few steps past the border, so one stumble cannot flicker the
    // camera between two angles.
    let z = zone_of(h.x, h.y);
    if z != w.zone && (z != w.prev || depth_in(z, h.x, h.y) > 10) {
        w.prev = w.zone;
        w.zone = z;
        w.flash = 0.1;
        w.lag = LAG;
    }
    w.flash = max(0.0, w.flash - STEP);
    w.lag -= STEP;
    if w.lag <= 0 { w.seen = w.zone; }

    w.count += 1;
    if w.count % 8 == 0 && w.trail_n < 160 {
        w.trail_x[w.trail_n] = h.x;
        w.trail_y[w.trail_n] = h.y;
        w.trail_n += 1;
    }
}

// ---- Spencer Mansion drawing ----

fn draw_sconce(x: f64, y: f64, time: f64, phase: f64) {
    let fl = 0.88 + 0.12 * sin(time * 8.4 + phase) * cos(time * 5.7 + phase * 2.0);
    radial_glow(x, y, 24.0 * fl, "rgba(255, 168, 64, 0.30)", "rgba(255, 110, 20, 0.0)");
    ell(x, y, 2.2, 2.2, "#4a331d");
    ell(x, y, 1.3 * fl, 1.3 * fl, "#ff9d2e");
    ell(x, y, 0.65 * fl, 0.65 * fl, "#fff4b8");
}

// The Spencer Mansion hall in room coordinates (0..90). Drawn identically on both the floorplan and the active camera.
fn draw_room(active: i64, time: f64) {
    // 1. Rich dark oak parquet floor with alternating plank direction per tile
    rect(0, 0, ROOM, ROOM, "#2e1e15");
    for j in 0..6 {
        for i in 0..6 {
            let tx = i * 15.0;
            let ty = j * 15.0;
            let even = (i + j) % 2 == 0;
            rect(tx, ty, 15, 15, if even { "#3b261a" } else { "#332016" });
            if even {
                for s in 1..4 {
                    line_w(tx, ty + s * 3.75, tx + 15.0, ty + s * 3.75, "rgba(18, 10, 6, 0.42)", 0.45);
                }
            } else {
                for s in 1..4 {
                    line_w(tx + s * 3.75, ty, tx + s * 3.75, ty + 15.0, "rgba(18, 10, 6, 0.42)", 0.45);
                }
            }
            box(tx, ty, 15, 15, "rgba(255, 198, 130, 0.04)");
        }
    }

    // 2. Ornate crimson-and-gold Spencer Mansion runner rug & central parlor carpet
    // South hallway crimson runner strip
    rect(7, 72, 76, 12, "#5e1522");
    rect(8.5, 73.5, 73, 9, "#7d1d2d");
    box(9.8, 74.8, 70.4, 6.4, "#c99944");
    // Main ornate parlor rug under the manor table
    rect(25, 29, 40, 28, "#4c101b");
    rect(26.2, 30.2, 37.6, 25.6, "#7b1c2c");
    box(27.8, 31.8, 34.4, 22.4, "#d6a84a");
    box(29.4, 33.4, 31.2, 19.2, "rgba(214, 168, 74, 0.55)");
    // Gold diamond rug medallion & corner tassels
    quad(45.0, 34.0, 56.0, 43.0, 45.0, 52.0, 34.0, 43.0, "rgba(214, 168, 74, 0.25)");
    for f in 0..8 {
        let fy = 31.0 + f * 3.4;
        line_w(23.5, fy, 25.0, fy, "#ccb070", 0.55);
        line_w(65.0, fy, 66.5, fy, "#ccb070", 0.55);
    }

    // 3. Camera zone atmospheric washes & dashed cut trigger lines
    rect(0, 52, ROOM, ROOM - 52, if active == 0 { ZONE_WASH[0] } else { ZONE_DIM[0] });
    rect(45, 0, ROOM - 45, 52, if active == 1 { ZONE_WASH[1] } else { ZONE_DIM[1] });
    rect(0, 0, 45, 52, if active == 2 { ZONE_WASH[2] } else { ZONE_DIM[2] });
    line_w(0, 52, ROOM, 52, "rgba(243, 244, 255, 0.55)", 0.75, 2.2, 2.0);
    line_w(45, 0, 45, 52, "rgba(243, 244, 255, 0.55)", 0.75, 2.2, 2.0);

    // 4. Carved Mahogany Furniture (matching exact collision hitboxes & asymmetric landmarks!)
    // North chairs tucked beside dining table (unmistakable north landmark)
    round_rect(35.5, 30.5, 6.5, 4.2, 0.8, "#5c331e");
    rect(36.3, 31.4, 4.9, 2.6, "#8c2432");
    round_rect(48.0, 30.5, 6.5, 4.2, 0.8, "#5c331e");
    rect(48.8, 31.4, 4.9, 2.6, "#8c2432");

    // Carved Mahogany Manor Table (32, 36, 26, 14) with drop shadow, brass candelabra & typewriter!
    rect(33.2, 37.5, 26, 14, "rgba(6, 4, 8, 0.48)");
    round_rect(32, 36, 26, 14, 1.2, "#4e2a17");
    round_rect(33.2, 37.2, 23.6, 11.6, 0.8, "#724024");
    box(34.2, 38.2, 21.6, 9.6, "#9c6239");
    // Antique typewriter & ink ribbon on left half of table
    round_rect(36.5, 40.0, 5.5, 4.8, 0.8, "#252936");
    rect(37.4, 39.2, 3.7, 1.4, "#dfd8c8");
    // Flickering golden brass candelabra on right half of table
    let tc_fl = 0.88 + 0.12 * sin(time * 11.0);
    radial_glow(51.5, 43.0, 10.5 * tc_fl, "rgba(255, 200, 96, 0.36)", "rgba(255, 140, 30, 0.0)");
    ell(51.5, 43.0, 2.0, 2.0, "#b88a34");
    ell(51.5, 43.0, 1.0 * tc_fl, 1.0 * tc_fl, "#fff0a6");

    // Tufted Deep-Emerald Victorian Parlor Sofa (20, 60, 22, 9)
    rect(21.2, 61.4, 22, 9, "rgba(6, 4, 8, 0.45)");
    round_rect(20, 60, 22, 9, 1.5, "#193a34");
    round_rect(21.2, 62.6, 19.6, 5.8, 1.0, "#24544b");
    round_rect(20, 60, 22, 2.8, 1.0, "#316e62"); // backrest cushion
    round_rect(20, 60, 2.8, 9, 0.9, "#4d2c1b");  // mahogany armrests
    round_rect(39.2, 60, 2.8, 9, 0.9, "#4d2c1b");
    ell(26.5, 65.2, 0.6, 0.6, "#c9a456");
    ell(31.0, 65.2, 0.6, 0.6, "#c9a456");
    ell(35.5, 65.2, 0.6, 0.6, "#c9a456");

    // Terracotta Urn with Potted Spencer Mansion Green Herb Fern (56, 58, 9, 9)
    ell(61.4, 63.6, 4.9, 4.7, "rgba(6, 4, 8, 0.45)");
    ell(60.5, 62.5, 4.6, 4.6, "#5e3322");
    ell(60.5, 62.5, 4.0, 4.0, "#1c5e3a");
    for k in 6 {
        let a = k * 1.0472 + 0.3;
        quad(60.5, 62.5, 60.5 + cos(a - 0.25) * 3.0, 62.5 + sin(a - 0.25) * 3.0,
             60.5 + cos(a) * 5.2, 62.5 + sin(a) * 5.2,
             60.5 + cos(a + 0.25) * 3.0, 62.5 + sin(a + 0.25) * 3.0, "#2d8c54");
    }
    ell(60.5, 62.5, 1.8, 1.8, "#58c474");

    // Ornate Walnut Library Bookcase on East Wall (ROOM - 3, 28, 3, 24)
    rect(ROOM - 4.2, 28, 4.2, 24, "#3b2114");
    rect(ROOM - 3.4, 29, 2.6, 22, "#57331f");
    rect(ROOM - 3.2, 30.2, 2.4, 3.2, "#a82834");
    rect(ROOM - 3.2, 34.4, 2.4, 2.8, "#c89a38");
    rect(ROOM - 3.2, 38.4, 2.4, 3.6, "#2c6858");
    rect(ROOM - 3.2, 43.2, 2.4, 3.0, "#8f3244");
    rect(ROOM - 3.2, 47.4, 2.4, 2.6, "#3a568e");

    // 5. Carved Dark Wainscoting Perimeter Walls & Flickering Amber Wall Sconces
    rect(-3.0, -3.0, ROOM + 6.0, 3.0, "#211510");
    rect(-3.0, ROOM, ROOM + 6.0, 3.0, "#211510");
    rect(-3.0, 0, 3.0, ROOM, "#211510");
    rect(ROOM, 0, 3.0, ROOM, "#211510");
    // Molded mahogany & brass wainscoting edge trim
    box(0, 0, ROOM, ROOM, "#6c4830");
    box(-1.5, -1.5, ROOM + 3.0, ROOM + 3.0, "#120b09");

    // Flickering amber wall sconces around the Spencer Mansion hallway
    draw_sconce(22.0, 1.0, time, 0.0);
    draw_sconce(68.0, 1.0, time, 1.8);
    draw_sconce(1.0, 34.0, time, 3.1);
    draw_sconce(1.0, 74.0, time, 4.4);
    draw_sconce(45.0, ROOM - 1.0, time, 2.5);
}

// Top-down S.T.A.R.S. Survivor with narrow warm flashlight cone showing unmistakable facing direction!
fn draw_hero(h: Hero) {
    let nx = cos(h.h);
    let ny = sin(h.h);
    let rx = -ny;
    let ry = nx;

    // Warm narrow tactical flashlight beam pointing straight ahead
    quad(
        h.x + nx * 3.0 + rx * 1.4, h.y + ny * 3.0 + ry * 1.4,
        h.x + nx * 24.0 + rx * 8.5, h.y + ny * 24.0 + ry * 8.5,
        h.x + nx * 24.0 - rx * 8.5, h.y + ny * 24.0 - ry * 8.5,
        h.x + nx * 3.0 - rx * 1.4, h.y + ny * 3.0 - ry * 1.4,
        "rgba(255, 240, 185, 0.18)"
    );

    // Ground contact shadow
    ell(h.x + 0.8, h.y + 1.2, 4.9, 4.9, "rgba(4, 4, 10, 0.52)");

    // Outstretched arms holding tactical sidearm
    line_w(h.x + rx * 2.6, h.y + ry * 2.6, h.x + nx * 5.6, h.y + ny * 5.6, "#2c4c6e", 1.7);
    line_w(h.x - rx * 2.6, h.y - ry * 2.6, h.x + nx * 5.6, h.y + ny * 5.6, "#2c4c6e", 1.7);
    line_w(h.x + nx * 4.8, h.y + ny * 4.8, h.x + nx * 7.8, h.y + ny * 7.8, "#c2ccde", 1.1);

    // Tactical S.T.A.R.S. shoulder pads & torso
    save();
    translate(h.x, h.y);
    rotate(h.h);
    ell(-0.4, 0.0, 3.2, 4.8, "#162030");
    ell(-0.2, 0.0, 2.5, 4.1, "#38789c");
    // Head & iconic beret silhouette
    ell(0.6, 0.0, 2.7, 2.5, "#1a1418");
    ell(0.2, -0.3, 2.2, 2.0, "#3a4a6e");
    // Subtle crisp forward chevron nose indicator
    tri(5.6, 0.0, 3.1, -1.6, 3.1, 1.6, "#fff6d2");
    restore();
}

// A mounted fixed surveillance/cinema camera outside the manor wall, with dramatic volumetric view cone
fn draw_camera(zone: i64, active: bool, time: f64) {
    let fx = HEAD_X[zone];
    let fy = HEAD_Y[zone];
    let cx = 45 - fx * 50;
    let cy = 45 - fy * 50;
    let col = ZONE_COL[zone];
    let rx = -fy;
    let ry = fx;

    let far_ax = 45 + fx * 44 + rx * 44;
    let far_ay = 45 + fy * 44 + ry * 44;
    let far_bx = 45 + fx * 44 - rx * 44;
    let far_by = 45 + fy * 44 - ry * 44;

    if active {
        // Dramatic volumetric perspective view cone sweeping into the mansion
        opacity(0.16);
        tri(cx + fx * 5, cy + fy * 5, far_ax, far_ay, far_bx, far_by, col);
        opacity(0.95);
        line_w(cx + fx * 5, cy + fy * 5, far_ax, far_ay, col, 1.0);
        line_w(cx + fx * 5, cy + fy * 5, far_bx, far_by, col, 1.0);
        opacity(1.0);
    } else {
        line_w(cx + fx * 4, cy + fy * 4, far_ax, far_ay, "rgba(110, 118, 145, 0.42)", 0.7, 2.0, 2.2);
        line_w(cx + fx * 4, cy + fy * 4, far_bx, far_by, "rgba(110, 118, 145, 0.42)", 0.7, 2.0, 2.2);
    }

    // Vintage cinema/security camera body + lens hood
    let body = if active { col } else { "#52586c" };
    quad(
        cx + fx * 5.2 + rx * 4.4, cy + fy * 5.2 + ry * 4.4,
        cx + fx * 5.2 - rx * 4.4, cy + fy * 5.2 - ry * 4.4,
        cx - fx * 3.6 - rx * 4.4, cy - fy * 3.6 - ry * 4.4,
        cx - fx * 3.6 + rx * 4.4, cy - fy * 3.6 + ry * 4.4,
        body
    );
    quad(
        cx + fx * 7.6 + rx * 2.8, cy + fy * 7.6 + ry * 2.8,
        cx + fx * 7.6 - rx * 2.8, cy + fy * 7.6 - ry * 2.8,
        cx + fx * 5.0 - rx * 2.0, cy + fy * 5.0 - ry * 2.0,
        cx + fx * 5.0 + rx * 2.0, cy + fy * 5.0 + ry * 2.0,
        "#161822"
    );
    if active && sin(time * 8.0) > -0.3 {
        ell(cx - fx * 1.2 + rx * 2.2, cy - fy * 1.2 + ry * 2.2, 1.2, 1.2, "#ff3b4e");
    }
}

fn draw_keycap(x: f64, y: f64, lit: bool) {
    round_rect(x, y, 4.4, 3.8, 0.9, if lit { "#f4f6ff" } else { "#24222c" });
    box(x, y, 4.4, 3.8, if lit { "#ffd447" } else { "#464252" });
}

// Three fixed cameras share the same furniture and collision coordinates.
fn mansion(t: f64) {
    let a = -PI/2-atan2(HEAD_Y[w.zone],HEAD_X[w.zone]);
    scene3(t,a,0.62,1.22,"#1d1025","#191425",45,45,5,170);
    for j in 18 {
        let c = if j%2 == 0 { "#85442b" } else { "#6f362a" };
        shape3(BLOCK,2.5+j*5,45,-0.6,4.92,90,1.2,c,GRAIN);
    }
    for k in 4 {
        let h = k*PI/2;
        if cos(h+a) < -0.5 { continue; }
        push3(45,45,0,h);
        let wallpaper = ["#4c654f","#553249","#354567","#5d3538"];
        shape3(BLOCK,0,-46,17,94,2,34,wallpaper[k],GRAIN);
        shape3(BLOCK,0,-44,5,92,2,10,"#462532",GRAIN);
        for j in 4 {
            shape3(BLOCK,0,-43.1,1+j*10,90,1,1,"#b47136",METAL);
        }
        for j in 7 {
            shape3(BLOCK,j*15-45,-43.5,16,2,3,32,"#512b23",GRAIN);
        }
        for j in 3 {
            let u = (j-1)*30;
            shape3(BLOCK,u,-42,20,13,2,17,"#d6863e",METAL);
            shape3(BLOCK,u,-40.8,20,11,0.6,15,"#263357");
            if j == 1 {
                shape3(BALL,0,-40,17,8,2,6,ZONE_COL[k%3]);
                shape3(BALL,0,-40,22,5,2,6,"#db9057");
            } else {
                for n in 4 {
                    shape3(BLOCK,u-2.6+n%2*5.2,-40,16.5+n/2*7,4.6,1,6.4,"#6b9bca",NEON);
                }
            }
        }
        pop3();
    }
    for i in 3 {
        let palette = ["#6b1931","#edb551","#941d39"];
        shape3(BLOCK,45,43,0.12+i*0.1,39-2*i,27-2*i,0.14,palette[i],GRAIN);
    }
    let table = FURNITURE[0];
    for i in 4 {
        let x = table.x+2+i%2*22;
        let y = table.y+2+i/2*10;
        shape3(DRUM,x,y,4,2.3,2.3,8,"#3e2228");
        let u = 12+i%2*66;
        let v = 12+i/2*66;
        light3(u,v,16,43+sin(t*9+i)*3);
        shape3(DRUM,u,v,5,1.3,1.3,10,"#ffbe5d",METAL);
        shape3(CONE,u,v,12,6,6,6,"#ffb748",NEON);
    }
    shape3(ROUND,45,43,8,table.w,table.h,2,"#512523",GRAIN);
    shape3(BLOCK,45,43,9.2,22,10,0.5,"#236058");
    shape3(BLOCK,49,43,10,5,6,1,"#fcdfb4",0,0.25);
    for i in 3 {
        shape3(DRUM,38+i*2,43,10.5,1,1,3,"#ffe6ad");
        shape3(BALL,38+i*2,43,12.6,1,1,1.9+0.6*sin(i+t*8),"#ff9b23",NEON);
    }
    shape3(ROUND,31,64,3,22,9,6,"#157169");
    shape3(ROUND,31,60,6,22,3.8,9,"#184848");
    for i in 2 { shape3(ROUND,21+i*20,64,5,3,9,6,"#1e6151"); }
    shape3(DRUM,60.5,62.5,3,7,7,6,"#bd5633");
    for j in 8 {
        shape3(ROCK,60.5+3*cos(j*2.4),62.5+3*sin(j*2.4),9,4,4,11,"#55a440",0,j*2.4,0,0.75);
    }
    push3(w.hero.x,w.hero.y,0,w.hero.h,0,0,1.12);
    scout3(w.stride,"#2758a5","#62adff",true);
    carbine3();
    pop3();
    finish3();
}

export "tank-controls" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let tank = toggle("tank");
    // Changing the scheme starts the walk over.
    if tank != w.tank { clock.started = false; }
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        w.tank = tank;
    }
    for i in steps {
        step(tank);
    }

    // Monitor surround
    grad_rect(0, 0, 160, 100, "#151014", "#0a080c", false);

    // Left: the mansion floorplan as it really is, with fixed cameras, view cones & walked trail.
    label("MANSION PLAN", 7, 4.5, "#c9baa0", 4.6);
    save();
    translate(4, 25);
    scale(0.54, 0.54);
    draw_room(w.zone, time);
    for k in w.trail_n {
        let u = (k + 1.0) / max(w.trail_n as f64, 1.0);
        opacity(0.25 + 0.72 * u);
        ell(w.trail_x[k], w.trail_y[k], 1.15, 1.15, "#f7e8c4");
    }
    opacity(1.0);
    draw_hero(w.hero);
    for z in 3 { draw_camera(z, z == w.zone, time); }
    restore();

    // Right: crisp active fixed-camera viewport (screen-up matches the active camera's heading!)
    let zcol = ZONE_COL[w.zone];
    label(if w.zone == 0 { "CAM 01" } else if w.zone == 1 { "CAM 02" } else { "CAM 03" }, 58, 4.5, zcol, 4.8);
    if sin(time * 6.0) > -0.2 {
        ell(112.0, 6.8, 1.3, 1.3, "#ff3b4e");
    }
    label("REC", 115.0, 5.0, "#ff7888", 3.8);

    save();
    translate(57,18);
    scale(0.635,0.635);
    mansion(time);
    restore();
    if w.flash > 0 {
        opacity(0.58*w.flash/0.1);
        rect(57,18,101.6,63.5,"#fff8e8");
        opacity(1);
    }
    box(57,18,101.6,63.5,zcol);

    // Mode pill badge & live input keycaps
    round_rect(5.0, 90.8, 36.0, 7.2, 1.8, if tank { "rgba(62, 213, 152, 0.16)" } else { "rgba(255, 93, 108, 0.16)" });
    box(5.0, 90.8, 36.0, 7.2, if tank { "#5ee0b4" } else { "#ff6d7c" });
    label(if tank { "TANK" } else { "RELATIVE" }, 23.0, 92.3, if tank { "#8ae2cf" } else { "#ff7080" }, 4.4, 1.0);

    let l = w.held.x < -0.3;
    let r = w.held.x > 0.3;
    let u = w.held.y < -0.3;
    let d = w.held.y > 0.3;
    let kx = 141.5;
    let ky = 11.5;
    draw_keycap(kx, ky - 8.2, u);
    draw_keycap(kx - 5.2, ky - 3.8, l);
    draw_keycap(kx, ky - 3.8, d);
    draw_keycap(kx + 5.2, ky - 3.8, r);
}
