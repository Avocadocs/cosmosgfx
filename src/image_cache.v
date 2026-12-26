module cosmosgfx

module cosmosgfx

import sokol.gfx
import hash.fnv1a

struct ImageUV {
pub:
	u0 f32
	v0 f32
	u1 f32
	v1 f32
}

// ImageTile describes one packed rectangle of an image. Images larger than
// atlas_tile_size are split into several tiles; draw_image only ever emits the
// tiles that survive the fit/crop.
struct ImageTile {
pub:
	layer int
	uv    ImageUV
	// Source rectangle inside the full image.
	sx int
	sy int
	tw int
	th int
}

struct ImageResource {
mut:
	width  int
	height int
	tiles  []ImageTile
}

// ImageManager deduplicates image data by content hash and packs every image
// into the shared texture-array atlas. There are no standalone textures, so a
// frame can always be drawn with a single atlas binding.
struct ImageManager {
pub mut:
	initialized bool
	atlas       AtlasManager
	sampler     gfx.Sampler
mut:
	frame_index u64
	resources   []ImageResource
	dedup       map[u64]u32
}

fn create_image_manager() ImageManager {
	return ImageManager{
		atlas: create_atlas_manager(atlas_initial_page_count)
		dedup: map[u64]u32{}
	}
}

fn (mut m ImageManager) init_gpu() {
	if m.initialized {
		return
	}

	m.atlas.init_gpu()
	m.sampler = make_linear_sampler('cosmosgfx-image-sampler')
	m.initialized = true
}

// prepare advances the manager's frame counter and performs all pending GPU
// work before the render pass starts.
fn (mut m ImageManager) prepare() {
	m.frame_index++
	if !m.initialized {
		m.init_gpu()
	}
	m.atlas.prepare(m.frame_index)
}

fn (m &ImageManager) get(id u32) &ImageResource {
	if int(id) >= m.resources.len {
		panic('cosmosgfx: invalid image id ${id}')
	}
	return &m.resources[int(id)]
}

fn (mut m ImageManager) add_pixels(pixels &u8, width int, height int) !Image {
	if width <= 0 || height <= 0 {
		return error('cosmosgfx: invalid image dimensions ${width}x${height}')
	}

	size := width * height * 4
	hash := unsafe { fnv1a.sum64_bytes(pixels, size) } ^ (u64(width) << 32) ^ u64(height)

	if existing_id := m.dedup[hash] {
		existing := m.resources[int(existing_id)]
		if existing.width == width && existing.height == height {
			return Image{
				id:     existing_id
				width:  width
				height: height
			}
		}
	}

	id := u32(m.resources.len)
	m.dedup[hash] = id

	mut tiles := []ImageTile{}
	tiles_x := (width + atlas_tile_size - 1) / atlas_tile_size
	tiles_y := (height + atlas_tile_size - 1) / atlas_tile_size

	for ty in 0 .. tiles_y {
		for tx in 0 .. tiles_x {
			sx := tx * atlas_tile_size
			sy := ty * atlas_tile_size
			tw := if sx + atlas_tile_size > width { width - sx } else { atlas_tile_size }
			th := if sy + atlas_tile_size > height { height - sy } else { atlas_tile_size }

			region := m.atlas.pack(tw, th)!
			m.atlas.blit_region(region, pixels, width, height, sx, sy, tw, th)

			tiles << ImageTile{
				layer: region.layer
				uv:    atlas_region_uv(region)
				sx:    sx
				sy:    sy
				tw:    tw
				th:    th
			}
		}
	}

	m.resources << ImageResource{
		width:  width
		height: height
		tiles:  tiles
	}

	return Image{
		id:     id
		width:  width
		height: height
	}
}
