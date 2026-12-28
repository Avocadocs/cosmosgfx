---
title: References
description: A reference page in my new Starlight docs site.
---


# module cosmosgfx
app.v: the sokol-app glue. This is the only file that talks to sapp's lifecycle; everything it calls (frame, renderer, resources) lives elsewhere.


## Contents
- [Constants](#Constants)
- [conic_gradient](#conic_gradient)
- [create_gradient_cache](#create_gradient_cache)
- [hex](#hex)
- [hex_str](#hex_str)
- [hexa](#hexa)
- [hsl](#hsl)
- [hsla](#hsla)
- [linear_gradient](#linear_gradient)
- [new_context](#new_context)
- [oklab](#oklab)
- [oklaba](#oklaba)
- [oklch](#oklch)
- [oklcha](#oklcha)
- [radial_gradient](#radial_gradient)
- [rgb](#rgb)
- [rgba](#rgba)
- [stop](#stop)
- [GradientKind.from](#GradientKind.from)
- [ImageFit.from](#ImageFit.from)
- [PrimitiveKind.from](#PrimitiveKind.from)
- [GradientCache](#GradientCache)
  - [update_gpu_texture](#update_gpu_texture)
- [Paint](#Paint)
- [GradientKind](#GradientKind)
- [ImageFit](#ImageFit)
- [PrimitiveKind](#PrimitiveKind)
- [AtlasRegion](#AtlasRegion)
- [CircleParams](#CircleParams)
- [Color](#Color)
- [ColorStop](#ColorStop)
- [Context](#Context)
  - [run](#run)
  - [current_clip_id](#current_clip_id)
  - [push_clip_rect](#push_clip_rect)
  - [push_clip_rounded_rect](#push_clip_rounded_rect)
  - [push_clip_circle](#push_clip_circle)
  - [pop_clip](#pop_clip)
  - [reset_clip](#reset_clip)
  - [stats](#stats)
  - [primitive_count](#primitive_count)
  - [user_data](#user_data)
  - [create_font](#create_font)
  - [add_font_fallback](#add_font_fallback)
  - [create_image](#create_image)
  - [create_image_from_memory](#create_image_from_memory)
  - [create_image_from_rgba](#create_image_from_rgba)
  - [image_size](#image_size)
  - [draw_image](#draw_image)
  - [add_paint](#add_paint)
  - [add_solid_paint](#add_solid_paint)
  - [draw_shadow_rect](#draw_shadow_rect)
  - [draw_shadow_circle](#draw_shadow_circle)
  - [draw_rect](#draw_rect)
  - [draw_circle](#draw_circle)
  - [measure_text](#measure_text)
  - [draw_text](#draw_text)
  - [warm_text](#warm_text)
  - [push_transform](#push_transform)
  - [pop_transform](#pop_transform)
  - [transform_depth](#transform_depth)
  - [current_transform_id](#current_transform_id)
- [ContextConfig](#ContextConfig)
- [DrawImageParams](#DrawImageParams)
- [Event](#Event)
- [Font](#Font)
- [FrameStats](#FrameStats)
- [Gradient](#Gradient)
- [Image](#Image)
- [ImageFill](#ImageFill)
- [PaintData](#PaintData)
- [PaintRecord](#PaintRecord)
- [RectParams](#RectParams)
- [Shadow](#Shadow)
  - [enabled](#enabled)
- [TextMetrics](#TextMetrics)
- [TextParams](#TextParams)
- [Transform](#Transform)

## Constants
```v
const atlas_page_size = 2048
```

Atlas geometry. A page is a 2048x2048 RGBA8 layer in a texture array. Small images are packed directly; large images are split into atlas_tile_size squares so they can still share the same array (and therefore the same draw call) instead of becoming standalone textures.

[[Return to contents]](#Contents)

```v
const atlas_initial_page_count = 1
```

[[Return to contents]](#Contents)

```v
const atlas_max_page_count = 16
```

[[Return to contents]](#Contents)

```v
const atlas_padding = 16
```

[[Return to contents]](#Contents)

```v
const atlas_tile_size = 640
```

640px tiles pack 3x3 into a 2048px page (3 * (640 + 2 * 16) = 2016), giving high utilisation for large images while keeping almost all application images in a single tile. The 16px padding leaves room for content-blur taps to read real neighbouring source pixels without bleeding into another atlas region.

[[Return to contents]](#Contents)

```v
const max_clip_nodes = 1024
```

[[Return to contents]](#Contents)

```v
const max_clip_depth = 32
```

[[Return to contents]](#Contents)

```v
const clip_type_rect = f32(0.0)
```

[[Return to contents]](#Contents)

```v
const clip_type_circle = f32(1.0)
```

[[Return to contents]](#Contents)

```v
const clip_type_empty = f32(2.0)
```

[[Return to contents]](#Contents)

```v
const text_tex_width = 4096
```

[[Return to contents]](#Contents)

```v
const text_band_count = 8
```

Horizontal/vertical band counts stored per glyph. The Slug shader walks the bands that overlap a pixel, which keeps the per-fragment curve loop short.

[[Return to contents]](#Contents)

```v
const gradient_texture_width = 256
```

[[Return to contents]](#Contents)

```v
const max_cached_gradients = 256
```

[[Return to contents]](#Contents)

```v
const max_primitives = 131072
```

[[Return to contents]](#Contents)

```v
const image_kind_none = f32(0.0)
```

[[Return to contents]](#Contents)

```v
const image_kind_atlas = f32(1.0)
```

[[Return to contents]](#Contents)

```v
const no_clip = f32(-1.0) // state[0]: drawn without a clip
```

Sentinels for "nothing here".

[[Return to contents]](#Contents)

```v
const no_transform = f32(-1.0) // state[3]: identity transform
```

[[Return to contents]](#Contents)

```v
const no_paint = f32(-1.0) // paint id slots: packed solid colour / no stroke
```

[[Return to contents]](#Contents)

```v
const max_transforms = 1024 // entries per frame (one per push), not nesting depth
```

[[Return to contents]](#Contents)

```v
const max_transform_depth = 32
```

[[Return to contents]](#Contents)

## conic_gradient
```v
fn conic_gradient(angle f32, stops ...ColorStop) Gradient
```
conic_gradient creates a conic gradient sweeping clockwise. angle is the start angle in degrees measured clockwise from 12 o'clock (top).

[[Return to contents]](#Contents)

## create_gradient_cache
```v
fn create_gradient_cache() GradientCache
```

[[Return to contents]](#Contents)

## hex
```v
fn hex(value u32) Color
```

[[Return to contents]](#Contents)

## hex_str
```v
fn hex_str(s string) !Color
```

[[Return to contents]](#Contents)

## hexa
```v
fn hexa(value u32) Color
```

[[Return to contents]](#Contents)

## hsl
```v
fn hsl(h f32, s f32, l f32) Color
```

[[Return to contents]](#Contents)

## hsla
```v
fn hsla(h f32, s f32, l f32, a f32) Color
```

[[Return to contents]](#Contents)

## linear_gradient
```v
fn linear_gradient(angle f32, stops ...ColorStop) Gradient
```
linear_gradient creates a linear gradient. angle is in degrees clockwise from "up" (CSS convention): 0 goes bottom to top, 90 left to right, 180 top to bottom.

[[Return to contents]](#Contents)

## new_context
```v
fn new_context(cfg ContextConfig) Context
```

[[Return to contents]](#Contents)

## oklab
```v
fn oklab(l f32, a f32, b f32) Color
```

[[Return to contents]](#Contents)

## oklaba
```v
fn oklaba(l f32, a f32, b f32, alpha f32) Color
```

[[Return to contents]](#Contents)

## oklch
```v
fn oklch(l f32, c f32, h f32) Color
```

[[Return to contents]](#Contents)

## oklcha
```v
fn oklcha(l f32, c f32, h f32, alpha f32) Color
```

[[Return to contents]](#Contents)

## radial_gradient
```v
fn radial_gradient(angle f32, stops ...ColorStop) Gradient
```
radial_gradient creates a radial gradient from the centre outwards. angle is accepted for symmetry with the other constructors and ignored.

[[Return to contents]](#Contents)

## rgb
```v
fn rgb(r u8, g u8, b u8) Color
```

[[Return to contents]](#Contents)

## rgba
```v
fn rgba(r f32, g f32, b f32, a f32) Color
```

[[Return to contents]](#Contents)

## stop
```v
fn stop(position f32, color Color) ColorStop
```

[[Return to contents]](#Contents)

## GradientKind.from
```v
fn GradientKind.from[W](input W) !GradientKind
```

from returns the `GradientKind` value of an integer or of a field name, or an error if there is none.

[[Return to contents]](#Contents)

## ImageFit.from
```v
fn ImageFit.from[W](input W) !ImageFit
```

from returns the `ImageFit` value of an integer or of a field name, or an error if there is none.

[[Return to contents]](#Contents)

## PrimitiveKind.from
```v
fn PrimitiveKind.from[W](input W) !PrimitiveKind
```

from returns the `PrimitiveKind` value of an integer or of a field name, or an error if there is none.

[[Return to contents]](#Contents)

## GradientCache
## update_gpu_texture
```v
fn (mut c GradientCache) update_gpu_texture()
```

update_gpu_texture uploads the CPU copy if any row changed. It must run once per frame, before the render pass begins.

[[Return to contents]](#Contents)

## Paint
```v
type Paint = Color | Gradient | ImageFill
```

Paint is anything a shape or a glyph can be filled with. A Color, Gradient or ImageFill can be passed wherever a Paint is expected.

Plain draw_rect / draw_circle / draw_text take a Color directly and skip this type; the *_ex variants take a Paint.

[[Return to contents]](#Contents)

## GradientKind
```v
enum GradientKind {
	linear
	radial
	conic
}
```

[[Return to contents]](#Contents)

## ImageFit
```v
enum ImageFit {
	stretch
	contain
	cover
}
```

[[Return to contents]](#Contents)

## PrimitiveKind
```v
enum PrimitiveKind {
	rectangle
	circle
	image
	shadow_rect
	shadow_circle
	shadow_image
	text
}
```

[[Return to contents]](#Contents)

## AtlasRegion
```v
struct AtlasRegion {
pub:
	x     int
	y     int
	w     int
	h     int
	layer int
}
```

[[Return to contents]](#Contents)

## CircleParams
```v
@[params]
struct CircleParams {
pub:
	blur         f32
	shadow       Shadow
	border_width f32
	border_color Color
}
```

[[Return to contents]](#Contents)

## Color
```v
struct Color {
pub:
	r f32
	g f32
	b f32
	a f32 = 1.0
}
```

Color with components between 0 and 1 (sRGB encoded)

[[Return to contents]](#Contents)

## ColorStop
```v
struct ColorStop {
pub:
	position f32 // 0..1
	color    Color
}
```

[[Return to contents]](#Contents)

## Context
```v
struct Context {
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
```

[[Return to contents]](#Contents)

## run
```v
fn (mut ctx Context) run()
```

[[Return to contents]](#Contents)

## current_clip_id
```v
fn (ctx &Context) current_clip_id() f32
```

current_clip_id returns the clip node every primitive should reference, or no_clip (-1) when drawing is unclipped.

[[Return to contents]](#Contents)

## push_clip_rect
```v
fn (mut ctx Context) push_clip_rect(x f32, y f32, w f32, h f32)
```

push_clip_rect restricts subsequent drawing to an axis-aligned rectangle. Clip rectangles are in the same destination-pixel space as draw calls.

[[Return to contents]](#Contents)

## push_clip_rounded_rect
```v
fn (mut ctx Context) push_clip_rounded_rect(x f32, y f32, w f32, h f32, radius f32)
```

push_clip_rounded_rect restricts subsequent drawing to a rounded rectangle. The radius is clamped by the shader to half the smaller side.

[[Return to contents]](#Contents)

## push_clip_circle
```v
fn (mut ctx Context) push_clip_circle(cx f32, cy f32, r f32)
```

push_clip_circle restricts subsequent drawing to a circle.

[[Return to contents]](#Contents)

## pop_clip
```v
fn (mut ctx Context) pop_clip()
```

pop_clip removes the most recent clip. Popping an empty stack is a no-op so unbalanced UI code cannot crash the renderer.

[[Return to contents]](#Contents)

## reset_clip
```v
fn (mut ctx Context) reset_clip()
```

reset_clip removes every active clip. Clip nodes are kept until the frame ends because primitives emitted earlier in the frame still reference them.

[[Return to contents]](#Contents)

## stats
```v
fn (ctx &Context) stats() FrameStats
```

[[Return to contents]](#Contents)

## primitive_count
```v
fn (ctx &Context) primitive_count() int
```

[[Return to contents]](#Contents)

## user_data
```v
fn (ctx &Context) user_data() voidptr
```

[[Return to contents]](#Contents)

## create_font
```v
fn (mut ctx Context) create_font(path string) !Font
```

create_font loads a TrueType/OpenType font and prepares it for shaping and outline extraction. The same bytes feed both kb_text_shape (shaping) and x.ttf (glyph outlines); neither copy is released until the process exits.

[[Return to contents]](#Contents)

## add_font_fallback
```v
fn (mut ctx Context) add_font_fallback(primary Font, fallback Font)
```

add_font_fallback makes fallback glyphs available when shaping with primary. The fallback is used only when the primary font lacks a glyph.

[[Return to contents]](#Contents)

## create_image
```v
fn (mut ctx Context) create_image(path string) !Image
```

[[Return to contents]](#Contents)

## create_image_from_memory
```v
fn (mut ctx Context) create_image_from_memory(data []u8) !Image
```

[[Return to contents]](#Contents)

## create_image_from_rgba
```v
fn (mut ctx Context) create_image_from_rgba(width int, height int, pixels []u8) !Image
```

[[Return to contents]](#Contents)

## image_size
```v
fn (ctx &Context) image_size(image Image) (int, int)
```

[[Return to contents]](#Contents)

## draw_image
```v
fn (mut ctx Context) draw_image(img Image, x f32, y f32, w f32, h f32, params DrawImageParams)
```

[[Return to contents]](#Contents)

## add_paint
```v
fn (mut ctx Context) add_paint(p PaintRecord) int
```

[[Return to contents]](#Contents)

## add_solid_paint
```v
fn (mut ctx Context) add_solid_paint(c Color) int
```

[[Return to contents]](#Contents)

## draw_shadow_rect
```v
fn (mut ctx Context) draw_shadow_rect(x f32, y f32, w f32, h f32, radius f32, s Shadow)
```

draw_shadow_rect emits a rounded-box silhouette shadow. It does not draw the source rectangle; use draw_rect_with_shadow for shadow + object.

[[Return to contents]](#Contents)

## draw_shadow_circle
```v
fn (mut ctx Context) draw_shadow_circle(cx f32, cy f32, r f32, s Shadow)
```

draw_shadow_circle emits an exact circular silhouette shadow.

[[Return to contents]](#Contents)

## draw_rect
```v
fn (mut ctx Context) draw_rect(x f32, y f32, w f32, h f32, fill Paint, params RectParams)
```

[[Return to contents]](#Contents)

## draw_circle
```v
fn (mut ctx Context) draw_circle(x f32, y f32, r f32, fill Paint, params CircleParams)
```

[[Return to contents]](#Contents)

## measure_text
```v
fn (mut ctx Context) measure_text(text string, size f32, font Font, params TextParams) TextMetrics
```

[[Return to contents]](#Contents)

## draw_text
```v
fn (mut ctx Context) draw_text(text string, x f32, y f32, size f32, font Font, fill Paint, params TextParams)
```

draw_text_ex is draw_text with any Paint: a Color, a Gradient across the whole string, or an ImageFill mapped over the whole string.

[[Return to contents]](#Contents)

## warm_text
```v
fn (mut ctx Context) warm_text(text string, font Font)
```

warm_text shapes the supplied text and packs every glyph outline it uses, without emitting any primitive. This is meant for benchmarks so that the one-off extraction and packing cost is excluded from the measured frames.

[[Return to contents]](#Contents)

## push_transform
```v
fn (mut ctx Context) push_transform(t Transform)
```

push_transform makes `t` the active transform for everything drawn until the matching pop_transform() (or the enclosing restore()).

[[Return to contents]](#Contents)

## pop_transform
```v
fn (mut ctx Context) pop_transform()
```

[[Return to contents]](#Contents)

## transform_depth
```v
fn (ctx &Context) transform_depth() int
```

transform_depth is the current nesting level, including ignored pushes.

[[Return to contents]](#Contents)

## current_transform_id
```v
fn (ctx &Context) current_transform_id() f32
```

current_transform_id is what primitives store in their `transform` slot.

[[Return to contents]](#Contents)

## ContextConfig
```v
struct ContextConfig {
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
```

[[Return to contents]](#Contents)

## DrawImageParams
```v
@[params]
struct DrawImageParams {
pub:
	fit    ImageFit = .stretch
	radius f32
	blur   f32
	shadow Shadow
}
```

[[Return to contents]](#Contents)

## Event
```v
struct Event {

}
```

[[Return to contents]](#Contents)

## Font
```v
struct Font {
pub:
	id           u32
	units_per_em f32
	ascent       f32
	descent      f32
	line_gap     f32
}
```

Font is a handle to a loaded font. Fonts are owned by the Context, like images. The metrics are kept in font units so text can be laid out without touching the font file again.

[[Return to contents]](#Contents)

## FrameStats
```v
struct FrameStats {
pub mut:
	update_time_ms f64 // Time spent in user callback + CPU buffer builds/upload
	render_time_ms f64 // Time spent inside sokol draw calls & commit
	frame_time_ms  f64 // Total frame duration (Delta time)
	fps            f64
}
```

[[Return to contents]](#Contents)

## Gradient
```v
struct Gradient {
pub:
	kind  GradientKind = .linear
	angle f32 // degrees, CSS convention (see linear_gradient and conic_gradient)
	stops []ColorStop
}
```

[[Return to contents]](#Contents)

## Image
```v
struct Image {
pub:
	id     u32
	width  int
	height int
}
```

[[Return to contents]](#Contents)

## ImageFill
```v
struct ImageFill {
pub:
	image   Image
	opacity f32 = 1.0
}
```

ImageFill paints a shape or text with an image, stretched over the quad of the thing being drawn (for text, over the whole string).

Only the image's first atlas tile is used. Images up to 640 px on a side are a single tile; larger images show their top-left 640 px.

[[Return to contents]](#Contents)

## PaintData
```v
struct PaintData {
pub mut:
	v [4]f32
}
```

PaintData is one vec4 stored in an SSBO. Two parallel arrays form a paint table entry (see PaintRecord).

[[Return to contents]](#Contents)

## PaintRecord
```v
struct PaintRecord {
pub mut:
	data  [4]f32
	data2 [4]f32
}
```

PaintRecord is one paint table entry. data and data2 are written to two parallel storage buffers:

data:  solid    (r, g, b, a)        a >= 0 gradient (row, angle_rad, 0, -mode)  mode 1 linear, 2 radial, 3 conic image    (layer, kind, opacity, -4) data2: image    (u0, v0, u1, v1)

[[Return to contents]](#Contents)

## RectParams
```v
@[params]
struct RectParams {
pub:
	radius       f32
	blur         f32
	shadow       Shadow
	border_width f32
	border_color Color
}
```

DrawShapeParams carries optional effects. The plain draw_rect/draw_circle calls behave exactly like an empty params struct.

[[Return to contents]](#Contents)

## Shadow
```v
struct Shadow {
pub:
	offset_x f32
	offset_y f32
	blur     f32
	spread   f32
	color    Color = Color{
		a: 0
	}
}
```

[[Return to contents]](#Contents)

## enabled
```v
fn (s Shadow) enabled() bool
```

[[Return to contents]](#Contents)

## TextMetrics
```v
struct TextMetrics {
pub:
	width       f32
	height      f32
	ascent      f32
	descent     f32
	line_height f32
	lines       int
}
```

[[Return to contents]](#Contents)

## TextParams
```v
@[params]
struct TextParams {
pub:
	// line_height is the distance between baselines in logical pixels. Zero
	// uses the font's ascent - descent + line gap at the requested size.
	line_height f32
	// stroke_width adds an outline behind the fill (dilated-quad approximation).
	stroke_width f32
	stroke_color Color
}
```

[[Return to contents]](#Contents)

## Transform
```v
struct Transform {
pub:
	translate_x f32
	translate_y f32
	rotate      f32 // radians
	scale       f32 = 1.0 // uniform factor, multiplied with scale_x / scale_y
	scale_x     f32 = 1.0
	scale_y     f32 = 1.0
	pivot_x     f32
	pivot_y     f32
}
```

Transform describes one 2D transform. All fields are optional.

p' = R(rotate) * S(scale) * (p - pivot) + pivot + translate

i.e. scale and rotate happen around (pivot_x, pivot_y), then everything is moved by (translate_x, translate_y). All coordinates are in the parent's space. Positive `rotate` is clockwise on screen (y points down).

ctx.push_transform(translate_x: 54, translate_y: 654, rotate: a) ctx.push_transform(rotate: a, pivot_x: cx, pivot_y: cy) ctx.push_transform(scale: 1.2, pivot_x: cx, pivot_y: cy)

Nested pushes compose: the child is applied first, then the parent.

[[Return to contents]](#Contents)

#### Powered by vdoc. Generated on: 28 Dec 2026 12:37:53
