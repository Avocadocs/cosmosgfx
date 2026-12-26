module cosmosgfx

import sokol.sapp
import sokol.gfx
import time

// app.v: the sokol-app glue. This is the only file that talks to sapp's
// lifecycle; everything it calls (frame, renderer, resources) lives elsewhere.

pub fn (mut ctx Context) run() {
	desc := sapp.Desc{
		user_data:         ctx
		init_userdata_cb:  sapp_init
		frame_userdata_cb: sapp_frame
		width:             ctx.width
		height:            ctx.height
		window_title:      &char(ctx.window_title.str)
		swap_interval:     0
		fullscreen:        ctx.fullscreen
		// The primitive shader uses SSBOs (storage buffers), which sokol_gfx
		// only enables on GLCORE at OpenGL 4.3+. sapp defaults to 4.1.
		gl:                sapp.GlDesc{
			major_version: 4
			minor_version: 3
		}
	}

	ctx.frame_sw = time.new_stopwatch()
	ctx.fps_timer = time.new_stopwatch()
	sapp.run(&desc)
}

fn sapp_init(user_data voidptr) {
	mut ctx := unsafe { &Context(user_data) }
	mut desc := sapp.create_desc()
	gfx.setup(&desc)

	ctx.frame_sw = time.new_stopwatch()
	ctx.update_sw = time.new_stopwatch()
	ctx.render_sw = time.new_stopwatch()
	ctx.fps_timer = time.new_stopwatch()

	// Persistent GPU resources first: the renderer binds them. These must run
	// after gfx.setup().
	ctx.images.init_gpu()
	ctx.glyph_store.init_gpu()
	mut gradient_desc := gfx.ImageDesc{
		width:        gradient_texture_width
		height:       max_cached_gradients
		pixel_format: .rgba8
		usage:        .dynamic
		label:        &char(c'gradient-cache-texture')
	}
	ctx.gradients.texture = gfx.make_image(&gradient_desc)

	ctx.renderer.init(&ctx.images, &ctx.glyph_store, &ctx.gradients)

	if ctx.on_init != unsafe { nil } {
		ctx.on_init(mut ctx)
	}
}

fn sapp_frame(user_data voidptr) {
	mut ctx := unsafe { &Context(user_data) }

	// 1. Measure total frame delta time.
	frame_ns := ctx.frame_sw.elapsed().nanoseconds()
	ctx.frame_sw.restart()
	ctx.stats.frame_time_ms = f64(frame_ns) / 1_000_000.0

	// 2. User callback builds the CPU primitive lists.
	ctx.update_sw.restart()
	if ctx.frame_fn != unsafe { nil } {
		ctx.frame_fn(mut ctx)
	}

	// 3. Uploads happen before the render pass starts.
	ctx.prepare_frame()
	ctx.stats.update_time_ms = f64(ctx.update_sw.elapsed().nanoseconds()) / 1_000_000.0

	// 4. Render submission.
	ctx.render_sw.restart()
	action := gfx.create_clear_pass_action(f32(ctx.bg_color.r) / 255.0, f32(ctx.bg_color.g) / 255.0,
		f32(ctx.bg_color.b) / 255.0, f32(ctx.bg_color.a) / 255.0)
	pass := sapp.create_default_pass(action)
	gfx.begin_pass(&pass)
	ctx.draw_frame()
	gfx.end_pass()
	gfx.commit()
	ctx.stats.render_time_ms = f64(ctx.render_sw.elapsed().nanoseconds()) / 1_000_000.0

	// 5. Rolling FPS, updated once per second.
	ctx.frame_counter++
	elapsed_ms := ctx.fps_timer.elapsed().milliseconds()
	if elapsed_ms >= 1000 {
		ctx.stats.fps = (f64(ctx.frame_counter) * 1000.0) / f64(elapsed_ms)
		ctx.frame_counter = 0
		ctx.fps_timer.restart()
	}
}
