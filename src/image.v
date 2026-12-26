module cosmosgfx

import stbi
import math

pub struct Image {
pub:
	id     u32
	width  int
	height int
}

pub enum ImageFit {
	stretch
	contain
	cover
}

@[params]
pub struct DrawImageParams {
pub:
	fit    ImageFit = .stretch
	radius f32
	blur   f32
	shadow Shadow
}

struct ImageFitResult {
mut:
	dx f32
	dy f32
	dw f32
	dh f32
	u0 f32
	v0 f32
	u1 f32
	v1 f32
}

fn compute_image_fit(fit ImageFit, x f32, y f32, w f32, h f32, image_width int, image_height int, uv ImageUV) ImageFitResult {
	mut result := ImageFitResult{
		dx: x
		dy: y
		dw: w
		dh: h
		u0: uv.u0
		v0: uv.v0
		u1: uv.u1
		v1: uv.v1
	}

	match fit {
		.stretch {}
		.contain {
			sx := w / f32(image_width)
			sy := h / f32(image_height)
			scale := if sx < sy { sx } else { sy }
			result.dw = f32(image_width) * scale
			result.dh = f32(image_height) * scale
			result.dx = x + (w - result.dw) * 0.5
			result.dy = y + (h - result.dh) * 0.5
		}
		.cover {
			dest_aspect := w / h
			image_aspect := f32(image_width) / f32(image_height)
			if dest_aspect > image_aspect {
				visible_height := f32(image_width) / dest_aspect
				fraction := (f32(image_height) - visible_height) * 0.5 / f32(image_height)
				result.v0 = uv.v0 + fraction * (uv.v1 - uv.v0)
				result.v1 = uv.v1 - fraction * (uv.v1 - uv.v0)
			} else {
				visible_width := f32(image_height) * dest_aspect
				fraction := (f32(image_width) - visible_width) * 0.5 / f32(image_width)
				result.u0 = uv.u0 + fraction * (uv.u1 - uv.u0)
				result.u1 = uv.u1 - fraction * (uv.u1 - uv.u0)
			}
		}
	}

	return result
}

pub fn (mut ctx Context) create_image(path string) !Image {
	img := stbi.load(path)!
	defer {
		img.free()
	}
	return ctx.images.add_pixels(img.data, img.width, img.height)
}

pub fn (mut ctx Context) create_image_from_memory(data []u8) !Image {
	img := stbi.load_from_memory(data.data, data.len)!
	defer {
		img.free()
	}
	return ctx.images.add_pixels(img.data, img.width, img.height)
}

pub fn (mut ctx Context) create_image_from_rgba(width int, height int, pixels []u8) !Image {
	needed := width * height * 4
	if width <= 0 || height <= 0 || pixels.len < needed {
		return error('cosmosgfx: invalid RGBA image data (${width}x${height}, ${pixels.len} bytes)')
	}
	return ctx.images.add_pixels(pixels.data, width, height)
}

pub fn (ctx &Context) image_size(image Image) (int, int) {
	return image.width, image.height
}

pub fn (mut ctx Context) draw_image(img Image, x f32, y f32, w f32, h f32, params DrawImageParams) {
	if w <= 0.0 || h <= 0.0 {
		return
	}

	resource := ctx.images.get(img.id)
	if resource.width <= 0 || resource.height <= 0 {
		return
	}

	whole := ImageUV{
		u0: 0.0
		v0: 0.0
		u1: 1.0
		v1: 1.0
	}
	fit := compute_image_fit(params.fit, x, y, w, h, resource.width, resource.height,
		whole)

	span_u := fit.u1 - fit.u0
	span_v := fit.v1 - fit.v0
	if span_u <= 0.0 || span_v <= 0.0 {
		return
	}

	// One shadow per logical image, emitted before the tile loop. Emitting it
	// per tile would stack alpha at internal tile seams.
	if params.shadow.enabled() {
		ctx.draw_shadow_rect(fit.dx, fit.dy, fit.dw, fit.dh, params.radius, params.shadow)
	}

	iw := f32(resource.width)
	ih := f32(resource.height)
	full_cx := fit.dx + fit.dw * 0.5
	full_cy := fit.dy + fit.dh * 0.5

	for tile in resource.tiles {
		sx0 := f32(tile.sx) / iw
		sx1 := f32(tile.sx + tile.tw) / iw
		sy0 := f32(tile.sy) / ih
		sy1 := f32(tile.sy + tile.th) / ih

		// Intersect the tile's source range with the visible (cover-cropped)
		// source range.
		ix0 := math.max(sx0, fit.u0)
		ix1 := math.min(sx1, fit.u1)
		iy0 := math.max(sy0, fit.v0)
		iy1 := math.min(sy1, fit.v1)
		if ix1 <= ix0 || iy1 <= iy0 {
			continue
		}

		// Map the intersection into the fitted destination rect.
		du0 := (ix0 - fit.u0) / span_u
		du1 := (ix1 - fit.u0) / span_u
		dv0 := (iy0 - fit.v0) / span_v
		dv1 := (iy1 - fit.v0) / span_v

		dx := fit.dx + du0 * fit.dw
		dy := fit.dy + dv0 * fit.dh
		dw := (du1 - du0) * fit.dw
		dh := (dv1 - dv0) * fit.dh
		if dw <= 0.0 || dh <= 0.0 {
			continue
		}

		// Interpolate the intersection inside the tile's atlas UV rect.
		tile_span_u := sx1 - sx0
		tile_span_v := sy1 - sy0
		gu0 := (ix0 - sx0) / tile_span_u
		gu1 := (ix1 - sx0) / tile_span_u
		gv0 := (iy0 - sy0) / tile_span_v
		gv1 := (iy1 - sy0) / tile_span_v

		u0 := tile.uv.u0 + gu0 * (tile.uv.u1 - tile.uv.u0)
		u1 := tile.uv.u0 + gu1 * (tile.uv.u1 - tile.uv.u0)
		v0 := tile.uv.v0 + gv0 * (tile.uv.v1 - tile.uv.v0)
		v1 := tile.uv.v0 + gv1 * (tile.uv.v1 - tile.uv.v0)

		ctx.emit(new_image_tile_primitive(ImageTileArgs{
			x:        dx
			y:        dy
			w:        dw
			h:        dh
			uv:       ImageUV{
				u0: u0
				v0: v0
				u1: u1
				v1: v1
			}
			radius:   params.radius
			offset_x: dx + dw * 0.5 - full_cx
			offset_y: dy + dh * 0.5 - full_cy
			full_w:   fit.dw
			full_h:   fit.dh
			layer:    tile.layer
			blur:     params.blur
		}))
	}
}
