module cosmosgfx

import v.checker.tests.modules.private_struct_field_read_err.fieldvis { Circle }

// shape.v: rectangles and circles.
//
// This file only decides WHAT to draw (shadow, border, fill, in painter's
// order). How a primitive is packed lives in primitive.v, how a fill becomes a
// packed colour or a paint record lives in paint.v, and how it reaches the GPU
// lives in renderer.v.
//
// Every shape comes in two forms:
//
//   draw_rect(x, y, w, h, radius, color)             plain colour, no allocation
//   draw_rect_ex(x, y, w, h, fill Paint, params)     Color, Gradient or ImageFill
//
// Passing a Color to a Paint parameter needs no cast. Hot loops that only need
// flat colours should use the plain form: it never builds a Paint value.

// DrawShapeParams carries optional effects. The plain draw_rect/draw_circle
// calls behave exactly like an empty params struct.
@[params]
pub struct RectParams {
pub:
	radius       f32
	blur         f32
	shadow       Shadow
	border_width f32
	border_color Color
}

@[params]
pub struct CircleParams {
pub:
	blur         f32
	shadow       Shadow
	border_width f32
	border_color Color
}

// ---------------------------------------------------------------------------
// Rectangles
// ---------------------------------------------------------------------------

pub fn (mut ctx Context) draw_rect(x f32, y f32, w f32, h f32, r f32, fill Paint, params RectParams) {
	ctx.rect_filled(x, y, w, h, ctx.resolve_fill(fill), params)
}

// rect_filled draws shadow, border and fill in painter's order.
fn (mut ctx Context) rect_filled(x f32, y f32, w f32, h f32, fill ResolvedFill, params RectParams) {
	bw := params.border_width
	if params.shadow.enabled() {
		ctx.draw_shadow_rect(x - bw, y - bw, w + bw * 2, h + bw * 2, params.radius + bw,
			params.shadow)
	}
	if bw > 0.0 && params.border_color.a > 0 {
		ctx.emit(new_rect_primitive(x - bw, y - bw, w + bw * 2, h + bw * 2, params.radius + bw,
			solid_fill(params.border_color), 0.0))
	}
	ctx.emit(new_rect_primitive(x, y, w, h, params.radius, fill, params.blur))
}

// ---------------------------------------------------------------------------
// Circles (x, y is the centre)
// ---------------------------------------------------------------------------

pub fn (mut ctx Context) draw_circle(x f32, y f32, r f32, fill Paint, params CircleParams) {
	ctx.circle_filled(x, y, r, ctx.resolve_fill(fill), params)
}

fn (mut ctx Context) circle_filled(x f32, y f32, r f32, fill ResolvedFill, params CircleParams) {
	bw := params.border_width
	if params.shadow.enabled() {
		ctx.draw_shadow_circle(x, y, r + bw, params.shadow)
	}
	if bw > 0.0 && params.border_color.a > 0 {
		ctx.emit(new_circle_primitive(x, y, r + bw, solid_fill(params.border_color), 0.0))
	}
	ctx.emit(new_circle_primitive(x, y, r, fill, params.blur))
}
