// Text, outlines, gradient fills, measurement and font fallback.
module main

import cosmosgfx as gfx
import os

const assets = os.join_path(os.dir(@FILE), 'assets')

struct App {
mut:
	font gfx.Font
	math gfx.Font
}

fn setup(mut ctx gfx.Context) {
	mut app := unsafe { &App(ctx.user_data) }
	app.font = ctx.create_font(os.join_path(assets, 'DejaVuSans.ttf')) or { panic(err) }
	app.math = ctx.create_font(os.join_path(assets, 'DejaVuMathTeXGyre.ttf')) or { panic(err) }
	// Glyphs missing from the math font are taken from DejaVu Sans
	ctx.add_font_fallback(app.math, app.font)
	// Prepare glyphs before the first frame
	ctx.warm_text('Hello, cosmos!', app.font)
}

fn draw(mut ctx gfx.Context) {
	app := unsafe { &App(ctx.user_data) }
	white := gfx.hex(0xffffff)

	ctx.draw_text('Hello, cosmos!', 40, 30, 48, app.font, white)
	ctx.draw_text('Outlined text', 40, 110, 48, app.font, white,
		stroke_width: 3
		stroke_color: gfx.hex(0xec4899)
	)
	gradient := gfx.linear_gradient(90, gfx.stop(0, gfx.hex(0x3b82f6)),
		gfx.stop(1, gfx.hex(0xec4899)))
	ctx.draw_text('Gradient text', 40, 190, 48, app.font, gradient)
	ctx.draw_text('Fallback: \u03c0 \u2248 3.14, \u041f\u0440\u0438\u0432\u0435\u0442', 40, 270, 28,
		app.math, white)

	label := 'This box is sized\nwith measure_text'
	m := ctx.measure_text(label, 24, app.font)
	ctx.draw_rect(40, 340, m.width + 24, m.height + 16, gfx.hex(0x475569), radius: 8)
	ctx.draw_text(label, 52, 348, 24, app.font, white)
}

fn main() {
	mut app := &App{}
	mut ctx := gfx.new_context(
		width:        800
		height:       450
		window_title: 'cosmosgfx: text'
		bg_color:     gfx.hex(0x1e293b)
		on_init:      setup
		frame_fn:     draw
		user_data:    app
	)
	ctx.run()
}
