#include <metal_stdlib>
using namespace metal;

// Two stations in the air at once, the way an old set received them. Runs for every pixel, 60 times a second.

/// The same fields, in the same order, as Air in Dial.swift.
struct Air { float a, b, snow, time, shapeA, shapeB, front, calm; };
struct Spot { float4 at [[position]]; float2 uv; };

vertex Spot wholeScreen(uint i [[vertex_id]]) {
    float2 p = float2((i << 1) & 2, i & 2);
    return { float4(p * float2(2, -2) + float2(-1, 1), 0, 1), p };
}

static float luck(float2 p) {
    p = fract(p * float2(0.1234, 0.4561));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

/// The film in its own shape, with black around it.
static float3 film(texture2d<float> picture, float2 uv, float shape) {
    constexpr sampler smooth(filter::linear, address::clamp_to_zero);
    float wide = shape / (16.0 / 9.0);
    return picture.sample(smooth, (uv - 0.5) * (wide > 1 ? float2(1, wide) : float2(1 / wide, 1)) + 0.5).rgb;
}

fragment float4 bleed(Spot in [[stage_in]], texture2d<float> one [[texture(0)]], texture2d<float> two [[texture(1)]], constant Air &air [[buffer(0)]]) {
    float2 uv = in.uv;
    float weak = air.snow * (1 - air.calm), line = floor(uv.y * 540), beat = floor(air.time * 30);

    // A weak signal: every line loses its place a little, and one torn band drifts down the screen.
    float slip = weak * ((luck(float2(line, beat)) - 0.5) * 0.012 + sin(uv.y * 7 + air.time * 2.3) * 0.006);
    slip += weak * (1 - smoothstep(0.0, 0.06, abs(uv.y - fract(air.time * 0.07)))) * 0.05;
    float3 p = film(one, float2(uv.x + slip, uv.y), air.shapeA), q = film(two, float2(uv.x - slip, uv.y), air.shapeB);

    // Colour is the first thing to go.
    const float3 eye = float3(0.2126, 0.7152, 0.0722);
    float light = dot(p, eye), other = dot(q, eye);
    p = mix(p, float3(light), weak * 0.85);
    q = mix(q, float3(other), weak * 0.85);

    // The bleed. The film in front wins where it's light. Where it's dark, the other one shows through.
    float key = mix(1 - smoothstep(0.18, 0.62, other), smoothstep(0.18, 0.62, light), air.front);
    float lead = (air.a - air.b) / max(0.001, air.a + air.b);
    float3 picture = mix(q, p, saturate(key * (1 - abs(lead)) + max(lead, 0.0)));

    // Snow, in grains too fine to count as flashing (WCAG 2.3.1).
    float grain = luck(floor(in.at.xy / 2) + (air.calm > 0 ? 0 : beat * 7.31));
    return float4(mix(picture, picture * 0.2 + grain * grain * 0.5, air.snow), 1);
}
