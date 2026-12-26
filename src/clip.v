module cosmosgfx

// Clipping is implemented as a read-only shader stack. Each primitive carries
// the id of the clip node that was active when it was emitted, and the
// fragment shader walks the node's parent chain. This keeps clipping fully
// compatible with painter's order and the single instanced draw call: no
// primitive batches or draw calls are split.

pub const max_clip_nodes = 1024
pub const max_clip_depth = 32

pub const clip_type_rect = f32(0.0)
pub const clip_type_circle = f32(1.0)
pub const clip_type_empty = f32(2.0)

// ClipNode matches the Clip struct in shaders/shape.glsl (two vec4s, 32 bytes).
//   rect   = (centre x, centre y, half width, half height)
//   params = (radius, parent id, type, 0)
@[packed]
struct ClipNode {
mut:
	cx     f32
	cy     f32
	hw     f32
	hh     f32
	radius f32
	parent f32
	typ    f32
	pad    f32
}

// current_clip_id returns the clip node every primitive should reference, or
// no_clip (-1) when drawing is unclipped.
pub fn (ctx &Context) current_clip_id() f32 {
	if ctx.frame.clip_stack.len == 0 {
		return no_clip
	}
	return f32(ctx.frame.clip_stack[ctx.frame.clip_stack.len - 1])
}

// clip_id_for_rect returns no_clip when the supplied destination rectangle is
// fully inside every active clip. Most primitives in a UI are fully inside
// their panel, so this removes the per-fragment clip-stack work for them.
// The test is conservative: a false negative only costs performance, never
// correctness.
fn (ctx &Context) clip_id_for_rect(x f32, y f32, w f32, h f32) f32 {
	if ctx.frame.clip_stack.len == 0 {
		return no_clip
	}
	// Transforms make local bounds differ from screen-space clip bounds.
	// Skip the fast containment optimization to stay conservative.
	if ctx.frame.transform_stack.len > 0 {
		return f32(ctx.frame.clip_stack[ctx.frame.clip_stack.len - 1])
	}

	top := f32(ctx.frame.clip_stack[ctx.frame.clip_stack.len - 1])
	mut id := ctx.frame.clip_stack[ctx.frame.clip_stack.len - 1]
	for id >= 0 {
		node := ctx.frame.clip_nodes[id]
		if !clip_contains_rect(node, x, y, w, h) {
			return top
		}
		id = int(node.parent)
	}
	return no_clip
}

// clip_contains_rect conservatively checks whether a destination rectangle is
// entirely inside one clip node. For rounded shapes it tests the largest
// centred axis-aligned rectangle guaranteed to be inside the shape.
fn clip_contains_rect(node ClipNode, x f32, y f32, w f32, h f32) bool {
	if node.typ == clip_type_empty {
		return false
	}

	if node.typ == clip_type_circle {
		half := min_f32(node.hw, node.hh) * 0.70710678
		return rect_inside(x, y, w, h, node.cx - half, node.cy - half, half * 2.0, half * 2.0)
	}

	if node.radius <= 0.0 {
		return rect_inside(x, y, w, h, node.cx - node.hw, node.cy - node.hh, node.hw * 2.0,
			node.hh * 2.0)
	}

	// Core of a rounded rectangle: shrink by the corner radius, then add back
	// the inscribed square of each rounded corner.
	r := min_f32(node.radius, min_f32(node.hw, node.hh))
	ix := node.hw - r + r * 0.70710678
	iy := node.hh - r + r * 0.70710678
	return rect_inside(x, y, w, h, node.cx - ix, node.cy - iy, ix * 2.0, iy * 2.0)
}

fn rect_inside(x f32, y f32, w f32, h f32, rx f32, ry f32, rw f32, rh f32) bool {
	return x >= rx && y >= ry && x + w <= rx + rw && y + h <= ry + rh
}

fn min_f32(a f32, b f32) f32 {
	return if a < b { a } else { b }
}

// push_clip_rect restricts subsequent drawing to an axis-aligned rectangle.
// Clip rectangles are in the same destination-pixel space as draw calls.
pub fn (mut ctx Context) push_clip_rect(x f32, y f32, w f32, h f32) {
	ctx.push_clip_node(x + w * 0.5, y + h * 0.5, w * 0.5, h * 0.5, 0.0, clip_type_rect)
}

// push_clip_rounded_rect restricts subsequent drawing to a rounded rectangle.
// The radius is clamped by the shader to half the smaller side.
pub fn (mut ctx Context) push_clip_rounded_rect(x f32, y f32, w f32, h f32, radius f32) {
	ctx.push_clip_node(x + w * 0.5, y + h * 0.5, w * 0.5, h * 0.5, radius, clip_type_rect)
}

// push_clip_circle restricts subsequent drawing to a circle.
pub fn (mut ctx Context) push_clip_circle(cx f32, cy f32, r f32) {
	ctx.push_clip_node(cx, cy, r, r, r, clip_type_circle)
}

// pop_clip removes the most recent clip. Popping an empty stack is a no-op so
// unbalanced UI code cannot crash the renderer.
pub fn (mut ctx Context) pop_clip() {
	if ctx.frame.clip_stack.len > 0 {
		ctx.frame.clip_stack.pop()
	}
}

// reset_clip removes every active clip. Clip nodes are kept until the frame
// ends because primitives emitted earlier in the frame still reference them.
pub fn (mut ctx Context) reset_clip() {
	ctx.frame.clip_stack.clear()
}

fn (mut ctx Context) push_clip_node(cx f32, cy f32, hw f32, hh f32, radius f32, typ f32) {
	if ctx.frame.clip_nodes.len >= max_clip_nodes {
		panic('cosmosgfx: clip node limit exceeded (${max_clip_nodes})')
	}
	if ctx.frame.clip_stack.len >= max_clip_depth {
		panic('cosmosgfx: clip nesting too deep (${max_clip_depth})')
	}

	mut effective_typ := typ
	mut effective_hw := hw
	mut effective_hh := hh
	if hw <= 0.0 || hh <= 0.0 {
		// A degenerate clip must hide everything, not silently disappear.
		effective_typ = clip_type_empty
		effective_hw = 0.0
		effective_hh = 0.0
	}

	parent := ctx.current_clip_id()
	ctx.frame.clip_nodes << ClipNode{
		cx:     cx
		cy:     cy
		hw:     effective_hw
		hh:     effective_hh
		radius: radius
		parent: parent
		typ:    effective_typ
	}
	ctx.frame.clip_stack << ctx.frame.clip_nodes.len - 1
	ctx.frame.clip_dirty = true
}
