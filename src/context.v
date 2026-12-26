module cosmosgfx

import sokol.sapp
import sokol.gfx
import time

pub struct FrameStats {
pub mut:
	update_time_ms f64 // Time spent in user callback + CPU buffer builds/upload
	render_time_ms f64 // Time spent inside sokol draw calls & commit
	frame_time_ms  f64 // Total frame duration (Delta time)
	fps            f64
}

pub struct Context {
mut:
	images      ImageManager = create_image_manager()
	fonts       []FontResource
	glyph_store GlyphStore    = create_glyph_store()
	gradients   GradientCache = create_gradient_cache()

	frame Frame = create_frame()

	text_scratch []PlacedGlyph

	renderer Renderer

	transform_overflow int

pub mut:
	scale        f32 = 1.0
	width        int
	height       int
	window_title string
	bg_color     Color
	fullscreen   bool
	frame_fn     fn (mut ctx Context) = unsafe { nil }
	on_init      fn (mut ctx Context) = unsafe { nil }
	user_data    voidptr

	stats         FrameStats
	frame_sw      time.StopWatch
	update_sw     time.StopWatch
	render_sw     time.StopWatch
	fps_timer     time.StopWatch
	frame_counter i64
}

pub struct ContextConfig {
pub:
	width        int
	height       int
	window_title string
	bg_color     Color
	fullscreen   bool
	frame_fn     fn (mut ctx Context) = unsafe { nil }
	on_init      fn (mut ctx Context) = unsafe { nil }
	user_data    voidptr
}

pub fn new_context(cfg ContextConfig) Context {
	return Context{
		width:        if cfg.width > 0 { cfg.width } else { 800 }
		height:       if cfg.height > 0 { cfg.height } else { 600 }
		window_title: if cfg.window_title.len > 0 { cfg.window_title } else { 'cosmosgfx' }
		bg_color:     cfg.bg_color
		fullscreen:   cfg.fullscreen
		frame_fn:     cfg.frame_fn
		on_init:      cfg.on_init
		user_data:    cfg.user_data
	}
}

fn init_fn(user_data voidptr) {
	// mut ctx := unsafe { &Context(user_data) }
}

fn frame_fn(user_data voidptr) {
	mut ctx := unsafe { &Context(user_data) }

	action := gfx.create_clear_pass_action(ctx.bg_color.r, ctx.bg_color.g, ctx.bg_color.b, ctx.bg_color.a)
	pass := sapp.create_default_pass(action)
	gfx.begin_pass(&pass)
	gfx.end_pass()
	gfx.commit()
}

// Utils

pub fn (ctx &Context) stats() FrameStats {
	return ctx.stats
}

pub fn (ctx &Context) primitive_count() int {
	return ctx.frame.instances.len
}

pub fn (ctx &Context) user_data() voidptr {
	return ctx.user_data
}
