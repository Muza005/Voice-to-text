#pragma once

// What the machine can do, for choosing the animation level on first start (SPEC 10).
namespace SystemInfo {
int cpuThreads();
double memoryGiB();       // 0 when unknown
bool reduceMotion();      // the system "reduce animations" switch
// 3 maximum by default; 2 on a weak machine; 1 when the system asks for less motion.
// softwareRendering: the window is drawn without a GPU (llvmpipe, WARP, Qt software backend).
int recommendedAnimationLevel(bool softwareRendering);
int recommendedAnimationLevel(int threads, double memGiB, bool softwareRendering, bool reduceMotion);
} // namespace SystemInfo
