// Linear, radial and conic gradients.
module main

import cosmosgfx as gfx

fn draw(mut ctx gfx.Context) {
	stops := [
		gfx.stop(0, gfx.hex(0x3b82f6)),
		gfx.stop(0.5, gfx.hex(0xa855f7)),
		gfx.stop(1, gfx.hex(0xec4899)),
	]
	ctx.draw_rect(40, 125, 220, 200, gfx.linear_gradient(67, ...stops), radius: 16)
	ctx.draw_rect(290, 125, 220, 200, gfx.radial_gradient(0, ...stops), radius: 16)
	ctx.draw_circle(650, 225, 110, gfx.conic_gradient(0, ...stops))
}

fn main() {
	mut ctx := gfx.new_context(
		width:        800
		height:       450
		window_title: 'cosmosgfx: gradients'
		bg_color:     gfx.hex(0x1e293b)
		frame_fn:     draw
	)
	ctx.run()
}
