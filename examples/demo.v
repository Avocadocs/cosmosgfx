// A fake dashboard showing what cosmosgfx can draw.
// Run from the repository root: v run examples/demo.v
module main

import cosmosgfx as cg
import math
import os

const assets = os.join_path(os.dir(@FILE), 'assets')
const ink = cg.hex(0xf1f5f9)
const muted = cg.hex(0x8b93b0)
const panel = cg.hex(0x161a2e)
const edge = cg.hex(0x2a304d)
const violet = cg.hex(0x8b5cf6)
const pink = cg.hex(0xec4899)
const cyan = cg.hex(0x22d3ee)
const amber = cg.hex(0xfbbf24)

struct App {
mut:
	font  cg.Font
	space cg.Image
	time  f32
}

// nebula paints a planet and stars, so the demo needs no image file
fn nebula(w int, h int) []u8 {
	mut px := []u8{len: w * h * 4}
	for y in 0 .. h {
		for x in 0 .. w {
			u := f64(x) / w
			v := f64(y) / h
			cloud := 0.5 + 0.5 * math.sin(u * 7 + 2 * math.sin(v * 5)) * math.cos(v * 6 - u * 3)
			mut r := 18 + 110 * cloud * u
			mut g := 14 + 30 * cloud
			mut b := 48 + 120 * cloud * (1 - v * 0.5)
			dx := f64(x - w * 72 / 100)
			dy := f64(y - h * 48 / 100)
			d := math.sqrt(dx * dx + dy * dy) / (h * 0.3)
			if d < 1 {
				light := math.max(0.12, 1 - math.hypot(dx + h * 0.14, dy + h * 0.14) / (h * 0.5))
				band := 0.85 + 0.15 * math.sin(dy / 7 + dx / 40)
				r = 255 * light * band
				g = 140 * light * band
				b = 170 * light
			} else if ((u32(x) * 374761393 + u32(y) * 668265263) ^ (u32(x * y) * 2246822519)) % 977 == 0 {
				r, g, b = 235, 240, 255
			}
			i := (y * w + x) * 4
			px[i] = u8(math.min(r, 255))
			px[i + 1] = u8(math.min(g, 255))
			px[i + 2] = u8(math.min(b, 255))
			px[i + 3] = 255
		}
	}
	return px
}

fn setup(mut ctx cg.Context) {
	mut app := unsafe { &App(ctx.user_data) }
	app.font = ctx.create_font(os.join_path(assets, 'DejaVuSans.ttf')) or { panic(err) }
	app.space = ctx.create_image_from_rgba(640, 360, nebula(640, 360)) or { panic(err) }
}

fn card(mut ctx cg.Context, x f32, y f32, w f32, h f32) {
	ctx.draw_rect(x, y, w, h, panel,
		radius:       18
		border_width: 1
		border_color: edge
		shadow:       cg.Shadow{
			offset_y: 12
			blur:     30
			color:    cg.rgba(0, 0, 0, 120)
		}
	)
}

fn grad(a cg.Color, b cg.Color, angle f32) cg.Gradient {
	return cg.linear_gradient(angle, cg.stop(0, a), cg.stop(1, b))
}

fn draw(mut ctx cg.Context) {
	mut app := unsafe { &App(ctx.user_data) }
	app.time += f32(ctx.stats().frame_time_ms / 1000.0)
	f := app.font

	// Background glows (standalone shadows)
	ctx.draw_shadow_circle(1180, 40, 90, cg.Shadow{ blur: 260, color: cg.rgba(139, 92, 246, 80) })
	ctx.draw_shadow_circle(330, 720, 90, cg.Shadow{ blur: 260, color: cg.rgba(236, 72, 153, 60) })

	// Sidebar
	ctx.draw_rect(0, 0, 210, 720, cg.hex(0x111427))
	ctx.draw_circle(44, 44, 18, cg.conic_gradient(0, cg.stop(0, violet), cg.stop(0.5, cyan),
		cg.stop(1, violet)))
	ctx.draw_text('cosmosgfx', 72, 34, 18, f, ink)
	for i, name in ['Overview', 'Missions', 'Telemetry', 'Gallery', 'Settings'] {
		y := f32(104 + i * 50)
		if i == 0 {
			ctx.draw_rect(16, y, 178, 40, grad(violet, pink, 90), radius: 12)
		}
		ctx.draw_circle(38, y + 20, 5, if i == 0 { ink } else { muted })
		ctx.draw_text(name, 56, y + 11, 15, f, if i == 0 { ink } else { muted })
	}
	ctx.draw_text('Hello · Привет ·', 24, 672, 14, f, muted)
	ctx.draw_text('مرحبا', 140, 672, 14, f, muted)

	// Header
	ctx.draw_text('Mission control', 238, 24, 28, f, ink)
	ctx.draw_text('A fictional dashboard, drawn in one frame', 238, 60, 13, f, muted)
	ctx.draw_rect(1060, 28, 190, 40, panel, radius: 20, border_width: 1, border_color: edge)
	ctx.draw_circle(1082, 48, 5, cg.hex(0x34d399), shadow: cg.Shadow{
		blur:   12
		spread: 3
		color:  cg.rgba(52, 211, 153, 160)
	})
	ctx.draw_text('All systems nominal', 1098, 39, 13, f, ink)

	// Hero image (cover fit) with a fade and outlined title
	ctx.draw_image(app.space, 238, 96, 650, 300,
		fit:    .cover
		radius: 18
		shadow: cg.Shadow{
			offset_y: 14
			blur:     34
			color:    cg.rgba(0, 0, 0, 150)
		}
	)
	ctx.push_clip_rounded_rect(238, 96, 650, 300, 18)
	for i in 0 .. 75 {
		ctx.draw_rect(238, f32(246 + i * 2), 650, 2, cg.rgba(9, 9, 24, f32(i * 3)))
	}
	ctx.pop_clip()
	ctx.draw_text('Kepler Outpost', 262, 312, 34, f, ink, stroke_width: 2, stroke_color: violet)
	ctx.draw_text('Day 214 of 365 · orbit stable', 264, 360, 14, f, ink)

	// Orbit panel (nested transforms)
	card(mut ctx, 908, 96, 342, 300)
	ctx.draw_text('Orbit', 930, 114, 16, f, ink)
	ctx.draw_circle(1079, 260, 105, edge)
	ctx.draw_circle(1079, 260, 103, panel)
	ctx.draw_circle(1079, 260, 68, edge)
	ctx.draw_circle(1079, 260, 66, panel)
	ctx.draw_circle(1079, 260, 34, cg.radial_gradient(0, cg.stop(0, amber), cg.stop(1, pink)),
		shadow: cg.Shadow{
			blur:   36
			spread: 6
			color:  cg.rgba(251, 191, 36, 110)
		}
	)
	ctx.push_transform(translate_x: 1079, translate_y: 260, rotate: 0.6 + app.time * 0.4)
	ctx.draw_circle(104, 0, 10, cyan)
	ctx.push_transform(rotate: 2.4 + app.time)
	ctx.draw_rect(58, -8, 18, 18, violet, radius: 5)
	ctx.pop_transform()
	ctx.pop_transform()

	// Fuel donut (conic gradient)
	card(mut ctx, 238, 416, 250, 278)
	ctx.draw_text('Fuel reserve', 260, 434, 16, f, ink)
	ctx.draw_circle(363, 570, 90, cg.conic_gradient(0, cg.stop(0, cyan), cg.stop(0.36, violet),
		cg.stop(0.72, pink), cg.stop(0.721, edge), cg.stop(1, edge)))
	ctx.draw_circle(363, 570, 66, panel)
	m := ctx.measure_text('72%', 34, f)
	ctx.draw_text('72%', 363 - m.width / 2, 570 - m.height / 2, 34, f, ink)

	// Bar chart (rounded rect clip)
	card(mut ctx, 508, 416, 380, 278)
	ctx.draw_text('Signal strength', 530, 434, 16, f, ink)
	ctx.push_clip_rounded_rect(530, 470, 336, 190, 12)
	ctx.draw_rect(530, 470, 336, 190, cg.hex(0x0f1222))
	for i, v in [62, 96, 78, 134, 112, 168, 142, 120, 176] {
		ctx.draw_rect(f32(542 + i * 36), f32(660 - v), 24, f32(v + 8), grad(cyan, violet, 180),
			radius: 8
		)
	}
	ctx.pop_clip()
	ctx.draw_text('Last 9 passes', 530, 668, 12, f, muted)

	// Crew list (image fill, circle clip)
	card(mut ctx, 908, 416, 342, 278)
	ctx.draw_text('Crew', 930, 434, 16, f, ink)
	names := ['Ada Nova', 'Lin Orbit', 'Sam Vega']
	roles := ['Commander', 'Engineer', 'Pilot']
	colors := [pink, cyan, amber]
	for i, name in names {
		y := f32(472 + i * 70)
		ctx.draw_rect(924, y, 310, 58, cg.hex(0x1d2239), radius: 14)
		ctx.push_clip_circle(956, y + 29, 20)
		ctx.draw_rect(936, y + 9, 40, 40, grad(colors[i], violet, 135))
		ctx.draw_circle(956, y + 23, 8, ink)
		ctx.draw_circle(956, y + 50, 16, ink)
		ctx.pop_clip()
		ctx.draw_text(name, 988, y + 11, 15, f, ink)
		ctx.draw_text(roles[i], 988, y + 33, 12, f, muted)
		ctx.draw_circle(1212, y + 29, 16, cg.ImageFill{ image: app.space })
	}
}

fn main() {
	mut app := &App{}
	mut ctx := cg.new_context(
		width:        1280
		height:       720
		window_title: 'cosmosgfx demo'
		bg_color:     cg.hex(0x0b0d1a)
		on_init:      setup
		frame_fn:     draw
		user_data:    app
	)
	ctx.run()
}
