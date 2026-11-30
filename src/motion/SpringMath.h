#pragma once

#include <algorithm>
#include <cmath>

// The spring from design/prototype/kit.js ("Tiny spring engine shared by every component"),
// line for line: unit mass, stiffness k, damping c, semi-implicit Euler, 4 substeps a frame.
namespace motion {

struct SpringState {
    double x = 0; // value
    double v = 0; // velocity
    double t = 0; // target
    double k = 400;
    double c = 30;
};

constexpr int kSubsteps = 4;
constexpr double kMaxFrame = 1.0 / 30.0;
constexpr double kRest = 1e-3;

// level: 0 off (jump to target), 1 partial (critically damped, no overshoot), 2 and 3 as designed.
inline void step(SpringState &s, double dt, int level)
{
    if (level == 0) {
        s.x = s.t;
        s.v = 0;
        return;
    }
    const double c = level == 1 ? std::max(s.c, 2 * std::sqrt(s.k)) : s.c;
    const double a = -s.k * (s.x - s.t) - c * s.v;
    s.v += a * dt;
    s.x += s.v * dt;
}

inline bool moving(const SpringState &s)
{
    return std::abs(s.v) > kRest || std::abs(s.x - s.t) > kRest;
}

// One display frame: clamp dt like the prototype, then substep.
inline bool frame(SpringState &s, double frameSeconds, int level)
{
    const double dt = std::min(frameSeconds, kMaxFrame) / kSubsteps;
    for (int i = 0; i < kSubsteps; ++i)
        step(s, dt, level);
    if (!moving(s)) {
        s.x = s.t;
        s.v = 0;
        return false;
    }
    return true;
}

} // namespace motion
