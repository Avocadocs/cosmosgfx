module cosmosgfx

// shaper.v: a small V wrapper over kb_text_shape.
//
// A Shaper owns one kb shape context and the fonts pushed into it. The first
// font pushed is the primary font (slot 0); later fonts are fallbacks. Text is
// shaped line by line into ShapedGlyphs, which carry the slot of the font that
// supplied each glyph. font.v maps slots back to cosmosgfx fonts.

// Feature tags, as kb expects them: four ASCII bytes packed little-endian.
const tag_liga = u32(`l`) | (u32(`i`) << 8) | (u32(`g`) << 16) | (u32(`a`) << 24)
const tag_calt = u32(`c`) | (u32(`a`) << 8) | (u32(`l`) << 16) | (u32(`t`) << 24)
const tag_ccmp = u32(`c`) | (u32(`c`) << 8) | (u32(`m`) << 16) | (u32(`p`) << 24)

// kbts_shape_context_flags: KBTS_SHAPE_CONTEXT_FLAG_FONT_PRIORITY_BOTTOM_TO_TOP.
// With it, fonts pushed EARLIER win over fonts pushed later, so the primary font
// is used whenever it has the glyph and fallbacks are only used when it does
// not. kb's default is the opposite. Set this to 0 to restore the default.
const shaper_font_priority_bottom_to_top = 1

// ShapedGlyph is one positioned glyph, in font units.
struct ShapedGlyph {
	glyph_id  u16
	font_slot int // 0 = primary font, 1.. = fallbacks in push order
	advance_x f32
	advance_y f32
	offset_x  f32
	offset_y  f32
}

struct Shaper {
mut:
	ctx   &C.kbts_shape_context = unsafe { nil }
	fonts []&C.kbts_font
	// kb keeps raw pointers into the font data, so the Shaper holds a reference
	// to every blob it was given.
	blobs [][]u8
}

fn new_shaper() !Shaper {
	ctx := C.kbts_CreateShapeContext2(unsafe { nil }, unsafe { nil },
		shaper_font_priority_bottom_to_top)
	if ctx == unsafe { nil } {
		return error('cosmosgfx: could not create a text shaping context')
	}
	return Shaper{
		ctx: ctx
	}
}

// push_font adds a font (TrueType/OpenType file contents) and returns its slot.
fn (mut s Shaper) push_font(data []u8) !int {
	font := C.kbts_ShapePushFontFromMemory(s.ctx, data.data, data.len, 0)
	if font == unsafe { nil } {
		return error('cosmosgfx: could not load a font for shaping')
	}
	s.fonts << font
	s.blobs << data
	return s.fonts.len - 1
}

// shape lays out one line of UTF-8 text with ligatures, contextual alternates
// and glyph composition enabled.
fn (mut s Shaper) shape(text string) []ShapedGlyph {
	if s.ctx == unsafe { nil } || text.len == 0 {
		return []ShapedGlyph{}
	}

	// Each pass pushes its own feature overrides and pops them immediately, so
	// the feature stack stays bounded and nothing leaks between strings.
	C.kbts_ShapeBegin(s.ctx, 0, 0)
	C.kbts_ShapePushFeature(s.ctx, tag_liga, 1)
	C.kbts_ShapePushFeature(s.ctx, tag_calt, 1)
	C.kbts_ShapePushFeature(s.ctx, tag_ccmp, 1)
	C.kbts_ShapeUtf8(s.ctx, &u8(text.str), text.len, 0)
	C.kbts_ShapePopFeature(s.ctx, tag_ccmp)
	C.kbts_ShapePopFeature(s.ctx, tag_calt)
	C.kbts_ShapePopFeature(s.ctx, tag_liga)
	C.kbts_ShapeEnd(s.ctx)

	mut glyphs := []ShapedGlyph{cap: text.len}
	mut run := C.kbts_run{}
	for C.kbts_ShapeRun(s.ctx, &run) != 0 {
		slot := s.slot_of(run.Font)
		mut glyph := &C.kbts_glyph{}
		for C.kbts_GlyphIteratorNext(&run.Glyphs, &glyph) != 0 {
			glyphs << ShapedGlyph{
				glyph_id:  glyph.Id
				font_slot: slot
				advance_x: f32(glyph.AdvanceX)
				advance_y: f32(glyph.AdvanceY)
				offset_x:  f32(glyph.OffsetX)
				offset_y:  f32(glyph.OffsetY)
			}
		}
	}
	return glyphs
}

// slot_of maps the font pointer kb reports for a run back to its push order.
fn (s &Shaper) slot_of(font &C.kbts_font) int {
	for i, f in s.fonts {
		if f == font {
			return i
		}
	}
	return 0
}

// free destroys the shaping context. It is safe to call more than once.
fn (mut s Shaper) free() {
	if s.ctx != unsafe { nil } {
		C.kbts_DestroyShapeContext(s.ctx)
		s.ctx = unsafe { nil }
	}
	s.fonts.clear()
	s.blobs.clear()
}
