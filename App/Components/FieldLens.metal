#include <metal_stdlib>
using namespace metal;

/// The field's colour at a point of the field. Its image fills the width or the height, whichever asks for more,
/// centred across and from the top, as the ground of the screen draws it.
static float3 fieldColour(texture2d<half> image, float2 point, float2 field) {
    constexpr sampler soft(address::clamp_to_edge, filter::linear);
    float2 pixels = float2(image.get_width(), image.get_height());
    float2 drawn = pixels * max(field.x / pixels.x, field.y / pixels.y);
    float2 start = float2((field.x - drawn.x) * 0.5, 0.0);
    return float3(image.sample(soft, (point - start) / drawn).rgb);
}

/// A card of thick clear glass over the field, as optics. In its middle each point looks at the field almost straight
/// behind it. Towards the edge, where the surface curves, it looks further and further inside the card, red a little
/// less than green and blue a little more, and the light it gathers grows on the two sides.
///
/// place: the card's corner in the field, then the field's size.
/// bend:  how wide the curved edge is, how far the very edge looks, how much the colours part, how much of the field's
///        width the middle shows.
/// light: the field's light in the middle, what the edge adds, how much of that is left along the top and the foot, how
///        rich the colours are.
[[ stitchable ]] half4 fieldLens(
    float2 position, half4 color, float2 size, float radius, float4 place, float4 bend, float4 light, half4 body,
    texture2d<half> image
) {
    float2 middle = size * 0.5;
    float2 point = position - middle;
    float shortest = min(middle.x, middle.y);
    float rounded = min(radius, shortest);
    float2 facing = float2(point.x < 0.0 ? -1.0 : 1.0, point.y < 0.0 ? -1.0 : 1.0);

    // How deep inside the card.
    float2 corner = abs(point) - (middle - rounded);
    float depth = rounded - length(max(corner, 0.0)) - min(max(corner.x, corner.y), 0.0);
    // The way out turns on a wider corner than the card's own, so the curved edge has no crease where two sides meet.
    float2 turn = abs(point) - (middle - min(max(rounded, bend.x * 1.3), shortest));
    float2 outward = turn.x > 0.0 && turn.y > 0.0
        ? normalize(turn) * facing : (turn.x > turn.y ? float2(facing.x, 0.0) : float2(0.0, facing.y));

    float edge = clamp(1.0 - max(depth, 0.0) / bend.x, 0.0, 1.0);
    float slope = 1.0 - sqrt(max(0.0, 1.0 - edge * edge));
    float2 straight = place.xy + middle + point * bend.w;
    float2 push = outward * bend.y * slope;
    float3 seen = float3(
        fieldColour(image, straight - push * (1.0 - bend.z), place.zw).r,
        fieldColour(image, straight - push, place.zw).g,
        fieldColour(image, straight - push * (1.0 + bend.z), place.zw).b);
    float grey = dot(seen, float3(0.213, 0.715, 0.072));
    seen = max(float3(0.0), grey + (seen - grey) * light.w);

    float side = light.z + (1.0 - light.z) * pow(abs(outward.x), 1.5);
    float gathered = light.x + light.y * edge * edge * edge * side;
    float3 glass = float3(body.rgb) + seen * gathered;

    // The line where the light enters: along the two sides, and gone over the top and the foot.
    float line = 1.0 - smoothstep(0.35, 1.05, depth);
    float down = min(position.y, size.y - position.y) / max(rounded, 1.0);
    float held = down < 0.4 ? mix(0.05, 0.6, down / 0.4) : mix(0.6, 1.0, clamp((down - 0.4) / 0.6, 0.0, 1.0));
    float across = position.x / size.x;
    float white = across < 0.5 ? mix(0.95, 0.5, across * 2.0) : mix(0.5, 0.8, across * 2.0 - 1.0);
    glass = mix(glass, float3(1.0), line * held * white);

    // A trace of grain, so the dark body does not band.
    float grain = fract(sin(dot(floor(position * 3.0), float2(12.9898, 78.233))) * 43758.5453) - 0.5;
    return half4(half3(clamp(glass + grain / 255.0, 0.0, 1.0)), 1.0h) * color.a;
}
