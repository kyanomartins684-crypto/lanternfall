#include <metal_stdlib>
using namespace metal;

struct Uniforms {
    float4x4 viewProjection;
    float4x4 model;
    float4 cameraTime;     // xyz = camera position, w = elapsed seconds
    float4 fogColor;       // rgb = fog color, w = density
    float4 lighting;       // x = sky brightness, y = block brightness, z = ambient, w = alpha cutoff
    float4 atlasInfo;      // x = width, y = height, z = columns, w = tile cell (padding included)
};

struct VertexIn {
    float3 position [[attribute(0)]];
    uint data [[attribute(1)]];
    uint size [[attribute(2)]];
};

struct VertexOut {
    float4 position [[position]];
    float2 atlasBase;
    float2 tileCoord;
    float3 worldPos;
    float3 color;
};

vertex VertexOut lanternVertex(VertexIn in [[stage_in]], constant Uniforms &u [[buffer(1)]]) {
    uint face = in.data & 7u;
    uint corner = (in.data >> 3u) & 3u;
    uint tile = (in.data >> 5u) & 511u;
    uint blockLight = (in.data >> 14u) & 15u;
    uint skyLight = (in.data >> 18u) & 15u;
    uint ao = (in.data >> 22u) & 3u;
    uint anim = (in.data >> 24u) & 3u;

    if (anim == 1u) {
        uint frame = uint(u.cameraTime.w * 8.0) % 16u;
        tile += frame;
    } else if (anim == 2u) {
        uint frame = uint(u.cameraTime.w * 4.0) % 16u;
        tile += frame;
    }

    const uint columns = uint(u.atlasInfo.z);
    const float cellSize = u.atlasInfo.w;
    const float padding = 2.0;
    uint col = tile % columns;
    uint row = tile / columns;
    float2 base = float2(float(col) * cellSize + padding, float(row) * cellSize + padding);

    float2 cornerUV = float2((corner == 1u || corner == 2u) ? 1.0 : 0.0, (corner >= 2u) ? 1.0 : 0.0);
    float sizeU = float(in.size & 0xFFFFu);
    float sizeV = float((in.size >> 16u) & 0xFFFFu);

    float4 world = u.model * float4(in.position, 1.0);
    VertexOut out;
    out.position = u.viewProjection * world;
    out.atlasBase = base;
    out.tileCoord = cornerUV * float2(sizeU, sizeV);
    out.worldPos = world.xyz;

    const float faceShade[6] = { 0.84, 0.72, 1.0, 0.52, 0.9, 0.64 };
    float shade = faceShade[face];
    float aoFactor = 0.56 + 0.1467 * float(ao);
    float sky = (float(skyLight) / 15.0) * u.lighting.x;
    float block = (float(blockLight) / 15.0) * u.lighting.y;
    float light = max(sky, block);
    light = max(light, u.lighting.z);
    out.color = float3(1.0, 0.985, 0.955) * shade * aoFactor * light;
    return out;
}

fragment float4 lanternFragment(VertexOut in [[stage_in]],
                                texture2d<float> atlas [[texture(0)]],
                                constant Uniforms &u [[buffer(1)]]) {
    constexpr sampler atlasSampler(coord::normalized, address::clamp_to_edge, filter::nearest, mip_filter::linear);
    float2 cellUV = fract(in.tileCoord);
    float2 pixel = in.atlasBase + float2(cellUV.x, 1.0 - cellUV.y) * 16.0;
    float2 uv = pixel / float2(u.atlasInfo.x, u.atlasInfo.y);
    float4 tex = atlas.sample(atlasSampler, uv);
    if (tex.a < u.lighting.w) discard_fragment();

    float3 color = tex.rgb * in.color;
    float dist = distance(in.worldPos, u.cameraTime.xyz);
    float fog = 1.0 - exp(-dist * u.fogColor.w);
    color = mix(color, u.fogColor.rgb, clamp(fog, 0.0, 1.0));
    return float4(color, tex.a);
}

struct ColorVertexIn {
    float3 position [[attribute(0)]];
    float4 color [[attribute(1)]];
};

struct ColorVertexOut {
    float4 position [[position]];
    float4 color;
};

vertex ColorVertexOut lanternColorVertex(ColorVertexIn in [[stage_in]], constant Uniforms &u [[buffer(1)]]) {
    ColorVertexOut out;
    out.position = u.viewProjection * float4(in.position, 1.0);
    out.color = in.color;
    return out;
}

fragment float4 lanternColorFragment(ColorVertexOut in [[stage_in]]) {
    return in.color;
}
