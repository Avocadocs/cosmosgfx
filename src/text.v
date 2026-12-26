module cosmosgfx

// text.v: text layout, measuring and drawing.
//
// Text is rendered as vector glyphs: every visible glyph contributes one
// instance to the same instanced pipeline as shapes and images, keeping
// painter's order, clipping and the single draw call intact. The pieces live in
// separate files:
//
//   shaper.v / font.v    shaping, fonts, fallbacks
//   outline.v            glyph outlines and Slug band building (pure math)
//   glyph_cache.v        the GPU curve/band textures
//
// draw_text does three things: place every visible glyph (layout_text), resolve
// the fill once, then emit the instances.

pub struct TextMetrics {
pub:
	width       f32
	height      f32
	ascent      f32
	descent     f32
	line_height f32
	lines       int
}

@[params]
pub struct TextParams {
pub:
	// line_height is the distance between baselines in logical pixels. Zero
	// uses the font's ascent - descent + line gap at the requested size.
	line_height f32
	// stroke_width adds an outline behind the fill (dilated-quad approximation).
	stroke_width f32
	stroke_color Color
}

// PlacedGlyph is a visible glyph with its final destination quad.
// glyph_index points into ctx.glyph_store.glyphs.
struct PlacedGlyph {
	glyph_index int
	x           f32
	y           f32
	w           f32
	h           f32
}

// ---------------------------------------------------------------------------
// Metrics
// ---------------------------------------------------------------------------

fn text_line_height(font Font, size f32, line_height f32) f32 {
	if line_height > 0.0 {
		return line_height
	}
	return (font.ascent - font.descent + font.line_gap) * (size / font.units_per_em)
}

fn text_ascent(font Font, size f32) f32 {
	return font.ascent * (size / font.units_per_em)
}

fn text_split_lines(text string) []string {
	if text.len == 0 {
		return []string{}
	}
	return text.split_into_lines()
}

// line_advance_px is the width of one line in pixels.
fn (mut ctx Context) line_advance_px(font_id int, text string, size f32) f32 {
	glyphs := ctx.fonts[font_id].shape_line(text)
	default_scale := size / ctx.fonts[font_id].units_per_em
	mut advance := f32(0)
	for g in glyphs {
		gfont := ctx.glyph_font(font_id, g.font_slot)
		advance += g.advance_x * ctx.font_px_scale(gfont, size, default_scale)
	}
	return advance
}

pub fn (mut ctx Context) measure_text(text string, size f32, font Font, params TextParams) TextMetrics {
	lines := text_split_lines(text)
	scale := size / font.units_per_em
	line_height := text_line_height(font, size, params.line_height)
	if lines.len == 0 || int(font.id) >= ctx.fonts.len || size <= 0.0 {
		return TextMetrics{
			line_height: line_height
			ascent:      text_ascent(font, size)
			descent:     font.descent * scale
		}
	}

	font_id := int(font.id)
	mut widest := f32(0)
	for line in lines {
		w := ctx.line_advance_px(font_id, line, size)
		if w > widest {
			widest = w
		}
	}

	return TextMetrics{
		width:       widest
		height:      f32(lines.len) * line_height
		ascent:      text_ascent(font, size)
		descent:     font.descent * scale
		line_height: line_height
		lines:       lines.len
	}
}

// ---------------------------------------------------------------------------
// Layout
// ---------------------------------------------------------------------------

// layout_text shapes every line and fills ctx.text_scratch with the visible
// glyphs (those with a non-empty outline and quad). Glyphs without an outline,
// such as spaces, only advance the pen. The scratch buffer is reused between
// calls, so drawing text does not allocate per call.
fn (mut ctx Context) layout_text(lines []string, x f32, y f32, size f32, font Font, line_height f32) {
	ctx.text_scratch.clear()

	font_id := int(font.id)
	scale := size / font.units_per_em
	ascent := text_ascent(font, size)

	for li, line in lines {
		if line.len == 0 {
			continue
		}
		baseline := y + ascent + f32(li) * line_height
		glyphs := ctx.fonts[font_id].shape_line(line)
		mut pen_x := f32(0)

		for g in glyphs {
			gfont := ctx.glyph_font(font_id, g.font_slot)
			gscale := ctx.font_px_scale(gfont, size, scale)
			gi := ctx.glyph_index(gfont, g.glyph_id) or {
				pen_x += g.advance_x * gscale
				continue
			}
			gd := ctx.glyph_store.glyphs[gi]

			w := (gd.bounds.x_max - gd.bounds.x_min) * gscale
			h := (gd.bounds.y_max - gd.bounds.y_min) * gscale
			if w > 0.0 && h > 0.0 {
				ctx.text_scratch << PlacedGlyph{
					glyph_index: gi
					x:           x + pen_x + (g.offset_x + gd.bounds.x_min) * gscale
					// Font space is Y-up, destination space is Y-down.
					y:           baseline - (g.offset_y + gd.bounds.y_max) * gscale
					w:           w
					h:           h
				}
			}
			pen_x += g.advance_x * gscale
		}
	}
}

// placed_bounds is the bounding box of everything in text_scratch. Image fills
// use it to map each glyph to the slice of the image underneath it.
fn (ctx &Context) placed_bounds() (f32, f32, f32, f32) {
	mut min_x := f32(1e30)
	mut min_y := f32(1e30)
	mut max_x := f32(-1e30)
	mut max_y := f32(-1e30)
	for pg in ctx.text_scratch {
		if pg.x < min_x {
			min_x = pg.x
		}
		if pg.y < min_y {
			min_y = pg.y
		}
		if pg.x + pg.w > max_x {
			max_x = pg.x + pg.w
		}
		if pg.y + pg.h > max_y {
			max_y = pg.y + pg.h
		}
	}
	if max_x <= min_x {
		max_x = min_x + 1
	}
	if max_y <= min_y {
		max_y = min_y + 1
	}
	return min_x, min_y, max_x, max_y
}

// ---------------------------------------------------------------------------
// Fill
// ---------------------------------------------------------------------------

enum TextFillMode {
	solid
	gradient
	image
}

// TextFill is a Paint unpacked into plain fields, so the solid-colour path
// (draw_text) can build one without ever creating a sum type value.
struct TextFill {
	mode     TextFillMode
	color    Color
	gradient Gradient
	image    ImageFill
}

fn text_fill_from_paint(fill Paint) TextFill {
	return match fill {
		Color {
			TextFill{
				mode:  .solid
				color: fill
			}
		}
		Gradient {
			TextFill{
				mode:     .gradient
				gradient: fill
			}
		}
		ImageFill {
			TextFill{
				mode:  .image
				image: fill
			}
		}
	}
}

// ---------------------------------------------------------------------------
// Drawing
// ---------------------------------------------------------------------------

// stroke_offsets are the eight directions the outline copies are shifted in:
// left, right, up, down, then the four diagonals. Returned as x, y pairs.
fn stroke_offsets(sw f32) [16]f32 {
	d := sw * 0.707
	return [f32(-sw), f32(0.0), f32(sw), f32(0.0), f32(0.0), f32(-sw), f32(0.0), f32(sw), f32(-d),
		f32(-d), f32(d), f32(-d), f32(-d), f32(d), f32(d), f32(d)]!
}

// draw_text renders text with its first line box starting at (x, y), filled
// with a flat colour. Explicit newlines start new lines; line_height is the
// baseline-to-baseline distance. The call emits one instance per visible glyph
// in painter's order, so text is clipped and depth-ordered exactly like every
// other primitive.
pub fn (mut ctx Context) draw_text(text string, x f32, y f32, size f32, font Font, color Color, params TextParams) {
	ctx.draw_text_filled(text, x, y, size, font, TextFill{
		mode:  .solid
		color: color
	}, params)
}

// draw_text_ex is draw_text with any Paint: a Color, a Gradient across the whole
// string, or an ImageFill mapped over the whole string.
pub fn (mut ctx Context) draw_text_ex(text string, x f32, y f32, size f32, font Font, fill Paint, params TextParams) {
	ctx.draw_text_filled(text, x, y, size, font, text_fill_from_paint(fill), params)
}

fn (mut ctx Context) draw_text_filled(text string, x f32, y f32, size f32, font Font, fill TextFill, params TextParams) {
	if text.len == 0 || size <= 0.0 || int(font.id) >= ctx.fonts.len {
		return
	}
	if fill.mode == .solid && fill.color.a == 0 && params.stroke_width <= 0 {
		return
	}

	lines := text_split_lines(text)
	if lines.len == 0 {
		return
	}

	// 1. Place the glyphs. Nothing visible means nothing to emit, and no paint
	//    records are created for it.
	ctx.layout_text(lines, x, y, size, font, text_line_height(font, size, params.line_height))
	if ctx.text_scratch.len == 0 {
		return
	}

	// 2. Resolve paints once per string. Only an image fill needs one paint per
	//    glyph, because every glyph samples a different part of the image.
	mut stroke_paint_id := -1
	if params.stroke_width > 0.0 && params.stroke_color.a > 0 {
		stroke_paint_id = ctx.add_solid_paint(params.stroke_color)
	}

	mut fill_paint_id := -1
	mut image_tile := ImageTile{}
	mut use_image := false
	match fill.mode {
		.solid {
			fill_paint_id = ctx.add_solid_paint(fill.color)
		}
		.gradient {
			row := ctx.gradients.get(fill.gradient)
			fill_paint_id = ctx.add_paint(gradient_paint(row, fill.gradient.kind))
		}
		.image {
			resource := ctx.images.get(fill.image.image.id)
			if resource.tiles.len > 0 {
				image_tile = resource.tiles[0]
				use_image = true
			} else {
				fill_paint_id = ctx.add_solid_paint(Color{
					a: 0
				})
			}
		}
	}

	mut min_x := f32(0)
	mut min_y := f32(0)
	mut max_x := f32(1)
	mut max_y := f32(1)
	if use_image {
		min_x, min_y, max_x, max_y = ctx.placed_bounds()
	}

	offsets := stroke_offsets(params.stroke_width)

	// 3. Emit. For each glyph the stroke copies go first (behind), then the fill.
	for pg in ctx.text_scratch {
		gd := ctx.glyph_store.glyphs[pg.glyph_index]

		mut paint_id := fill_paint_id
		if use_image {
			t := image_tile
			gu0 := (pg.x - min_x) / (max_x - min_x)
			gv0 := (pg.y - min_y) / (max_y - min_y)
			gu1 := (pg.x + pg.w - min_x) / (max_x - min_x)
			gv1 := (pg.y + pg.h - min_y) / (max_y - min_y)
			iu0 := t.uv.u0 + gu0 * (t.uv.u1 - t.uv.u0)
			iv0 := t.uv.v0 + gv0 * (t.uv.v1 - t.uv.v0)
			iu1 := t.uv.u0 + gu1 * (t.uv.u1 - t.uv.u0)
			iv1 := t.uv.v0 + gv1 * (t.uv.v1 - t.uv.v0)
			paint_id = ctx.add_paint(image_paint(t.layer, image_kind_atlas, fill.image.opacity,
				[f32(iu0), f32(iv0), f32(iu1), f32(iv1)]!))
		}

		if stroke_paint_id >= 0 {
			// The stroke paint already carries the stroke colour's alpha, so the
			// instance alpha is 1.0. Passing the alpha here as well would apply it twice.
			for i in 0 .. 8 {
				ctx.emit(new_glyph_primitive(gd, pg.x + offsets[i * 2], pg.y + offsets[i * 2 + 1],
					pg.w, pg.h, stroke_paint_id, 1.0))
			}
		}

		ctx.emit(new_glyph_primitive(gd, pg.x, pg.y, pg.w, pg.h, paint_id, 1.0))
	}
}

// warm_text shapes the supplied text and packs every glyph outline it uses,
// without emitting any primitive. This is meant for benchmarks so that the
// one-off extraction and packing cost is excluded from the measured frames.
pub fn (mut ctx Context) warm_text(text string, font Font) {
	if text.len == 0 || int(font.id) >= ctx.fonts.len {
		return
	}
	font_id := int(font.id)
	for line in text_split_lines(text) {
		glyphs := ctx.fonts[font_id].shape_line(line)
		for g in glyphs {
			ctx.glyph_index(ctx.glyph_font(font_id, g.font_slot), g.glyph_id) or {}
		}
	}
}
