// slug.glsl: the Slug vector-text coverage algorithm.
//
// Used by primitive.glsl in two steps:
//
//     1. the file is included once, at the top level, outside any stage
//     2. the block named "slug" is included inside the fragment stage, after
//        the declarations listed below
//
// The including fragment shader must declare these four names BEFORE the
// block is included, because the functions here fetch from them directly:
//
//     texture2D  curve_tex   (RGBA32F, unfilterable_float)   quadratic curves
//     utexture2D band_tex    (RGBA32UI)                       band lists
//     sampler    curve_smp   (nonfiltering)
//     sampler    band_smp    (nonfiltering)
//
// Entry points:
//
//     float slug_coverage(vec2 render_coord, vec2 ems_per_pixel,
//                         vec4 band_transform, ivec4 glyph_data)
//     float stem_darken(float coverage, float brightness, float ppem)
//
// ems_per_pixel is passed in rather than computed here, so the caller can take
// its screen-space derivatives before any fragment has been discarded.

@block slug
// Slug band texture rows are 1 << LOG_BAND_TEXTURE_WIDTH texels wide.
const int LOG_BAND_TEXTURE_WIDTH = 12;

vec4 curve_load(ivec2 c) {
    return texelFetch(sampler2D(curve_tex, curve_smp), c, 0);
}

uvec4 band_load(ivec2 c) {
    return texelFetch(usampler2D(band_tex, band_smp), c, 0);
}

// Which of the curve's roots can affect this sample.
uint calc_root_code(float y1, float y2, float y3) {
    uint i1 = floatBitsToUint(y1) >> 31u;
    uint i2 = floatBitsToUint(y2) >> 30u;
    uint i3 = floatBitsToUint(y3) >> 29u;
    uint shift = (i2 & 2u) | (i1 & ~2u);
    shift = (i3 & 4u) | (shift & ~4u);
    return (0x2E74u >> shift) & 0x0101u;
}

vec2 solve_horiz_poly(vec2 a, vec2 b, vec2 p1) {
    float ra = 1. / a.y;
    float rb = .5 / b.y;
    float d = sqrt(max(b.y * b.y - a.y * p1.y, 0.));
    float t1 = (b.y - d) * ra;
    float t2 = (b.y + d) * ra;
    if (a.y == 0.) {
        t1 = p1.y * rb;
        t2 = t1;
    }
    return vec2((a.x * t1 - b.x * 2.) * t1 + p1.x,
                (a.x * t2 - b.x * 2.) * t2 + p1.x);
}

vec2 solve_vert_poly(vec2 a, vec2 b, vec2 p1) {
    float ra = 1. / a.x;
    float rb = .5 / b.x;
    float d = sqrt(max(b.x * b.x - a.x * p1.x, 0.));
    float t1 = (b.x - d) * ra;
    float t2 = (b.x + d) * ra;
    if (a.x == 0.) {
        t1 = p1.x * rb;
        t2 = t1;
    }
    return vec2((a.y * t1 - b.y * 2.) * t1 + p1.y,
                (a.y * t2 - b.y * 2.) * t2 + p1.y);
}

// Band lists may straddle a texture row, so every address is wrapped.
ivec2 calc_band_loc(ivec2 glyph_loc, uint offset) {
    ivec2 loc = ivec2(glyph_loc.x + int(offset), glyph_loc.y);
    loc.y += loc.x >> LOG_BAND_TEXTURE_WIDTH;
    loc.x &= (1 << LOG_BAND_TEXTURE_WIDTH) - 1;
    return loc;
}

float calc_coverage(float xcov, float ycov, float xwgt, float ywgt) {
    float coverage = max(
        abs(xcov * xwgt + ycov * ywgt) / max(xwgt + ywgt, 1. / 65536.),
        min(abs(xcov), abs(ycov))
    );
    return clamp(coverage, 0., 1.);
}

// Per-sample Slug coverage. ems_per_pixel comes from the caller so the
// derivatives are taken before any fragment has been discarded.
float slug_coverage(vec2 render_coord, vec2 ems_per_pixel, vec4 band_transform, ivec4 glyph_data) {
    vec2 pixels_per_em = 1. / ems_per_pixel;

    ivec2 band_max = glyph_data.zw;
    ivec2 band_index = clamp(
        ivec2(render_coord * band_transform.xy + band_transform.zw),
        ivec2(0), band_max
    );
    ivec2 glyph_loc = glyph_data.xy;

    // ---- Horizontal bands ----
    float xcov = 0.;
    float xwgt = 0.;

    uvec2 hband = band_load(ivec2(glyph_loc.x + band_index.y, glyph_loc.y)).xy;

    for (int i = 0; i < int(hband.x); ++i) {
        ivec2 curve_loc = ivec2(band_load(calc_band_loc(glyph_loc, hband.y + uint(i))).xy);

        vec4 q12 = curve_load(curve_loc);
        vec2 q3 = curve_load(ivec2(curve_loc.x + 1, curve_loc.y)).xy;

        vec4 p12 = q12 - vec4(render_coord, render_coord);
        vec2 p3 = q3 - render_coord;

        if (max(max(p12.x, p12.z), p3.x) * pixels_per_em.x < -.5) break;

        uint code = calc_root_code(p12.y, p12.w, p3.y);
        if (code != 0u) {
            vec2 a = q12.xy - q12.zw * 2. + q3;
            vec2 b = q12.xy - q12.zw;
            vec2 r = solve_horiz_poly(a, b, p12.xy) * pixels_per_em.x;

            if ((code & 1u) != 0u) {
                xcov += clamp(r.x + .5, 0., 1.);
                xwgt = max(xwgt, clamp(1. - abs(r.x) * 2., 0., 1.));
            }
            if (code > 1u) {
                xcov -= clamp(r.y + .5, 0., 1.);
                xwgt = max(xwgt, clamp(1. - abs(r.y) * 2., 0., 1.));
            }
        }
    }

    // ---- Vertical bands ----
    float ycov = 0.;
    float ywgt = 0.;

    uvec2 vband = band_load(ivec2(glyph_loc.x + band_max.y + 1 + band_index.x, glyph_loc.y)).xy;

    for (int i = 0; i < int(vband.x); ++i) {
        ivec2 curve_loc = ivec2(band_load(calc_band_loc(glyph_loc, vband.y + uint(i))).xy);

        vec4 q12 = curve_load(curve_loc);
        vec2 q3 = curve_load(ivec2(curve_loc.x + 1, curve_loc.y)).xy;

        vec4 p12 = q12 - vec4(render_coord, render_coord);
        vec2 p3 = q3 - render_coord;

        if (max(max(p12.y, p12.w), p3.y) * pixels_per_em.y < -.5) break;

        uint code = calc_root_code(p12.x, p12.z, p3.x);
        if (code != 0u) {
            vec2 a = q12.xy - q12.zw * 2. + q3;
            vec2 b = q12.xy - q12.zw;
            vec2 r = solve_vert_poly(a, b, p12.xy) * pixels_per_em.y;

            if ((code & 1u) != 0u) {
                ycov -= clamp(r.x + .5, 0., 1.);
                ywgt = max(ywgt, clamp(1. - abs(r.x) * 2., 0., 1.));
            }
            if (code > 1u) {
                ycov += clamp(r.y + .5, 0., 1.);
                ywgt = max(ywgt, clamp(1. - abs(r.y) * 2., 0., 1.));
            }
        }
    }

    return calc_coverage(xcov, ycov, xwgt, ywgt);
}

// HarfBuzz-GPU style stem darkening: raises the coverage exponent at small
// sizes to compensate for AA thinning stems.
float stem_darken(float coverage, float brightness, float ppem) {
    return pow(coverage, mix(pow(2., brightness - .5), 1., smoothstep(8., 48., ppem)));
}
@end
