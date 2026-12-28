// Every color constructor.
module main

import cosmosgfx as gfx

fn draw(mut ctx gfx.Context) {
	colors := [
		gfx.rgb(239, 68, 68),
		gfx.rgba(239, 68, 68, 128),
		gfx.hex(0xf59e0b),
		gfx.hexa(0xf59e0b80),
		gfx.hex_str('#22c55e') or { panic(err) },
		gfx.hsl(190, 0.9, 0.5),
		gfx.hsla(190, 0.9, 0.5, 0.5),
		gfx.oklab(0.7, 0.0, -0.15),
		gfx.oklaba(0.7, 0.0, -0.15, 0.5),
		gfx.oklch(0.7, 0.18, 330),
		gfx.oklcha(0.7, 0.18, 330, 0.5),
	]
	for i, color in colors {
		ctx.draw_rect(f32(40 + (i % 4) * 185), f32(40 + (i / 4) * 130), 165, 110, color, radius: 12)
	}
}

fn main() {
	mut ctx := gfx.new_context(
		width:        800
		height:       450
		window_title: 'cosmosgfx: colors'
		bg_color:     gfx.hex(0x1e293b)
		frame_fn:     draw
	)
	ctx.run()
}
