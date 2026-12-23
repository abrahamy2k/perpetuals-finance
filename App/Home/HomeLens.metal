#include <metal_stdlib>
using namespace metal;

/// The distance to the edge of a rounded rectangle: negative inside.
static float roundedRect(float2 point, float2 size, float radius) {
    float2 q = abs(point - size * 0.5) - size * 0.5 + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

/// Which way the edge faces.
static float2 facing(float2 point, float2 size, float radius) {
    float2 x = float2(0.5, 0.0);
    float2 y = float2(0.0, 0.5);
    float2 slope = float2(
        roundedRect(point + x, size, radius) - roundedRect(point - x, size, radius),
        roundedRect(point + y, size, radius) - roundedRect(point - y, size, radius));
    return slope / max(length(slope), 1e-4);
}

/// Home's light at a point of the screen, premultiplied. It is drawn as HomeBackground draws it: 402 by 650, filling
/// the width from the top. Past its edges it folds back, so an edge always has something to bend.
static float4 lightAt(float2 point, float width, texture2d<half> light) {
    constexpr sampler folded(filter::linear, address::mirrored_repeat);
    float2 design = float2(402.0, 650.0);
    float scale = max(width / design.x, 1.0);
    float2 place = (point - float2(width, design.y) * 0.5) / scale + design * 0.5;
    return float4(light.sample(folded, place / design));
}

/// A thick clear lens over Home's light. The bend starts at the middle of the glass and grows to its edge, where it
/// reaches `bend` points past it, and each colour bends by its own measure. Nothing is frosted.
///
/// `origin` is the lens on the screen: the light stands still, so the picture inside changes with every point the
/// lens travels, on either axis.
[[ stitchable ]] half4 homeLens(
    float2 position, half4 color, float2 size, float2 origin, float width, float bend,
    float dispersion, float gain, half4 canvas, texture2d<half> light
) {
    // Measured on a rounder shape than the card, so the bend turns its corners without a crease.
    float round = min(size.x, size.y) * 0.5;
    float edge = 1.0 - saturate(-roundedRect(position, size, round) / round);
    float curve = edge * edge * edge;
    float2 push = facing(position, size, round) * curve * bend;
    // The middle takes in more than its own size, so the light crosses the glass faster than the glass moves.
    float2 wide = (position - size * 0.5) * 0.35 * (1.0 - curve);

    float2 point = origin + position + wide;
    float4 red = lightAt(point + push * (1.0 + dispersion), width, light);
    float4 green = lightAt(point + push, width, light);
    float4 blue = lightAt(point + push * (1.0 - dispersion), width, light);
    float3 bent = float3(red.r, green.g, blue.b);
    float3 cover = float3(red.a, green.a, blue.a);

    float3 base = float3(canvas.rgb);
    float3 lit = base + (bent - base * cover) * gain * mix(0.6, 1.5, curve);
    return half4(half3(saturate(lit)), 1.0) * color.a;
}
