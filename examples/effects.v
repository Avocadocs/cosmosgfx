// Blur and standalone shadows.
module main

import cosmosgfx as gfx

fn draw(mut ctx gfx.Context) {
	pink := gfx.hex(0xec4899)
	shadow := gfx.Shadow{
		blur:   30
		spread: 6
		color:  gfx.rgba(59, 130, 246, 220)
	}

	ctx.draw_rect(60, 150, 180, 150, pink, radius: 16, blur: 12)
	ctx.draw_shadow_rect(310, 150, 180, 150, 16, shadow)
	ctx.draw_shadow_circle(650, 225, 75, shadow)
}

fn main() {
	mut ctx := gfx.new_context(
		width:        800
		height:       450
		window_title: 'cosmosgfx: effects'
		bg_color:     gfx.hex(0x1e293b)
		frame_fn:     draw
	)
	ctx.run()
}
