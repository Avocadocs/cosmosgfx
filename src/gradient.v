module cosmosgfx

import hash.fnv1a
import math
import sokol.gfx

pub const gradient_texture_width = 256
pub const max_cached_gradients = 256

pub enum GradientKind {
	linear
	radial
	conic
}

pub struct ColorStop {
pub:
	position f32 // 0..1
	color    Color
}

pub struct Gradient {
pub:
	kind  GradientKind = .linear
	angle f32 // degrees, CSS convention (see linear_gradient and conic_gradient)
	stops []ColorStop
}

pub fn stop(position f32, color Color) ColorStop {
	return ColorStop{
		position: position
		color:    color
	}
}

// linear_gradient creates a linear gradient. angle is in degrees clockwise from
// "up" (CSS convention): 0 goes bottom to top, 90 left to right, 180 top to bottom.
pub fn linear_gradient(angle f32, stops ...ColorStop) Gradient {
	return Gradient{
		kind:  .linear
		angle: angle
		stops: stops
	}
}

// radial_gradient creates a radial gradient from the centre outwards.
// angle is accepted for symmetry with the other constructors and ignored.
pub fn radial_gradient(angle f32, stops ...ColorStop) Gradient {
	return Gradient{
		kind:  .radial
		angle: angle
		stops: stops
	}
}

// conic_gradient creates a conic gradient sweeping clockwise. angle is the start
// angle in degrees measured clockwise from 12 o'clock (top).
pub fn conic_gradient(angle f32, stops ...ColorStop) Gradient {
	return Gradient{
		kind:  .conic
		angle: angle
		stops: stops
	}
}

struct GradientCache {
mut:
	texture gfx.Image

	// Frame-scoped.
	ids           map[u64]u16
	gradient_list []Gradient
	dirty         bool // a row changed since the last upload

	// Persistent: the CPU copy of the whole texture and the key of the ramp in
	// each row (0 = never written).
	pixels   []u8
	row_keys []u64
}

pub fn create_gradient_cache() GradientCache {
	return GradientCache{
		ids:           map[u64]u16{}
		gradient_list: []Gradient{cap: max_cached_gradients}
		pixels:        []u8{len: gradient_texture_width * max_cached_gradients * 4}
		row_keys:      []u64{len: max_cached_gradients}
	}
}

// get returns the texture row holding this gradient's colour ramp for the
// current frame, rasterising it first if that row held something else.
fn (mut c GradientCache) get(gradient Gradient) u16 {
	key := gradient.row_key()

	if id := c.ids[key] {
		return id
	}

	if c.ids.len >= max_cached_gradients {
		// Defensive guard: the texture has a fixed number of rows. The normal case
		// is handled by the per-frame reset; this prevents an out-of-bounds row
		// if one frame uses more distinct gradients than fit.
		eprintln('cosmosgfx: gradient cache full (${max_cached_gradients}); reusing last slot')
		return u16(max_cached_gradients - 1)
	}

	id := u16(c.ids.len)
	c.ids[key] = id
	c.gradient_list << gradient

	if c.row_keys[id] != key {
		c.rasterize_row(int(id), gradient.stops)
		c.row_keys[id] = key
		c.dirty = true
	}
	return id
}

// rasterize_row evaluates the colour ramp at each of the row's texels.
fn (mut c GradientCache) rasterize_row(row int, stops []ColorStop) {
	base := row * gradient_texture_width * 4

	if stops.len == 0 {
		for i in 0 .. gradient_texture_width * 4 {
			c.pixels[base + i] = 0
		}
		return
	}

	// Sort a copy so monotonic positions are guaranteed without touching the
	// caller's gradient.
	mut sorted := stops.clone()
	sorted.sort(a.position < b.position)

	for x in 0 .. gradient_texture_width {
		t := f32(x) / f32(gradient_texture_width - 1)
		color := sample_gradient_stops(sorted, t)

		offset := base + x * 4
		c.pixels[offset] = unorm8(color.r)
		c.pixels[offset + 1] = unorm8(color.g)
		c.pixels[offset + 2] = unorm8(color.b)
		c.pixels[offset + 3] = unorm8(color.a)
	}
}

fn (g Gradient) row_key() u64 {
	mut h := u64(g.stops.len) + 1469598103
	for s in g.stops {
		h = (h ^ fnv1a.sum64_struct(&s)) * 1099511628211
	}
	if h == 0 {
		h = 1 // 0 marks a row that has never been rasterised
	}
	return h
}

// update_gpu_texture uploads the CPU copy if any row changed. It must run once
// per frame, before the render pass begins.
pub fn (mut c GradientCache) update_gpu_texture() {
	if !c.dirty {
		return
	}

	mut image_data := gfx.ImageData{}
	image_data.subimage[0][0] = gfx.Range{
		ptr:  c.pixels.data
		size: uint(c.pixels.len) // the whole texture: width x rows x 4 bytes
	}
	gfx.update_image(c.texture, &image_data)

	c.dirty = false
}

fn gradient_lerp(a f32, b f32, t f32) f32 {
	return a + (b - a) * t
}

// sample_gradient_stops evaluates a ramp at position t. stops must be sorted by
// position and not empty. Colours are interpolated premultiplied and converted
// back, so a fade to a transparent stop does not pass through a dark fringe.
fn sample_gradient_stops(stops []ColorStop, t f32) Color {
	first := stops[0]
	last := stops[stops.len - 1]
	if t <= first.position {
		return first.color
	}
	if t >= last.position {
		return last.color
	}

	// Find the enclosing pair of stops.
	for i in 0 .. stops.len - 1 {
		left := stops[i]
		right := stops[i + 1]
		if t >= left.position && t <= right.position {
			span := right.position - left.position
			k := if span > 0.0 { (t - left.position) / span } else { f32(0.0) }

			a := gradient_lerp(left.color.a, right.color.a, k)
			if a <= 0.0 {
				return Color{
					r: 0.0
					g: 0.0
					b: 0.0
					a: 0.0
				}
			}

			return Color{
				r: gradient_lerp(left.color.r * left.color.a, right.color.r * right.color.a, k) / a
				g: gradient_lerp(left.color.g * left.color.a, right.color.g * right.color.a, k) / a
				b: gradient_lerp(left.color.b * left.color.a, right.color.b * right.color.a, k) / a
				a: a
			}
		}
	}

	return first.color
}
