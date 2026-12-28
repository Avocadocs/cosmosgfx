# cosmosgfx

An immediate mode 2D graphics library for [V](https://vlang.io), built on Sokol.

> **Status:** early development (0.1.0). The API may change.

![A dashboard drawn with cosmosgfx](examples/screenshot.png)

## Features

- Rectangles, rounded rectangles and circles
- Solid colors, linear, radial and conic gradients, and image fills
- Borders, blur and drop shadows
- Images with `stretch`, `contain` and `cover` fitting
- Text with shaping, font fallbacks, outlines and measurement
- Transforms and clipping (rectangle, rounded rectangle, circle)
- Frame statistics

## Installation

```sh
v install https://github.com/Avocadocs/cosmosgfx
```

On Debian or Ubuntu, you also need the graphics development headers:

```sh
sudo apt install libx11-dev libxi-dev libxcursor-dev libgl-dev libegl-dev
```

On Linux, your GPU and driver must support OpenGL 4.3 or later.

## Quick start

```v
module main

import cosmosgfx

fn draw(mut ctx cosmosgfx.Context) {
	blue := cosmosgfx.hex(0x3b82f6)
	pink := cosmosgfx.hex(0xec4899)

	// x, y, width, height, corner radius, color
	ctx.draw_rect(40, 40, 240, 140, 16, blue)

	// center x, center y, radius, color
	ctx.draw_circle(420, 110, 70, pink)

	ctx.draw_rect(40, 220, 240, 140, cosmosgfx.linear_gradient(90, cosmosgfx.stop(0, blue),
		cosmosgfx.stop(1, pink)),
		radius:       16
		border_width: 3
		border_color: cosmosgfx.hex(0xffffff)
	)

	ctx.draw_circle(420, 290, 70, blue,
		offset_y: 8
		blur:     24
		color:    cosmosgfx.rgba(0, 0, 0, 128)
	)

	// Clipping and transforms (rotation is in radians)
	ctx.push_clip_circle(600, 200, 60)
	ctx.push_transform(rotate: 0.4, pivot_x: 600, pivot_y: 200)
	ctx.draw_rect(550, 150, 100, 100, 0, pink)
	ctx.pop_transform()
	ctx.pop_clip()
}

fn main() {
	mut ctx := cosmosgfx.new_context(
		width:        800
		height:       450
		window_title: 'Hello cosmosgfx'
		bg_color:     cosmosgfx.hex(0x1e293b)
		frame_fn:     draw
	)
	ctx.run()
}
```

## Text and images

Load resources once in `on_init`, then draw them in `frame_fn`. Use `user_data` to keep them between frames. Replace the asset paths with your own files.

```v
module main

import cosmosgfx

struct App {
mut:
	font cosmosgfx.Font
	logo cosmosgfx.Image
}

fn init(mut ctx cosmosgfx.Context) {
	mut app := unsafe { &App(ctx.user_data) }
	app.font = ctx.create_font('assets/font.ttf') or { panic(err) }
	app.logo = ctx.create_image('assets/logo.png') or { panic(err) }
}

fn draw(mut ctx cosmosgfx.Context) {
	app := unsafe { &App(ctx.user_data) }
	ctx.draw_text('Hello, cosmos!', 40, 40, 32, app.font, cosmosgfx.hex(0xffffff))
	ctx.draw_image(app.logo, 40, 100, 200, 200, fit: .contain, radius: 12)
}

fn main() {
	mut app := &App{}
	mut ctx := cosmosgfx.new_context(
		on_init:   init
		frame_fn:  draw
		user_data: app
	)
	ctx.run()
}
```

## How it works

Each frame, your draw calls don't talk to the GPU directly. They append **primitives** to a CPU list: small 80-byte records describing a rectangle, circle, image tile, shadow or glyph. A border or shadow adds another primitive. At the end of the frame the list is uploaded once and drawn with a **single instanced draw call**: the same six-vertex quad is repeated once per primitive, and one shader decides how to fill it. Primitives are drawn in the order you submit them.

Rectangles and circles are computed in the fragment shader with signed distance functions (SDFs), which gives smooth edges without tessellation. Data that doesn't fit in a primitive (gradients and image fills, clip shapes, transforms) is stored in GPU buffers and textures and referenced by index, so changing fill, clip or transform doesn't split the draw call.

Images are packed into an **atlas**, a texture array of 2048 × 2048 pages, so different images don't require different texture bindings. Images larger than 640 px on a side are split into tiles.

Text is shaped by [kb_text_shape](https://github.com/JimmyLefevre/kb), which picks and positions the glyphs. They are rendered with the [Slug algorithm](https://terathon.com/blog/decade-slug.html) by Eric Lengyel: instead of sampling a bitmap of each letter, the shader computes pixel coverage from the glyph's Bézier curves. The curves are stored in textures once per glyph and reused at every size, and are divided into bands so each pixel only tests a few of them.

## API overview

| Area       | Functions                                                                                                                                                  |
| ---------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Shapes     | `draw_rect`, `draw_rect_ex`, `draw_rect_with_shadow`, `draw_circle`, `draw_circle_ex`, `draw_circle_with_shadow`, `draw_shadow_rect`, `draw_shadow_circle` |
| Colors     | `rgb`, `rgba`, `hex`, `hexa`, `hex_str`, `hsl`, `hsla`, `oklab`, `oklaba`, `oklch`, `oklcha`                                                               |
| Gradients  | `linear_gradient`, `radial_gradient`, `conic_gradient`, `stop`                                                                                             |
| Images     | `create_image`, `create_image_from_memory`, `create_image_from_rgba`, `image_size`, `draw_image`                                                           |
| Text       | `create_font`, `add_font_fallback`, `draw_text`, `draw_text_ex`, `measure_text`, `warm_text`                                                               |
| Transforms | `push_transform`, `pop_transform`, `transform_depth`                                                                                                       |
| Clipping   | `push_clip_rect`, `push_clip_rounded_rect`, `push_clip_circle`, `pop_clip`, `reset_clip`                                                                   |
| Statistics | `stats`, `primitive_count`                                                                                                                                 |

## Current limitations

- There is no input or event handling yet.
- Up to 131072 primitives per frame.
- Up to 1024 clip shapes and 1024 transform pushes per frame.
- Up to 256 distinct gradient color ramps per frame. Extra ones get the wrong colors.

## Built with

- [Sokol](https://github.com/floooh/sokol): windowing and graphics
- [kb_text_shape](https://github.com/JimmyLefevre/kb): text shaping
- [Slug](https://github.com/EricLengyel/Slug): GPU font rendering algorithm

## License

[MIT](LICENSE)
