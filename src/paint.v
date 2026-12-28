module cosmosgfx

import math

// paint.v: what shapes and text can be filled with, and how a fill reaches the GPU.
//
//   Paint          Color | Gradient | ImageFill: the public type
//   PaintRecord    one entry of the GPU paint table (what the shader reads)
//   ResolvedFill   what a primitive actually stores (primitive.v)
//
// A plain Color is packed straight into the primitive instance and needs no
// paint record. A gradient or an image fill adds one record to the paint table,
// and the primitive stores its id. Gradient colour rows live in gradient.v.

// Paint is anything a shape or a glyph can be filled with. A Color, Gradient
// or ImageFill can be passed wherever a Paint is expected.
//
// Plain draw_rect / draw_circle / draw_text take a Color directly and skip this
// type; the *_ex variants take a Paint.
pub type Paint = Color | Gradient | ImageFill

// ImageFill paints a shape or text with an image, stretched over the quad of
// the thing being drawn (for text, over the whole string).
//
// Only the image's first atlas tile is used. Images up to 640 px on a side are
// a single tile; larger images show their top-left 640 px.
pub struct ImageFill {
pub:
	image   Image
	opacity f32 = 1.0
}

// PaintData is one vec4 stored in an SSBO. Two parallel arrays form a paint
// table entry (see PaintRecord).
pub struct PaintData {
pub mut:
	v [4]f32
}

// PaintRecord is one paint table entry. data and data2 are written to two
// parallel storage buffers:
//
//   data:  solid    (r, g, b, a)        a >= 0
//          gradient (row, angle_rad, 0, -mode)  mode 1 linear, 2 radial, 3 conic
//          image    (layer, kind, opacity, -4)
//   data2: image    (u0, v0, u1, v1)
pub struct PaintRecord {
pub mut:
	data  [4]f32
	data2 [4]f32
}

fn solid_paint(c Color) PaintRecord {
	return PaintRecord{
		data: [c.r, c.g, c.b, c.a]!
	}
}

fn gradient_paint(cache_row u16, kind GradientKind, angle f32) PaintRecord {
	marker := match kind {
		.linear { f32(-1.0) }
		.radial { f32(-2.0) }
		.conic { f32(-3.0) }
	}
	return PaintRecord{
		data: [f32(cache_row), angle * (f32(math.pi) / 180.0), 0.0, marker]!
	}
}

fn image_paint(atlas_layer int, kind f32, opacity f32, uv [4]f32) PaintRecord {
	return PaintRecord{
		data:  [f32(atlas_layer), kind, opacity, f32(-4.0)]!
		data2: uv
	}
}

pub fn (mut ctx Context) add_paint(p PaintRecord) int {
	id := ctx.frame.paints.len
	ctx.frame.paints << PaintData{
		v: p.data
	}
	ctx.frame.paints2 << PaintData{
		v: p.data2
	}
	return id
}

pub fn (mut ctx Context) add_solid_paint(c Color) int {
	return ctx.add_paint(solid_paint(c))
}

// resolve_fill reduces a Paint to what a primitive can store. This is the one
// place that decides between a packed colour and a paint table entry.
fn (mut ctx Context) resolve_fill(fill Paint) ResolvedFill {
	return match fill {
		Color {
			solid_fill(fill)
		}
		Gradient {
			row := ctx.gradients.get(fill)
			ResolvedFill{
				paint_id: ctx.add_paint(gradient_paint(row, fill.kind, fill.angle))
			}
		}
		ImageFill {
			ctx.resolve_image_fill(fill)
		}
	}
}

fn (mut ctx Context) resolve_image_fill(fill ImageFill) ResolvedFill {
	resource := ctx.images.get(fill.image.id)
	if resource.tiles.len == 0 {
		return ResolvedFill{
			color: Color{
				a: 0
			}
		}
	}
	tile := resource.tiles[0]
	uv := [tile.uv.u0, tile.uv.v0, tile.uv.u1, tile.uv.v1]!
	return ResolvedFill{
		paint_id: ctx.add_paint(image_paint(tile.layer, image_kind_atlas, fill.opacity, uv))
	}
}
