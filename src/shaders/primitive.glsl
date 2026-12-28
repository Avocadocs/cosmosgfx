// primitive.glsl: instanced-quad renderer for shapes, shadows, images and Slug text.
//
// Per-instance attributes (80 bytes) map 1:1 to Primitive in primitive.v:
//
//   p0 = bounds  (x, y, w, h)
//   p1 = uv      (u0, v0, u1, v1) | shadow RGBA | glyph em bounds
//   p2 = params  (kind, radius, ., .)
//   p3 = data    (., ., ., .)
//   p4 = state   (clip_id, blur, ., transform_id)
//
// Slot meaning per kind (unchanged from the previous layout):
//
//   rect/circle  params.zw = (colour alpha, paint id or -1 = packed solid)
//                data.yzw  = packed solid RGB
//   image        params.zw = tile centre offset from full-image centre
//                data      = (full w, atlas layer, kind, full h)
//   shadow       uv        = shadow RGBA
//                data.xy   = silhouette half extents
//                state.y   = blur radius
//   text         params.yzw = (band scale x, band scale y, alpha)
//                data       = (band offset x, band offset y, glyph loc bits, band max bits)
//                state.yz   = (fill paint id, stroke paint id)

// ===========================================================================
// Shared constants
// ===========================================================================
@block common
// Output blending. 1 = premultiplied alpha (blend: ONE, ONE_MINUS_SRC_ALPHA),
// 0 = straight alpha (blend: SRC_ALPHA, ONE_MINUS_SRC_ALPHA).
#define OUTPUT_PREMULTIPLIED 1

// Primitive kinds. Must match the order of PrimitiveKind in primitive.v.
const int KIND_RECT          = 0;
const int KIND_CIRCLE        = 1;
const int KIND_IMAGE         = 2;
const int KIND_SHADOW_RECT   = 3;
const int KIND_SHADOW_CIRCLE = 4;
const int KIND_SHADOW_IMAGE  = 5;
const int KIND_TEXT          = 6;
@end

// Slug text coverage lives in its own file.
@include slug.glsl

// ===========================================================================
// Vertex shader
// ===========================================================================
@vs vs
@include_block common

in vec2 pos; // static quad vertices, 0..1 (per vertex)
in vec4 p0;
in vec4 p1;
in vec4 p2;
in vec4 p3;
in vec4 p4;

uniform vs_params {
    mat4 proj;
};

// 2D affine transforms in a 2xN RGBA32F texture:
//   texel (0,id) = (m00, m01, m10, m11)
//   texel (1,id) = (tx, ty, pivot_x, pivot_y)
@image_sample_type xform_tex unfilterable_float
uniform texture2D xform_tex;
@sampler_type xform_smp nonfiltering
uniform sampler xform_smp;

out vec2 uv;      // 0..1 across the quad
out vec2 v_em;    // text only: em-space position
out vec2 v_dest;  // destination pixel position after transform

flat out vec2 f_size;   // bounds.zw
flat out vec4 f_uv;     // p1
flat out vec4 f_params; // p2
flat out vec4 f_data;   // p3
flat out vec4 f_state;  // p4

vec2 apply_transform(vec2 p, float transform_id) {
    if (transform_id < 0.) {
        return p;
    }
    int id = int(transform_id);
    vec4 m = texelFetch(sampler2D(xform_tex, xform_smp), ivec2(0, id), 0);
    vec4 t = texelFetch(sampler2D(xform_tex, xform_smp), ivec2(1, id), 0);
    vec2 q = p - t.zw;
    return vec2(m.x * q.x + m.y * q.y, m.z * q.x + m.w * q.y) + t.zw + t.xy;
}

void main() {
    uv = pos;
    f_size = p0.zw;
    f_uv = p1;
    f_params = p2;
    f_data = p3;
    f_state = p4;

    // Destination pixel position before the per-primitive transform.
    vec2 dest = p0.xy + pos * p0.zw;
    v_em = vec2(0.);

    if (int(p2.x + .5) == KIND_TEXT) {
        // Text maps the glyph's em-space bounds straight onto its quad.
        // Dilate by half a pixel (in local space) so edge pixels stay covered.
        vec2 n = pos * 2. - 1.;
        vec2 em_per_px = vec2(
            (p1.z - p1.x) / max(p0.z, 1e-6),
            (p1.w - p1.y) / max(p0.w, 1e-6)
        );
        dest += n * .5;
        v_em = vec2(mix(p1.x, p1.z, pos.x), mix(p1.w, p1.y, pos.y))
             + vec2(n.x * em_per_px.x, -n.y * em_per_px.y) * .5;
    }

    dest = apply_transform(dest, p4.w);
    v_dest = dest;
    gl_Position = proj * vec4(dest, 0., 1.);
}
@end

// ===========================================================================
// Fragment shader
// ===========================================================================
@fs fs
@include_block common

in vec2 uv;
in vec2 v_em;
in vec2 v_dest;
flat in vec2 f_size;
flat in vec4 f_uv;
flat in vec4 f_params;
flat in vec4 f_data;
flat in vec4 f_state;

@image_sample_type atlas_tex float
uniform texture2DArray atlas_tex;
@image_sample_type grad_tex float
uniform texture2D grad_tex;
@sampler_type smp filtering
uniform sampler smp;

// Slug glyph caches (texelFetch only, hence nonfiltering samplers).
@image_sample_type curve_tex unfilterable_float
uniform texture2D curve_tex;
@image_sample_type band_tex uint
uniform utexture2D band_tex;
@sampler_type curve_smp nonfiltering
uniform sampler curve_smp;
@sampler_type band_smp nonfiltering
uniform sampler band_smp;

// Paint table. v.a >= 0 is a solid colour; negative values are paint modes
// (see PAINT_*). paints2 holds the image UV rect for image paints.
struct PaintData  { vec4 v; };
struct PaintData2 { vec4 v; };
layout(binding=0) readonly buffer paintss  { PaintData  paints[];  };
layout(binding=2) readonly buffer paint2ss { PaintData2 paints2[]; };

// Clip node: rect = (centre x, centre y, half w, half h),
//            params = (corner radius, parent id, type, unused).
struct Clip {
    vec4 rect;
    vec4 params;
};
layout(binding=1) readonly buffer clipss { Clip clips[]; };

out vec4 frag_color;

// Clip types
const float CLIP_CIRCLE = 1.;
const float CLIP_EMPTY  = 2.;
const int   MAX_CLIP_DEPTH = 32;

// Paint modes, encoded as -mode in PaintData.v.a
const int PAINT_LINEAR = 1;
const int PAINT_RADIAL = 2;
const int PAINT_CONIC  = 3;
const int PAINT_IMAGE  = 4;
const float GRADIENT_ROWS = 256.;

// Must match atlas_page_size and atlas_padding in packing.v.
const float ATLAS_PAGE_SIZE = 2048.;
const float ATLAS_PADDING   = 16.;
const float ATLAS_PAD_UV    = ATLAS_PADDING / ATLAS_PAGE_SIZE;

const float PI = 3.14159265359;

// ---------------------------------------------------------------------------
// Output
// ---------------------------------------------------------------------------

// Every code path goes through here so blending is consistent.
// `rgb` is straight (non-premultiplied) colour, `a` the final alpha.
vec4 finish(vec3 rgb, float a) {
#if OUTPUT_PREMULTIPLIED
    return vec4(rgb * a, a);
#else
    return vec4(rgb, a);
#endif
}

// ---------------------------------------------------------------------------
// Geometry
// ---------------------------------------------------------------------------

float sdf_rounded_box(vec2 p, vec2 half_size, float r) {
    r = min(r, min(half_size.x, half_size.y));
    vec2 q = abs(p) - half_size + r;
    return length(max(q, 0.)) + min(max(q.x, q.y), 0.) - r;
}

// Coverage of the clip chain at a destination pixel (1 when there is no clip).
float clip_coverage(vec2 dest, float clip_id) {
    float cov = 1.;
    float id = clip_id;

    for (int i = 0; i < MAX_CLIP_DEPTH && id >= 0.; i++) {
        Clip c = clips[int(id)];
        float type = c.params.z;
        float d;

        if (type == CLIP_EMPTY) {
            return 0.;
        } else if (type == CLIP_CIRCLE) {
            d = length(dest - c.rect.xy) - min(c.rect.z, c.rect.w);
        } else {
            d = sdf_rounded_box(dest - c.rect.xy, c.rect.zw, c.params.x);
        }

        // 1 inside, 0 beyond one pixel outside (edges kept in increasing order).
        cov *= 1. - smoothstep(0., 1., d);
        if (cov <= .001) {
            return 0.;
        }
        id = c.params.y;
    }
    return cov;
}

// ---------------------------------------------------------------------------
// Paint
// ---------------------------------------------------------------------------

vec4 resolve_paint(int paint_id, vec2 local_uv) {
    vec4 d = paints[paint_id].v;
    if (d.a >= 0.) {
        return d; // solid
    }

    int mode = int(-d.a + .5);

    if (mode == PAINT_IMAGE) {
        // d = (atlas layer, image kind, opacity, -4), paints2 = (u0, v0, u1, v1)
        vec4 r = paints2[paint_id].v;
        vec2 uvp = vec2(mix(r.x, r.z, local_uv.x), mix(r.y, r.w, local_uv.y));
        vec4 c = texture(sampler2DArray(atlas_tex, smp), vec3(uvp, d.x));
        c.a *= d.z;
        return c;
    }

    float t;
    float a = d.y;
    if (mode == PAINT_LINEAR) {
        vec2 dir = vec2(sin(a), -cos(a)); // (0,-1) at 0deg, (1,0) at 90deg, y points down
        vec2 p = (local_uv - vec2(.5)) * f_size;
        float span = abs(f_size.x * dir.x) + abs(f_size.y * dir.y);
        t = 0.5 + dot(p, dir) / max(span, 1e-6);
    } else if (mode == PAINT_RADIAL) {
        t = length(local_uv - vec2(.5)) * 2.;
    } else { // PAINT_CONIC
        vec2 o = local_uv - vec2(.5);
        t = fract(atan(o.x, -o.y) / (2. * PI) - a / (2. * PI));
    }
    // d.r is the gradient's row in the gradient texture.
    return texture(sampler2D(grad_tex, smp), vec2(clamp(t, 0., 1.), (d.r + .5) / GRADIENT_ROWS));
}

// ---------------------------------------------------------------------------
// Images
// ---------------------------------------------------------------------------

vec4 sample_atlas(vec2 coord) {
    return texture(sampler2DArray(atlas_tex, smp), vec3(coord, f_data.y));
}

// Nine-tap binomial blur. Taps are clamped to the tile's padded atlas region,
// so neighbouring pixels are real at tile seams but nothing bleeds in from a
// different packed image.
vec4 sample_image_blur(vec2 coord, float blur) {
    if (blur <= 0.) {
        return sample_atlas(coord);
    }

    vec2 span = f_uv.zw - f_uv.xy;
    vec2 tap = vec2(span.x / f_size.x, span.y / f_size.y) * blur;
    vec2 lo = f_uv.xy - ATLAS_PAD_UV;
    vec2 hi = f_uv.zw + ATLAS_PAD_UV;

    vec4 sum = sample_atlas(coord) * 4.;

    sum += sample_atlas(clamp(coord + vec2(tap.x, 0.), lo, hi)) * 2.;
    sum += sample_atlas(clamp(coord - vec2(tap.x, 0.), lo, hi)) * 2.;
    sum += sample_atlas(clamp(coord + vec2(0., tap.y), lo, hi)) * 2.;
    sum += sample_atlas(clamp(coord - vec2(0., tap.y), lo, hi)) * 2.;

    sum += sample_atlas(clamp(coord + tap, lo, hi));
    sum += sample_atlas(clamp(coord + vec2(-tap.x, tap.y), lo, hi));
    sum += sample_atlas(clamp(coord + vec2(tap.x, -tap.y), lo, hi));
    sum += sample_atlas(clamp(coord - tap, lo, hi));

    return sum / 16.;
}

@include_block slug

// ---------------------------------------------------------------------------
// Per-kind shading
// ---------------------------------------------------------------------------

void shade_text(vec2 em_dx, vec2 em_dy) {
    float clip = clip_coverage(v_dest, f_state.x);
    if (clip <= .001) {
        discard;
    }

    uvec2 bits = floatBitsToUint(f_data.zw);
    ivec4 glyph = ivec4(
        int(bits.x & 0xFFFFu), int(bits.x >> 16u),
        int(bits.y & 0xFFFFu), int(bits.y >> 16u)
    );
    vec4 band_transform = vec4(f_params.yz, f_data.xy); // (scale x, scale y, offset x, offset y)
    float text_alpha = f_params.w;
    int fill_paint = int(f_state.y);

    vec2 ems_per_pixel = vec2(length(vec2(em_dx.x, em_dy.x)), length(vec2(em_dx.y, em_dy.y)));
    float cov = slug_coverage(v_em, ems_per_pixel, band_transform, glyph);
    if (cov <= .001) {
        discard;
    }

    // Brightness comes from the fill: dark-on-light thickens, light-on-dark thins.
    vec2 fw = abs(em_dx) + abs(em_dy);
    float ppem = min(1. / max(fw.x, 1e-6), 1. / max(fw.y, 1e-6));
    vec4 fill = resolve_paint(fill_paint, uv);
    float brightness = clamp(dot(fill.rgb, vec3(0.2126, 0.7152, 0.0722)), 0., 1.);
    cov = stem_darken(cov, brightness, ppem);

    float a = cov * text_alpha * clip;
    if (a <= .001) {
        discard;
    }
    frag_color = finish(fill.rgb, fill.a * a);
}

void shade_shadow(int kind) {
    float clip = clip_coverage(v_dest, f_state.x);
    if (clip <= .001) {
        discard;
    }

    vec2 half_extents = f_data.xy;
    vec2 p = (uv - .5) * f_size;
    float d = (kind == KIND_SHADOW_CIRCLE)
        ? length(p) - min(half_extents.x, half_extents.y)
        : sdf_rounded_box(p, half_extents, f_params.y);

    float sigma = max(f_state.y * .5, .5);
    float a = (1. - smoothstep(-sigma, sigma, d)) * f_uv.w * clip;
    if (a <= .001) {
        discard;
    }
    frag_color = finish(f_uv.rgb, a);
}

void shade_shape(int kind) {
    bool is_image = (kind == KIND_IMAGE);
    float radius = f_params.y;
    float blur = f_state.y;

    // Images: params.zw = tile offset from the full image centre,
    // data.xw = full destination size, so every tile evaluates the SDF of the
    // whole image. Shapes use their own quad.
    vec2 p;
    vec2 half_extents;
    if (is_image) {
        p = (uv - .5) * f_size + f_params.zw;
        half_extents = vec2(f_data.x, f_data.w) * .5;
    } else {
        p = (uv - .5) * f_size;
        half_extents = f_size * .5;
    }

    float d = (kind == KIND_CIRCLE)
        ? length(p) - min(half_extents.x, half_extents.y)
        : sdf_rounded_box(p, half_extents, radius);

    // Screen-space AA width; stays correct under rotation/scale.
    // Taken before any discard so the derivative is well defined.
    float aa = clamp(fwidth(d), 1., 1.5);

    float alpha;
    if (blur > 0. && !is_image) {
        // Shape blur: soften the edge with the shadow falloff curve.
        float sigma = max(blur * .5, .5);
        alpha = 1. - smoothstep(-sigma, sigma, d);
    } else {
        alpha = 1. - smoothstep(-.5 * aa, .5 * aa, d);
    }

    alpha *= clip_coverage(v_dest, f_state.x);
    if (alpha <= .001) {
        discard;
    }

    vec4 color;
    if (is_image) {
        color = sample_image_blur(mix(f_uv.xy, f_uv.zw, uv), blur);
    } else if (f_params.w >= 0.) {
        color = resolve_paint(int(f_params.w), uv);
    } else {
        // Packed solid colour: no paint-buffer fetch in the common case.
        color = vec4(f_data.yzw, f_params.z);
    }

    frag_color = finish(color.rgb, color.a * alpha);
}

void main() {
    // Take screen-space derivatives first, while every fragment of the quad is
    // still alive. Derivatives after a non-uniform discard are undefined.
    vec2 em_dx = dFdx(v_em);
    vec2 em_dy = dFdy(v_em);

    int kind = int(f_params.x + .5);

    if (kind == KIND_TEXT) {
        shade_text(em_dx, em_dy);
    } else if (kind == KIND_SHADOW_RECT || kind == KIND_SHADOW_CIRCLE || kind == KIND_SHADOW_IMAGE) {
        shade_shadow(kind);
    } else {
        shade_shape(kind);
    }
}
@end

@program primitive vs fs
