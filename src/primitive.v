module cosmosgfx

import math

pub const max_primitives = 131072

pub enum PrimitiveKind {
	rectangle
	circle
	image
	shadow_rect
	shadow_circle
	shadow_image
	text
}

fn (k PrimitiveKind) code() f32 {
	return f32(int(k))
}

pub const image_kind_none = f32(0.0)
pub const image_kind_atlas = f32(1.0)

// Sentinels for "nothing here".
pub const no_clip = f32(-1.0) // state[0]: drawn without a clip
pub const no_transform = f32(-1.0) // state[3]: identity transform
pub const no_paint = f32(-1.0) // paint id slots: packed solid colour / no stroke

@[packed]
struct Primitive {
	bounds [4]f32
	uv     [4]f32
	params [4]f32
	data   [4]f32
	state  [4]f32
}

fn (p Primitive) kind() PrimitiveKind {
	return unsafe { PrimitiveKind(int(p.params[0] + 0.5)) }
}

fn (p Primitive) x() f32 {
	return p.bounds[0]
}

fn (p Primitive) y() f32 {
	return p.bounds[1]
}

fn (p Primitive) w() f32 {
	return p.bounds[2]
}

fn (p Primitive) h() f32 {
	return p.bounds[3]
}

fn (p Primitive) clip() f32 {
	return p.state[0]
}

fn (p Primitive) blur() f32 {
	return p.state[1]
}

fn (p Primitive) flags() f32 {
	return p.state[2]
}

fn (p Primitive) transform() f32 {
	return p.state[3]
}

struct ResolvedFill {
	color    Color
	paint_id int = -1
}

fn solid_fill(c Color) ResolvedFill {
	return ResolvedFill{
		color: c
	}
}

fn fill_quad(kind PrimitiveKind, x f32, y f32, w f32, h f32, radius f32, fill ResolvedFill, blur f32) Primitive {
	painted := fill.paint_id >= 0
	alpha := if painted { f32(1.0) } else { f32(fill.color.a) }
	paint := if painted { f32(fill.paint_id) } else { no_paint }
	r := if painted { f32(0.0) } else { f32(fill.color.r) }
	g := if painted { f32(0.0) } else { f32(fill.color.g) }
	b := if painted { f32(0.0) } else { f32(fill.color.b) }
	return Primitive{
		bounds: [x, y, w, h]!
		uv:     [f32(0.0), f32(0.0), f32(1.0), f32(1.0)]!
		params: [kind.code(), radius, alpha, paint]!
		data:   [no_paint, r, g, b]!
		state:  [no_clip, blur, f32(0.0), no_transform]!
	}
}

// new_rect_primitive is a rounded rectangle.
fn new_rect_primitive(x f32, y f32, w f32, h f32, radius f32, fill ResolvedFill, blur f32) Primitive {
	return fill_quad(.rectangle, x, y, w, h, radius, fill, blur)
}

// new_circle_primitive takes the circle's centre and radius and expands to the
// enclosing quad.
fn new_circle_primitive(cx f32, cy f32, r f32, fill ResolvedFill, blur f32) Primitive {
	return fill_quad(.circle, cx - r, cy - r, r * 2.0, r * 2.0, 0.0, fill, blur)
}

// ImageTileArgs describes one atlas tile of an image. offset_* is the tile
// centre relative to the centre of the whole fitted image, and full_* is the
// size of the whole fitted image, so every tile can evaluate the rounded
// rectangle SDF of the complete image.
struct ImageTileArgs {
	x        f32
	y        f32
	w        f32
	h        f32
	uv       ImageUV
	radius   f32
	offset_x f32
	offset_y f32
	full_w   f32
	full_h   f32
	layer    int
	blur     f32
}

fn new_image_tile_primitive(t ImageTileArgs) Primitive {
	return Primitive{
		bounds: [t.x, t.y, t.w, t.h]!
		uv:     [t.uv.u0, t.uv.v0, t.uv.u1, t.uv.v1]!
		params: [PrimitiveKind.image.code(), t.radius, t.offset_x, t.offset_y]!
		data:   [t.full_w, f32(t.layer), image_kind_atlas, t.full_h]!
		state:  [no_clip, t.blur, f32(0.0), no_transform]!
	}
}

// new_shadow_primitive turns an expanded ShadowGeometry into an instance.
// kind is .shadow_rect, .shadow_circle or .shadow_image.
fn new_shadow_primitive(g ShadowGeometry, kind PrimitiveKind, s Shadow) Primitive {
	cr, cg, cb, ca := s.color.r, s.color.g, s.color.b, s.color.a
	return Primitive{
		bounds: [g.x, g.y, g.w, g.h]!
		uv:     [cr, cg, cb, ca]!
		params: [kind.code(), g.radius, f32(0.0), f32(0.0)]!
		data:   [g.half_w, g.half_h, f32(0.0), f32(0.0)]!
		state:  [no_clip, s.blur, f32(0.0), no_transform]!
	}
}

// packed_loc / packed_band_max store two 16-bit ints in the bits of one f32.
// The fragment shader reads them back with floatBitsToUint.
fn (gd GlyphData) packed_loc() f32 {
	return math.f32_from_bits(u32(gd.band_loc_y) << 16 | u32(gd.band_loc_x))
}

fn (gd GlyphData) packed_band_max() f32 {
	return math.f32_from_bits(u32(gd.band_max_y) << 16 | u32(gd.band_max_x))
}

// new_glyph_primitive is one Slug glyph quad at destination (x, y, w, h).
// alpha multiplies the paint's alpha. Stroke passes reuse this with the stroke
// paint id as `paint_id`.
fn new_glyph_primitive(gd GlyphData, x f32, y f32, w f32, h f32, paint_id int, alpha f32) Primitive {
	return Primitive{
		bounds: [x, y, w, h]!
		uv:     [gd.bounds.x_min, gd.bounds.y_min, gd.bounds.x_max, gd.bounds.y_max]!
		params: [PrimitiveKind.text.code(), gd.band_scale_x, gd.band_scale_y, alpha]!
		data:   [gd.band_offset_x, gd.band_offset_y, gd.packed_loc(), gd.packed_band_max()]!
		state:  [no_clip, f32(paint_id), no_paint, no_transform]!
	}
}

// ---------------------------------------------------------------------------
// Emission
// ---------------------------------------------------------------------------

// emit appends a primitive to the frame. It stamps the clip and transform that
// are active right now, using the primitive's own bounds for the clip
// containment fast path. All drawing code goes through here.
fn (mut ctx Context) emit(p Primitive) {
	if ctx.frame.instances.len >= max_primitives {
		panic('cosmosgfx: primitive limit exceeded (${max_primitives})')
	}
	ctx.frame.instances << Primitive{
		...p
		state: [
			ctx.clip_id_for_rect(p.bounds[0], p.bounds[1], p.bounds[2], p.bounds[3]),
			p.state[1],
			p.state[2],
			ctx.current_transform_id(),
		]!
	}
}
