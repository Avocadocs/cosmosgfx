module cosmosgfx

// shaper.c.v: the raw C interface to kb_text_shape. It replaces kbts.c.v.
//
// Only what shaper.v calls is declared here (about a dozen functions); the full
// header stays in kb/. Struct declarations list just the fields that V reads,
// using the exact C field names. Nothing outside shaper.v writes `C.`, and no
// kbts type or enum is exported into the cosmosgfx namespace any more.

#flag -I @VMODROOT/src/thirdparty

#define KB_TEXT_SHAPE_IMPLEMENTATION
#include "kb_text_shape.h"

struct C.kbts_shape_context {}

@[typedef]
struct C.kbts_font {}

@[typedef]
struct C.kbts_glyph_iterator {}

@[typedef]
struct C.kbts_glyph {
	Id       u16
	OffsetX  i32
	OffsetY  i32
	AdvanceX i32
	AdvanceY i32
}

@[typedef]
struct C.kbts_run {
	Font   &C.kbts_font
	Glyphs C.kbts_glyph_iterator
}

fn C.kbts_CreateShapeContext2(allocator voidptr, allocator_data voidptr, flags int) &C.kbts_shape_context
fn C.kbts_DestroyShapeContext(context &C.kbts_shape_context)

fn C.kbts_ShapePushFontFromMemory(context &C.kbts_shape_context, memory voidptr, size int, font_index int) &C.kbts_font

fn C.kbts_ShapeBegin(context &C.kbts_shape_context, paragraph_direction int, language int)
fn C.kbts_ShapeEnd(context &C.kbts_shape_context)
fn C.kbts_ShapePushFeature(context &C.kbts_shape_context, tag u32, value int)
fn C.kbts_ShapePopFeature(context &C.kbts_shape_context, tag u32) int
fn C.kbts_ShapeUtf8(context &C.kbts_shape_context, utf8 &u8, length int, user_id_generation_mode int)
fn C.kbts_ShapeRun(context &C.kbts_shape_context, run &C.kbts_run) int

fn C.kbts_GlyphIteratorNext(it &C.kbts_glyph_iterator, glyph &&C.kbts_glyph) int
