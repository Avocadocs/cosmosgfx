module cosmosgfx

import sokol.gfx

// glyph_cache.v: the GPU glyph cache.
//
// Glyph outlines are stored in two append-only textures (quadratic curves
// and Slug bands) shared by every font and size, so a glyph is unpacked and
// cached once no matter how often it is drawn.

pub const text_tex_width = 4096

// Horizontal/vertical band counts stored per glyph. The Slug shader walks the
// bands that overlap a pixel, which keeps the per-fragment curve loop short.
pub const text_band_count = 8

struct GlyphData {
	glyph_id      u16
	bounds        TextBounds
	curve_start   int
	band_loc_x    int
	band_loc_y    int
	band_max_x    int
	band_max_y    int
	band_scale_x  f32
	band_scale_y  f32
	band_offset_x f32
	band_offset_y f32
}

struct TextCurveKey {
	idx int
	key f32
}

struct GlyphStore {
pub mut:
	initialized bool
	curve_image gfx.Image
	band_image  gfx.Image
mut:
	curve_width      int
	curve_height     int
	band_height      int
	curve_data       []f32
	band_data        []u32
	curve_cursor     int
	band_cursor      int
	curve_sampler    gfx.Sampler
	band_sampler     gfx.Sampler
	glyphs           []GlyphData
	lookup           map[u64]int
	curves_dirty     bool
	bands_dirty      bool
	curve_size_dirty bool
	band_size_dirty  bool
}

fn create_glyph_store() GlyphStore {
	return GlyphStore{
		curve_width:  text_tex_width
		curve_height: 1
		band_height:  1
		curve_data:   []f32{len: text_tex_width * 4}
		band_data:    []u32{len: text_tex_width * 4}
		lookup:       map[u64]int{}
	}
}

fn make_slug_texture(width int, height int, format gfx.PixelFormat, data voidptr, byte_size uint, label string) gfx.Image {
	mut desc := gfx.ImageDesc{}
	unsafe { vmemset(&desc, 0, int(sizeof(desc))) }
	desc.width = width
	desc.height = height
	desc.pixel_format = format
	desc.num_mipmaps = 1
	desc.usage = .dynamic
	desc.label = &char(label.str)

	// sokol_gfx rejects dynamic images that are created with initial data, so
	// the image is created empty and the initial contents are uploaded with
	// update_image. prepare_frame() runs before begin_pass, which is a valid
	// place for that upload.
	img := gfx.make_image(&desc)
	if data != unsafe { nil } && byte_size > 0 {
		mut image_data := gfx.ImageData{}
		image_data.subimage[0][0] = gfx.Range{
			ptr:  data
			size: byte_size
		}
		gfx.update_image(img, &image_data)
	}
	return img
}

fn (mut s GlyphStore) init_gpu() {
	if s.initialized {
		return
	}

	s.curve_width = text_tex_width
	if s.curve_height < 1 {
		s.curve_height = 1
	}
	if s.band_height < 1 {
		s.band_height = 1
	}
	if s.curve_data.len == 0 {
		s.curve_data = []f32{len: text_tex_width * 4}
	}
	if s.band_data.len == 0 {
		s.band_data = []u32{len: text_tex_width * 4}
	}
	s.curve_sampler = make_nearest_sampler('cosmosgfx-slug-curve-sampler')
	s.band_sampler = make_nearest_sampler('cosmosgfx-slug-band-sampler')
	// The buffers start empty, so the images are created without data. The
	// first real glyph uploads them through prepare().
	s.curve_image = make_slug_texture(s.curve_width, s.curve_height, .rgba32f,
		unsafe { nil }, 0, 'cosmosgfx-slug-curves')
	s.band_image = make_slug_texture(s.curve_width, s.band_height, .rgba32ui,
		unsafe { nil }, 0, 'cosmosgfx-slug-bands')
	s.curve_size_dirty = false
	s.band_size_dirty = false
	s.curves_dirty = false
	s.bands_dirty = false
	s.initialized = true
}

fn (mut s GlyphStore) ensure_curve_capacity(need_texels int) {
	mut height := s.curve_height
	for s.curve_width * height < need_texels {
		height *= 2
	}
	if height == s.curve_height {
		return
	}

	old := s.curve_data
	mut next := []f32{len: s.curve_width * height * 4}
	if old.len > 0 {
		unsafe { vmemcpy(next.data, old.data, old.len * int(sizeof(f32))) }
	}
	s.curve_data = next
	s.curve_height = height
	s.curve_size_dirty = true
}

fn (mut s GlyphStore) ensure_band_capacity(need_texels int) {
	mut height := s.band_height
	for s.curve_width * height < need_texels {
		height *= 2
	}
	if height == s.band_height {
		return
	}

	old := s.band_data
	mut next := []u32{len: s.curve_width * height * 4}
	if old.len > 0 {
		unsafe { vmemcpy(next.data, old.data, old.len * int(sizeof(u32))) }
	}
	s.band_data = next
	s.band_height = height
	s.band_size_dirty = true
}

// add packs one glyph into the shared curve and band textures and returns its
// index in the glyph table. Packing is append-only: glyphs are never evicted,
// which keeps every already-emitted instance valid for the rest of the frame.
fn (mut s GlyphStore) add(font_id u32, glyph_id u16, curves []TextQuadCurve, bounds TextBounds, bands TextGlyphBands) int {
	key := (u64(font_id) << 32) | u64(glyph_id)
	if existing := s.lookup[key] {
		return existing
	}

	width := bounds.x_max - bounds.x_min
	height := bounds.y_max - bounds.y_min

	// --- Curve texture -----------------------------------------------------
	curve_start := s.curve_cursor
	s.ensure_curve_capacity(curve_start + curves.len * 2)
	mut texel := curve_start
	for c in curves {
		off := texel * 4
		s.curve_data[off] = c.p0x
		s.curve_data[off + 1] = c.p0y
		s.curve_data[off + 2] = c.p1x
		s.curve_data[off + 3] = c.p1y
		s.curve_data[off + 4] = c.p2x
		s.curve_data[off + 5] = c.p2y
		texel += 2
	}
	s.curve_cursor = texel
	s.curves_dirty = true

	// --- Band texture ------------------------------------------------------
	header_count := bands.h_count + bands.v_count

	// The shader reads every header relative to the glyph's first texel, so
	// the header block must not straddle a row.
	row_x := s.band_cursor % s.curve_width
	if row_x + header_count > s.curve_width {
		s.band_cursor += s.curve_width - row_x
	}
	glyph_start := s.band_cursor
	glyph_loc_x := glyph_start % s.curve_width
	glyph_loc_y := glyph_start / s.curve_width

	mut sorted_h := []TextBandEntry{cap: bands.h_bands.len}
	for band in bands.h_bands {
		mut keyed := []TextCurveKey{cap: band.curve_indices.len}
		for ci in band.curve_indices {
			c := curves[ci]
			keyed << TextCurveKey{
				idx: ci
				key: text_f32_max3(c.p0x, c.p1x, c.p2x)
			}
		}
		keyed.sort(a.key > b.key)
		mut ordered := []int{cap: keyed.len}
		for k in keyed {
			ordered << k.idx
		}
		sorted_h << TextBandEntry{
			curve_indices: ordered
		}
	}

	mut sorted_v := []TextBandEntry{cap: bands.v_bands.len}
	for band in bands.v_bands {
		mut keyed := []TextCurveKey{cap: band.curve_indices.len}
		for ci in band.curve_indices {
			c := curves[ci]
			keyed << TextCurveKey{
				idx: ci
				key: text_f32_max3(c.p0y, c.p1y, c.p2y)
			}
		}
		keyed.sort(a.key > b.key)
		mut ordered := []int{cap: keyed.len}
		for k in keyed {
			ordered << k.idx
		}
		sorted_v << TextBandEntry{
			curve_indices: ordered
		}
	}

	mut all_bands := []TextBandEntry{cap: sorted_h.len + sorted_v.len}
	all_bands << sorted_h
	all_bands << sorted_v

	mut offsets := []int{cap: all_bands.len}
	mut total_refs := 0
	for band in all_bands {
		offsets << header_count + total_refs
		total_refs += band.curve_indices.len
	}

	s.ensure_band_capacity(glyph_start + header_count + total_refs)

	for i, band in all_bands {
		di := (glyph_start + i) * 4
		s.band_data[di] = u32(band.curve_indices.len)
		s.band_data[di + 1] = u32(offsets[i])
	}

	for i, band in all_bands {
		list_start := glyph_start + offsets[i]
		for j, ci in band.curve_indices {
			curve_texel := curve_start + ci * 2
			cx := curve_texel % s.curve_width
			cy := curve_texel / s.curve_width
			di := (list_start + j) * 4
			s.band_data[di] = u32(cx)
			s.band_data[di + 1] = u32(cy)
		}
	}

	s.band_cursor = glyph_start + header_count + total_refs
	s.bands_dirty = true

	band_scale_x := if width > 0.0 { f32(bands.v_count) / width } else { f32(0) }
	band_scale_y := if height > 0.0 { f32(bands.h_count) / height } else { f32(0) }

	idx := s.glyphs.len
	s.glyphs << GlyphData{
		glyph_id:      glyph_id
		bounds:        bounds
		curve_start:   curve_start
		band_loc_x:    glyph_loc_x
		band_loc_y:    glyph_loc_y
		band_max_x:    bands.v_count - 1
		band_max_y:    bands.h_count - 1
		band_scale_x:  band_scale_x
		band_scale_y:  band_scale_y
		band_offset_x: -bounds.x_min * band_scale_x
		band_offset_y: -bounds.y_min * band_scale_y
	}
	s.lookup[key] = idx
	return idx
}

// prepare re-creates the GPU textures after a growth spurt and uploads any
// newly packed glyphs. It must run before the render pass begins.
fn (mut s GlyphStore) prepare() {
	if !s.initialized {
		s.init_gpu()
	}

	if s.curve_size_dirty {
		old := s.curve_image
		s.curve_image = make_slug_texture(s.curve_width, s.curve_height, .rgba32f,
			s.curve_data.data, uint(s.curve_data.len * int(sizeof(f32))),
			'cosmosgfx-slug-curves')
		if old.id != 0 {
			gfx.destroy_image(old)
		}
		s.curve_size_dirty = false
		s.curves_dirty = false
	} else if s.curves_dirty {
		mut data := gfx.ImageData{}
		data.subimage[0][0] = gfx.Range{
			ptr:  s.curve_data.data
			size: uint(s.curve_data.len * int(sizeof(f32)))
		}
		gfx.update_image(s.curve_image, &data)
		s.curves_dirty = false
	}

	if s.band_size_dirty {
		old := s.band_image
		s.band_image = make_slug_texture(s.curve_width, s.band_height, .rgba32ui,
			s.band_data.data, uint(s.band_data.len * int(sizeof(u32))),
			'cosmosgfx-slug-bands')
		if old.id != 0 {
			gfx.destroy_image(old)
		}
		s.band_size_dirty = false
		s.bands_dirty = false
	} else if s.bands_dirty {
		mut data := gfx.ImageData{}
		data.subimage[0][0] = gfx.Range{
			ptr:  s.band_data.data
			size: uint(s.band_data.len * int(sizeof(u32)))
		}
		gfx.update_image(s.band_image, &data)
		s.bands_dirty = false
	}
}

fn (mut ctx Context) glyph_index(font_id int, glyph_id u16) ?int {
	key := (u64(u32(font_id)) << 32) | u64(glyph_id)
	if existing := ctx.glyph_store.lookup[key] {
		return existing
	}

	outline := ctx.fonts[font_id].outline(glyph_id)
	if outline.curves.len == 0 {
		return none
	}

	bands := build_text_bands(outline.curves, outline.bounds, text_band_count)
	return ctx.glyph_store.add(u32(font_id), glyph_id, outline.curves, outline.bounds, bands)
}
