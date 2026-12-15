/// Metal source for the drink behind onboarding. Compiled at run time rather
/// than shipped as a `.metal` file, so building Mojito doesn't need Xcode's
/// separately downloaded Metal toolchain.
///
/// Everything is measured in points with the origin at the top left, matching
/// SwiftUI. The struct layouts mirror `SodaRenderer.Uniforms` and
/// `SodaRenderer.GPUBubble`.
enum SodaShader {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Uniforms {
        float2 size;
        float scale;
        float time;
        float4 top;
        float4 middle;
        float4 bottom;
        float4 light;
        float4 lime;      // center.xy, radius, rotation
        int bubbleCount;
        float fizz;
        float2 pad;
    };

    struct Bubble {
        float2 center;
        float radius;
        float slot;       // atlas slot, or -1 for an empty bubble
        float pop;        // 0 = whole, 1 = gone
        float tilt;
        float2 pad;
    };

    struct VertexOut { float4 position [[position]]; };

    vertex VertexOut soda_vertex(uint id [[vertex_id]]) {
        float2 corner = float2((id << 1) & 2, id & 2);
        return { float4(corner * 2.0 - 1.0, 0.0, 1.0) };
    }

    static float hash11(float n) { return fract(sin(n * 127.1) * 43758.5453); }

    static float4 hash24(float2 p) {
        float4 q = float4(dot(p, float2(127.1, 311.7)), dot(p, float2(269.5, 183.3)),
                          dot(p, float2(419.2, 371.9)), dot(p, float2(97.3, 157.7)));
        return fract(sin(q) * 43758.5453);
    }

    static float noise(float2 p) {
        float2 i = floor(p), f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        float a = hash24(i).x, b = hash24(i + float2(1, 0)).x;
        float c = hash24(i + float2(0, 1)).x, d = hash24(i + float2(1, 1)).x;
        return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
    }

    static float2 rotate(float2 p, float a) {
        float s = sin(a), c = cos(a);
        return float2(c * p.x - s * p.y, s * p.x + c * p.y);
    }

    /// A backlit slice, slightly out of focus. Returns colour and coverage.
    static float4 limeSlice(float2 p, constant Uniforms &u) {
        float2 q = rotate(p - u.lime.xy, u.lime.w) / u.lime.z;
        float r = length(q);
        if (r > 1.08) { return float4(0); }
        const float count = 9.0;
        const float halfAngle = M_PI_F / count;
        float turn = atan2(q.y, q.x) / (2.0 * halfAngle);
        float sector = floor(turn);
        float side = (fract(turn) - 0.5) * 2.0 * halfAngle;

        // Distance in from the edge of a rounded wedge.
        float toMembrane = r * sin(halfAngle - abs(side)) - 0.018;
        float toPith = 0.83 - r;
        float k = 0.07;
        float h = clamp(0.5 + 0.5 * (toPith - toMembrane) / k, 0.0, 1.0);
        float inside = mix(toPith, toMembrane, h) - k * h * (1.0 - h);
        float flesh = smoothstep(0.0, 0.06, inside);

        // Juice sacs: long cells that fan out from the middle and bend a little.
        float bend = side + 0.03 * sin(r * 8.0 + sector * 2.0);
        float sacs = noise(float2(bend * 30.0 + sector * 17.0, r * 7.0 - sector * 3.0));
        float fine = noise(float2(bend * 64.0 + sector * 31.0, r * 15.0));
        float pulp = 0.94 + 0.13 * smoothstep(0.1, 0.9, sacs) + 0.05 * fine;

        float3 pith = float3(0.91, 0.99, 0.68);
        float3 fleshColor = mix(float3(0.62, 0.90, 0.20), float3(0.76, 0.96, 0.28), r) * pulp;
        float3 c = mix(pith, fleshColor, flesh);
        c = mix(c, float3(0.24, 0.62, 0.10), smoothstep(0.90, 0.965, r));
        return float4(c, 1.0 - smoothstep(0.965, 1.02, r));
    }

    static float3 liquid(float2 p, constant Uniforms &u) {
        float2 uv = p / u.size;
        float t = u.time;

        float2 warp = float2(noise(uv * 2.3 + float2(t * 0.05, -t * 0.04)),
                             noise(uv * 2.1 + float2(-t * 0.04, t * 0.06) + 7.3)) - 0.5;
        float depth = uv.y + warp.y * 0.34 + (uv.x - 0.5) * 0.16 + warp.x * 0.12;
        float3 c = mix(u.top.rgb, u.middle.rgb, smoothstep(-0.05, 0.50, depth));
        c = mix(c, u.bottom.rgb, smoothstep(0.38, 1.12, depth));

        float4 slice = limeSlice(p + warp * 10.0, u);
        c = mix(c, slice.rgb * mix(1.06, 0.78, uv.y), slice.a * mix(0.78, 0.50, uv.y));

        // Light through the glass, fanning out from above the top left.
        float2 source = float2(u.size.x * 0.22, -u.size.y * 0.55);
        float2 ray = p - source;
        float angle = atan2(ray.x, ray.y);
        float shaft = noise(float2(angle * 6.0 + t * 0.05, 1.0)) * noise(float2(angle * 13.0 - t * 0.07, 4.0));
        float fall = 1.0 - smoothstep(-0.1, 0.95, uv.y);
        c += u.light.rgb * smoothstep(0.10, 0.95, shaft) * fall * 0.30;
        c += u.light.rgb * exp(-dot(ray, ray) / (u.size.y * u.size.y * 0.72)) * 0.55;

        return c;
    }

    /// Adds one layer of rising bubbles. Each column has its own speed, so the
    /// layer reads as separate strings of fizz rather than a scrolling sheet.
    static float3 fizz(float3 c, float2 p, float cell, float speed, float seed,
                       float amount, float smallest, float largest, float blur, constant Uniforms &u) {
        float column = floor(p.x / cell);
        float pace = speed * (0.65 + 0.7 * hash11(column * 3.7 + seed));
        float2 q = float2(p.x, p.y + u.time * pace + hash11(column + seed * 5.1) * cell);
        float2 id = float2(column, floor(q.y / cell));
        float4 rnd = hash24(id + seed * 19.7);
        if (rnd.x > amount) { return c; }

        float2 f = (fract(q / cell) - 0.5) * cell;
        float r = mix(smallest, largest, rnd.w * rnd.w);
        float room = cell * 0.5 - r - blur;
        float2 offset = (rnd.yz - 0.5) * 1.4 * max(room, 0.0);
        offset.x += sin(u.time * (1.1 + rnd.y) + rnd.z * 40.0) * min(room * 0.3, 3.0);
        float2 d = f - offset;
        float dist = length(d);
        float cover = 1.0 - smoothstep(r - blur, r + blur, dist);
        if (cover <= 0.0) { return c; }

        float2 n = d / r;
        float rim = smoothstep(0.45, 1.0, dist / r);
        float glint = exp(-dot(n - float2(-0.38, -0.42), n - float2(-0.38, -0.42)) * 9.0);
        float bounce = exp(-dot(n - float2(0.36, 0.48), n - float2(0.36, 0.48)) * 5.0);
        float3 light = u.light.rgb * (0.10 + rim * 0.30 + glint * 0.75 + bounce * 0.28);
        // Bubbles near the bottom have only just formed.
        float born = 1.0 - smoothstep(0.86, 1.0, p.y / u.size.y);
        return c + light * cover * mix(0.35, 1.0, born);
    }

    fragment float4 soda_fragment(VertexOut in [[stage_in]],
                                  constant Uniforms &u [[buffer(0)]],
                                  constant Bubble *bubbles [[buffer(1)]],
                                  texture2d<float> atlas [[texture(0)]]) {
        constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_zero);
        float2 p = in.position.xy / u.scale;

        float3 c = liquid(p, u);
        c = fizz(c, p, 150.0, 9.0, 1.0, 0.42 * u.fizz, 16.0, 46.0, 13.0, u);
        c = fizz(c, p, 46.0, 24.0, 2.0, 0.34 * u.fizz, 2.0, 7.5, 1.3, u);
        c = fizz(c, p, 22.0, 38.0, 3.0, 0.30 * u.fizz, 0.8, 2.6, 0.7, u);

        for (int i = 0; i < u.bubbleCount; i++) {
            Bubble b = bubbles[i];
            float r = b.radius * (1.0 + b.pop * 0.32);
            float2 d = p - b.center;
            float dist = length(d);
            float shadow = exp(-max(dist - r, 0.0) / 9.0) * 0.16 * (1.0 - b.pop);
            c *= 1.0 - shadow * step(r, dist);
            float cover = 1.0 - smoothstep(r - 0.8, r + 0.8, dist);
            if (cover <= 0.0) { continue; }

            float2 n = d / r;
            float flat = min(length(n), 1.0);
            float facing = sqrt(1.0 - flat * flat);
            float shell = 1.0 - b.pop;

            // A sphere of gas bends what is behind it away from the middle.
            float3 inner = liquid(b.center + n * r * (1.0 + 2.2 * flat * flat), u) * 1.06;

            if (b.slot >= 0.0) {
                float2 e = rotate(n, -b.tilt) / (1.46 + 0.16 * facing + b.pop * 0.5);
                if (max(abs(e.x), abs(e.y)) < 0.5) {
                    float2 cellUV = e + 0.5;
                    float2 slot = float2(fmod(b.slot, 8.0), floor(b.slot / 8.0));
                    float4 glyph = atlas.sample(smooth, (slot + cellUV) / 8.0);
                    glyph *= 1.0 - b.pop;
                    inner = inner * (1.0 - glyph.a) + glyph.rgb;
                }
            }

            float rim = pow(1.0 - facing, 2.4);
            float2 g = n - float2(-0.42, -0.50);
            float glint = exp(-dot(g, g) * 26.0);
            float crescent = smoothstep(0.70, 0.90, flat) * (1.0 - smoothstep(0.90, 1.0, flat))
                * smoothstep(0.25, 1.0, dot(normalize(n + 1e-4), normalize(float2(0.55, 0.80))));
            float3 lit = inner + u.light.rgb * (rim * 0.52 + crescent * 0.42) + glint * 0.85;
            c = mix(c, lit, cover * mix(shell * shell, 1.0, step(b.pop, 0.0)));
        }

        // Break up banding in the long gradients.
        c += (hash24(in.position.xy).x - 0.5) / 170.0;
        return float4(saturate(c), 1.0);
    }
    """
}
