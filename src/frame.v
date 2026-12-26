module cosmosgfx

struct Frame {
mut:
	instances []Primitive

	paints  []PaintData
	paints2 []PaintData

	clip_nodes []ClipNode
	clip_stack []int
	clip_dirty bool

	transforms      []Transform2D
	transform_stack []int
	transform_dirty bool
}

fn create_frame() Frame {
	return Frame{
		instances: []Primitive{cap: max_primitives}
	}
}

fn (mut f Frame) reset() {
	f.instances.clear()
	f.paints.clear()
	f.paints2.clear()
	f.clip_nodes.clear()
	f.clip_stack.clear()
	f.clip_dirty = false
	f.transforms.clear()
	f.transform_stack.clear()
	f.transform_dirty = false
}

// reset_frame ends a frame: it clears the Frame and the frame-scoped part of
// the gradient cache. The gradient texture itself persists, but its rows are
// referenced by paint records, so the row table is reset per frame to keep
// animated gradients from growing it without bound.
fn (mut ctx Context) reset_frame() {
	ctx.frame.reset()
	ctx.gradients.ids.clear()
	ctx.gradients.gradient_list.clear()
	ctx.gradients.dirty = false
}
