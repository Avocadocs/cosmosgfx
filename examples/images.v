// Loading images, fit modes and image fills.
module main

import cosmosgfx as gfx
import os

const assets = os.join_path(os.dir(@FILE), 'assets')

struct App {
mut:
	from_file   gfx.Image
	from_memory gfx.Image
	from_pixels gfx.Image
}

fn setup(mut ctx gfx.Context) {
	mut app := unsafe { &App(ctx.user_data) }
	path := os.join_path(assets, 'sample.png')
	app.from_file = ctx.create_image(path) or { panic(err) }
	bytes := os.read_bytes(path) or { panic(err) }
	app.from_memory = ctx.create_image_from_memory(bytes) or { panic(err) }

	// A 2 x 2 checkerboard built from raw RGBA pixels
	pixels := [u8(255), 255, 255, 255, 0, 0, 0, 255, 0, 0, 0, 255, 255, 255, 255, 255]
	app.from_pixels = ctx.create_image_from_rgba(2, 2, pixels) or { panic(err) }
}

fn draw(mut ctx gfx.Context) {
	app := unsafe { &App(ctx.user_data) }

	// The frames show how each fit mode uses a square destination
	frame := gfx.hex(0x475569)
	for i in 0 .. 3 {
		ctx.draw_rect(f32(60 + i * 250), 40, 180, 180, frame)
	}
	ctx.draw_image(app.from_file, 60, 40, 180, 180, fit: .stretch)
	ctx.draw_image(app.from_file, 310, 40, 180, 180, fit: .contain)
	ctx.draw_image(app.from_file, 560, 40, 180, 180, fit: .cover, radius: 24)

	ctx.draw_image(app.from_memory, 60, 260, 210, 140, radius: 16)
	ctx.draw_image(app.from_pixels, 330, 260, 140, 140)
	ctx.draw_circle(650, 330, 70, gfx.ImageFill{ image: app.from_file })
}

fn main() {
	mut app := &App{}
	mut ctx := gfx.new_context(
		width:        800
		height:       450
		window_title: 'cosmosgfx: images'
		bg_color:     gfx.hex(0x1e293b)
		on_init:      setup
		frame_fn:     draw
		user_data:    app
	)
	ctx.run()
}
