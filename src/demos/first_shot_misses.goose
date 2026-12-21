namespace first_shot_misses_lesson;
import stage;
import std;
import math;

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

// Use a near-orthographic view with the firing plane at z=7. Both the
// view cone and the tracer are drawn in the same coordinates as the guns.
fn dock(t: f64) {
    scene3(t,0,1.17,1,"#28445c","#123349",80,50,7,100000);
    shape3(BLOCK,80,50,-4,230,180,4,"#17374b",WAVES);
    for j in 7 {
        for i in 12 {
            let x=i*14+3;
            let y=18*j-5;
            shape3(BLOCK,x,y,-1.7,13.85,17.8,3.4,if (i+j)%2==0 { "#284957" } else { "#2d545f" },METAL);
            shape3(DRUM,x-5.8,y-7.5,0,0.84,0.84,0.4,"#cd9266",METAL);
        }
    }
    hoop3(80,54,0.1,21,0.34,"#c09354",METAL);
    hoop3(80,54,0.1,23,0.2,"#c09354",METAL);
    for j in 2 {
        let x=19+j*122;
        for i in 3 {
            rod3(x-5+i*4,-16,3,x-5+i*4,120,3,1.8,"#905137",METAL);
        }
        for i in 6 {
            let y=19*i;
            shape3(BLOCK,x,y,5,15,2.4,1,"#e6aa50",METAL);
            shape3(BLOCK,x,y+8,6,4.5,10,3,"#142539");
            shape3(BLOCK,x,y+8,7.6,2.5,8,0.4,"#63fff4",NEON);
            shape3(BLOCK,x+(j*2-1)*13,y,6,10,18.5,12,"#1b2c3b",GRAIN);
        }
        for i in 6 {
            let y=j*111-5;
            shape3(BLOCK,35+18*i,y,3,17.7,9,7,"#182938",METAL);
            shape3(BLOCK,35+18*i,y,6.6,13,1.4,0.5,"#ffba58",NEON);
        }
    }
}

fn operative(x: f64, y: f64, a: f64, c: const u8[:], recoil: f64, fall: f64) {
    push3(x,50+(y-50)/sin(1.17),fall*3,a,0,-1.5*fall);
    push3(-1.3*recoil,-1.7,0,0,0,0,0.91);
    scout3(0.82,c,c,true);
    carbine3();
    shape3(BLOCK,0,0,14.5,1.3,6,0.4,"#ffe2a4");
    shape3(ROUND,-3.3,0,6,3.5,6,6,"#25293b");
    pop3();
    pop3();
}

export "first-shot-misses" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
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
    dock(t);
    if alive {
        let entry = clamp(1-u/0.4,0,1);
        operative(sx+8*entry*cos(toward),sy+8*entry*sin(toward),to_player,"#e54242",clamp(1-abs(u-FIRE)*7,0,1),0);
    }
    let fall=if dies { clamp((u-FIRE)/0.28,0,1) } else { 0.0 };
    operative(CX,CY,face,"#1b8aff",recoil,fall);
    if u>=FIRE && u<FIRE+0.2 { light3(sx,sy,8,26); }
    if recoil>0 { light3(CX,CY,8,20); }
    finish3();

    // The player's blue field of view cone: crisp translucent sector + Art Deco range arcs.
    arc_fill(CX, CY, 58, face - HALF_VIEW, face + HALF_VIEW, "rgba(86,184,255,0.16)");
    arc_fill(CX, CY, 26, face - HALF_VIEW, face + HALF_VIEW, "rgba(116,208,255,0.14)");
    arc_stroke(CX, CY, 58, face - HALF_VIEW, face + HALF_VIEW, "rgba(130,212,255,0.45)", 0.7);
    arc_stroke(CX, CY, 32, face - HALF_VIEW, face + HALF_VIEW, "rgba(130,212,255,0.22)", 0.45);
    line_w(CX, CY, CX + 58 * cos(face - HALF_VIEW), CY + 58 * sin(face - HALF_VIEW), "rgba(135,214,255,0.52)", 0.7);
    line_w(CX, CY, CX + 58 * cos(face + HALF_VIEW), CY + 58 * sin(face + HALF_VIEW), "rgba(135,214,255,0.52)", 0.7);

    if alive {
        if u < FIRE && !seen(r) {
            let ly = max(19.0, sy - 13.0);
            round_rect(sx - 13.5, ly, 27.0, 5.4, 1.4, "rgba(28,8,14,0.88)");
            box(sx - 13.3, ly + 0.2, 26.6, 5.0, "rgba(255,112,128,0.55)");
            label("UNSEEN", sx, ly + 1.0, "#ffb8c0", 3.4, 1);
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
        let mx = sx + cos(to_player) * 10.5;
        let my = sy + sin(to_player) * 10.5;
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
            round_rect(CX + 6.5, CY - 17.5 - 6 * a, 16.0, 6.2, 1.5, "rgba(42,8,14,0.88)");
            label("-35", CX + 14.5, CY - 16.4 - 6 * a, "#ff8b96", 4.6, 1);
        } else {
            ring_w(CX, CY, 8 + 11 * a, "#96e8ff", 0.85, 2.0, 1.8);
            let ly = CY - 19.0 - 4.0 * a;
            round_rect(CX - 23.0, ly, 46.0, 6.0, 1.6, "rgba(6,24,28,0.88)");
            box(CX - 22.8, ly + 0.2, 45.6, 5.6, "rgba(116,242,208,0.5)");
            label("WARNING SHOT", CX, ly + 1.1, "#7ef5d8", 3.9, 1);
        }
        opacity(1);
    }

    // Return fire.
    if !dies && u >= RETURN && u < RETURN + 0.12 {
        let px0 = CX + 10.5 * cos(face);
        let py0 = CY + 10.5 * sin(face);
        additive(true);
        radial_glow(px0, py0, 6.5, "rgba(170,240,255,0.95)", "rgba(80,190,255,0.0)");
        line_w(px0, py0, sx, sy, "rgba(110,220,255,0.7)", 2.2);
        line_w(px0, py0, sx, sy, "#ffffff", 0.8);
        additive(false);
    }
    if !dies && u >= RETURN + 0.1 && u < RETURN + 0.45 {
        let a = (u - RETURN - 0.1) / 0.35;
        additive(true);
        opacity(1.0 - a);
        radial_glow(sx, sy, 8.0 * (1.0 - a) + 2.0, "rgba(255,235,170,0.85)", "rgba(255,150,60,0.0)");
        ring_w(sx, sy, 3.0 + 11.0 * a, "#fff2c6", 0.9);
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
