namespace hit_stop_lesson;
import stage;
import sparring;
import std;
import math;

export "hit-stop" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let pause = if toggle("on") { number_control("hold",220.0)/1000.0 } else { 0.0 };
    let t = time%2.8;
    let contact = sparring::CONTACT;
    // The animation, spark and recoil all sample one clock. Hold it at contact,
    // then subtract the pause so no animation frames are skipped on release.
    let action = if t < contact { t } else { max(contact,t-pause) };
    sparring::exchange(action);
}
