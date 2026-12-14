namespace ceiling_run_lesson;
import stage;
import std;
import math;

// Integrate a constant loss of speed along the ceiling. At zero speed
// contact breaks and gravity takes over.
export "ceiling-run" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, -0.04, 1.69 + angle3()*0.56, 0.97, "#583369", "#ff9564", 80, 50, 0, 390);
    skyline3(t, false);
    for i in 12 {
        let x = i*15.0;
        shape3(BLOCK, x, 6, 0, 14.9, 22, 25, "#343052", METAL);
        shape3(BLOCK, x, 17, 0, 15, 2, 25, GOLD, NEON);
        shape3(CONE, x, 19, -9, 10, 10, 10 + 11*scenic_seed(i), "#814254", 0, 0, -PI/2);
    }
    shape3(BLOCK, 152, 70, 0, 32, 80, 23, INK);
    shape3(BLOCK, 152, 30, 0, 32, 2, 23, GOLD, NEON);
    let loss = number_control("loss", 22);
    let start = number_control("speed", 70);
    let age = t%4.5;
    let stop = start/loss;
    let time = min(age, stop);
    let x = 15 + start*time - 0.5*loss*time*time;
    let reached = x >= 139;
    let y = 18 + 70*max(0, age - stop)*max(0, age - stop);
    for j in 24 {
        let u = 15 + j*5.0;
        let swept = u < x;
        let drift = max(0, x - u)*0.4;
        if !swept || drift < 13 {
            let v = 20 + scenic_seed(j)*4 + drift;
            shape3(ROCK, u + sin(j*3.1)*drift*0.4, v, 0, 4, 3, 3, if swept { WHITE } else { "#ef9854" }, 0, t*j);
        }
    }
    push3(min(x, 145), if reached { 29.0 } else { y }, 0, if reached { 0.0 } else { PI }, PI/2);
    bot3(if reached { 0.0 } else { x*0.5 }, MINT);
    pop3();
    finish3();
    round_rect(8, 81, 120, 12, 4, INK);
    label(if reached { "ACROSS" } else { if time >= stop { "FALL" } else { "SPEED" } }, 13, 84.5, WHITE, 4.6);
    rect(41, 85, 80, 4, "#3d365c");
    rect(41, 85, max(0, start - loss*time)*0.8, 4, if reached { MINT } else { GOLD });
}
