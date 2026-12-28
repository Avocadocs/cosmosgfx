// Animation and frame statistics.
module main

import cosmosgfx
import os

const assets = os.join_path(os.dir(@FILE), 'assets')

struct App {
mut:
	font  cosmosgfx.Font
	angle f32
}

fn setup(mut ctx cosmosgfx.Context) {
	mut app := unsafe { &App(ctx.user_data) }
	app.font = ctx.create_font(os.join_path(assets, 'DejaVuSans.ttf')) or { panic(err) }
}

fn draw(mut ctx cosmosgfx.Context) {
	mut app := unsafe { &App(ctx.user_data) }
	stats := ctx.stats()
	// One radian per second, independent of the frame rate
	app.angle += f32(stats.frame_time_ms / 1000.0)

	ctx.push_transform(translate_x: 400, translate_y: 240, rotate: app.angle)
	ctx.draw_rect(-90, -90, 180, 180, cosmosgfx.hex(0x3b82f6), radius: 24)
	ctx.pop_transform()

	info := 'FPS: ${stats.fps:.0f}   primitives: ${ctx.primitive_count()}'
	ctx.draw_text(info, 20, 20, 20, app.font, cosmosgfx.hex(0xffffff))
}

fn main() {
	mut app := &App{}
	mut ctx := cosmosgfx.new_context(
		width:        800
		height:       450
		window_title: 'cosmosgfx: animation'
		bg_color:     cosmosgfx.hex(0x1e293b)
		on_init:      setup
		frame_fn:     draw
		user_data:    app
	)
	ctx.run()
}
