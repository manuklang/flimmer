#include <metal_stdlib>
using namespace metal;

constexpr sampler smp(filter::linear, mip_filter::linear, address::clamp_to_edge);
#define TEX2D texture2d<float>
#define TEX(t, uv) t.sample(smp, uv)
