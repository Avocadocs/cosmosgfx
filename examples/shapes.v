// Rectangles and circles, filled, bordered and shadowed.
module main

import cosmosgfx as gfx

fn draw(mut ctx gfx.Context) {
	blue := gfx.hex(0x3b82f6)
	white := gfx.hex(0xffffff)
	shadow := gfx.Shadow{
		offset_y: 10
		blur:     20
		color:    gfx.rgba(0, 0, 0, 160)
	}

	ctx.draw_rect(50, 50, 200, 130, blue)
	ctx.draw_rect(300, 50, 200, 130, blue, radius: 24)
	ctx.draw_circle(650, 115, 65, blue)

	ctx.draw_rect(50, 250, 200, 130, blue, radius: 24, border_width: 4, border_color: white)
	ctx.draw_rect(300, 250, 200, 130, blue, radius: 24, shadow: shadow)
	ctx.draw_circle(650, 315, 65, blue, border_width: 4, border_color: white, shadow: shadow)
}

fn main() {
	mut ctx := gfx.new_context(
		width:        800
		height:       450
		window_title: 'cosmosgfx: shapes'
		bg_color:     gfx.hex(0x1e293b)
		frame_fn:     draw
	)
	ctx.run()
}
