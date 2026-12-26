module cosmosgfx

import sokol.gfx

// Atlas geometry. A page is a 2048x2048 RGBA8 layer in a texture array. Small
// images are packed directly; large images are split into atlas_tile_size
// squares so they can still share the same array (and therefore the same draw
// call) instead of becoming standalone textures.
pub const atlas_page_size = 2048
pub const atlas_initial_page_count = 1
pub const atlas_max_page_count = 16
pub const atlas_padding = 16

// 640px tiles pack 3x3 into a 2048px page (3 * (640 + 2 * 16) = 2016),
// giving high utilisation for large images while keeping almost all
// application images in a single tile. The 16px padding leaves room for
// content-blur taps to read real neighbouring source pixels without bleeding
// into another atlas region.
pub const atlas_tile_size = 640

pub struct AtlasRegion {
pub:
	x     int
	y     int
	w     int
	h     int
	layer int
}

struct Shelf {
mut:
	x      int
	y      int
	height int
}

struct AtlasPage {
mut:
	shelves  []Shelf
	cursor_y int
}

// AtlasManager owns the CPU-side RGBA image for all atlas pages and the GPU
// texture array they are uploaded to. Regions are never moved after packing,
// so an Image handle's UVs stay valid for the lifetime of the image.
//
// Pages are allocated lazily: the texture starts with one layer and grows (up
// to max_pages) when packing needs more room. Growing recreates the GPU array;
// the full CPU buffer is uploaded once during the next prepare step.
struct AtlasManager {
pub mut:
	width     int = atlas_page_size
	height    int = atlas_page_size
	max_pages int = atlas_max_page_count
	texture   gfx.Image
mut:
	pages             []AtlasPage
	pixels            []u8
	dirty             bool
	initialized       bool
	gpu_page_count    int
	last_upload_frame u64 = u64(0xFFFF_FFFF_FFFF_FFFF)
}

fn create_atlas_manager(initial_pages int) AtlasManager {
	count := if initial_pages <= 0 { atlas_initial_page_count } else { initial_pages }
	return AtlasManager{
		pages: []AtlasPage{len: count}
	}
}

fn (a &AtlasManager) page_bytes() int {
	return a.width * a.height * 4
}

fn (mut a AtlasManager) ensure_pixels(page_count int) {
	needed := page_count * a.page_bytes()
	if a.pixels.len < needed {
		a.pixels << []u8{len: needed - a.pixels.len}
	}
}

fn (mut a AtlasManager) init_gpu() {
	if a.initialized {
		return
	}

	// The atlas is usually initialised before any image is packed, but allow
	// packing before gfx.setup() (images created from on_init/pending paths).
	layers := if a.pages.len > 0 { a.pages.len } else { atlas_initial_page_count }

	limits := gfx.query_limits()
	if limits.max_image_size_array < a.width {
		panic('cosmosgfx: array textures smaller than ${a.width} are not supported by this backend')
	}
	if limits.max_image_array_layers < layers {
		panic('cosmosgfx: backend supports only ${limits.max_image_array_layers} array layers, requested ${layers}')
	}

	desc := gfx.ImageDesc{
		type:         .array
		width:        a.width
		height:       a.height
		num_slices:   layers
		pixel_format: .rgba8
		usage:        .dynamic
		label:        &char(c'cosmosgfx-image-atlas')
	}
	a.texture = gfx.make_image(&desc)
	a.gpu_page_count = layers
	a.initialized = true
	a.dirty = a.pixels.len > 0
}

fn (mut a AtlasManager) recreate_gpu(page_count int) {
	old := a.texture

	desc := gfx.ImageDesc{
		type:         .array
		width:        a.width
		height:       a.height
		num_slices:   page_count
		pixel_format: .rgba8
		usage:        .dynamic
		label:        &char(c'cosmosgfx-image-atlas')
	}
	a.texture = gfx.make_image(&desc)
	a.gpu_page_count = page_count
	a.dirty = true

	if old.id != 0 {
		gfx.destroy_image(old)
	}
}

// pack reserves a padded region inside one of the atlas pages. First-fit shelf
// packing is used; images are never evicted. A new page is added on demand.
fn (mut a AtlasManager) pack(w int, h int) !AtlasRegion {
	if w <= 0 || h <= 0 {
		return error('cosmosgfx: cannot pack an image with invalid dimensions ${w}x${h}')
	}

	pw := w + atlas_padding * 2
	ph := h + atlas_padding * 2
	if pw > a.width || ph > a.height {
		return error('cosmosgfx: image ${w}x${h} does not fit in an atlas page')
	}

	for layer in 0 .. a.pages.len {
		region := a.try_pack_page(layer, pw, ph, w, h) or { continue }
		return region
	}

	if a.pages.len >= a.max_pages {
		return error('cosmosgfx: image atlas is full (no room for ${w}x${h})')
	}

	a.pages << AtlasPage{}
	layer := a.pages.len - 1
	a.ensure_pixels(a.pages.len)

	return a.try_pack_page(layer, pw, ph, w, h)!
}

fn (mut a AtlasManager) try_pack_page(layer int, pw int, ph int, w int, h int) !AtlasRegion {
	mut page := a.pages[layer]

	for i in 0 .. page.shelves.len {
		if page.shelves[i].x + pw <= a.width && ph <= page.shelves[i].height {
			x := page.shelves[i].x
			y := page.shelves[i].y
			page.shelves[i].x += pw
			a.pages[layer] = page
			return AtlasRegion{
				x:     x + atlas_padding
				y:     y + atlas_padding
				w:     w
				h:     h
				layer: layer
			}
		}
	}

	if page.cursor_y + ph <= a.height {
		y := page.cursor_y
		page.shelves << Shelf{
			x:      pw
			y:      y
			height: ph
		}
		page.cursor_y += ph
		a.pages[layer] = page
		return AtlasRegion{
			x:     atlas_padding
			y:     y + atlas_padding
			w:     w
			h:     h
			layer: layer
		}
	}

	return error('cosmosgfx: atlas page ${layer} is full')
}

// blit_region copies a source sub-rectangle into its atlas region and fills the
// padding with the source pixels directly outside the tile (clamped at the
// image border). Using the real neighbouring pixels makes filtering across
// internal tile seams match filtering inside a tile.
fn (mut a AtlasManager) blit_region(region AtlasRegion, src &u8, full_w int, full_h int, sx int, sy int, tw int, th int) {
	a.ensure_pixels(region.layer + 1)

	if full_w <= 0 || full_h <= 0 || tw <= 0 || th <= 0 {
		return
	}

	stride := a.width * 4
	layer_offset := region.layer * a.width * a.height * 4
	top := region.y - atlas_padding
	left := region.x - atlas_padding
	dst := unsafe { &u8(a.pixels.data) }

	for yy in 0 .. th + atlas_padding * 2 {
		mut syy := sy + yy - atlas_padding
		if syy < 0 {
			syy = 0
		} else if syy >= full_h {
			syy = full_h - 1
		}

		row_offset := layer_offset + (top + yy) * stride
		src_row := unsafe { src + syy * full_w * 4 }

		// Left padding.
		for px in 0 .. atlas_padding {
			mut sxx := sx - atlas_padding + px
			if sxx < 0 {
				sxx = 0
			}
			unsafe { vmemcpy(dst + row_offset + (left + px) * 4, src_row + sxx * 4, 4) }
		}

		// Tile interior.
		unsafe {
			vmemcpy(dst + row_offset + (left + atlas_padding) * 4, src_row + sx * 4, tw * 4)
		}

		// Right padding.
		for px in 0 .. atlas_padding {
			mut sxx := sx + tw + px
			if sxx >= full_w {
				sxx = full_w - 1
			}
			unsafe {
				vmemcpy(dst + row_offset + (left + atlas_padding + tw + px) * 4, src_row + sxx * 4,
					4)
			}
		}
	}

	a.dirty = true
}

// prepare grows the GPU array if packing created new pages and uploads the CPU
// atlas when dirty. It must run before the render pass begins.
fn (mut a AtlasManager) prepare(frame_index u64) {
	if !a.initialized {
		a.init_gpu()
	}

	if a.pages.len > a.gpu_page_count {
		a.recreate_gpu(a.pages.len)
	}

	a.upload_if_dirty(frame_index)
}

fn (mut a AtlasManager) upload_if_dirty(frame_index u64) {
	if !a.dirty || !a.initialized {
		return
	}

	needed := a.gpu_page_count * a.page_bytes()
	if needed == 0 || a.pixels.len < needed {
		return
	}

	// Sokol only allows one update per image and frame. If an image is packed
	// after this frame's atlas upload already happened, it becomes visible on
	// the next frame instead of triggering an invalid second upload.
	if a.last_upload_frame == frame_index {
		return
	}

	mut image_data := gfx.ImageData{}
	image_data.subimage[0][0] = gfx.Range{
		ptr:  a.pixels.data
		size: uint(needed)
	}
	gfx.update_image(a.texture, &image_data)
	a.last_upload_frame = frame_index
	a.dirty = false
}

fn atlas_region_uv(region AtlasRegion) ImageUV {
	size := f32(atlas_page_size)
	return ImageUV{
		u0: (f32(region.x) + 0.5) / size
		v0: (f32(region.y) + 0.5) / size
		u1: (f32(region.x + region.w) - 0.5) / size
		v1: (f32(region.y + region.h) - 0.5) / size
	}
}
