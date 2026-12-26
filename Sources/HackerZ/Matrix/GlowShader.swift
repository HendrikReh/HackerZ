/// What the graphics chip does to every picture, in the Metal language. See `Glow`.
nonisolated enum GlowShader {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;
    constexpr sampler smooth(filter::linear, address::clamp_to_edge);
    constexpr sampler exact(filter::nearest, address::clamp_to_edge);

    // The same as Glow.Frame.
    struct Frame {
        float4 eye;      // and the time
        float4 right;    // and how much of it is in the picture
        float4 up;       // likewise
        float4 forward;  // and the alarm
        float4 zenith;   // and the height of the water
        float4 middle;   // and where the haze begins
        float4 horizon;  // and how rough the water is
        float4 glow;     // and in which direction
        float4 depth;    // two numbers to get from depth to distance, the lines on the water, the number of lamps
    };
    struct Lamp { float4 place; float4 color; };
    // The same as Glow.Room. In metres, from the middle of the large screen.
    struct Room {
        float4 eye;      // and the size of a metre out there
        float4 right;    // and whether there is a room at all
        float4 up;       // and the time
        float4 forward;  // and how much noise is on the screen
        float4 bounds;   // what the photographs cover: left, right, bottom, top
        float4 home;     // where they were taken, and how bright the screens are
        float4 screen;   // half of its width and height
        float4 wall;     // a point of it
        float4 wallUp;   // and which way is up there
        float4 lights[4];
    };

    static float hash(float2 p) { p = fract(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
    static float noise(float2 p) {
        float2 i = floor(p), f = fract(p);
        f = f * f * (3 - 2 * f);
        return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
    }
    static float hills(float2 p) { return noise(p) * 0.5 + noise(p * 2.1 + 7) * 0.3 + noise(p * 4.3 + 3) * 0.2; }

    /// From the middle of the lens through a point of the picture. One unit deep.
    static float3 ray(constant Frame &f, float2 uv) {
        return f.forward.xyz + f.right.xyz * (uv.x * 2 - 1) * f.right.w + f.up.xyz * (1 - uv.y * 2) * f.up.w;
    }
    static float deep(constant Frame &f, float depth) { return depth <= 0 ? 1e5 : f.depth.y / (depth + f.depth.x); }

    /// Our horizon lies a little lower than a real one, so that it is in the picture.
    static float3 sky(constant Frame &f, float3 d) {
        float h = d.y + 0.07;
        float3 c = mix(f.middle.xyz, f.zenith.xyz, smoothstep(0.02, 0.6, h));
        float2 way = normalize(d.xz + float2(1e-5, 0));
        float side = max(0.0, dot(way, float2(sin(f.glow.w), -cos(f.glow.w))));
        float clouds = hills(way * 3.1 + float2(h * 9 + f.eye.w * 0.006, h * 3));
        c += f.horizon.xyz * (exp(-abs(h) * 16) * (0.8 + 0.5 * clouds) + exp(-abs(h) * 5) * 0.28 * clouds);
        c += f.glow.xyz * exp(-abs(h) * 9.0) * pow(side, 4.0) * (0.45 + 1.1 * clouds);
        return c;
    }
    static float haze(constant Frame &f, float far) { return 1 - exp(-pow(max(0.0, far - f.middle.w) / 46, 1.6)); }

    /// Which way the water leans.
    static float2 slope(constant Frame &f, float2 p, float far) {
        float2 lean = 0;
        float t = f.eye.w;
        const float3 waves[5] = { float3(0.8, 0.6, 1.1), float3(-0.5, 0.87, 1.9), float3(0.98, -0.2, 3.1), float3(0.3, 0.95, 5.3), float3(-0.9, 0.43, 8.7) };
        for (int i = 0; i < 5; i++) {
            float k = waves[i].z;
            lean += waves[i].xy * cos(dot(p, waves[i].xy) * k + t * sqrt(k) * 0.9 + i * 1.7) * exp(-far * k * 0.004);
        }
        lean += (float2(noise(p * 2.7 + t * 0.35), noise(p * 2.7 + 19 - t * 0.3)) - 0.5) * 3 * exp(-far * 0.012);
        return lean * f.horizon.w * 0.016;
    }

    /// Drops on the window. Where they bend the light to, and how clear the glass is there.
    static float3 drops(float2 p, float t) {
        float2 bend = 0;
        float clear = 0;
        // Small ones that sit there for a while.
        for (int layer = 0; layer < 2; layer++) {
            float2 at = p * (layer == 0 ? 62.0 : 105.0) + layer * 17, cell = floor(at);
            float luck = hash(cell + 3.7), life = fract(luck * 7 + t * 0.05);
            float2 off = fract(at) - 0.5 - (float2(hash(cell), hash(cell + 9.1)) - 0.5) * 0.6;
            float size = 0.1 + 0.24 * hash(cell + 5.3), here = smoothstep(size, size * 0.35, length(off)) * step(0.45, luck) * smoothstep(0.0, 0.1, life) * smoothstep(1.0, 0.7, life);
            bend += off * here * 1.3;
            clear = max(clear, here);
        }
        // Large ones that run, stop, and run on, with a wet trail behind them.
        for (int layer = 0; layer < 2; layer++) {
            float wide = layer == 0 ? 0.052 : 0.031, high = layer == 0 ? 0.34 : 0.22;
            float2 at = float2(p.x / wide + layer * 5.3, p.y / high);
            float column = floor(at.x), luck = hash(float2(column, layer + 1.0));
            at.y += t * (0.035 + 0.05 * luck) + luck * 9;
            float2 cell = float2(column, floor(at.y));
            float chance = hash(cell + 21.0);
            if (chance < 0.42) continue;
            float beat = fract(t * 0.11 * (0.6 + luck) + chance * 5), fall = 0.86 - 0.72 * smoothstep(0.0, 1.0, beat + 0.13 * sin(beat * 18.0));
            float y = fract(at.y), x = fract(at.x) - 0.5 - (chance - 0.7) * 0.7 - 0.1 * sin(at.y * 11 + luck * 6);
            float2 off = float2(x * wide, (y - fall) * high) / 0.0085;
            float body = smoothstep(1.0, 0.45, length(off * float2(1, 0.72)));
            float trail = smoothstep(0.0065, 0.0025, abs(x) * wide) * smoothstep(fall, fall + 0.04, y) * smoothstep(0.98, 0.7, y);
            bend += off * body * 0.55 + float2(x * wide / 0.0085, 0) * trail * 0.35;
            clear = max(clear, max(body, trail * 0.8));
        }
        return float3(bend, clear);
    }

    /// One ray into the flat. Nothing in the last place means that it leaves through the screen.
    static float4 flat_(constant Room &r, float3 way, float z, array<texture2d<float>, 4> front, array<texture2d<float>, 4> back,
                        texture2d<float> window, texture2d<float> city) {
        constexpr sampler fine(filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(4));
        float2 low = r.bounds.xz, size = r.bounds.yw - low;
        float gate = -r.eye.z / way.z;
        bool isOpen = way.z < 0 && all(abs(r.eye.xy + way.xy * gate) < r.screen.xy);
        if (isOpen && z > gate + 0.06) return 0;

        // The wall leans away from you, because you look down.
        float3 up = r.wallUp.xyz, out = float3(0, -up.z, up.y);
        float far = dot(r.wall.xyz - r.eye.xyz, out) / min(-1e-4, dot(way, out));
        // Behind the screens the desk goes on, almost up to the wall.
        float down = dot(way, up), table = down < -1e-4 ? dot(r.wall.xyz - r.eye.xyz, up) / down : 1e6;
        if (table < z && dot(r.eye.xyz + way * table - r.wall.xyz, out) > 0.31) z = table;
        if (z < 4.5) {
            // Something on the desk. From where the photographs were taken, it was there in the picture:
            float3 q = r.eye.xyz + way * z - r.home.xyz;
            float2 at = (q.xy / -q.z - low) / size;
            at.y = 1 - at.y;
            float3 c = 0;
            for (int i = 0; i < 4; i++) c += front[i].sample(fine, at).rgb * r.lights[i].rgb;
            return float4(c, 1);
        }
        float3 spot = r.eye.xyz + way * far, q = spot - r.home.xyz;
        float2 at = (q.xy / -q.z - low) / size;
        at.y = 1 - at.y;
        float3 c = 0;
        for (int i = 0; i < 4; i++) c += back[i].sample(fine, at).rgb * r.lights[i].rgb;
        float glass = window.sample(fine, at).r;
        if (glass > 0.01) {
            float2 pane = float2(spot.x, dot(spot - r.wall.xyz, up));
            float3 wet = drops(pane, r.up.w);
            float2 look = (way.xy / -way.z - wet.xy * 0.055 - low) / size;
            look.y = 1 - look.y;
            float3 night = city.sample(fine, look, level(mix(2.1, 0.6, wet.z))).rgb;
            // Clear nights are darker, and what shines in them is brighter.
            night = night * (0.35 + 1.5 * dot(night, float3(0.4)));
            night *= 1 - 0.3 * wet.z * smoothstep(-0.4, 0.8, wet.y);
            // Rain that is still falling.
            float2 fall = float2(way.x / -way.z * 90, way.y / -way.z * 2.4 + r.up.w * 5.5);
            night += float3(0.30, 0.34, 0.5) * 0.05 * smoothstep(0.86, 1.0, noise(fall)) + float3(0.3, 0.3, 0.45) * 0.035 * smoothstep(0.88, 1.0, noise(fall * float2(2.1, 1.4) + 31));
            c += night * glass * 0.8;
        }
        return float4(c, 1);
    }

    /// Puts the photographs onto the shapes on the desk, and the wall and the city behind them.
    kernel void room(texture2d<float> scene [[texture(0)]], depth2d<float> depths [[texture(1)]], array<texture2d<float>, 4> front [[texture(2)]],
                     array<texture2d<float>, 4> back [[texture(6)]], texture2d<float> window [[texture(10)]], texture2d<float> city [[texture(11)]],
                     texture2d<float, access::write> out [[texture(12)]], constant Frame &f [[buffer(0)]], constant Room &r [[buffer(2)]],
                     uint2 p [[thread_position_in_grid]]) {
        float2 size = float2(out.get_width(), out.get_height());
        // Edges are smooth because five rays share them.
        const float2 steps[5] = { float2(0, 0), float2(1, 0), float2(-1, 0), float2(0, 1), float2(0, -1) };
        float middle = deep(f, depths.read(p)) / r.eye.w;
        float4 sum = 0;
        float weight = 0;
        for (int i = 0; i < 5; i++) {
            float2 at = clamp(float2(p) + steps[i], 0.0, size - 1);
            float z = i == 0 ? middle : deep(f, depths.read(uint2(at))) / r.eye.w;
            // Inside a shape one is enough.
            if (i > 0 && abs(z - middle) < 0.03 * middle && middle < 4.5) continue;
            float2 uv = (at + 0.5) / size;
            float3 way = r.forward.xyz + r.right.xyz * (uv.x * 2 - 1) * f.right.w + r.up.xyz * (1 - uv.y * 2) * f.up.w;
            float share = i == 0 ? 2 : 1;
            sum += flat_(r, way, z, front, back, window, city) * share;
            weight += share;
        }
        sum /= weight;
        out.write(float4(mix(scene.read(p).rgb, sum.rgb / max(sum.a, 1e-3), sum.a), sum.a), p);
    }

    /// The water as if nothing stood in it: what it mirrors, and the light that falls on it.
    kernel void water(texture2d<float> scene [[texture(0)]], depth2d<float> depths [[texture(1)]], texture2d<float, access::write> out [[texture(2)]],
                      constant Frame &f [[buffer(0)]], constant Lamp *lamps [[buffer(1)]], uint2 p [[thread_position_in_grid]]) {
        float2 uv = (float2(p) + 0.5) / float2(out.get_width(), out.get_height());
        float3 way = ray(f, uv);
        if (way.y > -0.004) { out.write(float4(sky(f, normalize(way)), 1), p); return; }
        float t = (f.zenith.w - f.eye.y) / way.y;
        float3 d = normalize(way), spot = f.eye.xyz + way * t;
        float far = t * length(way);
        float veil = haze(f, far);
        if (veil > 0.985) { out.write(float4(sky(f, d), 1), p); return; }

        float2 lean = slope(f, spot.xz, far);
        float3 bounce = reflect(d, normalize(float3(-lean.x, 1, -lean.y)));
        bounce.y = abs(bounce.y);
        // Follow the mirrored ray through what is in the picture.
        float3 seen = sky(f, bounce) * 0.8;
        float chance = hash(float2(p)), before = 0;
        for (int i = 1; i <= 36; i++) {
            float along = 17 * pow((i - chance) / 36, 1.5);
            float3 q = spot + bounce * along - f.eye.xyz;
            float z = dot(q, f.forward.xyz);
            float2 at = float2(dot(q, f.right.xyz) / (z * f.right.w), -dot(q, f.up.xyz) / (z * f.up.w)) * 0.5 + 0.5;
            if (z < 0.5 || any(at < 0) || any(at > 1)) break;
            float gap = z - deep(f, depths.sample(exact, at));
            if (gap > 0.02 && gap < 0.35 + (along - before) * 1.3) {
                // Halfway back, a few times over.
                float low = before, high = along;
                for (int k = 0; k < 4; k++) {
                    float half_ = (low + high) / 2;
                    q = spot + bounce * half_ - f.eye.xyz;
                    z = dot(q, f.forward.xyz);
                    at = float2(dot(q, f.right.xyz) / (z * f.right.w), -dot(q, f.up.xyz) / (z * f.up.w)) * 0.5 + 0.5;
                    if (z - deep(f, depths.sample(exact, at)) > 0.02) high = half_; else low = half_;
                }
                float2 edge = smoothstep(0.0, 0.06, at) * smoothstep(0.0, 0.06, 1 - at);
                seen = mix(seen, scene.sample(smooth, at).rgb, edge.x * edge.y * (1 - along / 19));
                break;
            }
            before = along;
        }
        float mirror = mix(0.42, 1.0, pow(1 - max(0.0, -d.y), 3.0));
        float3 c = f.zenith.xyz * 0.9 + f.middle.xyz * 0.12 + seen * mirror;

        // Light from the houses: a pool below them, and a broken streak towards you.
        float2 ahead = normalize(way.xz), aside = float2(-ahead.y, ahead.x);
        for (int i = 0; i < int(f.depth.w); i++) {
            float2 off = spot.xz - lamps[i].place.xy;
            float x = dot(off, aside) + lean.x * 14, y = dot(off, ahead);
            float pool = exp(-dot(off, off) / lamps[i].place.z);
            float streak = exp(-x * x * 1.9) * smoothstep(1.2, -0.6, y) * exp(min(0.0, y + 1) * 0.24);
            float dashes = smoothstep(0.5, 0.82, noise(float2(x * 1.6 + i * 3, y * 7 + f.eye.w * 0.5)));
            c += lamps[i].color.rgb * lamps[i].place.w * (pool * 0.09 + streak * (0.035 + 0.3 * dashes * f.horizon.w));
        }
        // Mist lies on it, thicker in some places.
        float mist = 0.1 * hills(spot.xz * 0.16 + float2(f.eye.w * 0.05, 0));
        c = mix(c, f.horizon.xyz * 0.5, mist);
        out.write(float4(mix(c, sky(f, d), veil), 1), p);
    }

    /// What is bright enough to glow. Far away the haze swallows it.
    kernel void bright(texture2d<float> scene [[texture(0)]], depth2d<float> depths [[texture(1)]], texture2d<float, access::write> light [[texture(2)]],
                       constant Frame &f [[buffer(0)]], constant Room &r [[buffer(2)]], uint2 p [[thread_position_in_grid]]) {
        float2 uv = (float2(p) + 0.5) / float2(light.get_width(), light.get_height());
        float4 seen = scene.sample(smooth, uv);
        float3 c = min(seen.rgb, 1.5);
        float far = deep(f, depths.sample(exact, uv));
        if (r.right.w > 0) {
            // In a room only lamps glow. A lit table does not.
            if (seen.a > 0.5) { light.write(float4(c * smoothstep(0.42, 0.95, max(c.r, max(c.g, c.b))) * 0.8, 1), p); return; }
            c *= (1 - r.forward.w) * r.home.w;
        }
        c *= smoothstep(0.16, 0.6, max(c.r, max(c.g, c.b))) * (far > 300 ? 0 : 1 - 0.75 * haze(f, far));
        light.write(float4(c, 1), p);
    }

    kernel void combine(texture2d<float> scene [[texture(0)]], depth2d<float> depths [[texture(1)]], texture2d<float> water [[texture(2)]],
                        texture2d<float> tight [[texture(3)]], texture2d<float> wide [[texture(4)]], texture2d<float, access::write> out [[texture(5)]],
                        constant Frame &f [[buffer(0)]], constant Room &r [[buffer(2)]], uint2 p [[thread_position_in_grid]]) {
        float2 size = float2(out.get_width(), out.get_height());
        float4 here = scene.read(p);
        bool isInside = r.right.w > 0;
        float2 uv = (float2(p) + 0.5) / size;
        float3 way = ray(f, uv), d = normalize(way);
        float long_ = length(way), z = deep(f, depths.read(p)), far = z * long_;
        float t = way.y < -0.004 ? (f.zenith.w - f.eye.y) / way.y : 1e6;
        float3 c;
        if (t < z) {
            c = water.sample(smooth, uv).rgb;
            // Fine lines, as on a chart.
            float3 spot = f.eye.xyz + way * t;
            float pixel = t * f.up.w * 2 / size.y;
            float2 off = abs(fract(spot.xz / 2.75 + 0.5) - 0.5) * 2.75, thin = max(float2(0.016), pixel * float2(0.8, 0.8 / -d.y));
            float2 line = (1 - smoothstep(thin * 0.6, thin * 1.7, off)) * min(1.0, 0.016 / thin * 1.6);
            c += f.horizon.xyz * max(line.x, line.y) * 0.34 * f.depth.z * (1 - haze(f, t * long_));
        } else if (far > 300) {
            c = sky(f, d);
            float2 cell = float2(atan2(d.x, -d.z) * 90, d.y * 90), in = fract(cell) - 0.5;
            float luck = hash(floor(cell));
            float2 off = in - (float2(hash(floor(cell) + 3), hash(floor(cell) + 8)) - 0.5) * 0.7;
            c += float3(0.7, 0.85, 1) * step(0.93, luck) * smoothstep(0.09, 0.0, length(off)) * smoothstep(0.08, 0.35, d.y) * (luck - 0.9) * 6;
        } else {
            c = here.rgb;
            float3 spot = f.eye.xyz + way * z;
            float mist = 0.55 * exp(-max(0.0, spot.y - f.zenith.w) * 1.1) * (0.5 + 0.7 * hills(spot.xz * 0.3 + float2(f.eye.w * 0.05, 0)));
            c = mix(c, f.horizon.xyz * 0.4, mist);
            // Lamps shine through it for longer than walls do.
            c = mix(c, sky(f, d), haze(f, far) * (1 - 0.6 * smoothstep(0.08, 0.4, max(c.r, max(c.g, c.b)))));
        }
        if (isInside) {
            // Out there is a screen on a desk now, with rows of dots, dark corners and a little of the lamp in its glass.
            float3 way = r.forward.xyz + r.right.xyz * (uv.x * 2 - 1) * f.right.w + r.up.xyz * (1 - uv.y * 2) * f.up.w;
            float2 hit = (r.eye.xy - way.xy * r.eye.z / way.z) / r.screen.xy;
            float close = smoothstep(0.25, 1.1, r.eye.z);
            float3 shown = c * (1 - close * (0.10 + 0.10 * sin(hit.y * 560)));
            shown *= 1 - close * 0.4 * smoothstep(0.55, 1.45, length(hit * float2(0.9, 1)));
            if (r.forward.w > 0.004) {
                // Nothing on this channel yet.
                float beat = fmod(floor(r.up.w * 24), 97.0);
                float2 dot_ = floor(hit * float2(230, 190));
                float grain = fract(sin(dot(dot_ + beat * float2(3.1, 5.7), float2(12.9898, 78.233))) * 43758.5453);
                float band = 0.6 + 0.4 * smoothstep(0.0, 0.5, abs(fract(hit.y * 0.5 + r.up.w * 0.37) - 0.5) * 2);
                shown = mix(shown, (f.horizon.xyz * 0.5 + float3(0.07, 0.09, 0.1)) * (0.15 + 1.9 * grain * grain * grain) * band, r.forward.w);
            }
            shown = shown * r.home.w + float3(0.0035, 0.005, 0.008);
            shown += r.lights[0].rgb * float3(1, 0.62, 0.3) * 0.028 * exp(-dot(hit - float2(-0.92, 0.9), hit - float2(-0.92, 0.9)) * 5) * close;
            c = mix(shown, here.rgb, here.a);
        }
        c += tight.sample(smooth, uv).rgb * 0.75 + wide.sample(smooth, uv).rgb * 0.95;
        float2 q = uv - 0.5;
        float edge = dot(q, q);
        c *= 1.0 - edge * 0.85;
        c += float3(0.5, 0.03, 0.02) * f.forward.w * smoothstep(0.12, 0.5, edge);
        float period = size.y > 1300 ? 6.0 : 3.0;
        if (!isInside) c *= 0.982 + 0.018 * sin(float(p.y) * 6.28318 / period);
        // Dark skies show steps without a little grain.
        c += (hash(float2(p) + 0.5) - 0.5) * 0.007 * sqrt(max(c, 0.0004));
        out.write(float4(max(c, 0), 1), p);
    }
    """
}
