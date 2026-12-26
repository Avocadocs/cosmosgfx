module cosmosgfx

import math

// transform.v: transform stack.
//
// Transforms are a read-only shader stack, like clips. Each primitive carries
// the id of the active transform (or -1). The vertex shader applies the affine
// to destination positions; clipping stays in screen space via a varying.

pub const max_transforms = 1024 // entries per frame (one per push), not nesting depth
pub const max_transform_depth = 32

// ---------------------------------------------------------------------------
// Public API
// ---------------------------------------------------------------------------

// Transform describes one 2D transform. All fields are optional.
//
//     p' = R(rotate) * S(scale) * (p - pivot) + pivot + translate
//
// i.e. scale and rotate happen around (pivot_x, pivot_y), then everything is
// moved by (translate_x, translate_y). All coordinates are in the parent's
// space. Positive `rotate` is clockwise on screen (y points down).
//
//     ctx.push_transform(translate_x: 54, translate_y: 654, rotate: a)
//     ctx.push_transform(rotate: a, pivot_x: cx, pivot_y: cy)
//     ctx.push_transform(scale: 1.2, pivot_x: cx, pivot_y: cy)
//
// Nested pushes compose: the child is applied first, then the parent.
pub struct Transform {
pub:
	translate_x f32
	translate_y f32
	rotate      f32 // radians
	scale       f32 = 1.0 // uniform factor, multiplied with scale_x / scale_y
	scale_x     f32 = 1.0
	scale_y     f32 = 1.0
	pivot_x     f32
	pivot_y     f32
}

// push_transform makes `t` the active transform for everything drawn until the
// matching pop_transform() (or the enclosing restore()).
pub fn (mut ctx Context) push_transform(t Transform) {
	if ctx.frame.transform_stack.len >= max_transform_depth || ctx.frame.transforms.len >= max_transforms {
		// Keep push/pop balanced: remember the ignored push so its pop is ignored too.
		if ctx.transform_overflow == 0 {
			eprintln('cosmosgfx: transform limit reached (depth ${ctx.frame.transform_stack.len}/${max_transform_depth}, entries ${ctx.frame.transforms.len}/${max_transforms}); pushes ignored')
		}
		ctx.transform_overflow++
		return
	}

	combined := ctx.top_matrix().mul(t.matrix())
	ctx.frame.transform_stack << ctx.frame.transforms.len
	ctx.frame.transforms << combined
	ctx.frame.transform_dirty = true
}

pub fn (mut ctx Context) pop_transform() {
	if ctx.transform_overflow > 0 {
		ctx.transform_overflow--
		return
	}
	if ctx.frame.transform_stack.len == 0 {
		eprintln('cosmosgfx: pop_transform called with an empty transform stack')
		return
	}
	ctx.frame.transform_stack.pop()
}

// transform_depth is the current nesting level, including ignored pushes.
pub fn (ctx &Context) transform_depth() int {
	return ctx.frame.transform_stack.len + ctx.transform_overflow
}

// ---------------------------------------------------------------------------
// Internal
// ---------------------------------------------------------------------------

// Transform2D is the GPU layout: t0 = (m00, m01, m10, m11), t1 = (tx, ty, ox, oy),
// meaning p' = M * (p - o) + o + t.
// Every stored matrix has its pivot already baked into (tx, ty), so ox and oy are
// always 0. They stay in the struct so the layout (2 RGBA32F texels) is unchanged.
@[packed]
struct Transform2D {
mut:
	m00 f32 = 1.0
	m01 f32
	m10 f32
	m11 f32 = 1.0
	tx  f32
	ty  f32
	ox  f32
	oy  f32
}

// matrix converts the public description into a plain affine (pivot baked in).
fn (t Transform) matrix() Transform2D {
	sx := t.scale * t.scale_x
	sy := t.scale * t.scale_y
	c := f32(math.cos(f64(t.rotate)))
	s := f32(math.sin(f64(t.rotate)))

	// M = R * S
	m00 := c * sx
	m01 := -s * sy
	m10 := s * sx
	m11 := c * sy

	// p' = M * (p - pivot) + pivot + translate  =  M * p + (pivot - M * pivot + translate)
	return Transform2D{
		m00: m00
		m01: m01
		m10: m10
		m11: m11
		tx:  t.translate_x + t.pivot_x - (m00 * t.pivot_x + m01 * t.pivot_y)
		ty:  t.translate_y + t.pivot_y - (m10 * t.pivot_x + m11 * t.pivot_y)
	}
}

// mul composes parent * child (child applied first, then parent).
// Both operands must have a baked pivot (ox = oy = 0), which is always the case.
fn (a Transform2D) mul(b Transform2D) Transform2D {
	return Transform2D{
		m00: a.m00 * b.m00 + a.m01 * b.m10
		m01: a.m00 * b.m01 + a.m01 * b.m11
		m10: a.m10 * b.m00 + a.m11 * b.m10
		m11: a.m10 * b.m01 + a.m11 * b.m11
		tx:  a.m00 * b.tx + a.m01 * b.ty + a.tx
		ty:  a.m10 * b.tx + a.m11 * b.ty + a.ty
	}
}

// top_matrix is the active combined matrix (identity when nothing is pushed).
fn (ctx &Context) top_matrix() Transform2D {
	if ctx.frame.transform_stack.len == 0 {
		return Transform2D{}
	}
	return ctx.frame.transforms[ctx.frame.transform_stack[ctx.frame.transform_stack.len - 1]]
}

// current_transform_id is what primitives store in their `transform` slot.
pub fn (ctx &Context) current_transform_id() f32 {
	if ctx.frame.transform_stack.len == 0 {
		return no_transform
	}
	return f32(ctx.frame.transform_stack[ctx.frame.transform_stack.len - 1])
}
