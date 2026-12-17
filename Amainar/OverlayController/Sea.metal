#include <metal_stdlib>
using namespace metal;

// Calm open water seen from above, for the overlay's background: a tight texture of small traveling waves
// lit by the sky, over slow broad patches of swell. The knobs live in SeaBackground.swift.
// Distances are in points, times in seconds.

static float hash(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

/// Smooth value noise, 0…1.
static float noise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), u.x),
               mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), u.x), u.y);
}

/// Slope of the wind waves: twelve wave trains of similar length fanning out around the wind, each with
/// sharp crests and flat troughs. Together they make short, criss-crossing crests that travel, as on open water.
/// Each train's phase wanders over a few wavelengths, so crests only line up locally, never across the screen;
/// those patches drift at half the waves' speed, as groups of waves do.
static float2 waveSlope(float2 p, float time, float waveLength, float wavePeriod, float frostBlur) {
    float2 group = (p - float2(0.88, 0.48) * 0.5 * waveLength / wavePeriod * time) / (2.5 * waveLength);
    float wander1 = noise(group);
    float wander2 = noise(group * 1.7 + 13.0);
    float2 slope = 0.0;
    for (int i = 0; i < 12; i++) {
        float angle = 0.5 + 2.0 * (hash(float2(i, 1)) - 0.5);
        float2 direction = float2(cos(angle), sin(angle));
        float wavelength = waveLength * (0.6 + 0.9 * hash(float2(i, 2)));
        // In deep water, longer waves travel faster: the period grows with the root of the length.
        float period = wavePeriod * sqrt(wavelength / waveLength);
        float wander = (2.0 * hash(float2(i, 4)) - 1.0) * wander1 + (2.0 * hash(float2(i, 5)) - 1.0) * wander2;
        float theta = 6.2831 * (dot(p, direction) / wavelength - time / period + hash(float2(i, 3)) + 1.5 * wander);
        // Frosted glass blurs short waves more than long ones, as a Gaussian blur damps each wave by its length.
        float frost = exp(-19.74 * pow(frostBlur / wavelength, 2.0));
        slope += frost * direction * cos(theta) * exp(sin(theta) - 1.0);
    }
    return slope / 3.5;
}

[[ stitchable ]] half4 sea(float2 position, half4 color, float time,
                           half4 deep, half4 light, half4 highlight,
                           float swellPeriod, float swellScale, float swellRange,
                           float waveLength, float wavePeriod, float waveStrength, float glintStrength,
                           float frostBlur, float frostVeil, float frostGrain) {
    float phase = 6.2831 * time / swellPeriod;

    // The swell: the water sits at the light color, and soft deeper patches rise and fall through it,
    // each a little out of step with its neighbors.
    float2 p = position / swellScale;
    float body = noise(p * 0.7 + 0.005 * time);
    float rise = 0.5 + 0.5 * sin(phase - 6.2831 * (noise(p + 3.7) + 0.25 * (p.x + 0.4 * p.y)));
    half3 water = mix(light.rgb, deep.rgb, half(swellRange * smoothstep(0.3, 0.75, mix(body, rise, 0.55))));

    // The wind waves, their crests gently bent, rougher where gusts touch the water and glassier between.
    // Faces turned to the light lean toward the highlight color and faces turned away darken, so the waves
    // show in any palette; crests facing the light carry a faint glint.
    float2 bend = 1.6 * waveLength * (float2(noise(p * 3.0 + 0.02 * time), noise(p * 3.0 + 9.0 - 0.02 * time)) - 0.5);
    float gusts = mix(0.35, 1.2, noise(p * 2.0 - 0.01 * time + 7.0));
    float3 normal = normalize(float3(-waveStrength * gusts * waveSlope(position + bend, time, waveLength, wavePeriod, frostBlur), 1.0));
    float3 skyLight = normalize(float3(-0.4, -0.5, 1.0));
    float sky = dot(normal, skyLight) - skyLight.z;
    float glint = glintStrength * (0.5 + 0.5 * rise) * pow(max(dot(reflect(float3(0, 0, -1), normal), normalize(float3(0.25, 0.35, 1.0))), 0.0), 60.0);

    water = mix(water, highlight.rgb, half(3.0 * max(sky, 0.0))) * half(1.0 + 1.3 * min(sky, 0.0));
    water = mix(water, highlight.rgb, half(glint));

    // Smoked glass over the water, so text reads: it dims the sea toward the deep color, with a fixed fine grain.
    water = mix(water, deep.rgb, half(frostVeil)) + half(frostGrain * (hash(floor(position)) - 0.5));
    return half4(water, 1.0);
}
