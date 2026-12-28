// Nested transforms and the three clip shapes.
module main

import cosmosgfx as gfx

fn draw(mut ctx gfx.Context) {
	blue := gfx.hex(0x3b82f6)
	pink := gfx.hex(0xec4899)

	// The child transform is applied first, then the parent
	ctx.push_transform(translate_x: 150, translate_y: 120)
	ctx.draw_rect(-60, -40, 120, 80, blue, radius: 8)
	ctx.push_transform(rotate: 0.6, scale: 0.6)
	ctx.draw_rect(-60, -40, 120, 80, pink, radius: 8)
	ctx.pop_transform()
	ctx.pop_transform()

	ctx.push_clip_rect(40, 250, 180, 140)
	ctx.draw_circle(220, 320, 100, blue)
	ctx.pop_clip()

	ctx.push_clip_rounded_rect(310, 250, 180, 140, 40)
	ctx.draw_rect(310, 250, 180, 140, pink)
	ctx.pop_clip()

	ctx.push_clip_circle(650, 320, 70)
	ctx.draw_rect(580, 250, 70, 140, blue)
	ctx.draw_rect(650, 250, 70, 140, pink)
	ctx.reset_clip()
}

fn main() {
	mut ctx := gfx.new_context(
		width:        800
		height:       450
		window_title: 'cosmosgfx: transforms_clipping'
		bg_color:     gfx.hex(0x1e293b)
		frame_fn:     draw
	)
	ctx.run()
}
