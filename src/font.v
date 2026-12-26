module cosmosgfx

import os
import hash.fnv1a
import x.ttf

// font.v: font loading, the per-font shaping cache, fallback fonts and glyph
// outline access. Layout and drawing live in text.v; outline math in
// outline.v; the GPU glyph cache in glyph_cache.v.

const text_shape_cache_limit = 8192

// Font is a handle to a loaded font. Fonts are owned by the Context, like
// images. The metrics are kept in font units so text can be laid out without
// touching the font file again.
pub struct Font {
pub:
	id           u32
	units_per_em f32
	ascent       f32
	descent      f32
	line_gap     f32
}

struct CachedShapedLine {
mut:
	text   string
	glyphs []ShapedGlyph
}

struct FontResource {
mut:
	id    u32
	bytes []u8
	face  ttf.TTF_File

	shaper Shaper

	units_per_em f32
	ascent       f32
	descent      f32
	line_gap     f32

	shape_cache  map[u64]int
	shaped_lines []CachedShapedLine

	// fallback_ids is what the user asked for. slot_font_ids is what the shaper
	// actually holds: slot 0 is this font, later slots are the fallbacks that
	// loaded successfully, in push order. ShapedGlyph.font_slot indexes it.
	fallback_ids  []u32
	slot_font_ids []u32
}

// create_font loads a TrueType/OpenType font and prepares it for shaping and
// outline extraction. The same bytes feed both kb_text_shape (shaping) and
// x.ttf (glyph outlines); neither copy is released until the process exits.
pub fn (mut ctx Context) create_font(path string) !Font {
	bytes := os.read_bytes(path)!
	mut face := ttf.TTF_File{}
	face.buf = bytes
	face.init()

	if face.units_per_em == 0 {
		return error('cosmosgfx: font ${path} has no units_per_em')
	}

	mut shaper := new_shaper()!
	shaper.push_font(bytes) or {
		shaper.free()
		return error('cosmosgfx: could not load font ${path} for shaping')
	}

	font := Font{
		id:           u32(ctx.fonts.len)
		units_per_em: f32(face.units_per_em)
		ascent:       f32(face.ascent)
		descent:      f32(face.descent)
		line_gap:     f32(face.line_gap)
	}

	ctx.fonts << FontResource{
		id:            font.id
		bytes:         bytes
		face:          face
		shaper:        shaper
		units_per_em:  f32(face.units_per_em)
		ascent:        f32(face.ascent)
		descent:       f32(face.descent)
		line_gap:      f32(face.line_gap)
		shape_cache:   map[u64]int{}
		slot_font_ids: [font.id]
	}

	return font
}

// shape_line shapes one line, caching the result by text. The cache is cleared
// wholesale when it reaches text_shape_cache_limit lines.
fn (mut f FontResource) shape_line(text string) []ShapedGlyph {
	hash := fnv1a.sum64_string(text)
	if idx := f.shape_cache[hash] {
		if idx >= 0 && idx < f.shaped_lines.len && f.shaped_lines[idx].text == text {
			return f.shaped_lines[idx].glyphs
		}
	}

	glyphs := f.shaper.shape(text)

	if f.shaped_lines.len >= text_shape_cache_limit {
		f.shape_cache.clear()
		f.shaped_lines.clear()
	}

	idx := f.shaped_lines.len
	f.shaped_lines << CachedShapedLine{
		text:   text
		glyphs: glyphs
	}
	f.shape_cache[hash] = idx
	return f.shaped_lines[idx].glyphs
}

fn (mut f FontResource) outline(glyph_id u16) TextOutline {
	g := f.face.read_glyph(glyph_id)
	return extract_text_outline(g.points, g.contour_ends)
}

// glyph_font returns the id of the font that supplied a shaped glyph: slot 0 is
// the primary font, later slots are its fallbacks.
fn (ctx &Context) glyph_font(primary int, slot int) int {
	ids := ctx.fonts[primary].slot_font_ids
	if slot > 0 && slot < ids.len {
		return int(ids[slot])
	}
	return primary
}

// font_px_scale converts font units to pixels for a font, falling back to
// default_scale for an unknown font. Fallbacks can have a different
// units_per_em than the primary, so each glyph is scaled by its own font.
fn (ctx &Context) font_px_scale(font_id int, size f32, default_scale f32) f32 {
	if font_id < ctx.fonts.len && ctx.fonts[font_id].units_per_em > 0 {
		return size / ctx.fonts[font_id].units_per_em
	}
	return default_scale
}

// add_font_fallback makes fallback glyphs available when shaping with primary.
// The fallback is used only when the primary font lacks a glyph.
pub fn (mut ctx Context) add_font_fallback(primary Font, fallback Font) {
	if int(primary.id) >= ctx.fonts.len || int(fallback.id) >= ctx.fonts.len {
		return
	}
	if primary.id == fallback.id {
		return
	}
	for fid in ctx.fonts[int(primary.id)].fallback_ids {
		if fid == fallback.id {
			return
		}
	}
	ctx.fonts[int(primary.id)].fallback_ids << fallback.id
	ctx.rebuild_shaper(primary.id)
}

// rebuild_shaper creates a fresh shaper holding the primary font followed by
// its fallbacks, then swaps it in and drops the shaping cache.
fn (mut ctx Context) rebuild_shaper(primary_id u32) {
	primary := int(primary_id)
	fallback_ids := ctx.fonts[primary].fallback_ids.clone()

	mut shaper := new_shaper() or {
		eprintln(err.msg())
		return
	}
	shaper.push_font(ctx.fonts[primary].bytes) or {
		eprintln(err.msg())
		shaper.free()
		return
	}

	mut slots := [primary_id]
	for fid in fallback_ids {
		if int(fid) >= ctx.fonts.len {
			continue
		}
		shaper.push_font(ctx.fonts[int(fid)].bytes) or { continue }
		slots << fid
	}

	ctx.fonts[primary].shaper.free()
	ctx.fonts[primary].shaper = shaper
	ctx.fonts[primary].slot_font_ids = slots
	ctx.fonts[primary].shape_cache.clear()
	ctx.fonts[primary].shaped_lines.clear()
}
